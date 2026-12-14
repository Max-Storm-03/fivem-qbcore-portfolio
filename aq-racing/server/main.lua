local QBCore = nil
if GetResourceState('qb-core') == 'started' then
    QBCore = exports['qb-core']:GetCoreObject()
end

local raceIdCounter = 0
local activeRaces = {}

local function debugPrint(message)
    if Config.Debug then
        print(('[aq-racing] %s'):format(message))
    end
end

local function notify(src, description, kind)
    TriggerClientEvent('ox_lib:notify', src, {
        title = 'Racing',
        description = description,
        type = kind or 'inform'
    })
end

local function getTrackById(trackId)
    for _, track in ipairs(Config.Tracks) do
        if track.id == trackId then
            return track
        end
    end
    return nil
end

local function playerName(src)
    if QBCore then
        local player = QBCore.Functions.GetPlayer(src)
        if player and player.PlayerData and player.PlayerData.charinfo then
            local info = player.PlayerData.charinfo
            return ('%s %s'):format(info.firstname or 'Unknown', info.lastname or '')
        end
    end
    return GetPlayerName(src) or ('Player %s'):format(src)
end

local function removePlayerFromRace(race, src)
    race.players[src] = nil
    for idx = #race.order, 1, -1 do
        if race.order[idx] == src then
            table.remove(race.order, idx)
        end
    end
end

local function racePlayerCount(race)
    local count = 0
    for _ in pairs(race.players) do
        count = count + 1
    end
    return count
end

local function pushLobbyState(race)
    local players = {}
    for src, data in pairs(race.players) do
        players[#players + 1] = {
            source = src,
            name = data.name
        }
    end

    for src in pairs(race.players) do
        TriggerClientEvent('aq-racing:client:lobbyState', src, {
            raceId = race.id,
            trackName = race.track.name,
            host = race.host,
            laps = race.laps,
            count = racePlayerCount(race),
            players = players,
            state = race.state
        })
    end
end

local function saveRaceStats(src, won, finishTimeMs)
    local identifier = ('license:%s'):format(src)
    for _, id in ipairs(GetPlayerIdentifiers(src)) do
        if id:find('license:') == 1 then
            identifier = id
            break
        end
    end

    MySQL.insert.await([[
        INSERT INTO max_racing_stats (identifier, races, wins, best_time_ms)
        VALUES (?, 1, ?, ?)
        ON DUPLICATE KEY UPDATE
            races = races + 1,
            wins = wins + VALUES(wins),
            best_time_ms = CASE
                WHEN best_time_ms IS NULL THEN VALUES(best_time_ms)
                WHEN VALUES(best_time_ms) IS NULL THEN best_time_ms
                ELSE LEAST(best_time_ms, VALUES(best_time_ms))
            END
    ]], { identifier, won and 1 or 0, finishTimeMs })
end

CreateThread(function()
    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS max_racing_stats (
            id INT NOT NULL AUTO_INCREMENT,
            identifier VARCHAR(80) NOT NULL,
            races INT NOT NULL DEFAULT 0,
            wins INT NOT NULL DEFAULT 0,
            best_time_ms INT NULL,
            created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
            updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
            PRIMARY KEY (id),
            UNIQUE KEY unique_identifier (identifier)
        )
    ]])
end)

