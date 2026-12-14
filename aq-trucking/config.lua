Config = {}

-- Warehouse Location (Roxwood Alpha Mall)
Config.WarehouseLocation = vector3(1204.36, -3114.03, 5.54)

-- Computer Location (Exact interaction point)
Config.ComputerLocation = vector4(1209.34, -3115.10, 5.54, 271.94) -- x, y, z, heading

-- Truck spawn bays (first free bay is used; see client clear-area check).
-- Tweak coords to match your lot; keep ~6–8 m between bays so clearance checks work.
Config.TruckSpawnLocations = {
    vector4(1245.15, -3135.67, 5.73, 270.58),
    vector4(1245.15, -3142.42, 5.74, 270.58),
    vector4(1245.15, -3149.03, 5.75, 270.58),
    vector4(1245.15, -3155.78, 5.75, 270.58),
    vector4(1246.89, -3162.84, 5.77, 270.58),
    vector4(1246.91, -3168.03, 5.77, 270.58),
}
-- Legacy single spawn (used if TruckSpawnLocations is ever empty; also server fallback)
Config.TruckSpawnLocation = Config.TruckSpawnLocations[1]
-- Horizontal distance (m) from bay center to nearest other vehicle to count as blocked
Config.TruckSpawnClearRadius = 6.0
-- Vertical tolerance (m) for same-level checks (ramps / uneven ground)
Config.TruckSpawnClearHeight = 4.0

-- Trailer spawn bays (first clear bay is used). Adjust vectors to match your trailer lot.
Config.TrailerSpawnLocations = {
    vector4(1271.96, -3172.63, 5.97, 88.90),
    vector4(1271.96, -3158.69, 5.97, 88.90),
    vector4(1271.96, -3185.1, 5.97, 88.90),
    vector4(1271.96, -3190.1, 5.97, 88.90),
    vector4(1271.96, -3195.1, 5.97, 88.90),
    vector4(1271.96, -3200.1, 5.97, 88.90),
    vector4(1271.96, -3205.1, 5.97, 88.90),
    vector4(1271.96, -3210.1, 5.97, 88.90),
    vector4(1271.96, -3215.1, 5.97, 88.90),
    vector4(1271.96, -3220.1, 5.97, 88.90),
    vector4(1271.96, -3225.1, 5.97, 88.90),
    vector4(1271.96, -3230.1, 5.97, 88.90),
    vector4(1271.96, -3235.1, 5.97, 88.90),
    vector4(1271.96, -3240.1, 5.97, 88.90),
}
-- Legacy single trailer spawn fallback
Config.TrailerSpawnLocation = Config.TrailerSpawnLocations[1]
Config.TrailerSpawnClearRadius = 8.0
Config.TrailerSpawnClearHeight = 5.0

-- Debug trailer bay tools
Config.DebugSpawnAllTrailersCommand = 'debugtrailerspots'
Config.DebugSpawnAllTrailersNoClearCommand = 'debugtrailerspotsstack'
Config.DebugClearTrailersCommand = 'cleardebugtrailers'
Config.DebugTrailerModel = 'trailers'

-- Park / store [E] zones for the depot: by default one zone per truck bay, same xyz as Config.TruckSpawnLocations (heading w is ignored).
-- Park in any bay to store — all use the same spawn list / computer.
Config.GarageZonesUseTruckSpawnBays = true
--- Radius (m) around each bay center. ~half of bay spacing works; too large overlaps neighbour bays (still ok).
Config.GarageBayRadius = 6.0
--- Lift marker + label above ground (m). Bay coords stay on the pad; only visuals move up.
Config.GarageMarkerZOffset = 1.0
--- Shared marker for every bay (drawn at each spawn xyz).
Config.GarageBayMarker = {
    type = 39,
    size = { x = 3.0, y = 3.0, z = 3.0 },
    color = { r = 255, g = 0, b = 0, a = 50 },
    rotation = { x = 0.0, y = 0.0, z = 0.0 },
    rotate = true,
}
--- Only used when GarageZonesUseTruckSpawnBays is false — manual list (coords, radius, marker each).
Config.GarageZones = {}

