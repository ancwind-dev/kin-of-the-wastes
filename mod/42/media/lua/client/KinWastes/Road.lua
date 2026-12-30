-- On the road. Most of them have no home: a wanderer stops in a house for a few hours, shuts itself in, rests, and goes on
-- to a house it has not been to, more or less the same way as before. A few settle: the house where they first had all
-- they need is their home, and they come back to it from every search.
--   setting out   not out of breath, not at night, not into those who stand about the house; thirst and hunger do not
--                 wait for the day;
--   shutting in   doors to the outside before it rests; for the night and for sleep the curtains of the room, too. That
--                 are the game's own actions, one after the other, on foot.
-- The road ends where the loaded world does (KinWastes/Loot, LEASH): so far from the player and no farther.

require "KinWastes/Journal"
require "KinWastes/Loot"
require "TimedActions/ISOpenCloseDoor"
require "TimedActions/ISOpenCloseCurtain"

local K = KinWastes
local R = {
    SETTLERS = 10,          -- so many of a hundred have a home
    HOURS = { 1, 3 },       -- a wanderer stays in one house so long, in hours of the game
    STAGE = 30,             -- a stage of the road is about so many tiles ...
    TURN = 15,              -- ... and turning round is worth so many tiles more or less
    QUIET_TILES = 12,       -- a crowd so close to the house: it does not go out ...
    QUIET_MS = 180000,      -- ... for so long, but not for ever
    WAIT_MS = 3000,         -- something keeps it in: look again after this long
    HOME_MS = 120000,       -- it did not get home: again after this long
    EDGE = 6,               -- its home may be as far from the player as the loaded world goes, but for so many tiles
    DOOR_TILES = 20,        -- a door farther away than this is not worth the way
    SCAN_MS = 10000,        -- looking round for what is open
    TRIES = 2,
}
K.Road = R

local L = K.Loot
local SIDES = { { 0, -1 }, { 1, 0 }, { 0, 1 }, { -1, 0 } }

-- Those of older saves are wanderers
local function settler(npc)
    return npc.past ~= nil and npc.past.life == "settler"
end

function R.pickLife()
    return ZombRand(100) >= 100 - R.SETTLERS and "settler" or "wanderer"
end

local function hours()
    return getGameTime():getWorldAgeHours()
end

local function dark()
    local season, hour = getClimateManager():getSeason(), getGameTime():getTimeOfDay()
    return hour < season:getDawn() or hour >= season:getDusk()
end

-- The house it is in, or nil under the open sky
local function inside(npc)
    local here = npc.body:getCurrentSquare()
    return here and here:getRoom() and L.houseOf(here) or nil
end

local function desperate(body)
    for name, most in pairs(L.DESPERATE) do
        if body:getStats():get(CharacterStat[name]) >= most then return true end
    end
    return false
end

----- setting out -----

-- What keeps it from leaving for another house now, and a word for that kind of reason
local function hindrance(npc, now, home)
    local body, house = npc.body, inside(npc)
    local breath = body:getStats():get(CharacterStat.ENDURANCE)
    -- Those it ran from may still come, and the first steps would be taken out of breath: that first
    if breath < L.BREATH then
        if npc.ranAt and now - npc.ranAt < L.FEAR_MS then
            return string.format("I have run, breath %.2f: first I get it back, then on", breath), "ran " .. npc.ranAt
        end
        if house then return string.format("breath %.2f: first I get it back, then on", breath), "breath" end
    end
    if not house or desperate(body) then
        npc.besetAt = nil
        return nil
    end
    if dark() then return "it is dark out there: on when it is day", "dark" end
    local why, kind = K.Plan.hindrance(npc, now, home)
    if why then return why, kind end
    if KinNative.crowd(body, body:getX(), body:getY(), R.QUIET_TILES) < L.crowd() then
        npc.besetAt = nil
        return nil
    end
    npc.besetAt = npc.besetAt or now
    if now - npc.besetAt >= R.QUIET_MS then return nil end
    return "too many stand about the house: I wait until they are gone", "beset"
end

-- True when it had better stay where it is for now. home: it is about to go home
function R.notYet(npc, now, home)
    local why, kind = hindrance(npc, now, home)
    if why then
        npc.lootAt = now + R.WAIT_MS
        if npc.notYet ~= kind then K.log(why, npc) end
    end
    npc.notYet = kind
    return why ~= nil
end

