local QBCore = exports['qb-core']:GetCoreObject()
local currentTruck = nil
--- DB row id for the truck currently spawned from the computer (for sell / UI guard).
local currentSpawnedTruckDbId = nil
local currentTrailer = nil
local activeJob = nil
local trailerInitialHealth = 1000.0
local deliveryBlip = nil
local activeDeliveryTargetPos = nil
local activeDeliveryTargetHeading = nil
local activeDeliveryCompletionDistance = nil
local isCompletingDelivery = false
local debugTrailerEntities = {}
local SetActiveDeliveryTarget
local GetPlayerDeliveryVehicleHeading
local function TrimPlate(s)
    if not s then return '' end
    return (tostring(s):gsub('^%s+', ''):gsub('%s+$', ''))
end

--- Spawn bay list (supports legacy single `Config.TruckSpawnLocation`).
local function GetTruckSpawnLocations()
    local list = Config.TruckSpawnLocations
    if type(list) == 'table' and #list > 0 then
        return list
    end
    if Config.TruckSpawnLocation then
        return { Config.TruckSpawnLocation }
    end
    return {}
end

--- True if no other vehicle occupies the bay (2D radius + Z band).
local function IsSpawnBayClearAt(pos, excludeVehicle, hRadius, zTol)
    hRadius = tonumber(hRadius) or 6.0
    zTol = tonumber(zTol) or 4.0
    local cx, cy, cz = pos.x + 0.0, pos.y + 0.0, pos.z + 0.0
    local r2 = hRadius * hRadius

    if IsAnyVehicleNearPoint(cx, cy, cz, hRadius + 0.75) then
        local closest = GetClosestVehicle(cx, cy, cz, hRadius + 1.25, 0, 70)
        if closest and closest ~= 0 and DoesEntityExist(closest) and closest ~= excludeVehicle then
            local vc = GetEntityCoords(closest)
            local dx, dy = vc.x - cx, vc.y - cy
            if (dx * dx + dy * dy) < r2 and math.abs(vc.z - cz) < (zTol + 1.0) then
                return false
            end
        end
    end

    for _, veh in ipairs(GetGamePool('CVehicle')) do
        if veh ~= 0 and veh ~= excludeVehicle and DoesEntityExist(veh) then
            local vc = GetEntityCoords(veh)
            local dx, dy = vc.x - cx, vc.y - cy
            if (dx * dx + dy * dy) < r2 and math.abs(vc.z - cz) < zTol then
                return false
            end
        end
    end
    return true
end

local function PickClearSpawnBay(bays, excludeVehicle, hRadius, zTol)
    if #bays == 0 then return nil end
    local order = {}
    for i = 1, #bays do
        order[i] = i
    end
    for i = #order, 2, -1 do
        local j = math.random(i)
        order[i], order[j] = order[j], order[i]
    end
    for k = 1, #order do
        local pos = bays[order[k]]
        if IsSpawnBayClearAt(pos, excludeVehicle, hRadius, zTol) then
            return pos
        end
    end
    return nil
end

--- Picks a free bay; random order reduces two players grabbing the same slot every time.
local function PickClearTruckSpawnBay(excludeVehicle)
    return PickClearSpawnBay(GetTruckSpawnLocations(), excludeVehicle, Config.TruckSpawnClearRadius or 6.0, Config.TruckSpawnClearHeight or 4.0)
end

--- Final overlap safety after spawn; true if another vehicle is within bay radius.
local function IsVehicleOverlappingNearby(veh, hRadius, zTol)
    if not veh or veh == 0 or not DoesEntityExist(veh) then return false end
    hRadius = tonumber(hRadius) or 6.0
    zTol = tonumber(zTol) or 4.0
    local c = GetEntityCoords(veh)
    local r2 = hRadius * hRadius
    for _, other in ipairs(GetGamePool('CVehicle')) do
        if other ~= 0 and other ~= veh and DoesEntityExist(other) then
            local oc = GetEntityCoords(other)
            local dx, dy = oc.x - c.x, oc.y - c.y
            if (dx * dx + dy * dy) < r2 and math.abs(oc.z - c.z) < zTol then
                return true
            end
        end
    end
    return false
end

local function IsSpawnedTruckOverlapping(veh)
    return IsVehicleOverlappingNearby(veh, Config.TruckSpawnClearRadius or 6.0, Config.TruckSpawnClearHeight or 4.0)
end

local function GetTrailerSpawnLocations()
    local list = Config.TrailerSpawnLocations
    if type(list) == 'table' and #list > 0 then
        return list
    end
    if Config.TrailerSpawnLocation then
        return { Config.TrailerSpawnLocation }
    end
    return {}
end

local function IsTrailerSpawnBayClear(pos, excludeVehicle)
    return IsSpawnBayClearAt(pos, excludeVehicle, Config.TrailerSpawnClearRadius or 8.0, Config.TrailerSpawnClearHeight or 5.0)
end

local function PickClearTrailerSpawnBay(excludeVehicle)
    return PickClearSpawnBay(GetTrailerSpawnLocations(), excludeVehicle, Config.TrailerSpawnClearRadius or 8.0, Config.TrailerSpawnClearHeight or 5.0)
end

local function IsSpawnedTrailerOverlapping(veh)
    return IsVehicleOverlappingNearby(veh, Config.TrailerSpawnClearRadius or 8.0, Config.TrailerSpawnClearHeight or 5.0)
end

--- One park zone per truck spawn bay (same xyz as Config.TruckSpawnLocations), or manual Config.GarageZones.
local function GetGarageZones()
    if Config.GarageZonesUseTruckSpawnBays ~= false then
        local spawns = Config.TruckSpawnLocations
        if type(spawns) == 'table' and #spawns > 0 then
            local r = tonumber(Config.GarageBayRadius) or tonumber(Config.TruckSpawnClearRadius) or 6.0
            local marker = Config.GarageBayMarker
            if type(marker) ~= 'table' or not marker.type then
                marker = {
                    type = 39,
                    size = { x = 3.0, y = 3.0, z = 3.0 },
                    color = { r = 255, g = 0, b = 0, a = 100 },
                    rotation = { x = 0.0, y = 0.0, z = 0.0 },
                    rotate = true,
                }
            end
            local zones = {}
            for i = 1, #spawns do
                local v = spawns[i]
                if v then
                    zones[#zones + 1] = {
                        coords = vector3(v.x + 0.0, v.y + 0.0, v.z + 0.0),
                        radius = r,
                        marker = marker,
                    }
                end
            end
            if #zones > 0 then
                return zones
            end
        end
    end
    local list = Config.GarageZones
    if type(list) == 'table' and #list > 0 then
        return list
    end
    if Config.GarageZone and Config.GarageZone.coords then
        return { Config.GarageZone }
    end
    return {}
end

local function ClearDebugTrailers()
    for i = #debugTrailerEntities, 1, -1 do
        local veh = debugTrailerEntities[i]
        if veh and veh ~= 0 and DoesEntityExist(veh) then
            DeleteEntity(veh)
        end
        debugTrailerEntities[i] = nil
    end
end