-- Available Trucks for Purchase
Config.Trucks = {
    {
        model = 'vetirs',
        label = 'Vetirs',
        price = 75000,
        image = 'vetirs.png'
    },
    {
        model = 'hauler',
        label = 'Hauler',
        price = 85000,
        image = 'hauler.png'
    },
    {
        model = 'packer',
        label = 'Packer',
        price = 95000,
        image = 'packer.png'
    },
    {
        model = 'phantom',
        label = 'Phantom',
        price = 100000,
        image = 'phantom.png' -- Place in html/img/
    },
    {
        model = 'phantom3',
        label = 'Phantom Custom',
        price = 135000,
        image = 'phantom3.png'
    },
    {
        model = 'packerdaycab',
        label = 'Packer Day-Cab',
        price = 120000,
        image = 'packerdaycab.png'
    },
    {
        model = 'haulking',
        label = 'HaulKing',
        price = 155000,
        image = 'haulking.png'
    },
    {
        model = 'gbvoyager2',
        label = 'Voyager 4x2-T',
        price = 155000,
        image = 'phantom.png' -- portfolio placeholder (was a custom preview image)
    },
    {
        model = 'gbvoyager',
        label = 'Voyager 6x4-T',
        price = 155000,
        image = 'packer.png' -- portfolio placeholder (was a custom preview image)
    }
}

-- Resale = floor(list price × multiplier), credited to player bank.
Config.TruckSellMultiplier = 0.75

-- Trailer Models for Different Cargo Types
Config.TrailerTypes = {
    ['building'] = 'trailers', -- Building materials
    ['food'] = 'trailers3', -- Food delivery
    ['fragile'] = 'trailers2', -- Fragile goods
    ['general'] = 'trailers', -- General cargo
    ['fuel'] = 'tanker', -- Fuel tanker
    ['entertainment'] = 'tvtrailer2', -- Entertainment
    ['vehicles'] = 'tr4', -- Vehicle transport
    ['boat'] = 'tr3' -- boat trailer
}

-- Delivery payout settings
-- Example: 800 means each 0.1 km pays $800 (so 1.0 km = $8,000).
Config.DeliveryPayPerPointOneKm = 800

-- Repair (this resource only — NOT core_vehicle part tables)
-- Body = GTA body deformation (GetVehicleBodyHealth → body column + mods.bodyHealth).
-- Engine = GTA engine health (GetVehicleEngineHealth → engine column + mods.engineHealth). Petrol tank is stored in mods.tankHealth (SetVehiclePetrolTankHealth); damaged tank causes fuel-leak visuals even when the fuel % is full.
-- What affects how a vehicle drives when damaged: GTA natives (engine/body/tank health), qb-core SetVehicleProperties, your fuel script (LegacyFuel/cdn-fuel/ox_fuel), qb-smallresources/qb-mechanic if present, and core_vehicle (handling/parts — you disabled engine overwrite in config there).
Config.BodyRepairCostPerPercent = 50 -- $ per 1% *body* damage (0–1000 scale)
Config.EngineRepairCostPerPercent = 50 -- $ per 1% *engine* damage (0–1000 scale)

-- Vehicle persistence: `mods` JSON from GetVehicleProperties + separate `engine` / `body` / `fuel` columns (like player_vehicles).
-- Engine/body/tank: round(GetVehicle*Health / 10) * 10 (0–1000) — same ~1% grid as qb-hud, which displays GetVehicleEngineHealth(veh) / 10.
-- Spawn: SetVehicleProperties (mods with engine/body stripped — qb-core applies modEngine etc. which can reset health if left in JSON), fuel, then SQL engine/body + visual props.
-- trucking_owned_trucks does NOT update while you drive unless periodic sync below is set (same idea as garage: save on park).
--
-- qb-hud engine display: live `GetVehicleEngineHealth(vehicle) / 10` (see qb-hud client.lua ~768–800) — never reads player_vehicles or trucking DB while driving.
-- core_vehicle: job truck models (phantom/hauler/packer) are listed in core_vehicle/config.lua ExcludedVehicleModels so that script does not attach — it was keeping engine at 100% and fighting damage. Remove a model there if you use it as a normal civ car with core_vehicle.
Config.VisuallyDamageTrucks = true -- like qb-garages Config.VisuallyDamageCars — if false, skip applying SQL engine/body after props.
-- Client spawn clears invincible/strong/proofs and enables engine degradation so collisions can lower engine health (HUD uses native health).
-- Re-apply SQL engine/body on the next tick after spawn so fuel/mod scripts cannot reset health before gameplay.
Config.ReapplySqlDamageNextFrame = true

