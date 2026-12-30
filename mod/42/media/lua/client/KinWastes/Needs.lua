-- Hunger, thirst, breath and sleep. The game itself counts them for the body as it does for a player; here an NPC does
-- something about them, with a player's actions, times and refusals:
--   thirsty: it drinks at a tap close by, else from its bottle, and fills its bottles where there is clean water;
--   hungry: it eats what it carries, first what will spoil, and no more than it needs of it;
--   what is shut, dirty, dry or raw is made ready first: cans, tablets, soup, a pot on the fire or in the rain
--   (KinWastes/Kitchen);
--   out of breath: it sits down, on a chair if there is one in the room, and gets up again when it has recovered;
--   tired: it looks for a bed in the house, or for a house, or sits down where it is. It sleeps as long as a player would,
--   and like a player it cannot fall asleep in pain, in panic or with zombies about. In a bed it sleeps sitting, as a
--   player who has sat down on it does. The game has a way of lying down, too, but nothing in the game calls it, and it
--   is not finished: the body is not raised to the mattress when it is drawn, so the bed hides half of it and the rest
--   hangs in the air (seen in game, 0.0.19).
-- A sleeper notices nobody before they are very close (SleepingEvent.update has the same for players).

require "KinWastes/Journal"
require "KinWastes/Mend"
require "KinWastes/Gear"
require "KinWastes/Loot"
require "TimedActions/ISTimedActionQueue"

local K = KinWastes
local N = {
    -- Where the game's moodles begin (MoodleStat)
    THIRST = { 0.12, 0.25, 0.7, 0.84 },
    HUNGER = { 0.15, 0.25, 0.45, 0.7 },
    FATIGUE = { 0.6, 0.7, 0.8, 0.9 },
    BREATH = { 0.75, 0.5, 0.25, 0.1 },
    REST_AT = 0.5,          -- so little breath left: sit down ...
    REST_TILL = 0.95,       -- ... until there is so much
    NIGHT = { 22, 5 },      -- from this hour to that one ...
    NIGHT_FATIGUE = 0.4,    -- ... it goes to bed already when it is so tired
    FULL = 3,               -- having eaten so much (moodle), nobody can eat more
    SHARES = { 0.25, 0.5, 1 },  -- what a player's menu offers of one thing
    THIRST_LITRES = 2,      -- litres that still all thirst (ISTakeWaterAction)
    MOST_CAPACITY = 3,      -- nobody drinks from anything larger
    TAP_TILES = 8,          -- a tap this close is better than the bottle
    TAP_LITRES = 0.1,       -- less than this in it is nothing
    FILL_LITRES = 0.3,      -- so much room in a bottle is worth filling
    FILL_TILES = 12,        -- ... but not with several of them so close (seen in game, 0.0.44: its death)
    SEAT_TILES = 8,
    HOUSE_TILES = 28,       -- a house to sleep in may be this far
    WAKE_TILES = 3,         -- a zombie this close wakes a sleeper
    HURT = 2,               -- and so does losing this much health
    WAKE_MS = 3000,         -- the game wakes the body within this time
    LIE_MS = 2500,          -- on the bed, before the eyes shut
    GRACE_MS = 1000,        -- the body follows an action within this time
    LONGEST_MS = 60000,     -- no single thing here takes this long
    RISE_MS = 5000,         -- nor does getting up take this long
    LOOK_MS = 3000,
    TRIES = 2,              -- with one thing ...
    PAUSE_MS = 60000,       -- ... then something else for this long
}
K.Needs = N

local L, G = K.Loot, K.Gear
local DOWN = { ["sitonground"] = true, ["sitonground-sitting"] = true, ["sitonground-sitting-warmhands"] = true,
    ["sitonfurniture"] = true, ["onbed"] = true }

local function each(list, f)
    for i = 0, list:size() - 1 do f(list:get(i)) end
end

----- how it feels -----

local function feel(body)
    local stats = body:getStats()
    return { thirst = stats:get(CharacterStat.THIRST), hunger = stats:get(CharacterStat.HUNGER),
        fatigue = stats:get(CharacterStat.FATIGUE), breath = stats:get(CharacterStat.ENDURANCE) }
end

local function level(limits, value, falling)
    local n = 0
    for i, limit in ipairs(limits) do
        if (falling and value <= limit) or (not falling and value > limit) then n = i end
    end
    return n
end

function N.describe(npc)
    local s = feel(npc.body)
    local why = ""
    for _, line in pairs(npc.needTold or {}) do why = why .. "; " .. line end
    return string.format("thirst %.2f, hunger %.2f, tiredness %.2f, breath %.2f%s", s.thirst, s.hunger, s.fatigue, s.breath,
        npc.body:isAsleep() and ", asleep" or "") .. why
