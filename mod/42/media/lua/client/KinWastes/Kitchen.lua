-- What is not ready to eat or drink. A year after the end most of what is left is shut or dirty:
--   cans, jars, packets: opened with the game's own recipes, by its own action. With an opener in the hand, or with a sharp
--   knife at a table, which can cost a cut finger, as it does a player. Which thing is opened how is read from the
--   recipes, so those of other mods count, too;
--   dirty water: a tablet makes it clean, or a pot on a fire: a stove with current, a barbecue, a fireplace. A lighter and
--   something that burns quickly light one. The game does the boiling; the NPC stands by and takes the pot off in time;
--   rain: a pot put out under the sky, and fetched when it is full or the rain is over. Rain water is dirty.
--   When nothing else is left it drinks dirty water: better sick than dead of thirst;
--   dry and raw food: beans, lentils, peas, flour, noodles go into a pot of water, up to six things, as the game's recipes
--   for soup have it, those of other mods, too. It takes most of an hour on the fire, and fuel for as long: wood, coal,
--   books. Raw meat, fish and eggs are put on the fire as they are. What is burnt stays where it is.
-- KinWastes/Needs decides when, this file knows how. Everything goes on from where the things are, not from where the work
-- was left: whoever had to run finds the pot again (npc.pot).

require "KinWastes/Journal"
require "KinWastes/Gear"
require "KinWastes/Loot"
require "KinWastes/Needs"

local K = KinWastes
local C = {
    GUESS = 0.2,            -- nobody knows what is in a can without a label
    RATION = 0.3,           -- litres in a can of water
    RISKY_AT = 3,           -- so hungry (moodle): a dented can will do
    DIRTY_AT = 3,           -- so thirsty: dirty water will do
    SCOOP = 0.3,            -- less dirty water than this is not worth the trouble
    VESSEL = { 0.25, 3 },   -- litres: what one drinks from or cooks in
    WORTH = 0.5,            -- litres: smaller ones it uses (an empty can boils water, too), but does not look for
    TINDER = 3,             -- things to light a fire with that it keeps
    LIGHTS = 3,             -- times it lights the fire for one pot
    PUTS = 2,               -- times it tries to put it on, and to take it off
    BOIL_HOURS = 1.5,       -- it should boil within this time; food in so much more than it needs
    WARM_MINUTES = 5,       -- until a thing is hot. Dirty water is clean a moment later (InventoryItem.update)
    PACE = 1.1,             -- on a wood fire things cook so much faster than the clock (Food.update: heat / 1.5)
    KETTLE = 1,             -- litres: a pot to cook soup in
    CRUMB = 0.05,           -- food that stills less than this is not worth a fire
    DISH_MINUTES = 10,      -- what takes longer than this was put together to be cooked. A sandwich was not
    BURN = 70,              -- minutes: so much to burn it keeps while it has something to cook
    FEEDS = 12,             -- times it puts wood on for one pot
    RAIN = 0.05,            -- so much rain is worth a pot
    RAIN_HOURS = 4,         -- after that it takes the pot in, whatever is in it
    DRY_HOURS = 0.2,        -- no rain for this long, and nothing in it
    FULL = 0.8,             -- full enough
    SKY_TILES = 10,         -- the pot is put out no farther than this
    POT_TILES = 40,         -- from farther away it does not come back for a pot
    DARK = 0.43,            -- the light a player needs to work by (IsoPlayer.tooDarkToRead)
}
K.Kitchen = C

local L, G, N = K.Loot, K.Gear, K.Needs

local function each(list, f)
    for i = 0, list:size() - 1 do f(list:get(i)) end
end

local function hours()
    return getGameTime():getWorldAgeHours()
end

----- what can be opened, and how -----

-- What a thing that has just been opened is good for: hunger it stills, or litres to drink
local function content(name, count)
    local item = instanceItem(name)
    if not item then return nil end
    if instanceof(item, "Food") then
        return L.edible(item) and { food = -item:getHungChange() * count } or nil
    end
    local fluid = L.litres(item)
    return fluid and L.drinkable(fluid) and { water = fluid:getAmount() * count } or nil
end

-- What comes out of what, by the names of the shut things
local function results(recipe, input)
    local out, name = {}, recipe:getName()
    if recipe:getOutputs():size() == 0 then
        each(input:getPossibleInputItems(), function(kind)
            local item = instanceItem(kind:getFullName())
            local fluid = item and L.litres(item)
            if fluid then
                out[kind:getFullName()] = L.drinkable(fluid, true) and { water = fluid:getAmount() } or nil
            elseif name:find("Water") then
                out[kind:getFullName()] = { water = C.RATION }
            else
                out[kind:getFullName()] = { food = C.GUESS, risky = name:find("Dented") ~= nil }
            end
        end)
        return out
    end
    local made = recipe:getOutputs():get(0)
    local mapper = made:getOutputMapper()
    if mapper and not mapper:isEmpty() then
        each(mapper:getResultItems(), function(result)
            local inside = content(result:getFullName(), made:getIntAmount())
            each(mapper:getPatternForResult(result), function(kind) out[kind:getFullName()] = inside end)
        end)
    elseif made:getPossibleResultItems():size() > 0 then
        local inside = content(made:getPossibleResultItems():get(0):getFullName(), made:getIntAmount())
        each(input:getPossibleInputItems(), function(kind) out[kind:getFullName()] = inside end)
    end
    return out
end

-- One recipe "Open...": a thing, and perhaps a tool that is kept
local function learn(recipe, ways)
    if recipe:getCategory() ~= "Cooking" or not recipe:getName():find("^Open") then return false end
    local inputs, thing, tool = recipe:getInputs(), nil, nil
    each(inputs, function(input)
        if inputs:size() > 1 and input:isKeep() then tool = input else thing = input end
    end)
    if inputs:size() > 2 or not thing or (inputs:size() == 2 and not tool) then return false end
    local tools
    if tool then
        tools = {}
        each(tool:getPossibleInputItems(), function(kind) tools[kind:getFullName()] = true end)
    end
    for name, inside in pairs(results(recipe, thing)) do
        ways[name] = ways[name] or {}
        table.insert(ways[name], { recipe = recipe, tools = tools, food = inside.food, water = inside.water, risky = inside.risky,
            table = recipe:isAnySurfaceCraft(), dark = recipe:canBeDoneInDark() })
    end
    return true
