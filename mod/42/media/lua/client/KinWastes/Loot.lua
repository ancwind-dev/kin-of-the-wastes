-- Looking for things. With no order and nobody about, an NPC searches what is around for what it lacks: bandages, a
-- better weapon, a bag, food and water. It plays by a player's rules:
--   it knows the furniture and the corpses it can see, but not what is inside before it comes near. Then it sees into all
--   there is in reach, one after the other, with its eyes and not with its hands, on foot, too, as a player does with the
--   loot window open (ISInventoryPage). So it stands where it gets at the most, and walks past what is of no use;
--   taking is the game's own action, with its animation and time: all it wants from one place in one go, the best first,
--   up to the weight it can carry. Things are put in order afterwards, not after each piece;
--   things on the floor it sees without searching, and picks up only what it wants;
--   what is shut or dirty it takes, too, if it knows what to do about it (KinWastes/Kitchen);
--   it looks where such things are kept: for food in the kitchen and not in the washing machine, for bandages in the bathroom.
--   Only who starves or dies of thirst goes through everything. What it does not know may hold anything;
--   first the room it is in, then the other rooms of the house, then the nearest house it has not been to. That is an
--   order it gives itself, so doors, windows and fences are dealt with as on any other order. Cellars are rooms, too.
-- When it has the least it needs, it goes on for a stock, as long as it can carry that well.
-- What it takes is put in its place by KinWastes/Gear. A place it had to run from it avoids for a while.
-- Things are judged by what they do, not by name, so those of other mods count too.

require "KinWastes/Journal"
require "KinWastes/Mend"
require "TimedActions/ISBaseTimedAction"
require "KinWastes/Gear"
require "KinWastes/Dress"

local K = KinWastes
local L = {
    -- Remedies (KinWastes/Mend): so many of each it takes along when it sees them, but goes nowhere for them unless it is ill
    MEDICINE = { alcohol = 2, painkiller = 1, antibiotics = 1, suture = 2, needle = 1, thread = 1, tweezers = 1, splint = 1 },
    WANT = { bandage = 5, food = 1.0, water = 1.0 },   -- bandages; food by the hunger it stills (1 is all of it); litres
    STOCK = { bandage = 8, food = 3.0, water = 2.0 },   -- having that, it goes on until it has this ...
    LOAD = 0.75,            -- ... but not when it carries more than this part of what it can
    BETTER = 1.15,          -- a weapon must be so many times better to be worth the change
    WEAPONS = 3,            -- the one in the hands and two spare ones, if each has its place on the back or the belt
    SPARE = 0.25,           -- a spare one may be weak, but not weaker than this
    CROWD = 3,              -- where it sees so many zombies ...
    CROWD_FAST = 2,         -- (so many where at least half of all zombies sprint: they look alike until they run)
    CROWD_TILES = 6,        -- ... this close to a place it does not go by itself
    NEAR_TILES = 7,         -- nobody on its feet closer than this ... (as Npc.FIGHT_TILES: with 8 one in between was no
                            -- fight and no peace either, and it stood there; seen in game, 0.0.36)
    HUNTED_TILES = 12,      -- ... and nobody after it closer than this, or behind a wall ...
    BEHIND_TILES = 5,       -- ... closer than this
    FEAR_TILES = 14,        -- so far around the place where a flight began, and the one it was going to ...
    TRACK_STEP = 6,         -- a flight leaves a trail: those after it are somewhere on it. A point each so many tiles ...
    TRACK_NEAR = 10,        -- ... but not those nearer than this to where it ended ...
    TRACK_TILES = 7,        -- ... and it does not go back so close to one of them, nor past it
    BREATH = 0.85,          -- it sets out for another house only with so much breath again
    FEAR_MS = 120000,       -- ... it does not go by itself for this long
    FRAIL = { 70, 0.5 },    -- less health than this, or less left of a blow: no journeys, no searching out of doors ...
    WELL = { 80, 0.65 },    -- ... until there is so much of both ...
    DESPERATE = { THIRST = 0.5, HUNGER = 0.45 },    -- ... or until it cannot wait any longer
    AHEAD_TILES = 7,        -- on a journey of its own: who stands about there, so far ahead ...
    AHEAD_MS = 500,         -- ... so often; and on the way itself, round the corners ...
    WAY_AHEAD = 10,         -- ... so far ...
    WAY_ASIDE = 4,          -- ... who stands this close to it
    BACK_TILES = 4,         -- and then back to where it came from, if that is farther than this
    OUT_TILES = 10,         -- outside: things this far are seen; in a room all of them are
    HOUSE_TILES = 40,       -- a house this close is worth going to; as far as the leash when that is longer (Npc.lua)
    LEASH = 28,             -- not farther than this from the player: the world ends there (Npc.lua: more, when more is loaded)
    HINT = 5,               -- a place that promises what is lacking may be this many tiles farther
    LOOK_MS = 300,          -- a glance into a cupboard ...
    THING_MS = 70,          -- ... and so much more for each thing in it ...
    LOOK_MOST = 1500,       -- ... but not longer than this
    SOUND_MS = 500,         -- doors and drawers are not heard more often (ISInventoryPage.bagSoundDelay)
    REACH = 0.8,            -- a place to stand may be so many tiles farther for each cupboard more in reach ...
    REACH_MOST = 6,         -- ... up to so many
    SPOTTED = 5,            -- where something of use was seen in passing: may be so many tiles farther
    STOP = 20,              -- what is worth less is no reason to stop on the way (paper for a fire)
    BATCH = 12,             -- things taken in one go
    WAY_TILES = 40,         -- a longer way than this to a cupboard is none
    WAY_MS = 300,           -- the game has found the way within this time
    TRIES = 3,              -- to get to one place, or to do one thing there
    REST_MS = 15000,        -- nothing to do: think again after this long
    LISTED = 12,            -- things named in one line of the journal
    BIGGER = 1.15,          -- a bag must hold so many times more to be worth the change ...
    OVER = 1.2,             -- ... and for a moment it may be so many times too heavy: what is of no use flies out of it (KinWastes/Gear)
    TAP_H = 24,             -- it has seen clean water come out of a tap so lately ...
    TAP_LITRES = 0.5,       -- ... then so much in the bottle will do
}
K.Loot = L

-- What a player expects to find in there
local HINTS = { medicine = "bandage", fridge = "food", freezer = "food", counter = "food", overhead = "food",
    shelves = "food", dresser = "bandage", wardrobe = "bag", locker = "bag", crate = "weapon", metal_shelves = "weapon", toolcabinet = "weapon" }

-- ... and where clothes are, when it is cold
local CLOTHES = { dresser = true, wardrobe = true, locker = true, clothingrack = true, clothingdryer = true, clothingdryerbasic = true }

-- ... and what one builds with
local SITE = { crate = true, metal_shelves = true, toolcabinet = true }

-- Where each kind of thing is kept. What stands in none of these lists comes from another mod or is not known: that is worth a look
local PLACES = {
    food = { "fridge", "freezer", "counter", "overhead", "shelves", "microwave", "stove", "crate", "cardboardbox", "smallbox", "grocerstand", "displaycase",
        "displaycasebakery", "displaycasebutcher", "restaurantdisplay", "vendingsnack", "vendingpop", "dishescabinet" },
    water = { "fridge", "freezer", "counter", "overhead", "shelves", "crate", "cardboardbox", "smallbox", "grocerstand", "displaycase", "vendingpop", "dishescabinet" },
    bandage = { "medicine", "dresser", "wardrobe", "sidetable", "clothingrack", "counter", "corpse" },
    medicine = { "medicine", "counter", "sidetable", "corpse" },
    weapon = { "crate", "metal_shelves", "toolcabinet", "locker", "wardrobe", "counter", "smallbox", "cardboardbox", "militarylocker", "militarycrate", "displaycase",
        "corpse" },
    bag = { "wardrobe", "locker", "crate", "clothingrack", "shelves", "metal_shelves", "militarylocker", "militarycrate", "corpse" },
    shoes = { "wardrobe", "locker", "clothingrack", "shelves", "militarylocker", "corpse" },
    clothes = { "dresser", "wardrobe", "locker", "clothingrack", "clothingdryer", "clothingdryerbasic", "corpse" },
    boards = { "crate", "metal_shelves", "toolcabinet", "smallbox", "cardboardbox", "logs", "plankstash" },
}
PLACES.nails, PLACES.hammer = PLACES.boards, PLACES.boards
-- ... and nothing of all that in there, as a rule
local DULL = { "bin", "clothingwasher", "clothingdryer", "clothingdryerbasic", "composter", "postbox", "fireplace", "woodstove", "barbecue", "barbecuepropane", "campfire",
    "desk", "schooldesk", "officedrawers", "filingcabinet", "dishwasher", "trough", "logs", "dumpster", "cashregister", "shelvesmag", "coffin", "doghouse" }