-- What a house is worth as the next stage: the lower the better
local function stage(npc)
    local body, bearing = npc.body, L.memory(npc).bearing
    return function(square)
        local dx, dy = square:getX() - body:getX(), square:getY() - body:getY()
        local far = math.sqrt(dx * dx + dy * dy)
        local ahead = bearing and far > 0 and (dx * bearing.x + dy * bearing.y) / far or 0
        return math.abs(far - R.STAGE) - R.TURN * ahead
    end
end

-- Has it a home, and must it turn back now to be there before dark?
function R.homeTime(npc)
    local home, house = settler(npc) and L.memory(npc).home, inside(npc)
    if not home or house and house:getIDString() == home.id then return false end
    local dx, dy = home.x - npc.body:getX(), home.y - npc.body:getY()
    return K.Plan.light() < K.Plan.trip(npc, math.sqrt(dx * dx + dy * dy)) + 2 * K.Plan.MARGIN
end

-- Can it walk home from here? For that it goes farther from the player than for anything else. (Seen in game, 0.0.44: ten
-- hours on the floor of a strange cellar, its home 26 tiles away, and the player 60 on the other side)
local function homeSquare(npc)
    local home = settler(npc) and L.memory(npc).home
    local square = home and getCell():getGridSquare(home.x, home.y, home.z)
    return square and L.tiles(getSpecificPlayer(0), square) <= math.max(L.LEASH, K.Npc.FAR_TILES - R.EDGE) and square or nil
end

-- At home, or able to get there
function R.homeInReach(npc)
    local home, house = settler(npc) and L.memory(npc).home, inside(npc)
    return not home or house and house:getIDString() == home.id or homeSquare(npc) ~= nil
end

-- Home, if it has one and is not there
function R.homeward(npc, now, act)
    local home, house = settler(npc) and L.memory(npc).home, inside(npc)
    if not home or (house and house:getIDString() == home.id) or (npc.homeAt and now < npc.homeAt) then return false end
    local square = homeSquare(npc)
    if npc.frail or npc.pot or not square or L.feared(npc, square) or R.notYet(npc, now, true) then return false end
    npc.homeAt = now + R.HOME_MS
    return act.goTo(npc, square, "home", true)
end

-- It has all it needs. act comes from Npc.lua.
function R.onward(npc, now, act)
    local body, known, house = npc.body, L.memory(npc), inside(npc)
    if settler(npc) then
        if house and not known.home then
            known.home = { id = house:getIDString(), x = math.floor(body:getX()), y = math.floor(body:getY()), z = math.floor(body:getZ()) }
            K.log(string.format("this house shall be my home, %d,%d", known.home.x, known.home.y), npc)
        end
        return R.homeward(npc, now, act)
    end
    if house then
        local id, camp = house:getIDString(), known.camp
        known.been[id] = true
        if not camp or camp.id ~= id then
            local stay = R.HOURS[1] + ZombRand((R.HOURS[2] - R.HOURS[1]) * 10 + 1) / 10
            camp = { id = id, till = hours() + stay }
            known.camp, npc.roadTold = camp, nil
            K.log(string.format("I stop here for %.1f hours, then on", stay), npc)
        end
        if hours() < camp.till then return false end
    end
    if npc.frail or npc.pot or R.notYet(npc, now) then return false end
    local x, y = body:getX(), body:getY()
    local way = L.travel(npc, act, stage(npc), "on the road again, to a house I have not been to")
    if way then
        local dx, dy = way.square:getX() - x, way.square:getY() - y
        local far = math.max(1, math.sqrt(dx * dx + dy * dy))
        K.Plan.setOut(npc, L.stock(body), "on", far)
        known.bearing = { x = dx / far, y = dy / far }
        return true
    end
    if not npc.roadTold then K.log("I would go on, but there is no house I have not been to" .. (npc.shunned and " but " .. npc.shunned or ""), npc) end
    npc.roadTold = true
    return false
end

----- shutting itself in -----

-- f(square inside, square outside) for the edges of this floor that lead out of the house
local function edges(house, here, body, f)
    local rooms = house:getRooms()
    for i = 0, rooms:size() - 1 do
        local room = rooms:get(i):getZ() == here:getZ() and rooms:get(i):getIsoRoom()
        local squares = room and room:getSquares()
        for j = 0, squares and squares:size() - 1 or -1 do
            local square = squares:get(j)
            if L.tiles(body, square) < R.DOOR_TILES then
                for _, d in ipairs(SIDES) do
                    local out = getCell():getGridSquare(square:getX() + d[1], square:getY() + d[2], square:getZ())
                    if out and out:isOutside() then f(square, out) end
                end
            end
        end
    end
