local QBCore = exports['qb-core']:GetCoreObject()

local rodEquipped = false
local isCasting = false
local inMinigame = false
local castAnimPlaying = false
local rodProp = nil
local biteToken = 0
local equippedRodItem = nil
local lastBaitItem = nil
local lastRodDef = nil -- enriched rod stats from server (includes level bonuses)
local minigameToken = 0

local function getRodDef(item)
    if not item or not Config.Rods then return nil end
    for i = 1, #Config.Rods do
        if Config.Rods[i].item == item then
            return Config.Rods[i]
        end
    end
end

local function getBaitDef(item)
    if not item or not Config.Baits then return nil end
    for i = 1, #Config.Baits do
        if Config.Baits[i].item == item then
            return Config.Baits[i]
        end
    end
end

local function mapNotifyType(ntype)
    ntype = ntype or 'info'
    if ntype == 'primary' or ntype == 'inform' then return 'info' end
    if ntype == 'warning' then return 'warn' end
    return ntype
end

local function notify(msg, ntype, length, options)
    ntype = mapNotifyType(ntype)
    if GetResourceState('RxNotify') == 'started' then
        exports['RxNotify']:Notify(nil, msg, ntype, length, options)
        return
    end
    QBCore.Functions.Notify(msg, ntype, length)
end

local function deleteRodProp()
    if rodProp and DoesEntityExist(rodProp) then
        DeleteEntity(rodProp)
    end
    rodProp = nil
end

local function loadAnimDict(dict)
    if HasAnimDictLoaded(dict) then return true end
    RequestAnimDict(dict)
    local timeout = GetGameTimer() + 5000
    while not HasAnimDictLoaded(dict) do
        if GetGameTimer() > timeout then return false end
        Wait(10)
    end
    return true
end

local function attachRodProp()
    local ped = PlayerPedId()
    local attach = Config.RodAttach or {}
    local bone = Config.RodBone or 60309
    local boneIndex = GetPedBoneIndex(ped, bone)

    if rodProp and DoesEntityExist(rodProp) then
        if IsEntityAttachedToEntity(rodProp, ped) then
            return true
        end
        AttachEntityToEntity(
            rodProp,
            ped,
            boneIndex,
            attach.x or 0.0, attach.y or 0.0, attach.z or 0.0,
            attach.rx or 0.0, attach.ry or 0.0, attach.rz or 0.0,
            true, true, false, true, 1, true
        )
        return true
    end

    local model = Config.RodProp
    RequestModel(model)
    local timeout = GetGameTimer() + 5000
    while not HasModelLoaded(model) do
        if GetGameTimer() > timeout then return false end
        Wait(10)
    end

    local coords = GetEntityCoords(ped)
    rodProp = CreateObject(model, coords.x, coords.y, coords.z, true, true, false)
    AttachEntityToEntity(
        rodProp,
        ped,
        boneIndex,
        attach.x or 0.0, attach.y or 0.0, attach.z or 0.0,
        attach.rx or 0.0, attach.ry or 0.0, attach.rz or 0.0,
        true, true, false, true, 1, true
    )
    SetModelAsNoLongerNeeded(model)
    return true
end

local function isPlayingFishingIdle(ped)
    return IsEntityPlayingAnim(ped, Config.AnimDict, Config.AnimName, 3)
end

local function preloadFishingAnims()
    loadAnimDict(Config.AnimDict)
    local cast = Config.CastAnim
    if cast and cast.dict then
        loadAnimDict(cast.dict)
    end
end

local function playIdleFishingAnim()
    if castAnimPlaying then return end

    local ped = PlayerPedId()
    if not attachRodProp() then return end
    if not loadAnimDict(Config.AnimDict) then return end
    if not isPlayingFishingIdle(ped) then
        TaskPlayAnim(
            ped,
            Config.AnimDict,
            Config.AnimName,
            2.0, 2.0,
            -1,
            1, 0.0,
            false, false, false
        )
    end
end

local function stopFishingAnim()
    local ped = PlayerPedId()
    ClearPedTasks(ped)
    deleteRodProp()
end

