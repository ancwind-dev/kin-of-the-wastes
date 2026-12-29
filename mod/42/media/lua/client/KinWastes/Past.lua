-- Who an NPC was, and what the year since then has made of it: skills, clothes, gear.
--   the trade: what it could do before, and what is left of the clothes and tools of it;
--   the year: how well it has got through. That gives the weapon skill, the quiet step, the care for wounds and things,
--   the bag and what is in it. One that only just gets by has a worn weapon and hardly a bandage, and will show it.
-- Only the game's own skills and things: what a level or a pair of gloves is good for, the game decides, as for a player.
-- Things a player's game does not have are skipped.

require "KinWastes/Journal"
require "KinWastes/Mend"

local K = KinWastes
local P = {
    UNIFORM = 55,           -- so many of a hundred pieces are still those of the trade; the rest was found
    COLD = 5,               -- mean temperature of the day: below this it wears everything warm it has ...
    COOL = 16,              -- ... below this something over the shirt
    BEARD = 75,             -- so many of a hundred men have not shaved for long
    KEEPSAKE = 40,          -- ... and so many people carry something of no use at all
}
K.Past = P

-- chance: how many of a hundred. level: what the year adds to the skill with the weapon. year: at most so much to what
-- everybody has to learn. body: fitness and strength. worn: percent left of the weapon. guards: chance of a guard on
-- the arms or legs
P.YEARS = {
    { id = "bare", told = "only just getting by", chance = 30, level = { 0, 1 }, year = 1, body = { 4, 6 }, worn = { 25, 55 }, holes = 3,
        rags = { 0, 2 }, food = { 0, 2 }, cans = { 0, 1 }, water = { 10, 50 }, spare = 30, guards = 0, gloves = 20, torch = 20,
        bags = { false, "Bag_SheetSlingBag", "Bag_Schoolbag" } },
    { id = "steady", told = "gets along", chance = 45, level = { 1, 3 }, year = 2, body = { 5, 7 }, worn = { 45, 80 }, holes = 2,
        rags = { 2, 4 }, food = { 2, 4 }, cans = { 0, 2 }, water = { 40, 100 }, spare = 65, guards = 15, gloves = 45, torch = 50,
        bags = { "Bag_Schoolbag", "Bag_DuffelBag", "Bag_NormalHikingBag" } },
    { id = "hard", told = "hardened", chance = 25, level = { 3, 5 }, year = 4, body = { 6, 8 }, worn = { 65, 100 }, holes = 1,
        rags = { 3, 6 }, food = { 2, 5 }, cans = { 1, 3 }, water = { 60, 100 }, spare = 90, guards = 45, gloves = 75, torch = 70,
        bags = { "Bag_NormalHikingBag", "Bag_BigHikingBag", "Bag_ALICEpack" } },
}

-- What a year out there teaches everybody, some more, some less
P.LEARNED = { "Sneak", "Lightfoot", "Nimble", "Sprinting", "Maintenance", "Doctor", "PlantScavenging", "Cooking", "Tailoring" }

