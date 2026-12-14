local QBCore = exports['qb-core']:GetCoreObject()

local function isAdmin(src)
    for i = 1, #Config.AdminPermissions do
        if QBCore.Functions.HasPermission(src, Config.AdminPermissions[i]) then
            return true
        end
    end
    return IsPlayerAceAllowed(src, 'command') == 1 or IsPlayerAceAllowed(src, 'group.admin')
end

local function countJobs(jobNames)
    local count = 0
    local players = QBCore.Functions.GetQBPlayers()
    for _, Player in pairs(players) do
        if Player and Player.PlayerData and Player.PlayerData.job then
            local job = Player.PlayerData.job
            for i = 1, #jobNames do
                if job.name == jobNames[i] then
                    if not Config.CountOnDutyOnly or job.onduty then
                        count = count + 1
                    end
                    break
                end
            end
        end
    end
    return count
end

local function buildServices()
    local services = {}
    for i = 1, #Config.Services do
        local s = Config.Services[i]
        services[#services + 1] = {
            id = s.id,
            label = s.label,
            icon = s.icon,
            count = countJobs(s.jobs),
        }
    end
    return services
end

local function buildBusinesses()
    local businesses = {}
    for i = 1, #Config.Businesses do
        local b = Config.Businesses[i]
        businesses[#businesses + 1] = {
            id = b.id,
            label = b.label,
            icon = b.icon or 'briefcase',
            count = countJobs(b.jobs or {}),
            placeholder = false,
        }
    end

    local placeholders = Config.BusinessPlaceholderSlots or 0
    local needed = placeholders - #businesses
    for i = 1, math.max(0, needed) do
        businesses[#businesses + 1] = {
            id = 'slot_' .. i,
            label = ('BUSINESS SLOT #%d'):format(i),
            icon = 'plus',
            count = 0,
            placeholder = true,
        }
    end
    return businesses
end

local function getScoreboardData()
    local admins = {}
    local regular = {}
    local players = GetPlayers()

    for i = 1, #players do
        local src = tonumber(players[i])
        local name = GetPlayerName(src) or ('Player %s'):format(src)
        local ping = GetPlayerPing(src) or 0
        local admin = isAdmin(src)

        local entry = {
            id = src,
            name = name,
            ping = ping,
            admin = admin,
        }

        if admin then
            admins[#admins + 1] = entry
        else
            regular[#regular + 1] = entry
        end
    end

    table.sort(admins, function(a, b) return a.id < b.id end)
    table.sort(regular, function(a, b) return a.id < b.id end)

    local list = {}
    for i = 1, #admins do list[#list + 1] = admins[i] end
    for i = 1, #regular do list[#list + 1] = regular[i] end

    local maxPlayers = Config.MaxPlayers or GetConvarInt('sv_maxclients', 48)

    return {
        serverName = Config.ServerName,
        tagline = Config.Tagline,
        adminTag = Config.AdminTag,
        online = #list,
        maxPlayers = maxPlayers,
        players = list,
        services = buildServices(),
        businesses = buildBusinesses(),
        pingGood = Config.PingGood,
        pingOkay = Config.PingOkay,
        updatedAt = os.date('%H:%M:%S'),
    }
end

-- Minimal payload: ids + pings only (no permission / job scans)
local function getPingData()
    local players = GetPlayers()
    local pings = {}
    for i = 1, #players do
        local src = tonumber(players[i])
        pings[#pings + 1] = {
            id = src,
            ping = GetPlayerPing(src) or 0,
        }
    end
    return {
        online = #pings,
        pings = pings,
        updatedAt = os.date('%H:%M:%S'),
    }
end

QBCore.Functions.CreateCallback('aq-scoreboard:getData', function(_, cb)
    cb(getScoreboardData())
end)

QBCore.Functions.CreateCallback('aq-scoreboard:getPings', function(_, cb)
    cb(getPingData())
end)

RegisterNetEvent('aq-scoreboard:requestPings', function()
    local src = source
    TriggerClientEvent('aq-scoreboard:receivePings', src, getPingData())
end)

RegisterNetEvent('aq-scoreboard:requestData', function()
    local src = source
    TriggerClientEvent('aq-scoreboard:receiveData', src, getScoreboardData())
end)
