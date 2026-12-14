local QBCore = exports['qb-core']:GetCoreObject()

local isOpen = false
local knownOnline = 0
local refreshToken = 0

local function setNui(visible, data)
    SetNuiFocus(false, false)
    SendNUIMessage({
        action = visible and 'open' or 'close',
        data = data,
    })
end

local function requestFull()
    QBCore.Functions.TriggerCallback('aq-scoreboard:getData', function(data)
        if not isOpen or not data then return end
        knownOnline = data.online or 0
        SendNUIMessage({
            action = 'update',
            data = data,
        })
    end)
end

local function requestPings()
    -- Lightweight event path (avoids callback queue stalls)
    TriggerServerEvent('aq-scoreboard:requestPings')
end

RegisterNetEvent('aq-scoreboard:receivePings', function(data)
    if not isOpen or not data then return end

    if (data.online or 0) ~= knownOnline then
        requestFull()
        return
    end

    SendNUIMessage({
        action = 'pings',
        data = data,
    })
end)

local function refreshWhileOpen(token)
    CreateThread(function()
        local pingWait = Config.PingInterval or 3000
        local rosterWait = Config.RosterInterval or 15000
        local elapsed = 0

        -- First ping shortly after open so updates are obvious
        Wait(500)
        if not isOpen or refreshToken ~= token then return end
        requestPings()

        while isOpen and refreshToken == token do
            Wait(pingWait)
            if not isOpen or refreshToken ~= token then break end

            elapsed = elapsed + pingWait

            if elapsed >= rosterWait then
                elapsed = 0
                requestFull()
            else
                requestPings()
            end
        end
    end)
end

local function closeScoreboard()
    if not isOpen then return end
    isOpen = false
    refreshToken = refreshToken + 1
    knownOnline = 0
    setNui(false)
end

local function openScoreboard()
    if isOpen then return end

    isOpen = true
    refreshToken = refreshToken + 1
    local token = refreshToken

    QBCore.Functions.TriggerCallback('aq-scoreboard:getData', function(data)
        if not isOpen or refreshToken ~= token then return end
        if not data then
            isOpen = false
            return
        end

        knownOnline = data.online or 0
        setNui(true, data)
        refreshWhileOpen(token)
    end)
end

local function toggleScoreboard()
    if isOpen then
        closeScoreboard()
        return
    end
    openScoreboard()
end

RegisterCommand('aquilla_scoreboard', function()
    toggleScoreboard()
end, false)

RegisterKeyMapping('aquilla_scoreboard', 'Toggle Scoreboard', 'keyboard', Config.OpenKey or 'F12')

RegisterNUICallback('close', function(_, cb)
    closeScoreboard()
    cb('ok')
end)

RegisterNetEvent('aq-scoreboard:receiveData', function(data)
    if not data then return end
    isOpen = true
    refreshToken = refreshToken + 1
    local token = refreshToken
    knownOnline = data.online or 0
    setNui(true, data)
    refreshWhileOpen(token)
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    if isOpen then
        isOpen = false
        SetNuiFocus(false, false)
    end
end)
