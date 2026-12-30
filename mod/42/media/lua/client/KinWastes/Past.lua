-- Who an NPC was, and what the year since then has made of it: skills, clothes, gear.
--   the age: KinWastes/Age;
--   the trade: what it could do before, and what is left of the clothes and tools of it;
--   the year: how well it has got through. That gives the weapon skill, the quiet step, the care for wounds and things,
--   the bag and what is in it. One that only just gets by has a worn weapon and hardly a bandage, and will show it.
-- Only the game's own skills and things: what a level or a pair of gloves is good for, the game decides, as for a player.
-- Things a player's game does not have are skipped.

require "KinWastes/Journal"
require "KinWastes/Mend"
require "KinWastes/Dress"
require "KinWastes/Age"

local K = KinWastes
local P = {
    UNIFORM = 55,           -- so many of a hundred pieces are still those of the trade; the rest was found
    FROST = -3,             -- mean temperature of the day: below this something under the trousers, too ...
    COLD = 5,               -- ... below this it wears everything warm it has ...
    CHILLY = 11,            -- ... below this mostly a sweater under the jacket ...
    COOL = 16,              -- ... below this something over the shirt ...
    HOT = 24,               -- ... and from here on as little as it dares
    KEEPSAKE = 40,          -- so many of a hundred people carry something of no use at all
}
K.Past = P

-- chance: how many of a hundred. level: what the year adds to the skill with the weapon. year: at most so much to what
-- everybody has to learn. body: fitness and strength. worn: percent left of the weapon. guards: so many
-- kinds of armour, home-made or found. leather: chance of a jacket that teeth do not get through at once, in summer, too
P.YEARS = {
    { id = "bare", told = "only just getting by", chance = 30, level = { 0, 1 }, year = 1, body = { 4, 6 }, worn = { 25, 55 }, holes = 3,
        rags = { 0, 2 }, food = { 0, 2 }, cans = { 0, 1 }, water = { 10, 50 }, spare = 30, medicine = 10, guards = { 0, 0 }, leather = 5, gloves = 20, torch = 20,
        bags = { false, "Bag_SheetSlingBag", "Bag_Schoolbag" } },
    { id = "steady", told = "gets along", chance = 45, level = { 1, 3 }, year = 2, body = { 5, 7 }, worn = { 45, 80 }, holes = 2,
        rags = { 2, 4 }, food = { 2, 4 }, cans = { 0, 2 }, water = { 40, 100 }, spare = 65, medicine = 30, guards = { 0, 2 }, leather = 20, gloves = 45, torch = 50,
        bags = { "Bag_Schoolbag", "Bag_DuffelBag", "Bag_NormalHikingBag" } },
    { id = "hard", told = "hardened", chance = 25, level = { 3, 5 }, year = 4, body = { 6, 8 }, worn = { 65, 100 }, holes = 1,
        rags = { 3, 6 }, food = { 2, 5 }, cans = { 1, 3 }, water = { 60, 100 }, spare = 90, medicine = 55, guards = { 1, 4 }, leather = 40, gloves = 75, torch = 70,
        bags = { "Bag_NormalHikingBag", "Bag_BigHikingBag", "Bag_ALICEpack" } },
}

-- What a year out there teaches everybody, some more, some less
P.LEARNED = { "Sneak", "Lightfoot", "Nimble", "Sprinting", "Maintenance", "Doctor", "PlantScavenging", "Cooking", "Tailoring" }

P.MEDICINE = { "Pills", "Pills", "AlcoholWipes", "AlcoholWipes", "Disinfectant", "Antibiotics", "SutureNeedle", "Tweezers" }