--- qb-hud uses GetVehicleEngineHealth(veh)/10 (~0–100). Persist engine/body/tank as round(that)*10 on the 0–1000 native scale so DB matches the HUD percentage grid.
local function NativeHealthToHudAlignedStorage(nativeHealth)
    local h = nativeHealth + 0.0
    if h ~= h then
        h = 0.0
    end
    local stepped = math.floor((h / 10.0) + 0.5) * 10
    return math.max(0, math.min(1000, stepped))
end

--- Re-apply engine health many times; some vehicle scripts overwrite SetVehicleEngineHealth briefly after spawn/repair.
local function PulseVehicleEngineHealth(vehicle, targetHealth, intervalMs, count)
    if not vehicle or vehicle == 0 or not DoesEntityExist(vehicle) then return end
    targetHealth = tonumber(targetHealth) or 1000.0
    intervalMs = math.max(0, math.floor(tonumber(intervalMs) or 50))
    count = math.max(1, math.floor(tonumber(count) or 40))
    CreateThread(function()
        local veh = vehicle
        for _ = 1, count do
            if not veh or not DoesEntityExist(veh) then return end
            SetVehicleEngineHealth(veh, targetHealth + 0.0)
            Wait(intervalMs)
        end
    end)
end

--- Shallow copy props for SetVehicleProperties without health fields qb-core applies early (engine/body/tank — stale tank causes fuel-leak FX).
local function PropsWithoutHealthFields(props)
    local t = {}
    for k, v in pairs(props) do
        if k ~= 'engineHealth' and k ~= 'bodyHealth' and k ~= 'tankHealth' then
            t[k] = v
        end
    end
    return t
end

--- Script-spawned trucks can keep flags that stop engine/body from moving (HUD stays at 100%). Clear those each time we apply SQL damage.
local function EnsureJobTruckCanTakeWorldDamage(veh)
    if not veh or veh == 0 or not DoesEntityExist(veh) then return end
    SetEntityInvincible(veh, false)
    SetVehicleCanBeVisiblyDamaged(veh, true)
    SetVehicleStrong(veh, false)
    SetVehicleTyresCanBurst(veh, true)
    SetVehicleUndriveable(veh, false)
    pcall(function()
        SetEntityProofs(veh, false, false, false, false, false, false, false, false)
    end)
    -- Globals are missing on some builds; hashes from citizenfx/natives.
    pcall(function()
        Citizen.InvokeNative(0x1760FFA8AB074D66, veh, true) -- SET_ENTITY_CAN_BE_DAMAGED
    end)
    pcall(function()
        Citizen.InvokeNative(0x983765856F2564F9, veh, true) -- SET_VEHICLE_ENGINE_CAN_DEGRADE
    end)
    pcall(function()
        Citizen.InvokeNative(0x59BF8C3D52C92F66, veh, true) -- SET_VEHICLE_CAN_BREAK
    end)
    if type(SetVehicleEngineCanDegrade) == 'function' then
        pcall(function()
            SetVehicleEngineCanDegrade(veh, true)
        end)
    end
end

-- Commercial trucks often lower bodyHealth on hits while engineHealth stays ~1000. Bridge a share of body loss into engine when that happens (toggle in config).
local syntheticLastBody, syntheticLastEngine = nil, nil
local syntheticTrackedVeh = nil

CreateThread(function()
    local interval = 100
    while true do
        Wait(interval)
        if not Config.ApplySyntheticEngineFromBodyDamage then
            syntheticLastBody, syntheticLastEngine, syntheticTrackedVeh = nil, nil, nil
        else
            local tr = currentTruck
            if not tr or tr == 0 or not DoesEntityExist(tr) then
                syntheticLastBody, syntheticLastEngine, syntheticTrackedVeh = nil, nil, nil
            else
                if tr ~= syntheticTrackedVeh then
                    syntheticTrackedVeh = tr
                    syntheticLastBody, syntheticLastEngine = nil, nil
                end
                local body = GetVehicleBodyHealth(tr)
                local eng = GetVehicleEngineHealth(tr)
                if body ~= body then body = 1000.0 end
                if eng ~= eng then eng = 1000.0 end
                if syntheticLastBody and syntheticLastEngine then
                    local bodyLost = syntheticLastBody - body
                    local engLost = syntheticLastEngine - eng
                    local minBody = tonumber(Config.SyntheticMinBodyLostPerTick) or 4.0
                    local eps = tonumber(Config.SyntheticEngineUntouchedEpsilon) or 5.0
                    local ratio = tonumber(Config.SyntheticBodyToEngineRatio) or 0.22
                    local floor = tonumber(Config.SyntheticEngineFloor) or 120.0
                    local cap = tonumber(Config.SyntheticMaxEngineDropPerTick) or 120.0
                    if bodyLost >= minBody and engLost < eps then
                        local transfer = math.min(bodyLost * ratio, cap)
                        local target = math.max(floor, eng - transfer)
                        if target < eng - 0.25 then
                            SetVehicleEngineHealth(tr, target + 0.0)
                            eng = target
                        end
                    end
                end
                syntheticLastBody = body
                syntheticLastEngine = eng
            end
        end
    end
end)

--- Full petrol *tank integrity* (native). Low values cause fuel-leak particles even at full fuel %.
--- Fuel *quantity* is persisted separately (`fuel` column / SetVehicleFuelPercent). We do not persist tank damage across garaging — avoids respawning with phantom leaks from saved mods.tankHealth.
local function ApplyPetrolTankHealthFromSpawn(veh)
    SetVehiclePetrolTankHealth(veh, 1000.0)
end

--- Door / tyre / window state from saved props (qb-garages doCarDamage — after SQL engine/body are applied).
local function ApplyVisualDamageFromProps(veh, props)
    if not props or not next(props) then return end
    if props.doorStatus then
        for k, v in pairs(props.doorStatus) do
            if v then SetVehicleDoorBroken(veh, tonumber(k), true) end
        end
    end
    if props.tireBurstState then
        for k, v in pairs(props.tireBurstState) do
            if v then SetVehicleTyreBurst(veh, tonumber(k), true) end
        end
    end
    if props.windowStatus then
        for k, v in pairs(props.windowStatus) do
            if not v then SmashVehicleWindow(veh, tonumber(k)) end
        end
    end
end

--- Body repair: deformation + reattach doors / fix tyres / roll windows (mods JSON alone does not fix the live entity).
local function RestoreTruckBodyVisualsAfterRepair(veh)
    if not veh or veh == 0 or not DoesEntityExist(veh) then return end
    pcall(function()
        SetVehicleDeformationFixed(veh)
    end)
    for doorIndex = 0, 7 do
        pcall(function()
            SetVehicleDoorBroken(veh, doorIndex, false)
        end)
    end
    for tyreIndex = 0, 7 do
        pcall(function()
            SetVehicleTyreBurst(veh, tyreIndex, false, 1000.0)
        end)
    end
    for winIndex = 0, 7 do
        pcall(function()
            RollUpWindow(veh, winIndex)
        end)
    end
    for wheelIndex = 0, 15 do
        pcall(function()
            SetVehicleWheelHealth(veh, wheelIndex, 1000.0)
        end)
    end
    SetVehicleBodyHealth(veh, 1000.0)