--- Cast swing — same rod prop, uses a visible forehand motion over the fishing idle.
local function playCastAnim()
    if not rodEquipped then return end

    castAnimPlaying = true
    local ped = PlayerPedId()
    if not attachRodProp() then
        castAnimPlaying = false
        return
    end

    local cast = Config.CastAnim or {}
    local dict = cast.dict or 'mini@tennis'
    local name = cast.name or 'forehand_bs_hi'
    if not loadAnimDict(dict) then
        castAnimPlaying = false
        return
    end

    StopAnimTask(ped, Config.AnimDict, Config.AnimName, 1.0)
    ClearPedSecondaryTask(ped)

    local duration = tonumber(cast.duration) or 1600

    TaskPlayAnim(
        ped,
        dict,
        name,
        cast.blendIn or 3.0,
        cast.blendOut or 3.0,
        duration,
        cast.flag or 0,
        0.0,
        false, false, false
    )

    local endAt = GetGameTimer() + duration
    while GetGameTimer() < endAt do
        if not rodEquipped then
            castAnimPlaying = false
            return
        end

        if rodProp and DoesEntityExist(rodProp) and not IsEntityAttachedToEntity(rodProp, ped) then
            attachRodProp()
        end

        Wait(0)
    end

    castAnimPlaying = false

    if rodEquipped then
        playIdleFishingAnim()
    end
end

--- Returns true if player is standing near / in shallow water (not swimming / falling).
local function canFishHere()
    local ped = PlayerPedId()

    if IsPedInAnyVehicle(ped, false) then
        return false, 'You cannot fish from a vehicle.'
    end
    if IsPedSwimming(ped) or IsPedSwimmingUnderWater(ped) then
        return false, 'You need to be standing, not swimming.'
    end
    if IsPedFalling(ped) or IsPedRagdoll(ped) or IsPedJumping(ped) then
        return false, 'You need to be standing still to fish.'
    end
    if not IsPedOnFoot(ped) then
        return false, 'You need to be on foot to fish.'
    end

    local coords = GetEntityCoords(ped)

    -- Standing in shallow water is allowed (as long as not swimming).
    if IsEntityInWater(ped) then
        return true
    end

    local heading = GetEntityHeading(ped)
    local rad = math.rad(heading)
    local forward = vector3(-math.sin(rad), math.cos(rad), 0.0)
    local probes = {
        coords,
        coords + forward * 1.5,
        coords + forward * 3.0,
        coords + forward * 4.5,
        coords + vector3(2.0, 0.0, 0.0),
        coords + vector3(-2.0, 0.0, 0.0),
        coords + vector3(0.0, 2.0, 0.0),
        coords + vector3(0.0, -2.0, 0.0),
    }

    for i = 1, #probes do
        local p = probes[i]
        local fromZ = coords.z + 5.0
        local toZ = coords.z - 10.0

        -- Primary: probe against water surface
        local hit = TestProbeAgainstWater(p.x, p.y, fromZ, p.x, p.y, toZ)
        if hit then
            local flat = #(vector2(coords.x, coords.y) - vector2(p.x, p.y))
            if flat <= Config.MaxWaterDistance + 2.5 then
                return true
            end
        end

        -- Fallback: water height at this point
        local waterZ = select(2, GetWaterHeight(p.x, p.y, coords.z))
        if not waterZ then
            local maybeHeight = GetWaterHeight(p.x, p.y, coords.z)
            if type(maybeHeight) == 'number' and maybeHeight ~= 0 then
                waterZ = maybeHeight
            end
        end

        if waterZ and type(waterZ) == 'number' then
            local flat = #(vector2(coords.x, coords.y) - vector2(p.x, p.y))
            if flat <= Config.MaxWaterDistance + 2.5 and math.abs(coords.z - waterZ) <= Config.MaxWaterDistance + 2.5 then
                return true
            end
        end
    end

    return false, 'You need to be near water to fish.'
end

local function unequipRod(silent)
    biteToken = biteToken + 1
    isCasting = false
    inMinigame = false
    castAnimPlaying = false
    rodEquipped = false
    equippedRodItem = nil
    lastBaitItem = nil
    lastRodDef = nil
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'hide' })
    stopFishingAnim()
    deleteRodProp()
    TriggerServerEvent('aq-fishing:server:stop')
    if not silent then
        notify('You put your fishing rod away.', 'primary')
    end
