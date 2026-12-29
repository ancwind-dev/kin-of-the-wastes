-- Looking for things. With no order and nobody about, an NPC searches what is around for what it lacks: bandages, a
-- better weapon, a bag, food and water. It plays by a player's rules:
--   it knows the furniture and the corpses it can see, but not what is inside before it stands there and looks;
--   taking is the game's own action, item after item, with its animation and time, up to the weight it can carry;
--   things on the floor it sees without searching, and picks up only what it wants;
--   what is shut or dirty it takes, too, if it knows what to do about it (KinWastes/Kitchen);
--   first the room it is in, then the other rooms of the house, then the nearest house it has not been to. That is an
--   order it gives itself, so doors, windows and fences are dealt with as on any other order. Cellars are rooms, too.
-- When it has the least it needs, it goes on for a stock, as long as it can carry that well.
-- What it takes is put in its place by KinWastes/Gear. A place it had to run from it avoids for a while.
-- Things are judged by what they do, not by name, so those of other mods count too.

require "KinWastes/Journal"
require "KinWastes/Mend"
require "TimedActions/ISBaseTimedAction"
require "KinWastes/Gear"

local K = KinWastes
local L = {
    WANT = { bandage = 5, food = 1.0, water = 1.0 },   -- bandages; food by the hunger it stills (1 is all of it); litres
    STOCK = { bandage = 8, food = 3.0, water = 2.0 },   -- having that, it goes on until it has this ...
    LOAD = 0.75,            -- ... but not when it carries more than this part of what it can
    BETTER = 1.15,          -- a weapon must be so many times better to be worth the change
    WEAPONS = 3,            -- the one in the hands and two spare ones, if each has its place on the back or the belt
    SPARE = 0.25,           -- a spare one may be weak, but not weaker than this
    CROWD = 3,              -- where it sees so many zombies ...
    CROWD_FAST = 2,         -- (so many where at least half of all zombies sprint: they look alike until they run)
    CROWD_TILES = 6,        -- ... this close to a place it does not go by itself
    NEAR_TILES = 8,         -- nobody on its feet closer than this ...
    HUNTED_TILES = 12,      -- ... and nobody after it closer than this, or behind a wall ...
    BEHIND_TILES = 5,       -- ... closer than this
    FEAR_TILES = 14,        -- so far around the place where a flight began, and the one it was going to ...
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
    LOOK_TIME = 70,         -- going through a container, as the game counts time
    WAY_TILES = 40,         -- a longer way than this to a cupboard is none
    WAY_MS = 300,           -- the game has found the way within this time
    TRIES = 3,              -- to get to one place, or to do one thing there
    REST_MS = 15000,        -- nothing to do: think again after this long
    LISTED = 12,            -- things named in one line of the journal
}
K.Loot = L

-- What a player expects to find in there
local HINTS = { medicine = "bandage", fridge = "food", freezer = "food", counter = "food", overhead = "food",
    shelves = "food", dresser = "bandage", wardrobe = "bag", locker = "bag", crate = "weapon", metal_shelves = "weapon", toolcabinet = "weapon" }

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
    local function count(item)
        K.Kitchen.count(body, item, s)
        if instanceof(item, "HandWeapon") then
            local value = L.weaponValue(item, body)
            table.insert(s.weapons, { item = item, value = value or 0 })
            if item ~= body:getPrimaryHandItem() and not body:isAttachedItem(item) and not K.Gear.placeFor(body, item) then s.homeless = true end
            if value and value > s.best then s.best, s.weapon = value, item end
        elseif instanceof(item, "Food") then
            if edible(item) then s.food = s.food - item:getHungChange() end
        else
            if K.Gear.SLINGS[item:getFullType()] then s.sling = true end
            if K.Gear.isShoes(item) and K.Gear.goodShoes(item) then s.shoes = true end
            local fluid = litres(item)
            if fluid and drinkable(fluid) then s.water = s.water + fluid:getAmount() end
        end
    end
    each(body:getInventory():getItems(), count)
    if s.bag then each(s.bag:getInventory():getItems(), count) end
    s.bandage = K.Mend.supply(body)
    s.shoes = s.shoes or not K.Mend.soleless(body)
    s.laden = body:getInventoryWeight() > L.LOAD * body:getMaxWeight()
    return s