-- skills: from and to, before the year. weapons: { what, the skill for it }. wear: a list is a choice.
P.TRADES = {
    { id = "carpenter", told = "a carpenter", skills = { Woodwork = { 3, 6 }, SmallBlunt = { 1, 2 }, Strength = { 0, 1 } },
        weapons = { { "BaseballBat_Nails", "Blunt" }, { "Hammer", "SmallBlunt" }, { "HandAxe", "Axe" } }, spare = { "Hammer" },
        shirt = { "Shirt_Lumberjack", "Shirt_Workman" }, trousers = { "Trousers_Denim" }, shoes = { "Shoes_WorkBoots" }, bag = "Bag_WorkerBag",
        kit = { "Nails", "DuctTape" }, hat = { "Hat_HardHat", "Hat_BaseballCap" },
        guards = { "tool", "wood" } },
    { id = "nurse", told = "a nurse", skills = { Doctor = { 4, 6 }, Tailoring = { 1, 2 } },
        weapons = { { "ShortBat", "SmallBlunt" }, { "BaseballBat", "Blunt" }, { "MetalPipe", "SmallBlunt" } }, spare = { "KitchenKnife" },
        shirt = { "Shirt_Scrubs" }, trousers = { "Trousers_Scrubs" }, shoes = { "Shoes_TrainerTINT" }, bag = "Bag_Schoolbag_Medical",
        kit = { "Bandage", "Bandage", "AlcoholWipes", "SutureNeedle", "Tweezers", "Pills" }, face = { "Hat_SurgicalMask" } },
    { id = "police", told = "a police officer", skills = { Aiming = { 2, 4 }, Reloading = { 1, 3 }, SmallBlunt = { 2, 3 }, Nimble = { 1, 2 } },
        weapons = { { "Nightstick", "SmallBlunt" } }, spare = { "HuntingKnife" },
        shirt = { "Shirt_PoliceBlue" }, trousers = { "Trousers_Police" }, shoes = { "Shoes_BlackBoots" }, jacket = "Jacket_Police",
        vest = { "Vest_BulletPolice", 40 }, extra = "HolsterSimple", bag = "Bag_Police", hat = { "Hat_Police", "Hat_BaseballCap_Police" }, guards = { "police", "riding" } },
    { id = "soldier", told = "a soldier", skills = { Aiming = { 2, 4 }, Reloading = { 2, 4 }, Fitness = { 1, 2 }, SmallBlade = { 1, 3 }, Sprinting = { 1, 2 } },
        weapons = { { "EntrenchingTool", "Axe" }, { "Machete", "LongBlade" } }, spare = { "FightingKnife", "HuntingKnife" },
        shirt = { "Shirt_CamoGreen", "Tshirt_ArmyGreen" }, trousers = { "Trousers_CamoGreen" }, shoes = { "Shoes_ArmyBoots" }, jacket = "Jacket_ArmyCamoGreen",
        vest = { "Vest_BulletArmy", 35 }, bag = "Bag_ALICEpack_Army", bottle = "CanteenMilitary", hat = { "Hat_BonnieHat_CamoGreen", "Hat_Army" },
        guards = { "army", "military" } },
    { id = "hunter", told = "a hunter", skills = { Aiming = { 2, 4 }, Sneak = { 2, 3 }, Trapping = { 2, 4 }, Tracking = { 2, 4 }, Butchering = { 1, 3 }, PlantScavenging = { 1, 2 } },
        weapons = { { "SpearHuntingKnife", "Spear" }, { "HandAxe", "Axe" }, { "Machete", "LongBlade" } }, spare = { "HuntingKnife" },
        shirt = { "Shirt_Lumberjack_Green", "Shirt_CamoGreen" }, trousers = { "Trousers_Padded_HuntingCamo", "Trousers_Denim" }, shoes = { "Shoes_HikingBoots" },
        jacket = "Jacket_HuntingCamo", kit = { "TrapSnare", "Matches", "CompassDirectional" }, food = "BeefJerky", bottle = "Canteen", hat = { "Hat_BonnieHat", "Hat_BaseballCap_HuntingCamo" },
        overvest = { "Vest_Hunting_Camo", "Vest_Hunting_Orange" }, guards = { "hide", "bone" } },
    { id = "farmer", told = "a farmer", skills = { Farming = { 3, 6 }, Husbandry = { 2, 4 }, Strength = { 0, 1 } },
        weapons = { { "GardenFork", "Spear" }, { "Shovel", "Blunt" }, { "Axe_Old", "Axe" } }, spare = { "HandScythe" },
        shirt = { "Shirt_Denim", "Shirt_Lumberjack_TINT" }, trousers = { "Trousers_Denim", "Trousers_JeanBaggy" }, shoes = { "Shoes_Wellies", "Shoes_WorkBoots" },
        hat = { "Hat_StrawHat", "Hat_Cowboy" }, kit = { "Rope" }, guards = { "tire", "hide" } },
    { id = "mechanic", told = "a mechanic", skills = { Mechanics = { 3, 6 }, MetalWelding = { 1, 3 }, SmallBlunt = { 1, 2 } },
        weapons = { { "Crowbar", "Blunt" }, { "TireIron", "SmallBlunt" }, { "PipeWrench", "SmallBlunt" } }, spare = { "Wrench" },
        suit = { "Boilersuit", "Boilersuit_BlueRed" }, shirt = { "Tshirt_DefaultTEXTURE_TINT" }, trousers = { "Trousers_Denim" }, shoes = { "Shoes_WorkBoots" },
        bag = "Bag_ToolBag", kit = { "DuctTape" }, hat = { "Hat_BaseballCap_Fossoil", "Hat_BandanaTied" }, guards = { "tire", "metal" } },
    { id = "firefighter", told = "a firefighter", skills = { Axe = { 2, 3 }, Fitness = { 1, 2 }, Strength = { 1, 1 }, Sprinting = { 1, 2 }, Doctor = { 1, 2 } },
        weapons = { { "Axe", "Axe" } }, spare = { "Crowbar" },
        shirt = { "Tshirt_DefaultTEXTURE_TINT" }, trousers = { "Trousers_Fireman" }, shoes = { "Shoes_WorkBoots" }, jacket = "Jacket_Fireman", kit = { "Rope", "Bandage" }, hat = { "Hat_Fireman" } },
    { id = "cook", told = "a cook", skills = { Cooking = { 4, 6 }, Butchering = { 2, 4 }, SmallBlade = { 1, 3 }, Axe = { 0, 1 } },
        weapons = { { "MeatCleaver", "Axe" }, { "BaseballBat", "Blunt" }, { "MetalPipe", "SmallBlunt" } }, spare = { "KitchenKnife" },
        shirt = { "Shirt_FormalWhite", "Tshirt_DefaultTEXTURE_TINT" }, trousers = { "Trousers_Chef" }, shoes = { "Shoes_Black" }, food = "PeanutButter", hat = { "Hat_Bandana", "Hat_BandanaTied" } },
    { id = "teacher", told = "a teacher", skills = { Doctor = { 0, 1 }, PlantScavenging = { 1, 2 }, Farming = { 0, 2 } },
        weapons = { { "BaseballBat", "Blunt" }, { "SpearCraftedFireHardened", "Spear" }, { "FireplacePoker", "SmallBlunt" } }, spare = { "Hammer" },
        shirt = { "Shirt_FormalTINT", "Tshirt_PoloTINT" }, trousers = { "Trousers_Suit", "Trousers_DefaultTEXTURE_TINT" }, shoes = { "Shoes_Brown" }, kit = { "Notebook", "Pencil" }, eyes = { "Glasses_Normal", "Glasses_Reading" }, jacket = "Suit_Jacket", overshirt = { "Jumper_VNeck" } },
    { id = "athlete", told = "an athlete", skills = { Sprinting = { 3, 5 }, Fitness = { 2, 2 }, Nimble = { 1, 2 }, Blunt = { 0, 2 } },
        weapons = { { "BaseballBat", "Blunt" }, { "BaseballBat_Metal", "Blunt" } }, spare = { "KnifePocket" },
        shirt = { "Shirt_Baseball_KY", "Tshirt_DefaultTEXTURE_TINT" }, trousers = { "Trousers_WhiteTINT" }, shoes = { "Shoes_BlueTrainers", "Shoes_RedTrainers" }, bag = "Bag_BaseballBag", hat = { "Hat_Sweatband", "Hat_BaseballCap_Reverse" },
        shorts = { "Shorts_LongSport", "Shorts_LongSport_Red" }, guards = { "hockey", "baseball", "sport" } },
    { id = "burglar", told = "a burglar", skills = { Sneak = { 2, 4 }, Lightfoot = { 2, 4 }, Nimble = { 2, 3 }, Mechanics = { 0, 2 } },
        weapons = { { "Crowbar", "Blunt" }, { "MetalPipe", "SmallBlunt" } }, spare = { "SwitchKnife", "KnifeButterfly" },
        shirt = { "Tshirt_DefaultTEXTURE_TINT" }, trousers = { "Trousers_Black", "Trousers_Denim" }, shoes = { "Shoes_TrainerTINT", "Shoes_BlueTrainers" }, overshirt = { "HoodieDOWN_WhiteTINT" },
        bag = "Bag_BurglarBag", hat = { "Hat_Beany" }, face = { "Hat_BalaclavaFull" } },
}