end

local function equipRod()
    local ok, reason = canFishHere()
    if not ok then
        notify(reason, 'error')
        return
    end

    rodEquipped = true
    preloadFishingAnims()
    playIdleFishingAnim()
    TriggerServerEvent('aq-fishing:server:requestCatchLimit')
end

local function openMinigame(data)
    if not rodEquipped then return end
    minigameToken = minigameToken + 1
    inMinigame = true
    SetNuiFocus(true, false)
    SendNUIMessage({
        action = 'start',
        zoneWidth = data and data.zoneWidth,
        passDuration = data and data.passDuration,
        maxPasses = data and data.maxPasses,
        checksNeeded = data and data.checksNeeded,
        isRare = data and data.isRare,
    })
end

--- Start a cast: wait for bite, then open minigame.
local function startCast(fromAuto, rodDef, baitItem)
    if not rodEquipped or isCasting or inMinigame then return end

    local ok, reason = canFishHere()
    if not ok then
        notify(reason, 'error')
        if not fromAuto then return end
        unequipRod(true)
        return
    end

    rodDef = rodDef or lastRodDef or getRodDef(equippedRodItem)
    if rodDef then lastRodDef = rodDef end
    if baitItem then lastBaitItem = baitItem end

    isCasting = true
    biteToken = biteToken + 1
    local myToken = biteToken

    local biteMult = (rodDef and rodDef.biteTimeMult) or 1.0
    local waitMs = math.random(Config.BiteTimeMin * 1000, Config.BiteTimeMax * 1000) * biteMult

    CreateThread(function()
        playCastAnim()

        if myToken ~= biteToken or not rodEquipped then
            isCasting = false
            return
        end

        local endAt = GetGameTimer() + waitMs
        while GetGameTimer() < endAt do
            if myToken ~= biteToken or not rodEquipped then
                isCasting = false
                return
            end

            local stillOk = canFishHere()
            if not stillOk then
                notify('You moved away from the water.', 'error')
                unequipRod(true)
                return
            end

            -- Keep idle fishing pose alive if interrupted (not during cast swing)
            local ped = PlayerPedId()
            if not castAnimPlaying and not isPlayingFishingIdle(ped) and not inMinigame then
                playIdleFishingAnim()
            end

            Wait(250)
        end

        if myToken ~= biteToken or not rodEquipped then
            isCasting = false
            return
        end

        isCasting = false
        inMinigame = true
        minigameToken = minigameToken + 1
        local myMinigame = minigameToken

        TriggerServerEvent('aq-fishing:server:prepareCatch')

        -- If the server response is lost, open a local fallback so fishing isn't soft-locked
        SetTimeout(800, function()
            if myMinigame ~= minigameToken or not inMinigame or not rodEquipped then return end
            -- startMinigame event increments token via openMinigame; if still waiting, open fallback
            local zoneWidth = (Config.Minigame.zoneWidth or 0.08) + ((rodDef and rodDef.zoneBonus) or 0.0)
            local minDur = Config.Minigame.passDurationMin or 850
            local maxDur = Config.Minigame.passDurationMax or 2600
            if maxDur < minDur then maxDur = minDur end
            openMinigame({
                zoneWidth = zoneWidth,
                passDuration = math.random(math.floor(minDur), math.floor(maxDur)),
                maxPasses = Config.Minigame.maxPasses or 3,
                checksNeeded = 1,
                isRare = false,
            })
        end)
    end)
end

RegisterNetEvent('aq-fishing:client:startMinigame', function(data)
    openMinigame(data)
end)

RegisterNetEvent('aq-fishing:client:levelUp', function()
    local sound = Config.LevelUpSound or {}
    PlaySoundFrontend(-1, sound.name or 'Mission_Pass_Notify', sound.set or 'DLC_HEISTS_GENERAL_FRONTEND_SOUNDS', true)
    SendNUIMessage({ action = 'levelup' })
end)