end

-- Every new moodle is written down, as the player at the screen would see it
local function watch(npc, s)
    local now = { thirst = level(N.THIRST, s.thirst), hunger = level(N.HUNGER, s.hunger),
        tiredness = level(N.FATIGUE, s.fatigue), breathless = level(N.BREATH, s.breath, true) }
    local before = npc.moods or {}
    for _, name in ipairs({ "thirst", "hunger", "tiredness", "breathless" }) do
        if now[name] ~= (before[name] or 0) then
            K.note(npc, string.format("%s %d -> %d of 4. %s", name, before[name] or 0, now[name], N.describe(npc)))
        end
    end
    npc.moods = now
end

local function moodle(body, kind)
    return body:getMoodles():getMoodleLevel(kind)
end

----- what there is -----

-- Everything it carries, in the pockets and in the bag
local function carried(body, f)
    each(body:getInventory():getItems(), f)
    local bag = G.bag(body)
    if bag then each(bag:getInventory():getItems(), f) end
end

local function failed(npc, thing, now)
    local till = npc.needFailed and npc.needFailed[thing]
    return till ~= nil and now < till
end

local function setFailed(npc, thing, now)
    npc.needFailed = npc.needFailed or {}
    npc.needFailed[thing] = now + N.PAUSE_MS
end

-- The smallest share of it that is enough
local function shareOf(whole, need)
    for _, share in ipairs(N.SHARES) do
        if whole * share >= need then return share end
    end
    return 1
end

-- What will spoil goes first, then what leaves the least over
local function pickFood(npc, now, hunger)
    local best, bestShare, bestCost
    if moodle(npc.body, MoodleType.FOOD_EATEN) >= N.FULL then return nil end
    carried(npc.body, function(item)
        if not instanceof(item, "Food") or not L.edible(item) or failed(npc, item, now) then return end
        local still = -item:getHungChange()
        local share = shareOf(still, hunger)
        local cost = math.abs(still * share - hunger)
        if item:getOffAgeMax() < 1000 then cost = cost - 1 end
        if not best or cost < bestCost then best, bestShare, bestCost = item, share, cost end
    end)
    return best, bestShare
end

-- Water before lemonade, the open bottle before the full one
local function pickDrink(npc, now, thirst)
    local best, bestShare, bestCost
    carried(npc.body, function(item)
        local fluid = L.litres(item)
        if not fluid or not L.drinkable(fluid) or fluid:getCapacity() > N.MOST_CAPACITY or failed(npc, item, now) then return end
        local cost = fluid:getAmount() + (fluid:getPrimaryFluid():isCategory(FluidCategory.Water) and 0 or 10)
        if not best or cost < bestCost then
            best, bestShare, bestCost = item, shareOf(fluid:getAmount(), thirst * N.THIRST_LITRES), cost
        end
    end)
    return best, bestShare
end

-- A bottle with room for water, and nothing else in it
local function pickBottle(npc, now)
    local best, bestRoom
    carried(npc.body, function(item)
        local fluid = item:getFluidContainer()
        if not fluid or not item:canStoreWater() or fluid:getCapacity() > N.MOST_CAPACITY or failed(npc, item, now) then return end
        if not fluid:isEmpty() and (fluid:isTainted() or not fluid:getPrimaryFluid():isCategory(FluidCategory.Water)) then return end
        local room = fluid:getCapacity() - fluid:getAmount()
        if room >= N.FILL_LITRES and (not best or room > bestRoom) then best, bestRoom = item, room end
    end)
    return best
end

-- Every square of the house it is in; outside, what it sees. wide: the yard, too
local function around(npc, f, wide)
    local here = npc.body:getCurrentSquare()
    local house = L.houseOf(here)
    if not house or not here:getRoom() then return L.inSight(npc.body, f) end
    each(house:getRooms(), function(room)
        if room:getIsoRoom() then each(room:getIsoRoom():getSquares(), f) end
    end)
    -- What stands in the yard it knows from the windows
    if not wide then return end
    for x = here:getX() - L.OUT_TILES, here:getX() + L.OUT_TILES do
        for y = here:getY() - L.OUT_TILES, here:getY() + L.OUT_TILES do
            local square = getCell():getGridSquare(x, y, 0)
            if square and not square:getRoom() then f(square) end
        end
    end
end