-- What is found in any house
P.FOUND = {
    under = { "Vest_DefaultTEXTURE_TINT", "Tshirt_WhiteTINT", "Tshirt_DefaultTEXTURE_TINT" },
    light = { "Tshirt_DefaultTEXTURE_TINT", "Tshirt_PoloTINT", "Tshirt_PoloStripedTINT", "Tshirt_Rock", "Tshirt_Metal", "Tshirt_TieDye", "Tshirt_Indie",
        "Vest_DefaultTEXTURE_TINT", "Shirt_HawaiianRed", "Shirt_HawaiianTINT", "Shirt_Bowling_Blue", "Shirt_FormalWhite_ShortSleeveTINT" },
    shirt = { "Tshirt_DefaultTEXTURE_TINT", "Tshirt_WhiteLongSleeveTINT", "Shirt_Lumberjack_TINT", "Shirt_Lumberjack", "Shirt_Denim", "Shirt_FormalTINT",
        "Shirt_Workman", "Tshirt_PoloTINT", "Tshirt_Rock" },
    trousers = { "Trousers_DefaultTEXTURE_TINT", "Trousers_Denim", "Trousers_Denim", "Trousers_JeanBaggy", "Trousers", "Trousers_Sport", "Trousers_CamoGreen", "Dungarees" },
    shorts = { "Shorts_LongDenim", "Shorts_LongSport", "Shorts_CamoGreenLong", "Shorts_OliveDrabLong" },
    shoes = { "Shoes_TrainerTINT", "Shoes_BlueTrainers", "Shoes_HikingBoots", "Shoes_WorkBoots", "Shoes_Random", "Shoes_CowboyBoots" },
    sweater = { "Jumper_RoundNeck", "Jumper_PoloNeck", "Jumper_VNeck", "Jumper_DiamondPatternTINT", "HoodieDOWN_WhiteTINT", "HoodieDOWN_WhiteTINT" },
    jacket = { "Jacket_Black", "Jacket_Leather", "Jacket_LeatherBrown", "Jacket_Varsity", "Jacket_NavyBlue", "Jacket_WhiteTINT", "Jacket_HuntingCamo", "Jacket_ArmyOliveDrab" },
    leather = { "Jacket_Leather", "Jacket_LeatherBrown", "Jacket_LeatherBlack", "Jacket_Leather_Punk", "Jacket_CoatArmy" },
    coat = { "Jacket_PaddedDOWN", "Jacket_PaddedDOWN", "Jacket_Padded_HuntingCamoDOWN", "Jacket_CoatArmy", "Jacket_SheepSkin" },
    overvest = { "Vest_Leather", "Vest_Hunting_Khaki", "Vest_Hunting_Grey", "Vest_Trucker", "Vest_HighViz" },
    hat = { "Hat_BaseballCap", "Hat_BaseballCap_Reverse", "Hat_BaseballCapGreen", "Hat_Bandana", "Hat_BandanaTiedTINT", "Hat_BonnieHat", "Hat_BucketHat", "Hat_Cowboy", "Hat_SummerHat" },
    warmhat = { "Hat_WoolyHat", "Hat_WinterHat", "Hat_Beany", "Hat_HideHat" },
    gloves = { "Gloves_FingerlessGloves", "Gloves_FingerlessLeatherGloves", "Gloves_LeatherGloves", "Gloves_LeatherGlovesBrown", "Gloves_LeatherWrap", "Gloves_WhiteTINT" },
    scarf = { "Scarf_White", "Scarf_StripeBlueWhite", "Scarf_StripeRedWhite", "ShemaghScarf", "ShemaghScarf_Green" },
    face = { "Hat_BandanaMask", "Hat_BandanaMaskTINT", "Hat_RagBandanaMask", "Hat_DustMask" },
    warmface = { "Hat_BalaclavaFull", "Hat_BalaclavaFace" },
    eyes = { "Glasses_Sun", "Glasses_Aviators", "Glasses_SunCheap", "Glasses_Normal" },
    longjohns = { "LongJohns", "LongJohns_Bottoms" },
    rain = { "PonchoGreenDOWN", "PonchoYellowDOWN", "PonchoGarbageBagDOWN", "PonchoTarpDOWN" },
}