local KEPT, USUAL = {}, {}
for kind, list in pairs(PLACES) do
    KEPT[kind] = {}
    for _, name in ipairs(list) do KEPT[kind][name], USUAL[name] = true, true end
end
for _, name in ipairs(DULL) do USUAL[name] = true end

-- The same for rooms; one that is not here is worth a look
local ROOMS = {
    kitchen = { food = true, water = true, weapon = true }, diningroom = { food = true },
    bathroom = { bandage = true, medicine = true }, hall = {}, laundry = { bandage = true, clothes = true }, livingroom = { bandage = true, medicine = true },
    bedroom = { bandage = true, medicine = true, weapon = true, bag = true, shoes = true, clothes = true },
    garage = { weapon = true, bag = true, boards = true, nails = true, hammer = true, food = true },
}
ROOMS.kidsbedroom, ROOMS.closet, ROOMS.garagestorage, ROOMS.shed = ROOMS.bedroom, ROOMS.bedroom, ROOMS.garage, ROOMS.garage

----- what a thing is worth -----

local function each(list, f)
    for i = 0, list:size() - 1 do f(list:get(i)) end
end

local function round(value)
    return string.format("%.2f", value)
end

-- How well the body handles this one. Not to be asked: body:getWeaponLevel(item). It looks at what is in the hands and
-- not at the item (seen in game, 0.0.30: a lead pipe laid aside for a hunting knife that is worse in every way)
local SKILLS = { AXE = "Axe", SPEAR = "Spear", SMALL_BLADE = "SmallBlade", LONG_BLADE = "LongBlade", BLUNT = "Blunt", SMALL_BLUNT = "SmallBlunt" }
local function skill(item, body)
    local level = 0
    for category, perk in pairs(SKILLS) do
        if item:isOfWeaponCategory(WeaponCategory[category]) then level = level + body:getPerkLevel(Perks[perk]) end
    end
    return math.min(10, level)
end

-- What a weapon does per blow and time; nil for what is of no use in a melee. (Not to be asked: isInstantExplosion. It
-- says yes to every weapon without a fuse; in 0.0.13 no NPC knew a weapon when it saw one.) With body: in its hands. A level of
-- skill adds a third of what somebody without any does (CombatManager.applyWeaponLevelDamageModifier: 0.3 + 0.1 a level).
function L.weaponValue(item, body)
    if item:isRanged() or item:isBroken() or item:isUseSelf() then return nil end
    local worn = item:getConditionMax() > 0 and item:getCondition() / item:getConditionMax() or 1
    if worn < 0.15 then return nil end
    local damage = (item:getMinDamage() + item:getMaxDamage()) / 2 * (1 + item:getCriticalChance() / 100)
    -- A long one keeps them off
    if body then damage = damage * (1 + skill(item, body) / 3) end
    return damage * item:getBaseSpeed() * (0.6 + 0.4 * worn) * (0.5 + 0.5 * item:getMaxRange())
end

local function litres(item)
    local fluid = item:getFluidContainer()
    if not fluid or fluid:isEmpty() or fluid:getAmount() < 0.05 then return nil end
    return fluid
end

-- shut: what it would be when opened
local function drinkable(fluid, shut)
    if not shut and not fluid:canPlayerEmpty() then return false end
    if fluid:isPoisonous() or fluid:isTainted() then return false end
    local what = fluid:getPrimaryFluid()
    if not what or what:isCategory(FluidCategory.Alcoholic) then return false end
    return what:isCategory(FluidCategory.Water) or what:isCategory(FluidCategory.Beverage)
end

-- Can it be eaten as it is? The second result says why not.
local function edible(item)
    if item:getHungChange() >= 0 then return false, "cannot be eaten like this" end
    if item:getScriptItem():isCantEat() then return false, "shut" end
    if item:isRotten() then return false, "rotten" end
    if item:isBurnt() then return false, "burnt" end
    if item:isbDangerousUncooked() and not item:isCooked() then return false, "raw" end
    if item:isSpice() then return false, "a spice" end
    if K.Kitchen.unfinished(item) then return false, "not cooked yet" end
    return true
end

L.litres, L.drinkable, L.edible = litres, drinkable, edible

-- What it has, in the pockets and in the bag
function L.stock(body)
    local s = K.Kitchen.nothing()
    s.bandage, s.food, s.water, s.weapons, s.best, s.bag = 0, 0, 0, {}, 0, K.Gear.bag(body)
    s.home, s.nails, s.boards = K.Home.stored(body), 0, 0       -- for those who have one
    local tools = {}
    s.medicine, s.ails = {}, K.Mend.lacks(body)
    s.rags = 0      -- what the clothes in the pockets would give
    local stowed = false
    local function count(item)
        local remedy = K.Mend.remedy(item)
        if remedy then s.medicine[remedy] = (s.medicine[remedy] or 0) + 1 end
        K.Kitchen.count(body, item, s)
        -- What is in the bag is not for tearing up: the warm things are there
        if not stowed and K.Mend.tearable(item) and not body:isEquippedClothing(item) and (s.bag or not K.Gear.SLINGS[item:getFullType()]) then
            s.rags = s.rags + K.Mend.yield(item)
        end
        -- With a hammer and boards somebody builds, unless it has nothing else to hit with
        -- And a saucepan is for water, not for the arsenal (seen in game, 0.0.41: left behind, full, as one weapon too many)
        local pan = K.Kitchen.isVessel(item)
        if (pan or s.home and K.Home.count(item, s)) and item ~= body:getPrimaryHandItem() then
            table.insert(tools, item)
            local fluid = pan and litres(item)
            if fluid and drinkable(fluid) then s.water = s.water + fluid:getAmount() end
        elseif instanceof(item, "HandWeapon") then
            local value = L.weaponValue(item, body)
            table.insert(s.weapons, { item = item, value = value or 0 })
            if item ~= body:getPrimaryHandItem() and not body:isAttachedItem(item) and not K.Gear.placeFor(body, item) then s.homeless = true end
            if value and value > s.best then s.best, s.weapon = value, item end
        elseif instanceof(item, "Food") then
            if edible(item) then s.food = s.food - item:getHungChange() end
        else
            if K.Gear.SLINGS[item:getFullType()] then s.sling = true end
            if K.Gear.betterShoes(body, item) then s.shoes = true end
            local fluid = litres(item)
            if fluid and drinkable(fluid) then s.water = s.water + fluid:getAmount() end
        end
    end
    each(body:getInventory():getItems(), count)
    stowed = true
    if s.bag then each(s.bag:getInventory():getItems(), count) end
    stowed = false
    if s.best == 0 then
        for _, item in ipairs(tools) do
            local value = L.weaponValue(item, body) or 0
            table.insert(s.weapons, { item = item, value = value })
            if value > s.best then s.best, s.weapon = value, item end
        end
    end
    s.bandage = K.Mend.supply(body)
    if not s.shoes and not K.Mend.soleless(body) then
        s.shoes = true
        s.slippers = K.Dress.slowShoes(body:getWornItem(ItemBodyLocation.SHOES))
    end
    s.cold = K.Dress.cold(body)
    s.tap = K.Memory.tapKnown(body, L.TAP_H)
    s.laden = body:getInventoryWeight() > L.LOAD * body:getMaxWeight()
    s.count, s.extra = count, {}
    return s
end

-- As if it had this, too: what else would it take then?
local function add(body, s, item, to)
    s.count(item)
    if item:isCanBandage() and item:getBandagePower() > 0 then s.bandage = s.bandage + 1 end
    s.extra[to] = (s.extra[to] or 0) + item:getActualWeight()
    local all = 0
    for _, weight in pairs(s.extra) do all = all + weight end
    s.laden = body:getInventoryWeight() + all > L.LOAD * body:getMaxWeight()
end

-- Up to where it takes that along. Who has a home brings something for the stores as well (KinWastes/Home)
function L.limit(s, kind)
    if s.laden then return L.WANT[kind] end
    if not s.home then return L.STOCK[kind] end
    return math.max(L.WANT[kind], L.STOCK[kind] + K.Home.KEEP[kind] - K.Home.has(s, kind))
