local QBCore = exports['qb-core']:GetCoreObject()

--- GTA plates are 8 chars, often space-padded — must match DB rows from GeneratePlate.
local function NormalizePlate(p)
    if not p then return '' end
    return (tostring(p):gsub('^%s+', ''):gsub('%s+$', ''))
end

--- Same grid as qb-hud engine bar: native ~0–1000 → HUD value native/10 (~0–100). Store round(HUD)*10 so SQL matches the HUD percentage steps.
local function HudAlignedVehicleHealthStorage(v)
    local raw = tonumber(v)
    if raw == nil or raw ~= raw then
        return 1000
    end
    local stepped = math.floor((raw / 10.0) + 0.5) * 10
    return math.max(0, math.min(1000, stepped))
end

local function NormalizeTruckRow(t)
    if not t then return end
    t.engine = HudAlignedVehicleHealthStorage(t.engine)
    t.body = HudAlignedVehicleHealthStorage(t.body)
    t.fuel = math.floor(tonumber(t.fuel) or 100)
    local custom = tostring(t.custom_name or ''):gsub('^%s+', ''):gsub('%s+$', '')
    t.custom_name = (custom ~= '' and custom) or nil
end

local function GetTruckListPriceForModel(model)
    if not model or not Config.Trucks then return nil end
    local want = string.lower(tostring(model))
    for _, t in ipairs(Config.Trucks) do
        if string.lower(tostring(t.model or '')) == want then
            return tonumber(t.price)
        end
    end
    return nil
end

local function SanitizeTruckDisplayName(name)
    local s = tostring(name or ''):gsub('[\r\n\t]', ' ')
    s = s:gsub('%s+', ' ')
    s = s:gsub('^%s+', ''):gsub('%s+$', '')
    if s == '' then return nil end
    if #s > 28 then
        s = s:sub(1, 28)
        s = s:gsub('^%s+', ''):gsub('%s+$', '')
    end
    return s
end

--- Merge health fields into saved mods JSON so spawn SetVehicleProperties does not re-apply a broken petrol tank / old props.
local function MergeTruckModsJson(modsJson, patch)
    if type(patch) ~= 'table' then return modsJson end
    local t = {}
    if modsJson and modsJson ~= '' then
        local ok, decoded = pcall(json.decode, modsJson)
        if ok and type(decoded) == 'table' then t = decoded end
    end
    for k, v in pairs(patch) do
        t[k] = v
    end
    return json.encode(t)
end

--- qb-core GetVehicleProperties shape: door/tire/window tables re-applied on spawn — must be pristine after body repair or parts stay missing.
local function PristineBodyVisualModsPatch()
    local doorStatus = {}
    local tireBurstState = {}
    local tireBurstCompletely = {}
    local windowStatus = {}
    local tireHealth = {}
    for i = 0, 5 do
        local k = tostring(i)
        doorStatus[k] = false
        tireBurstState[k] = false
        tireBurstCompletely[k] = false
    end
    for i = 0, 7 do
        windowStatus[tostring(i)] = true
    end
    for i = 0, 3 do
        tireHealth[tostring(i)] = 1000.0
    end
    return {
        bodyHealth = 1000.0,
        doorStatus = doorStatus,
        tireBurstState = tireBurstState,
        tireBurstCompletely = tireBurstCompletely,
        windowStatus = windowStatus,
        tireHealth = tireHealth,
    }
end