-- Against teeth: what people make themselves, and what they have found. In pairs, left and right
P.GUARDS = {
    magazine = { { "VambraceMagazine_Left", "VambraceMagazine_Right" }, { "VambraceMagazine_Left", "VambraceMagazine_Right" }, { "GreaveMagazine_Left", "GreaveMagazine_Right" }, { "Cuirass_Magazine" } },
    leather = { { "Vambrace_Leather_Left", "Vambrace_Leather_Right" }, { "ElbowPad_Left_Leather", "ElbowPad_Right_Leather" },
        { "Kneepad_Left_Leather", "Kneepad_Right_Leather" }, { "Gorget_LeatherWrap" }, { "Gorget_Leather" } },
    tool = { { "ElbowPad_Left_Workman", "ElbowPad_Right_Workman" }, { "Kneepad_Left_Workman", "Kneepad_Right_Workman" } },
    wood = { { "VambraceWood_Left", "VambraceWood_Right" }, { "GreaveWood_Left", "GreaveWood_Right" } },
    tire = { { "VambraceTire_Left", "VambraceTire_Right" }, { "GreaveTire_Left", "GreaveTire_Right" } },
    metal = { { "VambraceScrap_Left", "VambraceScrap_Right" }, { "Gorget_Metal" } },
    bone = { { "VambraceBone_Left", "VambraceBone_Right" }, { "Necklace_Choker_Bone" } },
    hide = { { "Hat_HideHat" }, { "Vambrace_Leather_Left", "Vambrace_Leather_Right" }, { "Gorget_LeatherWrap" } },
    riding = { { "Hat_CrashHelmet" }, { "Hat_BicycleHelmet" } },
    police = { { "Vambrace_BodyArmour_Left_Police", "Vambrace_BodyArmour_Right_Police" }, { "ThighBodyArmour_L_Police", "ThighBodyArmour_R_Police" } },
    army = { { "Vambrace_BodyArmour_Left_Army", "Vambrace_BodyArmour_Right_Army" }, { "GreaveBodyArmour_Left_Army", "GreaveBodyArmour_Right_Army" } },
    military = { { "ElbowPad_Left_Military", "ElbowPad_Right_Military" }, { "Kneepad_Left_Military", "Kneepad_Right_Military" } },
    hockey = { { "Hat_HockeyHelmet" }, { "IceHockeyNeckGuard" }, { "Gloves_IceHockeyGloves" }, { "ShinKneeGuard_L_IceHockey", "ShinKneeGuard_R_IceHockey" } },
    baseball = { { "Hat_BaseballHelmet" }, { "Vest_CatcherVest" }, { "ShinKneeGuard_L_Baseball", "ShinKneeGuard_R_Baseball" } },
    sport = { { "ElbowPad_Left_Sport", "ElbowPad_Right_Sport" }, { "Kneepad_Left_Sport", "Kneepad_Right_Sport" }, { "Shinpad_L", "Shinpad_R" } },
}
P.READING = { "Glasses_Reading", "Glasses_Normal" }
P.HANDY = { "magazine", "magazine", "leather", "leather", "tool", "sport", "riding", "tire" }
P.FOOD = { "BeefJerky", "GranolaBar", "Crackers", "DehydratedMeatStick", "Peanuts" }
P.CANS = { "TinnedBeans", "CannedChili", "CannedCorn", "CannedSardines", "TinnedSoup" }
P.KEEPSAKES = { "Photo", "Locket", "CardDeck", "Doll", "PhotoAlbum", "Necklace_SilverCrucifix" }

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
function P.skills(trade, year, weapon, age)
    local out = { Fitness = between(year.body), Strength = between(year.body) }
    local function add(skill, levels) out[skill] = math.max(0, math.min(10, (out[skill] or 0) + levels)) end
    for skill, range in pairs(trade.skills) do add(skill, between(range) + K.Age.schooled(age, trade.id, skill)) end
    for _, skill in ipairs(P.LEARNED) do add(skill, ZombRand(year.year + 1)) end
    add(weapon[2], between(year.level))
    return K.Age.body(age, out)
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
    -- Two jackets do not fit, and what comes off would be left in the pockets
    if not K.Dress.fits(body, item) then
        body:getInventory():Remove(item)
        return nil
    end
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