end

local function enough(s, kind)
    return s[kind] >= (s.laden and L.WANT or L.STOCK)[kind]
end

-- "kind", how much it is wanted, and why; or nil and why not
local function judge(body, item, s)
    if item:isCanBandage() and item:getBandagePower() > 0 then
        if item:isInfected() or item:getType():find("Dirty") then return nil, 0, "dirty" end
        if enough(s, "bandage") then return nil, 0, "bandages enough" end
        return "bandage", 100 + item:getBandagePower(), string.format("I have %d bandages", s.bandage)
    end
    local use, much, reason = K.Kitchen.judge(body, item, s)
    if use ~= false then return use, much, reason end
    if instanceof(item, "HandWeapon") then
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
        if s.shoes then return nil, 0, "my shoes will do" end
        if not K.Gear.goodShoes(item) then return nil, 0, "no better than mine" end
        return "shoes", 85, "mine are done for"
    end
    if K.Mend.tearable(item) then
        if s.bandage >= L.WANT.bandage then return nil, 0, "bandages enough" end
        return "cloth", 90, string.format("to tear up, I have %d bandages", s.bandage)
    end
    if instanceof(item, "InventoryContainer") then
        if item:canBeEquipped() ~= ItemBodyLocation.BACK then return nil, 0, "not for the back" end
        if s.bag then return nil, 0, "I have a bag" end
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

local function lacking(s)
    local out = {}
    if s.bandage < L.WANT.bandage then table.insert(out, "bandage") end
    if s.best == 0 then table.insert(out, "weapon") end
    if s.food < L.WANT.food then table.insert(out, "food") end
    if s.water < L.WANT.water then table.insert(out, "water") end
    if not s.bag then table.insert(out, "bag") end
    if not s.shoes then table.insert(out, "shoes") end
    return out
end

-- What it looks for now, the same in words, and whether that is only a stock
local function goals(s)
    local need = lacking(s)
    if #need > 0 then return need, "still lacking " .. table.concat(need, ", ") end
    if s.laden then return need, "nothing" end
    for _, kind in ipairs({ "bandage", "food", "water" }) do
        if s[kind] < L.STOCK[kind] then table.insert(need, kind) end
    end
    return need, #need > 0 and "for a stock of " .. table.concat(need, ", ") or "nothing"
end

-- What it does not need at once goes into the bag; the rest has to be at hand (Mend looks only into the pockets)
local STOWED = { food = true, water = true, vessel = true, tinder = true, tool = true }
local function destination(body, item, kind, s)
    local inventory = body:getInventory()
    if STOWED[kind] and s.bag and s.bag:getInventory():hasRoomFor(body, item) then
        return s.bag:getInventory()
    end
    if body:getInventoryWeight() + item:getActualWeight() > body:getMaxWeight() then return nil end
    return inventory:hasRoomFor(body, item) and inventory or nil
end

----- the hands -----

local function place(action, container)
    action:setActionAnim("Loot")
    action:setAnimVariable("LootPosition", "")
    if container:getContainerPosition() then action:setAnimVariable("LootPosition", container:getContainerPosition()) end
    if container:getType() == "freezer" and container:getFreezerPosition() then
        action:setAnimVariable("LootPosition", container:getFreezerPosition())
    end
    if instanceof(container:getParent(), "IsoDeadBody") then action:setAnimVariable("LootPosition", "Low") end
    action.character:reportEvent("EventLootItem")
end

local function turnTo(action, container)
    if not container:getParent() then return false end
    action.character:faceThisObject(container:getParent())
    return action.character:shouldBeTurning()
end

-- What a player does by opening the loot window next to a cupboard: only now the game decides what is inside
local Search = ISBaseTimedAction:derive("KinWastesSearch")

function Search:isValid() return true end

function Search:waitToStart() return turnTo(self, self.container) end