-- skills: from and to, before the year. weapons: { what, the skill for it }. wear: a list is a choice.
P.TRADES = {
    { id = "carpenter", told = "a carpenter", skills = { Woodwork = { 3, 6 }, SmallBlunt = { 1, 2 }, Strength = { 0, 1 } },
        weapons = { { "BaseballBat_Nails", "Blunt" }, { "Hammer", "SmallBlunt" }, { "HandAxe", "Axe" } }, spare = { "Hammer" },
        shirt = { "Shirt_Lumberjack", "Shirt_Workman" }, trousers = { "Trousers_Denim" }, shoes = { "Shoes_WorkBoots" }, bag = "Bag_WorkerBag",
        kit = { "Nails", "DuctTape" } },
    { id = "nurse", told = "a nurse", skills = { Doctor = { 4, 6 }, Tailoring = { 1, 2 } },
        weapons = { { "ShortBat", "SmallBlunt" }, { "BaseballBat", "Blunt" }, { "MetalPipe", "SmallBlunt" } }, spare = { "KitchenKnife" },
        shirt = { "Shirt_Scrubs" }, trousers = { "Trousers_Scrubs" }, shoes = { "Shoes_TrainerTINT" }, bag = "Bag_Schoolbag_Medical",
        kit = { "Bandage", "Bandage", "AlcoholWipes", "SutureNeedle", "Tweezers", "Pills" } },
    { id = "police", told = "a police officer", skills = { Aiming = { 2, 4 }, Reloading = { 1, 3 }, SmallBlunt = { 2, 3 }, Nimble = { 1, 2 } },
        weapons = { { "Nightstick", "SmallBlunt" } }, spare = { "HuntingKnife" },
        shirt = { "Shirt_PoliceBlue" }, trousers = { "Trousers_Police" }, shoes = { "Shoes_BlackBoots" }, jacket = "Jacket_Police",
        vest = { "Vest_BulletPolice", 40 }, extra = "HolsterSimple", bag = "Bag_Police" },
    { id = "soldier", told = "a soldier", skills = { Aiming = { 2, 4 }, Reloading = { 2, 4 }, Fitness = { 1, 2 }, SmallBlade = { 1, 3 }, Sprinting = { 1, 2 } },
        weapons = { { "EntrenchingTool", "Axe" }, { "Machete", "LongBlade" } }, spare = { "FightingKnife", "HuntingKnife" },
        shirt = { "Shirt_CamoGreen", "Tshirt_ArmyGreen" }, trousers = { "Trousers_CamoGreen" }, shoes = { "Shoes_ArmyBoots" }, jacket = "Jacket_ArmyCamoGreen",
        vest = { "Vest_BulletArmy", 35 }, bag = "Bag_ALICEpack_Army", bottle = "CanteenMilitary" },
    { id = "hunter", told = "a hunter", skills = { Aiming = { 2, 4 }, Sneak = { 2, 3 }, Trapping = { 2, 4 }, Tracking = { 2, 4 }, Butchering = { 1, 3 }, PlantScavenging = { 1, 2 } },
        weapons = { { "SpearHuntingKnife", "Spear" }, { "HandAxe", "Axe" }, { "Machete", "LongBlade" } }, spare = { "HuntingKnife" },
        shirt = { "Shirt_Lumberjack_Green", "Shirt_CamoGreen" }, trousers = { "Trousers_Padded_HuntingCamo", "Trousers_Denim" }, shoes = { "Shoes_HikingBoots" },
        jacket = "Jacket_HuntingCamo", kit = { "TrapSnare", "Matches", "CompassDirectional" }, food = "BeefJerky", bottle = "Canteen" },
    { id = "farmer", told = "a farmer", skills = { Farming = { 3, 6 }, Husbandry = { 2, 4 }, Strength = { 0, 1 } },
        weapons = { { "GardenFork", "Spear" }, { "Shovel", "Blunt" }, { "Axe_Old", "Axe" } }, spare = { "HandScythe" },
        shirt = { "Shirt_Denim", "Shirt_Lumberjack_TINT" }, trousers = { "Trousers_Denim", "Trousers_JeanBaggy" }, shoes = { "Shoes_Wellies", "Shoes_WorkBoots" },
        hat = { "Hat_StrawHat", "Hat_Cowboy" }, kit = { "Rope" } },
    { id = "mechanic", told = "a mechanic", skills = { Mechanics = { 3, 6 }, MetalWelding = { 1, 3 }, SmallBlunt = { 1, 2 } },
        weapons = { { "Crowbar", "Blunt" }, { "TireIron", "SmallBlunt" }, { "PipeWrench", "SmallBlunt" } }, spare = { "Wrench" },
        suit = { "Boilersuit", "Boilersuit_BlueRed" }, shirt = { "Tshirt_DefaultTEXTURE_TINT" }, trousers = { "Trousers_Denim" }, shoes = { "Shoes_WorkBoots" },
        bag = "Bag_ToolBag", kit = { "DuctTape" } },
    { id = "firefighter", told = "a firefighter", skills = { Axe = { 2, 3 }, Fitness = { 1, 2 }, Strength = { 1, 1 }, Sprinting = { 1, 2 }, Doctor = { 1, 2 } },
        weapons = { { "Axe", "Axe" } }, spare = { "Crowbar" },
        shirt = { "Tshirt_DefaultTEXTURE_TINT" }, trousers = { "Trousers_Fireman" }, shoes = { "Shoes_WorkBoots" }, jacket = "Jacket_Fireman", kit = { "Rope", "Bandage" } },
    { id = "cook", told = "a cook", skills = { Cooking = { 4, 6 }, Butchering = { 2, 4 }, SmallBlade = { 1, 3 }, Axe = { 0, 1 } },
        weapons = { { "MeatCleaver", "Axe" }, { "BaseballBat", "Blunt" }, { "MetalPipe", "SmallBlunt" } }, spare = { "KitchenKnife" },
        shirt = { "Shirt_FormalWhite", "Tshirt_DefaultTEXTURE_TINT" }, trousers = { "Trousers_Chef" }, shoes = { "Shoes_Black" }, food = "PeanutButter" },
    { id = "teacher", told = "a teacher", skills = { Doctor = { 0, 1 }, PlantScavenging = { 1, 2 }, Farming = { 0, 2 } },
        weapons = { { "BaseballBat", "Blunt" }, { "SpearCraftedFireHardened", "Spear" }, { "FireplacePoker", "SmallBlunt" } }, spare = { "Hammer" },
        shirt = { "Shirt_FormalTINT", "Tshirt_PoloTINT" }, trousers = { "Trousers_Suit", "Trousers_DefaultTEXTURE_TINT" }, shoes = { "Shoes_Brown" }, kit = { "Notebook", "Pencil" } },
    { id = "athlete", told = "an athlete", skills = { Sprinting = { 3, 5 }, Fitness = { 2, 2 }, Nimble = { 1, 2 }, Blunt = { 0, 2 } },
        weapons = { { "BaseballBat", "Blunt" }, { "BaseballBat_Metal", "Blunt" } }, spare = { "KnifePocket" },
        shirt = { "Shirt_Baseball_KY", "Tshirt_DefaultTEXTURE_TINT" }, trousers = { "Trousers_WhiteTINT" }, shoes = { "Shoes_BlueTrainers", "Shoes_RedTrainers" }, bag = "Bag_BaseballBag" },
    { id = "burglar", told = "a burglar", skills = { Sneak = { 2, 4 }, Lightfoot = { 2, 4 }, Nimble = { 2, 3 }, Mechanics = { 0, 2 } },
        weapons = { { "Crowbar", "Blunt" }, { "MetalPipe", "SmallBlunt" } }, spare = { "SwitchKnife", "KnifeButterfly" },
        shirt = { "Tshirt_DefaultTEXTURE_TINT" }, trousers = { "Trousers_Black", "Trousers_Denim" }, shoes = { "Shoes_TrainerTINT", "Shoes_BlueTrainers" }, jacket = "HoodieDOWN_WhiteTINT",
        bag = "Bag_BurglarBag" },
}

