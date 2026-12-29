-- A plan for the day. Up to 0.0.39 it went from one step to the next. Now, when it is light, it counts what it has:
--   what for    what runs out first: water, food, medicine and so on; with all it needs it moves on or stays at home;
--   where       a place it remembers, a shop it can tell by its front, or simply a house; and what else, if that comes to
--               nothing;
--   how long    walking and searching, in hours; it does not set out when it would get dark on the way, and somebody
--               with a home turns back in time;
--   before      it eats and drinks something, and waits in a storm if it can afford to.
-- In the evening it compares. It errs like people do: who has had a hard year counts well, others think that all goes
-- faster than it does, and shops promise more than they hold after a year. Both it learns from what came of it.
-- The plan only says where to and when. How is the matter of KinWastes/Loot, Memory and Road as before.
-- Kept in npc.known, so it is saved: texts, numbers and tables of them only.

require "KinWastes/Journal"
require "KinWastes/Loot"
require "KinWastes/Memory"

local K = KinWastes
local L = K.Loot
local Q = {
    SPEED = 1.6,            -- tiles in a second, with doors and a look round the corner
    SEARCH_S = 60,          -- seconds for a house
    MARGIN = 0.5,           -- to be under a roof so many hours before dark
    WAY = 30,               -- tiles to a house, when it does not know yet to which one
    FIRST = { bare = 0.6, steady = 0.8, hard = 1 },     -- how much of the time it takes they reckon with at first
    COUNT = { 0.5, 4 },     -- that factor at least and at most ...
    LEARN = 0.3,            -- ... and how much of it a single way changes
    LONGEST = 6,            -- hours: whoever was away longer has slept there or sat it out, that teaches nothing
    SIGN = 30,              -- a shop with what it wants may be so many tiles farther ...
    HOPE = { 0.2, 1.3 },    -- ... times what it has come to think of them
    WRONG = 0.7, RIGHT = 0.15,
    OTHER = 15,             -- going for something else than what the day is for: so many tiles worse
    TRIES = 3,              -- so many ways for nothing, then something else is tried
    STORM = 0.6,            -- rain or snow so heavy keeps it in ...
    STORM_H = 3,            -- ... for no longer than this
    AFFORD = 0.3,           -- ... and only with food and water for so many days
    HUNGER = 0.08, THIRST = 0.07,   -- before it goes out it eats and drinks when it is over this ...
    PACK_MS = 45000,        -- ... and that takes no longer than this
    SLEEP_H = 8,
    DAYS = 10,              -- so many days it can tell of
}
K.Plan = Q

-- What a player can tell from the street
local SIGNS = {
    food = { "grocery", "gigamart", "conveniencestore", "cornerstore", "generalstore", "zippeestore", "gasstore", "bakery", "butcher", "restaurantdining",
        "dinerkitchen", "spiffo_dining", "burgerdining", "pizzawhirled", "cafe", "cafeteria", "westerndining", "jayschicken_dining" },
    medicine = { "pharmacy", "medical", "medicaloffice", "hospitalroom", "dentist" },
    clothes = { "clothingstore", "departmentstore", "leatherclothesstore", "sportstore", "outdoorsupply", "armysurplus" },
    weapon = { "toolstore", "gunstore", "armysurplus", "sportstore", "gardenstore", "knifestore", "mechanic" },
    bag = { "sportstore", "outdoorsupply", "armysurplus", "departmentstore" },
    shoes = { "shoestore", "sportstore", "departmentstore", "armysurplus" },
    boards = { "toolstore", "gardenstore", "shed", "garagestorage", "storageunit", "barn", "farmstorage", "construction", "warehouse", "loggingfactory" },
}
SIGNS.water, SIGNS.bandage = SIGNS.food, SIGNS.medicine
SIGNS.hammer, SIGNS.nails = SIGNS.boards, SIGNS.boards
local SHOPS = {}
for kind, names in pairs(SIGNS) do
    SHOPS[kind] = {}
    for _, name in ipairs(names) do SHOPS[kind][name] = true end
end