-- The best object of a kind around: worth(object) gives nil or what it is worse by, in tiles
local function search(npc, now, most, worth, wide)
    local body, best, bestCost = npc.body, nil, nil
    around(npc, function(square)
        local far = L.tiles(body, square)
        if far > most or (bestCost and far >= bestCost) or not L.leashed(square) then return end
        if npc.order.strict and not L.reaches(body, square) then return end
        each(square:getObjects(), function(object)
            local extra = not failed(npc, object, now) and worth(object)
            if extra and (not best or far + extra < bestCost) then best, bestCost = object, far + extra end
        end)
    end, wide)
    return best, bestCost
end

local function property(object, name)
    local properties = object:getProperties()
    return properties and properties:get(name) or nil
end

-- Clean water: nil for none, or what it is worse by than a tap, in tiles
function N.tapWorth(object)
    if instanceof(object, "IsoWorldInventoryObject") or instanceof(object, "IsoClothingWasher")
            or instanceof(object, "IsoClothingDryer") then return nil end
    if not object:hasWater() or object:isTaintedWater() or object:getFluidAmount() < N.TAP_LITRES then return nil end
    return property(object, "CustomName") == "Toilet" and 20 or 0
end

local function findTap(npc, now)
    return search(npc, now, N.HOUSE_TILES, N.tapWorth)
end

-- Somebody of ours has it already
local function taken(npc, object)
    if object:isFurnitureOccupied(npc.body) then return true end
    for _, other in ipairs(K.npcs) do
        local place = other ~= npc and not other.dead and other.need and other.need.place
        if place and place:getZ() == object:getZ() and math.abs(place:getX() - object:getX()) <= 1
                and math.abs(place:getY() - object:getY()) <= 1 then return true end
    end
    return false
end

local function findSeat(npc, now)
    local room = npc.body:getCurrentSquare():getRoom()
    return search(npc, now, N.SEAT_TILES, function(object)
        if instanceof(object, "IsoWorldInventoryObject") or object:getSquare():getRoom() ~= room then return nil end
        if SeatingManager.getInstance():getTilePositionCount(object) == 0 or taken(npc, object) then return nil end
        return 0
    end)
end

local function findBed(npc, now)
    return search(npc, now, N.HOUSE_TILES, function(object)
        local properties = object:getSprite() and object:getProperties()
        if not properties or not properties:has(IsoFlagType.bed) or taken(npc, object) then return nil end
        return properties:get("BedType") == "badBed" and 5 or 0
    end)
end

-- Outside at bedtime: the nearest house with nobody about, whatever is known of it; or only one of those
local function findShelter(npc, tried, only)
    local body, best, bestGap = npc.body, nil, nil
    local seen = {}
    local cx, cy = math.floor(body:getX()), math.floor(body:getY())
    for x = cx - N.HOUSE_TILES, cx + N.HOUSE_TILES, 4 do
        for y = cy - N.HOUSE_TILES, cy + N.HOUSE_TILES, 4 do
            local house = L.houseOf(getCell():getGridSquare(x, y, 0))
            local id = house and house:getIDString()
            if house and not seen[id] and not tried[id] and (not only or only[id]) then
                seen[id] = true
                each(house:getRooms(), function(room)
                    local square = room:getIsoRoom() and room:getZ() == 0 and room:getFreeSquare()
                    if not square or not square:getRoom() or not L.leashed(square) then return end
                    local worse, ban = K.Memory.peril(npc, square)
                    local gap = L.tiles(body, square) + worse
                    if (best and gap >= bestGap) or ban or L.feared(npc, square)
                            or KinNative.crowd(body, square:getX(), square:getY(), L.CROWD_TILES) >= L.crowd() then return end
                    best, bestGap = { square = square, id = id }, gap
                end)
            end
        end
    end
    return best
end
N.findShelter = findShelter

----- what to do about it -----

local function hour()
    return getGameTime():getTimeOfDay()
end

-- Why it wants to sleep, or nil
local function sleepy(s)
    if s.fatigue >= N.FATIGUE[1] then return string.format("I am tired, %.2f", s.fatigue) end
    if s.fatigue >= N.NIGHT_FATIGUE and (hour() >= N.NIGHT[1] or hour() < N.NIGHT[2]) then
        return string.format("it is night and I am rather tired, %.2f", s.fatigue)
    end
    return nil
end

-- What keeps a player awake keeps an NPC awake (ISWorldObjectContextMenu.onSleepWalkToComplete, doSleepOption)
local function sleepless(body, s)
    if body:getSleepingTabletEffect() >= 2000 then return nil end
    if moodle(body, MoodleType.PAIN) >= 2 and s.fatigue <= 0.85 then return "too much pain to sleep" end
    if moodle(body, MoodleType.PANIC) >= 1 then return "in panic nobody sleeps" end
    return nil
