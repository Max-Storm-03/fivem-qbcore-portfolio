local QBCore = exports['qb-core']:GetCoreObject()

--- source -> { casting, rodItem, baitItem }
local fishing = {}
local catchStreak = {} --- source -> consecutive successful catches (session)

local rodByItem, baitByItem = {}, {}

for i = 1, #Config.Rods do
    rodByItem[Config.Rods[i].item] = Config.Rods[i]
end
for i = 1, #Config.Baits do
    baitByItem[Config.Baits[i].item] = Config.Baits[i]
end

local function mapNotifyType(ntype)
    ntype = ntype or 'info'
    if ntype == 'primary' or ntype == 'inform' then return 'info' end
    if ntype == 'warning' then return 'warn' end
    return ntype
end

local function notify(src, msg, ntype, length, options)
    ntype = mapNotifyType(ntype)
    if GetResourceState('RxNotify') == 'started' then
        TriggerClientEvent('RxNotify:Notify', src, nil, msg, ntype, length, options)
        return
    end
    TriggerClientEvent('QBCore:Notify', src, msg, ntype, length)
end

local function hasItem(src, item, amount)
    amount = amount or 1
    return exports['ps-inventory']:HasItem(src, item, amount)
end

local function removeItem(src, item, amount)
    amount = amount or 1
    return exports['ps-inventory']:RemoveItem(src, item, amount)
end

local function addItem(src, item, amount)
    amount = amount or 1
    return exports['ps-inventory']:AddItem(src, item, amount, false, {}, 'aq-fishing')
end

local function refreshInventory(src)
    TriggerClientEvent('ps-inventory:client:UpdatePlayerInventory', src, false)
end

local function getRodDef(item)
    return item and rodByItem[item] or nil
end

local function getBaitDef(item)
    return item and baitByItem[item] or nil
end

