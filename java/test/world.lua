-- A flat fake world for the brain: walking moves one step per tick, a zombie dies after three swings.
now = 1000
gameSpeed = 1
handlers = { OnMainMenuEnter = {}, OnTick = {}, OnGameStart = {}, OnFillWorldObjectContextMenu = {}, OnMouseDown = {}, OnRightMouseDown = {},
    OnKeyPressed = {}, LevelPerk = {}, OnSave = {} }
Events = {}
for name, list in pairs(handlers) do Events[name] = { Add = function(f) table.insert(list, f) end } end
function fire(name, ...) for _, f in ipairs(handlers[name]) do f(...) end end
function require() end
function isClient() return false end
function isServer() return false end
function getTimestampMs() return now end
function getGameSpeed() return gameSpeed end
function setGameSpeed(s) gameSpeed = s end
function getDebug() return true end
function getText(k) return k end
function ZombRand(a, b) return b and a or 0 end
function instanceof(o, class) return o ~= nil and o.class == class end
blocked = false
allowed = nil
squares = {}
function square(x, y, z)
    local key = x .. "," .. y .. "," .. z
    squares[key] = squares[key] or { getX = function() return x end, getY = function() return y end, getZ = function() return z end,
        getWindow = function(s) return s.window end, getWindowTo = function(s, o) return s.window or o.window end, getDoorTo = function(s, o) return s.door or o.door end, getRoom = function(s) return s.room end, getBuilding = function(s) return s.room and s.room.building or s.room end,
        getObjects = function(s) return list(s.things or {}) end, getDeadBodys = function(s) return list(s.corpses or {}) end,
        getWorldObjects = function(s)
            s.floor = s.floor or {}
            local l = list(s.floor)
            l.contains = function(_, o) for _, i in ipairs(s.floor) do if i == o then return true end end return false end
            return l
        end,
        transmitRemoveItemFromSquare = function(s, o) for i = #s.floor, 1, -1 do if s.floor[i] == o then table.remove(s.floor, i) end end end,
        AddWorldInventoryItem = function(s, item) drop(s, item) end,
        canReachTo = function(s, o) return (s.room == nil) == (o.room == nil) end,
        getLightLevel = function() return light or 1 end,
        isFree = function(s) return not s.taken end, getBrokenGlass = function(s) return s.shards and { at = s, getSquare = function() return s end } or nil end, isOutside = function(s) return s.room == nil end }
    return squares[key]
end
loadedTiles = 104
function getCell() return { getGridSquare = function(_, x, y, z) if unloaded and unloaded(x, y) then return nil end return square(x, y, z) end,
    getChunkMap = function() return { getWidthInTiles = function() return loadedTiles end } end } end
-- files, the clock, the interface: just enough to run
files = {}
local function out(name)
    return { write = function(_, t) files[name] = (files[name] or "") .. t end, close = function() end }
end
function getModStorage()
    return { writer = function(_, name) files[name] = "" return out(name) end, appender = function(_, name) return out(name) end,
        reader = function(_, name) return files[name] and { readLine = function() return files[name] end, close = function() end } end }
end
hours = 12       -- of the world
function getGameTime() return { getTimeOfDay = function() return hours % 24 end, getWorldAgeHours = function() return hours or 12 end, getDay = function() return today or 8 end, getMonth = function() return 6 end, getYear = function() return 1994 end, getHour = function() return 12 end, getMinutesPerDay = function() return 60 end, getMinutes = function() return 5 end,
    getTrueMultiplier = function() return ({ 1, 5, 20, 40 })[gameSpeed] end } end