end

-- Said once, until it changes
local function tell(npc, kind, line)
    npc.needTold = npc.needTold or {}
    if npc.needTold[kind] == line then return end
    npc.needTold[kind] = line
    if line then K.log(line, npc) end
end

local function planDrink(npc, now, s)
    local item, share = pickDrink(npc, now, s.thirst)
    local tap, far = findTap(npc, now)
    if tap and (not item or far <= N.TAP_TILES) then
        return { kind = "drink", tap = tap, place = tap:getSquare(), stat = "thirst", state = "drinking",
            why = string.format("thirst %.2f, water %.0f tiles away", s.thirst, far) }
    end
    if item then
        return { kind = "drink", item = item, share = share, stat = "thirst", state = "drinking",
            why = string.format("thirst %.2f, %.0f%% of my %s", s.thirst, share * 100, item:getFullType()) }
    end
    return nil
end

local function planEat(npc, now, s)
    local item, share = pickFood(npc, now, s.hunger)
    if not item then return nil end
    return { kind = "eat", item = item, share = share, stat = "hunger", state = "eating",
        why = string.format("hunger %.2f, %.0f%% of my %s", s.hunger, share * 100, item:getFullType()) }
end

local function planFill(npc, now)
    if failed(npc, "fill", now) or L.stock(npc.body).water >= L.STOCK.water then return nil end
    if KinNative.crowd(npc.body, npc.body:getX(), npc.body:getY(), N.FILL_TILES) >= L.crowd() then return nil end
    local bottle = pickBottle(npc, now)
    local tap = bottle and findTap(npc, now)
    if not tap then
        setFailed(npc, "fill", now)
        return nil
    end
    return { kind = "fill", item = bottle, tap = tap, place = tap:getSquare(), state = "filling a bottle",
        why = "clean water for my " .. bottle:getFullType() }
end

local function planRest(npc, now, s)
    local seat = findSeat(npc, now)
    return { kind = "rest", seat = seat, place = seat and seat:getSquare(), step = seat and "seat" or "ground", state = "resting",
        why = string.format("breath %.2f, %s", s.breath, seat and "there is a seat" or "on the ground") }
end

local function planSleep(npc, now, s, why)
    local body = npc.body
    local no = sleepless(body, s)
    tell(npc, "sleep", no and "I should sleep, but " .. no or nil)
    if no then return nil end
    local bed = findBed(npc, now)
    if not bed and not npc.order.strict and not body:getCurrentSquare():getRoom() then
        npc.sheltersTried = npc.sheltersTried or {}
        local shelter = findShelter(npc, npc.sheltersTried)
        if shelter then return { kind = "shelter", square = shelter.square, id = shelter.id, why = why } end
    end
    return { kind = "sleep", bed = bed, place = bed and bed:getSquare(), step = bed and "bed" or "ground", state = "going to bed",
        why = why .. (bed and ", there is a bed" or ", no bed here") }
end

-- A mouthful out of the hand takes seconds: for that nobody has to be far away, only not close (seen in game, 0.0.17:
-- thirsty for a quarter of an hour because of one at 13 tiles)
local function quick(body, job)
    return (job.kind == "drink" or job.kind == "eat") and not job.place
        and KinNative.standing(body, L.NEAR_TILES) == 0 and KinNative.hunters(body, L.NEAR_TILES, false) == 0
end

