-- Wounds. An unbandaged one costs health all the time, a bleeding one twice, so it is seen to as soon as nobody is close,
-- even in the middle of a flight. The bandaging is the game's own action, with the animation and time a player needs:
--   the worst wound first, bleeding ones before all others;
--   with the best clean thing at hand; if there is none and it bleeds, clothes are torn up (first those not worn, then
--   the smallest); with a dirty rag when nothing else is left; and before it bleeds to death, the trousers;
--   a bandage that got dirty is changed when there is a clean one;
--   with nobody about and time for it, the rest of what a player can do: a deep wound is sewn up, a burn washed, a broken
--   bone splinted, a wound that festers disinfected; pills against pain and antibiotics are taken. What for: the aches of
--   the arms take their strength (not even painkillers give that back, but stitches, splints and bandages do), pain keeps
--   from sleep, and disinfecting hurts so much itself that arms are only done under a roof;
--   glass in a wound is taken out first, or it bleeds for ever: with tweezers, else with the fingers, as a player does it;
--   and off the broken glass on the floor before that, when the shoes are gone. Whoever is without shoes does not walk
--   over it either: what lies on the way is picked up, as a player can do. Better shoes: KinWastes/Gear.

require "KinWastes/Journal"
require "TimedActions/ISBaseTimedAction"
require "TimedActions/ISApplyBandage"
require "TimedActions/ISRemoveGlass"
require "TimedActions/ISPickupBrokenGlass"
require "TimedActions/ISDisinfect"
require "TimedActions/ISStitch"
require "TimedActions/ISSplint"
require "TimedActions/ISCleanBurn"
require "TimedActions/ISTakePillAction"
require "TimedActions/ISEatFoodAction"

local K = KinWastes
local M = {
    LOOK_MS = 1000,         -- so often the body is looked over
    START_TILES = 6,        -- nobody standing closer than this ...
    HUNTED_TILES = 10,      -- ... and nobody closer than this after it: begin ...
    SLOW_TILES = 7,         -- ... or than this, when it bleeds and none of them sprints (seen in game, 0.0.36: bled to death ahead of four slow ones)
    STOP_TILES = 4,         -- somebody closer than this: leave off
    RETRY_MS = 3000,        -- after a try that failed
    FETCHED_MS = 60000,     -- what it took out of the bag stays at hand for so long
    MAX_FAILS = 3,          -- in a row: then PAUSE_MS without another try
    PAUSE_MS = 60000,
    LONGEST_MS = 20000,     -- no bandaging takes this long
    CRAFT_TIMES = 5,        -- a recipe takes a player so many times what it says (ISHandcraftAction:getDuration)
    OFF_TILES = 3,          -- from broken glass on the floor to a place without, not farther than this
    OFF_MS = 5000,          -- and no second try for so long
    AHEAD_TILES = 0.9,      -- without shoes: glass on the way is seen in time
    SWEEPS = 3,             -- tries to pick up the same glass
    SHEET_RAGS = 10,        -- as the recipe RipSheets
    CALM_TILES = 12,        -- treatment that can wait: nobody on its feet closer than this ...
    CALM_HUNTED = 18,       -- ... and nobody closer than this after it
    FIRST_STOP = 40,        -- bleeding with less health than this: the bandage before everything else
    PAIN = 2,               -- a painkiller from this level of the moodle on: it keeps from sleep
    ALCOHOL = 0.4,          -- strong enough to disinfect with (ISHealthPanel, HDisinfect) ...
    DOSE = 0.15,            -- ... and so many litres each time
    WASH_POWER = 2,         -- a burn is washed with a bandage at least this good (HCleanBurn), and one is kept
    CLEAN = 10,             -- dirt and blood, in percent, that clothes to tear up may have
    KIT = 3,                -- at most this many rags to begin with
    RAG = "Base.RippedSheets",
    SHARDS = "BrokenGlass", -- what a player has in the pocket after picking it up
    CLOTH = "Base.BurlapPiece",     -- what a player holds while tearing (prop2 of the timedAction RipClothing)
}
K.Mend = M

----- what is there to bandage with -----

local function each(list, f)
    for i = 0, list:size() - 1 do f(list:get(i)) end
end