-- Phantom/hauler-style cabs often lose bodyHealth on crashes but engineHealth stays pegged ~1000. When true, a light client loop copies part of body loss into engine when the engine native barely moves (qb-hud then shows engine damage). Set false if you use a full vehicle-damage script that already handles this.
Config.ApplySyntheticEngineFromBodyDamage = true
Config.SyntheticMinBodyLostPerTick = 4.0 -- native body scale ~0–1000; per ~100ms sample
Config.SyntheticEngineUntouchedEpsilon = 5.0 -- max engine drop in same window to count as "stuck" (avoids double-dip when native engine already moved a little)
Config.SyntheticBodyToEngineRatio = 0.22 -- share of body loss applied as extra engine loss
Config.SyntheticMaxEngineDropPerTick = 120.0 -- safety cap per sample
Config.SyntheticEngineFloor = 120.0 -- do not push engine below this from synthetic alone

-- Push current damage/fuel to SQL every N ms while your job truck is spawned (0 = off). Use for debugging or external dashboards — has DB cost.
Config.SyncTruckStateToDatabaseIntervalMs = 0

-- Pulse re-applies SetVehicleEngineHealth many times after spawn/repair. With core_vehicle's wear-to-native disabled,
-- this fights real crash damage and makes qb-hud look "stuck" until the pulse ends (DB engine is hud-aligned in steps of 10).
-- Leave false unless another resource still overwrites engine health right after spawn.
Config.EngineHealthPulseIntervalMs = 50
Config.EngineHealthPulseCount = 45
-- If > 0, after spawn this reapplies SQL engine/body/tank from DB once — it WILL overwrite crash damage in that moment (e.g. looks like a ~700 cap if DB still says 700). Use 0 unless you know you need it.
Config.ReapplyStoredHealthAfterSpawnMs = 0
Config.EngineHealthPulseAfterSpawn = false
Config.EngineHealthPulseAfterRepair = false

-- If DB engine is already 1000 but the truck is still broken in-world (desync), allow Repair engine anyway — charges this flat fee (0 = free sync).
Config.EngineRepairWhenDbFullFee = 0
-- If false, "Repair engine" is only offered when DB engine is below ~100%. Set true if you use core_vehicle (lets players force-sync when DB looks full).
Config.AllowEngineRepairWhenDbShowsFull = false

-- Damage Thresholds for Payment Reduction
Config.DamageThresholds = {
    excellent = {max = 5, multiplier = 1.0}, -- 0-5% damage = full pay
    good = {max = 15, multiplier = 0.9}, -- 5-15% damage = 90% pay
    fair = {max = 30, multiplier = 0.75}, -- 15-30% damage = 75% pay
    poor = {max = 50, multiplier = 0.5}, -- 30-50% damage = 50% pay
    destroyed = {max = 100, multiplier = 0.0} -- 50%+ damage = delivery failed
}

-- Delivery Marker Settings
Config.DeliveryMarker = {
    type = 30,
    size = {x = 3.0, y = 2.5, z = 10.0},
    color = {r = 255, g = 255, b = 0, a = 150},
    baseRotation = {x = 90.0, y = 0.0, z = 0.0}, -- keep flat
    zOffset = -0.7,
    headingTolerance = 25.0
}

-- Base completion radius (meters). Can be overridden per job with `completionDistance`.
Config.DeliveryCompletionDistance = 3.0

-- ± meters from target Z: trailer must be within this vertical band vs the delivery point (2D distance is used for radius).
Config.DeliveryVerticalBuffer = 5.0

-- Debug settings
-- When true, draws all delivery markers even without an active job.
Config.DebugShowAllDeliveryMarkers = false
-- When true (and DebugShowAllDeliveryMarkers is true), shows job id/heading text above markers.
Config.DebugShowDeliveryMarkerIds = false

-- QB-Target Settings
Config.UseTarget = true
Config.TargetDistance = 2.0

-- Notification Settings
Config.NotificationTime = 5000 -- milliseconds

-- Company account bank transfers (deposit / withdraw tab)
Config.CompanyTransferMinAmount = 1
Config.CompanyTransferMaxAmount = 0 -- 0 = no cap