local function pickFromTable(fishTable)
    local total = 0
    for i = 1, #fishTable do
        total = total + (fishTable[i].weight or 1)
    end

    local roll = math.random() * total
    local cumulative = 0
    for i = 1, #fishTable do
        cumulative = cumulative + (fishTable[i].weight or 1)
        if roll <= cumulative then
            return fishTable[i]
        end
    end
    return fishTable[#fishTable]
end

local function pickFish(rareChance, forceRare)
    if forceRare == true then
        if Config.RareFish and #Config.RareFish > 0 then
            return pickFromTable(Config.RareFish), true
        end
        return pickFromTable(Config.Fish), false
    elseif forceRare == false then
        return pickFromTable(Config.Fish), false
    end

    rareChance = math.min(0.95, math.max(0.0, rareChance or Config.RareCatchChance or 0))
    if Config.RareFish and #Config.RareFish > 0 and math.random() <= rareChance then
        return pickFromTable(Config.RareFish), true
    end
    return pickFromTable(Config.Fish), false
end

local function getFailBaitChance(rodItem, baitItem)
    local chance = Config.FailBaitConsumeChance or 0
    local rod = getRodDef(rodItem)
    local bait = getBaitDef(baitItem)
    if rod then chance = chance - (rod.failBaitReduction or 0) end
    if bait then chance = chance * (1.0 - (bait.failBaitReduction or 0)) end
    return math.max(0.0, math.min(1.0, chance))
end

local function findBaitForAutoCast(src, preferred)
    if preferred and hasItem(src, preferred, 1) then
        return preferred
    end
    for i = 1, #Config.Baits do
        local bait = Config.Baits[i].item
        if hasItem(src, bait, 1) then
            return bait
        end
    end
    return nil
end

--- Sellable fish lookup (server-authoritative).
local sellPrices = {}
do
    for _, list in ipairs({ Config.Fish, Config.RareFish }) do
        if list then
            local isRareList = list == Config.RareFish
            for i = 1, #list do
                local f = list[i]
                if f.item and f.price then
                    sellPrices[f.item] = {
                        price = f.price,
                        label = f.label or f.item,
                        xp = tonumber(f.xp) or 10,
                        rare = isRareList,
                    }
                end
            end
        end
    end
end

--------------------------------------------------------------------------------
-- Leveling
--------------------------------------------------------------------------------

local function levelingEnabled()
    return Config.Leveling and Config.Leveling.enabled == true
end

local function xpToNext(level)
    local cfg = Config.Leveling
    local maxLevel = cfg.maxLevel or 25
    if level >= maxLevel then return 0 end
    local base = cfg.xpBase or 75
    local growth = cfg.xpGrowth or 1.22
    return math.max(1, math.floor(base * (level ^ growth)))
end

local function getFishingLevelData(Player)
    local meta = Player.PlayerData.metadata or {}
    local level = math.max(1, tonumber(meta.fishing_level) or 1)
    local xp = math.max(0, tonumber(meta.fishing_xp) or 0)
    local maxLevel = (Config.Leveling and Config.Leveling.maxLevel) or 25
    if level > maxLevel then level = maxLevel end
    return level, xp, maxLevel
end

local function getLevelBonuses(level)
    local bonuses = {
        rareBonus = 0.0,
        sellBonus = 0.0,
        zoneBonus = 0.0,
        biteTimeMult = 1.0,
        dailyLimitMult = 1.0,
        rareSellBonus = 0.0,
    }

    if not levelingEnabled() then return bonuses end

    local cfg = Config.Leveling
    local per = cfg.perLevel or {}
    local levelsAbove = math.max(0, level - 1)

    bonuses.rareBonus = (per.rareBonus or 0) * levelsAbove
    bonuses.sellBonus = (per.sellBonus or 0) * levelsAbove
    bonuses.zoneBonus = (per.zoneBonus or 0) * levelsAbove
    bonuses.biteTimeMult = math.max(0.55, 1.0 - ((per.biteTimeReduce or 0) * levelsAbove))

    for milestoneLevel, bonus in pairs(cfg.milestones or {}) do
        local ml = tonumber(milestoneLevel)
        if ml and level >= ml and type(bonus) == 'table' then
            bonuses.rareBonus = bonuses.rareBonus + (bonus.rareBonus or 0)
            bonuses.sellBonus = bonuses.sellBonus + (bonus.sellBonus or 0)
            bonuses.zoneBonus = bonuses.zoneBonus + (bonus.zoneBonus or 0)
            bonuses.rareSellBonus = bonuses.rareSellBonus + (bonus.rareSellBonus or 0)
            if bonus.dailyLimitMult and bonus.dailyLimitMult > bonuses.dailyLimitMult then
                bonuses.dailyLimitMult = bonus.dailyLimitMult
            end
            if bonus.biteTimeMult then
                bonuses.biteTimeMult = bonuses.biteTimeMult * bonus.biteTimeMult
            end
        end
    end

    return bonuses
end

local function canUseFishingItem(Player, item, kind)
    if not levelingEnabled() then return true end
    local level = getFishingLevelData(Player)
    local def = kind == 'rod' and getRodDef(item) or getBaitDef(item)
    local required = (def and def.requiredLevel) or 1
    if level < required then
        return false, ('You need fishing level %s to use %s (you are level %s).'):format(required, (def and def.label) or item, level)
    end
    return true
end

local function enrichRodForClient(rodItem, Player)
    local rod = getRodDef(rodItem)
    if not rod then return nil end

    local level = getFishingLevelData(Player)
    local bonuses = getLevelBonuses(level)
    return {
        item = rod.item,
        label = rod.label,
        tier = rod.tier,
        rareBonus = rod.rareBonus,
        failBaitReduction = rod.failBaitReduction,
        biteTimeMult = (rod.biteTimeMult or 1.0) * (bonuses.biteTimeMult or 1.0),
        zoneBonus = (rod.zoneBonus or 0.0) + (bonuses.zoneBonus or 0.0),
    }
end

local function getRareChance(rodItem, baitItem, Player)
    local chance = Config.RareCatchChance or 0
    local rod = getRodDef(rodItem)
    local bait = getBaitDef(baitItem)
    if rod then chance = chance + (rod.rareBonus or 0) end
    if bait then chance = chance + (bait.rareBonus or 0) end
    if Player and levelingEnabled() then
        local level = getFishingLevelData(Player)
        chance = chance + (getLevelBonuses(level).rareBonus or 0)
    end
    return chance
end

local function addFishingXp(Player, src, amount)
    if not levelingEnabled() or not Player or amount <= 0 then
        local level = Player and select(1, getFishingLevelData(Player)) or 1
        return false, level, 0, 0, amount
    end

    local level, xp, maxLevel = getFishingLevelData(Player)
    if level >= maxLevel then
        Player.Functions.SetMetaData('fishing_level', maxLevel)
        Player.Functions.SetMetaData('fishing_xp', 0)
        return false, maxLevel, 0, 0, amount
    end

    xp = xp + amount
    local leveledUp = false
    local levelsGained = 0

    while level < maxLevel do
        local needed = xpToNext(level)
        if xp < needed then break end
        xp = xp - needed
        level = level + 1
        leveledUp = true
        levelsGained = levelsGained + 1
    end

    if level >= maxLevel then
        level = maxLevel
        xp = 0
    end

    Player.Functions.SetMetaData('fishing_level', level)
    Player.Functions.SetMetaData('fishing_xp', xp)

    if leveledUp then
        TriggerClientEvent('aq-fishing:client:levelUp', src, level)
        notify(src, ('Fishing level up! You are now level %s.'):format(level), 'success', 5000, { confetti = true })
        if levelsGained > 1 then
            notify(src, ('(+%s levels)'):format(levelsGained), 'info')
        end
    end

    return leveledUp, level, xp, xpToNext(level), amount
end

local function awardCatchXp(Player, src, fishItem, isRare)
    if not levelingEnabled() then
        return 0, false, 1, 0, 0
    end

    local entry = sellPrices[fishItem]
    local baseXp = entry and entry.xp or (isRare and 50 or 10)

    local streak = catchStreak[src] or 0
    local streakCfg = Config.Leveling.streak
    local mult = 1.0
    if streakCfg and streakCfg.enabled then
        local stacks = math.min(streak, streakCfg.max or 5)
        mult = 1.0 + (stacks * (streakCfg.bonusPer or 0.05))
    end

    -- Higher fishing level = more XP per catch (offsets steeper XP curve)
    local levelCfg = Config.Leveling.xpGainByLevel
    if levelCfg and levelCfg.enabled then
        local level = select(1, getFishingLevelData(Player))
        local per = levelCfg.perLevel or 0.05
        local maxMult = levelCfg.maxMult or 2.5
        local levelMult = 1.0 + (math.max(0, level - 1) * per)
        if levelMult > maxMult then levelMult = maxMult end
        mult = mult * levelMult
    end

    local xpGain = math.floor(baseXp * mult + 0.5)
    local leveledUp, level, xp, needed = addFishingXp(Player, src, xpGain)
    return xpGain, leveledUp, level, xp, needed
end

--------------------------------------------------------------------------------
-- Daily catch limit
--------------------------------------------------------------------------------

local function getResetPeriod()
    local resetHour = (Config.CatchLimit and Config.CatchLimit.resetHour) or 0
    local offset = resetHour * 3600
    return math.floor((os.time() - offset) / 86400)
end

local function syncCatchLimit(Player)
    if not Config.CatchLimit or not Config.CatchLimit.enabled then
        return 0
    end

    local period = getResetPeriod()
    local meta = Player.PlayerData.metadata or {}
    local storedPeriod = tonumber(meta.fishing_period) or 0
    local count = tonumber(meta.fishing_catches) or 0

    if storedPeriod ~= period then
        count = 0
        Player.Functions.SetMetaData('fishing_period', period)
        Player.Functions.SetMetaData('fishing_catches', 0)
    end

    return count
end

local function getDailyMax(Player)
    local max = (Config.CatchLimit and Config.CatchLimit.max) or 150
    if levelingEnabled() then
        local level = getFishingLevelData(Player)
        local bonuses = getLevelBonuses(level)
        max = math.floor(max * (bonuses.dailyLimitMult or 1.0) + 0.5)
    end
    return max
end

local function getRemainingCatches(Player)
    if not Config.CatchLimit or not Config.CatchLimit.enabled then
        return nil
    end

    local count = syncCatchLimit(Player)
    local max = getDailyMax(Player)
    return math.max(0, max - count), max
end

local function canCatchFish(Player)
    if not Config.CatchLimit or not Config.CatchLimit.enabled then
        return true
    end

    local remaining = getRemainingCatches(Player)
    return remaining > 0
end

local function incrementCatchCount(Player)
    if not Config.CatchLimit or not Config.CatchLimit.enabled then
        return
    end

    syncCatchLimit(Player)
    local count = (tonumber(Player.PlayerData.metadata.fishing_catches) or 0) + 1
    Player.Functions.SetMetaData('fishing_catches', count)
end

local function catchLimitMessage(Player)
    local remaining, max = getRemainingCatches(Player)
    if remaining <= 0 then
        return ('You have reached the fishing limit (%s/%s). Come back after the daily reset.'):format(max, max)
    end
    return nil
end

local function resetCatchLimit(Player)
    if not Player then return false end
    Player.Functions.SetMetaData('fishing_period', getResetPeriod())
    Player.Functions.SetMetaData('fishing_catches', 0)
    return true
end

--------------------------------------------------------------------------------
-- Commands
--------------------------------------------------------------------------------

QBCore.Commands.Add('fishlevel', 'Check your fishing level', {}, false, function(source)
    local Player = QBCore.Functions.GetPlayer(source)
    if not Player then return end
    if not levelingEnabled() then
        notify(source, 'Fishing leveling is disabled.', 'error')
        return
    end

    local level, xp, maxLevel = getFishingLevelData(Player)
    local needed = xpToNext(level)
    if level >= maxLevel then
        notify(source, ('Fishing level %s/%s (MAX)'):format(level, maxLevel), 'success')
    else
        notify(source, ('Fishing level %s/%s — %s/%s XP'):format(level, maxLevel, xp, needed), 'info')
    end
end)

QBCore.Commands.Add('resetfishinglimit', 'Reset a player\'s daily fishing catch limit (Admin)', {
    { name = 'id', help = 'Player server ID' },
}, true, function(source, args)
    local targetId = tonumber(args[1])
    if not targetId then
        notify(source, 'Invalid player ID.', 'error')
        return
    end

    local Target = QBCore.Functions.GetPlayer(targetId)
    if not Target then
        notify(source, 'Player not found or not online.', 'error')
        return
    end

    if not resetCatchLimit(Target) then
        notify(source, 'Failed to reset fishing limit.', 'error')
        return
    end

    local max = getDailyMax(Target)
    local targetName = GetPlayerName(targetId) or ('ID %s'):format(targetId)
    notify(source, ('Reset fishing limit for %s (%s). They can catch %s fish again today.'):format(targetName, targetId, max), 'success')
    notify(targetId, 'An admin has reset your daily fishing limit.', 'success')
end, 'admin')

QBCore.Commands.Add('setfishlevel', 'Set a player\'s fishing level (Admin)', {
    { name = 'id', help = 'Player server ID' },
    { name = 'level', help = 'Level (1-max)' },
}, true, function(source, args)
    local targetId = tonumber(args[1])
    local newLevel = tonumber(args[2])
    if not targetId or not newLevel then
        notify(source, 'Usage: /setfishlevel [id] [level]', 'error')
        return
    end

    local Target = QBCore.Functions.GetPlayer(targetId)
    if not Target then
        notify(source, 'Player not found or not online.', 'error')
        return
    end

    local maxLevel = (Config.Leveling and Config.Leveling.maxLevel) or 25
    newLevel = math.floor(math.max(1, math.min(maxLevel, newLevel)))
    Target.Functions.SetMetaData('fishing_level', newLevel)
    Target.Functions.SetMetaData('fishing_xp', 0)
    notify(source, ('Set fishing level for %s to %s.'):format(GetPlayerName(targetId) or targetId, newLevel), 'success')
    notify(targetId, ('An admin set your fishing level to %s.'):format(newLevel), 'success')
end, 'admin')

--------------------------------------------------------------------------------
-- Useable items
--------------------------------------------------------------------------------

for i = 1, #Config.Rods do
    local rodItem = Config.Rods[i].item
    QBCore.Functions.CreateUseableItem(rodItem, function(source, item)
        local Player = QBCore.Functions.GetPlayer(source)
        if not Player then return end
        local ok, reason = canUseFishingItem(Player, rodItem, 'rod')
        if not ok then
            notify(source, reason, 'error')
            return
        end
        TriggerClientEvent('aq-fishing:client:useRod', source, rodItem)
    end)
end

for i = 1, #Config.Baits do
    local baitItem = Config.Baits[i].item
    QBCore.Functions.CreateUseableItem(baitItem, function(source, item)
        local Player = QBCore.Functions.GetPlayer(source)
        if not Player then return end
        local ok, reason = canUseFishingItem(Player, baitItem, 'bait')
        if not ok then
            notify(source, reason, 'error')
            return
        end
        TriggerClientEvent('aq-fishing:client:useBait', source, baitItem)
    end)
end

--------------------------------------------------------------------------------
-- Events
--------------------------------------------------------------------------------

RegisterNetEvent('aq-fishing:server:requestCatchLimit', function()
    local src = source
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player then return end

    local remaining, max = getRemainingCatches(Player)
    local level, xp, maxLevel = nil, nil, nil
    local xpNeeded = nil
    if levelingEnabled() then
        level, xp, maxLevel = getFishingLevelData(Player)
        xpNeeded = xpToNext(level)
    end

    TriggerClientEvent('aq-fishing:client:catchLimit', src, remaining, max, level, xp, xpNeeded, maxLevel)
end)

RegisterNetEvent('aq-fishing:server:prepareCatch', function()
    local src = source
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player then return end

    local state = fishing[src]
    -- Session may still be active even if casting flag got cleared mid-wait
    if not state then
        notify(src, 'Cast expired. Use bait again.', 'error')
        return
    end

    local rodItem = state.rodItem
    local baitItem = state.baitItem
    if not getRodDef(rodItem) or not getBaitDef(baitItem) then
        notify(src, 'Missing rod or bait.', 'error')
        return
    end

    state.casting = true

    local chance = getRareChance(rodItem, baitItem, Player)
    local roll = math.random()
    local isRare = (Config.RareFish and #Config.RareFish > 0) and (roll <= math.min(0.95, math.max(0.0, chance)))
    local checksNeeded = isRare and (tonumber(Config.Minigame.rareChecks) or 2) or 1

    state.isRare = isRare and true or false
    state.checksNeeded = checksNeeded
    state.awaitingMinigame = true

    local enriched = enrichRodForClient(rodItem, Player)
    local zoneWidth = (Config.Minigame.zoneWidth or 0.08) + ((enriched and enriched.zoneBonus) or 0.0)
    zoneWidth = math.max(0.045, math.min(0.35, zoneWidth))

    local minDur = tonumber(Config.Minigame.passDurationMin) or 850
    local maxDur = tonumber(Config.Minigame.passDurationMax) or 2600
    if maxDur < minDur then maxDur = minDur end
    local passDuration = math.random(math.floor(minDur), math.floor(maxDur))

    TriggerClientEvent('aq-fishing:client:startMinigame', src, {
        zoneWidth = zoneWidth,
        passDuration = passDuration,
        maxPasses = tonumber(Config.Minigame.maxPasses) or 3,
        checksNeeded = checksNeeded,
        isRare = state.isRare,
    })
end)

RegisterNetEvent('aq-fishing:server:tryCast', function(rodItem, baitItem)
    local src = source
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player then return end

    if fishing[src] and fishing[src].casting then
        notify(src, 'You are already fishing.', 'error')
        return
    end

    if not getRodDef(rodItem) or not hasItem(src, rodItem, 1) then
        notify(src, 'You need a fishing rod.', 'error')
        return
    end

    if not getBaitDef(baitItem) or not hasItem(src, baitItem, 1) then
        notify(src, 'You need fishing bait.', 'error')
        return
    end

    local okRod, rodReason = canUseFishingItem(Player, rodItem, 'rod')
    if not okRod then
        notify(src, rodReason, 'error')
        return
    end

    local okBait, baitReason = canUseFishingItem(Player, baitItem, 'bait')
    if not okBait then
        notify(src, baitReason, 'error')
        return
    end

    local limitMsg = catchLimitMessage(Player)
    if limitMsg then
        notify(src, limitMsg, 'error')
        return
    end

    fishing[src] = {
        casting = true,
        rodItem = rodItem,
        baitItem = baitItem,
    }

    TriggerClientEvent('aq-fishing:client:castAllowed', src, rodItem, baitItem, enrichRodForClient(rodItem, Player))
end)

RegisterNetEvent('aq-fishing:server:minigameResult', function(success)
    local src = source
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player then return end

    local state = fishing[src]
    if not state or not state.casting then
        return
    end

    local rodItem = state.rodItem
    local baitItem = state.baitItem
    state.casting = false

    if not getRodDef(rodItem) or not hasItem(src, rodItem, 1) then
        fishing[src] = nil
        catchStreak[src] = 0
        notify(src, 'You need a fishing rod.', 'error')
        return
    end

    success = success == true
    local baitTaken = false
    local canAutoCast = false
    local fishLabel = nil
    local xpGain, leveledUp, level, xp, xpNeeded = 0, false, nil, nil, nil

    if success then
        if not canCatchFish(Player) then
            local limitMsg = catchLimitMessage(Player)
            notify(src, limitMsg or 'You have reached the fishing limit for today.', 'error')
            TriggerClientEvent('aq-fishing:client:catchResult', src, false, nil, false, false, false, true, 0, rodItem, baitItem)
            fishing[src] = nil
            catchStreak[src] = 0
            return
        end

        if not getBaitDef(baitItem) or not hasItem(src, baitItem, 1) then
            notify(src, 'You need fishing bait.', 'error')
            TriggerClientEvent('aq-fishing:client:catchResult', src, false, nil, false, false, false, false, rodItem, baitItem)
            fishing[src] = nil
            catchStreak[src] = 0
            return
        end

        local fish, isRare = pickFish(nil, state.isRare == true)
        fishLabel = fish.label

        if not addItem(src, fish.item, 1) then
            notify(src, 'Your inventory is full.', 'error')
            TriggerClientEvent('aq-fishing:client:catchResult', src, false, nil, false, false, false, false, rodItem, baitItem)
            fishing[src] = nil
            catchStreak[src] = 0
            return
        end

        incrementCatchCount(Player)
        baitTaken = removeItem(src, baitItem, 1) and true or false
        refreshInventory(src)

        -- XP uses streak BEFORE incrementing this success (rewarding the chain you're on)
        xpGain, leveledUp, level, xp, xpNeeded = awardCatchXp(Player, src, fish.item, isRare)
        catchStreak[src] = math.min(((catchStreak[src] or 0) + 1), ((Config.Leveling.streak and Config.Leveling.streak.max) or 5))

        local remaining = getRemainingCatches(Player)
        local nextBait = findBaitForAutoCast(src, baitItem)

        -- Next bait must also meet level requirement
        if nextBait then
            local okNext = canUseFishingItem(Player, nextBait, 'bait')
            if not okNext then
                nextBait = nil
                for i = 1, #Config.Baits do
                    local candidate = Config.Baits[i].item
                    if hasItem(src, candidate, 1) and canUseFishingItem(Player, candidate, 'bait') then
                        nextBait = candidate
                        break
                    end
                end
            end
        end

        if nextBait and canCatchFish(Player) then
            canAutoCast = true
            fishing[src] = {
                casting = true,
                rodItem = rodItem,
                baitItem = nextBait,
            }
        else
            fishing[src] = nil
        end

        TriggerClientEvent(
            'aq-fishing:client:catchResult',
            src,
            true,
            fishLabel,
            baitTaken,
            canAutoCast,
            isRare == true,
            false,
            remaining,
            rodItem,
            nextBait,
            xpGain,
            level,
            xp,
            xpNeeded,
            enrichRodForClient(rodItem, Player)
        )
    else
        catchStreak[src] = 0
        local failChance = getFailBaitChance(rodItem, baitItem)
        if hasItem(src, baitItem, 1) and math.random() <= failChance then
            baitTaken = removeItem(src, baitItem, 1) and true or false
            refreshInventory(src)
        end

        fishing[src] = nil
        TriggerClientEvent('aq-fishing:client:catchResult', src, false, nil, baitTaken, false, false, false, nil, rodItem, baitItem)
    end
end)

RegisterNetEvent('aq-fishing:server:stop', function()
    local src = source
    fishing[src] = nil
    catchStreak[src] = 0
end)

RegisterNetEvent('aq-fishing:server:sellAll', function()
    local src = source
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player then return end

    local bonuses = getLevelBonuses(select(1, getFishingLevelData(Player)))
    local sellMult = 1.0 + (bonuses.sellBonus or 0)
    local rareSellMult = sellMult + (bonuses.rareSellBonus or 0)

    local totalPayout = 0
    local totalCount = 0

    for itemName, data in pairs(sellPrices) do
        local invItem = Player.Functions.GetItemByName(itemName)
        while invItem and invItem.amount and invItem.amount > 0 do
            local amount = invItem.amount
            if removeItem(src, itemName, amount) then
                local mult = data.rare and rareSellMult or sellMult
                totalPayout = totalPayout + math.floor(data.price * amount * mult + 0.5)
                totalCount = totalCount + amount
            else
                break
            end
            invItem = Player.Functions.GetItemByName(itemName)
        end
    end

    if totalCount <= 0 then
        notify(src, 'You have no fish to sell.', 'error')
        return
    end

    Player.Functions.AddMoney('cash', totalPayout, 'fishing-sell')
    refreshInventory(src)
    notify(src, ('Sold %sx fish for $%s'):format(totalCount, totalPayout), 'success')
end)

AddEventHandler('playerDropped', function()
    local src = source
    fishing[src] = nil
    catchStreak[src] = nil
end)