local WORDS = { on = "to move on", home = "to stay at home", rest = "to get well", anything = "whatever turns up" }

local function hours()
    return getGameTime():getWorldAgeHours()
end

local function between(range, value)
    return math.max(range[1], math.min(range[2], value))
end

local function planOf(npc)
    return L.memory(npc).plan
end

----- the clock -----

local function sun()
    local season = getClimateManager():getSeason()
    return season:getDawn(), season:getDusk()
end

-- Hours of daylight left; 0 in the dark
function Q.light()
    local dawn, dusk = sun()
    local clock = getGameTime():getTimeOfDay()
    return clock >= dawn and clock < dusk and dusk - clock or 0
end

-- How it counts time: 1 is right as far as anybody can tell
local function count(npc)
    return L.memory(npc).count or Q.FIRST[npc.past and npc.past.year] or 1
end

local function trueTrip(tiles, search)
    return (tiles / Q.SPEED + (search and Q.SEARCH_S or 0)) / 3600 * 1440 / getGameTime():getMinutesPerDay()
end

-- How many hours it thinks it will take
function Q.trip(npc, tiles, search)
    return trueTrip(tiles, search) * count(npc)
end

-- Not long until dark: under a roof, whatever roof
function Q.evening()
    return Q.light() < 2 * Q.MARGIN
end

----- what it has -----

-- What somebody needs in a day: hunger, and litres. The game's own numbers are for a second of its time
local function daily()
    local g, asleep = ZomboidGlobals, Q.SLEEP_H * 3600
    local awake, less = 86400 - asleep, getSandboxOptions():getStatsDecreaseMultiplier()
    return math.max(0.01, (g.HungerIncrease * awake + g.HungerIncreaseWhileAsleep * asleep) * less),
        math.max(0.01, (g.ThirstIncrease * awake + g.ThirstSleepingIncrease * asleep) * less * K.Needs.THIRST_LITRES)
end

-- What it carries of that and what it has at home, if it has one
local function owns(s, kind)
    return s[kind] + (s.home and s.home[kind] or 0)
end

-- For how many days
function Q.days(s)
    local food, water = daily()
    return owns(s, "food") / food, owns(s, "water") / water
end

-- The lower, the sooner
local function urgency(npc, s, kind)
    local food, water = Q.days(s)
    local stats = npc.body:getStats()
    if kind == "water" then return water - stats:get(CharacterStat.THIRST) end
    if kind == "food" then return food - stats:get(CharacterStat.HUNGER) end
    if kind == "bandage" then return 0.2 + owns(s, "bandage") / L.WANT.bandage end
    return ({ medicine = 0.3, weapon = 0.5, clothes = 0.6, shoes = 0.7, bag = 1.5, hammer = 2.5, nails = 2.6, boards = 2.8 })[kind] or 2
end

local function amount(s, kind)
    if kind == "food" or kind == "water" or kind == "bandage" or kind == "boards" or kind == "nails" then return owns(s, kind) end
    return nil
end

local function state(s, kind)
    local food, water = Q.days(s)
    if kind == "food" then return string.format("food for %.1f days", food) end
    if kind == "water" then return string.format("water for %.1f days", water) end
    if kind == "bandage" then return owns(s, kind) .. " bandages" end
    if kind == "hammer" or kind == "nails" or kind == "boards" then
        return string.format("%d boards, %d nails and %s hammer", owns(s, "boards"), owns(s, "nails"), (s.hammer or s.home and s.home.hammer > 0) and "a" or "no")
    end
    return string.format("food for %.1f days, water for %.1f", food, water)
end

local function contains(list, what)
    for _, one in ipairs(list) do if one == what then return true end end
    return false
end

----- what for -----

local function aim(npc, s, need, plan)
    if npc.frail then return "rest" end
    if #need == 0 then return npc.past and npc.past.life == "settler" and "home" or "on" end
    local best, least
    for _, kind in ipairs(need) do
        local much = urgency(npc, s, kind)
        if not plan.given[kind] and (not best or much < least) then best, least = kind, much end
    end
    -- For the stores alone nobody goes on when it has given up the rest
    return best or s.home and #L.lacking(s) == 0 and "home" or "anything", least