-- One kind of armour: both sides of it, or only one is left
local function guard(body, trade, year)
    local kind = P.GUARDS[one(trade.guards and chance(P.UNIFORM) and trade.guards or P.HANDY)]
    for _, name in ipairs(one(kind)) do
        if chance(85) then wear(body, name, year) end
    end
end

local function dress(body, trade, year, degrees, age)
    local function piece(kind, found)
        local own = trade[kind]
        return one(own and chance(P.UNIFORM) and own or P.FOUND[found or kind])
    end
    local frost, cold, chilly, cool, hot = degrees < P.FROST, degrees < P.COLD, degrees < P.CHILLY, degrees < P.COOL, degrees >= P.HOT
    wear(body, cold and "Socks_Heavy" or chilly and "Socks_Long" or "Socks_Ankle", year)
    if frost or cold and chance(40) then wear(body, one(P.FOUND.longjohns), year) end
    -- From the skin outwards. What does not go over the rest is left out (wear)
    -- (over overalls and dungarees no sweater fits, and over the first no coat)
    if trade.suit and not cool and chance(P.UNIFORM) then wear(body, one(trade.suit), year) end
    if not cold and hot and chance(70) then wear(body, one(P.FOUND.light), year) else wear(body, piece("shirt"), year) end
    if (cool and chance(60) or chance(20)) then wear(body, one(P.FOUND.under), year) end
    if hot and chance(35) then wear(body, piece("shorts"), year) end
    local trousers = piece("trousers")
    wear(body, cool and trousers == "Dungarees" and "Trousers_Denim" or trousers, year)
    wear(body, piece("shoes"), year)
    if cold or chilly and chance(65) or cool and chance(25) then wear(body, piece("overshirt", "sweater"), year) end
    if cool then
        local own = trade.jacket and chance(P.UNIFORM) and wear(body, trade.jacket, year)
        if not own then wear(body, one(cold and P.FOUND.coat or P.FOUND.jacket), year) end
    elseif chance(hot and year.leather / 2 or year.leather) then
        wear(body, one(P.FOUND.leather), year)
    end
    if trade.vest and chance(trade.vest[2]) then wear(body, trade.vest[1], year) end
    if chance(hot and 5 or 15) or trade.overvest and chance(30) then wear(body, piece("overvest"), year) end
    if cold then
        if chance(30) then wear(body, one(P.FOUND.warmface), year) end
        wear(body, one(P.FOUND.warmhat), year)
        wear(body, one(P.FOUND.scarf), year)
    end
    if cold or chance(year.gloves) then wear(body, one(P.FOUND.gloves), year) end
    -- Helmets before caps
    for _ = 1, between(year.guards) do guard(body, trade, year) end
    if not cold and chance(trade.hat and 50 or 35) then wear(body, piece("hat"), year) end
    if chilly and chance(30) then wear(body, one(P.FOUND.scarf), year) end
    if not cold and chance(15) then wear(body, piece("face"), year) end
    if age >= K.Age.GLASSES_FROM and chance(K.Age.GLASSES) then wear(body, one(P.READING), year)
    elseif chance(trade.eyes and 50 or hot and 25 or 8) then wear(body, piece("eyes"), year) end