function Search:start()
    place(self, self.container)
    self:setOverrideHandModels(nil, nil)
    self.sound = self.character:playSound("RummageInInventory")
end

function Search:quiet()
    if self.sound then self.character:getEmitter():stopSound(self.sound) end
    self.sound = nil
end

function Search:stop()
    self:quiet()
    ISBaseTimedAction.stop(self)
end

function Search:perform()
    self:quiet()
    if not self.container:isExplored() then
        ItemPicker.fillContainer(self.container, self.character)
        self.container:setExplored(true)
    end
    self.found = true
    ISBaseTimedAction.perform(self)
end

function Search:complete() return true end

function Search:new(character, container)
    local o = ISBaseTimedAction.new(self, character)
    o.container = container
    o.maxTime = L.LOOK_TIME
    o.stopOnWalk, o.stopOnRun, o.stopOnAim = true, true, true
    return o
end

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

-- What the NPC knows of the world; for now only where it has been. Texts and numbers only: it is saved, and the objects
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
        if other ~= npc and not other.dead and other.loot and other.loot.container == container then return true end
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

L.tiles, L.leashed, L.standAt, L.reaches, L.inSight = tiles, leashed, standAt, reaches, inSight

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

local function nextContainer(npc, need)
    local body, known, wanted = npc.body, memory(npc), {}
    for _, kind in ipairs(need) do wanted[kind] = true end
    local best, count = nil, 0
    inSight(body, function(at) containersOn(at, function(container, square)
        local mark = markOf(container, square)
        if known.searched[mark] or container:isLockedToCharacter(body) or not leashed(square) then return end
        count = count + 1
        local corpse = instanceof(container:getParent(), "IsoDeadBody")
        local hint = corpse and "shoes" or HINTS[container:getType()]
        local cost = tiles(body, square) - (hint and wanted[hint] and L.HINT or 0)
        if best and cost >= best.cost or claimed(npc, container) then return end
        best = { container = container, square = square, cost = cost, tries = 0, mark = mark,
            name = corpse and "a corpse" or tostring(container:getType()),
            why = hint and wanted[hint] and "there may be " .. hint .. " in it" or "the nearest one" }
    end) end)
    return best, count
end

-- Not to that place again of its own accord, for a while
local function shun(npc, now, x, y)
    local fears = npc.fears or {}
    npc.fears = {}
    for _, f in ipairs(fears) do
        if now < f.till then table.insert(npc.fears, f) end
    end
    table.insert(npc.fears, { x = x, y = y, till = now + L.FEAR_MS })
end

L.shun = shun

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

-- Why it is in no state to go anywhere, or nil. Remembered until it is clearly better: npc.frail
function L.frail(npc)
    local health, force = npc.body:getBodyDamage():getOverallBodyHealth(), KinNative.force(npc.body)
    local limit, why = npc.frail and L.WELL or L.FRAIL, nil
    if health < limit[1] then why = string.format("health %.0f", health)
    elseif force < limit[2] then why = string.format("weak arms, %.2f", force) end
    if why and not npc.frail then K.log("in no state to go far or to search out here: " .. why .. ". Under a roof first, and rest", npc) end
    if npc.frail and not why then K.log(string.format("well enough again: health %.0f, arms %.2f", health, force), npc) end
    npc.frail = why
    local stats = npc.body:getStats()
    local must
    for name, most in pairs(L.DESPERATE) do
        if stats:get(CharacterStat[name]) >= most then must = string.lower(name) end
    end
    if why and must and npc.mustTold ~= must then K.log("in no state to go, " .. why .. ", but I have to: " .. must, npc) end
    npc.mustTold = why and must or nil
    return not must and why or nil
end

function feared(npc, square)
    if K.Alarm.shunned(npc, square) then return true end
    for _, f in ipairs(npc.fears or {}) do
        local dx, dy = square:getX() - f.x, square:getY() - f.y
        if npc.lootNow < f.till and dx * dx + dy * dy < L.FEAR_TILES * L.FEAR_TILES then return true end
    end
    return false
end

local function houseOf(square)
    local building = square and square:getBuilding()
    return building and building:getDef() or nil