-- The best clean bandage and the best dirty one, and how many clean ones there are
local function bandages(body)
    local clean, dirty, count = nil, nil, 0
    each(body:getInventory():getItems(), function(item)
        if not item:isCanBandage() or item:getBandagePower() <= 0 then return end
        if item:isInfected() or item:getType():find("Dirty") then
            dirty = dirty or item
            return
        end
        count = count + 1
        if not clean or item:getBandagePower() + (item:isAlcoholic() and 2 or 0)
                > clean:getBandagePower() + (clean:isAlcoholic() and 2 or 0) then clean = item end
    end)
    return clean, dirty, count
end

function M.supply(body)
    local _, _, count = bandages(body)
    return count
end

-- Without it the NPC would stand there in its underwear: the last thing to be torn up
local function coversLegs(item)
    local where = tostring(item:getBodyLocation()):lower()
    for _, part in ipairs({ "pants", "legs", "skirt", "dress", "shorts", "boilersuit" }) do
        if where:find(part, 1, true) then return true end
    end
    return false
end

-- What a player can tear up with bare hands, too; everything else wants scissors
local function clothes(body, last)
    local best, bestCost
    each(body:getInventory():getItems(), function(item)
        if item:hasTag(ItemTag.SHEET) and not item:isFavorite() then best, bestCost = item, -1 end
        if not instanceof(item, "Clothing") or not item:hasTag(ItemTag.RIP_CLOTHING_COTTON) or item:isFavorite() then return end
        local worn = body:isEquippedClothing(item)
        if worn and not last and coversLegs(item) then return end
        local cost = item:getNbrOfCoveredParts() + (worn and 100 or 0)
        if not best or cost < bestCost then best, bestCost = item, cost end
    end)
    return best
end

-- Something lying about that makes clean rags: what a player tears up without a second thought
function M.tearable(item)
    if item:isFavorite() then return false end
    if item:hasTag(ItemTag.SHEET) then return true end
    return instanceof(item, "Clothing") and item:hasTag(ItemTag.RIP_CLOTHING_COTTON)
        and item:getDirtiness() + item:getBloodLevel() < M.CLEAN
end

-- As many rags as the game's recipes give (RipSheets; RecipeCodeOnCreate.ripClothing), dirty ones from dirty clothes
local function tear(body, item)
    if item:hasTag(ItemTag.SHEET) then
        body:getInventory():Remove(item)
        for _ = 1, M.SHEET_RAGS do body:getInventory():AddItem(M.RAG) end
        return
    end
    local most = math.max(1, item:getNbrOfCoveredParts() - item:getHolesNumber() - item:getPatchesNumber())
    local count = most == 1 and 1 or ZombRand(2, most + 1)
    count = math.max(1, math.min(most, count + math.floor(body:getPerkLevel(Perks.Tailoring) / 2)))
    local filth, inventory = item:getDirtiness() + item:getBloodLevel(), body:getInventory()
    if body:isEquippedClothing(item) then
        body:removeWornItem(item)
        body:resetModelNextFrame()
    end
    inventory:Remove(item)
    for _ = 1, count do inventory:AddItem(ZombRand(99) + 1 <= filth and M.RAG .. "Dirty" or M.RAG) end
end

-- About as many as that will be
function M.yield(item)
    if item:hasTag(ItemTag.SHEET) then return M.SHEET_RAGS end
    return math.max(1, math.floor((item:getNbrOfCoveredParts() or 1) / 2))
end

-- How long a player is busy with this recipe
function M.craftTime(body, recipe)
    return getScriptManager():getCraftRecipe(recipe):getTime(body) * M.CRAFT_TIMES
end

local Rip = ISBaseTimedAction:derive("KinWastesRipClothes")
M.Rip = Rip

function Rip:isValid()
    return self.character:getInventory():contains(self.item)
end

function Rip:start()
    self:setActionAnim("RipSheets")
    self:setOverrideHandModels(nil, M.CLOTH)
    self.sound = self.character:playSound("ClothesRipping")
end

function Rip:quiet()
    if self.sound and self.character:getEmitter():isPlaying(self.sound) then self.character:stopOrTriggerSound(self.sound) end
end

function Rip:stop()
    self:quiet()
    ISBaseTimedAction.stop(self)
end

function Rip:perform()
    self:quiet()
    tear(self.character, self.item)
    ISBaseTimedAction.perform(self)
end

function Rip:complete()
    return true
end

function Rip:new(character, item)
    local o = ISBaseTimedAction.new(self, character)
    o.item = item
    o.maxTime = M.craftTime(character, item:hasTag(ItemTag.SHEET) and "RipSheets" or "RipClothing")
    o.stopOnWalk, o.stopOnRun, o.stopOnAim = true, true, true
    return o