end

local function enough(s, kind)
    return s[kind] >= L.limit(s, kind)
end

-- "kind", how much it is wanted, and why; or nil and why not
local function judge(body, item, s)
    if item:isCanBandage() and item:getBandagePower() > 0 then
        if item:isInfected() or item:getType():find("Dirty") then return nil, 0, "dirty" end
        if enough(s, "bandage") then return nil, 0, "bandages enough" end
        return "bandage", 100 + item:getBandagePower(), string.format("I have %d bandages", s.bandage)
    end
    local remedy = K.Mend.remedy(item) or s.ails and s.ails.stick and K.Mend.isStick(item) and "stick" or nil
    if remedy then
        local have, pressing = s.medicine[remedy] or 0, s.ails and s.ails[remedy]
        -- A needle and thread are what one takes without a real one
        if have >= (L.MEDICINE[remedy] or 1) or (remedy == "needle" or remedy == "thread") and (s.medicine.suture or 0) > 0 then
            return nil, 0, "medicine enough: " .. remedy
        end
        return "medicine", pressing and 110 or 75, string.format("%s, I have %d%s", remedy, have, pressing and " and need it" or "")
    end
    local use, much, reason = K.Kitchen.judge(body, item, s)
    if use ~= false then return use, much, reason end
    use, much, reason = K.Home.judge(item, s)
    if use ~= false then return use, much, reason end
    if instanceof(item, "HandWeapon") and not (s.best > 0 and K.Kitchen.isVessel(item)) then
        if item:isRanged() then return nil, 0, "I cannot shoot yet" end
        local value = L.weaponValue(item, body)
        if not value then return nil, 0, "broken, or not to hit with" end
        if value <= s.best * L.BETTER then
            -- With one that hangs nowhere a further one is one too many (seen in game, 0.0.27: the same plank taken and left 65 times)
            if s.shed and s.shed[item] then return nil, 0, "I left it on purpose" end
            if s.homeless then return nil, 0, "my spare one has no place as it is" end
            local place = #s.weapons < L.WEAPONS and value >= L.SPARE and K.Gear.placeFor(body, item)
            if place then return "weapon", 30 + value, "a spare one, " .. round(value) .. ", it can hang on: " .. place.name end
            return nil, 0, "a weapon no better than mine, " .. round(value) .. " against " .. round(s.best)
        end
        return "weapon", 80 + value, "a better weapon, " .. round(value) .. " against " .. round(s.best)
    end
    if not s.bag and not s.sling and s.bandage > 0 and K.Gear.SLINGS[item:getFullType()] then return "sling", 70, "I can make a bag of it" end
    if K.Gear.isBelt(body, item) then return "belt", 50, "to hang things on" end
    if K.Gear.isShoes(item) then
        if s.slippers and K.Gear.betterShoes(body, item) then return "shoes", 60, "to run in" end
        if s.shoes then return nil, 0, "my shoes will do" end
        if not K.Gear.goodShoes(item) then return nil, 0, "no better than mine" end
        return "shoes", 85, "mine are done for"
    end
    local cloth = K.Mend.tearable(item)
    if cloth and s.bandage + s.rags < L.WANT.bandage then return "cloth", 90, string.format("to tear up, I have %d bandages", s.bandage) end
    if instanceof(item, "Clothing") then
        local gain, why = K.Dress.worth(body, item)
        if gain then return "clothes", (s.cold and 45 or 25) + math.min(30, gain), why end
        return nil, 0, why
    end
    if cloth then return nil, 0, "bandages enough" end
    if instanceof(item, "InventoryContainer") then
        if item:canBeEquipped() ~= ItemBodyLocation.BACK then return nil, 0, "not for the back" end
        if s.bag then
            local mine, that = K.Gear.bagWorth(s.bag), K.Gear.bagWorth(item)
            if that < mine * L.BIGGER then return nil, 0, "I have a bag" end
            return "bag", 72, string.format("a better bag than mine, it holds %d and mine %d", item:getInventory():getCapacity(), s.bag:getInventory():getCapacity())
        end
        return "bag", 60 + item:getInventory():getCapacity() / 10, "a bag at last"
    end
    if instanceof(item, "Food") then
        local good, why = edible(item)
        if not good then return nil, 0, why end
        if enough(s, "food") then return nil, 0, "food enough" end
        local still = -item:getHungChange()
        return "food", 20 + math.min(15, still / math.max(0.05, item:getActualWeight())),
            string.format("food for %.0f%%, I have %.0f%%", still * 100, s.food * 100)
    end
    local fluid = litres(item)
    if fluid then
        if not drinkable(fluid) then return nil, 0, "not to drink" end
        if enough(s, "water") then return nil, 0, "water enough" end
        return "water", 40 + fluid:getAmount(), string.format("%.1f l to drink, I have %.1f", fluid:getAmount(), s.water)
    end
    return nil, 0, "of no use to me"
end

L.judge = judge

local function lacking(s)
    local out = {}
    if s.bandage < L.WANT.bandage then table.insert(out, "bandage") end
    if s.best == 0 then table.insert(out, "weapon") end
    if s.food < L.WANT.food then table.insert(out, "food") end
    -- With a tap at hand nobody goes from house to house for more bottles (seen in game, 0.0.44: through eight of them)
    if s.water < (s.tap and L.TAP_LITRES or L.WANT.water) then table.insert(out, "water") end
    if not s.bag then table.insert(out, "bag") end
    if not s.shoes then table.insert(out, "shoes") end
    if s.ails then table.insert(out, "medicine") end
    if s.cold then table.insert(out, "clothes") end
    return out
end

-- What it looks for now, the same in words, and whether that is only a stock
local function goals(s)
    local need = lacking(s)
    if #need > 0 then return need, "still lacking " .. table.concat(need, ", ") end
    if s.laden then return need, "nothing" end
    for _, kind in ipairs({ "bandage", "food", "water" }) do
        if s[kind] < L.limit(s, kind) and not (kind == "water" and s.tap) then table.insert(need, kind) end
    end
    for _, kind in ipairs(K.Home.needs(s)) do table.insert(need, kind) end
    return need, #need > 0 and "for a stock of " .. table.concat(need, ", ") or "nothing"
end

-- What it does not need at once goes into the bag; the rest has to be at hand (Mend looks only into the pockets)
local STOWED = { food = true, water = true, vessel = true, tinder = true, tool = true, medicine = true, nails = true, boards = true }
local function destination(body, item, kind, s)
    local inventory, weight = body:getInventory(), item:getActualWeight()
    -- A better bag with all that is in it: what counts is how heavy it is once it is on the back
    if kind == "bag" and s.bag then
        return inventory:hasRoomFor(body, item) and K.Gear.withBag(body, item) <= L.OVER * body:getMaxWeight() and inventory or nil
    end
    local function fits(place)
        local extra = s.extra[place] or 0
        return place:hasRoomFor(body, item) and (extra == 0 or place:getContentsWeight() + extra + weight <= place:getEffectiveCapacity(body))
    end
    if STOWED[kind] and s.bag and fits(s.bag:getInventory()) then return s.bag:getInventory() end
    if body:getInventoryWeight() + (s.extra[inventory] or 0) + weight > body:getMaxWeight() then return nil end
    return fits(inventory) and inventory or nil
end

L.add, L.destination = add, destination

----- the hands -----

-- Something from the floor: ISGrabItemAction without the player's windows
local Grab = ISBaseTimedAction:derive("KinWastesGrab")

function Grab:isValid()
    local at = self.object:getSquare()
    return at ~= nil and at:getWorldObjects():contains(self.object) and self.to:hasRoomFor(self.character, self.object:getItem())
end

function Grab:waitToStart()
    self.character:faceThisObject(self.object)
    return self.character:shouldBeTurning()
end

function Grab:start()
    self:setActionAnim("Loot")
    self:setAnimVariable("LootPosition", "Low")
    self:setOverrideHandModels(nil, nil)
    self.character:reportEvent("EventLootItem")
end

function Grab:perform()
    local object, item = self.object, self.object:getItem()
    object:getSquare():transmitRemoveItemFromSquare(object)
    object:removeFromWorld()
    object:removeFromSquare()
    object:setSquare(nil)
    item:setWorldItem(nil)
    self.to:AddItem(item)
    ISBaseTimedAction.perform(self)