end

L.feared, L.houseOf = feared, houseOf

-- So many together are too many to go near them
function L.crowd()
    return KinNative.sprinterShare() >= 0.5 and L.CROWD_FAST or L.CROWD
end

-- Another room of this house; the nearest first, other floors last
local function nextRoom(npc, house, limit)
    local known, best, bestGap = memory(npc), nil, nil
    npc.shunned = false
    each(house:getRooms(), function(room)
        if known.rooms[room:getIDString()] or not room:getIsoRoom() then return end
        local square = room:getFreeSquare()
        -- Some "rooms" are a porch: nothing to get into (seen in game, 0.0.13)
        if not square or not square:getRoom() or not leashed(square) then return end
        local gap = tiles(npc.body, square)
        if (best and gap >= bestGap) or (limit and gap >= limit) then return end
        if feared(npc, square) then
            npc.shunned = K.Alarm.shunned(npc, square) and "where the alarm went off" or "where I had to run from"
            return
        end
        if KinNative.crowd(npc.body, square:getX(), square:getY(), L.CROWD_TILES) >= L.crowd() then
            npc.shunned = "where zombies stand about"
            return
        end
        best, bestGap = { room = room, square = square }, gap
    end)
    return best
end

local function nextHouse(npc)
    local body, known, seen, best, bestGap = npc.body, memory(npc), {}, nil, nil
    local cx, cy, shunned = math.floor(body:getX()), math.floor(body:getY()), false
    for x = cx - L.HOUSE_TILES, cx + L.HOUSE_TILES, 4 do
        for y = cy - L.HOUSE_TILES, cy + L.HOUSE_TILES, 4 do
            -- A cellar can be a house of its own
            for z = 0, -1, -1 do
                local house = houseOf(getCell():getGridSquare(x, y, z))
                local id = house and house:getIDString()
                if house and not seen[id] and not known.houses[id] then
                    seen[id] = true
                    local way = nextRoom(npc, house, bestGap)
                    shunned = shunned or npc.shunned
                    local gap = way and tiles(body, way.square)
                    if way and (way.square:getZ() == 0 or house:isBasement()) and (not best or gap < bestGap) then
                        best, bestGap = way, gap
                    end
                end
            end
        end
    end
    npc.shunned = shunned
    return best
end

----- doing it -----

local function safe(body)
    return KinNative.standing(body, L.NEAR_TILES) == 0 and KinNative.hunters(body, L.HUNTED_TILES, true) == 0
        and KinNative.hunters(body, L.BEHIND_TILES, false) == 0
        and KinNative.barred(body, K.Npc.BARRED_TILES) == 0
        and (KinNative.hunters(body, L.HUNTED_TILES, false) < 2 and not KinNative.fallen(body, L.BEHIND_TILES))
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
    if count < most then return false end
    K.log(string.format("%d of them stand about on my way, at %.0f,%.0f: not there. %s", count, x, y,
        KinNative.threats(body, L.FEAR_TILES)), npc)
    shun(npc, now, x, y)
    shun(npc, now, goal.x, goal.y)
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
    npc.loot, npc.gear = nil, nil
end

local function where(square)
    return string.format("%d,%d,%d", square:getX(), square:getY(), square:getZ())
end

local function forget(npc, job, why)
    memory(npc).searched[job.mark] = true
    K.log("leaving " .. job.name .. " at " .. where(job.square) .. ": " .. why, npc)
    npc.loot = nil
end

local function begin(npc, act, step, action)
    npc.loot.step, npc.loot.action = step, action
    npc.gear = nil
    act.start(npc, action)
    return true
end

-- The best thing in there, where it would go, and what is said about the rest
local function pick(npc, job)
    local body, s = npc.body, L.stock(npc.body)
    s.shed = npc.shed
    local best, left, count = nil, {}, 0
    each(job.container:getItems(), function(item)
        count = count + 1
        local kind, worth, why = judge(body, item, s)
        if kind and K.Kitchen.isPot(item) then kind, why = nil, "somebody is cooking here" end
        if kind and job.failed[item] then kind, why = nil, "I could not take it" end
        local to = kind and destination(body, item, kind, s)
        if kind and not to then kind, why = nil, "too heavy for me now" end
        if kind then
            if not best or worth > best.worth then best = { item = item, kind = kind, worth = worth, why = why, to = to } end
        else
            table.insert(left, item:getFullType() .. " (" .. why .. ")")
        end
    end)
    return best, left, count