end

----- what there is to do -----

local function sore(part)
    return part:getBleedingTime() > 0 or part:getDeepWoundTime() > 0 or part:getBiteTime() > 0
        or part:getCutTime() > 0 or part:getScratchTime() > 0
end

-- Something to pull glass out with (ISHealthPanel, HRemoveGlass)
local function tweezers(body)
    local found = false
    each(body:getInventory():getItems(), function(item)
        local kind = item:getType()
        if item:hasTag(ItemTag.REMOVE_GLASS) or kind == "Tweezers" or kind == "SutureNeedleHolder" then found = true end
    end)
    return found
end

-- Barefoot, or in shoes that are done for: glass goes through (IsoPlayer.updateFootInjuries)
function M.soleless(body)
    local shoes = body:getWornItem(ItemBodyLocation.SHOES)
    return not shoes or shoes:getCondition() <= 0
end

-- On broken glass without shoes: the square to go to, or nil
local function offGlass(body)
    local here = body:getCurrentSquare()
    if not here or not here:getBrokenGlass() or not M.soleless(body) then return nil end
    local best, bestGap
    for x = here:getX() - M.OFF_TILES, here:getX() + M.OFF_TILES do
        for y = here:getY() - M.OFF_TILES, here:getY() + M.OFF_TILES do
            local square = getCell():getGridSquare(x, y, here:getZ())
            if square and square:isFree(false) and not square:getBrokenGlass() and square:getRoom() == here:getRoom() then
                local gap = K.Loot.tiles(body, square)
                if not best or gap < bestGap then best, bestGap = square, gap end
            end
        end
    end
    return best
end

-- The worst open wound, one whose bandage is dirty, and one with glass in it
local function wounds(body)
    local open, bleeding, openNeed, stale, glass = nil, false, 0, nil, nil
    each(body:getBodyDamage():getBodyParts(), function(part)
        if part:haveGlass() and (not glass or glass:bandaged()) then glass = part end
        if part:bandaged() then
            if part:isBandageDirty() and sore(part) then stale = stale or part end
            return
        end
        local bleeds = part:getBleedingTime() > 0
        local need = part:getBandageNeededDamageLevel() + (bleeds and 1000 or 0)
        if need > openNeed then open, bleeding, openNeed = part, bleeds, need end
    end)
    return open, bleeding, stale, glass
end

----- treatment -----

-- What a thing is good for besides bandaging, or nil
function M.remedy(item)
    local kind = item:getType()
    if kind == "Pills" then return "painkiller" end
    if kind == "SutureNeedle" then return "suture" end
    if kind == "Splint" then return "splint" end
    if instanceof(item, "Food") then
        return item:getReduceInfectionPower() > 0 and item:getHungChange() >= 0 and "antibiotics" or nil
    end
    if item:hasTag(ItemTag.REMOVE_GLASS) or kind == "Tweezers" or kind == "SutureNeedleHolder" then return "tweezers" end
    if item:hasTag(ItemTag.SEWING_NEEDLE) then return "needle" end
    if item:hasTag(ItemTag.THREAD) then return "thread" end
    local fluid = item:getFluidContainer()
    if fluid then
        local much = fluid:getAmount()
        return much > M.DOSE and fluid:getProperties():getAlcohol() / much + 0.001 >= M.ALCOHOL and "alcohol" or nil
    end
    return instanceof(item, "DrainableComboItem") and item:getAlcoholPower() == 4 and "alcohol" or nil
end

local STICKS = { Plank = true, TreeBranch2 = true, WoodenStick2 = true, TreeBranch = true, WoodenStick = true }
function M.isStick(item)
    return STICKS[item:getType()] == true
end

-- All of that in the pockets and in the bag, one of each kind; what is at hand comes first
local function kit(body)
    local out, bag = {}, K.Gear.bag(body)
    local function look(item)
        local kind = M.remedy(item) or (M.isStick(item) and not body:isAttachedItem(item) and item ~= body:getPrimaryHandItem() and "stick") or nil
        if kind and not out[kind] then out[kind] = item end
        if item:getType() == "RippedSheets" and not out.rag then out.rag = item end
    end
    each(body:getInventory():getItems(), look)
    if bag then each(bag:getInventory():getItems(), look) end
    return out
end