-- Rod item use
RegisterNetEvent('aq-fishing:client:useRod', function(rodItem)
    if inMinigame then return end

    if rodEquipped and equippedRodItem == rodItem then
        unequipRod(false)
        return
    end

    if rodEquipped then
        unequipRod(true)
    end

    if isCasting then return end

    if not getRodDef(rodItem) then return end
    equippedRodItem = rodItem
    equipRod()
end)

-- Bait item use → cast
RegisterNetEvent('aq-fishing:client:useBait', function(baitItem)
    if inMinigame or isCasting then
        notify('You are already fishing.', 'error')
        return
    end

    if not rodEquipped or not equippedRodItem then
        notify('Equip your fishing rod first.', 'error')
        return
    end

    if not getBaitDef(baitItem) then return end

    local ok, reason = canFishHere()
    if not ok then
        notify(reason, 'error')
        return
    end

    lastBaitItem = baitItem
    TriggerServerEvent('aq-fishing:server:tryCast', equippedRodItem, baitItem)
end)

RegisterNetEvent('aq-fishing:client:catchLimit', function(remaining, max, level, xp, xpNeeded, maxLevel)
    if remaining ~= nil and max ~= nil then
        notify(('You can catch %s more fish today (%s/%s).'):format(remaining, max - remaining, max), 'info')
    end

    if level ~= nil then
        if maxLevel and level >= maxLevel then
            notify(('Fishing level %s/%s (MAX)'):format(level, maxLevel), 'success')
        elseif xpNeeded then
            notify(('Fishing level %s — %s/%s XP'):format(level, xp or 0, xpNeeded), 'info')
        else
            notify(('Fishing level %s'):format(level), 'info')
        end
    end
end)

RegisterNetEvent('aq-fishing:client:castAllowed', function(rodItem, baitItem, rodDef)
    equippedRodItem = rodItem
    lastBaitItem = baitItem
    lastRodDef = rodDef
    startCast(false, rodDef, baitItem)
end)

RegisterNetEvent('aq-fishing:client:catchResult', function(success, fishLabel, baitTaken, canAutoCast, isRare, limitReached, remaining, rodItem, nextBait, xpGain, level, xp, xpNeeded, enrichedRod)
    if enrichedRod then
        lastRodDef = enrichedRod
    end

    if limitReached then
        notify('You have reached your daily fishing limit. Come back after the reset.', 'error')
        if rodEquipped then
            unequipRod(true)
        end
        return
    end

    if success then
        if isRare then
            notify(('RARE CATCH! You have caught a %s'):format(fishLabel or 'fish'), 'success', 5000, { confetti = true })
        else
            notify(('You have caught a %s'):format(fishLabel or 'fish'), 'success')
        end

        if xpGain and xpGain > 0 then
            if level and xpNeeded then
                notify(('+%s XP (Lv %s — %s/%s)'):format(xpGain, level, xp or 0, xpNeeded), 'info')
            else
                notify(('+%s XP'):format(xpGain), 'info')
            end
        end

        if remaining ~= nil then
            notify(('Daily catches remaining: %s'):format(remaining), 'info')
        end

        if canAutoCast and rodEquipped then
            Wait(800)
            if rodEquipped and not inMinigame and not isCasting then
                startCast(true, lastRodDef or getRodDef(rodItem or equippedRodItem), nextBait or lastBaitItem)
            end
        elseif not canAutoCast and remaining == 0 then
            notify('You have reached your daily fishing limit.', 'error')
        elseif not canAutoCast then
            notify('You need more bait to keep fishing.', 'error')
        end
    else
        if baitTaken then
            notify('The fish got away and took your bait.', 'error')
        else
            notify('The fish got away.', 'error')
        end
    end
end)

-- NUI callbacks
RegisterNUICallback('minigameResult', function(data, cb)
    cb('ok')
    if not inMinigame then return end

    inMinigame = false
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'hide' })

    local success = data and data.success == true
    TriggerServerEvent('aq-fishing:server:minigameResult', success)

    if rodEquipped then
        playIdleFishingAnim()
    end
end)

RegisterNUICallback('minigameCancel', function(_, cb)
    cb('ok')
    if not inMinigame then return end
    inMinigame = false
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'hide' })
    TriggerServerEvent('aq-fishing:server:minigameResult', false)
    if rodEquipped then
        playIdleFishingAnim()
    end