local function plan(npc, now, s)
    local thirsty, hungry, C = level(N.THIRST, s.thirst), level(N.HUNGER, s.hunger), K.Kitchen
    -- About to go out for longer (KinWastes/Plan): not only when it has to
    if npc.packing then
        if s.thirst >= K.Plan.THIRST then thirsty = math.max(1, thirsty) end
        if s.hunger >= K.Plan.HUNGER then hungry = math.max(1, hungry) end
    end
    if thirsty == 0 then tell(npc, "thirst", nil) end
    if hungry == 0 then tell(npc, "hunger", nil) end
    if not sleepy(s) then tell(npc, "sleep", nil) end
    local pot = C.planPot(npc, now, thirsty)
    if pot then return pot end
    if thirsty > 0 then
        local job, missing = planDrink(npc, now, s), nil
        if not job then job, missing = C.planOpen(npc, now, "water", thirsty) end
        job = job or C.planWater(npc, now, s.thirst, thirsty)
        tell(npc, "thirst", not job and "thirsty, and " .. (missing or "nothing to drink here") or nil)
        if job then return job end
    end
    if hungry > 0 then
        local job, missing, why = planEat(npc, now, s), nil, nil
        -- Dry noodles only when they cannot be cooked
        if npc.cookFirst or (job and job.item:hasTag(ItemTag.DRIED_FOOD)) then job = C.planCook(npc, now, hungry) or job end
        if not job and moodle(npc.body, MoodleType.FOOD_EATEN) < N.FULL then
            job, missing = C.planOpen(npc, now, "food", hungry)
            if not job then job, why = C.planCook(npc, now, hungry) end
            missing = missing or why
        end
        tell(npc, "hunger", not job and "hungry, and " .. (missing or "nothing I can eat") or nil)
        if job then return job end
    end
    -- On the way somewhere only what cannot wait
    -- (and with no breath left every step costs more of it: seen in game, 0.0.27, from 0.76 to 0.14 on the way to a house)
    if npc.order.kind == "go" and not (npc.order.own and s.breath <= N.REST_AT) then return nil end
    if s.breath <= N.REST_AT and not failed(npc, "rest", now) then return planRest(npc, now, s) end
    local why = sleepy(s)
    if why and not failed(npc, "sleep", now) then
        local job = planSleep(npc, now, s, why)
        if job then return job end
    end
    local fill = planFill(npc, now)
    if fill or L.stock(npc.body).water >= L.WANT.water then return fill end
    return C.planWater(npc, now, s.thirst, thirsty)
end

----- doing it -----

local function begin(npc, act, step, action, now)
    local job = npc.need
    act.start(npc, action)
    job.step, job.action, job.since, job.over = step, npc.action, now, nil
    return true
end

local function drop(npc)
    npc.need, npc.needAt = nil, nil
end

-- It did not work: leave that thing alone for a while
local function giveUp(npc, now, thing, why)
    setFailed(npc, thing, now)
    K.log(string.format("PROBLEM %s came to nothing: %s", npc.need.state, why), npc)
    drop(npc)
    return false
end

-- Next to it, not across a corner if that can be helped
local function standBy(body, square)
    local best, bestGap
    for _, d in ipairs({ { 0, 1 }, { 1, 0 }, { 0, -1 }, { -1, 0 } }) do
        local s = getCell():getGridSquare(square:getX() + d[1], square:getY() + d[2], square:getZ())
        if s and s:isFree(false) and s:canReachTo(square) then
            local gap = L.tiles(body, s)
            if not best or gap < bestGap then best, bestGap = s, gap end
        end
    end
    return best or L.standAt(body, square)
end

-- nil: it stands there; true: on the way; false: no way
local function approach(npc, now, act, square)
    local body, job = npc.body, npc.need
    if job.walks and L.reaches(body, square) then return nil end
    local goal = standBy(body, square)
    if goal and goal == body:getCurrentSquare() then return nil end
    job.walks = (job.walks or 0) + 1
    if not goal or job.walks > N.TRIES then return false end
    act.walk(npc, goal)
    job.step, job.action, job.since, job.over = "walk", npc.action, now, nil
    return true
end

-- Out of the bag first: nobody eats from a bag on the back. nil: it is in the pockets
local function fetch(npc, now, act, item)
    local body, job = npc.body, npc.need
    local pockets, bag = body:getInventory(), G.bag(body)
    if pockets:contains(item) then return nil end
    job.fetches = job.fetches or {}
    job.fetches[item] = (job.fetches[item] or 0) + 1
    if job.fetches[item] > N.TRIES or not bag or not bag:getInventory():contains(item) then return false end
    return begin(npc, act, "fetch", G.Take:new(body, item, bag:getInventory(), pockets), now)
end

-- Eating, drinking, filling: what was gained by it?
local function gained(npc, now)
    local job, item = npc.need, npc.need.item
    if job.kind == "fill" then
        local litres = item:getFluidContainer():getAmount()
        if litres <= job.before then return giveUp(npc, now, job.tap, "no water came") end
        K.log(string.format("filled %s: %.1f -> %.1f l", item:getFullType(), job.before, litres), npc)
    else
        local after = feel(npc.body)[job.stat]
        -- Drunk already, while the last sip was still going on: nothing is wrong (three times in 0.0.30)
        if after >= job.before and after <= 0.01 then
            K.note(npc, "no " .. job.stat .. " any more")
            drop(npc)
            return false
        end
        -- The last of it went down as it took the bottle out: the game lets a body sip by itself (seen in game, 0.0.32)
        if after >= job.before and job.kind == "drink" and item and not L.litres(item) then
            K.note(npc, "the bottle is empty by now")
            drop(npc)
            return false
        end
        if after >= job.before then return giveUp(npc, now, job.tap or item, job.stat .. " is still " .. string.format("%.2f", after)) end
        local what = job.tap and "from the tap" or string.format("%.0f%% of %s", job.share * 100, item:getFullType())
        K.log(string.format("%s %s in %.1f s: %s %.2f -> %.2f", job.kind == "eat" and "ate" or "drank", what,
            (now - job.since) / 1000, job.stat, job.before, after), npc)
    end
    drop(npc)
    return false