local UNSPLINTED = { [BodyPartType.Head] = true, [BodyPartType.Torso_Upper] = true, [BodyPartType.Torso_Lower] = true }
local function broken(part)
    return part:getFractureTime() > 0 and part:getSplintFactor() == 0 and not part:stitched() and not UNSPLINTED[part:getType()]
end

-- The parts whose pain weakens a blow (CombatManager.getDamage)
local function isArm(part)
    local where = tostring(BodyPartType.ToString(part:getType()))
    return where:find("^Hand_") ~= nil or where:find("^ForeArm_") ~= nil or where:find("^UpperArm_") ~= nil
end

-- What ails it and cannot be helped with what it has: { alcohol = true, ... }, or nil
function M.lacks(body)
    local have, out = kit(body), nil
    local function miss(kind)
        out = out or {}
        out[kind] = true
    end
    each(body:getBodyDamage():getBodyParts(), function(part)
        if part:isInfectedWound() and not have.alcohol and not have.antibiotics then
            miss("alcohol")
            miss("antibiotics")
        end
        if part:isDeepWounded() and not have.suture and not (have.needle and have.thread) then
            miss("suture")
            miss(have.needle and "thread" or "needle")
        end
        if broken(part) and not have.splint and not have.stick then
            miss("splint")
            miss("stick")
        end
    end)
    if body:getMoodles():getMoodleLevel(MoodleType.PAIN) >= M.PAIN and not have.painkiller then miss("painkiller") end
    return out
end

-- What would do most good now, for one wound; nil when that is all. It takes the bandage off for it only when there is
-- another one to put on.
local function forPart(part, have, clean, spare, roof)
    local covered = part:bandaged()
    if covered and not clean then return nil end
    local foul, deep = part:isInfectedWound(), part:isDeepWounded() and not part:haveGlass()
    local job
    if have.alcohol and part:getAlcoholLevel() <= 0 and (roof or not isArm(part))
            and (foul or not covered and (deep or part:getBiteTime() > 0 or part:getCutTime() > 0)) then
        job = { kind = "disinfect", item = have.alcohol }
    elseif deep and (have.suture or have.needle and have.thread) then
        job = { kind = "stitch", item = have.suture or have.thread, also = not have.suture and have.needle or nil }
    elseif part:isNeedBurnWash() and spare then
        job = { kind = "wash", item = spare }
    elseif broken(part) and (have.splint or have.stick and have.rag) then
        job = { kind = "splint", item = have.splint or have.stick, also = not have.splint and have.rag or nil }
    end
    if not job then return nil end
    if covered then return { kind = "unwrap", part = part, why = job.kind } end
    job.part = part
    return job
end

local function care(npc, clean)
    local body = npc.body
    if npc.order.hurry or KinNative.standing(body, M.CALM_TILES) > 0 or KinNative.hunters(body, M.CALM_HUNTED, false) > 0 then return nil end
    local here = body:getCurrentSquare()
    local roof = here ~= nil and here:getRoom() ~= nil
    -- Not in the middle of the street, on its way somewhere: there
    if npc.order.kind == "go" and not roof then return nil end
    local have, best, bestPain = kit(body), nil, 0
    local spare = clean and clean:getBandagePower() >= M.WASH_POWER and M.supply(body) > 1 and clean or nil
    each(body:getBodyDamage():getBodyParts(), function(part)
        local job = forPart(part, have, clean, spare, roof)
        if job and (not best or part:getPain() > bestPain) then best, bestPain = job, part:getPain() end
    end)
    if not best then
        local foul = false
        each(body:getBodyDamage():getBodyParts(), function(part) foul = foul or part:isInfectedWound() end)
        if foul and have.antibiotics and body:getReduceInfectionPower() <= 0 then
            best = { kind = "antibiotics", item = have.antibiotics }
        elseif have.painkiller and body:getPainEffect() <= 0 and body:getMoodles():getMoodleLevel(MoodleType.PAIN) >= M.PAIN then
            best = { kind = "painkiller", item = have.painkiller }
        end
    end
    if not best then return nil end
    -- First out of the bag with it
    for _, item in ipairs({ best.item or false, best.also or false }) do
        if item and not body:getInventory():contains(item) then return { kind = "fetch", item = item } end
    end
    return best
end