end)

-- Cancel key / cleanup
CreateThread(function()
    while true do
        if rodEquipped and not inMinigame then
            if IsControlJustPressed(0, Config.CancelKey) then
                unequipRod(false)
            end
            Wait(0)
        else
            Wait(500)
        end
    end
end)

AddEventHandler('QBCore:Client:OnPlayerUnload', function()
    if rodEquipped or isCasting or inMinigame then
        unequipRod(true)
    end
end)

-----------------------------------------------------------------------------------------------
-- Fish Market / sell point
-----------------------------------------------------------------------------------------------

local sellPed = nil
local sellBlip = nil

local function openSellMenu()
    local options = {
        {
            title = 'Sell all fish',
            description = 'Sell every fish in your bag at market price',
            icon = 'fas fa-money-bill-wave',
            onSelect = function()
                TriggerServerEvent('aq-fishing:server:sellAll')
            end,
        },
        {
            title = 'Market prices',
            description = 'See what each fish is worth',
            icon = 'fas fa-tags',
            onSelect = function()
                local priceOpts = {}
                for _, list in ipairs({ Config.Fish, Config.RareFish }) do
                    if list then
                        for i = 1, #list do
                            local f = list[i]
                            priceOpts[#priceOpts + 1] = {
                                title = f.label,
                                description = ('$%s each'):format(f.price or 0),
                                icon = 'fas fa-fish',
                            }
                        end
                    end
                end
                lib.registerContext({ id = 'aquilla_fish_prices', title = 'Market Prices', menu = 'aquilla_fish_sell', options = priceOpts })
                lib.showContext('aquilla_fish_prices')
            end,
        },
    }

    lib.registerContext({ id = 'aquilla_fish_sell', title = 'Fish Market', options = options })
    lib.showContext('aquilla_fish_sell')
end

RegisterNetEvent('aq-fishing:client:openSell', function()
    openSellMenu()
end)

local function setupSellPoint()
    local cfg = Config.SellPoint
    if not cfg or not cfg.enabled then return end

    RequestModel(cfg.ped)
    local timeout = GetGameTimer() + 5000
    while not HasModelLoaded(cfg.ped) do
        if GetGameTimer() > timeout then return end
        Wait(10)
    end

    sellPed = CreatePed(0, cfg.ped, cfg.coords.x, cfg.coords.y, cfg.coords.z - 1.0, cfg.coords.w, false, true)
    SetEntityInvincible(sellPed, true)
    SetBlockingOfNonTemporaryEvents(sellPed, true)
    FreezeEntityPosition(sellPed, true)
    SetModelAsNoLongerNeeded(cfg.ped)

    if cfg.scenario then
        TaskStartScenarioInPlace(sellPed, cfg.scenario, 0, true)
    end

    exports['qb-target']:AddTargetEntity(sellPed, {
        options = {
            {
                type = 'client',
                event = 'aq-fishing:client:openSell',
                icon = cfg.targetIcon or 'fas fa-fish',
                label = cfg.targetLabel or 'Sell Fish',
            },
        },
        distance = cfg.targetDistance or 2.5,
    })

    if cfg.blip and cfg.blip.enabled then
        sellBlip = AddBlipForCoord(cfg.coords.x, cfg.coords.y, cfg.coords.z)
        SetBlipSprite(sellBlip, cfg.blip.sprite or 356)
        SetBlipColour(sellBlip, cfg.blip.color or 3)
        SetBlipScale(sellBlip, cfg.blip.scale or 0.8)
        SetBlipAsShortRange(sellBlip, true)
        BeginTextCommandSetBlipName('STRING')
        AddTextComponentString(cfg.blip.label or 'Fish Market')
        EndTextCommandSetBlipName(sellBlip)
    end
end

CreateThread(function()
    Wait(1000)
    setupSellPoint()
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    SetNuiFocus(false, false)
    stopFishingAnim()
    deleteRodProp()
    if sellPed and DoesEntityExist(sellPed) then
        DeleteEntity(sellPed)
    end
    if sellBlip then
        RemoveBlip(sellBlip)
    end
end)