end

--- Normalize plate for comparison (GTA / DB spacing differs).
local function PlatesMatch(a, b)
    if not a or not b then return false end
    return TrimPlate(a) == TrimPlate(b)
end

--- True if `plate` matches the trucking truck currently spawned (must return before computer repairs).
local function IsSpawnedJobTruckPlate(plate)
    if not plate or not currentTruck or currentTruck == 0 or not DoesEntityExist(currentTruck) then
        return false
    end
    return PlatesMatch(GetVehicleNumberPlateText(currentTruck), plate)
end

local NOTIFY_RETURN_BEFORE_SERVICE = 'Please return your truck to repair.'

local function BlockFleetServiceIfTruckOut(plate)
    if IsSpawnedJobTruckPlate(plate) then
        QBCore.Functions.Notify(NOTIFY_RETURN_BEFORE_SERVICE, 'error', Config.NotificationTime)
        return true
    end
    return false
end

--- Fuel 0-100 for DB/UI; tries common fuel resources then state then native level.
local function GetVehicleFuelPercent(vehicle)
    if not vehicle or vehicle == 0 or not DoesEntityExist(vehicle) then return 100 end
    local ent = Entity(vehicle)
    if ent and ent.state then
        local s = ent.state.fuel
        if type(s) == 'number' and s >= 0 then
            if s <= 1.01 then return math.max(0, math.min(100, math.floor(s * 100 + 0.5))) end
            return math.max(0, math.min(100, math.floor(s + 0.5)))
        end
    end
    if GetResourceState('LegacyFuel') == 'started' then
        local ok, f = pcall(function() return exports['LegacyFuel']:GetFuel(vehicle) end)
        if ok and type(f) == 'number' then
            return math.max(0, math.min(100, math.floor(f + 0.5)))
        end
    end
    if GetResourceState('cdn-fuel') == 'started' then
        local ok, f = pcall(function() return exports['cdn-fuel']:GetFuel(vehicle) end)
        if ok and type(f) == 'number' then
            return math.max(0, math.min(100, math.floor(f + 0.5)))
        end
    end
    if GetResourceState('ox_fuel') == 'started' then
        local ok, f = pcall(function() return exports.ox_fuel:GetFuel(vehicle) end)
        if ok and type(f) == 'number' then
            if f <= 1.01 then return math.max(0, math.min(100, math.floor(f * 100 + 0.5))) end
            return math.max(0, math.min(100, math.floor(f + 0.5)))
        end
    end
    local level = GetVehicleFuelLevel(vehicle)
    if level and level > 0 then
        if level <= 1.01 then
            return math.max(0, math.min(100, math.floor(level * 100 + 0.5)))
        end
        return math.max(0, math.min(100, math.floor(level + 0.5)))
    end
    return 100
end

local function SetVehicleFuelPercent(vehicle, percent)
    if not vehicle or vehicle == 0 or not DoesEntityExist(vehicle) then return end
    percent = math.max(0, math.min(100, math.floor(tonumber(percent) or 100)))
    if GetResourceState('LegacyFuel') == 'started' then
        pcall(function() exports['LegacyFuel']:SetFuel(vehicle, percent + 0.0) end)
        return
    end
    if GetResourceState('cdn-fuel') == 'started' then
        pcall(function() exports['cdn-fuel']:SetFuel(vehicle, percent + 0.0) end)
        return
    end
    if GetResourceState('ox_fuel') == 'started' then
        pcall(function() exports['ox_fuel']:SetFuel(vehicle, percent + 0.0) end)
        return
    end
    local ent = Entity(vehicle)
    if ent and ent.state then
        pcall(function() ent.state:set('fuel', percent, true) end)
    end
    pcall(function() SetVehicleFuelLevel(vehicle, percent / 100.0) end)
end

--- Prefer routed/navmesh distance when available; fallback to straight-line.
local function GetDeliveryDistanceKm(startPos, endPos)
    if not startPos or not endPos then return 0.0 end
    local straightMeters = #(startPos - endPos)
    local routeMeters = CalculateTravelDistanceBetweenPoints(startPos.x, startPos.y, startPos.z, endPos.x, endPos.y, endPos.z)

    local meters = straightMeters
    if routeMeters and routeMeters >= 0 then
        -- Navmesh can occasionally return garbage outliers (e.g. ~100km) for some points.
        -- Accept only plausible route distances; otherwise keep straight-line.
        local maxReasonableRoute = math.max(3000.0, straightMeters * 4.0)
        if routeMeters >= straightMeters and routeMeters <= maxReasonableRoute then
            meters = routeMeters
        end
    end
    return math.floor(((meters / 1000.0) + 0.00001) * 10) / 10
end

local function GetDeliveryStartPos()
    return (Config.ComputerLocation and Config.ComputerLocation.xyz) or Config.WarehouseLocation
end

local function CalculateDeliveryPayment(distanceKm)
    local payPerTenthKm = tonumber(Config.DeliveryPayPerPointOneKm) or 800
    local tenthsOfKm = math.max(1, math.floor((tonumber(distanceKm) or 0.0) * 10.0 + 0.5))
    return tenthsOfKm * payPerTenthKm
end

local function BuildComputedDelivery(delivery)
    local job = {}
    for key, value in pairs(delivery) do
        job[key] = value
    end

    local startPos = GetDeliveryStartPos()
    if job.location and startPos then
        job.distance = GetDeliveryDistanceKm(startPos, job.location.xyz)
    else
        job.distance = tonumber(job.distance) or 0.0
    end
    job.payment = CalculateDeliveryPayment(job.distance)
    return job
end