end

-- It has what it needs, has given up looking for more today, and stays at home
function Q.stays(npc, s)
    local plan = planOf(npc)
    return s.home ~= nil and plan ~= nil and not plan.closed and plan.purpose == "home" and #L.lacking(s) == 0
end

local function word(purpose)
    return WORDS[purpose] or purpose
end

-- What the day is for, if that can be looked for
function Q.purpose(npc)
    local plan = planOf(npc)
    return plan and not plan.closed and not WORDS[plan.purpose] and plan.purpose or nil
end

-- For KinWastes/Loot: how much a house is worth more by its front, in tiles, and what it is. nil: nothing to look for
function Q.signs(npc)
    local purpose = Q.purpose(npc)
    local shops = purpose and SHOPS[purpose]
    if not shops then return nil end
    local hope = L.memory(npc).hope or 1
    return function(house)
        local rooms = house:getRooms()
        for i = 0, rooms:size() - 1 do
            local name = tostring(rooms:get(i):getName())
            if shops[name] then return Q.SIGN * hope, name end
        end
        return 0
    end
end

----- where to -----

-- The ways there are, the best first: { kind = "known" or "sign" or "house", cost, tiles, way or best }
local function ways(npc, s, need)
    local out, body, purpose = {}, npc.body, Q.purpose(npc)
    local way, gap = L.nextHouse(npc, nil, Q.signs(npc))
    if way then table.insert(out, { kind = way.sign and "sign" or "house", cost = gap, tiles = L.tiles(body, way.square), way = way }) end
    -- For a mere stock it does not go back anywhere
    -- (but for its stores it does)
    local lacking, best, cost = s.home and need or L.lacking(s), nil, nil
    if purpose and contains(lacking, purpose) then best, cost = K.Memory.best(npc, s, { purpose }) end
    if not best and #lacking > 0 then
        best, cost = K.Memory.best(npc, s, need)
        if best and purpose then cost = cost + Q.OTHER end
    end
    if best then table.insert(out, { kind = "known", cost = cost, tiles = L.tiles(body, best.square), best = best }) end
    table.sort(out, function(a, b) return a.cost < b.cost end)
    return out
end

local function told(w)
    if w.kind == "known" then return string.format("%s where I remember it, %.0f tiles", w.best.what, w.tiles) end
    if w.kind == "sign" then return string.format("a place with a sign, %s, %.0f tiles", w.way.sign, w.tiles) end
    return string.format("a house I have not been to, %.0f tiles", w.tiles)
end

-- What else there is, when it knows only houses
local function another(npc, first)
    local signs, id = Q.signs(npc), L.houseOf(first.way.square):getIDString()
    local way, gap = L.nextHouse(npc, nil, function(house)
        if house:getIDString() == id then return -1000, nil end
        if signs then return signs(house) end
        return 0, nil
    end)
    if not way or gap >= 900 then return nil end
    return { kind = way.sign and "sign" or "house", tiles = L.tiles(npc.body, way.square), way = way }
end

----- the plan -----

local function make(npc, s, need)
    local dawn, dusk = sun()
    local clock = getGameTime():getTimeOfDay()
    local rest = (dawn - clock + 24) % 24       -- (the Lua of the game keeps the sign of what is below zero)
    local plan = { made = hours(), till = hours() + (rest > 0.01 and rest or 24), given = {}, trips = 0, vain = 0, missed = 0, est = 0, took = 0 }
    L.memory(npc).plan = plan
    plan.purpose = aim(npc, s, need, plan)
    plan.had = amount(s, plan.purpose)
    local line = string.format("my plan for today: %s. I have %s", word(plan.purpose), state(s, plan.purpose))
    if Q.purpose(npc) or plan.purpose == "anything" then
        local list = ways(npc, s, need)
        if list[1] then
            local other = list[2] or list[1].way and another(npc, list[1])
            line = line .. string.format(". First: %s, about %.1f h", told(list[1]), Q.trip(npc, list[1].tiles, true))
                .. (other and ". If that comes to nothing: " .. told(other) or ". If that comes to nothing: on from there")
        else line = line .. ". I know no place for it yet" end
    end
    K.log(string.format("%s. It gets dark at %d:%02d", line, math.floor(dusk) % 24, math.floor(dusk % 1 * 60)), npc)