end

local function consume(npc, now, act)
    local body, job = npc.body, npc.need
    if job.step == "use" then return gained(npc, now) end
    if job.item then
        local way = fetch(npc, now, act, job.item)
        if way == false then return giveUp(npc, now, job.item, "I cannot get it out of the bag") end
        if way then return true end
    end
    if job.tap then
        local way = approach(npc, now, act, job.place)
        if way == false then return giveUp(npc, now, job.tap, "I cannot get to it") end
        if way then return true end
    end
    if job.kind == "fill" then
        job.before = job.item:getFluidContainer():getAmount()
    else
        job.before = feel(body)[job.stat]
    end
    local action
    if job.tap then
        action = ISTakeWaterAction:new(body, job.item, job.tap, job.tap:isTaintedWater())
    elseif job.kind == "eat" then
        action = ISEatFoodAction:new(body, job.item, job.share)
    else
        action = ISDrinkFluidAction:new(body, job.item, job.share)
    end
    return begin(npc, act, "use", action, now)
end

-- Sitting down: from the best place to the plainest one
local function settle(npc, now, act)
    local body, job = npc.body, npc.need
    local step = job.step
    -- The action is over, the body may be a moment behind
    if step == "sit" or step == "squat" then
        job.over = job.over or now
        if now - job.over < N.GRACE_MS then return true end
    end
    if step == "bed" then
        if SeatingManager.getInstance():getTilePositionCount(job.bed) > 0 then
            job.seat, step = job.bed, "seat"
        else
            K.note(npc, "not a bed one can sit down on, sleeping beside it")
        end
    end
    if step == "seat" then
        return begin(npc, act, "path", ISPathFindAction:pathToSitOnFurniture(body, job.seat, true), now)
    elseif step == "path" and job.action.goalFurnitureObject then
        -- Which side of the bed it is, the way has decided
        if job.bed then job.bed = job.action.goalFurnitureObject end
        return begin(npc, act, "sit", ISRestAction:new(body, job.action.goalFurnitureObject, true), now)
    elseif step == "path" or step == "sit" then
        K.note(npc, job.bed and "I cannot sit down on the bed, sleeping beside it" or "I cannot sit there, the ground will do")
        if not job.bed then setFailed(npc, job.seat, now) end
    elseif step == "squat" then
        return giveUp(npc, now, job.kind, "I cannot even sit down, body " .. tostring(npc.bodyState))
    end
    if job.bed then
        local way = approach(npc, now, act, job.place)
        if way then return true end
        if way == false then
            K.note(npc, "I cannot get to the bed")
            setFailed(npc, job.bed, now)
            job.bed, job.place = nil, nil
        end
    end
    return begin(npc, act, "squat", ISSitOnGround:new(body, job.bed), now)
end

local function work(npc, now, act)
    local job = npc.need
    if job.action and npc.action ~= job.action then
        K.note(npc, "disturbed while " .. job.state .. ", thinking again")
        drop(npc)
        return false
    end
    if job.action and act.busy(npc) then
        if now - job.since < N.LONGEST_MS then return true end
        act.halt(npc)
        return giveUp(npc, now, job.item or job.tap or job.seat or job.bed or job.kind, "it takes for ever, step " .. job.step)
    end
    act.setAim(npc, false, now)
    if act.settling(npc, now) then
        act.halt(npc)
        job.action = nil
        return true
    end
    KinNative.run(npc.body, false)
    act.setState(npc, job.state, job.why)
    if job.kind == "rest" or job.kind == "sleep" then return settle(npc, now, act) end
    if K.Kitchen.DOES[job.kind] then return K.Kitchen.DOES[job.kind](npc, now, act) end
    return consume(npc, now, act)
end

-- For KinWastes/Kitchen
N.carried, N.failed, N.setFailed, N.search, N.shareOf, N.findTap = carried, failed, setFailed, search, shareOf, findTap
N.begin, N.drop, N.giveUp, N.approach, N.fetch = begin, drop, giveUp, approach, fetch

----- sitting, lying, asleep -----