end

function Grab:complete() return true end
L.Grab = Grab

-- ISWorldObjectContextMenu.grabItemTime
local function grabTime(body, item)
    local inventory = body:getInventory()
    local time = 120 * math.min(3, item:getActualWeight())
        * math.max(0.4, inventory:getCapacityWeight() / inventory:getMaxWeight())
    if body:hasTrait(CharacterTrait.DEXTROUS) then time = time * 0.5 end
    if body:hasTrait(CharacterTrait.ALL_THUMBS) or body:isWearingAwkwardGloves() then time = time * 2 end
    return time
end

function Grab:new(character, object, to)
    local o = ISBaseTimedAction.new(self, character)
    o.object, o.to = object, to
    o.maxTime = grabTime(character, object:getItem())
    o.stopOnWalk, o.stopOnRun, o.stopOnAim = true, true, true
    return o
end

----- where to look -----

local function tiles(body, square)
    local dx, dy = body:getX() - square:getX() - 0.5, body:getY() - square:getY() - 0.5
    return math.sqrt(dx * dx + dy * dy) + 5 * math.abs(math.floor(body:getZ()) - square:getZ())
end

local function leashed(square)
    local player = getSpecificPlayer(0)
    return tiles(player, square) <= L.LEASH
end

-- What the NPC knows of the world: where it has been, and what it keeps in mind (KinWastes/Memory). Texts and numbers only: it is saved, and the objects
-- of the game are other ones each time the place is loaded.
local function memory(npc)
    npc.known = npc.known or { searched = {}, rooms = {}, houses = {}, been = {} }
    return npc.known
end

-- The name of a container, or of a thing on the floor, that is still the same after loading
local function markOf(thing, square)
    if instanceof(thing, "IsoWorldInventoryObject") then return string.format("item %d", thing:getItem():getID()) end
    local parent = thing:getParent()
    if instanceof(parent, "IsoDeadBody") then return string.format("corpse %.1f,%.1f,%d", parent:getX(), parent:getY(), square:getZ()) end
    return string.format("%d,%d,%d %s %d", square:getX(), square:getY(), square:getZ(), tostring(thing:getType()),
        parent and parent:getObjectIndex() or -1)
end

local feared

local function claimed(npc, container)
    for _, other in ipairs(K.npcs) do
        if other ~= npc and not other.dead and other.loot and (other.loot.container == container
            or other.loot.place and other.loot.place.container == container) then return true end
    end
    return false
end

-- Where to stand to get at things on that square, as the game's loot window has it: next to it, no wall between
local function standAt(body, square)
    local best, bestGap
    for x = square:getX() - 1, square:getX() + 1 do
        for y = square:getY() - 1, square:getY() + 1 do
            local s = getCell():getGridSquare(x, y, square:getZ())
            if s and s:isFree(false) and s:canReachTo(square) then
                local gap = tiles(body, s)
                if not best or gap < bestGap then best, bestGap = s, gap end
            end
        end
    end
    return best
end

local function reaches(body, square)
    local here = body:getCurrentSquare()
    return here ~= nil and here:getZ() == square:getZ() and math.abs(here:getX() - square:getX()) <= 1
        and math.abs(here:getY() - square:getY()) <= 1 and here:canReachTo(square)
end

local function containersOn(square, f)
    each(square:getObjects(), function(object)
        for i = 0, object:getContainerCount() - 1 do f(object:getContainerByIndex(i), square) end
    end)
    each(square:getDeadBodys(), function(corpse)
        if corpse:getContainer() and not corpse:isAnimal() then f(corpse:getContainer(), square) end
    end)
end

local function inReach(body, f)
    local here = body:getCurrentSquare()
    if not here then return end
    for x = here:getX() - 1, here:getX() + 1 do
        for y = here:getY() - 1, here:getY() + 1 do
            local square = getCell():getGridSquare(x, y, here:getZ())
            if square and reaches(body, square) then containersOn(square, f) end
        end
    end
end

local function inSight(body, f)
    local here = body:getCurrentSquare()
    if not here then return end
    if here:getRoom() then
        each(here:getRoom():getSquares(), f)
        return
    end
    for x = here:getX() - L.OUT_TILES, here:getX() + L.OUT_TILES do
        for y = here:getY() - L.OUT_TILES, here:getY() + L.OUT_TILES do
            local square = getCell():getGridSquare(x, y, here:getZ())
            if square and not square:getRoom() then f(square) end
        end
    end
end

L.tiles, L.leashed, L.standAt, L.reaches, L.inSight, L.containersOn, L.markOf = tiles, leashed, standAt, reaches, inSight, containersOn, markOf

-- The best thing to pick up from the floor
local function nextOnFloor(npc)
    local body, known, best = npc.body, memory(npc), nil
    local s = L.stock(body)
    s.shed = npc.shed
    inSight(body, function(square)
        each(square:getWorldObjects(), function(object)
            local item = object:getItem()
            local mark = item and markOf(object, square)
            if not item or known.searched[mark] or claimed(npc, object) or not leashed(square) or K.Kitchen.isPot(item) then return end
            local cost = tiles(body, square)
            if best and cost >= best.cost then return end
            local kind, _, why = judge(body, item, s)
            local to = kind and destination(body, item, kind, s)
            if to then
                best = { container = object, object = object, item = item, to = to, square = square, cost = cost, tries = 0,
                    name = item:getFullType() .. " on the floor", why = why, mark = mark }
            end
        end)
    end)
    return best
end

----- where to look for what -----

-- What it would take now: what it looks for and what it has no stock of yet. So a house is gone through once and not once for each thing
local function wants(npc, s, need)
    local out, any = {}, false
    if L.desperate(npc.body) then return nil end
    for _, kind in ipairs(need) do out[kind], any = true, true end
    if not s.laden then
        for _, kind in ipairs({ "bandage", "food", "water" }) do
            if any and not (kind == "water" and s.tap) and s[kind] < L.limit(s, kind) then out[kind] = true end
        end
    end
    -- With a poor weapon it has an eye on that, too
    if any and s.best < K.Tactics.COMMON then out.weapon = true end
    return any and out or nil
end

local function nameOf(container)
    return instanceof(container:getParent(), "IsoDeadBody") and "a corpse" or tostring(container:getType())
end

local function kindOfPlace(container)
    return instanceof(container:getParent(), "IsoDeadBody") and "corpse" or tostring(container:getType())
end

-- May something it wants be in there? glance: it stands next to it, and opens all but the bin and the like
local function promising(npc, container, glance)
    local name = kindOfPlace(container)
    if not npc.wants or not USUAL[name] then return true end
    for kind in pairs(npc.wants) do
        if KEPT[kind] and KEPT[kind][name] then return true end
    end
    if not glance then return false end
    for _, list in pairs(KEPT) do if list[name] then return true end end
    return false
end

local function worthRoom(npc, room)
    local has = ROOMS[tostring(room:getName())]
    if not npc.wants or not has then return true end
    for kind in pairs(npc.wants) do if has[kind] then return true end end
    return false
end

-- "Searched" says for what: true for everything, or a list of kinds as text. Is it done with as far as it wants something now?
local function covers(done, npc)
    if not done or done == true then return done == true end
    if not npc.wants then return false end
    for kind in pairs(npc.wants) do if not done:find(kind, 1, true) then return false end end
    return true
end

local function covered(done, npc)
    if done == true or not npc.wants then return true end
    local out = done or ""
    for kind in pairs(npc.wants) do
        if not out:find(kind, 1, true) then out = out .. kind .. " " end
    end
    return out
end

L.covers = covers

-- Where to stand for that cupboard: where the most others not looked into yet are in reach as well
local function spotFor(npc, square)
    local body, known, best, bestCost = npc.body, memory(npc), nil, nil
    for x = square:getX() - 1, square:getX() + 1 do
        for y = square:getY() - 1, square:getY() + 1 do
            local s = getCell():getGridSquare(x, y, square:getZ())
            if s and s:isFree(false) and s:canReachTo(square) then
                local count = 0
                for i = x - 1, x + 1 do
                    for j = y - 1, y + 1 do
                        local other = getCell():getGridSquare(i, j, square:getZ())
                        if other and s:canReachTo(other) then
                            containersOn(other, function(container)
                                if not known.searched[markOf(container, other)] and not container:isLockedToCharacter(body) then count = count + 1 end
                            end)
                        end
                    end
                end
                local cost = tiles(body, s) - L.REACH * math.min(count, L.REACH_MOST)
                if not best or cost < bestCost then best, bestCost = s, cost end
            end
        end
    end
    return best