end

-- Read once, when somebody first looks at a can
local function ways()
    if C.ways then return C.ways end
    local all, recipes, things = {}, 0, 0
    each(getScriptManager():getAllCraftRecipes(), function(recipe)
        local ok, done = pcall(learn, recipe, all)
        if not ok then K.log("ERROR cannot read the recipe " .. tostring(recipe:getName()) .. ": " .. tostring(done)) end
        if ok and done then recipes = recipes + 1 end
    end)
    for _ in pairs(all) do things = things + 1 end
    C.ways = all
    K.log(string.format("know how to open %d kinds of things, from %d recipes", things, recipes))
    return all
end

-- The ways to open this very thing; nil for what is not shut
local function shut(item)
    local list = ways()[item:getFullType()]
    local fluid = list and item:getFluidContainer()
    if fluid and fluid:canPlayerEmpty() then return nil end
    return list
end

-- The tool for it that it carries; the second result: can it be done with what there is?
local function toolFor(body, way)
    if not way.tools then return nil, true end
    local best
    N.carried(body, function(item)
        if not best and way.tools[item:getFullType()] and not item:isBroken() and not (item:hasSharpness() and item:isDull()) then best = item end
    end)
    return best, best ~= nil
end

-- The best way with what it has, and the tool; nil when there is none
local function wayFor(body, list)
    local best, bestTool, bestCost
    for _, way in ipairs(list) do
        local tool, able = toolFor(body, way)
        local cost = (way.table and 10 or 0) + (way.tools and 1 or 0)
        if able and (not best or cost < bestCost) then best, bestTool, bestCost = way, tool, cost end
    end
    return best, bestTool
end

----- fire and water -----

local function isStarter(item)
    return (item:hasTag(ItemTag.START_FIRE) or item:getType() == "Lighter" or item:getType() == "Matches") and item:getCurrentUses() > 0
end

-- Bandages burn well, too, but they are for something else
local function isTinder(item)
    return not item:isCanBandage() and not K.Mend.remedy(item) and not K.Mend.tearable(item) and not instanceof(item, "HandWeapon")
        and ISCampingMenu.isValidTinder(item) == true and ISCampingMenu.getFuelDurationForItem(item) > 0
end

-- Something to carry water in: nothing else in it
local function vessel(item)
    local fluid = item:getFluidContainer()
    if not fluid or not item:canStoreWater() or fluid:getCapacity() < C.VESSEL[1] or fluid:getCapacity() > C.VESSEL[2] then return nil end
    if not fluid:canPlayerEmpty() then return nil end
    if not fluid:isEmpty() and not fluid:getPrimaryFluid():isCategory(FluidCategory.Water) then return nil end
    return fluid
end

local function dirty(fluid)
    return fluid ~= nil and not fluid:isEmpty() and fluid:isTainted() and fluid:getPrimaryFluid():isCategory(FluidCategory.Water)
end

local function burning(fire)
    if instanceof(fire, "IsoStove") then return fire:Activated() end
    return fire:isLit()
end

local function minutesOf(item)
    return ISCampingMenu.getFuelDurationForItem(item)
end

-- What keeps a fire going. Not planks and branches: they are weapons, and it would carry them about for ever
local function isFuel(item)
    return not item:isCanBandage() and not K.Mend.remedy(item) and not K.Mend.tearable(item) and not instanceof(item, "HandWeapon") and not instanceof(item, "Clothing")
        and not instanceof(item, "InventoryContainer") and ISCampingMenu.isValidFuel(item) == true and minutesOf(item) >= 1
end

local function takesFuel(fire)
    return instanceof(fire, "IsoFireplace") or (instanceof(fire, "IsoBarbecue") and not fire:isPropaneBBQ())
end

-- How long it has to stay on the fire yet
local function minutesLeft(item)
    if not instanceof(item, "Food") then return C.WARM_MINUTES end
    return math.max(1, item:getMinutesToCook() - item:getCookingTime()) / C.PACE + C.WARM_MINUTES
end

-- The nearest thing to cook or boil water on, and how it is lit: "burning", "switch" or "tinder". minutes: so long it has to
-- burn, and burn: for so long there is wood and paper. The third result: why there is none
local function findFire(npc, now, starter, tinder, minutes, burn)
    local how, why = {}, "nothing here to cook on"
    local fire = N.search(npc, now, N.HOUSE_TILES, function(object)
        if instanceof(object, "IsoStove") then
            if object:isMicrowave() or not object:getContainer() or not object:getContainer():isPowered() then return nil end
            how[object] = object:Activated() and "burning" or "switch"
        elseif object:isFireInteractionObject() and object:getContainer() then
            if object:isLit() then how[object] = "burning"
            elseif instanceof(object, "IsoBarbecue") and object:isPropaneBBQ() then
                if not object:hasFuel() then return nil end
                how[object] = "switch"
            elseif starter and tinder then how[object] = "tinder"
            else
                why = "nothing to light a fire with"
                return nil
            end
            if takesFuel(object) and object:getFuelAmount() + burn < minutes then
                why = string.format("the fire has to burn for %.0f minutes, I have wood and paper for %.0f", minutes, object:getFuelAmount() + burn)
                return nil
            end
        else return nil end
        return how[object] == "tinder" and 3 or 0
    end, true)
    return fire, fire and how[fire], why
end

-- Somewhere to scoop dirty water from
local function findDirty(npc, now)
    return N.search(npc, now, N.HOUSE_TILES, function(object)
        if instanceof(object, "IsoWorldInventoryObject") or not object:hasWater() or not object:isTaintedWater()
                or object:getFluidAmount() < C.SCOOP then return nil end
        return 0
    end, true)