-- What is found in any house
P.FOUND = {
    shirt = { "Tshirt_DefaultTEXTURE_TINT", "Shirt_Lumberjack_TINT", "Shirt_Denim", "Tshirt_PoloTINT", "Tshirt_Rock" },
    trousers = { "Trousers_DefaultTEXTURE_TINT", "Trousers_Denim", "Trousers_JeanBaggy", "Trousers" },
    shoes = { "Shoes_TrainerTINT", "Shoes_HikingBoots", "Shoes_WorkBoots", "Shoes_Random" },
    sweater = { "Jumper_RoundNeck", "Jumper_PoloNeck", "Jumper_VNeck", "HoodieDOWN_WhiteTINT" },
    jacket = { "Jacket_Black", "Jacket_Leather", "Jacket_LeatherBrown", "Jacket_Varsity", "Jacket_NavyBlue" },
    coat = { "Jacket_PaddedDOWN" },
    hat = { "Hat_BaseballCap", "Hat_Bandana" },
    warmhat = { "Hat_WoolyHat", "Hat_WinterHat", "Hat_Beany" },
    gloves = { "Gloves_FingerlessGloves", "Gloves_LeatherGloves", "Gloves_LeatherGlovesBrown" },
    scarf = { "Scarf_White", "Scarf_StripeBlueWhite" },
    -- Magazines and tape: what people make themselves against teeth
    guards = { "VambraceMagazine_Left", "VambraceMagazine_Right", "GreaveMagazine_Left", "GreaveMagazine_Right" },
}
P.FOOD = { "BeefJerky", "GranolaBar", "Crackers", "DehydratedMeatStick", "Peanuts" }
P.CANS = { "TinnedBeans", "CannedChili", "CannedCorn", "CannedSardines", "TinnedSoup" }
P.KEEPSAKES = { "Photo", "Locket", "CardDeck", "Doll", "PhotoAlbum", "Necklace_SilverCrucifix" }
P.BEARDS = { "Full", "Long", "LongScruffy", "BeardOnly" }

----- dice -----

