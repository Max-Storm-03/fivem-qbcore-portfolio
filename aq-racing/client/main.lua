local currentRace = nil
local currentBlip = nil
local isRunning = false

local function mapNotifyType(kind)
    kind = kind or 'info'
    if kind == 'primary' or kind == 'inform' then return 'info' end
    if kind == 'warning' then return 'warn' end
    return kind
end

local function notify(description, kind, length)
    kind = mapNotifyType(kind)
    if GetResourceState('RxNotify') == 'started' then
        exports['RxNotify']:Notify('Racing', description, kind, length)
        return
    end
    lib.notify({
        title = 'Racing',
        description = description,
        type = kind == 'info' and 'inform' or kind
    })
end

local function hideHud()
    SendNUIMessage({
        action = 'hideHud'
    })
end

local function showHud(data)
    SendNUIMessage({
        action = 'showHud',
        track = data.track,
        lap = data.lap,
        totalLaps = data.totalLaps,
        checkpoint = data.checkpoint,
        checkpointTotal = data.checkpointTotal,
        time = data.time
    })
end

local function showLobby(data)
    SendNUIMessage({
        action = 'showLobby',
        race = data
    })
end

local function showResults(results)
    SendNUIMessage({
        action = 'showResults',
        results = results
    })
end

local function hideLobby()
    SendNUIMessage({
        action = 'hideLobby'
    })
end

local function clearCheckpointBlip()
    if currentBlip and DoesBlipExist(currentBlip) then
        RemoveBlip(currentBlip)
    end
    currentBlip = nil
end

local function setCheckpointBlip(coords)
    clearCheckpointBlip()
    currentBlip = AddBlipForCoord(coords.x, coords.y, coords.z)
    SetBlipSprite(currentBlip, 1)
    SetBlipRoute(currentBlip, true)
    SetBlipRouteColour(currentBlip, 5)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentString('Race Checkpoint')
    EndTextCommandSetBlipName(currentBlip)
end

local function resetRaceState()
    currentRace = nil
    isRunning = false
    clearCheckpointBlip()
    hideHud()
    hideLobby()
end

local function elapsedTimeString(ms)
    local totalSeconds = math.floor(ms / 1000)
    local minutes = math.floor(totalSeconds / 60)
    local seconds = totalSeconds % 60
    local millis = ms % 1000
    return ('%02d:%02d.%03d'):format(minutes, seconds, millis)
end

RegisterCommand(Config.Commands.Host, function()
    local options = {}
    for _, track in ipairs(Config.Tracks) do
        options[#options + 1] = {
            value = track.id,
            label = ('%s (Default %s laps)'):format(track.name, track.laps or Config.DefaultLaps)
        }
    end

    local input = lib.inputDialog('Host Race', {
        { type = 'select', label = 'Track', options = options, required = true },
        { type = 'number', label = 'Laps', required = true, min = 1, max = 10, default = Config.DefaultLaps }
    })

    if not input then
        return
    end

    TriggerServerEvent('aq-racing:server:createRace', input[1], input[2])
end, false)

RegisterCommand(Config.Commands.Join, function(_, args)
    local raceId = tonumber(args[1])
    if not raceId then
        TriggerServerEvent('aq-racing:server:requestOpenRaces')
        return
    end
    TriggerServerEvent('aq-racing:server:joinRace', raceId)
end, false)

RegisterCommand(Config.Commands.List, function()
    TriggerServerEvent('aq-racing:server:requestOpenRaces')
end, false)

RegisterCommand(Config.Commands.Start, function(_, args)
    local raceId = tonumber(args[1]) or (currentRace and currentRace.raceId)
    if not raceId then
        notify(('Usage: /%s [raceId]'):format(Config.Commands.Start), 'error')
        return
    end
    TriggerServerEvent('aq-racing:server:startRace', raceId)
end, false)

RegisterCommand(Config.Commands.Leave, function()
    if not currentRace then
        notify('You are not in a race.', 'error')
        return
    end
    TriggerServerEvent('aq-racing:server:leaveRace', currentRace.raceId)
    resetRaceState()
end, false)