local function BuildDeliveriesWithAutoDistance()
    local sourceDeliveries = (JobList and JobList.Deliveries) or {}
    local jobs = {}
    for _, delivery in pairs(sourceDeliveries) do
        jobs[#jobs + 1] = BuildComputedDelivery(delivery)
    end
    return jobs
end

if not JobList then
    print('^1[Trucking ERROR] JobList not loaded!^0')
end

CreateThread(function()
    exports['qb-target']:AddBoxZone('trucking_computer', Config.ComputerLocation.xyz, 1.0, 1.0, {
        name = 'trucking_computer',
        heading = Config.ComputerLocation.w,
        debugPoly = false,
        minZ = Config.ComputerLocation.z - 1,
        maxZ = Config.ComputerLocation.z + 1
    }, {
        options = {{
            type = 'client',
            event = 'trucking:client:openComputer',
            icon = 'fas fa-desktop',
            label = 'Access Trucking Computer'
        }},
        distance = Config.TargetDistance
    })
end)

RegisterNetEvent('trucking:client:openComputer', function()
    QBCore.Functions.TriggerCallback('trucking:server:getPlayerData', function(data)
        local deliveriesWithDistance = BuildDeliveriesWithAutoDistance()
        SetNuiFocus(true, true)
        SendNUIMessage({
            action = 'openUI',
            playerData = data,
            trucks = Config.Trucks,
            deliveries = deliveriesWithDistance,
            bodyRepairCostPerPercent = Config.BodyRepairCostPerPercent,
            engineRepairCostPerPercent = Config.EngineRepairCostPerPercent,
            allowEngineRepairWhenDbShowsFull = Config.AllowEngineRepairWhenDbShowsFull,
            engineRepairWhenDbFullFee = Config.EngineRepairWhenDbFullFee,
            truckSellMultiplier = Config.TruckSellMultiplier
        })
    end)
end)

CreateThread(function()
    while true do
        local sleep = 1000
        local ped = PlayerPedId()
        local coords = GetEntityCoords(ped)
        local zones = GetGarageZones()
        local showedStoreHint = false
        local storeHandled = false

        local zLift = tonumber(Config.GarageMarkerZOffset) or 0.0
        for _, zone in ipairs(zones) do
            if zone and zone.coords and zone.radius and zone.marker then
                local zc = zone.coords
                local dist = #(coords - zc)
                if dist < zone.radius then
                    sleep = 0
                    local m = zone.marker
                    local mz = zc.z + zLift
                    DrawMarker(
                        m.type,
                        zc.x, zc.y, mz,
                        0.0, 0.0, 0.0,
                        m.rotation.x, m.rotation.y, m.rotation.z,
                        m.size.x, m.size.y, m.size.z,
                        m.color.r, m.color.g, m.color.b, m.color.a,
                        false, false, 2, m.rotate, nil, nil, false
                    )
                    if IsPedInAnyVehicle(ped, false) then
                        local veh = GetVehiclePedIsIn(ped, false)
                        if currentTruck and veh == currentTruck then
                            if not showedStoreHint then
                                QBCore.Functions.DrawText3D(zc.x, zc.y, mz + 1.0, '[E] Store Truck')
                                showedStoreHint = true
                            end
                            if not storeHandled and IsControlJustReleased(0, 38) then
                                StoreTruck()
                                storeHandled = true
                            end
                        end
                    end
                end
            end
        end
        Wait(sleep)
    end
end)

RegisterNUICallback('purchaseTruck', function(data, cb)
    cb('ok')
    QBCore.Functions.TriggerCallback('trucking:server:purchaseTruck', function(success, message)
        if success then
            QBCore.Functions.Notify('Truck purchased!', 'success', Config.NotificationTime)
        else
            QBCore.Functions.Notify(message or 'Purchase failed', 'error', Config.NotificationTime)
        end
        SendNUIMessage({action = 'purchaseComplete', success = success})
    end, data.model, data.price)
end)

RegisterNUICallback('spawnTruck', function(data, cb)
    cb('ok')
    QBCore.Functions.TriggerCallback('trucking:server:getTruckData', function(truckData)
        if not truckData then
            QBCore.Functions.Notify('Failed to get truck data', 'error', Config.NotificationTime)
            SendNUIMessage({action = 'spawnResult', success = false})
            return
        end

        local spawnCoords = PickClearTruckSpawnBay(nil)
        if not spawnCoords then
            QBCore.Functions.Notify('All truck bays are blocked — move vehicles and try again.', 'error', Config.NotificationTime)
            SendNUIMessage({action = 'spawnResult', success = false})
            return
        end
        
        QBCore.Functions.SpawnVehicle(truckData.model, function(veh)
            if IsSpawnedTruckOverlapping(veh) then
                DeleteEntity(veh)
                QBCore.Functions.Notify('Spawn blocked: bay became occupied. Try again.', 'error', Config.NotificationTime)
                SendNUIMessage({action = 'spawnResult', success = false})
                return
            end
            currentTruck = veh
            currentSpawnedTruckDbId = tonumber(truckData.id)
            SetVehicleNumberPlateText(veh, truckData.plate)
            SetVehicleHasBeenOwnedByPlayer(veh, true)
            SetEntityAsMissionEntity(veh, true, true)
            
            -- qb-garages pattern: props without engine/body (avoid qb-core re-applying stale JSON health before modEngine runs), then fuel, then SQL stats + visuals.
            local props = {}
            if truckData.mods and truckData.mods ~= '' then
                local ok, decoded = pcall(json.decode, truckData.mods)
                if ok and type(decoded) == 'table' then
                    props = decoded
                end
            end
            local propsForMods = PropsWithoutHealthFields(props)
            QBCore.Functions.SetVehicleProperties(veh, propsForMods)
            SetVehicleFuelPercent(veh, tonumber(truckData.fuel) or 100)
            local engSql = tonumber(truckData.engine) or 1000
            local bodSql = tonumber(truckData.body) or 1000
            local function applySqlDamageAndVisuals()
                if Config.VisuallyDamageTrucks == false then return end
                EnsureJobTruckCanTakeWorldDamage(veh)
                SetVehicleEngineHealth(veh, engSql + 0.0)
                SetVehicleBodyHealth(veh, bodSql + 0.0)
                ApplyPetrolTankHealthFromSpawn(veh)
                ApplyVisualDamageFromProps(veh, props)
            end
            applySqlDamageAndVisuals()
            if Config.ReapplySqlDamageNextFrame ~= false then
                CreateThread(function()
                    Wait(0)
                    if veh and DoesEntityExist(veh) and currentTruck == veh then
                        applySqlDamageAndVisuals()
                    end
                end)
            end
            -- Fuel / qb-core mods can flip damage flags or refresh health shortly after spawn; re-assert without fighting normal crash damage later.
            CreateThread(function()
                Wait(200)
                if veh and DoesEntityExist(veh) and currentTruck == veh then
                    EnsureJobTruckCanTakeWorldDamage(veh)
                    SetVehiclePetrolTankHealth(veh, 1000.0)
                end
            end)
            local reapplyMs = tonumber(Config.ReapplyStoredHealthAfterSpawnMs) or 0
            if reapplyMs > 0 then
                CreateThread(function()
                    Wait(reapplyMs)
                    if veh and DoesEntityExist(veh) and currentTruck == veh and Config.VisuallyDamageTrucks ~= false then
                        EnsureJobTruckCanTakeWorldDamage(veh)
                        SetVehicleEngineHealth(veh, engSql + 0.0)
                        SetVehicleBodyHealth(veh, bodSql + 0.0)
                    end
                end)
            end
            if Config.EngineHealthPulseAfterSpawn then
                PulseVehicleEngineHealth(veh, engSql, Config.EngineHealthPulseIntervalMs, Config.EngineHealthPulseCount)
            end
            
            TriggerServerEvent('trucking:server:giveKeys', truckData.plate)
            QBCore.Functions.Notify('Truck spawned!', 'success', Config.NotificationTime)
            SendNUIMessage({action = 'spawnResult', success = true})
        end, spawnCoords, true)
    end, data.id)
end)

RegisterNUICallback('startDelivery', function(data, cb)
    cb('ok')
    
    if not currentTruck or not DoesEntityExist(currentTruck) then
        QBCore.Functions.Notify('Take out a truck first!', 'error', Config.NotificationTime)
        SendNUIMessage({action = 'deliveryStartResult', success = false})
        return
    end
    
    local job = nil
    for _, delivery in pairs(JobList.Deliveries) do
        if delivery.id == data.jobId then
            job = BuildComputedDelivery(delivery)
            break
        end
    end
    
    if not job then
        SendNUIMessage({action = 'deliveryStartResult', success = false})
        return
    end
    
    local trailerModel = Config.TrailerTypes[job.cargoType] or 'trailers'
    local trailerSpawnCoords = PickClearTrailerSpawnBay(nil)
    if not trailerSpawnCoords then
        QBCore.Functions.Notify('All trailer bays are blocked — move vehicles and try again.', 'error', Config.NotificationTime)
        SendNUIMessage({action = 'deliveryStartResult', success = false})
        return
    end
    QBCore.Functions.SpawnVehicle(trailerModel, function(trailer)
        if IsSpawnedTrailerOverlapping(trailer) then
            DeleteEntity(trailer)
            QBCore.Functions.Notify('Trailer spawn blocked: bay became occupied. Try again.', 'error', Config.NotificationTime)
            SendNUIMessage({action = 'deliveryStartResult', success = false})
            return
        end
        currentTrailer = trailer
        trailerInitialHealth = GetVehicleBodyHealth(trailer)
        SetVehicleHasBeenOwnedByPlayer(trailer, true)
        SetEntityAsMissionEntity(trailer, true, true)
        activeJob = job
        SetActiveDeliveryTarget(job)
        
        local targetPos = activeDeliveryTargetPos or job.location.xyz
        deliveryBlip = AddBlipForCoord(targetPos.x, targetPos.y, targetPos.z)
        SetBlipSprite(deliveryBlip, 1)
        SetBlipColour(deliveryBlip, 5)
        SetBlipRoute(deliveryBlip, true)
        SetBlipRouteColour(deliveryBlip, 5)
        BeginTextCommandSetBlipName("STRING")
        AddTextComponentString("Delivery Location")
        EndTextCommandSetBlipName(deliveryBlip)
        
        QBCore.Functions.Notify('Trailer spawned! Attach and deliver.', 'success', Config.NotificationTime)
        QBCore.Functions.Notify('Use /canceltruckjob to cancel', 'primary', Config.NotificationTime)
        SendNUIMessage({action = 'deliveryStartResult', success = true})
        MonitorDelivery()
    end, trailerSpawnCoords, true)
end)

function GetDeliveryHorizontalDistance(trailerCoords, targetPos)
    local dx = trailerCoords.x - targetPos.x
    local dy = trailerCoords.y - targetPos.y
    return math.sqrt(dx * dx + dy * dy)
end

--- True if trailer Z is within ±buffer of target Z (buffer from Config or per-job `verticalBuffer`).
function IsWithinDeliveryVerticalBuffer(trailerCoords, targetPos, job)
    local buffer = (job and job.verticalBuffer) or Config.DeliveryVerticalBuffer or 5.0
    return math.abs(trailerCoords.z - targetPos.z) <= buffer
end

function MonitorDelivery()
    CreateThread(function()
        while activeJob do
            Wait(0)
            
            if not currentTrailer or not DoesEntityExist(currentTrailer) then
                if not isCompletingDelivery then
                    QBCore.Functions.Notify('Trailer destroyed!', 'error', Config.NotificationTime)
                end
                CancelDelivery()
                break
            end
            
            local checkpointPos = activeDeliveryTargetPos or activeJob.location.xyz
            local trailerCoords = GetEntityCoords(currentTrailer)
            local dist2D = GetDeliveryHorizontalDistance(trailerCoords, checkpointPos)
            local inVertical = IsWithinDeliveryVerticalBuffer(trailerCoords, checkpointPos, activeJob)
            local completionDistance = activeDeliveryCompletionDistance or activeJob.completionDistance or Config.DeliveryCompletionDistance or 3.0
            
            if dist2D < 50.0 then
                DrawDeliveryMarker()
                
                if inVertical and dist2D < (completionDistance + 2.0) then
                    local vehicleHeading = GetPlayerDeliveryVehicleHeading()
                    local alignHeading = activeDeliveryTargetHeading or GetDeliveryAlignmentHeading(activeJob)
                    local isAligned = IsTrailerAligned(vehicleHeading, alignHeading)
                    
                    if isAligned and dist2D < completionDistance then
                        DrawText3D(checkpointPos.x, checkpointPos.y, checkpointPos.z + 2.0, '[E] Complete Delivery')
                        if IsControlJustReleased(0, 38) then CompleteDelivery() end
                    end
                end
            else
                Wait(500)
            end
        end
    end)
end

function DrawText3D(x, y, z, text)
    SetTextScale(0.35, 0.35)
    SetTextFont(4)
    SetTextProportional(1)
    SetTextColour(255, 255, 255, 215)
    SetTextEntry("STRING")
    SetTextCentre(true)
    AddTextComponentString(text)
    SetDrawOrigin(x, y, z, 0)
    DrawText(0.0, 0.0)
    local factor = string.len(text) / 370
    DrawRect(0.0, 0.0125, 0.017 + factor, 0.03, 0, 0, 0, 75)
    ClearDrawOrigin()
end

--- Heading used for completion / alignment (trailer must match `location.w` only).
function GetDeliveryAlignmentHeading(job)
    if not job or not job.location then return 0.0 end
    return (job.location.w or 0.0) % 360.0
end

--- Heading used only to draw the delivery marker (optional `headingOffset` on the job).
function GetMarkerVisualHeading(job)
    if not job or not job.location then return 0.0 end
    local baseHeading = job.location.w or 0.0
    local perJobOffset = job.headingOffset or 0.0
    return (baseHeading + perJobOffset) % 360.0
end

--- Heading used to apply forward/right visual offsets from the map pin (along `location.w`).
function GetPlacementHeadingForOffsets(job)
    if not job or not job.location then return 0.0 end
    return (job.location.w or 0.0) % 360.0
end

--- World position for the marker graphic only; completion uses `location.xyz`.
function GetMarkerVisualPosition(job)
    if not job or not job.location then return nil end

    local heading = GetPlacementHeadingForOffsets(job)
    local headingRad = math.rad(heading)
    local forwardX = math.sin(headingRad)
    local forwardY = math.cos(headingRad)
    local rightX = math.sin(headingRad + (math.pi / 2))
    local rightY = math.cos(headingRad + (math.pi / 2))

    local forwardOffset = job.deliveryForwardOffset or 0.0
    local rightOffset = job.deliveryRightOffset or 0.0
    local zOffset = job.deliveryZOffset or 0.0

    return vector3(
        job.location.x + (forwardX * forwardOffset) + (rightX * rightOffset),
        job.location.y + (forwardY * forwardOffset) + (rightY * rightOffset),
        job.location.z + zOffset
    )
end

--- Truck heading matches the route; trailer entity heading can differ (model / articulation).
GetPlayerDeliveryVehicleHeading = function()
    local ped = PlayerPedId()
    if currentTruck and DoesEntityExist(currentTruck) and IsPedInVehicle(ped, currentTruck, false) then
        return GetEntityHeading(currentTruck)
    end
    if currentTrailer and DoesEntityExist(currentTrailer) then
        return GetEntityHeading(currentTrailer)
    end
    return 0.0
end

function GetHeadingDifference(a, b)
    local diff = math.abs(a - b)
    if diff > 180 then diff = 360 - diff end
    return diff
end

function IsTrailerAligned(trailerHeading, targetHeading)
    local tolerance = (Config.DeliveryMarker and Config.DeliveryMarker.headingTolerance) or 25.0
    local diffForward = GetHeadingDifference(trailerHeading, targetHeading)
    local diffReverse = GetHeadingDifference(trailerHeading, (targetHeading + 180.0) % 360.0)
    return math.min(diffForward, diffReverse) <= tolerance
end

SetActiveDeliveryTarget = function(job)
    if not job then
        activeDeliveryTargetPos = nil
        activeDeliveryTargetHeading = nil
        activeDeliveryCompletionDistance = nil
        return
    end

    activeDeliveryTargetHeading = GetDeliveryAlignmentHeading(job)
    activeDeliveryTargetPos = job.location.xyz
    activeDeliveryCompletionDistance = job.completionDistance or Config.DeliveryCompletionDistance or 3.0
end

local function DrawDeliveryMarkerAt(location, heading, colorOverride)
    if not location then return end
    local marker = Config.DeliveryMarker
    if not marker then return end
    local baseRotation = marker.baseRotation or marker.rotation or {x = 90.0, y = 0.0, z = 0.0}
    local size = marker.size or {x = 5.0, y = 5.0, z = 5.0}
    local color = colorOverride or marker.color or {r = 255, g = 255, b = 0, a = 150}
    local zOffset = marker.zOffset or -0.5

    local finalHeading = heading or 0.0

    local rotX = baseRotation.x or 90.0
    local rotY = baseRotation.y or 0.0
    local rotZ = finalHeading + (baseRotation.z or 0.0)
    local headingRad = math.rad(finalHeading)

    -- Direction vector is respected by more marker types than rotZ alone.
    local dirX = math.sin(headingRad)
    local dirY = math.cos(headingRad)

    DrawMarker(
        marker.type or 1,
        location.x,
        location.y,
        location.z + zOffset,

        dirX, dirY, 0.0,

        rotX, rotY, rotZ,

        size.x,
        size.y,
        size.z,

        color.r,
        color.g,
        color.b,
        color.a,

        false, false, 2, false,
        nil, nil, false
    )
end

function DrawDeliveryMarker()
    if not activeJob or not activeJob.location then return end

    local alignHeading = activeDeliveryTargetHeading or GetDeliveryAlignmentHeading(activeJob)
    local checkpointPos = activeDeliveryTargetPos or activeJob.location.xyz
    local markerPos = GetMarkerVisualPosition(activeJob) or activeJob.location.xyz
    local markerHeading = GetMarkerVisualHeading(activeJob)
    local completionDistance = activeDeliveryCompletionDistance or activeJob.completionDistance or Config.DeliveryCompletionDistance or 3.0
    local markerColor = {r = 255, g = 0, b = 0, a = 170} -- red = not aligned
    if currentTrailer and DoesEntityExist(currentTrailer) then
        local trailerCoords = GetEntityCoords(currentTrailer)
        local dist2D = GetDeliveryHorizontalDistance(trailerCoords, checkpointPos)
        local inVertical = IsWithinDeliveryVerticalBuffer(trailerCoords, checkpointPos, activeJob)
        local vehicleHeading = GetPlayerDeliveryVehicleHeading()

        if inVertical and dist2D < completionDistance and IsTrailerAligned(vehicleHeading, alignHeading) then
            markerColor = {r = 0, g = 255, b = 0, a = 170} -- green = aligned
        end
    end

    DrawDeliveryMarkerAt(markerPos, markerHeading, markerColor)
end

CreateThread(function()
    while true do
        if Config.DebugShowAllDeliveryMarkers and JobList and JobList.Deliveries then
            for _, delivery in pairs(JobList.Deliveries) do
                if delivery.location then
                    local visualHeading = GetMarkerVisualHeading(delivery)
                    local markerPos = GetMarkerVisualPosition(delivery) or delivery.location.xyz
                    DrawDeliveryMarkerAt(markerPos, visualHeading)
                    if Config.DebugShowDeliveryMarkerIds then
                        local alignH = GetDeliveryAlignmentHeading(delivery)
                        DrawText3D(
                            markerPos.x,
                            markerPos.y,
                            markerPos.z + 2.0,
                            ('ID: %s | Align: %.1f | Marker: %.1f'):format(tostring(delivery.id), alignH, visualHeading)
                        )
                    end
                end
            end
            Wait(0)
        else
            Wait(1000)
        end
    end
end)

function CompleteDelivery()
    if not activeJob or not currentTrailer then return end
    isCompletingDelivery = true
    
    local currentHealth = GetVehicleBodyHealth(currentTrailer)
    local initialHealth = tonumber(trailerInitialHealth) or 1000.0
    if initialHealth <= 0 then
        initialHealth = 1000.0
    end
    local damagePercent = ((initialHealth - currentHealth) / initialHealth) * 100
    damagePercent = math.max(0.0, math.min(100.0, damagePercent))
    
    local multiplier = 0.0
    local thresholds = Config.DamageThresholds or {}
    local excellent = thresholds.excellent
    local good = thresholds.good
    local fair = thresholds.fair
    local poor = thresholds.poor
    local destroyed = thresholds.destroyed
    if excellent and damagePercent <= excellent.max then
        multiplier = excellent.multiplier
    elseif good and damagePercent <= good.max then
        multiplier = good.multiplier
    elseif fair and damagePercent <= fair.max then
        multiplier = fair.multiplier
    elseif poor and damagePercent <= poor.max then
        multiplier = poor.multiplier
    elseif destroyed then
        multiplier = destroyed.multiplier
    end
    
    if multiplier == 0.0 then
        isCompletingDelivery = false
        QBCore.Functions.Notify('Trailer too damaged!', 'error', Config.NotificationTime)
        CancelDelivery()
        return
    end
    
    local finalPayment = math.floor(activeJob.payment * multiplier)
    
    QBCore.Functions.TriggerCallback('trucking:server:completeDelivery', function(success)
        if success then
            local damageText = 'Poor'
            if damagePercent <= 5 then damageText = 'Excellent'
            elseif damagePercent <= 15 then damageText = 'Good'
            elseif damagePercent <= 30 then damageText = 'Fair' end
            
            QBCore.Functions.Notify('Delivery completed! Condition: ' .. damageText, 'success', Config.NotificationTime)
            QBCore.Functions.Notify(('Trailer damage: %.1f%%'):format(damagePercent), 'primary', Config.NotificationTime)
            QBCore.Functions.Notify('Earnings: $' .. tostring(finalPayment), 'success', Config.NotificationTime)
            
            if DoesEntityExist(currentTrailer) then DeleteEntity(currentTrailer) end
            currentTrailer = nil
            activeJob = nil
            SetActiveDeliveryTarget(nil)

            if deliveryBlip and DoesBlipExist(deliveryBlip) then
                RemoveBlip(deliveryBlip)
                deliveryBlip = nil
            end
        end
        isCompletingDelivery = false
    end, activeJob.id, finalPayment)
end

function CancelDelivery()
    if currentTrailer and DoesEntityExist(currentTrailer) then DeleteEntity(currentTrailer) end
    currentTrailer = nil
    activeJob = nil
    SetActiveDeliveryTarget(nil)

    if deliveryBlip and DoesBlipExist(deliveryBlip) then
        RemoveBlip(deliveryBlip)
        deliveryBlip = nil
    end
    isCompletingDelivery = false
end

--- Build plate + mods JSON + engine/body/fuel — engine/body/tank stored on same ~1% grid as qb-hud (see NativeHealthToHudAlignedStorage).
local function GatherTruckPersistPayload()
    if not currentTruck or not DoesEntityExist(currentTruck) then return nil end
    local mods = QBCore.Functions.GetVehicleProperties(currentTruck)
    if not mods then return nil end
    local eng = NativeHealthToHudAlignedStorage(GetVehicleEngineHealth(currentTruck))
    local bod = NativeHealthToHudAlignedStorage(GetVehicleBodyHealth(currentTruck))
    mods.engineHealth = eng
    mods.bodyHealth = bod
    mods.tankHealth = 1000
    local plate = TrimPlate(GetVehicleNumberPlateText(currentTruck))
    local fuel = GetVehicleFuelPercent(currentTruck)
    return plate, json.encode(mods), eng, bod, fuel
end

--- Shared store path: garage [E] and computer "Return" both use this so NUI clears spawned-truck state.
local function StoreTruckWithCallback(done)
    local plate, modsJson, eng, bod, fuel = GatherTruckPersistPayload()
    if not plate then
        if done then done(false) end
        return
    end
    QBCore.Functions.TriggerCallback('trucking:server:storeTruck', function(success)
        if success then
            DeleteEntity(currentTruck)
            currentTruck = nil
            currentSpawnedTruckDbId = nil
            QBCore.Functions.Notify('Truck stored', 'success', Config.NotificationTime)
            SendNUIMessage({ action = 'returnResult', success = true })
            QBCore.Functions.TriggerCallback('trucking:server:getPlayerData', function(playerData)
                SendNUIMessage({ action = 'playerDataUpdated', playerData = playerData })
            end)
        else
            QBCore.Functions.Notify('Could not save truck (plate mismatch). Try again.', 'error', Config.NotificationTime)
        end
        if done then done(success) end
    end, plate, modsJson, eng, bod, fuel)
end

function StoreTruck()
    StoreTruckWithCallback(nil)
end

-- Optional: mirror current damage/fuel to SQL while truck is out (see Config.SyncTruckStateToDatabaseIntervalMs).
CreateThread(function()
    while true do
        local interval = tonumber(Config.SyncTruckStateToDatabaseIntervalMs) or 0
        if interval <= 0 then
            Wait(5000)
        else
            Wait(interval)
            if currentTruck and DoesEntityExist(currentTruck) then
                local plate, modsJson, eng, bod, fuel = GatherTruckPersistPayload()
                if plate then
                    QBCore.Functions.TriggerCallback('trucking:server:syncTruckState', function() end, plate, modsJson, eng, bod, fuel)
                end
            end
        end
    end
end)

RegisterNUICallback('repairTruck', function(data, cb)
    cb('ok')
    local targetPlate = data.plate
    if BlockFleetServiceIfTruckOut(targetPlate) then return end
    QBCore.Functions.TriggerCallback('trucking:server:repairTruck', function(success, message, cost)
        if success then
            QBCore.Functions.Notify('Body repaired for $' .. tostring(cost), 'success', Config.NotificationTime)
            if currentTruck and DoesEntityExist(currentTruck) then
                local p = GetVehicleNumberPlateText(currentTruck)
                if PlatesMatch(p, targetPlate) then
                    EnsureJobTruckCanTakeWorldDamage(currentTruck)
                    RestoreTruckBodyVisualsAfterRepair(currentTruck)
                end
            end
            QBCore.Functions.TriggerCallback('trucking:server:getPlayerData', function(playerData)
                SendNUIMessage({action = 'playerDataUpdated', playerData = playerData})
            end)
        else
            QBCore.Functions.Notify(message or 'Repair failed', 'error', Config.NotificationTime)
        end
    end, targetPlate)
end)

RegisterNUICallback('repairEngine', function(data, cb)
    cb('ok')
    local targetPlate = data.plate
    if BlockFleetServiceIfTruckOut(targetPlate) then return end
    QBCore.Functions.TriggerCallback('trucking:server:repairEngine', function(success, message, cost)
        if success then
            local costStr = tostring(cost or 0)
            local paid = tonumber(cost) or 0
            local msg = 'Engine repair complete ($' .. costStr .. ')'
            if message == 'Engine synced' then
                msg = paid > 0 and ('Engine synced ($' .. costStr .. ')') or 'Engine synced (garage DB already full — applied in world)'
            end
            QBCore.Functions.Notify(msg, 'success', Config.NotificationTime)
            if currentTruck and DoesEntityExist(currentTruck) then
                local p = GetVehicleNumberPlateText(currentTruck)
                if PlatesMatch(p, targetPlate) then
                    EnsureJobTruckCanTakeWorldDamage(currentTruck)
                    SetVehicleEngineHealth(currentTruck, 1000.0)
                    SetVehiclePetrolTankHealth(currentTruck, 1000.0)
                    if Config.EngineHealthPulseAfterRepair then
                        PulseVehicleEngineHealth(currentTruck, 1000.0, Config.EngineHealthPulseIntervalMs, Config.EngineHealthPulseCount)
                    end
                end
            end
            QBCore.Functions.TriggerCallback('trucking:server:getPlayerData', function(playerData)
                SendNUIMessage({action = 'playerDataUpdated', playerData = playerData})
            end)
        else
            QBCore.Functions.Notify(message or 'Engine repair failed', 'error', Config.NotificationTime)
        end
    end, targetPlate)
end)

RegisterNUICallback('renameTruck', function(data, cb)
    cb('ok')
    local targetPlate = data and data.plate
    local newName = data and data.name
    if not targetPlate then
        QBCore.Functions.Notify('Invalid truck plate', 'error', Config.NotificationTime)
        return
    end
    QBCore.Functions.TriggerCallback('trucking:server:renameTruck', function(success, result)
        if success then
            QBCore.Functions.Notify('Truck name updated', 'success', Config.NotificationTime)
            QBCore.Functions.TriggerCallback('trucking:server:getPlayerData', function(playerData)
                SendNUIMessage({ action = 'playerDataUpdated', playerData = playerData })
            end)
        else
            QBCore.Functions.Notify(result or 'Rename failed', 'error', Config.NotificationTime)
        end
    end, targetPlate, newName)
end)

RegisterNUICallback('sellTruck', function(data, cb)
    cb('ok')
    if type(data) == 'string' then
        local ok, decoded = pcall(json.decode, data)
        if ok and type(decoded) == 'table' then data = decoded end
    end
    local id = data and tonumber(data.id)
    if not id then
        QBCore.Functions.Notify('Invalid truck', 'error', Config.NotificationTime)
        return
    end
    if currentSpawnedTruckDbId and id == currentSpawnedTruckDbId and currentTruck and DoesEntityExist(currentTruck) then
        QBCore.Functions.Notify('Return your truck to the lot before selling it', 'error', Config.NotificationTime)
        return
    end
    QBCore.Functions.TriggerCallback('trucking:server:sellTruck', function(success, msgOrAmount)
        if success then
            local amount = tonumber(msgOrAmount) or 0
            QBCore.Functions.Notify(('Truck sold for $%s'):format(tostring(amount)), 'success', Config.NotificationTime)
            QBCore.Functions.TriggerCallback('trucking:server:getPlayerData', function(playerData)
                SendNUIMessage({ action = 'playerDataUpdated', playerData = playerData })
            end)
        else
            QBCore.Functions.Notify(tostring(msgOrAmount or 'Could not sell truck'), 'error', Config.NotificationTime)
        end
    end, id)
end)

RegisterNUICallback('returnTruck', function(_, cb)
    cb('ok')
    if not currentTruck or not DoesEntityExist(currentTruck) then
        QBCore.Functions.Notify('No active spawned truck to return', 'error', Config.NotificationTime)
        SendNUIMessage({action = 'returnResult', success = false})
        return
    end
    StoreTruckWithCallback(nil)
end)

local function PushAccountTransferResult(success, message, accountData)
    QBCore.Functions.TriggerCallback('trucking:server:getPlayerData', function(playerData)
        if accountData and playerData then
            playerData.balance = accountData.balance or playerData.balance
            playerData.playerMoney = accountData.playerMoney or playerData.playerMoney
        end
        SendNUIMessage({
            action = 'accountTransferResult',
            success = success,
            message = message,
            playerData = playerData,
        })
    end)
end

RegisterNUICallback('depositCompanyFunds', function(data, cb)
    cb('ok')
    local amount = data and data.amount
    QBCore.Functions.TriggerCallback('trucking:server:depositCompanyFunds', function(success, message, accountData)
        QBCore.Functions.Notify(message or (success and 'Deposit complete' or 'Deposit failed'), success and 'success' or 'error', Config.NotificationTime)
        PushAccountTransferResult(success, message, accountData)
    end, amount)
end)

RegisterNUICallback('withdrawCompanyFunds', function(data, cb)
    cb('ok')
    local amount = data and data.amount
    QBCore.Functions.TriggerCallback('trucking:server:withdrawCompanyFunds', function(success, message, accountData)
        QBCore.Functions.Notify(message or (success and 'Withdrawal complete' or 'Withdrawal failed'), success and 'success' or 'error', Config.NotificationTime)
        PushAccountTransferResult(success, message, accountData)
    end, amount)
end)

RegisterNUICallback('closeUI', function(data, cb)
    SetNuiFocus(false, false)
    SendNUIMessage({action = 'hide'})
    cb('ok')
end)

AddEventHandler('onResourceStop', function(resource)
    if resource == GetCurrentResourceName() then
        ClearDebugTrailers()
        if currentTruck and DoesEntityExist(currentTruck) then DeleteEntity(currentTruck) end
        currentSpawnedTruckDbId = nil
        if currentTrailer and DoesEntityExist(currentTrailer) then DeleteEntity(currentTrailer) end
        SetNuiFocus(false, false)
        SendNUIMessage({action = 'hide'})
    end
end)

RegisterCommand('closetruckui', function()
    SetNuiFocus(false, false)
    SendNUIMessage({action = 'hide'})
end, false)

RegisterCommand('canceltruckjob', function()
    if activeJob then
        QBCore.Functions.Notify('Delivery cancelled', 'error', Config.NotificationTime)
        CancelDelivery()
    else
        QBCore.Functions.Notify('No active delivery', 'error', Config.NotificationTime)
    end
end, false)

RegisterCommand(Config.DebugSpawnAllTrailersCommand or 'debugtrailerspots', function()
    local spots = GetTrailerSpawnLocations()
    if #spots == 0 then
        QBCore.Functions.Notify('No trailer spawn spots configured', 'error', Config.NotificationTime)
        return
    end
    ClearDebugTrailers()
    local model = tostring(Config.DebugTrailerModel or 'trailers')
    local spawned = 0
    for i = 1, #spots do
        local coords = spots[i]
        QBCore.Functions.SpawnVehicle(model, function(veh)
            if not veh or veh == 0 or not DoesEntityExist(veh) then return end
            SetVehicleHasBeenOwnedByPlayer(veh, true)
            SetEntityAsMissionEntity(veh, true, true)
            SetVehicleOnGroundProperly(veh)
            SetVehicleNumberPlateText(veh, ('DBGTR%03d'):format(i))
            debugTrailerEntities[#debugTrailerEntities + 1] = veh
            spawned = spawned + 1
            if spawned == #spots then
                QBCore.Functions.Notify(('Spawned debug trailers in %d bays'):format(spawned), 'success', Config.NotificationTime)
            end
        end, coords, true)
    end
end, false)

RegisterCommand(Config.DebugSpawnAllTrailersNoClearCommand or 'debugtrailerspotsstack', function()
    local spots = GetTrailerSpawnLocations()
    if #spots == 0 then
        QBCore.Functions.Notify('No trailer spawn spots configured', 'error', Config.NotificationTime)
        return
    end
    local model = tostring(Config.DebugTrailerModel or 'trailers')
    local spawned = 0
    local skipped = 0
    for i = 1, #spots do
        local coords = spots[i]
        if not IsTrailerSpawnBayClear(coords, nil) then
            skipped = skipped + 1
            if (spawned + skipped) == #spots then
                QBCore.Functions.Notify(('Spawned %d, skipped %d blocked bays (stack-safe mode)'):format(spawned, skipped), 'primary', Config.NotificationTime)
            end
            goto continue
        end
        QBCore.Functions.SpawnVehicle(model, function(veh)
            if not veh or veh == 0 or not DoesEntityExist(veh) then return end
            SetVehicleHasBeenOwnedByPlayer(veh, true)
            SetEntityAsMissionEntity(veh, true, true)
            SetVehicleOnGroundProperly(veh)
            SetVehicleNumberPlateText(veh, ('DBGS%03d'):format(i))
            debugTrailerEntities[#debugTrailerEntities + 1] = veh
            spawned = spawned + 1
            if (spawned + skipped) == #spots then
                QBCore.Functions.Notify(('Spawned %d, skipped %d blocked bays (stack-safe mode)'):format(spawned, skipped), 'success', Config.NotificationTime)
            end
        end, coords, true)
        ::continue::
    end
end, false)

RegisterCommand(Config.DebugClearTrailersCommand or 'cleardebugtrailers', function()
    ClearDebugTrailers()
    QBCore.Functions.Notify('Cleared debug trailers', 'primary', Config.NotificationTime)
end, false)