-- Database Setup
CreateThread(function()
    MySQL.query([[
        CREATE TABLE IF NOT EXISTS `trucking_owned_trucks` (
            `id` int(11) NOT NULL AUTO_INCREMENT,
            `citizenid` varchar(50) NOT NULL,
            `plate` varchar(50) NOT NULL,
            `model` varchar(50) NOT NULL,
            `mods` longtext DEFAULT NULL,
            `fuel` int(11) DEFAULT 100,
            `engine` int(11) DEFAULT 1000,
            `body` int(11) DEFAULT 1000,
            PRIMARY KEY (`id`),
            KEY `citizenid` (`citizenid`),
            KEY `plate` (`plate`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
    ]])
    
    MySQL.query([[
        CREATE TABLE IF NOT EXISTS `trucking_accounts` (
            `citizenid` varchar(50) NOT NULL,
            `balance` int(11) DEFAULT 0,
            PRIMARY KEY (`citizenid`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
    ]])
    local hasCustomName = MySQL.query.await([[
        SELECT 1
        FROM INFORMATION_SCHEMA.COLUMNS
        WHERE TABLE_SCHEMA = DATABASE()
          AND TABLE_NAME = 'trucking_owned_trucks'
          AND COLUMN_NAME = 'custom_name'
        LIMIT 1
    ]])
    if not hasCustomName or not hasCustomName[1] then
        MySQL.query.await('ALTER TABLE `trucking_owned_trucks` ADD COLUMN `custom_name` varchar(64) DEFAULT NULL AFTER `model`')
    end
    print("^2[QB-Trucking] Database tables initialized^0")
end)

local function EnsureTruckingAccount(citizenid)
    local account = MySQL.query.await('SELECT balance FROM trucking_accounts WHERE citizenid = ?', { citizenid })
    if account and account[1] then
        return tonumber(account[1].balance) or 0
    end
    MySQL.insert.await('INSERT INTO trucking_accounts (citizenid, balance) VALUES (?, ?)', { citizenid, 0 })
    return 0
end

local function ParseTransferAmount(amount)
    local value = math.floor(tonumber(amount) or 0)
    local minAmount = tonumber(Config.CompanyTransferMinAmount) or 1
    local maxAmount = tonumber(Config.CompanyTransferMaxAmount) or 0
    if value < minAmount then
        return nil, ('Minimum transfer is $%s'):format(minAmount)
    end
    if maxAmount > 0 and value > maxAmount then
        return nil, ('Maximum transfer is $%s'):format(maxAmount)
    end
    return value
end

-- Get Player Data (trucks, balance, etc)
QBCore.Functions.CreateCallback('trucking:server:getPlayerData', function(source, cb)
    local Player = QBCore.Functions.GetPlayer(source)
    if not Player then return cb(nil) end
    
    local citizenid = Player.PlayerData.citizenid
    
    -- Get owned trucks
    local trucks = MySQL.query.await('SELECT * FROM trucking_owned_trucks WHERE citizenid = ?', {citizenid})
    if trucks then
        for _, t in ipairs(trucks) do
            NormalizeTruckRow(t)
        end
    end
    
    -- Get or create trucking account
    local balance = EnsureTruckingAccount(citizenid)
    
    cb({
        trucks = trucks or {},
        balance = balance,
        playerMoney = Player.PlayerData.money.bank
    })
end)

-- Deposit bank funds into company account
QBCore.Functions.CreateCallback('trucking:server:depositCompanyFunds', function(source, cb, amount)
    local Player = QBCore.Functions.GetPlayer(source)
    if not Player then
        return cb(false, 'Player not found')
    end

    local value, err = ParseTransferAmount(amount)
    if not value then
        return cb(false, err or 'Invalid amount')
    end

    if Player.PlayerData.money.bank < value then
        return cb(false, 'Insufficient bank funds')
    end

    local citizenid = Player.PlayerData.citizenid
    EnsureTruckingAccount(citizenid)

    if not Player.Functions.RemoveMoney('bank', value, 'trucking-company-deposit') then
        return cb(false, 'Could not debit your bank account')
    end

    local affected = MySQL.update.await(
        'UPDATE trucking_accounts SET balance = balance + ? WHERE citizenid = ?',
        { value, citizenid }
    )
    if not affected or affected < 1 then
        Player.Functions.AddMoney('bank', value, 'trucking-company-deposit-refund')
        return cb(false, 'Company account update failed')
    end

    local newBalance = MySQL.scalar.await('SELECT balance FROM trucking_accounts WHERE citizenid = ?', { citizenid })
    cb(true, ('Deposited $%s into company account'):format(value), {
        balance = tonumber(newBalance) or 0,
        playerMoney = Player.PlayerData.money.bank,
    })
end)

-- Withdraw company funds to bank
QBCore.Functions.CreateCallback('trucking:server:withdrawCompanyFunds', function(source, cb, amount)
    local Player = QBCore.Functions.GetPlayer(source)
    if not Player then
        return cb(false, 'Player not found')
    end

    local value, err = ParseTransferAmount(amount)
    if not value then
        return cb(false, err or 'Invalid amount')
    end

    local citizenid = Player.PlayerData.citizenid
    EnsureTruckingAccount(citizenid)

    local affected = MySQL.update.await(
        'UPDATE trucking_accounts SET balance = balance - ? WHERE citizenid = ? AND balance >= ?',
        { value, citizenid, value }
    )
    if not affected or affected < 1 then
        return cb(false, 'Insufficient company funds')
    end

    Player.Functions.AddMoney('bank', value, 'trucking-company-withdraw')

    local newBalance = MySQL.scalar.await('SELECT balance FROM trucking_accounts WHERE citizenid = ?', { citizenid })
    cb(true, ('Withdrew $%s to your bank'):format(value), {
        balance = tonumber(newBalance) or 0,
        playerMoney = Player.PlayerData.money.bank,
    })
end)

-- Purchase Truck
QBCore.Functions.CreateCallback('trucking:server:purchaseTruck', function(source, cb, model, price)
    local Player = QBCore.Functions.GetPlayer(source)
    if not Player then
        return cb(false, 'Player not found')
    end

    if Player.PlayerData.money.bank < price then
        return cb(false, 'Insufficient funds')
    end

    local plate = GeneratePlate()

    Player.Functions.RemoveMoney('bank', price, 'trucking-truck-purchase')

    MySQL.insert.await('INSERT INTO trucking_owned_trucks (citizenid, plate, model, fuel, engine, body) VALUES (?, ?, ?, ?, ?, ?)', {
        Player.PlayerData.citizenid,
        plate,
        model,
        100,
        1000,
        1000
    })

    cb(true, 'Truck purchased successfully')
end)

QBCore.Functions.CreateCallback('trucking:server:sellTruck', function(source, cb, truckId)
    truckId = tonumber(truckId)
    local Player = QBCore.Functions.GetPlayer(source)
    if not Player then
        return cb(false, 'Player not found')
    end
    if not truckId then
        return cb(false, 'Invalid truck')
    end
    local citizenid = Player.PlayerData.citizenid
    local rows = MySQL.query.await('SELECT * FROM trucking_owned_trucks WHERE id = ? AND citizenid = ?', { truckId, citizenid })
    local truck = rows and rows[1]
    if not truck then
        return cb(false, 'Truck not found')
    end
    local listPrice = GetTruckListPriceForModel(truck.model)
    if not listPrice then
        return cb(false, 'This truck cannot be sold (model not in store list)')
    end
    local mult = tonumber(Config.TruckSellMultiplier) or 0.75
    local sellPrice = math.floor(listPrice * mult)
    local affected = MySQL.update.await('DELETE FROM trucking_owned_trucks WHERE id = ? AND citizenid = ?', { truckId, citizenid })
    if not affected or affected < 1 then
        return cb(false, 'Could not remove truck')
    end
    Player.Functions.AddMoney('bank', sellPrice, 'trucking-sell-truck')
    cb(true, sellPrice)
end)

-- Get Truck Data (simple callback that works)
QBCore.Functions.CreateCallback('trucking:server:getTruckData', function(source, cb, truckId)
    local Player = QBCore.Functions.GetPlayer(source)
    if not Player then
        return cb(nil)
    end

    local citizenid = Player.PlayerData.citizenid
    local truck = MySQL.query.await('SELECT * FROM trucking_owned_trucks WHERE id = ? AND citizenid = ?', {truckId, citizenid})

    if not truck or not truck[1] then
        return cb(nil)
    end

    NormalizeTruckRow(truck[1])
    cb(truck[1])
end)

-- Give Keys (simple event)
RegisterNetEvent('trucking:server:giveKeys', function(plate)
    local src = source
    TriggerClientEvent('vehiclekeys:client:SetOwner', src, plate)
end)

--- Persist job truck row (same data for garage store and optional live sync while vehicle is out).
local function SaveTruckOwnedRow(citizenid, plate, mods, engine, body, fuel)
    plate = NormalizePlate(plate)
    local eng = tonumber(engine)
    local bod = tonumber(body)
    local f = tonumber(fuel)
    if eng == nil or bod == nil or f == nil then
        return false
    end
    eng = HudAlignedVehicleHealthStorage(eng)
    bod = HudAlignedVehicleHealthStorage(bod)
    f = math.max(0, math.min(100, math.floor(f + 0.5)))
    local affected = MySQL.update.await('UPDATE trucking_owned_trucks SET mods = ?, engine = ?, body = ?, fuel = ? WHERE plate = ? AND citizenid = ?', {
        mods,
        eng,
        bod,
        f,
        plate,
        citizenid
    })
    return affected and affected >= 1
end

-- Store Truck (mods + damage + fuel from garage) — deletes vehicle on client after success
QBCore.Functions.CreateCallback('trucking:server:storeTruck', function(source, cb, plate, mods, engine, body, fuel)
    local Player = QBCore.Functions.GetPlayer(source)
    if not Player then return cb(false) end
    local ok = SaveTruckOwnedRow(Player.PlayerData.citizenid, plate, mods, engine, body, fuel)
    cb(ok)
end)

-- Same persist as store, but intended while truck is still out (optional periodic sync).
QBCore.Functions.CreateCallback('trucking:server:syncTruckState', function(source, cb, plate, mods, engine, body, fuel)
    local Player = QBCore.Functions.GetPlayer(source)
    if not Player then return cb(false) end
    cb(SaveTruckOwnedRow(Player.PlayerData.citizenid, plate, mods, engine, body, fuel))
end)

QBCore.Functions.CreateCallback('trucking:server:renameTruck', function(source, cb, plate, customName)
    local Player = QBCore.Functions.GetPlayer(source)
    if not Player then return cb(false, 'Player not found') end
    local citizenid = Player.PlayerData.citizenid
    plate = NormalizePlate(plate)
    local normalized = SanitizeTruckDisplayName(customName)

    local affected = MySQL.update.await(
        'UPDATE trucking_owned_trucks SET custom_name = ? WHERE plate = ? AND citizenid = ?',
        { normalized, plate, citizenid }
    )
    if not affected or affected < 1 then
        return cb(false, 'Truck not found')
    end
    cb(true, normalized)
end)

-- Complete Delivery
QBCore.Functions.CreateCallback('trucking:server:completeDelivery', function(source, cb, jobId, payment)
    local Player = QBCore.Functions.GetPlayer(source)
    if not Player then return cb(false) end
    
    local citizenid = Player.PlayerData.citizenid
    
    -- Add payment to trucking account
    MySQL.query('UPDATE trucking_accounts SET balance = balance + ? WHERE citizenid = ?', {payment, citizenid})
    
    cb(true)
end)

-- Repair body (deformation only) — engine column untouched; use a mechanic / other script for engine.
QBCore.Functions.CreateCallback('trucking:server:repairTruck', function(source, cb, plate)
    local Player = QBCore.Functions.GetPlayer(source)
    if not Player then return cb(false, 'Player not found') end
    
    local citizenid = Player.PlayerData.citizenid
    plate = NormalizePlate(plate)
    
    local truck = MySQL.query.await('SELECT body FROM trucking_owned_trucks WHERE plate = ? AND citizenid = ?', {plate, citizenid})
    
    if not truck or not truck[1] then
        return cb(false, 'Truck not found')
    end
    
    local bod = HudAlignedVehicleHealthStorage(truck[1].body)
    local bodyDamage = math.max(0, 1000 - bod)
    
    if bodyDamage == 0 then
        return cb(false, 'Body has no deformation to repair')
    end
    
    local damagePercent = (bodyDamage / 1000) * 100
    local repairCost = math.ceil(damagePercent * (Config.BodyRepairCostPerPercent or 50))
    
    if Player.PlayerData.money.bank < repairCost then
        return cb(false, 'Insufficient funds. Repair cost: $' .. repairCost)
    end
    
    Player.Functions.RemoveMoney('bank', repairCost, 'trucking-truck-body-repair')
    
    local row = MySQL.query.await('SELECT mods FROM trucking_owned_trucks WHERE plate = ? AND citizenid = ?', { plate, citizenid })
    local modsJson = row and row[1] and row[1].mods
    local newMods = MergeTruckModsJson(modsJson, PristineBodyVisualModsPatch())
    MySQL.update('UPDATE trucking_owned_trucks SET body = 1000, mods = ? WHERE plate = ? AND citizenid = ?', {
        newMods,
        plate,
        citizenid
    })
    
    cb(true, 'Body repaired', repairCost)
end)

-- Repair engine (vehicle engine health only — body column untouched)
QBCore.Functions.CreateCallback('trucking:server:repairEngine', function(source, cb, plate)
    local Player = QBCore.Functions.GetPlayer(source)
    if not Player then return cb(false, 'Player not found') end
    
    local citizenid = Player.PlayerData.citizenid
    plate = NormalizePlate(plate)
    
    local truck = MySQL.query.await('SELECT engine FROM trucking_owned_trucks WHERE plate = ? AND citizenid = ?', {plate, citizenid})
    
    if not truck or not truck[1] then
        return cb(false, 'Truck not found')
    end
    
    local eng = HudAlignedVehicleHealthStorage(truck[1].engine)
    local engineDamage = math.max(0, 1000 - eng)
    
    if engineDamage == 0 then
        local fullFee = tonumber(Config.EngineRepairWhenDbFullFee) or 0
        if fullFee > 0 and Player.PlayerData.money.bank < fullFee then
            return cb(false, 'Insufficient funds. Sync cost: $' .. fullFee)
        end
        if fullFee > 0 then
            Player.Functions.RemoveMoney('bank', fullFee, 'trucking-truck-engine-sync')
        end
        local row = MySQL.query.await('SELECT mods FROM trucking_owned_trucks WHERE plate = ? AND citizenid = ?', { plate, citizenid })
        local modsJson = row and row[1] and row[1].mods
        local newMods = MergeTruckModsJson(modsJson, { engineHealth = 1000.0, tankHealth = 1000.0 })
        MySQL.update('UPDATE trucking_owned_trucks SET mods = ? WHERE plate = ? AND citizenid = ?', { newMods, plate, citizenid })
        return cb(true, 'Engine synced', fullFee)
    end
    
    local damagePercent = (engineDamage / 1000) * 100
    local repairCost = math.ceil(damagePercent * (Config.EngineRepairCostPerPercent or 50))
    
    if Player.PlayerData.money.bank < repairCost then
        return cb(false, 'Insufficient funds. Repair cost: $' .. repairCost)
    end
    
    Player.Functions.RemoveMoney('bank', repairCost, 'trucking-truck-engine-repair')
    
    local row = MySQL.query.await('SELECT mods FROM trucking_owned_trucks WHERE plate = ? AND citizenid = ?', { plate, citizenid })
    local modsJson = row and row[1] and row[1].mods
    local newMods = MergeTruckModsJson(modsJson, { engineHealth = 1000.0, tankHealth = 1000.0 })
    MySQL.update('UPDATE trucking_owned_trucks SET engine = 1000, mods = ? WHERE plate = ? AND citizenid = ?', {
        newMods,
        plate,
        citizenid
    })
    
    cb(true, 'Engine repaired', repairCost)
end)

-- Generate Unique Plate
function GeneratePlate()
    local plate = 'TRK'..math.random(1000, 9999)
    local result = MySQL.query.await('SELECT plate FROM trucking_owned_trucks WHERE plate = ?', {plate})
    if result and result[1] then
        return GeneratePlate()
    end
    return plate
end