end

-- What may lie in any wardrobe, for the debug window
function P.anyClothes()
    if chance(40) then return one(one(P.GUARDS[one(P.HANDY)])) end
    local kinds = { "sweater", "jacket", "leather", "coat", "shirt", "trousers", "warmhat", "gloves", "scarf", "overvest", "rain" }
    return one(P.FOUND[one(kinds)])
end

----- what it carries -----

local function wornBy(item, year)
    if not item then return nil end
    item:setCondition(math.max(1, math.floor(item:getConditionMax() * between(year.worn) / 100)))
    return item
end

local function pack(body, trade, year, weapon, degrees)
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
    for _, what in ipairs(trade.kit or {}) do
        if chance(60) then
            if what == "Bandage" then pockets:AddItem("Base." .. what) else put(what) end
        end
    end
    if chance(year.medicine) then put(one(P.MEDICINE)) end
    if chance(year.torch) then put("HandTorch") end
    if chance(60) then put("Lighter") end
    -- Nobody lives a year without boiling water or cleaning it
    if chance(40) then
        put("Pot")
        put("Magazine")
        put("Magazine")
    end
    if chance(15) then put("WaterPurificationTablets") end
    -- For a cold night, and for the rain (KinWastes/Dress)
    if bag and degrees >= P.COLD and chance(35) then put(one(P.FOUND.sweater)) end
    if bag and chance(20) then put(one(P.FOUND.rain)) end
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

