Config = {}

-- Rod tiers (higher tier = better bonuses while equipped)
Config.Rods = {
    {
        item = 'fishing_rod',
        label = 'Basic Fishing Rod',
        tier = 1,
        requiredLevel = 1,
        rareBonus = 0.00,
        biteTimeMult = 1.00,   -- multiplier on bite wait (lower = faster)
        zoneBonus = 0.00,      -- added to minigame green zone width
        failBaitReduction = 0.00,
    },
    {
        item = 'fishing_rod_pro',
        label = 'Pro Fishing Rod',
        tier = 2,
        requiredLevel = 10,
        rareBonus = 0.05,
        biteTimeMult = 0.90,
        zoneBonus = 0.02,
        failBaitReduction = 0.05,
    },
    {
        item = 'fishing_rod_carbon',
        label = 'Carbon Fishing Rod',
        tier = 3,
        requiredLevel = 20,
        rareBonus = 0.12,
        biteTimeMult = 0.80,
        zoneBonus = 0.04,
        failBaitReduction = 0.10,
    },
}

-- Bait tiers (used when casting — whichever bait item you use)
Config.Baits = {
    {
        item = 'fishing_bait',
        label = 'Worm Bait',
        tier = 1,
        requiredLevel = 1,
        rareBonus = 0.00,
        failBaitReduction = 0.00,
    },
    {
        item = 'fishing_bait_premium',
        label = 'Premium Lure',
        tier = 2,
        requiredLevel = 5,
        rareBonus = 0.08,
        failBaitReduction = 0.25,
    },
    {
        item = 'fishing_bait_golden',
        label = 'Golden Bait',
        tier = 3,
        requiredLevel = 25,
        rareBonus = 0.18,
        failBaitReduction = 0.50,
    },
}

--[[
    Hybrid leveling:
    - Catch fish for XP (rares give more)
    - Soft bonuses every level (rare %, sell %, zone, bite speed)
    - Soft gates on higher rods/baits (requiredLevel)
    - Milestone unlocks for bigger jumps
]]
Config.Leveling = {
    enabled = true,
    maxLevel = 25,
    -- XP needed to go from level L -> L+1 = floor(xpBase * L ^ xpGrowth)
    xpBase = 75,
    xpGrowth = 1.22,
    -- Higher levels grant more XP per catch to offset the steeper XP curve
    xpGainByLevel = {
        enabled = true,
        -- Final XP mult = 1.0 + (level - 1) * perLevel  (capped at maxMult)
        -- e.g. level 1 = 1.00x, level 10 = 1.45x, level 25 = 2.20x
        perLevel = 0.05,
        maxMult = 2.5,
    },
    -- Consecutive successful catches (session) add bonus XP
    streak = {
        enabled = true,
        max = 5,
        bonusPer = 0.05, -- +5% XP per streak stack
    },
    -- Soft stacking bonuses per level above 1
    perLevel = {
        rareBonus = 0.002,       -- +0.2% rare chance per level
        sellBonus = 0.005,       -- +0.5% sell price per level
        zoneBonus = 0.001,       -- +0.1% wider green zone per level
        biteTimeReduce = 0.004,  -- faster bites (mult -= this each level)
    },
    -- Bigger one-off bonuses / multipliers at specific levels
    milestones = {
        [5]  = { sellBonus = 0.05 },
        [10] = { rareBonus = 0.02 },
        [15] = { zoneBonus = 0.03 },
        [20] = { dailyLimitMult = 1.10 }, -- +10% daily catch limit
        [25] = { rareSellBonus = 0.15 },  -- +15% sell on rare fish only
    },
}

-- Wait for a bite (seconds) — modified by equipped rod tier
Config.BiteTimeMin = 8
Config.BiteTimeMax = 15

-- Chance (0.0 - 1.0) that bait is consumed on a failed catch
Config.FailBaitConsumeChance = 0.40

-- How close the player must be to water (metres). Also allows shallow standing in water.
Config.MaxWaterDistance = 3.0