RegisterNetEvent('aq-racing:server:createRace', function(trackId, laps)
    local src = source
    local track = getTrackById(trackId)
    if not track then
        notify(src, 'Invalid track selected.', 'error')
        return
    end

    local requestedLaps = tonumber(laps) or track.laps or Config.DefaultLaps
    requestedLaps = math.max(1, math.min(requestedLaps, 10))

    raceIdCounter = raceIdCounter + 1
    local race = {
        id = raceIdCounter,
        host = src,
        state = 'lobby',
        track = track,
        laps = requestedLaps,
        players = {},
        order = {},
        finished = {}
    }
    race.players[src] = { name = playerName(src), nextCheckpoint = 1, lap = 1 }
    race.order[#race.order + 1] = src
    activeRaces[race.id] = race

    notify(src, ('Race #%s created: %s'):format(race.id, track.name), 'success')
    pushLobbyState(race)
    debugPrint(('Created race %s by %s'):format(race.id, src))
end)

RegisterNetEvent('aq-racing:server:joinRace', function(raceId)
    local src = source
    raceId = tonumber(raceId)
    local race = raceId and activeRaces[raceId] or nil
    if not race then
        notify(src, 'Race not found.', 'error')
        return
    end
    if race.state ~= 'lobby' then
        notify(src, 'This race already started.', 'error')
        return
    end
    if race.players[src] then
        notify(src, 'You are already in this race.', 'inform')
        return
    end
    if racePlayerCount(race) >= Config.MaxPlayers then
        notify(src, 'Race is full.', 'error')
        return
    end

    race.players[src] = { name = playerName(src), nextCheckpoint = 1, lap = 1 }
    race.order[#race.order + 1] = src
    notify(src, ('Joined race #%s'):format(race.id), 'success')
    pushLobbyState(race)
end)

RegisterNetEvent('aq-racing:server:leaveRace', function(raceId)
    local src = source
    raceId = tonumber(raceId)
    local race = raceId and activeRaces[raceId] or nil
    if not race or not race.players[src] then
        return
    end

    removePlayerFromRace(race, src)
    TriggerClientEvent('aq-racing:client:leftRace', src)

    if src == race.host and race.state == 'lobby' then
        for playerSrc in pairs(race.players) do
            notify(playerSrc, 'Race cancelled by host.', 'error')
            TriggerClientEvent('aq-racing:client:raceCancelled', playerSrc)
        end
        activeRaces[race.id] = nil
        return
    end

    if racePlayerCount(race) == 0 then
        activeRaces[race.id] = nil
        return
    end

    pushLobbyState(race)
end)

RegisterNetEvent('aq-racing:server:startRace', function(raceId)
    local src = source
    raceId = tonumber(raceId)
    local race = raceId and activeRaces[raceId] or nil
    if not race then
        notify(src, 'Race not found.', 'error')
        return
    end
    if race.host ~= src then
        notify(src, 'Only host can start this race.', 'error')
        return
    end
    if race.state ~= 'lobby' then
        notify(src, 'Race is not in lobby state.', 'error')
        return
    end
    if racePlayerCount(race) < Config.MinPlayers then
        notify(src, ('At least %s players required.'):format(Config.MinPlayers), 'error')
        return
    end

    race.state = 'countdown'
    pushLobbyState(race)

    for playerSrc in pairs(race.players) do
        TriggerClientEvent('aq-racing:client:startCountdown', playerSrc, {
            raceId = race.id,
            track = race.track,
            laps = race.laps,
            countdown = Config.CountdownSeconds,
            radius = Config.CheckpointRadius,
            drawDistance = Config.MarkerDrawDistance
        })
    end

    SetTimeout(Config.CountdownSeconds * 1000, function()
        local currentRace = activeRaces[race.id]
        if not currentRace or currentRace.state ~= 'countdown' then
            return
        end
        currentRace.state = 'running'
        currentRace.startTime = os.time()
        pushLobbyState(currentRace)
        for playerSrc in pairs(currentRace.players) do
            TriggerClientEvent('aq-racing:client:raceStarted', playerSrc, currentRace.id)
        end
    end)
end)

RegisterNetEvent('aq-racing:server:checkpointHit', function(raceId, checkpointIndex, lap, elapsedMs)
    local src = source
    raceId = tonumber(raceId)
    checkpointIndex = tonumber(checkpointIndex)
    lap = tonumber(lap)
    elapsedMs = tonumber(elapsedMs) or 0

    local race = raceId and activeRaces[raceId] or nil
    if not race or race.state ~= 'running' then
        return
    end

    local state = race.players[src]
    if not state then
        return
    end

    local maxCheckpoint = #race.track.checkpoints
    if checkpointIndex ~= state.nextCheckpoint then
        return
    end
    if lap ~= state.lap then
        return
    end

    state.nextCheckpoint = state.nextCheckpoint + 1
    if state.nextCheckpoint > maxCheckpoint then
        state.nextCheckpoint = 1
        state.lap = state.lap + 1
    end

    TriggerClientEvent('aq-racing:client:progressUpdate', src, {
        raceId = race.id,
        lap = state.lap,
        nextCheckpoint = state.nextCheckpoint
    })

    if state.lap > race.laps then
        race.finished[#race.finished + 1] = {
            source = src,
            name = state.name,
            timeMs = elapsedMs
        }
        race.players[src] = nil

        local won = #race.finished == 1
        saveRaceStats(src, won, elapsedMs)
        notify(src, ('Finished in position #%s'):format(#race.finished), won and 'success' or 'inform')
        TriggerClientEvent('aq-racing:client:raceFinished', src, race.finished, true)

        local remaining = racePlayerCount(race)
        if remaining == 0 then
            for _, result in ipairs(race.finished) do
                if result.source ~= src then
                    TriggerClientEvent('aq-racing:client:raceFinished', result.source, race.finished, false)
                end
            end
            activeRaces[race.id] = nil
        else
            for playerSrc in pairs(race.players) do
                TriggerClientEvent('aq-racing:client:raceFinished', playerSrc, race.finished, false)
            end
        end
    end
end)

AddEventHandler('playerDropped', function()
    local src = source
    for id, race in pairs(activeRaces) do
        if race.players[src] then
            removePlayerFromRace(race, src)
            if racePlayerCount(race) == 0 then
                activeRaces[id] = nil
            elseif race.host == src and race.state == 'lobby' then
                for playerSrc in pairs(race.players) do
                    notify(playerSrc, 'Race cancelled: host disconnected.', 'error')
                    TriggerClientEvent('aq-racing:client:raceCancelled', playerSrc)
                end
                activeRaces[id] = nil
            else
                pushLobbyState(race)
            end
        end
    end
end)

RegisterNetEvent('aq-racing:server:requestOpenRaces', function()
    local src = source
    local list = {}
    for id, race in pairs(activeRaces) do
        if race.state == 'lobby' then
            list[#list + 1] = {
                id = id,
                track = race.track.name,
                laps = race.laps,
                players = racePlayerCount(race)
            }
        end
    end
    TriggerClientEvent('aq-racing:client:openRaces', src, list)
end)