local function tell(npc, degrees, looks, traits)
    local body = npc.body
    local trade, year = byId(P.TRADES, npc.past.trade), byId(P.YEARS, npc.past.year)
    local worn, on = {}, {}
    local list = body:getWornItems()
    for i = 0, list:size() - 1 do
        local item = list:getItemByIndex(i)
        worn[item] = true
        table.insert(on, item:getType())
    end
    K.log(string.format("%d years old, before all this I was %s; a year out here: %s. Skills: %s", npc.past.age, trade.told, year.told, P.best(body, 12)), npc)
    K.log(looks .. (#traits > 0 and "; " .. table.concat(traits, ", ") or ""), npc)
    K.log("I am " .. K.Road.describe(npc), npc)
    K.log(string.format("dressed for %.0f degrees: %s", degrees, table.concat(on, ", ")), npc)
    local bag = K.Gear.bag(body)
    local hand = body:getPrimaryHandItem()
    K.log(string.format("in my hands: %s; pockets: %s; bag: %s", hand and string.format("%s %d/%d, worth %.2f to me", hand:getType(), hand:getCondition(),
        hand:getConditionMax(), K.Loot.weaponValue(hand, body) or 0) or "nothing",
        things(body:getInventory(), function(item) return worn[item] or item == hand end), bag and things(bag:getInventory()) or "none"), npc)
end

----- from Npc.lua -----

-- A new body becomes a person. All but the first only for tests.
function P.make(npc, tradeId, yearId, age)
    local body = npc.body
    local trade, year = byId(P.TRADES, tradeId) or one(P.TRADES), byId(P.YEARS, yearId) or P.pickYear()
    age = age or K.Age.pick(trade.id)
    npc.past = { trade = trade.id, year = year.id, age = age, life = K.Road.pickLife() }
    local weapon, degrees = one(trade.weapons), P.temperature()
    teach(body, P.skills(trade, year, weapon, age))
    local traits = K.Age.traits(body, age)
    dress(body, trade, year, degrees, age)
    pack(body, trade, year, weapon, degrees)
    tell(npc, degrees, K.Age.look(npc), traits)
end