-- Rod prop + fishing animations (single prop — no scenario swap)
Config.RodProp = `prop_fishing_rod_01`
Config.RodBone = 60309 -- SKEL_R_Hand
Config.AnimDict = 'amb@world_human_stand_fishing@idle_a'
Config.AnimName = 'idle_c' -- loop while waiting for a bite
-- Cast uses a visible forehand swing; the built-in fishing clips are only idle fidgets.
Config.CastAnim = {
    dict = 'mini@tennis',
    name = 'forehand_bs_hi',
    duration = 500,
    blendIn = 8.0,
    blendOut = 8.0,
    flag = 48, -- upper body + player control, so it reads as an arm cast
}

-- Prop attach offsets (tuned for fishing anims)
Config.RodAttach = {
    x = 0.0, y = 0.0, z = 0.0,
    rx = 0.0, ry = 0.0, rz = 0.0,
}

-- Key to put the rod away while it is equipped (not during minigame)
Config.CancelKey = 73 -- X

-- Minigame settings
Config.Minigame = {
    -- Green catch zone as a fraction of the bar (0.0 - 1.0). Centered. (smaller = harder)
    zoneWidth = 0.08,
    -- Random pass speed: how long one full left→right pass takes (ms). Lower = faster/harder.
    passDurationMin = 850,
    passDurationMax = 2600,
    -- How many times the slider may cross the bar before an auto-fail
    maxPasses = 3,
    -- Rare fish require this many successful E presses in a row
    rareChecks = 2,
}

-- Short native sound played on fishing level-up
Config.LevelUpSound = {
    name = 'Mission_Pass_Notify',
    set = 'DLC_HEISTS_GENERAL_FRONTEND_SOUNDS',
}

-- Catch limit per reset period (daily by default).
Config.CatchLimit = {
    enabled = true,
    max = 150,
    resetHour = 0, -- Hour of day (0-23) when the catch count resets.
}

-- Chance (0.0 - 1.0) that a successful catch rolls from the RARE table instead of the common one.
Config.RareCatchChance = 0.10

-- Common fish loot table (higher weight = more common). `price` = sell value each. `xp` = fishing XP.
Config.Fish = {
    { item = 'fish_perch',   label = 'Perch',   weight = 30, price = 25,  xp = 9 },
    { item = 'fish_trout',   label = 'Trout',   weight = 25, price = 40,  xp = 13 },
    { item = 'fish_bass',    label = 'Bass',    weight = 20, price = 55,  xp = 17 },
    { item = 'fish_catfish', label = 'Catfish', weight = 15, price = 70,  xp = 20 },
    { item = 'fish_salmon',  label = 'Salmon',  weight = 8,  price = 110, xp = 28 },
    { item = 'fish_pike',    label = 'Pike',    weight = 2,  price = 160, xp = 44 },
}

-- Rare fish loot table (rolled only when RareCatchChance hits).
Config.RareFish = {
    { item = 'fish_tuna',      label = 'Bluefin Tuna',   weight = 40, price = 350,  xp = 45 },
    { item = 'fish_stingray',  label = 'Stingray',       weight = 30, price = 500,  xp = 60 },
    { item = 'fish_shark',     label = 'Reef Shark',     weight = 20, price = 800,  xp = 90 },
    { item = 'fish_pearl',     label = 'Giant Pearl',    weight = 8,  price = 1500, xp = 135 },
    { item = 'fish_goldenkoi', label = 'Golden Koi',     weight = 2,  price = 3000, xp = 188 },
}

-- Sell point: fisherman ped you can sell your catch to.
Config.SellPoint = {
    enabled = true,
    ped = `s_m_m_cntrybar_01`,
    coords = vector4(-1817.55, -1193.72, 14.31, 315.0), -- Del Perro Pier area
    scenario = 'WORLD_HUMAN_CLIPBOARD',
    blip = {
        enabled = true,
        sprite = 356,
        color = 3,
        scale = 0.8,
        label = 'Fish Market',
    },
    targetLabel = 'Sell Fish',
    targetIcon = 'fas fa-fish',
    targetDistance = 2.5,
}

-- Fishing supplies shop is handled by qb-shops (see Config.Products['fishing'] / Locations['fishingshop']).