end

local function change(npc, s, plan, purpose, why)
    K.log(string.format("%s. Now: %s, I have %s", why, word(purpose), state(s, purpose)), npc)
    plan.purpose, plan.had, plan.missed = purpose, amount(s, purpose), 0
end

-- The day is over: what came of it?
local function close(npc, s, need)
    local known, plan = L.memory(npc), planOf(npc)
    plan.closed = true
    Q.back(npc, s, need)
    K.log(string.format("the day is over. It was: %s. I have %s. %d ways, %d for nothing%s", word(plan.purpose), state(s, nil), plan.trips, plan.vain,
        plan.took > 0 and string.format("; I had counted %.1f h for them, it took %.1f, so I count %.0f%% from now on", plan.est, plan.took, count(npc) * 100) or ""), npc)
    known.days = known.days or {}
    table.insert(known.days, { at = plan.made, purpose = plan.purpose, trips = plan.trips, vain = plan.vain, food = s.food, water = s.water,
        health = npc.body:getBodyDamage():getOverallBodyHealth() })
    if #known.days > Q.DAYS then table.remove(known.days, 1) end
end

-- Whenever it thinks about what to do next (KinWastes/Loot). s, need: what it has and what it looks for
function Q.think(npc, s, need)
    local known, plan = L.memory(npc), planOf(npc)
    if plan and hours() >= plan.till then
        if not plan.closed then close(npc, s, need) end
        known.plan, plan = nil, nil
    end
    if Q.light() == 0 then
        if plan and not plan.closed then close(npc, s, need) end
        return
    end
    if not plan then return make(npc, s, need) end
    if plan.closed then return end
    local best, least = aim(npc, s, need, plan)
    local now = plan.purpose
    if best == now then return end
    if best == "rest" then change(npc, s, plan, best, "I am in no state for that, " .. npc.frail)
    elseif now == "rest" then change(npc, s, plan, best, "well enough again")
    elseif WORDS[now] then change(npc, s, plan, best, "something else is more important")
    elseif not contains(need, now) then change(npc, s, plan, best, "enough of that for now, " .. now)
    elseif least and least < 0.25 and urgency(npc, s, now) - least > 0.5 then change(npc, s, plan, best, "that cannot wait") end
end

----- on the way -----

-- For KinWastes/Loot: where to now, or nil
function Q.choose(npc, s, need)
    return ways(npc, s, need)[1]
end

function Q.setOut(npc, s, kind, tiles)
    local plan = planOf(npc)
    if not plan or plan.closed then return end
    plan.trips = plan.trips + 1
    -- To move on is only the way
    local search = kind ~= "on"
    plan.trip = { at = hours(), kind = kind, est = Q.trip(npc, tiles, search), right = trueTrip(tiles, search), purpose = plan.purpose, had = amount(s, plan.purpose) }
end

function Q.arrived(npc)
    local plan = planOf(npc)
    if plan and plan.trip then plan.trip.arrived = true end
end

