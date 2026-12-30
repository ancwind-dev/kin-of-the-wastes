-- How old an NPC is, and what that does to it.
--   the body: the young run faster and get their breath back sooner, the old are slower and weaker;
--   the trade: one who has only just learned it knows less of it, one who did it for half a life knows more;
--   the nerve: the young think they can take more than they can, the old have seen enough to leave in time;
--   the looks: grey hair, how the hair is worn and what is left of it, the beard.
-- Skills, traits, hair and colours are the game's own: a player of that age could be made just the same.

require "KinWastes/Journal"

local K = KinWastes
local A = {
    TRAINED = 3,            -- years in the trade before it is learned ...
    MASTER = 25,            -- ... and before it holds no more secrets
    LEAST_BODY = 2,         -- nobody weaker than this got through a year out there
    GREY_YEARS = 25,        -- from the first grey hair to the last dark one
    BEARD_AHEAD = 4,        -- a beard goes grey so many years earlier
    BALD_FROM = 25, BALD_A_YEAR = 1.1,      -- from this age on, so many more of a hundred men with every year
    BEARD = 75,             -- so many of a hundred men have not shaved for long ...
    DOWN = 35,              -- ... and of those that hardly have a beard yet
    DOWN_AGE = 22,
    HAIRY = 70,             -- so many of a hundred men have hair on the chest
    GLASSES_FROM = 45, GLASSES = 30,
    STEP = 15, LAST = 70,   -- the debug window
}
K.Age = A