local function chance(percent) return ZombRand(100) < percent end
local function one(list) return list[ZombRand(#list) + 1] end
local function between(range) return ZombRand(range[1], range[2] + 1) end

function P.pickYear()
    local left = ZombRand(100)
    for _, year in ipairs(P.YEARS) do
        left = left - year.chance
        if left < 0 then return year end
    end
    return P.YEARS[#P.YEARS]
end

local function byId(list, id)
    for _, entry in ipairs(list) do if entry.id == id then return entry end end
    return nil
end

----- skills -----

-- Levels before the year and what it added; the weapon it carries is the one it has learned with
function P.skills(trade, year, weapon)
    local out = { Fitness = between(year.body), Strength = between(year.body) }
    local function add(skill, levels) out[skill] = math.min(10, (out[skill] or 0) + levels) end
    for skill, range in pairs(trade.skills) do add(skill, between(range)) end
    for _, skill in ipairs(P.LEARNED) do add(skill, ZombRand(year.year + 1)) end
    add(weapon[2], between(year.level))
    return out
end

local function teach(body, skills)
    for skill, level in pairs(skills) do
        local perk = Perks[skill]
        if perk then
            body:setPerkLevelDebug(perk, level)
            body:getXp():setXPToLevel(perk, level)
        end
    end
end

----- clothes -----

-- The mean temperature of the day; without a climate it is mild
function P.temperature()
    local climate = getClimateManager and getClimateManager()
    local season = climate and climate:getSeason()
    return season and season:getDayMeanTemperature() or P.COOL
end

local function wear(body, name, year)
    local item = name and body:getInventory():AddItem("Base." .. name)
    if not item then return nil end
    body:setWornItem(item:getBodyLocation(), item)
    -- A belt or a holster covers nothing, and the game cannot make that dirty: it throws (26 red errors in game, 0.0.27)
    if instanceof(item, "Clothing") and item:getCoveredParts():size() > 0 then
        for _ = 1, 1 + ZombRand(4) do item:addRandomDirt() end
        for _ = 1, ZombRand(3) do item:addRandomBlood() end
        if item:getCanHaveHoles() then
            -- Each hole takes its share of the condition, in shoes half of it: with two of them they are done for. In 0.0.32 one
            -- in three came into the world like that, and cut its feet on glass until it nearly bled to death
            for _ = 1, ZombRand(year.holes + 1) do
                if item:getCondition() > item:getCondLossPerHole() then item:addRandomHole() end
            end
        end
    end
    return item
end

local function dress(body, trade, year, degrees)
    local function piece(kind)
        local own = trade[kind]
        return one(own and chance(P.UNIFORM) and own or P.FOUND[kind])
    end
    local cold, cool = degrees < P.COLD, degrees < P.COOL
    wear(body, cold and "Socks_Heavy" or "Socks_Ankle", year)
    wear(body, piece("shirt"), year)
    if trade.suit and chance(P.UNIFORM) then wear(body, one(trade.suit), year) else wear(body, piece("trousers"), year) end
    wear(body, piece("shoes"), year)
    if cold then wear(body, one(P.FOUND.sweater), year) end
    if cold and not (trade.jacket and chance(P.UNIFORM)) then
        wear(body, one(P.FOUND.coat), year)
    elseif cool then
        wear(body, trade.jacket and chance(P.UNIFORM) and trade.jacket or one(P.FOUND.jacket), year)
    end
    if cold then
        wear(body, one(P.FOUND.warmhat), year)
        wear(body, one(P.FOUND.scarf), year)
    elseif chance(35) then
        wear(body, one(trade.hat or P.FOUND.hat), year)
    end
    if cold or chance(year.gloves) then wear(body, one(P.FOUND.gloves), year) end
    if trade.vest and chance(trade.vest[2]) then wear(body, trade.vest[1], year) end
    for _, guard in ipairs(P.FOUND.guards) do
        if chance(year.guards) then wear(body, guard, year) end
    end
end

----- what it carries -----

local function wornBy(item, year)
    if not item then return nil end
    item:setCondition(math.max(1, math.floor(item:getConditionMax() * between(year.worn) / 100)))
    return item
end

local function pack(body, trade, year, weapon)
    local pockets = body:getInventory()
    local name = trade.bag and year.id ~= "bare" and chance(P.UNIFORM) and trade.bag or one(year.bags)
    local bag = name and pockets:AddItem("Base." .. name)
    if bag then body:setWornItem(bag:canBeEquipped(), bag) end
    local inside = bag and bag:getInventory() or pockets
    local function put(what) return what and inside:AddItem("Base." .. what) end

    local armed = wornBy(pockets:AddItem("Base." .. weapon[1]), year)
    if armed then
        body:setPrimaryHandItem(armed)
        if armed:isTwoHandWeapon() then body:setSecondaryHandItem(armed) end
    end
    if chance(year.spare) then
        wear(body, "Belt2", year)
        if trade.extra then wear(body, trade.extra, year) end
        local spare = one(trade.spare)
        -- Hung on the belt by the NPC itself (KinWastes/Gear)
        if spare ~= weapon[1] then wornBy(pockets:AddItem("Base." .. spare), year) end
    end
    -- At hand: a bandage deep in the bag helps nobody
    for _ = 1, between(year.rags) do pockets:AddItem(K.Mend.RAG) end
    for _ = 1, between(year.food) do put(trade.food and chance(30) and trade.food or one(P.FOOD)) end
    local cans = between(year.cans)
    for _ = 1, cans do put(one(P.CANS)) end
    if cans > 0 then put("TinOpener") end
    local bottle = put(trade.bottle or "WaterBottle")
    local fluid = bottle and bottle:getFluidContainer()
    if fluid then
        fluid:Empty()
        fluid:addFluid("Water", fluid:getCapacity() * between(year.water) / 100)
    end
    for _, what in ipairs(trade.kit or {}) do if chance(60) then put(what) end end
    if chance(year.torch) then put("HandTorch") end
    if chance(60) then put("Lighter") end
    -- Nobody lives a year without boiling water or cleaning it
    if chance(40) then
        put("Pot")
        put("Magazine")
        put("Magazine")
    end
    if chance(15) then put("WaterPurificationTablets") end
    if chance(P.KEEPSAKE) then put(one(P.KEEPSAKES)) end
end

----- in words -----

-- The best skills first: "Doctor 6, SmallBlunt 3"
function P.best(body, most, name)
    local list, seen = {}, {}
    local function add(skill)
        local perk = not seen[skill] and Perks[skill]
        seen[skill] = true
        local level = perk and body:getPerkLevel(perk) or 0
        if level > 0 then table.insert(list, { name = name and name(perk) or skill, level = level }) end
    end
    for _, skill in ipairs({ "Fitness", "Strength", "Blunt", "SmallBlunt", "Axe", "Spear", "SmallBlade", "LongBlade" }) do add(skill) end
    for _, skill in ipairs(P.LEARNED) do add(skill) end
    for _, trade in ipairs(P.TRADES) do for skill in pairs(trade.skills) do add(skill) end end
    table.sort(list, function(a, b) return a.level > b.level or (a.level == b.level and a.name < b.name) end)
    local out = {}
    for i = 1, math.min(most, #list) do table.insert(out, list[i].name .. " " .. list[i].level) end
    return table.concat(out, ", ")
end

local function things(container, skip)
    local count, order = {}, {}
    local items = container:getItems()
    for i = 0, items:size() - 1 do
        local item = items:get(i)
        if not skip or not skip(item) then
            local name = item:getType()
            if not count[name] then table.insert(order, name) end
            count[name] = (count[name] or 0) + 1
        end
    end
    for i, name in ipairs(order) do if count[name] > 1 then order[i] = count[name] .. " " .. name end end
    return #order > 0 and table.concat(order, ", ") or "nothing"
end

local function tell(npc, degrees)
    local body = npc.body
    local trade, year = byId(P.TRADES, npc.past.trade), byId(P.YEARS, npc.past.year)
    local worn, on = {}, {}
    local list = body:getWornItems()
    for i = 0, list:size() - 1 do
        local item = list:getItemByIndex(i)
        worn[item] = true
        table.insert(on, item:getType())
    end
    K.log(string.format("before all this I was %s; a year out here: %s. Skills: %s", trade.told, year.told, P.best(body, 12)), npc)
    K.log("I am " .. K.Road.describe(npc), npc)
    K.log(string.format("dressed for %.0f degrees: %s", degrees, table.concat(on, ", ")), npc)
    local bag = K.Gear.bag(body)
    local hand = body:getPrimaryHandItem()
    K.log(string.format("in my hands: %s; pockets: %s; bag: %s", hand and string.format("%s %d/%d, worth %.2f to me", hand:getType(), hand:getCondition(),
        hand:getConditionMax(), K.Loot.weaponValue(hand, body) or 0) or "nothing",
        things(body:getInventory(), function(item) return worn[item] or item == hand end), bag and things(bag:getInventory()) or "none"), npc)
end

----- from Npc.lua -----

-- A new body becomes a person. tradeId and yearId only for tests.
function P.make(npc, tradeId, yearId)
    local body = npc.body
    local trade, year = byId(P.TRADES, tradeId) or one(P.TRADES), byId(P.YEARS, yearId) or P.pickYear()
    npc.past = { trade = trade.id, year = year.id, life = K.Road.pickLife() }
    local weapon, degrees = one(trade.weapons), P.temperature()
    teach(body, P.skills(trade, year, weapon))
    dress(body, trade, year, degrees)
    pack(body, trade, year, weapon)
    if not body:isFemale() and chance(P.BEARD) then body:getHumanVisual():setBeardModel(one(P.BEARDS)) end
    body:resetModelNextFrame()
    tell(npc, degrees)
end