end

local function finish(npc, job, left, count)
    local more = #left - L.LISTED
    while #left > L.LISTED do table.remove(left) end
    K.log(string.format("searched %s at %s: took %d, left %d%s%s", job.name, where(job.square), job.taken, count,
        #left > 0 and ": " .. table.concat(left, ", ") or "", more > 0 and " and " .. more .. " more" or ""), npc)
    memory(npc).searched[job.mark] = true
    npc.loot = nil
end

-- The hands are free: what comes next at this container
local function handle(npc, now, act)
    local body, job = npc.body, npc.loot
    -- What was taken goes to its place first: the weapon into the hand, the bag onto the back
    if K.Gear.step(npc, now, act) then
        job.step, job.action = "gear", npc.action
        return true
    end
    local s = L.stock(body)
    -- Not a whole arsenal: when a third one has no place to hang, the worst one stays here
    if (#s.weapons > L.WEAPONS or (s.homeless and #s.weapons > 2)) and job.container then
        table.sort(s.weapons, function(a, b) return a.value > b.value end)
        local worst = s.weapons[#s.weapons].item
        if body:getInventory():contains(worst) and body:getPrimaryHandItem() ~= worst and not job.failed[worst]
                and job.container:hasRoomFor(body, worst) then
            job.item = worst
            if body:isAttachedItem(worst) then K.Gear.takeOff(body, worst) end
            return begin(npc, act, "leave", K.Gear.Take:new(body, worst, body:getInventory(), job.container))
        end
    end
    local best, left, count = pick(npc, job)
    if not best then
        finish(npc, job, left, count)
        return true
    end
    job.item, job.kind, job.why, job.to = best.item, best.kind, best.why, best.to
    return begin(npc, act, "take", K.Gear.Take:new(body, best.item, job.container, best.to))
end

-- Did the last action do what it was for?
local function settle(npc, job)
    local body, item = npc.body, job.item
    local ok
    if job.step == "take" then
        ok = job.to:contains(item)
        if ok then
            job.taken = job.taken + 1
            K.log("took " .. item:getFullType() .. " from " .. job.name .. ": " .. job.why, npc)
        end
    elseif job.step == "leave" then
        ok = job.container:contains(item)
        npc.shed = npc.shed or {}
        npc.shed[item] = true
        if ok then K.log("left " .. item:getFullType() .. " in " .. job.name .. ": one spare weapon is enough", npc) end
    end
    if not ok then
        job.attempts = (job.attempts or 0) + 1
        if job.attempts < L.TRIES then return end
        job.failed[item] = true
        K.log(string.format("PROBLEM could not %s %s, %d times", job.step, item:getFullType(), job.attempts), npc)
    end
    job.attempts = 0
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
            end
        end
        return true
    end
    if mine then
        npc.action = nil
        if job.step == "search" then job.open = job.action.found == true end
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
        elseif job.step ~= "walk" and job.step ~= "search" then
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
        local goal = standAt(body, job.square)
        if not goal or job.tries > L.TRIES then
            forget(npc, job, goal and "I cannot get to it" or "nobody can stand next to it")
            return true
        end
        job.since, job.wayKnown = now, nil
        act.setState(npc, "going to search", job.name .. " at " .. where(job.square) .. ", " .. job.why)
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
    if not job.open then
        job.searches = (job.searches or 0) + 1
        if job.searches > L.TRIES then
            forget(npc, job, "PROBLEM I cannot open it")
            return true
        end
        return begin(npc, act, "search", Search:new(body, job.container))
    end
    return handle(npc, now, act)
end

-- The journey it sent itself on is over: did it get there?
local function arrived(npc)
    local goal, known = npc.heading, memory(npc)
    npc.heading = nil
    if not goal then return end
    if goal.scared then
        K.note(npc, "I had to run from there, maybe later")
        return
    end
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
    npc.heading = { room = way.room:getIDString(), house = house and house:getIDString() or "", x = way.square:getX(), y = way.square:getY(),
        from = npc.body:getCurrentSquare() }
    return true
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

-- True while it is busy with that. act comes from Npc.lua.
function L.think(npc, now, act)
    local body, order = npc.body, npc.order
    npc.lootNow = now
    if npc.noLoot or order.kind ~= "hold" or order.strict then
        L.drop(npc)
        return order.own and not order.hurry and lookAhead(npc, now, act) or false
    end
    if not safe(body) then
        if npc.loot then
            K.note(npc, "somebody is close: leaving " .. npc.loot.name .. " for later. " .. KinNative.threats(body, L.HUNTED_TILES))
        end
        L.drop(npc)
        return false
    end
    if npc.heading then arrived(npc) end
    -- After a fight, a flight or a bandage it may be somewhere else: choose anew from here
    if npc.loot and npc.loot.action and npc.action ~= npc.loot.action then
        K.note(npc, "disturbed at " .. npc.loot.name .. ", looking around again")
        L.drop(npc)
    end
    local frail = L.frail(npc)
    if npc.loot and (not frail or body:getCurrentSquare():getRoom()) then return work(npc, now, act) end
    if npc.loot then L.drop(npc) end
    -- A walk of another kind is still going on (out of the way of those behind a fence)
    if npc.aside then return false end
    if K.Gear.think(npc, now, act) then return true end
    if npc.lootAt and now < npc.lootAt then return false end
    local s = L.stock(body)
    -- Those on the dead were none of its business as long as its own were good
    if s.shoes then npc.soleless = nil elseif not npc.soleless then
        npc.soleless = true
        local searched, again = memory(npc).searched, {}
        for mark in pairs(searched) do if mark:find("^corpse") then table.insert(again, mark) end end
        for _, mark in ipairs(again) do searched[mark] = nil end
        K.log("my shoes are done for: I need others, off the dead if need be", npc)
    end
    local need, want = goals(s)
    if #need == 0 then
        npc.lootAt = now + L.REST_MS
        if not npc.content then K.log("I have all I need: " .. L.describe(npc), npc) end
        npc.content = true
        return false
    end
    npc.content = nil
    if frail and not body:getCurrentSquare():getRoom() then
        npc.lootAt = now + L.REST_MS
        return false
    end
    local job, count = nextOnFloor(npc), 0
    if not job then job, count = nextContainer(npc, need) end
    if job then
        job.taken, job.failed = 0, {}
        npc.loot, npc.told = job, nil
        K.note(npc, string.format("looking for things, %s; %d places here not searched yet, next %s at %s: %s", want,
            count, job.name, where(job.square), job.why))
        return work(npc, now, act)
    end
    local here, known = body:getCurrentSquare(), memory(npc)
    local room, house = here and here:getRoom(), houseOf(here)
    if room and room:getRoomDef() then known.rooms[room:getRoomDef():getIDString()] = true end
    if house then
        if room then known.been[house:getIDString()] = true end
        local way = nextRoom(npc, house)
        if way then return head(npc, act, way, "nothing more here, the next room: " .. tostring(way.room:getName())
            .. (way.room:getZ() < 0 and " in the cellar" or "")) end
        if not npc.shunned and not known.houses[house:getIDString()] then
            known.houses[house:getIDString()] = true
            K.log("this house is searched", npc)
        end
    end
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
    local way = nextHouse(npc)
    if way then return head(npc, act, way, "a house I have not been to, " .. want) end
    npc.lootAt = now + L.REST_MS
    if not npc.told then
        K.log("nothing left to search around here" .. (npc.shunned and " but " .. npc.shunned
            or string.format(" (no other house within %d tiles of me and %d of the player)", L.HOUSE_TILES, L.LEASH)) .. ", " .. want, npc)
    end
    npc.told = true
    return false
end