-- chance: how many of a hundred. nerve: what it trusts itself with, against somebody of middling age.
-- traits: { the game's name, how many of a hundred }
A.BANDS = {
    { id = "young", from = 18, to = 25, chance = 22, body = { Fitness = 1, Sprinting = 1 }, nerve = 1.08, traits = { { "FAST_HEALER", 35 }, { "FAST_LEARNER", 20 } } },
    { id = "adult", from = 26, to = 39, chance = 38, body = {}, nerve = 1, traits = {} },
    { id = "middle", from = 40, to = 54, chance = 28, body = { Fitness = -1 }, nerve = 0.97, traits = { { "SLOW_HEALER", 15 } } },
    { id = "old", from = 55, to = 70, chance = 12, body = { Fitness = -2, Strength = -1, Sprinting = -1 }, nerve = 0.92, traits = { { "SLOW_HEALER", 45 }, { "NEEDS_LESS_SLEEP", 40 } } },
}

-- From when to when somebody does this for a living
A.TRADES = {
    nurse = { 22, 70 }, police = { 22, 60 }, soldier = { 19, 50 }, teacher = { 23, 70 }, firefighter = { 20, 55 }, carpenter = { 19, 70 },
    mechanic = { 19, 70 }, hunter = { 20, 70 }, farmer = { 18, 70 }, cook = { 18, 70 }, athlete = { 18, 38 }, burglar = { 18, 55 },
}
-- Of the body, not of the trade: no years of practice add to these
A.BODILY = { Fitness = true, Strength = true, Sprinting = true, Nimble = true }

-- Natural colours of the game's own choice, of 255. dark: these go with a dark skin
A.COLOURS = {
    { id = "blond", 212, 171, 69 }, { id = "blond", 169, 133, 81 },
    { id = "light brown", 159, 108, 43 }, { id = "light brown", 146, 121, 89 },
    { id = "brown", 111, 87, 60 }, { id = "brown", 86, 67, 45 }, { id = "brown", 88, 53, 34 },
    { id = "dark brown", 56, 41, 27, dark = true }, { id = "dark brown", 56, 41, 27 },
    { id = "black", 27, 23, 22, dark = true }, { id = "black", 52, 49, 48, dark = true },
    { id = "red", 166, 93, 63 },
}
A.GREY = { 166, 163, 157 }
A.DARK_SKIN = 3             -- of the game's five, from 0

-- How hair is worn a year after the last hairdresser
A.HAIR = {
    men = {
        all = { "Messy", "MessyCurly", "Short", "Donny", "Mullet", "MulletCurly", "Fabian", "FabianCurly", "PonyTail", "CentreParting", "LeftParting", "RightParting",
            "CentrePartingLong", "Grungey", "GrungeyBehindEars", "ShortAfroCurly", "CrewCut" },
        young = { "MohawkShort", "MohawkFlat", "Spike", "Metal", "Cornrows", "Braids", "LongBraids", "FlatTop", "Grungey" },
        old = { "Messy", "Short", "GreasedBack", "LeftParting", "RightParting", "Donny", "PonyTail", "CrewCut" },
        thin = { "Recede", "Baldspot", "Picard", "Bald" },
    },
    women = {
        all = { "Long", "Long2", "Longcurly", "Long2curly", "PonyTail", "Bun", "BunCurly", "Back", "Bob", "BobCurly", "Kate", "KateCurly", "OverEye", "OverEyeCurly", "CentreParting",
            "CentrePartingLong", "LeftParting", "RightParting", "Grungey", "GrungeyParted", "GrungeyBehindEars", "Demi", "Braids" },
        young = { "MohawkShort", "Spike", "Cornrows", "LongBraids", "PonyTailBraids", "OverLeftEye", "Grungey02" },
        old = { "Bun", "BunCurly", "Bob", "BobCurly", "ShortCurly", "TopCurls", "Back", "Demi", "PonyTail" },
    },
}
A.BEARDS = {
    young = { "Chin", "Moustache", "Goatee" },
    all = { "Full", "Full", "Long", "LongScruffy", "LongScruffy", "BeardOnly", "Chops" },
}

local function chance(percent) return ZombRand(100) < percent end
local function one(list) return list[ZombRand(#list) + 1] end

----- how old -----

function A.band(age)
    for _, band in ipairs(A.BANDS) do if age <= band.to then return band end end
    return A.BANDS[#A.BANDS]
end

local function fits(trade, age)
    local span = A.TRADES[trade]
    return not span or age >= span[1] and age <= span[2]
end

-- As people are, but nobody has a trade that nobody of that age has
function A.pick(trade)
    for _ = 1, 40 do
        local left = ZombRand(100)
        for _, band in ipairs(A.BANDS) do
            left = left - band.chance
            if left < 0 then
                local age = ZombRand(band.from, band.to + 1)
                if fits(trade, age) then return age end
                break
            end
        end
    end
    return 30       -- fits them all
end

----- what it makes of it -----

-- Levels more or less of what the trade has taught
function A.schooled(age, trade, skill)
    local span = A.TRADES[trade]
    if not span or A.BODILY[skill] then return 0 end
    local years = age - span[1]
    return years < A.TRAINED and -1 or years >= A.MASTER and 1 or 0
end

-- On top of what the trade and the year have made of the body. levels: { skill = level }, is changed
function A.body(age, levels)
    for skill, more in pairs(A.band(age).body) do
        local least = (skill == "Fitness" or skill == "Strength") and A.LEAST_BODY or 0
        levels[skill] = math.max(least, math.min(10, (levels[skill] or 0) + more))
    end
    return levels
end

-- The game itself reads these from the body, and saves them with it
function A.traits(body, age)
    local got = {}
    for _, t in ipairs(A.band(age).traits) do
        if CharacterTrait[t[1]] and chance(t[2]) then
            body:getCharacterTraits():add(CharacterTrait[t[1]])
            table.insert(got, t[1])
        end
    end
    return got
end

-- For KinWastes/Tactics: how much it trusts itself with, and in words
function A.nerve(npc)
    local age = npc.past and npc.past.age
    if not age then return 1, nil end
    local band = A.band(age)
    return band.nerve, band.nerve ~= 1 and string.format("%d years old", age) or nil
end

----- looks -----

-- 0: not one grey hair yet, 1: not one other left
function A.grey(age, first)
    return math.max(0, math.min(1, (age - first) / A.GREY_YEARS))
end

local function tint(colour, grey)
    local function part(i) return (colour[i] + (A.GREY[i] - colour[i]) * grey) / 255 end
    return ImmutableColor.new(part(1), part(2), part(3), 1)
end

local function colourFor(visual)
    visual:getSkinTexture()     -- the game picks a skin only when asked for it
    local dark, list = visual:getSkinTextureIndex() >= A.DARK_SKIN, {}
    for i, colour in ipairs(A.COLOURS) do if not dark or colour.dark then table.insert(list, i) end end
    return one(list)
end

local function hairFor(female, age, bald)
    local kinds = female and A.HAIR.women or A.HAIR.men
    if not female and bald < (age - A.BALD_FROM) * A.BALD_A_YEAR then return one(kinds.thin) end
    local own = kinds[A.band(age).id]
    return one(own and chance(50) and own or kinds.all)
end

-- What stays with it for good is kept in its past: the colour it was born with, when it goes grey, whether it goes bald
function A.look(npc)
    local body, past = npc.body, npc.past
    local visual, female, age = body:getHumanVisual(), body:isFemale(), past.age
    past.colour = past.colour and A.COLOURS[past.colour] and past.colour or colourFor(visual)
    past.greys = past.greys or ZombRand(32, 49)
    past.bald = past.bald or ZombRand(100)
    local colour = A.COLOURS[past.colour]
    local grey = A.grey(age, past.greys)
    local hair, onHead = hairFor(female, age, past.bald), tint(colour, grey)
    visual:setHairModel(hair)
    visual:setHairColor(onHead)
    visual:setNaturalHairColor(onHead)
    local beard = ""
    if not female then
        local down = age < A.DOWN_AGE
        if chance(down and A.DOWN or A.BEARD) then beard = one(down and A.BEARDS.young or A.BEARDS.all) end
        local onChin = tint(colour, A.grey(age, past.greys - A.BEARD_AHEAD))
        visual:setBeardModel(beard)
        visual:setBeardColor(onChin)
        visual:setNaturalBeardColor(onChin)
        visual:setBodyHairIndex(age >= A.DOWN_AGE and chance(A.HAIRY) and 0 or -1)
    end
    body:resetModelNextFrame()
    return string.format("%s hair, %.0f%% grey, worn %s%s", colour.id, grey * 100, hair, beard ~= "" and ", beard " .. beard or "")
end

----- from outside -----

-- Somebody from before 0.0.43: it has looks already, and keeps them
function A.ensure(npc)
    local past = npc.past
    if not past or past.age then return end
    past.age = ZombRand(26, 38)     -- of these every trade has some
    K.log(string.format("my age was never written down: %d, from now on", past.age), npc)
end

-- For the debug window: so many years at once, and round again. The skills stay as they are.
function A.older(npc)
    if not npc.past then return end
    local age = (npc.past.age or 30) + A.STEP
    npc.past.age = age <= A.LAST and age or 20
    K.log(string.format("the player has made me %d: %s", npc.past.age, A.look(npc)), npc)
end