end

local function raining()
    local sky = getClimateManager()
    return sky:getPrecipitationIntensity() >= C.RAIN and not sky:getPrecipitationIsSnow()
end

-- A place under the sky for the pot
local function findSky(npc)
    local body, best, bestGap = npc.body, nil, nil
    if math.floor(body:getZ()) ~= 0 then return nil end
    local cx, cy = math.floor(body:getX()), math.floor(body:getY())
    for x = cx - C.SKY_TILES, cx + C.SKY_TILES do
        for y = cy - C.SKY_TILES, cy + C.SKY_TILES do
            local square = getCell():getGridSquare(x, y, 0)
            local gap = square and L.tiles(body, square)
            if square and (not best or gap < bestGap) and square:isOutside() and square:isFree(false)
                    and square:getWorldObjects():size() == 0 and L.leashed(square) and not L.feared(npc, square)
                    and not (npc.order.strict and not L.reaches(body, square)) then best, bestGap = square, gap end
        end
    end
    return best
end

----- what can be cooked -----

-- Put together to be cooked, and not cooked yet
function C.unfinished(item)
    return item:isCookable() and item:haveExtraItems() and not item:isCooked() and not item:isBurnt() and item:getMinutesToCook() > C.DISH_MINUTES
end

local function fresh(item)
    return instanceof(item, "Food") and not item:isRotten() and not item:isBurnt() and not item:isFrozen()
end

-- Can go on the fire as it is, and has to. (What turns into another thing there, like dough, it does not know.)
local function isRaw(item)
    return fresh(item) and item:isCookable() and not item:isCooked() and not item:getReplaceOnCooked()
        and (item:isbDangerousUncooked() or C.unfinished(item)) and -item:getHungChange() >= C.CRUMB
end