RegisterNetEvent('aq-racing:client:lobbyState', function(data)
    showLobby(data)
    currentRace = currentRace or {}
    currentRace.raceId = data.raceId
    currentRace.state = data.state
end)

RegisterNetEvent('aq-racing:client:startCountdown', function(data)
    currentRace = {
        raceId = data.raceId,
        track = data.track,
        totalLaps = data.laps,
        lap = 1,
        checkpoint = 1,
        checkpointTotal = #data.track.checkpoints,
        radius = data.radius,
        drawDistance = data.drawDistance,
        startTick = nil
    }

    local coords = data.track.checkpoints[currentRace.checkpoint]
    setCheckpointBlip(coords)
    notify(('Race starting in %s seconds'):format(data.countdown), 'inform')
end)

RegisterNetEvent('aq-racing:client:raceStarted', function(raceId)
    if not currentRace or currentRace.raceId ~= raceId then
        return
    end

    currentRace.startTick = GetGameTimer()
    isRunning = true
    hideLobby()
    notify('GO GO GO!', 'success')

    CreateThread(function()
        while isRunning and currentRace and currentRace.startTick do
            local elapsed = GetGameTimer() - currentRace.startTick
            showHud({
                track = currentRace.track.name,
                lap = currentRace.lap,
                totalLaps = currentRace.totalLaps,
                checkpoint = currentRace.checkpoint,
                checkpointTotal = currentRace.checkpointTotal,
                time = elapsedTimeString(elapsed)
            })
            Wait(100)
        end
    end)
end)

RegisterNetEvent('aq-racing:client:progressUpdate', function(data)
    if not currentRace or data.raceId ~= currentRace.raceId then
        return
    end
    currentRace.lap = data.lap
    currentRace.checkpoint = data.nextCheckpoint
    local nextCoords = currentRace.track.checkpoints[currentRace.checkpoint]
    if nextCoords then
        setCheckpointBlip(nextCoords)
    end
end)

RegisterNetEvent('aq-racing:client:raceFinished', function(results, isLocalPlayerFinished)
    if isLocalPlayerFinished then
        isRunning = false
    end
    showResults(results)
    clearCheckpointBlip()
end)

RegisterNetEvent('aq-racing:client:leftRace', function()
    resetRaceState()
end)

RegisterNetEvent('aq-racing:client:raceCancelled', function()
    notify('Race cancelled.', 'error')
    resetRaceState()
end)

RegisterNetEvent('aq-racing:client:openRaces', function(races)
    if #races == 0 then
        notify('No open race lobbies right now.', 'inform')
        return
    end

    local options = {}
    for _, race in ipairs(races) do
        options[#options + 1] = {
            title = ('#%s - %s'):format(race.id, race.track),
            description = ('Players: %s | Laps: %s'):format(race.players, race.laps),
            onSelect = function()
                TriggerServerEvent('aq-racing:server:joinRace', race.id)
            end
        }
    end

    lib.registerContext({
        id = 'max_racing_open_races',
        title = 'Open Race Lobbies',
        options = options
    })
    lib.showContext('max_racing_open_races')
end)

CreateThread(function()
    while true do
        if isRunning and currentRace and currentRace.track then
            local ped = PlayerPedId()
            local pos = GetEntityCoords(ped)
            local cpPos = currentRace.track.checkpoints[currentRace.checkpoint]
            local distance = #(pos - cpPos)

            if distance <= currentRace.drawDistance then
                DrawMarker(
                    1,
                    cpPos.x, cpPos.y, cpPos.z - 2.0,
                    0.0, 0.0, 0.0,
                    0.0, 0.0, 0.0,
                    8.0, 8.0, 4.0,
                    255, 85, 0, 120,
                    false, true, 2, false, nil, nil, false
                )
            end

            if distance <= currentRace.radius then
                local elapsed = GetGameTimer() - currentRace.startTick
                TriggerServerEvent(
                    'aq-racing:server:checkpointHit',
                    currentRace.raceId,
                    currentRace.checkpoint,
                    currentRace.lap,
                    elapsed
                )
                Wait(250)
            end

            Wait(0)
        else
            Wait(250)
        end
    end
end)