-- What to do next, or nil. urgent: only what bleeds
local function plan(npc, urgent)
    local body = npc.body
    local part, bleeding, stale, glass = wounds(body)
    if glass and not urgent then
        -- Under a bandage nobody gets at it
        if glass:bandaged() then return { kind = "unwrap", part = glass, glass = true } end
        if not tweezers(body) then
            local tool = kit(body).tweezers
            if tool then return { kind = "fetch", item = tool } end
        end
        return { kind = "glass", part = glass, bare = not tweezers(body) }
    end
    local clean, dirty = bandages(body)
    if not urgent and not (bleeding and body:getBodyDamage():getOverallBodyHealth() < M.FIRST_STOP) then
        local job = care(npc, clean)
        if job then return job end
    end
    if not part and (urgent or not stale) then return nil end
    if part and clean and (bleeding or not urgent) then return { kind = "bandage", part = part, item = clean } end
    if part and bleeding then
        local item = clothes(body)
        if item then return { kind = "tear", item = item } end
        if dirty then return { kind = "bandage", part = part, item = dirty } end
        item = clothes(body, true)
        if item then return { kind = "tear", item = item } end
        if not npc.noBandage then
            npc.noBandage = true
            K.log("bleeding, and nothing left to bandage with", npc)
            body:Say(getText("IGUI_KinWastes_NoBandage"))
        end
    end
    if stale and clean and not urgent then return { kind = "unwrap", part = stale } end
    return nil
end

local function name(m)
    local where = m.part and tostring(BodyPartType.ToString(m.part:getType()))
    if m.kind == "tear" then return "tearing up " .. m.item:getFullType() end
    if m.kind == "glass" then return "pulling the glass out of " .. where .. (m.bare and " with my fingers" or " with tweezers") end
    if m.glass then return "the bandage off, there is glass in it: " .. where end
    if m.kind == "unwrap" then return m.why and "the bandage off, there is more to do (" .. m.why .. "): " .. where or "taking the dirty bandage off: " .. where end
    if m.kind == "fetch" then return "out of the bag with it: " .. m.item:getFullType() end
    if m.kind == "disinfect" then return string.format("disinfecting %s with %s%s", where, m.item:getFullType(), m.part:isInfectedWound() and ", it festers" or "") end
    if m.kind == "stitch" then return "sewing up " .. where .. " with " .. m.item:getFullType() end
    if m.kind == "wash" then return "washing the burn: " .. where end
    if m.kind == "splint" then return "splinting " .. where .. " with " .. m.item:getFullType() end
    if m.kind == "painkiller" then return "taking a painkiller" end
    if m.kind == "antibiotics" then return "taking antibiotics" end
    return "bandaging " .. where .. " with " .. m.item:getFullType()
end

local function done(npc, m)
    if m.kind == "tear" then return not npc.body:getInventory():contains(m.item) end
    if m.kind == "glass" then return not m.part:haveGlass() end
    if m.kind == "fetch" then return npc.body:getInventory():contains(m.item) end
    if m.kind == "disinfect" then return m.part:getAlcoholLevel() > 0 end
    if m.kind == "stitch" then return m.part:stitched() end
    if m.kind == "wash" then return not m.part:isNeedBurnWash() end
    if m.kind == "splint" then return m.part:getSplintFactor() > 0 end
    if m.kind == "painkiller" then return npc.body:getPainEffect() > 0 end
    if m.kind == "antibiotics" then return npc.body:getReduceInfectionPower() > 0 end
    return m.part:bandaged() == (m.kind == "bandage")
end

local function safe(body, begun, flying)
    if begun then return KinNative.standing(body, M.STOP_TILES) == 0 and KinNative.hunters(body, M.STOP_TILES + 1, false) == 0 end
    if KinNative.standing(body, flying and M.START_TILES or M.STOP_TILES) > 0 then return false end
    if KinNative.hunters(body, M.HUNTED_TILES, false) == 0 then return true end
    return body:getBodyDamage():getNumPartsBleeding() > 0 and KinNative.sprinters(body, M.HUNTED_TILES) == 0
        and KinNative.hunters(body, M.SLOW_TILES, false) == 0
end

-- The game's own actions
local ACTIONS = {
    tear = function(body, m) return Rip:new(body, m.item) end,
    glass = function(body, m) return ISRemoveGlass:new(body, body, m.part, m.bare) end,
    fetch = function(body, m) return K.Gear.Take:new(body, m.item, K.Gear.bag(body):getInventory(), body:getInventory()) end,
    disinfect = function(body, m) return ISDisinfect:new(body, body, m.item, m.part) end,
    stitch = function(body, m) return ISStitch:new(body, body, m.item, m.part, true) end,
    wash = function(body, m) return ISCleanBurn:new(body, body, m.item, m.part) end,
    splint = function(body, m) return ISSplint:new(body, body, m.also, m.item, m.part, true) end,
    painkiller = function(body, m) return ISTakePillAction:new(body, m.item) end,
    antibiotics = function(body, m) return ISEatFoodAction:new(body, m.item, 1) end,
}