-- The game's recipes for a pot of water and whatever there is; the quickest first
local function soups()
    if C.soups then return C.soups end
    local all = {}
    each(RecipeManager.getAllEvolvedRecipes(), function(recipe)
        if not recipe:isCookable() or recipe:isHidden() or recipe:getMinimumWater() <= 0 then return end
        local pot, made = instanceItem(recipe:getBaseItem()), instanceItem(recipe:getFullResultItem())
        local fluid = pot and pot:getFluidContainer()
        if fluid and fluid:getCapacity() >= C.KETTLE and fluid:getCapacity() <= C.VESSEL[2] and made and instanceof(made, "Food") then
            table.insert(all, { recipe = recipe, pot = recipe:getBaseItem(), minutes = made:getMinutesToCook() })
        end
    end)
    table.sort(all, function(a, b) return a.minutes < b.minutes end)
    C.soups = all
    K.log(string.format("know %d ways to make a soup", #all))
    return all
end

local function isKettle(item)
    for _, way in ipairs(soups()) do
        if way.pot == item:getFullType() then return true end
    end
    return false
end

-- Something to hit with as well, but meant for water and soup
function C.isVessel(item)
    return instanceof(item, "HandWeapon") and (vessel(item) ~= nil or isKettle(item))
end

local function goesInto(way, item)
    return fresh(item) and not item:isSpice() and -item:getHungChange() >= C.CRUMB and way.recipe:getItemRecipe(item) ~= nil
        and way.recipe:needToBeCooked(item)
end

-- Not to be eaten as it is, but it can be made into something: "fire" or "pot"
local function cookable(item)
    if not instanceof(item, "Food") or L.edible(item) then return nil end
    if isRaw(item) then return not item:hasTag(ItemTag.VERMIN) and "fire" or nil end
    for _, way in ipairs(soups()) do
        if goesInto(way, item) then return "pot" end
    end
    return nil
end

-- What goes into the pot next: what is not in it yet, before that what cannot be eaten otherwise, the most of it first
local function nextPart(npc, now, way, pot)
    local inside = {}
    if pot:haveExtraItems() then
        each(pot:getExtraItems(), function(name) inside[name] = (inside[name] or 0) + 1 end)
    end
    local best, bestCost
    N.carried(npc.body, function(item)
        if item == pot or N.failed(npc, item, now) or not goesInto(way, item) then return end
        local cost = (inside[item:getFullType()] or 0) * 10 + (L.edible(item) and not item:hasTag(ItemTag.DRIED_FOOD) and 5 or 0) + item:getHungChange()
        if not best or cost < bestCost then best, bestCost = item, cost end
    end)
    return best
end

----- what it has -----

-- Adds up for L.stock what this file knows about. The rest is counted there
function C.count(body, item, s)
    if item:hasTag(ItemTag.CAN_OPENER) then s.opener = true end
    if isStarter(item) then s.starter = item end
    if item:hasTag(ItemTag.PURIFY_WATER) then s.tablets = item end
    if isTinder(item) then
        s.tinder = s.tinder + 1
        if not s.kindling or ISCampingMenu.getFuelDurationForItem(item) > ISCampingMenu.getFuelDurationForItem(s.kindling) then s.kindling = item end
    end
    local fluid = vessel(item)
    if fluid then
        s.hold = s.hold + fluid:getCapacity()
        if item:hasTag(ItemTag.COOKABLE) and fluid:getCapacity() >= C.WORTH then s.pot = item end
        if dirty(fluid) then s.dirty = s.dirty + fluid:getAmount() end
    end
    if isKettle(item) then s.kettle = item end
    if isFuel(item) or isTinder(item) then s.burn = s.burn + minutesOf(item) * ISCampingMenu.getFuelItemUses(item) end
    local list = shut(item)
    if not list and cookable(item) then s.raw = s.raw - item:getHungChange() end
    if not list or list[1].risky then return end
    local way = wayFor(body, list)
    if not way then
        s.shut = s.shut + (list[1].food or 0)
    else
        s.cans = s.cans + 1
        s.food, s.water = s.food + (way.food or 0), s.water + (way.water or 0)
    end
end

function C.nothing()
    return { shut = 0, cans = 0, tinder = 0, hold = 0, dirty = 0, raw = 0, burn = 0 }
end

-- As judge in KinWastes/Loot. false: not a matter of this file
function C.judge(body, item, s)
    if not s.opener and item:hasTag(ItemTag.CAN_OPENER) and not item:isBroken() then
        return "tool", s.shut > 0 and 75 or 45, s.shut > 0 and "to open my cans with" or "to open cans with"
    end
    local list = shut(item)
    if list then
        local way = wayFor(body, list)
        local first = way or list[1]
        if first.risky then
            if s.food + s.shut >= 0.5 then return nil, 0, "a dented can, who knows what is in it" end
            return "food", 5, "a dented can, better than nothing"
        elseif first.water then
            if s.water >= L.limit(s, "water") then return nil, 0, "water enough" end
            return "water", 38 + first.water, string.format("%.1f l to drink, shut", first.water)
        elseif way then
            if s.food >= L.limit(s, "food") then return nil, 0, "food enough" end
            return "food", 19 + math.min(14, way.food / math.max(0.05, item:getActualWeight())),
                string.format("shut, but I can open it, food for %.0f%%, I have %.0f%%", way.food * 100, s.food * 100)
        end
        if s.food + s.shut >= L.limit(s, "food") then return nil, 0, "cans enough, and nothing to open them with" end
        return "food", 10, "shut, I shall find something to open it with"
    end
    local use = cookable(item)
    if use and (use == "pot" or s.starter) then
        -- Without a pot one bag of beans is enough
        if s.food + s.shut + s.raw >= (use == "pot" and not s.kettle and L.WANT.food or L.limit(s, "food")) then
            return nil, 0, "food enough, and this has to be cooked"
        end
        return "food", 9 + math.min(5, -item:getHungChange() / math.max(0.05, item:getActualWeight())),
            string.format("food for %.0f%%, when it is cooked", -item:getHungChange() * 100)
    end
    if not s.starter and isStarter(item) then return "tool", 35, "to light a fire with" end
    if not s.tablets and item:hasTag(ItemTag.PURIFY_WATER) then return "tool", 42, "to make dirty water clean" end
    local fluid = vessel(item)
    if fluid and fluid:getCapacity() >= C.WORTH and (fluid:isEmpty() or dirty(fluid)) and not s.laden then
        if not s.pot and item:hasTag(ItemTag.COOKABLE) then return "vessel", 25, "to boil water in" end
        if s.raw > 0 and not s.kettle and isKettle(item) then return "vessel", 26, "to cook soup in" end
        if s.hold < L.limit(s, "water") then return "vessel", 22, string.format("to keep water in, I have room for %.1f l", s.hold) end
        return nil, 0, "room enough for water"
    end
    if s.starter and s.tinder < C.TINDER and not s.laden and isTinder(item) then return "tinder", 8, "to light a fire with" end
    if s.starter and (s.raw > 0 or s.dirty > 0) and s.burn < C.BURN and not s.laden and isFuel(item) then
        return "tinder", 7, string.format("to keep a fire going, I have enough for %.0f minutes", s.burn)
    end
    return false
end

-- For the debug window: what this file sees in the bag
function C.describe(npc)
    local s = L.stock(npc.body)
    local out = {}
    local function add(line) table.insert(out, line) end
    add(string.format("%d cans I can open", s.cans))
    if s.shut > 0 then add(string.format("cans for %.0f%% and nothing to open them with", s.shut * 100)) end
    if s.opener then add("an opener") end
    if s.dirty > 0 then add(string.format("dirty water %.1f l", s.dirty)) end
    add(string.format("room for %.1f l", s.hold))
    if s.pot then add("a pot") end
    if s.tablets then add("tablets") end
    if s.raw > 0 then add(string.format("to be cooked: food for %.0f%%", s.raw * 100)) end
    if s.starter then add(string.format("a light and %d things that burn, for %.0f minutes in all", s.tinder, s.burn)) end
    if npc.pot and instanceof(npc.pot.item, "Food") then
        add(string.format("%s on the fire at %d,%d, %.0f of %.0f minutes", npc.pot.item:getFullType(), npc.pot.square:getX(), npc.pot.square:getY(),
            npc.pot.item:getCookingTime(), npc.pot.item:getMinutesToCook()))
    elseif npc.pot then
        local fluid = npc.pot.item:getFluidContainer()
        add(string.format("%s %s at %d,%d with %.1f of %.1f l", npc.pot.item:getFullType(), npc.pot.kind == "rain" and "in the rain" or "on the fire",
            npc.pot.square:getX(), npc.pot.square:getY(), fluid:getAmount(), fluid:getCapacity()))
    end
    return table.concat(out, ", ")
end

-- Somebody of ours has left it there on purpose
function C.isPot(item)
    for _, npc in ipairs(K.npcs) do
        if npc.pot and npc.pot.item == item then return true end
    end
    return false
end

----- plans, for KinWastes/Needs -----

-- Something shut, for hunger ("food") or thirst ("water"). nil, and what is missing
function C.planOpen(npc, now, kind, level)
    local body, best, missing = npc.body, nil, nil
    -- The same light a player needs; the game asks only the player at the screen for it
    local hand = body:getPrimaryHandItem()
    local dark = body:getCurrentSquare():getLightLevel(0) < C.DARK and not (hand and hand:isEmittingLight())
    local surface
    N.carried(body, function(item)
        local list = not N.failed(npc, item, now) and shut(item)
        for _, way in ipairs(list or {}) do
            if way[kind] and not (way.risky and level < C.RISKY_AT) then
                local tool, able = toolFor(body, way)
                if way.table and able and surface == nil then
                    surface = N.search(npc, now, N.HOUSE_TILES, function(object) return object:isGenericCraftingSurface() and 0 or nil end) or false
                end
                if not able then missing = missing or "nothing to open my " .. item:getFullType() .. " with"
                elseif dark and not way.dark then missing = "too dark to open my " .. item:getFullType() .. " with a knife"
                elseif way.table and not surface then missing = "no table to open my " .. item:getFullType() .. " on with a knife"
                else
                    local cost = (way.risky and 100 or 0) + (way.table and 10 or 0) + (way.tools and 1 or 0)
                    if not best or cost < best.cost then best = { item = item, tool = tool, way = way, cost = cost } end
                end
            end
        end
    end)
    if not best then return nil, missing end
    return { kind = "open", item = best.item, tool = best.tool, recipe = best.way.recipe, place = best.way.table and surface:getSquare() or nil,
        state = "opening", why = string.format("my %s, %s%s%s", best.item:getFullType(), best.tool and "with " .. best.tool:getFullType() or "by hand",
        best.way.table and ", at a table, mind the fingers" or "", best.way.risky and ", dented or not" or "") }
end

-- No clean water at hand: make some. Also before it is thirsty, for the stock
function C.planWater(npc, now, thirst, level)
    if level < C.DIRTY_AT and N.failed(npc, "water", now) then return nil end
    local body = npc.body
    local s = L.stock(body)
    local dirtyOne, dirtyPot, empty, emptyPot, catcher
    N.carried(body, function(item)
        local fluid = not N.failed(npc, item, now) and vessel(item)
        if not fluid then return end
        local pot, more = item:hasTag(ItemTag.COOKABLE), fluid:getCapacity()
        if dirty(fluid) and fluid:getAmount() >= C.SCOOP then
            dirtyOne = dirtyOne or item
            if pot then dirtyPot = dirtyPot or item end
        elseif fluid:isEmpty() or dirty(fluid) then
            if not empty or more > empty:getFluidContainer():getCapacity() then empty = item end
            if pot and (not emptyPot or more > emptyPot:getFluidContainer():getCapacity()) then emptyPot = item end
            if fluid:getRainCatcher() > 0 and (not catcher or more * fluid:getRainCatcher()
                    > catcher:getFluidContainer():getCapacity() * catcher:getFluidContainer():getRainCatcher()) then catcher = item end
        end
    end)
    if dirtyOne and s.tablets and not N.failed(npc, s.tablets, now) then
        return { kind = "purify", item = dirtyOne, tool = s.tablets, state = "making water clean",
            why = string.format("a tablet for the %.1f l in my %s", dirtyOne:getFluidContainer():getAmount(), dirtyOne:getFullType()) }
    end
    -- One pot at a time
    local fire, how
    if (dirtyPot or emptyPot) and not npc.pot and not N.failed(npc, "boil", now) then
        fire, how = findFire(npc, now, s.starter, s.kindling, C.WARM_MINUTES, s.burn)
    end
    if dirtyPot and fire then
        return { kind = "boil", item = dirtyPot, fire = fire, how = how, place = fire:getSquare(), state = "boiling water",
            why = string.format("%.1f l of dirty water in my %s, fire: %s", dirtyPot:getFluidContainer():getAmount(), dirtyPot:getFullType(), how) }
    end
    local into = s.tablets and empty or fire and emptyPot
    local source
    if (into and not dirtyOne) or (level >= C.DIRTY_AT and not dirtyOne) then source = findDirty(npc, now) end
    if into and source and not dirtyOne then
        return { kind = "fill", item = into, tap = source, place = source:getSquare(), state = "filling a bottle",
            why = "dirty water for my " .. into:getFullType() .. ", I can make it clean" }
    end
    -- Better sick than dead
    if level >= C.DIRTY_AT then
        if dirtyOne then
            local share = N.shareOf(dirtyOne:getFluidContainer():getAmount(), thirst * N.THIRST_LITRES)
            return { kind = "drink", item = dirtyOne, share = share, stat = "thirst", state = "drinking",
                why = string.format("thirst %.2f, the water in my %s is dirty, but I have no other", thirst, dirtyOne:getFullType()) }
        elseif source then
            return { kind = "drink", tap = source, place = source:getSquare(), stat = "thirst", state = "drinking",
                why = string.format("thirst %.2f, this water is dirty, but there is no other", thirst) }
        end
    end
    if catcher and not npc.pot and s.dirty < C.SCOOP and raining() and not N.failed(npc, "rain", now) then
        local square = findSky(npc)
        if square then
            local here = body:getCurrentSquare()
            return { kind = "rain", item = catcher, place = square, home = here:getRoom() and not npc.order.strict and here or nil, state = "putting out a pot",
                why = "it rains, my " .. catcher:getFullType() .. " can catch some" }
        end
        N.setFailed(npc, "rain", now)
    end
    N.setFailed(npc, "water", now)
    return nil
end

-- Nothing it could eat at once: cook something. nil, and what is missing. One thing after the other, each from what there is:
-- water into the pot, everything into the water, the pot on the fire
function C.planCook(npc, now, level)
    if npc.pot then return nil end
    if N.failed(npc, "cook", now) then return nil, npc.cookTold end
    local body = npc.body
    local dish, meat, way, pot, wet
    N.carried(body, function(item)
        if N.failed(npc, item, now) then return end
        if isRaw(item) then
            if C.unfinished(item) then dish = item
            elseif (level >= C.RISKY_AT or not item:hasTag(ItemTag.VERMIN)) and (not meat or item:getHungChange() < meat:getHungChange()) then meat = item end
        elseif vessel(item) then
            for _, soup in ipairs(soups()) do
                if soup.pot == item:getFullType() and not wet and nextPart(npc, now, soup, item) then
                    way, pot, wet = soup, item, soup.recipe:hasMinimumWater(item)
                    break
                end
            end
        end
    end)
    local s = L.stock(body)
    local function no(why)
        N.setFailed(npc, "cook", now)
        npc.cookTold = why
        return nil, why
    end
    if not dish and not meat and not pot then
        if s.raw > 0 then return no("no pot to cook in") end
        return nil
    end
    local function fireFor(minutes) return findFire(npc, now, s.starter, s.kindling, minutes, s.burn) end
    local fire, how, why
    if pot and not dish then
        fire, how, why = fireFor(way.minutes / C.PACE + C.WARM_MINUTES)
        if fire and wet then
            return { kind = "stir", item = pot, way = way, added = 0, state = "cooking", why = "a soup in my " .. pot:getFullType() .. " of what I have" }
        elseif fire then
            local source = N.findTap(npc, now) or findDirty(npc, now)
            if source then
                return { kind = "fill", item = pot, tap = source, place = source:getSquare(), state = "filling a bottle",
                    why = "water for a soup into my " .. pot:getFullType() }
            end
            why = "no water for a soup"
        end
    end
    local item = dish or meat
    if not item then return no(why) end
    fire, how, why = fireFor(minutesLeft(item))
    if not fire then return no(why) end
    return { kind = "boil", item = item, fire = fire, how = how, place = fire:getSquare(), state = "cooking",
        why = string.format("my %s, about %.0f minutes, fire: %s", item:getFullType(), minutesLeft(item), how) }
end

-- The pot it has left somewhere: is it time to see to it?
function C.planPot(npc, now, level)
    local pot, body = npc.pot, npc.body
    if not pot then return nil end
    local fluid, why = pot.item:getFluidContainer(), nil
    local function lost(line)
        K.log("my " .. pot.item:getFullType() .. ": " .. line, npc)
        npc.pot = nil
        return nil
    end
    if getCell():getGridSquare(pot.square:getX(), pot.square:getY(), pot.square:getZ()) ~= pot.square
            or L.tiles(body, pot.square) > C.POT_TILES then return lost("too far away now, leaving it") end
    if pot.kind == "rain" then
        if not pot.item:getWorldItem() or pot.item:getWorldItem():getSquare() ~= pot.square then return lost("somebody has taken it") end
        local since = hours() - pot.since
        if fluid:getAmount() >= C.FULL * fluid:getCapacity() then why = "it is full"
        elseif fluid:getAmount() >= C.SCOOP and level >= 2 then why = "I cannot wait any longer"
        elseif not raining() and (fluid:getAmount() >= 0.05 or since > C.DRY_HOURS) then why = "the rain is over"
        elseif since > C.RAIN_HOURS then why = "it has been out long enough" end
    else
        if not pot.fire:getContainer():contains(pot.item) then return lost("it is not on the fire any more") end
        why = "it is still on the fire"
    end
    if not why or N.failed(npc, "pot", now) or L.feared(npc, pot.square) then return nil end
    if pot.kind == "rain" then
        return { kind = "collect", item = pot.item, place = pot.square, state = "fetching the pot",
            why = string.format("%s, %.1f of %.1f l", why, fluid:getAmount(), fluid:getCapacity()) }
    end
    return { kind = "boil", item = pot.item, fire = pot.fire, how = pot.how, place = pot.square, turned = pot.turned, putAt = pot.since,
        state = instanceof(pot.item, "Food") and "cooking" or "boiling water", why = why }
end

----- the hands -----

-- The player's way (ISInventoryPaneContextMenu.OnNewCraft); everything for it is in the pockets
local function craft(body, recipe, item)
    local logic, places = HandcraftLogic.new(body, nil, nil), ArrayList.new()
    places:add(body:getInventory())
    logic:setIsoObject(logic:findCraftSurface(body, 2))
    logic:setContainers(places)
    logic:setRecipeFromContextClick(recipe, item)
    if not logic:canPerformCurrentRecipe() then return nil end
    return ISHandcraftAction.FromLogic(logic)
end
C.craft = craft

-- Opening and tablets: the thing, the tool, a table if need be, and the recipe
local function make(npc, now, act)
    local body, job = npc.body, npc.need
    local fluid = job.item:getFluidContainer()
    if job.step == "craft" then
        local done
        local dirty = job.kind == "purify" and fluid:getSpecificFluidAmount(Fluid.TaintedWater) or 0
        -- One tablet is for a litre (RecipeCodeOnCreate.purifyWater): the next one for the rest
        if job.kind == "purify" then done = dirty < job.dirty
        else done = not body:getInventory():contains(job.item) or (fluid and fluid:canPlayerEmpty()) end
        if not done then return N.giveUp(npc, now, job.item, "it is as it was before") end
        K.log(string.format("%s %s%s in %.1f s%s", job.kind == "purify" and "made clean the water in" or "opened", job.item:getFullType(),
            job.tool and " with " .. job.tool:getFullType() or "", (now - job.since) / 1000,
            dirty > 0 and string.format(", %.1f l of it are still dirty", dirty) or ""), npc)
        N.drop(npc)
        npc.needAt = nil        -- and now eat it
        return false
    end
    for _, item in ipairs({ job.item, job.tool }) do
        local way = N.fetch(npc, now, act, item)
        if way == false then return N.giveUp(npc, now, job.item, "I cannot get " .. item:getFullType() .. " out of the bag") end
        if way then return true end
    end
    if job.place then
        local way = N.approach(npc, now, act, job.place)
        if way == false then return N.giveUp(npc, now, job.item, "I cannot get to the table") end
        if way then return true end
    end
    local action = craft(body, job.recipe or getScriptManager():getCraftRecipe("PurifyWater"), job.item)
    if not action then return N.giveUp(npc, now, job.item, "the game says it cannot be done like this") end
    if job.kind == "purify" then job.dirty = fluid:getSpecificFluidAmount(Fluid.TaintedWater) end
    return N.begin(npc, act, "craft", action, now)
end

-- One thing after the other into the water
local function stir(npc, now, act)
    local body, job = npc.body, npc.need
    if job.step == "add" then
        -- With the first thing in it the pot is another item
        local made = job.action.baseItem
        local parts = made and body:getInventory():contains(made) and made:haveExtraItems() and made:getExtraItems():size() or 0
        if parts <= job.added then return N.giveUp(npc, now, job.part, "it does not go into the pot") end
        job.item, job.added = made, parts
    end
    local part = job.added < job.way.recipe:getMaxItems() and nextPart(npc, now, job.way, job.item) or nil
    if not part then
        if job.added == 0 then return N.giveUp(npc, now, "cook", "nothing to put into the pot") end
        K.log(string.format("made %s of %d things, food for %.0f%%", job.item:getFullType(), job.added, -job.item:getHungChange() * 100), npc)
        N.drop(npc)
        npc.needAt = nil        -- and now on the fire with it
        return false
    end
    for _, item in ipairs({ job.item, part }) do
        local way = N.fetch(npc, now, act, item)
        if way == false then return N.giveUp(npc, now, item, "I cannot get " .. item:getFullType() .. " out of the bag") end
        if way then return true end
    end
    job.part = part
    return N.begin(npc, act, "add", ISAddItemInRecipe:new(body, job.way.recipe, job.item, part), now)
end

-- Wood or paper for the fire, if what is in it does not last. What it lights the fire with it keeps
local function nextLog(npc, now, job)
    if not takesFuel(job.fire) or (job.feeds or 0) >= C.FEEDS then return nil end
    if burning(job.fire) and not instanceof(job.item, "Food") then return nil end
    local lacking = minutesLeft(job.item) - job.fire:getFuelAmount()
    if lacking <= 0 then return nil end
    local kindling = not burning(job.fire) and L.stock(npc.body).kindling or nil
    if kindling then lacking = lacking - minutesOf(kindling) end
    if lacking <= 0 then return nil end
    -- The smallest that is enough, else the largest
    local best, much
    N.carried(npc.body, function(item)
        if item == kindling or item == job.item or N.failed(npc, item, now) or not (isFuel(item) or isTinder(item)) then return end
        local minutes = minutesOf(item)
        if job.fire:getFuelAmount() + minutes > getCampingFuelMax() then return end
        local better = not best or (much < lacking and minutes > much) or (minutes >= lacking and minutes < much)
        if better then best, much = item, minutes end
    end)
    return best, much
end

-- On the fire, waiting, and off again: a pot of dirty water, or something to eat
local function boil(npc, now, act)
    local body, job = npc.body, npc.need
    local pockets, box, fluid = body:getInventory(), job.fire:getContainer(), job.item:getFluidContainer()
    local food = instanceof(job.item, "Food")
    local ready, thing = false, food and "cook" or "boil"
    if food then ready = job.item:isCooked() else ready = not fluid:isTainted() end
    local function much()
        if food then return string.format("food for %.0f%%, %s", -job.item:getHungChange() * 100, job.item:isBurnt() and "burnt" or ready and "cooked" or "still raw") end
        return string.format("%.1f l, %s", fluid:getAmount(), ready and "clean" or "still dirty")
    end
    if food and job.item:isBurnt() then job.quit = job.quit or "it is burnt" end
    local left = food and job.item:isBurnt()
    local on = box:contains(job.item) and not left
    if on and not npc.pot then
        npc.pot = { kind = "boil", item = job.item, fire = job.fire, how = job.how, square = job.place, since = hours(), turned = job.turned }
        job.putAt = hours()
        K.log(string.format("my %s is on the fire, %s", job.item:getFullType(), much()), npc)
    elseif not on and npc.pot then
        npc.pot = nil
        K.log(string.format("%s my %s %s the fire: %s", left and "leaving" or "took", job.item:getFullType(), left and "on" or "off", much()), npc)
    end
    if not on then
        if (ready or job.quit) and not (job.turned and job.how == "switch" and burning(job.fire)) then
            if job.quit then return N.giveUp(npc, now, thing, job.quit) end
            K.log(string.format("%s in %.0f minutes", food and "cooked " .. job.item:getFullType() or "boiled the water", (hours() - job.putAt) * 60), npc)
            npc.cookFirst = nil
            N.drop(npc)
            npc.needAt = nil
            return false
        end
        local way = nil
        if not left then way = N.fetch(npc, now, act, job.item) end
        if way == false then return N.giveUp(npc, now, job.item, "I cannot get it out of the bag") end
        if way then return true end
    end
    if job.step ~= "wait" then
        local way = N.approach(npc, now, act, job.place)
        if way == false then
            N.setFailed(npc, "pot", now)
            return N.giveUp(npc, now, job.fire, "I cannot get to the fire")
        end
        if way then return true end
    end
    if not on and (ready or job.quit) then      -- nobody leaves the stove on
        job.offs = (job.offs or 0) + 1
        if job.offs > C.PUTS then job.turned = nil return true end
        return N.begin(npc, act, "off", instanceof(job.fire, "IsoStove") and ISToggleStoveAction:new(body, job.fire) or ISBBQToggle:new(body, job.fire), now)
    end
    if on and (ready or job.quit) then
        job.takes = (job.takes or 0) + 1
        if job.takes > C.PUTS then
            N.setFailed(npc, "pot", now)
            return N.giveUp(npc, now, thing, "I cannot take it off the fire")
        end
        return N.begin(npc, act, "take", G.Take:new(body, job.item, box, pockets), now)
    end
    local log, minutes = nextLog(npc, now, job)
    if log then
        local way = N.fetch(npc, now, act, log)
        if way then return true end
        if way == nil then
            job.feeds = (job.feeds or 0) + 1
            K.note(npc, string.format("putting %s on the fire, that burns for %.0f minutes; in it %.0f, needed %.0f", log:getFullType(), minutes,
                job.fire:getFuelAmount(), minutesLeft(job.item)))
            return N.begin(npc, act, "feed", ISBBQAddFuel:new(body, job.fire, log, minutes), now)
        end
        N.setFailed(npc, log, now)
    end
    if not burning(job.fire) then
        job.lights = (job.lights or 0) + 1
        local s = L.stock(body)
        if job.lights > C.LIGHTS then job.quit = "the fire does not burn"
        elseif job.how == "switch" then
            job.turned = true
            if npc.pot then npc.pot.turned = true end
            return N.begin(npc, act, "light", instanceof(job.fire, "IsoStove") and ISToggleStoveAction:new(body, job.fire) or ISBBQToggle:new(body, job.fire), now)
        elseif not s.starter or not s.kindling then job.quit = "nothing left to light the fire with"
        else
            for _, item in ipairs({ s.starter, s.kindling }) do
                local way = N.fetch(npc, now, act, item)
                if way == false then job.quit = "I cannot get " .. item:getFullType() .. " out of the bag" end
                if way then return true end
            end
            if not job.quit then
                K.note(npc, string.format("lighting it with %s and %s, that burns for %.0f minutes", s.starter:getFullType(), s.kindling:getFullType(),
                    ISCampingMenu.getFuelDurationForItem(s.kindling)))
                return N.begin(npc, act, "light", ISBBQLightFromLiterature:new(body, s.kindling, s.starter, job.fire), now)
            end
        end
        return true
    end
    if not on then
        job.puts = (job.puts or 0) + 1
        if job.puts > C.PUTS then return N.giveUp(npc, now, thing, "I cannot put it on the fire") end
        return N.begin(npc, act, "put", G.Take:new(body, job.item, pockets, box), now)
    end
    if hours() - job.putAt > C.BOIL_HOURS + (food and job.item:getMinutesToCook() / 60 or 0) then job.quit = food and "it does not get done" or "it does not boil" end
    if job.step ~= "wait" then K.note(npc, "waiting for it to " .. thing) end
    job.step, job.action = "wait", nil
    body:faceThisObject(job.fire)
    return true
end

-- Out with the pot
local function putOut(npc, now, act)
    local body, job = npc.body, npc.need
    if job.step == "putout" then
        if not job.item:getWorldItem() then return N.giveUp(npc, now, "rain", "it is not on the ground") end
        npc.pot = { kind = "rain", item = job.item, square = job.item:getWorldItem():getSquare(), since = hours() }
        K.log(string.format("put my %s out in the rain at %d,%d", job.item:getFullType(), job.place:getX(), job.place:getY()), npc)
        N.drop(npc)
        if job.home then act.goTo(npc, job.home, "back under the roof while it fills") end
        return job.home ~= nil
    end
    local way = N.fetch(npc, now, act, job.item)
    if way == nil then way = N.approach(npc, now, act, job.place) end
    if way == false then return N.giveUp(npc, now, "rain", "I cannot get out there with it") end
    if way then return true end
    return N.begin(npc, act, "putout", ISDropWorldItemAction:new(body, job.item, job.place, 0.5, 0.5, 0, 0, false), now)
end

-- And in again
local function collect(npc, now, act)
    local body, job = npc.body, npc.need
    if job.step == "collect" and body:getInventory():contains(job.item) then
        local fluid = job.item:getFluidContainer()
        K.log(string.format("fetched my %s: %.1f l, %s", job.item:getFullType(), fluid:getAmount(),
            fluid:isEmpty() and "empty" or fluid:isTainted() and "dirty" or "clean"), npc)
        npc.pot = nil
        N.drop(npc)
        npc.needAt = nil
        return false
    end
    local object = job.item:getWorldItem()
    if not object then
        npc.pot = nil
        return N.giveUp(npc, now, "rain", "it is gone")
    end
    job.tries = (job.tries or 0) + (job.step == "collect" and 1 or 0)
    local way = N.approach(npc, now, act, job.place)
    if way then return true end
    if way == false or job.tries >= C.PUTS then return N.giveUp(npc, now, "pot", "I cannot get at it") end
    return N.begin(npc, act, "collect", L.Grab:new(body, object, body:getInventory()), now)
end

C.DOES = { open = make, purify = make, stir = stir, boil = boil, rain = putOut, collect = collect }

----- for the debug window -----

-- Everything needed to try this out: cans, an opener, a pot of dirty water, a light, paper
function C.give(npc)
    if npc.dead then return end
    local pockets = npc.body:getInventory()
    for _, name in ipairs({ "TinnedBeans", "TinnedSoup", "TinOpener", "Pot", "Lighter", "Magazine", "Magazine" }) do
        local item = pockets:AddItem("Base." .. name)
        if name == "Pot" and item then item:getFluidContainer():addFluid("TaintedWater", 1) end
    end
    npc.needFailed = nil
    N.set(npc, { HUNGER = 0.3, THIRST = 0.3 })
    K.log("given by the player: cans, an opener, a pot of dirty water, a light and paper", npc)
end

-- The same for a soup, with a barbecue beside it. It cooks first, whatever else it could eat
function C.giveSoup(npc)
    if npc.dead then return end
    local pockets = npc.body:getInventory()
    for _, name in ipairs({ "Pot", "DriedLentils", "DriedBlackBeans", "Lighter", "Book", "Book", "Book", "Book", "Book", "Magazine" }) do
        local item = pockets:AddItem("Base." .. name)
        if name == "Pot" and item then item:getFluidContainer():addFluid("TaintedWater", item:getFluidContainer():getCapacity()) end
    end
    local x, y, z = math.floor(npc.body:getX()), math.floor(npc.body:getY()), math.floor(npc.body:getZ())
    for _, d in ipairs({ { 2, 0 }, { 0, 2 }, { -2, 0 }, { 0, -2 }, { 2, 2 }, { -2, -2 } }) do
        local square = getCell():getGridSquare(x + d[1], y + d[2], z)
        if square and square:isFree(false) then
            square:AddTileObject(IsoBarbecue.new(getCell(), square, getSprite("appliances_cooking_01_35")))
            break
        end
    end
    npc.needFailed, npc.cookFirst = nil, true
    N.set(npc, { HUNGER = 0.4 })
    K.log("given by the player: a pot of dirty water, lentils, beans, a light, books and a barbecue", npc)
end