end

R.edges = edges

-- The nearest thing that stands open: doors first, they let somebody in
local function nextOpen(npc, house, curtains)
    local body, here = npc.body, npc.body:getCurrentSquare()
    local best
    local function offer(square, thing, kind)
        if npc.unshut[thing] or not thing:IsOpen() then return end
        local gap = L.tiles(body, square)
        if not best or (best.kind == kind and gap < best.gap) or (best.kind ~= kind and kind == "door") then
            best = { kind = kind, thing = thing, square = square, gap = gap, tries = 0 }
        end
    end
    edges(house, here, body, function(square, out)
        local door = square:getDoorTo(out)
        -- (what players build is left as it is, and so are garage doors)
        if door and instanceof(door, "IsoDoor") and not door:isBarricaded() and IsoDoor.getGarageDoorIndex(door) == -1 then
            offer(square, door, "door")
        end
        if curtains and square:getRoom() == here:getRoom() then
            local window = square:getWindowTo(out)
            local curtain = window and not window:isBarricaded() and window:HasCurtains()
            if curtain then offer(square, curtain, "curtain") end
        end
    end)
    return best
end

local function shut(npc, now, act)
    local job, body = npc.shutting, npc.body
    if job.action and act.busy(npc) then return true end
    if job.closed then
        if job.thing:IsOpen() then
            npc.unshut[job.thing] = true
            K.note(npc, "the " .. job.kind .. " does not shut")
        else
            K.log(string.format("shut the %s at %d,%d", job.kind, job.square:getX(), job.square:getY()), npc)
        end
        npc.shutting, npc.shutAt = nil, nil     -- there may be another one
        return false
    end
    if not job.thing:IsOpen() then
        npc.shutting = nil
        return false
    end
    if body:getCurrentSquare() ~= job.square then
        job.tries = job.tries + 1
        if job.tries > R.TRIES then
            npc.unshut[job.thing], npc.shutting = true, nil
            K.note(npc, "I do not get to the " .. job.kind)
            return false
        end
        act.setState(npc, "shutting itself in", string.format("the %s at %d,%d is open", job.kind, job.square:getX(), job.square:getY()))
        act.walk(npc, job.square)
    else
        act.setState(npc, "shutting itself in", "the " .. job.kind)
        act.start(npc, (job.kind == "door" and ISOpenCloseDoor or ISOpenCloseCurtain):new(body, job.thing))
        job.closed = true
    end
    job.action = npc.action
    return true
end

-- True while it is busy with that. sleep: it is about to lie down, and looks round at once.
function R.shutIn(npc, now, act, sleep)
    local house, job = inside(npc), npc.shutting
    if not house or not L.safe(npc.body) then
        npc.shutting = nil
        return false
    end
    -- Straight from a fight to the door: first the arms come down
    act.setAim(npc, false, now)
    if act.settling(npc, now) then
        act.halt(npc)
        return true
    end
    npc.unshut = npc.unshut or {}
    -- Something else came in between
    if job and npc.action ~= job.action then npc.shutting = nil end
    if npc.shutting and shut(npc, now, act) then return true end
    if not sleep and npc.shutAt and now < npc.shutAt then return false end
    npc.shutAt = now + R.SCAN_MS
    npc.shutting = nextOpen(npc, house, sleep or dark())
    if not npc.shutting then return false end
    npc.shutting.sleep = sleep
    return shut(npc, now, act)
end

----- for the debug window -----

function R.describe(npc)
    local known, house = L.memory(npc), inside(npc)
    if settler(npc) then
        return known.home and string.format("a settler, home is at %d,%d", known.home.x, known.home.y) or "a settler, no home yet"
    end
    local camp = known.camp
    if house and camp and camp.id == house:getIDString() then
        return string.format("a wanderer, stops here for another %.1f h", math.max(0, camp.till - hours())) .. (npc.notYet and " (" .. npc.notYet .. ")" or "")
    end
    return "a wanderer, on the road"
end

function R.change(npc)
    if not npc.past then return end
    npc.past.life = settler(npc) and "wanderer" or "settler"
    L.memory(npc).home, npc.lootAt, npc.homeAt = nil, nil, nil
    K.log("changed by the player: now " .. R.describe(npc), npc)
end

-- The stop is over. (What keeps it from setting out still does)
function R.moveOn(npc)
    local camp = L.memory(npc).camp
    if camp then camp.till = hours() end
    npc.lootAt, npc.roadTold = nil, nil
    K.log("told by the player to move on; " .. R.describe(npc), npc)
end