-- As long as a player would (ISWorldObjectContextMenu.onSleepWalkToComplete), without the screen going dark
local function fallAsleep(npc, now)
    local body, job = npc.body, npc.need
    local fatigue = feel(body).fatigue
    local bed = job.bed
    local quality = ISWorldObjectContextMenu.getBedQuality(body, bed)
    local hours = ZombRand(fatigue * 10, fatigue * 13) + 1
    if quality:find("^goodBed") then hours = hours - 1 end
    if quality:find("^badBed") then hours = hours + 1 end
    if quality:find("^floor") then hours = hours * 0.7 end
    if body:hasTrait(CharacterTrait.INSOMNIAC) then hours = hours * 0.5 end
    if body:hasTrait(CharacterTrait.NEEDS_LESS_SLEEP) then hours = hours * 0.75 end
    if body:hasTrait(CharacterTrait.NEEDS_MORE_SLEEP) then hours = hours * 1.18 end
    hours = math.max(3, math.min(16, hours))
    local till = (hour() + hours) % 24
    body:setBed(bed)
    body:setBedType(quality)
    body:setForceWakeUpTime(till)
    body:setAsleepTime(0)
    body:setAsleep(true)
    getSleepingEvent():setPlayerFallAsleep(body, hours)
    job.step, job.fatigue, job.quality = "asleep", fatigue, quality
    job.sleptAt = getGameTime():getWorldAgeHours()
    job.till, job.health = job.sleptAt + hours, body:getBodyDamage():getOverallBodyHealth()
    npc.state = "asleep"
    K.log(string.format("asleep on %s, body %s, for %.1f h until %.1f o'clock, tiredness %.2f", quality, tostring(npc.bodyState), hours, till, fatigue), npc)
end

local function awake(npc)
    local body, job = npc.body, npc.need
    -- The game writes this down for players at the screen only
    body:setLastHourSleeped(math.floor(body:getHoursSurvived()))
    K.log(string.format("woke after %.1f h: %s. Tiredness %.2f -> %.2f", getGameTime():getWorldAgeHours() - job.sleptAt,
        job.woken or "slept enough", job.fatigue, feel(body).fatigue), npc)
    job.step = "woke"
end

-- What makes somebody who sits or lies get up at once, or nil
local function alarm(npc)
    local body, job = npc.body, npc.need
    if npc.order.kind == "go" then return "an order" end
    if not job then return "there is something else to do" end
    if npc.rings then return "a house alarm rings" end
    if body:isAsleep() then
        if KinNative.standing(body, N.WAKE_TILES) > 0 then return "a zombie is very close" end
        local health = body:getBodyDamage():getOverallBodyHealth()
        if job.health and health < job.health - N.HURT then return "it hurts" end
        job.health = health
        return nil
    end
    if not L.safe(body) or KinNative.nearestZombie(body, K.Npc.FIGHT_TILES) then
        return "zombies. " .. KinNative.threats(body, K.Npc.NOTICE_TILES)
    end
    return nil
end

local function sleep(npc, now, why)
    local body, job = npc.body, npc.need
    local over = job and job.till and getGameTime():getWorldAgeHours() > job.till + 0.5
    if over then why = why or "PROBLEM overslept" end
    if not why then return end
    if not npc.wakeAt then
        npc.wakeAt = now
        if job then job.woken = why end
        K.note(npc, "waking up: " .. why)
        if why == "a zombie is very close" then     -- the fright SleepingEvent.update gives a player
            body:getStats():add(CharacterStat.PANIC, 70)
            body:getStats():add(CharacterStat.STRESS, 0.5)
        end
        body:forceAwake()
    elseif now - npc.wakeAt > N.WAKE_MS then
        K.log("PROBLEM the game did not wake the body, doing it myself", npc)
        body:setAsleep(false)
    end
end

local function rise(npc, now, act, why)
    if not npc.rising then
        npc.rising = now
        act.halt(npc)
        act.setState(npc, "getting up", why)
    elseif now - npc.rising > N.RISE_MS and not npc.riseTold then
        npc.riseTold = true
        K.log("PROBLEM cannot get up, body " .. tostring(npc.bodyState), npc)
    end
    npc.body:setVariable("forceGetUp", true)
end