end

local function nextContainer(npc, need)
    local body, known, wanted = npc.body, memory(npc), {}
    for _, kind in ipairs(need) do wanted[kind] = true end
    local best, count = nil, 0
    inSight(body, function(at) containersOn(at, function(container, square)
        local mark = markOf(container, square)
        if known.searched[mark] or container:isLockedToCharacter(body) or not leashed(square) or K.Home.private(npc, mark) then return end
        -- What it remembers there it looks for wherever that was
        if not (npc.spotted and npc.spotted[mark]) and not (npc.seeking and npc.seeking.place.name == nameOf(container))
            and not promising(npc, container) then return end
        count = count + 1
        local corpse = instanceof(container:getParent(), "IsoDeadBody")
        local hint = corpse and "shoes" or HINTS[container:getType()]
        if container:getType() == "medicine" and wanted.medicine then hint = "medicine" end
        if wanted.clothes and (corpse or CLOTHES[container:getType()]) then hint = "clothes" end
        local part = wanted.boards and "boards" or wanted.nails and "nails" or wanted.hammer and "hammer"
        if part and SITE[container:getType()] then hint = part end
        local seen = npc.spotted and npc.spotted[mark]
        local cost = tiles(body, square) - (seen and L.SPOTTED or 0) - (hint and wanted[hint] and L.HINT or 0)
        if best and cost >= best.cost or claimed(npc, container) then return end
        best = { container = container, square = square, cost = cost, tries = 0, mark = mark,
            name = nameOf(container),
            why = seen and "I saw something in it" or hint and wanted[hint] and "there may be " .. hint .. " in it" or "the nearest one" }
    end) end)
    return best, count
end

-- Not to that place again of its own accord, for a while
local function shun(npc, now, x, y, track)
    local fears = npc.fears or {}
    npc.fears = {}
    for _, f in ipairs(fears) do
        if now < f.till then table.insert(npc.fears, f) end
    end
    table.insert(npc.fears, { x = x, y = y, till = now + L.FEAR_MS, track = track })
end

L.shun = shun