-- All is searched there, or it has turned back: was it worth it, and did it take as long as it thought?
function Q.back(npc, s, need)
    local known, plan = L.memory(npc), planOf(npc)
    local trip = plan and plan.trip
    if not trip then return end
    plan.trip = nil
    local took, out = hours() - trip.at, {}
    if trip.arrived and took > 0.02 and took <= Q.LONGEST then
        plan.est, plan.took = plan.est + trip.est, plan.took + took
        known.count = between(Q.COUNT, count(npc) * (1 - Q.LEARN) + took / trip.right * Q.LEARN)
        table.insert(out, string.format("that took %.1f h, I had counted %.1f", took, trip.est))
    end
    if not WORDS[trip.purpose] then
        local much = amount(s, trip.purpose)
        local good = not contains(need, trip.purpose) or much ~= nil and trip.had ~= nil and much > trip.had + 0.05
        if good then
            plan.missed = 0
            table.insert(out, "it was worth it, I have " .. state(s, trip.purpose))
        else
            plan.vain, plan.missed = plan.vain + 1, plan.missed + 1
            table.insert(out, trip.arrived and "nothing there for me: " .. trip.purpose or "I did not get there")
        end
        if trip.kind == "sign" and trip.arrived then
            known.hope = between(Q.HOPE, good and (known.hope or 1) + Q.RIGHT or (known.hope or 1) * Q.WRONG)
            table.insert(out, string.format("of such places I expect %.0f%% now", known.hope * 100))
        end
    end
    if #out > 0 then K.log(table.concat(out, "; "), npc) end
    if plan.missed >= Q.TRIES and plan.purpose == trip.purpose and not plan.closed and not L.desperate(npc.body) then
        plan.given[plan.purpose] = true
        change(npc, s, plan, (aim(npc, s, need, plan)), string.format("%d ways for nothing, I give that up for today: %s", plan.missed, plan.purpose))
    end
end

-- What keeps it in, beside the dark and those before the door (KinWastes/Road): why, and a word for it. home: on the way home
function Q.hindrance(npc, now, home)
    local body, stats = npc.body, npc.body:getStats()
    local light, trip = Q.light(), Q.trip(npc, Q.WAY, true)
    if not home and light < trip + Q.MARGIN then
        return string.format("it gets dark in %.1f h, and that would take %.1f: not today any more", light, trip), "late"
    end
    local plan = planOf(npc)
    if not plan or plan.closed then return nil end
    local s = L.stock(body)
    local food, water = Q.days(s)
    local sky = getClimateManager()
    if (sky:getIsThunderStorming() or sky:getPrecipitationIntensity() >= Q.STORM) and food >= Q.AFFORD and water >= Q.AFFORD then
        plan.storm = plan.storm or hours()
        if hours() - plan.storm < Q.STORM_H then return "in this weather I had better wait", "storm" end
    end
    if home or plan.packed then return nil end
    local hungry, thirsty = stats:get(CharacterStat.HUNGER) >= Q.HUNGER and s.food >= 0.1, stats:get(CharacterStat.THIRST) >= Q.THIRST and s.water >= 0.1
    npc.packing = npc.packing or now + Q.PACK_MS
    if (hungry or thirsty) and now < npc.packing then
        return "before I go I " .. (hungry and thirsty and "eat and drink" or hungry and "eat" or "drink") .. " something", "packing"
    end
    npc.packing, plan.packed = nil, true
    return nil
end

----- for the debug window -----

function Q.describe(npc)
    local plan = planOf(npc)
    if not plan then return "none, it is dark" end
    if plan.closed then return string.format("the day is over (%s), %d ways, %d for nothing", word(plan.purpose), plan.trips, plan.vain) end
    return string.format("%s; %d ways, %d for nothing; dark in %.1f h; counts %.0f%% of the time, expects %.0f%% of shops%s", word(plan.purpose), plan.trips, plan.vain,
        Q.light(), count(npc) * 100, (L.memory(npc).hope or 1) * 100, plan.trip and string.format("; on the way, about %.1f h", plan.trip.est) or "")
end

function Q.tell(npc)
    local s = L.stock(npc.body)
    K.log("plan: " .. Q.describe(npc) .. "; I have " .. state(s, nil), npc)
    for i, day in ipairs(L.memory(npc).days or {}) do
        K.log(string.format("  day %d of those I remember: %s; %d ways, %d for nothing; in the evening food %.0f%%, water %.1f l, health %.0f", i,
            word(day.purpose), day.trips, day.vain, day.food * 100, day.water, day.health), npc)
    end
end

function Q.anew(npc)
    L.memory(npc).plan, npc.lootAt = nil, nil
    K.log("told by the player to make a new plan", npc)
end