-- Before anything else, the fight included: somebody asleep or sitting cannot do anything before getting up.
-- True: this moment is taken.
function N.guard(npc, now, act)
    local body, job = npc.body, npc.need
    if body:isAsleep() then
        sleep(npc, now, alarm(npc))
        return true
    end
    npc.wakeAt = nil
    if job and job.step == "asleep" then awake(npc) end
    if not DOWN[npc.bodyState] then
        -- The game gets a body up by itself, too, when it sees a zombie from its chair
        if npc.bodyState == "getup" and (npc.rising or (job and job.down)) then return true end
        npc.rising, npc.riseTold = nil, nil
        if job and (job.step == "woke" or job.down) then drop(npc) end
        return false
    end
    local why = alarm(npc)
    if npc.rising or why then
        rise(npc, now, act, why)
        return true
    end
    if act.busy(npc) and npc.action == job.action then return true end
    -- A dirty bandage can wait until it has rested; in 0.0.17 it got up for every one
    if K.Mend.urgent(body) and K.Mend.think(npc, now, act, false) then return true end
    job.down = job.down or now
    local s = feel(body)
    watch(npc, s)
    if job.step == "woke" then
        rise(npc, now, act, "a new day")
    elseif job.kind == "rest" then
        act.setState(npc, "resting", job.why)
        -- Whoever sits only to pass the time gets up when something is lacking
        local lacks = level(N.THIRST, s.thirst) + level(N.HUNGER, s.hunger) + (sleepy(s) and 1 or 0)
        job.lacked = job.lacked or lacks
        if lacks > job.lacked then job.least = 0 end
        if s.breath >= N.REST_TILL and now - job.down >= (job.least or 0) then
            K.log(string.format("rested for %.0f s, breath %.2f", (now - job.down) / 1000, s.breath), npc)
            rise(npc, now, act, job.least and job.least > 0 and "rested enough" or "I have my breath back")
        end
    elseif job.kind == "sleep" then
        if now - job.down >= N.LIE_MS then
            local no = sleepless(body, s)
            if no then
                K.log("cannot fall asleep: " .. no, npc)
                setFailed(npc, "sleep", now)
                rise(npc, now, act, no)
            else
                fallAsleep(npc, now)
            end
        end
    end
    return true
end

-- True while it is busy with that. act comes from Npc.lua.
function N.think(npc, now, act)
    local body, order = npc.body, npc.order
    if npc.need then
        if L.safe(body) or quick(body, npc.need) then return work(npc, now, act) end
        K.note(npc, npc.need.state .. " has to wait, somebody is close. " .. KinNative.threats(body, K.Npc.NOTICE_TILES))
        drop(npc)
        return false
    end
    -- Doors and curtains before it lies down
    if npc.shutting and npc.shutting.sleep then
        if K.Road.shutIn(npc, now, act, true) then return true end
        npc.needAt = nil
    end
    if npc.needAt and now < npc.needAt then return false end
    local s = feel(body)
    watch(npc, s)
    local urgent = level(N.THIRST, s.thirst) >= 2 or level(N.HUNGER, s.hunger) >= 2
    -- A player's order comes first; its own way it interrupts only when it must; and it does not leave off with a hand
    -- in the cupboard
    local gasping = order.own and not order.hurry and s.breath <= N.REST_AT and not failed(npc, "rest", now)
    if order.kind == "go" and not (order.own and urgent) and not gasping then return false end
    if npc.aside or npc.entry or ((npc.loot or npc.gear) and not urgent) then return false end
    npc.needAt = now + N.LOOK_MS
    local safe = L.safe(body)
    if not safe and not urgent then return false end
    local job = plan(npc, now, s)
    if not job or not (safe or quick(body, job)) then return false end
    if job.tap then K.Memory.found(npc, job.tap) end
    npc.heading = nil
    L.drop(npc)
    if job.kind == "shelter" then
        npc.sheltersTried[job.id] = true
        return act.goTo(npc, job.square, job.why .. ", but not out here: into that house")
    end
    if order.kind == "go" then
        -- The house it was going to is as good as before
        if npc.denGoal and npc.dens then npc.dens[npc.denGoal] = nil end
        npc.denGoal = nil
        K.Npc.rest(npc)
    end
    if job.kind == "sleep" and not order.strict and K.Road.shutIn(npc, now, act, true) then return true end
    npc.need = job
    K.log(job.state .. ": " .. job.why, npc)
    return work(npc, now, act)
end

-- Sit down for at least so long, and until it has its breath back (KinWastes/Leisure). False: not now
function N.sit(npc, now, act, why, least)
    if npc.need or failed(npc, "rest", now) then return false end
    local job = planRest(npc, now, feel(npc.body))
    job.why, job.least = why .. (job.seat and ", there is a seat" or ", on the ground"), least
    npc.need = job
    K.log(job.state .. ": " .. job.why, npc)
    return work(npc, now, act)
end

----- for the debug window -----

function N.set(npc, stats)
    if npc.dead then return end
    for name, value in pairs(stats) do npc.body:getStats():set(CharacterStat[name], value) end
    npc.needAt = nil
    K.log("changed by the player: " .. N.describe(npc), npc)
end