modLists = { default = { "ZombieBuddy", "KinOfTheWastes" }, currentGame = { "ZombieBuddy", "KinOfTheWastes" } }
ActiveMods = { getById = function(id)
    return {
        id = id,
        isModActive = function(_, name)
            for _, mod in ipairs(modLists[id]) do if mod == name then return true end end
            return false
        end,
        copyFrom = function(_, other)
            modLists[id] = {}
            for _, mod in ipairs(modLists[other.id]) do table.insert(modLists[id], mod) end
        end,
    }
end }
function getCore() return { getVersion = function() return "test" end, isKey = function(_, name, key) return key == 37 end } end
function getWorld() return { getWorld = function() return "a save" end } end
function getActivatedMods() return { size = function() return 1 end, get = function() return "KinOfTheWastes" end } end
function getTextManager() return { getFontHeight = function() return 14 end, MeasureStringX = function(_, _, t) return #t * 7 end } end
function getMouseXScaled() return 0 end
function getMouseYScaled() return 0 end
function isKeyDown() return false end
highlights = 0
function addAreaHighlightForPlayer() highlights = highlights + 1 end
ISCoordConversion = { ToWorld = function() return mouseX or 0, mouseY or 0 end }
Keyboard = { KEY_K = 37, KEY_LSHIFT = 42 }
UIFont = { Small = 1 }
keyBinding = {}
Element = {}
Element.__index = Element
function Element:derive() local c = {} setmetatable(c, self) c.__index = c self.__index = self return c end
function Element:new(x, y, w, h)
    local o = { x = x, y = y, width = w, height = h, children = {}, visible = true, texts = 0 }
    setmetatable(o, self) self.__index = self return o
end
for _, name in ipairs({ "initialise", "instantiate", "setFont", "prerender", "render", "setStencilRect", "clearStencilRect",
    "addToUIManager", "removeFromUIManager", "ensureVisible", "setItemTextColorRGBA" }) do Element[name] = function() end end
function Element:addChild(c) table.insert(self.children, c) end
function Element:addToUIManager() if #self.children == 0 then self:createChildren() end end
function Element:createChildren() end
function Element:setX(v) self.x = v end
function Element:setY(v) self.y = v end
function Element:setWidth(v) self.width = v end
function Element:setHeight(v) self.height = v end
function Element:setVisible(v) self.visible = v end
function Element:getIsVisible() return self.visible end
function Element:isMouseOver() return false end
function Element:titleBarHeight() return 16 end
function Element:resizeWidgetHeight() return 8 end
function Element:setTitle(t) self.title = t end
function Element:setEnable(v) self.enable = v end
function Element:drawText(t) assert(type(t) == "string") self.texts = self.texts + 1 end
ISCollapsableWindow = Element:derive()
ISScrollingListBox = Element:derive()
function ISScrollingListBox:clear() self.items = {} self.selected = 1 end
function ISScrollingListBox:addItem(t, item) table.insert(self.items, { text = t, item = item }) end
function ISScrollingListBox:setItemTextColorRGBA(i, r, g, b) self.items[i].colour = r + g + b end
function ISScrollingListBox:setOnMouseDownFunction(target, f) self.target, self.f = target, f end
ISButton = Element:derive()
function ISButton:new(x, y, w, h, title, target, f)
    local o = Element.new(self, x, y, w, h) o.title, o.target, o.f = title, target, f return o
end
Perks = {}
for name in ("Fitness Strength Blunt SmallBlunt Axe Spear SmallBlade LongBlade Sneak Lightfoot Nimble Sprinting Maintenance Doctor PlantScavenging Cooking Tailoring Woodwork Aiming Reloading Trapping Tracking Butchering Farming Husbandry Mechanics MetalWelding"):gmatch("%w+") do Perks[name] = name end
PerkFactory = { getPerkName = function(perk) return "the skill " .. perk end }
ZomboidGlobals = { HungerIncrease = 0.0000096, HungerIncreaseWhileAsleep = 0.000001, ThirstIncrease = 0.000008, ThirstSleepingIncrease = 0.000001 }
function getSandboxOptions() return { getStatsDecreaseMultiplier = function() return 1 end } end
function getClimateManager() return { getIsThunderStorming = function() return thunder == true end, getTemperature = function() return hour or degrees or 20 end, getSeason = function() return { getDayMeanTemperature = function() return degrees or 20 end,
    getDawn = function() return dawn or 0 end, getDusk = function() return dusk or 24 end } end,
    getPrecipitationIntensity = function() return rain or 0 end, getPrecipitationIsSnow = function() return snow == true end } end
ItemTag = { RIP_CLOTHING_COTTON = "cotton", SHEET = "sheet", CAN_OPENER = "opener", SHARP_KNIFE = "knife", COOKABLE = "cookable",
    START_FIRE = "fire", PURIFY_WATER = "tablets", REMOVE_GLASS = "glass", DRIED_FOOD = "dried", VERMIN = "vermin", HAMMER = "hammer", SEWING_NEEDLE = "sews", THREAD = "thread" }
WeaponCategory = { AXE = "Axe", SPEAR = "Spear", SMALL_BLADE = "SmallBlade", LONG_BLADE = "LongBlade", BLUNT = "Blunt", SMALL_BLUNT = "SmallBlunt" }
function ofCategory(s, category) return assert(category, "no such category") == (s.skill or "Blunt") end
BodyPartType = { ToString = function(t) return t end, Head = "Head", Torso_Upper = "Torso_Upper", Torso_Lower = "Torso_Lower" }
function list(t) return { t = t, size = function() return #t end, get = function(_, i) return t[i + 1] end } end
itemIds = 0
function newItem(kind, class, power, fabric, covered)
    itemIds = itemIds + 1
    local id = itemIds
    return { class = class, kind = kind, getID = function() return id end, getType = function() return kind end, getFullType = function() return "Base." .. kind end,
        isCanBandage = function() return power ~= nil end, getBandagePower = function() return power or 0 end,
        getFluidContainer = function() return nil end, getActualWeight = function() return 0.1 end, isBroken = function() return false end,
        getContainer = function(s) return s.box end, getUnequippedWeight = function(s) return s:getActualWeight() end, getPlaceOneSound = function() return nil end,
        canBeEquipped = function() return nil end, getEquipSound = function() return nil end,
        haveExtraItems = function() return false end, isInfected = function() return false end, isAlcoholic = function() return false end, isFavorite = function() return false end,
        hasTag = function(s, tag) return assert(tag, "no such tag") == fabric or s.tags ~= nil and s.tags[tag] == true end,
        hasSharpness = function(s) return s.dull ~= nil end, isDull = function(s) return s.dull == true end, getCurrentUses = function(s) return s.uses or 0 end,
        canStoreWater = function() return false end, getScriptItem = function(s) return { isCantEat = function() return s.shut == true end } end,
        getWorldItem = function(s) return s.lies end, isEmittingLight = function() return false end, getNbrOfCoveredParts = function() return covered end,
        isCosmetic = function() return false end, getCoveredParts = function() return list({}) end, getRunSpeedModifier = function() return 1 end,
        getAttachmentsProvided = function(s) return s.gives end, getAttachmentReplacement = function() return nil end,
        getAttachmentType = function(s) return s.hangs end, getAttachSound = function() return nil end,
        setAttachedSlot = function() end, setAttachedSlotType = function(s, v) s.slotType = v end, getAttachedSlotType = function(s) return s.slotType end,
        setAttachedToModel = function(s, v) s.spot = v end, getAttachedToModel = function(s) return s.spot end,
        setWorldItem = function(s, v) s.lies = v end, getHolesNumber = function() return 0 end, getPatchesNumber = function() return 0 end, getDirtiness = function() return 0 end,
        getBloodLevel = function() return 0 end, getBodyLocation = function() return kind == "Trousers_DefaultTEXTURE_TINT" and "base:pants_skinny" or "loc" end }
end
-- Something to wear. parts: numbers of BloodBodyPartType; d: { bite, scratch, warmth, run, blow, discomfort, weight, rain }
WHOLE_ARMS, TORSO, LEGS = { 2, 3, 4, 5, 6, 7, 17 }, { 6, 7, 17 }, { 10, 11, 12, 13, 14 }
function newGarment(kind, place, parts, d, fabric)
    local o, all = newItem(kind, "Clothing", nil, fabric or "Leather", #parts), {}
    for i, n in ipairs(parts) do all[i] = { index = function() return n end } end
    o.garment, o.wet, o.torn, o.left = true, 0, {}, 10
    for name, v in pairs({ getBodyLocation = place, getCoveredParts = list(all), getInsulation = d.warmth or 0, getWaterResistance = d.rain or 0,
        getRunSpeedModifier = d.run or 1, getCombatSpeedModifier = d.blow or 1, getDiscomfortModifier = d.nag or 0, getActualWeight = d.weight or 1,
        getEquippedWeight = 0.3 * (d.weight or 1), getVisionModifier = 1, getHearingModifier = 1, getConditionMax = 10, isCosmetic = d.vain == true }) do
        o[name] = function() return v end
    end
    o.getWetness, o.getCondition = function(s) return s.wet end, function(s) return s.left end
    o.getHolesNumber = function(s) local c = 0 for _ in pairs(s.torn) do c = c + 1 end return c end
    o.getVisual = function(s) return { getHole = function(_, part) return s.torn[part:index()] and 1 or 0 end } end
    o.getDefForPart = function(s, part, bite) return s.torn[part:index()] and 0 or (bite and d.bite or d.scratch) or 0 end
    return o
end
APART = { ["jacket bulky"] = true, ["pad back"] = true, ["overalls pants"] = true, ["overalls sweater"] = true, ["poncho jacket"] = true }
KINDS = { RippedSheets = { nil, 2 }, RippedSheetsDirty = { nil, 0.5 }, Tshirt_DefaultTEXTURE_TINT = { "Clothing", nil, "cotton", 5 },
    Trousers_DefaultTEXTURE_TINT = { "Clothing", nil, "cotton", 6 }, Socks_Ankle = { "Clothing", nil, "socks", 2 },
    Shoes_TrainerTINT = { "Clothing", nil, "Leather", 2 },
    Belt2 = { "Clothing", nil, "belt", 0 } }
ISHotbarAttachDefinition = { replacements = {},
    { type = "Back", name = "Back", animset = "back", attachments = { BigWeapon = "Big Weapon On Back" } },
    { type = "SmallBeltLeft", name = "Belt Left", animset = "belt left", attachments = { Knife = "Belt Left Upside", Hammer = "Belt Left" } } }
function newBelt()
    local b = newItem("Belt2", "Clothing", nil, "belt")
    b.gives = list({ "SmallBeltLeft" })
    return b
end
function drop(at, item)
    at.floor = at.floor or {}
    local o = { class = "IsoWorldInventoryObject", getItem = function() return item end, getSquare = function(s) return s.at end,
        setSquare = function(s, v) s.at = v end, removeFromWorld = function() end, removeFromSquare = function() end, at = at }
    table.insert(at.floor, o)
    return o
end
-- Things to find. The bridge to Java is strict about methods a class does not have, so is this.
function newThing(kind, class, more)
    local o = newItem(kind, class)
    for k, v in pairs(more) do o[k] = type(v) == "function" and v or function() return v end end
    return o
end
function newWeapon(kind, damage, more)
    local o = newThing(kind, "HandWeapon", { isRanged = false, isUseSelf = false, isInstantExplosion = true, getCondition = 10,
        getConditionMax = 10, getMinDamage = damage, getMaxDamage = damage, getCriticalChance = 0, getBaseSpeed = 1,
        getMinRange = 0.61, getMaxRange = 1.4, isTwoHandWeapon = true, getActualWeight = 2 })
    o.isOfWeaponCategory = ofCategory
    for k, v in pairs(more or {}) do o[k] = function() return v end end
    return o
end
function newFood(kind, still, more)
    local o = newThing(kind, "Food", { getHungChange = -still, isRotten = false, isbDangerousUncooked = false,
        isSpice = false, getActualWeight = 0.2, getOffAgeMax = 1000000000, isFrozen = false, isCookable = false, getReduceInfectionPower = 0,
        getReplaceOnCooked = function() return nil end, getMinutesToCook = 20 })
    o.time = 0
    o.getCookingTime = function(s) return s.time end
    o.isCooked = function(s) return s.done == true end
    o.isBurnt = function(s) return s.black == true end
    o.haveExtraItems = function(s) return s.parts ~= nil end
    o.getExtraItems = function(s) return list(s.parts) end
    for k, v in pairs(more or {}) do o[k] = function() return v end end
    return o
end
-- Beans, noodles: as they come out of the cupboard
function newDry(kind, shut)
    local o = newFood(kind, 0.6, { getActualWeight = 2 })
    o.shut, o.tags = shut, { dried = true }
    return o
end
function newMeat(kind, still, more)
    local o = newFood(kind, still, { isbDangerousUncooked = true, isCookable = true, getOffAgeMax = 4 })
    for k, v in pairs(more or {}) do o[k] = v end
    return o
end
-- The game's soups: a pot nine tenths full, ten of a hundred of each thing, six things
local function newSoup(result, minutes, pot, water, hidden)
    local r = { goes = { DriedLentils = 0.1, DriedBlackBeans = 0.1, Pasta = 0.1, FishFillet = 0.15 }, isCookable = function() return true end, isHidden = function() return hidden == true end,
        getMinimumWater = function() return water end, getBaseItem = function() return "Base." .. pot end, getFullResultItem = function() return "Base." .. result end,
        needToBeCooked = function() return true end, getMaxItems = function() return 6 end }
    r.getItemRecipe = function(s, item) return s.goes[item.kind] end
    r.hasMinimumWater = function(_, item)
        local f = item:getFluidContainer()
        return f:getAmount() >= water * f:getCapacity()
    end
    r.make = function()
        local o = newFood(result, 0, { getMinutesToCook = minutes, isCookable = true, getOffAgeMax = 5, getActualWeight = 3 })
        return o
    end
    return r
end
SOUPS = { newSoup("PotOfStew", 70, "Pot", 0.9), newSoup("PotOfSoup", 50, "Pot", 0.9), newSoup("Tea", 10, "Mug", 0.9), newSoup("Pie", 40, "Pot", 0), newSoup("Secret", 5, "Pot", 0.9, true) }
RecipeManager = { getAllEvolvedRecipes = function() return list(SOUPS) end }
ISAddItemInRecipe = { new = function(_, c, recipe, pot, item)
    local a = { character = c, ticks = 20, baseItem = pot }
    a.perform = function()
        assert(c.inventory:contains(pot) and c.inventory:contains(item), "cooks out of the bag")
        if clumsy then return end
        local share, made = assert(recipe.goes[item.kind], "that does not go in"), pot
        if not pot.parts then
            assert(recipe:hasMinimumWater(pot), "a soup without water")
            made = recipe.make()
            made.parts, made.vessel = {}, pot
            c.inventory:Remove(pot)
            c.inventory:put(made)
        end
        assert(#made.parts < 6, "too much in it")
        local before, left = made:getHungChange(), item:getHungChange() + share
        table.insert(made.parts, item:getFullType())
        made.getHungChange = function() return before - share end
        item.getHungChange = function() return left end
        if left > -0.02 then c.inventory:Remove(item) end
        a.baseItem = made
    end
    return a
end }
Fluid = { TaintedWater = "TaintedWater", Water = "Water" }
FluidCategory = { Water = "water", Beverage = "beverage", Alcoholic = "alcohol" }
function newDrink(kind, litres, what, poison)
    local fluid = { isEmpty = function() return litres == 0 end, getAmount = function() return litres end,
        getCapacity = function() return 1 end, canPlayerEmpty = function() return true end, set = function(_, v) litres = v end,
        getSpecificFluidAmount = function(s, f) assert(f == "TaintedWater") return s.foul and (s.dregs or litres) or 0 end,
        isPoisonous = function(s) return poison == true or s.foul == true end, isTainted = function(s) return s.foul == true end,
        getRainCatcher = function() return 0 end, getProperties = function() return { getAlcohol = function() return what == "alcohol" and litres * 0.7 or 0 end } end,
        getPrimaryFluid = function() return { isCategory = function(_, c) return c == what end } end }
    return newThing(kind, "InventoryItem", { getFluidContainer = function() return fluid end, getActualWeight = litres,
        canStoreWater = true })
end
function newBag(kind)
    local inside = newInventory()
    inside.getCapacity = function() return 15 end
    inside.bag = true
    return newThing(kind, "InventoryContainer", { getInventory = function() return inside end, canBeEquipped = "back", getWeightReduction = 60 })
end
-- What is inside is not there before somebody looks
function newContainer(at, kind, things, corpse)
    local c = newInventory()
    local parent = { class = corpse and "IsoDeadBody" or "IsoObject", hasWater = function() return false end, getSprite = function() return nil end, getContainerCount = function() return 1 end,
        isGenericCraftingSurface = function() return false end, isFireInteractionObject = function() return false end,
        getContainerByIndex = function() return c end, getContainer = function() return c end, isAnimal = function() return false end }
    parent.getSquare = function() return at end
    parent.getX, parent.getY = function() return at:getX() + 0.5 end, function() return at:getY() + 0.5 end
    parent.getObjectIndex = function() for i, o in ipairs(at.things) do if o == parent then return i end end return -1 end
    c.secret, c.getParent, c.getType = things, function() return parent end, function() return kind end
    c.isExplored = function(s) return s.explored == true end
    c.setExplored = function(s, v) s.explored = v end
    c.isLockedToCharacter = function(s) return s.locked == true end
    c.getContainerPosition = function() return "High" end
    local where = corpse and "corpses" or "things"
    at[where] = at[where] or {}
    table.insert(at[where], parent)
    return c
end
ItemPicker = { fillContainer = function(c, who)
    assert(who.class == "IsoPlayer" and not c.explored, "filled twice")
    fills = (fills or 0) + 1
    for _, item in ipairs(c.secret) do c:put(item) end
end }
ItemBodyLocation = { BACK = "back", SHOES = "shoes", PANTS = "pants", TSHIRT = "tshirt", SHIRT = "shirt", DRESS = "dress", JACKET = "jacket" }
WearClothingAnimations = { jacket = "Jacket" }
CharacterTrait = { DEXTROUS = "dextrous", ALL_THUMBS = "thumbs", FAST_HEALER = "fast", SLOW_HEALER = "slow", FAST_LEARNER = "clever", NEEDS_LESS_SLEEP = "awake" }
ImmutableColor = { new = function(r, g, b, a)
    for _, v in ipairs({ r, g, b, a }) do assert(v >= 0 and v <= 1, "no colour: " .. v) end
    return { r = r, g = g, b = b }
end }
RECIPES = { RipClothing = 40, RipSheets = 40, MakeSheetSlingBag = 50 }
-- Cans and what opens them, as the game's recipes have it
KITCHEN = {}
local function newRecipe(name, more)
    local function kinds(names)
        local out = {}
        for _, n in ipairs(names) do table.insert(out, { getFullName = function() return "Base." .. n end }) end
        return list(out)
    end
    local inputs, outputs = {}, {}
    if more.tool then table.insert(inputs, { isKeep = function() return true end, getPossibleInputItems = function() return kinds(more.tool) end }) end
    local things = {}
    for _, pair in ipairs(more.things) do table.insert(things, pair[1]) end
    table.insert(inputs, { isKeep = function() return more.keeps == true end, getPossibleInputItems = function() return kinds(things) end })
    if more.things[1][2] then
        table.insert(outputs, { getIntAmount = function() return more.count or 1 end, getPossibleResultItems = function() return kinds({ more.things[1][2] }) end,
            getOutputMapper = function()
                if more.count then return nil end
                return { isEmpty = function() return false end, getResultItems = function()
                    local out = {}
                    for _, pair in ipairs(more.things) do table.insert(out, pair[2]) end
                    return kinds(out)
                end, getPatternForResult = function(_, result)
                    for _, pair in ipairs(more.things) do if "Base." .. pair[2] == result:getFullName() then return kinds({ pair[1] }) end end
                end }
            end })
    end
    local r = { more = more, getName = function() return name end, getCategory = function() return more.category or "Cooking" end,
        getInputs = function() return list(inputs) end, getOutputs = function() return list(outputs) end,
        isAnySurfaceCraft = function() return more.table == true end, canBeDoneInDark = function() return not more.table and not more.light end }
    table.insert(KITCHEN, r)
    return r
end
local TINS = { { "TinnedBeans", "OpenBeans" }, { "TinnedSoup", "TinnedSoupOpen" }, { "ModdedStew", "ModdedStewOpen" } }
newRecipe("OpenCannedFoodWithKnifeOrSharpStoneFlake", { tool = { "KitchenKnife" }, table = true, things = TINS })
newRecipe("OpenCannedFood", { tool = { "TinOpener" }, things = TINS })
newRecipe("OpenCannedFood2", { things = { { "CannedSardines", "CannedSardinesOpen" } } })
newRecipe("OpenDentedUnlabeledCan", { tool = { "TinOpener" }, things = { { "DentedCan" } }, creates = "MysteryFood" })
newRecipe("OpenWaterRationCan", { tool = { "TinOpener" }, things = { { "WaterRationCan" } }, creates = "WaterRationCanOpen" })
newRecipe("OpenCanOfBeverage", { keeps = true, things = { { "Pop" } } })
newRecipe("OpenCandyPackage", { count = 5, things = { { "CandyPackage", "Candy" } } })
newRecipe("OpenEggCarton", { count = 12, things = { { "EggCarton", "Egg" } } })
newRecipe("OpenBoxOfNails", { category = "Packing", count = 5, things = { { "NailsBox", "Candy" } } })
newRecipe("MakeStew", { things = { { "Carrots", "OpenBeans" } } })
PURIFY = newRecipe("PurifyWater", { category = "Miscellaneous", light = true, tool = { "WaterPurificationTablets" }, things = { { "Pot" } } })
OPENED = { OpenBeans = 0.24, TinnedSoupOpen = 0.3, ModdedStewOpen = 0.5, CannedSardinesOpen = 0.12, Candy = 0.02, MysteryFood = 0.2 }
function ZombRandFloat(a, b) return (a + b) / 2 end
function instanceItem(name)
    made = (made or 0) + 1
    local kind = name:gsub("^Base%.", "")
    if OPENED[kind] then return newFood(kind, OPENED[kind], { getOffAgeMax = 4 }) end
    if kind == "Egg" then return newFood(kind, 0.1, { isbDangerousUncooked = true }) end
    if kind == "Pop" then return newPop() end
    if MATERIAL[kind] then return MATERIAL[kind]() end
    if kind == "Pot" then return newVessel(kind, 1.5, 0, nil, true, 0.8) end
    if kind == "Mug" then return newVessel(kind, 0.3, 0, nil, true, 0) end
    for _, soup in ipairs(SOUPS) do if soup:getFullResultItem() == name then return soup.make() end end
    if kind == "WaterRationCanOpen" then return newDrink(kind, 0.3, "water") end
    return newItem(kind, "InventoryItem")
end
function newTin(kind) local t = newFood(kind, kind == "TinnedSoup" and 0.4 or 0) t.shut = true return t end
function newPop()
    local pop = newDrink("Pop", 0.3, "beverage")
    pop:getFluidContainer().canPlayerEmpty = function(s) return s.unsealed == true end
    return pop
end
function newTool(kind, tag, more)
    local t = newThing(kind, "InventoryItem", {})
    t.tags = { [tag] = true }
    for k, v in pairs(more or {}) do t[k] = v end
    return t
end
-- A pot: litres, does it stand fire, does it catch rain
function newVessel(kind, capacity, litres, foul, pot, catches)
    local v = newDrink(kind, litres, "water")
    local f = v:getFluidContainer()
    f.getCapacity, f.foul = function() return capacity end, foul
    f.getRainCatcher = function() return catches or 0 end
    v.tags, v.vessel = { cookable = pot }, true
    return v
end
ArrayList = { new = function() local t = {} local l = list(t) l.add = function(_, v) table.insert(t, v) end return l end }
HandcraftLogic = { new = function(body)
    return { getBody = function() return body end,
        findCraftSurface = function(_, who, r)
            for x = -r, r do for y = -r, r do
                for _, o in ipairs(square(math.floor(who.x) + x, math.floor(who.y) + y, 0).things or {}) do if o.top then return o end end
            end end
        end,
        setIsoObject = function(s, o) s.object = o end, setContainers = function(s, l) s.places = l end,
        setRecipeFromContextClick = function(s, recipe, item) s.recipe, s.item = recipe, item end,
        canPerformCurrentRecipe = function(s)
            local pocket, more = s.places:get(0), s.recipe.more
            if forbidden or not pocket:contains(s.item) or (more.table and not s.object) then return false end
            for _, name in ipairs(more.tool or {}) do
                if pocket:count(name) > 0 then return true end
            end
            return more.tool == nil
        end }
end }
ISHandcraftAction = { FromLogic = function(logic)
    local c, item, more = logic.getBody(), logic.item, logic.recipe.more
    return { character = c, ticks = 20, perform = function()
        crafts = (crafts or 0) + 1
        if wasted then return end
        if logic.recipe == PURIFY then
            local f = item:getFluidContainer()
            local left = f:getSpecificFluidAmount("TaintedWater") - 1
            tablets, f.dregs, f.foul = (tablets or 0) + 1, left > 0.001 and left or nil, left > 0.001 or nil
            return
        end
        if more.keeps then item:getFluidContainer().unsealed = true return end
        c.inventory:Remove(item)
        local result = more.creates
        for _, pair in ipairs(more.things) do if pair[1] == item.kind then result = pair[2] or result end end
        for _ = 1, more.count or 1 do c.inventory:put(instanceItem("Base." .. result)) end
    end }
end }
ISCampingMenu = { isValidTinder = function(item) return item.burns ~= nil and not item.wood end, getFuelDurationForItem = function(item) return item.burns or 0 end,
    isValidFuel = function(item) return item.burns ~= nil end, getFuelItemUses = function() return 1 end }
function getCampingFuelMax() return 480 end
-- Fire: a stove with current, a barbecue on gas, a hearth. What stands in it gets hot, and dirty water clean
function newFire(at, more)
    local box = newInventory()
    if more.hearth and not more.class then more.class = "IsoFireplace" end
    local fire = newObject(at, more)
    fire.getFuelAmount = function(s)
        assert(s.class ~= "IsoStove", "a stove has no wood in it")
        return (s.left or 0) / 10
    end
    box.getParent, box.getType, box.isPowered = function() return fire end, function() return "stove" end, function() return fire.power == true end
    box.getContainerPosition = function() return "High" end
    fire.box, fire.getContainer = box, function() return box end
    fire.isMicrowave, fire.Activated = function(s) return s.micro == true end, function(s) return s.lit == true end
    fire.isLit, fire.isPropaneBBQ, fire.hasFuel = function(s) return s.lit == true end, function(s) return s.gas ~= nil end, function(s) return s.gas == true end
    fires = fires or {}
    table.insert(fires, fire)
    return fire
end
local function toggle(what) return { new = function(_, c, fire) return { character = c, ticks = 5, perform = function()
    switches = (switches or 0) + 1
    assert(fire.power or fire.gas, "switches on " .. what)
    if not broken then fire.lit = not fire.lit end
end } end } end
ISToggleStoveAction, ISBBQToggle = toggle("a stove without current"), toggle("a barbecue without gas")
ISBBQLightFromLiterature = { new = function(_, c, tinder, lighter, fire) return { character = c, ticks = 10, perform = function()
    assert(c.inventory:contains(tinder) and c.inventory:contains(lighter) and lighter.uses > 0 and not fire.lit, "lights it with nothing")
    c.inventory:Remove(tinder)
    lightings = (lightings or 0) + 1
    if damp then return end
    fire.lit, fire.left = true, (fire.left or 0) + tinder.burns * 10
end } end }
ISBBQAddFuel = { new = function(_, c, fire, item, minutes) return { character = c, ticks = 10, perform = function()
    assert(c.inventory:contains(item) and minutes == item.burns, "puts on what it does not hold")
    c.inventory:Remove(item)
    logs = (logs or 0) + 1
    fire.left = (fire.left or 0) + minutes * 10
end } end }
ISDropWorldItemAction = { new = function(_, c, item, at) return { character = c, ticks = 5, perform = function()
    assert(c.inventory:contains(item), "puts down what it does not hold")
    if wasted then return end
    c.inventory:Remove(item)
    item.lies = drop(at, item)
end } end }
function weather()
    for _, fire in ipairs(fires or {}) do
        if fire.lit and fire.left then
            fire.left = fire.left - 1
            if fire.left <= 0 then fire.lit = false end
        end
        for _, item in ipairs(fire.box:getItems().t) do
            local f = item:getFluidContainer()
            if fire.lit and item.time then
                item.time = item.time + (cold and 0 or 0.11)
                if item.time > item:getMinutesToCook() then item.done = not item.black end
                if item.time > item:getMinutesToCook() * 2 then item.black, item.done = true, false end
            end
            if fire.lit and f and f.foul then
                item.heat = (item.heat or 0) + 1
                if item.heat > (boilTicks or 100) then f.foul = nil end
            end
        end
    end
    for _, item in ipairs(outside or {}) do
        local f = item:getFluidContainer()
        if item.lies and item.lies:getSquare() and (rain or 0) > 0 then
            assert(item.lies:getSquare():isOutside(), "a pot under a roof")
            if f:getAmount() == 0 then f.foul = true end
            f:set(math.min(f:getCapacity(), f:getAmount() + 0.002 * f:getRainCatcher()))
        end
    end
end
function getScriptManager() return { getAllCraftRecipes = function() return list(KITCHEN) end, getCraftRecipe = function(_, name)
    if name == "PurifyWater" then return PURIFY end
    if name == "OpenBox100" then return { more = { count = 10, things = { { "NailsBox", "Nails" } } } } end
    local time = assert(RECIPES[name], name)
    return { getTime = function() return time end }
end } end
-- Hunger, thirst, sleep: what the game does with them
CharacterStat = { HUNGER = "HUNGER", THIRST = "THIRST", FATIGUE = "FATIGUE", ENDURANCE = "ENDURANCE", PANIC = "PANIC", STRESS = "STRESS" }
MoodleType = { FOOD_EATEN = "eaten", PAIN = "pain", PANIC = "panic", HYPOTHERMIA = "freezing", HYPERTHERMIA = "sweating", WINDCHILL = "windy" }
IsoFlagType = { bed = "bed" }
DOWN = { ["sitonground-sitting"] = true, sitonfurniture = true, onbed = true }
function newObject(at, more)
    local o = { class = "IsoObject", getContainerCount = function() return 0 end, getContainer = function() return nil end,
        isGenericCraftingSurface = function(s) return s.top == true end, isFireInteractionObject = function(s) return s.hearth == true end, hasWater = function() return false end,
        isTaintedWater = function(s) return s.tainted == true end, getFluidAmount = function() return 20 end, getSprite = function() return {} end,
        getProperties = function(s) return { has = function(_, f) return s.bed and f == "bed" end, get = function(_, n) return s[n] end } end,
        isFurnitureOccupied = function() return false end, hasSpriteGrid = function() return true end, getSquare = function() return at end }
    for k, v in pairs(more) do o[k] = v end
    at.things = at.things or {}
    table.insert(at.things, o)
    return o
end
SeatingManager = { getInstance = function() return { getTilePositionCount = function(_, o) return (o.seat or o.bed) and 1 or 0 end,
    getFacingDirection = function() return "N" end } end }
ISEatFoodAction = { new = function(_, c, item, share) return { character = c, ticks = 30, perform = function()
    assert(c.inventory:contains(item), "eats out of the bag")
    if item.kind == "Antibiotics" then c.inventory:Remove(item) c.fights, cured = 50, (cured or "") .. "antibiotics " return end
    assert(not item.shut and item:getHungChange() < 0, "eats a shut can")
    c.stats.HUNGER = math.max(0, c.stats.HUNGER + item:getHungChange() * share)
    assert(not item:isBurnt() and not (item:isCookable() and not item:isCooked()), "eats it raw")
    if share == 1 then
        c.inventory:Remove(item)
        if item.vessel then c.inventory:put(newVessel("Pot", 1.5, 0, nil, true, 0.8)) end
    else
        local left = item:getHungChange() * (1 - share)
        item.getHungChange = function() return left end
    end
    eaten = share
end } end }
ISDrinkFluidAction = { new = function(_, c, item, share) return { character = c, ticks = 30, perform = function()
    assert(c.inventory:contains(item), "drinks out of the bag")
    local f = item:getFluidContainer()
    assert(f:canPlayerEmpty(), "drinks out of a shut can")
    if f.foul then foulDrinks = (foulDrinks or 0) + 1 end
    c.stats.THIRST = math.max(0, c.stats.THIRST - f:getAmount() * share / 2)
    f:set(f:getAmount() * (1 - share))
end } end }
ISTakeWaterAction = { new = function(_, c, item, tap) return { character = c, ticks = 30, perform = function()
    assert(math.abs(c.x - tap:getSquare():getX() - 0.5) < 1.7 and math.abs(c.y - tap:getSquare():getY() - 0.5) < 1.7, "drinks from afar")
    if dry then return end
    if item then
        local f = item:getFluidContainer()
        assert(c.inventory:contains(item), "fills it in the bag")
        f:set(f:getCapacity()) f.foul = tap.tainted
    else
        foulDrinks = (foulDrinks or 0) + (tap.tainted and 1 or 0) c.stats.THIRST = 0 end
    taps = (taps or 0) + 1
end } end }
ISPathFindAction = { pathToSitOnFurniture = function(_, c, seat)
    local a = { character = c, ticks = 20 }
    a.perform = function() if not noSeat then a.goalFurnitureObject = seat c.x = seat:getSquare():getX() + 0.5 end end
    return a
end }
ISRestAction = { new = function(_, c, seat) return { character = c, ticks = 10, perform = function() c.state = "sitonfurniture" end } end }
ISSitOnGround = { new = function(_, c) return { character = c, ticks = 10, perform = function()
    assert(c.state == nil, "sits down from " .. tostring(c.state)) c.state = "sitonground-sitting" end } end }
ISWorldObjectContextMenu = { getBedQuality = function(_, bed) return bed and "goodBed" or "floor" end,
    onGetOnBed = function() error("nobody lies down: the game cannot draw it") end }
function getSleepingEvent() return { setPlayerFallAsleep = function(_, c, h) slept = h end } end
-- A house of several rooms in a row, five by five each
function newHouse(id, x, y, names)
    local house, rooms = {}, {}
    house.getDef = function() return { isBasement = function() return house.deep == true end, getIDString = function() return id end, getRooms = function() return list(rooms) end } end
    for i, name in ipairs(names) do
        local room, def, all, left = { building = house }, {}, {}, x + (i - 1) * 5
        for sx = left, left + 4 do for sy = y, y + 4 do
            square(sx, sy, 0).room = room
            table.insert(all, square(sx, sy, 0))
        end end
        room.getName, room.getSquares, room.getRoomDef = function() return name end, function() return list(all) end, function() return def end
        def.getIDString, def.getZ, def.getIsoRoom = function() return id .. name end, function() return 0 end, function() return room end
        def.getFreeSquare, def.getName = function() return square(left + 2, y + 2, 0) end, room.getName
        table.insert(rooms, def)
    end
end
function newInventory()
    local t = {}
    return { getItems = function() return list(t) end, put = function(s, item) item.box = s table.insert(t, item) end,
        hasRoomFor = function(s) return not s.full end, getContentsWeight = function(s) return s.inside or 0 end, getEffectiveCapacity = function(s) return s.most or 50 end,
        getOpenSound = function(s) return s.creaks end, getCapacityWeight = function() return 4 end, getMaxWeight = function() return 8 end, isInCharacterInventory = function(s) return s.mine == true or s.bag == true end,
        AddItem = function(_, n)
            local kind = type(n) == "string" and n:gsub("^Base%.", "") or nil
            if kind == "BaseballBat" then return bat end
            if MATERIAL[kind] then table.insert(t, MATERIAL[kind]()) return t[#t] end
            if kind == "Bag_SheetSlingBag" then table.insert(t, newBag(kind)) return t[#t] end
            if type(n) ~= "string" then table.insert(t, n) return n end
            local d = assert(KINDS[kind], n)
            table.insert(t, newItem(kind, d[1], d[2], d[3], d[4]))
            return t[#t]
        end,
        contains = function(_, item) for _, i in ipairs(t) do if i == item then return true end end return false end,
        Remove = function(_, item) for i = #t, 1, -1 do if t[i] == item then item.box = nil table.remove(t, i) end end end,
        count = function(_, kind) local c = 0 for _, i in ipairs(t) do if i.kind == kind then c = c + 1 end end return c end }
end
function newPart(kind)
    return { getType = function() return kind end, bandaged = function(s) return s.wrapped == true end, haveGlass = function(s) return s.glass == true end,
        isBandageDirty = function(s) return s.stale == true end, getBleedingTime = function(s) return s.bleeds or 0 end,
        getDeepWoundTime = function(s) return s.deep and 10 or 0 end, isDeepWounded = function(s) return s.deep == true end, stitched = function(s) return s.sewn == true end,
        isInfectedWound = function(s) return s.foul == true end, setInfectedWound = function(s, v) s.foul = v end, generateDeepWound = function(s) s.deep, s.bleeds = true, 10 end,
        getAlcoholLevel = function(s) return s.spirit or 0 end, isNeedBurnWash = function(s) return s.burnt == true end, getPain = function(s) return s.pain or 1 end,
        getFractureTime = function(s) return s.broken and 50 or 0 end, getSplintFactor = function(s) return s.splint and 1 or 0 end, getBiteTime = function() return 0 end, getCutTime = function(s) return s.cut and 10 or 0 end,
        getScratchTime = function(s) return s.scratch or 0 end, setCut = function(s) s.bleeds, s.wrapped = 10, false end,
        getBandageNeededDamageLevel = function(s) return s.wrapped and 0 or (s.bleeds or 0) / 10 + (s.scratch and 1 or 0) end }
end
-- Takes 40 ticks; the clothes 15
ISApplyBandage = { new = function(_, c, _, item, part, on) return { character = c, ticks = 40, perform = function()
    if fumbles then return end
    if on then c:getInventory():Remove(item) end
    part.wrapped, part.stale, wraps = on, on and item.kind == "RippedSheetsDirty", (wraps or 0) + 1
end } end }
ISRemoveGlass = { new = function(_, c, _, part, bare) return { character = c, ticks = 40, perform = function()
    assert(not part.wrapped, "nobody gets at it under a bandage")
    part.glass, pulledBare = nil, bare
end } end }
-- What can go wrong with them is what the game's own menu keeps a player from
local function cures(ticks, f) return { new = function(_, c, ...) local a, b, d, e = ... return { character = c, ticks = ticks, perform = function()
    cured = (cured or "") .. f(c.inventory, a, b, d, e, c) .. " "
end } end } end
ISDisinfect = cures(60, function(pockets, _, item, part)
    assert(pockets:contains(item) and not part.wrapped, "disinfects with what is in the bag, or through the bandage")
    part.spirit = 4 return "disinfect"
end)
ISStitch = cures(60, function(pockets, _, item, part, on)
    assert(on and pockets:contains(item) and part.deep and not part.glass and not part.wrapped, "sews what cannot be sewn")
    assert(item.kind == "SutureNeedle" or item.kind == "Thread" and pockets:count("Needle") > 0, "sews without a needle")
    pockets:Remove(item) part.deep, part.bleeds, part.sewn = nil, nil, true return "stitch"
end)
ISCleanBurn = cures(60, function(pockets, _, item, part)
    assert(pockets:contains(item) and not part.wrapped and item:getBandagePower() >= 2, "washes with what?")
    pockets:Remove(item) part.burnt = nil return "wash"
end)
ISSplint = cures(60, function(pockets, _, rag, stick, part, on)
    assert(on and pockets:contains(stick) and (stick.kind == "Splint" or rag.kind == "RippedSheets" and pockets:contains(rag)), "splints with what?")
    pockets:Remove(stick) if rag then pockets:Remove(rag) end part.splint = true return "splint"
end)
ISTakePillAction = { new = function(_, c, item) return { character = c, ticks = 60, perform = function()
    assert(c.inventory:contains(item), "takes what is in the bag") c.dulled, cured = 5400, (cured or "") .. "pill "
end } end }
ISPickupBrokenGlass = { new = function(_, c, glass) return { character = c, ticks = 100, perform = function()
    if fumbles then return end
    glass.at.shards = nil
    picked = (picked or 0) + 1
    c:getInventory():put(newItem("BrokenGlass"))
end } end }
ISBaseTimedAction = Element:derive()
function ISBaseTimedAction:new(character) local o = { character = character } setmetatable(o, self) self.__index = self return o end
function ISBaseTimedAction:perform() end
function ISBaseTimedAction:animEvent() end
function ISBaseTimedAction:adjustMaxTime(time) return time end
function ISBaseTimedAction:forceComplete() self.ticks = 0 end
times = {}
function ISBaseTimedAction:waitToStart() return false end
function ISBaseTimedAction:isValid() return true end
function ISBaseTimedAction:setAnimVariable() end
function ISBaseTimedAction:setActionAnim(name) self.anim = name end
function ISBaseTimedAction:setOverrideHandModels(_, second) heldCloth = second end
ISInventoryTransferAction = ISBaseTimedAction:derive()
function ISInventoryTransferAction:new(c, item, from, to)
    local o = ISBaseTimedAction.new(self, c)
    o.item, o.srcContainer, o.destContainer, o.maxTime = item, from, to, 20
    return o
end
function ISInventoryTransferAction:isValid() return self.srcContainer:contains(self.item) and self.destContainer:hasRoomFor() end
function ISInventoryTransferAction:startActionAnim() self.selectedContainer = self.srcContainer end
function ISInventoryTransferAction:start() self:startActionAnim() end
function ISInventoryTransferAction:perform()
    assert(self.selectedContainer == nil, "turns the pages of the player's window")
    if jammed then return end
    for _, a in ipairs({ self, unpack(self.more or {}) }) do
        if a:isValid() then
            self.srcContainer:Remove(a.item)
            self.destContainer:put(a.item)
        end
    end
    grips = (grips or 0) + 1
end
-- Pulls at the window: an unlocked one opens, a locked one is pulled at for ever
letGos = 0
ISOpenCloseWindow = { new = function(_, c, w) return { character = c, window = w, perform = function()
    if clumsy then return end
    c.state, c.stateTicks = "openwindow", w.locked and 100000 or 20
    if not w.locked then w.open = true end
end } end }
ISSmashWindow = { new = function(_, c, w) return { character = c, window = w, perform = function() w.smashed = true end } end }
ISRemoveBrokenGlass = { new = function(_, c, w) return { character = c, window = w, perform = function() w.cleared = true end } end }
-- The body is in the window for a while, then on the other side
ISClimbThroughWindow = { new = function(_, c, w) return { character = c, window = w, perform = function()
    assert(w.open or w.cleared or w.smashed, "climbs through a shut window")
    if not w.open and not w.cleared then overGlass = (overGlass or 0) + 1 end
    climbs = climbs + 1
    if stuck then return end
    c.state, c.stateTicks, c.x = "climbwindow", 20, w:getSquare():getX() + (c.x < w:getSquare():getX() and 0.5 or -0.5)
end } end }
IsoDoor = { getGarageDoorIndex = function(d) return d.garage or -1 end }
function newLeaf(class, open)
    return { class = class, open = open, IsOpen = function(s) return s.open end, isBarricaded = function(s) return s.barricaded == true end,
        ToggleDoor = function(s) toggles = (toggles or 0) + 1 if not s.jammed then s.open = not s.open end end }
end
local function toggle(_, c, item)
    local d = math.abs(c.x - item.at.getX() - 0.5) + math.abs(c.y - item.at.getY() - 0.5)
    assert(d < 2.1, "shuts it from afar: " .. d)
    return { character = c, item = item, perform = function() item:ToggleDoor(c) end }
end
ISOpenCloseDoor, ISOpenCloseCurtain = { new = toggle }, { new = toggle }
climbs = 0
-- Boards over a window. In the game the side is the one the builder stands on
function newBarricade(count, metal)
    return { count = count, getNumPlanks = function(s) return s.count end, canAddPlank = function(s) return not metal and s.count < 4 end,
        addPlank = function(s, who, plank) assert(plank.kind == "Plank" and s:canAddPlank(), "nails up what?") if not brittle then s.count = s.count + 1 end nailed = (nailed or 0) + 1 end }
end
IsoBarricade = { AddBarricadeToObject = function(w, b)
    assert(b:getCurrentSquare() == w.near, "nails it from afar")
    w.boards, w.barricaded = w.boards or newBarricade(0), not brittle
    return w.boards
end }
Metabolics = { HeavyWork = "heavy" }
function getTimestamp() return math.floor(now / 1000) end
noises = 0
function addSound(b, x, y, z, r, volume) assert(r == 20 and volume == 20, "how loud") noises = noises + 1 end
MATERIAL = { Hammer = function() local h = newWeapon("Hammer", 0.7, { getActualWeight = 1.5 }) h.tags = { hammer = true } h.damageCheck = function(s, _, _, both) s.used = (s.used or 0) + 1 end return h end,
    Plank = function() return newWeapon("Plank", 0.5, { getActualWeight = 3 }) end, Nails = function() return newThing("Nails", "InventoryItem", { getActualWeight = 0.05 }) end,
    NailsBox = function() return newThing("NailsBox", "InventoryItem", { getActualWeight = 2 }) end }
function newWindow(near)
    local w = { near = near, getSquare = function(s) return s.near end, isNorth = function() return false end,
        IsOpen = function(s) return s.open == true end, isSmashed = function(s) return s.smashed == true end,
        isGlassRemoved = function(s) return s.cleared == true end, isInvincible = function() return false end,
        isBarricaded = function(s) return s.barricaded == true end, isLocked = function(s) return s.locked == true end,
        isPermaLocked = function(s) return s.pane == true end, canOpen = function(s) return not s.pane and not s.smashed end, getObjectIndex = function() return 1 end,
        isBarricadeAllowed = function() return true end, getBarricadeForCharacter = function(s, b) return b:getCurrentSquare() == s.near and s.boards or s.boardsOut end,
        getBarricadeOnSameSquare = function(s) return s.boards end, getBarricadeOnOppositeSquare = function(s) return s.boardsOut end,
        HasCurtains = function(s) return s.curtain end, canClimbThrough = function() return true end, ToggleWindow = function(s) s.open = true end }
    near.window = w
    return w
end
player = { x = 10, y = 10, isDead = function() return false end, getZ = function() return 0 end,
    getCurrentSquare = function(s) return square(math.floor(s.x), math.floor(s.y), 0) end, getX = function(s) return s.x end, getY = function(s) return s.y end, Say = function() end }
function getSpecificPlayer() return player end
function getPlayer() return player end
function addZombiesInOutfit() return list({ { doSprinter = function() sprintersMade = (sprintersMade or 0) + 1 end } }) end
bat = { class = "HandWeapon", hasTag = function() return false end, getFullType = function() return "Base.BaseballBat" end, isRanged = function() return false end, isUseSelf = function() return false end, getCondition = function() return 10 end,
    getConditionMax = function() return 10 end, getMinDamage = function() return 1.17 end, getMaxDamage = function() return 1.17 end,
    getCriticalChance = function() return 0 end, getBaseSpeed = function() return 1 end, isEmittingLight = function() return false end, getType = function() return "BaseballBat" end, getAttachedToModel = function() return nil end, isBroken = function() return false end, getMinRange = function() return 0.61 end, getMaxRange = function() return 1.4 end, isTwoHandWeapon = function() return true end, isOfWeaponCategory = ofCategory }
worn = 0
function newBody(x, y, z)
    return { class = "IsoPlayer", x = x + 0.5, y = y + 0.5, z = z, said = 0,
        getX = function(s) return s.x end, getY = function(s) return s.y end, getZ = function(s) return s.z end,
        isDead = function(s) return s.dead == true end,
        getCurrentSquare = function(s) return square(math.floor(s.x), math.floor(s.y), 0) end,
        getCurrentActionContextStateName = function(s) return s.state or "idle" end, playSound = function() end,
        setVariable = function(s, name, v)
            if name == "forceGetUp" and DOWN[s.state] then s.state, s.stateTicks = "getup", 10 end
            if name == "OnBedAnim" then s.lies = v end
            if name == "bOpenWindow" and not v and s.state == "openwindow" then s.state, s.stateTicks = nil, nil letGos = letGos + 1 end
        end, faceThisObject = function(s, o) s.facing = o end, faceLocation = function(s, x, y) s.looks = x .. "," .. y end,
        Say = function(s) s.said = s.said + 1 end,
        inventory = newInventory(), getInventory = function(s) s.inventory.mine = true return s.inventory end,
        stats = { HUNGER = 0, THIRST = 0, FATIGUE = 0, ENDURANCE = 1, PANIC = 0, STRESS = 0 }, moods = {},
        getStats = function(s) return { get = function(_, k) return s.stats[k] end, set = function(_, k, v) s.stats[k] = v end,
            add = function(_, k, v) s.stats[k] = s.stats[k] + v end } end,
        getMoodles = function(s) return { getMoodleLevel = function(_, k) return s.moods[k] or 0 end } end,
        isAsleep = function(s) return s.asleep == true end, setAsleep = function(s, v) s.asleep = v end, forceAwake = function(s) s.forced = true end,
        setBed = function() end, setBedType = function() end, setAsleepTime = function() end, setLastHourSleeped = function() end,
        setForceWakeUpTime = function(s, v) s.wakes = v end, getSleepingTabletEffect = function() return 0 end, getPainEffect = function(s) return s.dulled or 0 end, getReduceInfectionPower = function(s) return s.fights or 0 end,
        setSneaking = function(s, v) s.sneaks = v end, isSneaking = function(s) return s.sneaks == true end, getHoursSurvived = function() return 5 end,
        shouldBeTurning = function() return false end, isRunning = function(s) return s.running == true end, reportEvent = function() end, getClothingItem_Back = function(s) return s.back end,
        getWornItem = function(s, place) return place == "shoes" and s.shoes or place == "shoes" and not barefoot and { getCondition = function() return tatters and 0 or 5 end, getConditionMax = function() return 24 end,
            getType = function() return "Shoes" end, getRunSpeedModifier = function() return 1 end } or nil end,
        hasTrait = function(s, t) return s.traits[t] == true end, isWearingAwkwardGloves = function() return false end,
        getMaxWeight = function() return 12 end, getVehicle = function() return nil end,
        hung = {}, setAttachedItem = function(s, spot, item) s.hung[item] = spot end, removeAttachedItem = function(s, item) s.hung[item] = nil end,
        isAttachedItem = function(s, item) return s.hung[item] ~= nil end,
        getWornItems = function(s)
            local worn = {}
            for item in pairs(s.clothing) do table.insert(worn, item) end
            return { size = function() return #worn end, getItemByIndex = function(_, i) return worn[i + 1] end }
        end, getInventoryWeight = function(s) return s.load or 5 end,
        clothing = {}, setWornItem = function(s, place, item)
            worn = worn + 1
            for other in pairs(s.clothing) do
                if other ~= item and other.garment and s:getBodyLocationGroup():isExclusive(place, other:getBodyLocation()) then s.clothing[other] = nil end
                if other ~= item and other.garment and place == other:getBodyLocation() then s.clothing[other] = nil end
            end
            if place == "shoes" and s.shoes then s.clothing[s.shoes] = nil end
            s.clothing[item] = true
            if place == "back" and s.back then s.clothing[s.back] = nil end
            if place == "back" then s.back = item end
            if place == "shoes" then s.shoes = item end
        end,
        getBodyLocationGroup = function() return { isMultiItem = function() return false end,
            isExclusive = function(_, a, b) return APART[a .. " " .. b] == true or APART[b .. " " .. a] == true end } end,
        isEquippedClothing = function(s, item) return s.clothing[item] == true or s.back ~= nil and s.back == item end,
        removeWornItem = function(s, item) s.clothing[item] = nil end, resetModelNextFrame = function() end,
        isFemale = function(s) return s.female == true end, looks = {}, getHumanVisual = function(s)
            local visual = { getSkinTexture = function() s.looks.skin = s.looks.skin or skinned or 0 return "skin" end,
                getSkinTextureIndex = function() return s.looks.skin or -1 end }
            for _, what in ipairs({ "HairModel", "HairColor", "NaturalHairColor", "BeardModel", "BeardColor", "NaturalBeardColor", "BodyHairIndex" }) do
                visual["set" .. what] = function(_, v) assert(v ~= nil) s.looks[what] = v end
            end
            return visual
        end,
        traits = {}, getCharacterTraits = function(s) return { add = function(_, t) assert(t) s.traits[t] = true end } end,
        getWeaponLevel = function() error("tells the skill for what is in the hands, whatever it is asked for") end,
        levels = {}, getPerkLevel = function(s, p) return s.levels[p] or 0 end, setPerkLevelDebug = function(s, p, l) s.levels[p] = l end,
        xp = {}, getXp = function(s) return { setXPToLevel = function() end, AddXP = function(_, p, n) s.xp[p] = (s.xp[p] or 0) + n end } end,
        getClimbingFailChanceInt = function(s) return 2 * ((s.levels.Fitness or 0) + (s.levels.Strength or 0)) end,
        getPathFindBehavior2 = function(s) return { pathToLocation = function(_, x, y)
            turns = turns + 1
            assert(current[s] and current[s].location:getX() == x, "sent elsewhere without a walk")
        end, getPathLength = function()
            local goal = current[s] and current[s].location
            return goal and math.sqrt((goal:getX() + 0.5 - s.x) ^ 2 + (goal:getY() + 0.5 - s.y) ^ 2) + (detour or 0) or 0
        end } end, setMetabolicTarget = function(s, m) assert(m) s.works = m end, getHammerSoundMod = function() return 1 end,
        getEmitter = function() return { playSound = function(_, name) heard = name return 1 end, isPlaying = function() return false end, stopSound = function() end } end,
        parts = { newPart("Head"), newPart("Hand_L"), newPart("Foot_R") },
        setPrimaryHandItem = function(s, i) s.hand = i end, setSecondaryHandItem = function() end,
        getPrimaryHandItem = function(s) return s.hand end, getSecondaryHandItem = function(s) return s.hand end,
        getBodyDamage = function(s) return { getBodyParts = function() return list(s.parts) end, getOverallBodyHealth = function() return health end, getNumPartsBitten = function() return bites end,
            getNumPartsScratched = function() return 0 end, getNumPartsBleeding = function()
                local c = 0 for _, p in ipairs(s.parts) do if p.bleeds and not p.wrapped then c = c + 1 end end return c end, IsInfected = function() return false end } end,
        getDescriptor = function() return { getForename = function() return "Test" end, getSurname = function() return "Body" end,
            getVoicePrefix = function() return "VoiceMale" end, getVoiceType = function() return 1 end } end }
end
zombie, live, health, bites, landed = nil, {}, 100, 0, 0
described, notes, news = 0, {}, {}
packs = 0
-- What KahluaTable.save keeps: text, numbers, switches and tables of these. An object of the game is silently left out
-- there, here it is a mistake
function onDisk(t)
    local out = {}
    for k, v in pairs(t) do
        if k ~= "body" then
            assert(type(k) == "string" or type(k) == "number", "a key that is not saved: " .. tostring(k))
            if type(v) == "table" then out[k] = onDisk(v)
            else
                assert(type(v) == "string" and #v < 32768 or type(v) == "number" or type(v) == "boolean", "is not saved: " .. k)
                out[k] = v
            end
        end
    end
    return out
end
KinNative = {
    apiVersion = function() return 21 end, version = function() return "test" end, isReady = function() return true end,
    startError = function() return nil end, lastError = function() return lastError end, reset = function() end,
    -- The body as the game keeps it: no picture of what hangs on the belt. Only pack and unpack look inside
    pack = function(b)
        if unpackable then lastError = "pack failed" return nil end
        assert(not b.dead, "a dead one is saved")
        packs = packs + 1
        local p = { opaque = true, items = {}, clothing = {}, levels = {}, stats = {}, hand = b.hand, back = b.back }
        for i = 0, b.inventory:getItems():size() - 1 do table.insert(p.items, b.inventory:getItems():get(i)) end
        for _, name in ipairs({ "clothing", "levels", "stats" }) do for k, v in pairs(b[name]) do p[name][k] = v end end
        return p
    end,
    unpack = function(p, x, y, z)
        assert(p.opaque and z == math.floor(z), "unpacks a body")
        if ruined and ruined(p) then lastError = "unpack failed" return nil end
        local b = newBody(x - 0.5, y - 0.5, z)
        for _, item in ipairs(p.items) do b.inventory:put(item) end
        for _, name in ipairs({ "clothing", "levels", "stats" }) do for k, v in pairs(p[name]) do b[name][k] = v end end
        b.hand, b.back = p.hand, p.back
        live[b] = not offWorld or nil       -- 0.0.21: a whole body the game knows nothing of
        return b
    end,
    store = function(all)
        if full then return "the disk is full" end
        disk, stores = {}, (stores or 0) + 1
        for i, r in ipairs(all) do assert(r.body and r.body.opaque, "no body") disk[i] = onDisk(r) disk[i].body = r.body end
        return ""
    end,
    recall = function()
        lastError = damaged
        if not disk then return nil end
        local out = {}
        for i, r in ipairs(disk) do out[i] = onDisk(r) out[i].body = r.body end
        return out
    end, storedBytes = function() return 1000 end,
    shardsAhead = function(b, tiles)
        local goal = current[b] and current[b].location
        if not goal then return nil end
        local dx, dy, here = goal:getX() + 0.5 - b.x, goal:getY() + 0.5 - b.y, b:getCurrentSquare()
        local far = math.sqrt(dx * dx + dy * dy)
        for d = 0, math.min(tiles, far), 0.1 do
            local s = square(math.floor(b.x + dx * d / far), math.floor(b.y + dy * d / far), 0)
            if s ~= here and s.shards then return s:getBrokenGlass() end
        end
        return nil
    end,
    sweep = function() return 0 end, notice = function() return 0 end, run = function() end,
    spawn = function(x, y, z) local b = newBody(x, y, z) live[b] = true return b end,
    despawn = function(b) live[b] = nil end, isBody = function(b) return live[b] == true end,
    aim = function(b, on) b.aim = on end,
    run = function(b, on) b.running = on if not on then b.sprints = false end end,
    sprint = function(b, on) b.sprints = on if on then sprints = sprints + 1 end end,
    alarm = function() return ringing or "" end,
    faceDown = function(b, z, hips) b.facing, b.hips = z, hips return 1 end,
    angleDown = function(b, z)
        local a = math.atan2(z.y - b.y, z.x + (z.head or 0) - b.x)
        return a < 0 and a + 2 * math.pi or a
    end,
    partInFront = function(b, z, stomp)
        if z.headless and not b.hips then return "legs" end
        local gap = math.sqrt((z.x + (b.hips and 0 or z.head or 0) - b.x) ^ 2 + (z.y - b.y) ^ 2)
        return gap < (stomp and 0.58 or 1.1) and (b.hips and "body" or "head") or ""
    end,
    step = function(b, angle) b.step = angle >= 0 and angle or nil if b.step then steps = steps + 1 end end,
    wayBack = function(b, tiles)
        if cornered or not zombie then return -1 end
        return b.x >= zombie.x and 0 or math.pi
    end,
    arms = function(b) return now < (b.armsUntil or 0) and "recovering" or "ready" end,
    hunters = function(b, r, inSight)
        if sieger and not inSight and math.abs(sieger.x - b.x) <= r then return crowd or 1 end
        if not zombie or zombie.down or not zombie.after or math.abs(zombie.x - b.x) > r or (inSight and zombie.hidden) then return 0 end
        return crowd or 1
    end,
    around = function(b, r)
        if sieger and math.abs(sieger.x - b.x) <= r then return crowd or 1 end
        if not zombie or zombie.down or barred or math.abs(zombie.x - b.x) > r then return 0 end
        return crowd or 1
    end,
    thumper = function(b, r) return thumps and math.abs(thumps.x - b.x) <= r and thumps or nil end,
    fastAround = function(b, r) return swarm and zombie and math.abs(zombie.x - b.x) <= r and swarm or 0 end,
    onTheWay = function(b, tiles, r) return list(lurkers or {}) end,
    solid = function(b, on) b.loose = not on end,
    crowd = function(b, x, y, r) return throng and throng(x, y) or 0 end,
    hunter = function(b, r)
        local z = zombie and zombie.after == b and zombie or sieger
        return z and math.abs(z.x - b.x) <= r and z or nil
    end,
    stalker = function(b, r)
        local z = stalks and zombie or nil
        return z and math.abs(z.x - b.x) <= r and z or nil
    end,
    sprinters = function(b, r) return zombie and zombie.after == b and zombie.sprints and not zombie.down and math.abs(zombie.x - b.x) <= r * 1.7 and (crowd or 1) or 0 end,
    isSprinter = function(z) return z.sprints == true end, sprinterShare = function() return share or 0 end, pace = function() return limp or 1 end,
    falling = function(z) return z.falls == true end,
    fallen = function(b, r) return downed and math.abs(downed.x - b.x) <= r and downed or nil end,
    doorway = function(b) doorsSought = (doorsSought or 0) + 1 return doorAt and square(doorAt[1], doorAt[2], 0) or nil end,
    doorSide = function() return doorAt and square(doorAt[1] - 1, doorAt[2], 0) or nil end,
    doorBehind = function() return not doorShut end, through = function() return inside or 0 end,
    besieger = function(b, r) return zombie and zombie.sill and math.abs(zombie.x - b.x) <= r and zombie or nil end,
    sill = function(b, z) return z.sill end,
    fence = function(b) return b.fence or "" end,
    climb = function(b)
        if b.fence == "window" then b.fence = nil return "window" end
        if not b.turned then b.turned = true return "turning" end
        fenceClimbs = fenceClimbs + 1
        b.fence, b.turned, yard = nil, nil, nil
        b.state, b.stateTicks, b.x = "climbfence", 25, b.x + (b.x >= zombie.x and 1 or -1)
        return "climbing"
    end,
    safe = function(b) b.fence = nil end,
    retreat = function(b, leash, gx, gy)
        assert(gx and gy, "retreat wants a goal or -1")
        if exit and b.x < exit:getSquare():getX() then
            b.fence = "window"
            return exit:getSquare()
        end
        if yard and zombie then
            b.fence = "low"
            return square(math.floor(b.x), math.floor(b.y), 0)
        end
        if cornered or not zombie then return nil end
        return square(math.floor(b.x + (b.x >= zombie.x and 8 or -8)), math.floor(b.y), 0)
    end,
    standing = function(b, r)
        if zombie and zombie.hidden then return 0 end
        if not zombie or zombie.down or math.abs(zombie.x - b.x) > r then return 0 end
        return crowd or 1
    end,
    force = function() return force or 1 end, touched = function() return touched end,
    barred = function(b, r) return barred or 0 end, fenceTo = function() return barred ~= nil end,
    company = function() return company or 1 end,
    aside = function(b, leash, tiles) return square(math.floor(b.x) - tiles, math.floor(b.y), 0) end,
    overFence = function() return zombie ~= nil and zombie.fenced == "low" end,
    stompGap = function(b)
        if not zombie or not zombie.down then return -1 end
        local d = math.sqrt((zombie.x - b.x) ^ 2 + (zombie.y - b.y) ^ 2)
        return d < 1.1 and d + (rubble or 0) or -1
    end,
    attack = function(b, how)
        assert(how == "weapon" or how == "shove" or how == "stomp", "swings how?")
        assert(how ~= "stomp" or zombie.down and KinNative.stompGap(b) < 0.6, "a stomp beside it")
        hows[how] = (hows[how] or 0) + 1
        assert(b.facing == zombie, "swing without facing")
        assert(not zombie.falls or endless, "a blow at one that falls")
        if zombie.down then part = KinNative.partInFront(b, zombie, how == "stomp") parts[part] = (parts[part] or 0) + 1 end
        assert(not DOWN[b.state] and not b.asleep, "swings sitting")
        b.armsUntil = now + 1000
        attacks = attacks + 1
        held = nil
        if zombie.fenced == "unseen" then return end
        touched = touched + 1
        if how == "shove" or (how == "weapon" and math.abs(zombie.x - b.x) < 0.61 and not zombie.down) then
            shoves = shoves + 1
            if topples then zombie.falls, zombie.fallTicks = true, 30 end
            return
        end
        if zombie.sill then
            assert(b:getCurrentSquare() == zombie.sill or math.abs(zombie.x - b.x) <= 1.3, "hits from afar")
            zombie.sill:getWindowTo(zombie:getCurrentSquare()).smashed = true
        end
        if zombie.tough then return end
        zombie.hits = zombie.hits + 1
        landed = landed + 1
        table.insert(notes, "swing: hit")
        if zombie.hits >= 3 then zombie = nil end
    end,
    attackResult = function() return "started" end,
    hits = function() return landed end, threats = function() return zombie and "z1 near; z2 far" or "" end,
    book = function() booked = (booked or 0) + 1 local s = bookSays bookSays = nil return s end,
    bookSum = function() local s = sumSays sumSays = nil return s end,
    takeNote = function() return table.remove(notes, 1) end, takeNews = function() return table.remove(news, 1) end,
    describe = function() described = described + 1 return "fine" end,
    nearestZombie = function(b, r)
        if zombie and zombie.hidden then return nil end
        if zombie and zombie.sill then return nil end
        if zombie and math.abs(zombie.x - b.x) <= r and math.abs(zombie.y - b.y) <= r then return zombie end
        return nil
    end,
    report = function() return "bodies=1 updates=5 avg" end, silentPatches = function() return "" end,
}
hows = {}
steps, attacks, shoves, fenceClimbs, touched, sprints, turns, halts, parts = 0, 0, 0, 0, 0, 0, 0, 0, {}
BehaviorResult = { Working = "working" }
gameXp = 0
function addXp() gameXp = gameXp + 1 end
xpUpdate = { lastX = 1, lastY = 2, onPlayerMove = function(p) moves = (moves or 0) + 1 xpUpdate.lastX = p:getX() addXp(p, "Nimble", 1) end }
function newZombie(x, y)
    return { x = x, y = y, hits = 0, isDead = function(s) return s ~= zombie end, isOnFloor = function(s) return s.down == true end, getTarget = function(s) return s.after end,
        getCurrentActionContextStateName = function(s) return s.state or "idle" end, getX = function(s) return s.x end, getY = function(s) return s.y end,
        getCurrentSquare = function(s) return square(math.floor(s.x), math.floor(s.y), 0) end }
end
ISWalkToTimedAction = ISBaseTimedAction:derive()
function ISWalkToTimedAction:isValid() return gameSpeed <= 2 end
function ISWalkToTimedAction:new(c, l) local o = ISBaseTimedAction.new(self, c) o.location = l return o end
current = {}
ISTimedActionQueue = { queues = {}, clear = function(c) if current[c] and current[c].location then halts = halts + 1 end current[c] = nil end,
    add = function(a)
        local first = current[a.character]
        if not first then current[a.character] = a return end
        -- ISInventoryTransferAction:canMergeAction: from the same place to the same place
        assert(first.srcContainer and first.srcContainer == a.srcContainer and first.destContainer == a.destContainer, "two walks at once")
        first.more = first.more or {}
        table.insert(first.more, a)
    end,
    getTimedActionQueue = function(c) return { queue = { current[c] } } end,
    hasAction = function(a) return current[a.character] == a end }
ISContextMenu = {}
function tick(n)
    for _ = 1, n do
        now = now + 50
        weather()
        for b in pairs(live) do
            if b.stateTicks then
                b.stateTicks = b.stateTicks - 1
                if b.stateTicks == 0 then b.state, b.stateTicks = nil, nil end
            end
        end
        for b in pairs(live) do
            -- As processWakingUp: at that hour, or when told to
            if b.asleep and (b.forced or (hours % 24 >= b.wakes and hours % 24 < b.wakes + 1)) then
                b.asleep, b.forced, b.stats.FATIGUE = false, nil, b.forced and b.stats.FATIGUE or 0
            end
            if b.step then b.x = b.x + math.cos(b.step) * 0.05 b.y = b.y + math.sin(b.step) * 0.05 end
        end
        if zombie and zombie.fallTicks then
            zombie.fallTicks = zombie.fallTicks - 1
            if zombie.fallTicks <= 0 then zombie.falls, zombie.fallTicks, zombie.down = nil, nil, true end
        end
        if zombie and zombie.after and not zombie.falls then
            local d = zombie.after.x - zombie.x
            if math.abs(d) > 0.4 then zombie.x = zombie.x + (d > 0 and 1 or -1) * zombie.speed end
        end
        for b, a in pairs(current) do
            assert(not b.asleep, "acts in its sleep")
            assert(not a.location or not DOWN[b.state], "walks off sitting")
            if not a.location then
                if a.maxTime and not a.ticks then
                    assert(a:isValid() and not a:waitToStart(), "an action that cannot be")
                    a.ticks = 15 a:start()
                    local item = a.item or a.object and a.object:getItem()
                    if item and a.anim then times[a.anim .. " " .. tostring(item.kind)] = a.maxTime end
                end
                a.ticks = (a.ticks or 1) - 1
                if a.update then a:update() end
                if a.ticks == 5 and a.animEvent then a:animEvent("attachConnect") a:animEvent("detachConnect") end
                if a.ticks <= 0 then current[b] = nil a:perform() end
            elseif not a:isValid() then current[b] = nil
            else
            if (slips or 0) > 0 and not b.state then
                slips, b.state, b.stateTicks, current[b] = slips - 1, "climbwall", 20, nil
            end
            a.result = BehaviorResult.Working
            local dx, dy = a.location:getX() + 0.5 - b.x, a.location:getY() + 0.5 - b.y
            local d = math.sqrt(dx * dx + dy * dy)
            if (wall and (a.location:getX() >= 20) ~= (b.x >= 20)) or (blocked and a.location ~= allowed) or d < 0.2 then current[b] = nil
            elseif not held and not (mire and mire(b, a.location)) then b.x = b.x + dx / d * 0.15 b.y = b.y + dy / d * 0.15 end
            end
        end
        fire("OnTick")
    end
end