-- Losing blood, and there is something to stop it with
function M.urgent(body)
    if body:getBodyDamage():getNumPartsBleeding() == 0 then return false end
    local _, bleeding = wounds(body)
    if not bleeding then return false end
    local clean, dirty = bandages(body)
    return clean ~= nil or dirty ~= nil or clothes(body, true) ~= nil
end

-- For the debug window
function M.describe(npc)
    local body, said, ails = npc.body, {}, {}
    local have = kit(body)
    for _, kind in ipairs({ "alcohol", "painkiller", "antibiotics", "suture", "needle", "thread", "tweezers", "splint" }) do
        if have[kind] then table.insert(said, kind) end
    end
    each(body:getBodyDamage():getBodyParts(), function(part)
        local what = {}
        if part:isDeepWounded() then table.insert(what, "deep") end
        if part:stitched() then table.insert(what, "sewn") end
        if part:haveGlass() then table.insert(what, "glass") end
        if part:isInfectedWound() then table.insert(what, "festers") end
        if part:getFractureTime() > 0 then table.insert(what, part:getSplintFactor() > 0 and "splinted" or "broken") end
        if part:isNeedBurnWash() then table.insert(what, "burnt") end
        if #what > 0 then table.insert(ails, tostring(BodyPartType.ToString(part:getType())) .. " " .. table.concat(what, "+")) end
    end)
    return string.format("has %s; ails: %s; pain %d%s, arms %.2f", #said > 0 and table.concat(said, ", ") or "no medicine",
        #ails > 0 and table.concat(ails, ", ") or "nothing", body:getMoodles():getMoodleLevel(MoodleType.PAIN),
        body:getPainEffect() > 0 and " (painkiller works)" or "", KinNative.force(body))
end

-- Out of the debug window: something to treat, and something to treat it with
function M.give(npc)
    if npc.dead then return end
    for _, name in ipairs({ "AlcoholWipes", "Pills", "Antibiotics", "SutureNeedle", "Tweezers", "Splint", "Bandage", "Bandage" }) do
        npc.body:getInventory():AddItem("Base." .. name)
    end
    npc.mendAt = nil
    K.log("given by the player: a first aid kit", npc)
end

function M.maul(npc)
    if npc.dead then return end
    local parts = npc.body:getBodyDamage():getBodyParts()
    local part = parts:get(ZombRand(parts:size()))
    part:generateDeepWound()
    part:setInfectedWound(true)
    npc.mendAt = nil
    K.log("a deep wound that festers, by the player: " .. tostring(BodyPartType.ToString(part:getType())), npc)
end

function M.equip(body)
    for _ = 1, ZombRand(M.KIT + 1) do body:getInventory():AddItem(M.RAG) end
end

local function swept(npc, now, s)
    local body, square = npc.body, s.square
    local place = string.format("%d,%d", square:getX(), square:getY())
    if square:getBrokenGlass() then
        npc.sweeps = npc.sweeps and npc.sweeps.place == place and npc.sweeps or { place = place, n = 0 }
        npc.sweeps.n = npc.sweeps.n + 1
        if npc.sweeps.n >= M.SWEEPS then
            npc.sweeps, npc.sweepAt = nil, now + M.PAUSE_MS
            K.log("PROBLEM I cannot get the broken glass out of my way at " .. place, npc)
        end
        return
    end
    npc.sweeps = nil
    K.log("picked up the broken glass on my way at " .. place .. ": my shoes are done for", npc)
    -- It is in the pocket now, as a player's would be, and of no use there
    local pockets, junk = body:getInventory(), {}
    each(pockets:getItems(), function(item) if item:getType() == M.SHARDS then table.insert(junk, item) end end)
    for _, item in ipairs(junk) do
        pockets:Remove(item)
        body:getCurrentSquare():AddWorldInventoryItem(item, 0.5, 0.5, 0)
    end
end

