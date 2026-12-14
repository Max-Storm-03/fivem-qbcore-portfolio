Config = {}

Config.ServerName = 'AQUILLA'
Config.Tagline = 'ROLEPLAY • SERIOUS RP • IMMERSIVE EXPERIENCE'

-- Keyboard toggle (FiveM control / RegisterKeyMapping default)
Config.OpenKey = 'F12'

-- Lightweight ping-only refresh while open (ms)
Config.PingInterval = 3000

-- Full roster / services refresh while open (ms) — join/leave detection
Config.RosterInterval = 15000

-- Max players shown in header (uses GetConvarInt('sv_maxclients') when nil)
Config.MaxPlayers = nil

-- QBCore permission groups treated as admins (shield + sorted to top)
Config.AdminPermissions = { 'god', 'admin' }

-- Label shown next to admin names
Config.AdminTag = 'ADMIN'

-- Only count players who are on duty for service / business totals
Config.CountOnDutyOnly = true

--[[
    Service / emergency crews shown in the left column.
    jobs = QBCore job name(s) that count toward this service.
]]
Config.Services = {
    {
        id = 'police',
        label = 'POLICE',
        icon = 'shield',
        jobs = { 'police' },
    },
    {
        id = 'ems',
        label = 'EMS',
        icon = 'heart',
        jobs = { 'ambulance' },
    },
    {
        id = 'fire',
        label = 'FIRE',
        icon = 'flame',
        jobs = { 'firefighter', 'fire' }, -- add your fire job name(s) here
    },
}

--[[
    Businesses you decide to track later.
    Example:
    {
        id = 'mechanic',
        label = 'LS CUSTOMS',
        icon = 'wrench',
        jobs = { 'mechanic', 'mechanic2' },
    },
]]
Config.Businesses = {
    -- Add entries here; empty slots show as AVAILABLE in the UI
}

-- How many empty business placeholder slots to show when Config.Businesses is short
Config.BusinessPlaceholderSlots = 3

-- Ping color thresholds (ms)
Config.PingGood = 60
Config.PingOkay = 120