-- While it runs: where it has come along
function L.track(npc)
    local f, x, y = npc.fighting, npc.body:getX(), npc.body:getY()
    local trail = f.trail or {}
    f.trail = trail
    local last = trail[#trail]
    if not last or math.abs(x - last.x) + math.abs(y - last.y) >= L.TRACK_STEP then table.insert(trail, { x = x, y = y }) end
end

-- The fight is over. Did it run, then those it has run from are still on its track. (Seen in game, 0.0.34: from three
-- sprinters for 29 s, and a tenth of a second later off to a house right through them, short of breath, and to its death)
function L.escaped(npc, now)
    local trail = npc.fighting.trail
    if not trail then return end
    npc.ranAt = now
    for _, t in ipairs(trail) do
        local dx, dy = t.x - npc.body:getX(), t.y - npc.body:getY()
        if dx * dx + dy * dy >= L.TRACK_NEAR * L.TRACK_NEAR then shun(npc, now, t.x, t.y, true) end
    end
end

-- How close the straight way there comes to a place
local function passes(body, square, x, y)
    local ax, ay = body:getX(), body:getY()
    local dx, dy = square:getX() - ax, square:getY() - ay
    local long = dx * dx + dy * dy
    local part = long > 0 and math.max(0, math.min(1, ((x - ax) * dx + (y - ay) * dy) / long)) or 0
    dx, dy = ax + dx * part - x, ay + dy * part - y
    return math.sqrt(dx * dx + dy * dy)
end


-- A flight begins here. Where it was going to is no better: in 0.0.24 it ran from there, set out for the house next to
-- it a moment later, and died there
function L.fear(npc, now)
    shun(npc, now, npc.body:getX(), npc.body:getY())
    local goal = npc.heading
    if goal and not goal.scared then
        goal.scared = true
        shun(npc, now, goal.x, goal.y)
    end
end

-- What it cannot wait for any longer, or nil
local function desperate(body)
    local must
    for name, most in pairs(L.DESPERATE) do
        if body:getStats():get(CharacterStat[name]) >= most then must = string.lower(name) end
    end
    return must
end

-- Why it is in no state to go anywhere, or nil. Remembered until it is clearly better: npc.frail
function L.frail(npc)
    local health, force = npc.body:getBodyDamage():getOverallBodyHealth(), KinNative.force(npc.body)
    local limit, why = npc.frail and L.WELL or L.FRAIL, nil
    if health < limit[1] then why = string.format("health %.0f", health)
    elseif force < limit[2] then why = string.format("weak arms, %.2f", force) end
    if why and not npc.frail then K.log("in no state to go far or to search out here: " .. why .. ". Under a roof first, and rest", npc) end
    if npc.frail and not why then K.log(string.format("well enough again: health %.0f, arms %.2f", health, force), npc) end
    npc.frail = why
    local must = desperate(npc.body)
    if why and must and npc.mustTold ~= must then K.log("in no state to go, " .. why .. ", but I have to: " .. must, npc) end
    npc.mustTold = why and must or nil
    return not must and why or nil
end

function feared(npc, square)
    if K.Alarm.shunned(npc, square) then return true end
    for _, f in ipairs(npc.fears or {}) do
        local dx, dy = square:getX() - f.x, square:getY() - f.y
        if f.track then
            if npc.lootNow < f.till and passes(npc.body, square, f.x, f.y) < L.TRACK_TILES then return true end
        elseif npc.lootNow < f.till and dx * dx + dy * dy < L.FEAR_TILES * L.FEAR_TILES then return true end
    end
    return false
end

local function houseOf(square)
    local building = square and square:getBuilding()
    return building and building:getDef() or nil
end

L.feared, L.houseOf, L.memory, L.lacking, L.desperate = feared, houseOf, memory, lacking, desperate

-- So many together are too many to go near them
function L.crowd()
    return KinNative.sprinterShare() >= 0.5 and L.CROWD_FAST or L.CROWD
end

-- Another room of this house; the nearest first, other floors last
local function nextRoom(npc, house, limit)
    local known, best, bestGap = memory(npc), nil, nil
    npc.shunned = false
    each(house:getRooms(), function(room)
        if covers(known.rooms[room:getIDString()], npc) or not room:getIsoRoom() or not worthRoom(npc, room) then return end
        local square = room:getFreeSquare()
        -- Some "rooms" are a porch: nothing to get into (seen in game, 0.0.13)
        if not square or not square:getRoom() or not leashed(square) then return end
        local gap = tiles(npc.body, square)
        if (best and gap >= bestGap) or (limit and gap >= limit) then return end
        if feared(npc, square) then
            npc.shunned = K.Alarm.shunned(npc, square) and "where the alarm went off" or "where I had to run from"
            return
        end
        local count = KinNative.crowd(npc.body, square:getX(), square:getY(), L.CROWD_TILES)
        if count >= L.crowd() then
            npc.shunned = "where zombies stand about"
            K.Memory.crowd(npc, square:getX(), square:getY(), count)
            return
        end
        best, bestGap = { room = room, square = square }, gap
    end)
    return best
end

-- The nearest house with something left to search; or, with cost(square), the cheapest it has not been in at all. And how
-- far that is, with what it remembers of crowds there. sign(house): how much nearer it seems for what it is, and that
local function nextHouse(npc, cost, sign)
    local body, known, seen, best, bestGap = npc.body, memory(npc), {}, nil, nil
    local cx, cy, shunned = math.floor(body:getX()), math.floor(body:getY()), false
    local must = desperate(body)
    for x = cx - L.HOUSE_TILES, cx + L.HOUSE_TILES, 4 do
        for y = cy - L.HOUSE_TILES, cy + L.HOUSE_TILES, 4 do
            -- A cellar can be a house of its own
            for z = 0, -1, -1 do
                local house = houseOf(getCell():getGridSquare(x, y, z))
                local id = house and house:getIDString()
                if house and not seen[id] and not covers(known.houses[id], npc) and not (cost and known.been[id]) then
                    seen[id] = true
                    local bonus, name = 0, nil
                    if sign then bonus, name = sign(house) end
                    local way = nextRoom(npc, house, not cost and bestGap and bestGap + bonus or nil)
                    shunned = shunned or npc.shunned
                    local gap = way and (cost and cost(way.square) or tiles(body, way.square))
                    if way then
                        local worse, ban = K.Memory.peril(npc, way.square)
                        gap, way.sign = gap + worse - bonus, name
                        if ban and not must then way, shunned = nil, "where I have seen a crowd" end
                    end
                    if way and (way.square:getZ() == 0 or not cost and house:isBasement()) and (not best or gap < bestGap) then
                        best, bestGap = way, gap
                    end
                end
            end
        end
    end
    npc.shunned = shunned
    return best, bestGap
end

L.nextHouse = nextHouse

----- doing it -----

-- Bodies that have got used to one that beats at the house and wants somebody else (Npc.lua, besieged): until when, in hours
L.inured = {}

function L.used(body)
    local till = L.inured[body]
    if till and getGameTime():getWorldAgeHours() < till then return true end
    L.inured[body] = nil
    return false
end

local function safe(body)
    return KinNative.standing(body, L.NEAR_TILES) == 0 and KinNative.hunters(body, L.HUNTED_TILES, true) == 0
        and KinNative.hunters(body, L.BEHIND_TILES, false) == 0
        and KinNative.barred(body, K.Npc.BARRED_TILES) == 0
        and (KinNative.hunters(body, L.HUNTED_TILES, false) < 2 and not KinNative.fallen(body, L.BEHIND_TILES))
        -- Whomever it is after, the door will not hold for ever (seen in game, 0.0.41: sat on the floor until it was in)
        and (L.used(body) or not KinNative.thumper(body, L.BEHIND_TILES))
end
L.safe = safe

-- On a journey of its own, now and then: who is there? Until 0.0.24 it looked only before it set out, from afar, and then
-- walked up to seven of them. Until 0.0.27 it looked straight ahead only, while its way led round a corner into ten, and
-- not at all on its way to a shelter. True when it has turned back
local function lookAhead(npc, now, act)
    local body, order = npc.body, npc.order
    local goal = npc.heading or order
    if npc.aheadAt and now < npc.aheadAt then return false end
    npc.aheadAt = now + L.AHEAD_MS
    local x, y = body:getX(), body:getY()
    local dx, dy = goal.x - x, goal.y - y
    local far = math.sqrt(dx * dx + dy * dy)
    local part = far > L.AHEAD_TILES and L.AHEAD_TILES / far or 1
    x, y = x + dx * part, y + dy * part
    local count, most = KinNative.crowd(body, x, y, L.CROWD_TILES), math.max(1, L.crowd() - (npc.frail and 1 or 0))
    -- The game needs a moment to find the way; until then it still has the last one
    if count < most and act.busy(npc) and now - (npc.walkAt or now) > L.WAY_MS then
        local those = KinNative.onTheWay(body, L.WAY_AHEAD, L.WAY_ASIDE)
        count = those:size()
        if count >= most then x, y = those:get(0):getX(), those:get(0):getY() end
    end
    -- Since it has set out it has seen a crowd where it wants to go. (Seen in game, 0.0.44: through the window into the house, a
    -- crowd noted down on the sill, and to the tap all the same)
    local there = npc.heading and count < most and getCell():getGridSquare(math.floor(goal.x), math.floor(goal.y), order.z)
    if there and there:getZ() == 0 and there:getRoom() and houseOf(there) ~= houseOf(order.start) and not desperate(body) then
        local crowd = K.Memory.crowdNear(npc, there, order.since)
        if crowd then count, x, y = math.max(most, crowd.crowd), crowd.x, crowd.y end
    end
    if count < most then return false end
    K.log(string.format("%d of them stand about on my way, at %.0f,%.0f: not there. %s", count, x, y,
        KinNative.threats(body, L.FEAR_TILES)), npc)
    shun(npc, now, x, y)
    shun(npc, now, goal.x, goal.y)
    K.Memory.crowd(npc, x, y, count)
    local from = npc.heading and npc.heading.from or order.start
    local back = order.back
    K.Npc.rest(npc)
    npc.heading = nil
    act.halt(npc)
    -- Between two lots of them it stays where it is
    if from and not back and tiles(body, from) > L.BACK_TILES and act.goTo(npc, from, "back to where I came from") then npc.order.back = true end
    return true
end

-- Give up what is being done: an order came, or a zombie
function L.drop(npc)
    npc.loot, npc.gear, npc.housework = nil, nil, nil
end

local function where(square)
    return string.format("%d,%d,%d", square:getX(), square:getY(), square:getZ())
end

local function forget(npc, job, why)
    memory(npc).searched[job.mark] = true
    K.Memory.unreachable(npc, job.mark)
    K.log("leaving " .. job.name .. " at " .. where(job.square) .. ": " .. why, npc)
    npc.loot = nil
end

local function begin(npc, act, step, action)
    npc.loot.step, npc.loot.action = step, action
    npc.gear = nil
    act.start(npc, action)
    return true
end

local HEAVY, FAILED = "too heavy for me now", "I could not take it"

-- The best thing in there, where it would go, and what is said about the rest. s: with what it is about to take from there
local function pick(npc, place, s, taking)
    local body = npc.body
    s = s or L.stock(body)
    s.shed = npc.shed
    local best, left, count = nil, {}, 0
    each(place.container:getItems(), function(item)
        if taking and taking[item] then return end
        count = count + 1
        local kind, worth, why = judge(body, item, s)
        if kind and K.Kitchen.isPot(item) then kind, why = nil, "somebody is cooking here" end
        if kind and place.failed[item] then kind, why = nil, FAILED end
        local to = kind and destination(body, item, kind, s)
        if kind and not to then kind, why = nil, HEAVY end
        if kind then
            if not best or worth > best.worth then best = { item = item, kind = kind, worth = worth, why = why, to = to } end
        else
            table.insert(left, { name = item:getFullType(), why = why })
        end
    end)
    return best, left, count
end

-- Done with that place: nothing in it (any more) that is of use
local function finish(npc, place, left, count)
    -- It would have wanted that: no reason to come back at once
    local refused = false
    local more, names, order = #left - L.LISTED, {}, {}
    for i, thing in ipairs(left) do
        refused = refused or thing.why == HEAVY or thing.why == FAILED
        if i <= L.LISTED then
            if not names[thing.why] then
                names[thing.why] = {}
                table.insert(order, thing.why)
            end
            table.insert(names[thing.why], thing.name)
        end
    end
    -- What is left for the same reason together
    for i, why in ipairs(order) do order[i] = table.concat(names[why], ", ") .. " (" .. why .. ")" end
    K.log(string.format("searched %s at %s: took %d, left %d%s%s", place.name, where(place.square), place.taken, count,
        #order > 0 and ": " .. table.concat(order, ", ") or "", more > 0 and " and " .. more .. " more" or ""), npc)
    memory(npc).searched[place.mark] = true
    npc.spotted[place.mark] = nil
    K.Memory.left(npc, place, refused)
end

-- The eyes: into one cupboard after the other, all there is in reach. What is of no use is done with, the rest is kept in
-- mind (npc.spotted). True while there is something in reach that it has not seen yet.
local function read(npc, now, standing)
    local body, known, gaze = npc.body, memory(npc), npc.gaze
    npc.spotted = npc.spotted or {}
    if gaze and not reaches(body, gaze.square) then gaze = nil end
    if gaze and now >= gaze.till then
        local best, left, count = pick(npc, gaze)
        if best then npc.spotted[gaze.mark] = gaze else finish(npc, gaze, left, count) end
        gaze = nil
    end
    if not gaze then
        inReach(body, function(container, square)
            if gaze or container:isLockedToCharacter(body) then return end
            local mark = markOf(container, square)
            if known.searched[mark] or npc.spotted[mark] or K.Home.private(npc, mark) 
                or not (npc.loot and npc.loot.mark == mark) and not promising(npc, container, true) then return end
            -- Only now the game decides what is inside (ISInventoryPage:checkExplored)
            if not container:isExplored() then
                ItemPicker.fillContainer(container, body)
                container:setExplored(true)
            end
            gaze = { container = container, square = square, mark = mark, name = nameOf(container), taken = 0, failed = {},
                till = now + math.min(L.LOOK_MOST, L.LOOK_MS + L.THING_MS * container:getItems():size()) }
        end)
        if gaze and standing then
            body:faceThisObject(gaze.container:getParent())
            if gaze.container:getOpenSound() and now >= (npc.soundAt or 0) then
                npc.soundAt = now + L.SOUND_MS
                body:playSound(gaze.container:getOpenSound())
            end
        end
    end
    npc.gaze = gaze
    return gaze ~= nil
end

-- Of what it has seen and can reach: the place with the best thing
local function bestInReach(npc)
    local best, place
    inReach(npc.body, function(container, square)
        local p = npc.spotted and npc.spotted[markOf(container, square)]
        if not p or claimed(npc, container) then return end
        p.container = container
        local thing, left, count = pick(npc, p)
        if not thing then finish(npc, p, left, count)
        elseif not best or thing.worth > best.worth then best, place = thing, p end
    end)
    return best, place
end

-- After these the rest is judged anew, with the thing in its place
local SORTED = { weapon = true, bag = true, belt = true, shoes = true, sling = true, tool = true, clothes = true }

-- All it wants from there and would put in the same place, in the order of worth
local function batch(npc, place, first)
    local out, taking, s = { first }, { [first.item] = true }, L.stock(npc.body)
    while #out < L.BATCH and not SORTED[out[#out].kind] do
        add(npc.body, s, out[#out].item, first.to)
        local thing = pick(npc, place, s, taking)
        if not thing or thing.to ~= first.to then break end
        table.insert(out, thing)
        taking[thing.item] = true
    end
    return out
end

-- The hands are free, and all in reach is seen
local function handle(npc, now, act)
    local body, job = npc.body, npc.loot
    -- The weapon into the hand, the bag onto the back before it goes on
    if job.sort then
        if K.Gear.step(npc, now, act) then
            job.step, job.action = "gear", npc.action
            return true
        end
        job.sort = nil
    end
    local s, last = L.stock(body), job.place
    -- Not a whole arsenal: when a third one has no place to hang, the worst one stays here
    if last and (#s.weapons > L.WEAPONS or (s.homeless and #s.weapons > 2)) and reaches(body, last.square) then
        table.sort(s.weapons, function(a, b) return a.value > b.value end)
        local worst = s.weapons[#s.weapons].item
        if body:getInventory():contains(worst) and body:getPrimaryHandItem() ~= worst and not last.failed[worst]
                and last.container:hasRoomFor(body, worst) then
            job.batch = { { item = worst } }
            if body:isAttachedItem(worst) then K.Gear.takeOff(body, worst) end
            return begin(npc, act, "leave", K.Gear.Take:new(body, worst, body:getInventory(), last.container))
        end
    end
    local best, from = bestInReach(npc)
    if not best then
        -- Neither of use nor of no use: somebody else is at it, or it cannot be looked into
        if not job.object and not memory(npc).searched[job.mark] and not claimed(npc, job.container) then
            forget(npc, job, "PROBLEM I cannot look into it")
        end
        npc.loot, npc.gearAt = nil, nil     -- now everything goes where it belongs
        return true
    end
    job.place, job.batch = from, batch(npc, from, best)
    begin(npc, act, "take", K.Gear.Take:new(body, best.item, from.container, best.to))
    -- The game makes one action of them (ISInventoryTransferAction:checkQueueList), small things of a kind in one grip
    for i = 2, #job.batch do
        ISTimedActionQueue.add(K.Gear.Take:new(body, job.batch[i].item, from.container, best.to))
    end
    return true
end

-- Did the last action do what it was for?
local function settle(npc, job)
    local place, moved = job.place, 0
    for _, thing in ipairs(job.batch) do
        local item = thing.item
        if job.step == "take" and thing.to:contains(item) then
            moved, place.taken = moved + 1, place.taken + 1
            if SORTED[thing.kind] then job.sort = true end
            K.log("took " .. item:getFullType() .. " from " .. place.name .. ": " .. thing.why, npc)
        elseif job.step == "leave" then
            npc.shed = npc.shed or {}
            npc.shed[item] = true
            if place.container:contains(item) then
                moved = moved + 1
                K.log("left " .. item:getFullType() .. " in " .. place.name .. ": one spare weapon is enough", npc)
            end
        end
    end
    if moved == 0 then
        local item = job.batch[1].item
        place.attempts = (place.attempts or 0) + 1
        if place.attempts < L.TRIES then return end
        place.failed[item] = true
        K.log(string.format("PROBLEM could not %s %s, %d times", job.step, item:getFullType(), place.attempts), npc)
    end
    place.attempts = 0
end

local function work(npc, now, act)
    local body, job = npc.body, npc.loot
    local mine = npc.action ~= nil and npc.action == job.action
    if mine and act.busy(npc) then
        if job.step == "walk" and not job.wayKnown and now - job.since > L.WAY_MS then
            job.wayKnown = true
            local way = body:getPathFindBehavior2():getPathLength()
            if way > L.WAY_TILES then
                act.halt(npc)
                forget(npc, job, string.format("%.0f tiles to walk", way))
                return true
            end
        end
        if job.step == "walk" and not body:isRunning() then
            read(npc, now, false)
            -- Seen from here that there is nothing in it: on to the next one without stopping
            if not job.object and memory(npc).searched[job.mark] then npc.loot, npc.adrift = nil, npc.action end
        end
        return true
    end
    if mine then
        npc.action = nil
        if job.step == "gear" then
            if K.Gear.step(npc, now, act) then
                job.action = npc.action
                return true
            end
        elseif job.step == "grab" then
            local known = memory(npc)
            if job.to:contains(job.item) then
                K.log("picked up " .. job.item:getFullType() .. " from the floor: " .. job.why, npc)
            else
                job.grabs = (job.grabs or 0) + 1
                if job.grabs < L.TRIES then return begin(npc, act, "grab", Grab:new(body, job.object, job.to)) end
                K.log("PROBLEM could not pick up " .. job.item:getFullType(), npc)
            end
            known.searched[job.mark] = true
            npc.loot, npc.gearAt = nil, nil     -- put it where it belongs at once
            return true
        elseif job.step ~= "walk" then
            settle(npc, job)
        end
    end
    job.action = nil
    act.setAim(npc, false, now)
    if act.settling(npc, now) then
        act.halt(npc)
        return true
    end
    if not reaches(body, job.square) then
        job.tries = job.tries + 1
        local goal = job.object and standAt(body, job.square) or spotFor(npc, job.square)
        if not goal or job.tries > L.TRIES then
            forget(npc, job, goal and "I cannot get to it" or "nobody can stand next to it")
            return true
        end
        job.since, job.wayKnown = now, nil
        act.setState(npc, "going to search", job.name .. " at " .. where(job.square))
        act.walk(npc, goal)
        job.step, job.action = "walk", npc.action
        return true
    end
    if job.object then
        if not job.object:getSquare() then
            forget(npc, job, "somebody was faster")
            return true
        end
        act.setState(npc, "picking up", job.name .. " at " .. where(job.square) .. ", " .. job.why)
        return begin(npc, act, "grab", Grab:new(body, job.object, job.to))
    end
    act.setState(npc, "searching", job.name .. " at " .. where(job.square))
    if act.busy(npc) then act.halt(npc) end      -- still on the way to the last place
    if read(npc, now, true) then return true end
    return handle(npc, now, act)
end

local function search(npc, now, act)
    local done = work(npc, now, act)
    if npc.loot then npc.loot.state = npc.state end
    return done
end

-- On a journey of its own it sees what it walks past. True when it has stopped for something
local function passing(npc, now, act)
    local body = npc.body
    if not npc.heading or npc.frail or npc.entry or body:isRunning() or not safe(body) then return false end
    read(npc, now, false)
    local thing, place = bestInReach(npc)
    if not thing or thing.worth < L.STOP then return false end
    K.log(string.format("on my way: there is %s in %s at %s, stopping for it", thing.item:getFullType(), place.name, where(place.square)), npc)
    K.Npc.rest(npc)
    npc.heading = nil       -- the room it was going to is still to be searched
    npc.loot = { container = place.container, square = place.square, mark = place.mark, name = place.name, why = "I saw something in it", tries = 0 }
    return true
end

-- The journey it sent itself on is over: did it get there?
local function arrived(npc, now)
    local goal, known = npc.heading, memory(npc)
    npc.heading = nil
    if not goal then return end
    if goal.scared then
        K.note(npc, "I had to run from there, maybe later")
        return
    end
    local there = npc.body:getCurrentSquare()
    if there and (houseOf(there) and houseOf(there):getIDString() or "") == goal.house then K.Plan.arrived(npc) end
    if goal.recall then return K.Memory.arrived(npc, now, goal) end
    local here = npc.body:getCurrentSquare()
    local room, house = here and here:getRoom(), houseOf(here)
    -- A room it did get into counts as searched only when nothing is left in it
    if not (room and room:getRoomDef() and room:getRoomDef():getIDString() == goal.room) then known.rooms[goal.room] = true end
    local from = houseOf(goal.from)
    if (not house or house:getIDString() ~= goal.house) and not (from and from:getIDString() == goal.house) then
        known.houses[goal.house] = true
        K.log("did not get into that house, leaving it alone", npc)
    end
end

local function head(npc, act, way, why)
    local house = houseOf(way.square)
    if not act.goTo(npc, way.square, why) then
        memory(npc).rooms[way.room:getIDString()] = true
        return true
    end
    npc.order.since = getGameTime():getWorldAgeHours()
    npc.heading = { room = way.room:getIDString(), house = house and house:getIDString() or "", x = way.square:getX(), y = way.square:getY(),
        from = npc.body:getCurrentSquare() }
    return true
end

-- For KinWastes/Road: off to a house it has not been in. Gives back where to.
function L.travel(npc, act, cost, why)
    local way = nextHouse(npc, cost)
    return way and head(npc, act, way, why) and way or nil
end

function L.toggle(npc)
    npc.noLoot, npc.frail = not npc.noLoot, nil
    if npc.noLoot and npc.order.own then K.Npc.rest(npc) end
    L.drop(npc)
    npc.lootAt = nil
    K.log("order: look for things " .. tostring(not npc.noLoot), npc)
end

-- One line for the debug window and the snapshot
function L.describe(npc)
    local s = L.stock(npc.body)
    local _, want = goals(s)
    return string.format("%s%d bandages, food %.0f%%, water %.1f l, weapon %.2f, %s, %s, carries %.1f of %d; wants: %s",
        npc.frail and "in no state to go far (" .. npc.frail .. "); " or "", s.bandage,
        s.food * 100, s.water, s.best, s.bag and "a bag" or "no bag", K.Gear.describe(npc.body), npc.body:getInventoryWeight(), npc.body:getMaxWeight(), want)
end

-- Now that it lacks something it did not care for: what it has gone through is worth another look
local function recall(npc, test)
    local searched, again = memory(npc).searched, {}
    for mark in pairs(searched) do if test(mark) then table.insert(again, mark) end end
    for _, mark in ipairs(again) do searched[mark] = nil end
end

-- True while it is busy with that. act comes from Npc.lua.
function L.think(npc, now, act)
    local body, order = npc.body, npc.order
    npc.lootNow = now
    if npc.noLoot or order.kind ~= "hold" or order.strict then
        L.drop(npc)
        if not order.own or order.hurry then
            npc.gaze = nil
            return false
        end
        if lookAhead(npc, now, act) then return true end
        return not npc.noLoot and passing(npc, now, act)
    end
    if not safe(body) then
        if npc.loot then
            K.note(npc, "somebody is close: leaving " .. npc.loot.name .. " for later. " .. KinNative.threats(body, L.HUNTED_TILES))
        end
        L.drop(npc)
        npc.gaze = nil      -- a look cut short does not count
        return false
    end
    if npc.heading then
        arrived(npc, now)
    end
    -- After a fight, a flight or a bandage it may be somewhere else: choose anew from here
    -- (while it only looks the hands are free: then what it was at tells)
    if npc.loot and (npc.loot.action and npc.action ~= npc.loot.action or npc.loot.state and npc.state ~= npc.loot.state) then
        K.note(npc, "disturbed at " .. npc.loot.name .. ", looking around again")
        L.drop(npc)
        npc.gaze = nil
    end
    local frail = L.frail(npc)
    if npc.loot and (not frail or body:getCurrentSquare():getRoom()) then return search(npc, now, act) end
    if npc.loot then L.drop(npc) end
    -- A walk of another kind is still going on (out of the way of those behind a fence)
    if npc.aside then return false end
    if npc.housework and K.Home.work(npc, now, act) then return true end
    if K.Gear.think(npc, now, act) then return true end
    if npc.lootAt and now < npc.lootAt then return false end
    local s = L.stock(body)
    -- Those on the dead were none of its business as long as its own were good
    if s.shoes then npc.soleless = nil elseif not npc.soleless then
        npc.soleless = true
        recall(npc, function(mark) return mark:find("^corpse") end)
        K.log("my shoes are done for: I need others, off the dead if need be", npc)
    end
    -- Nor were warm things in summer
    if not s.cold then npc.chilled = nil elseif not npc.chilled then
        npc.chilled = true
        recall(npc, function(mark) return mark:find("^corpse") or CLOTHES[mark:match("^%S+ (%S+)") or ""] end)
        K.log("I am cold: " .. K.Dress.describe(npc) .. ". I need clothes, out of the wardrobes or off the dead", npc)
    end
    local need, want = goals(s)
    npc.wants = wants(npc, s, need)
    K.Plan.think(npc, s, need)
    if K.Home.start(npc, now, act) then return true end
    if K.Plan.stays(npc, s) and K.Road.homeInReach(npc) then need = {} end
    npc.wants = wants(npc, s, need)
    if #need == 0 then
        npc.lootAt = now + L.REST_MS
        K.Plan.back(npc, s, need)
        if not npc.content then K.log("I have all I need: " .. L.describe(npc), npc) end
        npc.content = true
        return K.Road.onward(npc, now, act)
    end
    npc.content = nil
    if frail and not body:getCurrentSquare():getRoom() then
        npc.lootAt = now + L.REST_MS
        return false
    end
    local job, count = nextOnFloor(npc), 0
    if not job then job, count = nextContainer(npc, need) end
    if job then
        npc.loot, npc.told = job, nil
        K.note(npc, string.format("looking for things, %s; %d places here worth a look, next %s at %s: %s", want,
            count, job.name, where(job.square), job.why))
        return search(npc, now, act)
    end
    -- On the way to a place that turned out to be of no use, and there is no other
    if npc.adrift and npc.adrift == npc.action then act.halt(npc) end
    npc.adrift = nil
    local here, known = body:getCurrentSquare(), memory(npc)
    local room, house = here and here:getRoom(), houseOf(here)
    if room and room:getRoomDef() then
        local id = room:getRoomDef():getIDString()
        known.rooms[id] = covered(known.rooms[id], npc)
    end
    if house then
        if room then known.been[house:getIDString()] = true end
        local way = nextRoom(npc, house)
        K.Memory.over(npc, way ~= nil)
        -- What it left here itself is no journey, and needs no reason to set out
        local best, cost = K.Memory.best(npc, s, need, true)
        if best and (not way or cost < tiles(body, way.square)) then return K.Memory.go(npc, act, best) end
        if way then return head(npc, act, way, "nothing more here, the next room: " .. tostring(way.room:getName())
            .. (way.room:getZ() < 0 and " in the cellar" or "")) end
        if not npc.shunned and not covers(known.houses[house:getIDString()], npc) then
            known.houses[house:getIDString()] = covered(known.houses[house:getIDString()], npc)
            K.log("this house is searched", npc)
        end
    end
    if not house then K.Memory.over(npc, false) end
    K.Plan.back(npc, s, need)
    if frail then
        npc.lootAt = now + L.REST_MS
        if npc.stayTold ~= frail then K.note(npc, "the next house has to wait: " .. frail) end
        npc.stayTold = frail
        return false
    end
    npc.stayTold = nil
    if npc.pot then
        npc.lootAt = now + L.REST_MS
        return false
    end
    if K.Road.notYet(npc, now) then return false end
    if K.Road.homeTime(npc) and K.Road.homeward(npc, now, act) then return true end
    if K.Home.turnBack(npc, now, act, s) then return true end
    local go = K.Plan.choose(npc, s, need)
    if go then
        K.Plan.setOut(npc, s, go.kind, go.tiles)
        if go.best then return K.Memory.go(npc, act, go.best) end
        return head(npc, act, go.way, (go.way.sign and "there is a sign, " .. go.way.sign .. ", " or "a house I have not been to, ") .. want)
    end
    npc.lootAt = now + L.REST_MS
    if not npc.told then
        K.log("nothing left to search around here" .. (npc.shunned and " but " .. npc.shunned
            or string.format(" (no other house within %d tiles of me and %d of the player)", L.HOUSE_TILES, L.LEASH)) .. ", " .. want, npc)
    end
    npc.told = true
    return K.Road.homeward(npc, now, act)
end