-- Without shoes, and glass on the way: picked up first. Seen in game, 0.0.32: out of the feet with it, two steps on, in
-- again, for two hours. True while that goes on.
function M.sweep(npc, now, act)
    local body, s = npc.body, npc.sweeping
    if s then
        local mine = npc.action == s.action
        if mine and act.busy(npc) then
            if safe(body, true) then return true end
            act.halt(npc)
        elseif mine then
            npc.action = nil
            swept(npc, now, s)
        end
        npc.sweeping = nil
        return false
    end
    if not act.busy(npc) or not npc.action.location or npc.entry or npc.order.hurry then return false end
    if npc.sweepAt and now < npc.sweepAt or not M.soleless(body) then return false end
    local glass = KinNative.shardsAhead(body, M.AHEAD_TILES)
    if not glass or not safe(body, false) then return false end
    local square = glass:getSquare()
    act.setState(npc, "clearing the way", string.format("broken glass at %d,%d, and my shoes are done for", square:getX(), square:getY()))
    act.start(npc, ISPickupBrokenGlass:new(body, glass))
    npc.sweeping = { action = npc.action, square = square }
    return true
end

-- True while there is a wound being seen to and nothing else is to be done. flying: on the run, only what bleeds.
-- act comes from Npc.lua.
function M.think(npc, now, act, flying)
    local body, m = npc.body, npc.mending
    if m then
        local mine = npc.action == m.action
        if mine and act.busy(npc) then
            if safe(body, true) and now - m.since < M.LONGEST_MS then return true end
            local late = now - m.since >= M.LONGEST_MS
            act.halt(npc)
            npc.mending = nil
            npc.mendAt = now + M.RETRY_MS
            K.log((late and "PROBLEM this takes for ever: " or "leaving off, somebody is close: ") .. name(m), npc)
            return false
        end
        npc.mending = nil
        if done(npc, m) then
            npc.mendFails, npc.noBandage, npc.mendAt = 0, nil, nil
            if m.kind == "fetch" then npc.fetched = { item = m.item, till = now + M.FETCHED_MS } end
            K.log(string.format("done in %.1f s: %s. Clean bandages left: %d, health %.0f", (now - m.since) / 1000, name(m),
                M.supply(body), body:getBodyDamage():getOverallBodyHealth()), npc)
        elseif not mine then
            K.note(npc, "disturbed while " .. name(m))
        else
            npc.mendFails = (npc.mendFails or 0) + 1
            npc.mendAt = now + M.RETRY_MS
            K.note(npc, string.format("it came to nothing (%d): %s, body %s", npc.mendFails, name(m), tostring(npc.bodyState)))
            if npc.mendFails >= M.MAX_FAILS then
                npc.mendFails, npc.mendAt = 0, now + M.PAUSE_MS
                K.log("PROBLEM " .. M.MAX_FAILS .. " times in vain: " .. name(m), npc)
            end
        end
        if mine then npc.action = nil end
    end
    if npc.mendAt and now < npc.mendAt then return false end
    -- At a window first things first
    if npc.entry or not safe(body, false, flying) then return false end
    m = plan(npc, flying)
    if npc.offGlass then
        if m and act.busy(npc) and npc.action == npc.offGlass.action and now < npc.offGlass.till then return true end
        npc.offGlass = nil
    end
    local off = m and not flying and now >= (npc.offAt or 0) and offGlass(body)
    if off then
        npc.offAt = now + M.OFF_MS
        act.setAim(npc, false, now)
        act.setState(npc, "mending", "not here, there is broken glass on the floor and my shoes are done for")
        act.walk(npc, off)
        npc.offGlass = { action = npc.action, till = now + M.OFF_MS }
        return true
    end
    if not m then
        npc.mendAt = now + M.LOOK_MS
        return false
    end
    act.setAim(npc, false, now)
    if act.settling(npc, now) then
        act.halt(npc)
        return true
    end
    KinNative.run(body, false)
    act.setState(npc, "mending", name(m))
    if m.kind == "glass" then
        local shoes = body:getWornItem(ItemBodyLocation.SHOES)
        K.note(npc, "on my feet: " .. (shoes and string.format("%s %d/%d", shoes:getType(), shoes:getCondition(), shoes:getConditionMax()) or "nothing"))
    end
    m.since = now
    m.action = ACTIONS[m.kind] and ACTIONS[m.kind](body, m) or ISApplyBandage:new(body, body, m.item, m.part, m.kind == "bandage")
    npc.mending = m
    act.start(npc, m.action)
    return true
end
