-- One NPC: its body, its order ("hold" or "go") and the reflex to deal with zombies that come close
-- (KinWastes/Combat). Wounds come right after that (KinWastes/Mend), then hunger, thirst and sleep (KinWastes/Needs),
-- and with no order it looks for things (KinWastes/Loot). A house alarm drives it away (KinWastes/Alarm). With nothing
-- left to do it goes to meet those that are after it (Combat.meet), or passes the time (KinWastes/Leisure).
-- Every decision is written to the journal together with its reason (KinWastes/Journal).
-- It is saved with the game and waits outside the world while the player is far away (KinWastes/Save).

require "KinWastes/Journal"
require "KinWastes/Windows"
require "KinWastes/Tactics"
require "KinWastes/Stealth"
require "KinWastes/Combat"
require "KinWastes/Mend"
require "KinWastes/Dress"
require "KinWastes/Gear"
require "KinWastes/Past"
require "KinWastes/Loot"
require "KinWastes/Memory"
require "KinWastes/Plan"
require "KinWastes/Needs"
require "KinWastes/Alarm"
require "KinWastes/Road"
require "KinWastes/Home"
require "KinWastes/Leisure"
require "KinWastes/Save"
require "TimedActions/ISTimedActionQueue"
require "TimedActions/WalkToTimedAction"

local K = KinWastes
local Npc = {
    THINK_MS = 100,
    LONGEST_TICK_MS = 250,
    MOST_TIMES = 10,        -- when time is sped up, so does the clock, up to this: the game's search for a way does not
    OWN_FLIGHTS = 1,        -- what it set out for by itself it gives up after so many flights
    GUARD_TILES = 14,       -- one after it so close, but not to be got at: keep an eye on it
    ROOM_TILES = 2,         -- one that beats at the wall or window so close: step away from it, to have room for a blow
    NOTICE_MS = 400,        -- how often zombies get a chance to see the NPC
    NOTICE_TILES = 14,
    FIGHT_TILES = 7,        -- a zombie this close is fought, farther ones are left alone
    CHECK_MS = 3000,        -- after spawning: one line in the log on whether the body really works
    SETTLE_MS = 2000,       -- after a fight: wait at most this long for the arms to come down before walking
    MAX_FAILS = 2,          -- walks that ended short of the goal before looking for another way
    MAX_SLIPS = 6,          -- slipping off tall fences does not count as such a walk, up to so many times
    BARRED_TILES = 4,       -- zombies behind a tall fence this close: no climbing over to them ...
    ASIDE_TILES = 10,       -- ... and no standing about there: so far away, unless told to stay
    ASIDE_MS = 5000,        -- so often, at most
    LOOK_MS = 300,          -- the game has found the way within this time
    STUCK_MS = 6000,        -- walking without moving
    BOGGED_MS = 3000,       -- not getting on for so long: round it. (The game leads a way over a fence that it lets nobody climb)
    BOGGED_REAL_MS = 1000,  -- ... and for so long by the clock on the wall: when time flies the game needs as long as ever to find the way
    BOG_TILES = 1.5,        -- stuck again so close to the same spot ...
    BOG_MS = 120000,        -- ... within this time ...
    DETOURS = 2,            -- ... more often than this: there is no getting on
    ROUND = { 7, 5, 3 },    -- so far to the side
    SIEGE_MS = 15000,       -- one beats at the house and wants somebody else: watched for so long ...
    SIEGE_H = 1,            -- ... then it goes out to it, or goes on with its own things for so many hours
    BLOCKED_MS = 700,       -- walking and not getting on for so long ...
    BLOCKED_TILES = 0.9,    -- ... with somebody this close: squeeze past ...
    PASS_MS = 4000,         -- ... for no longer than this
    PASS_TILES = 3,         -- not with a zombie this close: those shall hold it as they hold a player
    ROUND_TILES = 40,       -- a way longer than this ...
    ROUND_TIMES = 3,        -- ... plus so many times the distance is no way: it leads round half the town
    FIGHT_SNAPSHOT_MS = 5000,       -- where it is and what it does: this often in a fight ...
    WALK_SNAPSHOT_MS = 15000,       -- ... on its way ...
    SNAPSHOT_MS = 30000,            -- ... else, and what it has and feels at most this often
    GOAL_DAYS = 7,
    MAX_ERRORS = 5,
    MAX_LOSSES = 3,         -- bodies that vanish for no reason: no more tries before the game is loaded again
    FAR_TILES = 45,         -- beyond this the world around the NPC unloads: take it out first. More on a large screen:
    EDGE_TILES = 8,         -- ... so far from the edge of what the game has loaded ...
    FLEE_EDGE = 12,         -- ... flights end so far before that, but not farther than ...
    FLEE_MOST = 56,         -- ... this from the player ...
    LOOT_EDGE = 8,          -- ... and what it does of its own accord so much nearer still
}
K.Npc = Npc
K.npcs = K.npcs or {}

-- The time NPCs live by: it stands still while the game does. (In 0.0.13 a pause looked like walking on the spot.)
local clock, lastTick = 1000, 0
local function passing()
    local real = getTimestampMs()
    local times = math.max(1, math.min(Npc.MOST_TIMES, getGameTime():getTrueMultiplier()))
    clock = clock + math.max(0, math.min(Npc.LONGEST_TICK_MS, real - lastTick)) * times
    lastTick = real
    return clock
end

-- The game's own walk ends at once when time is sped up twice or more: a player shall not oversleep a zombie. An NPC
-- has to live on while the player sleeps, and it brings the time back to normal itself when somebody comes (Combat).
local Walk = ISWalkToTimedAction:derive("KinWastesWalk")

function Walk:isValid()
    return not self.character:getVehicle()
end

local function distance(a, x, y)
    local dx, dy = a:getX() - x, a:getY() - y
    return math.sqrt(dx * dx + dy * dy)
end

-- The brain for a body, new or back from the save
function Npc.adopt(body, name)
    local now = clock
    local npc = { body = body, name = name, order = { kind = "hold" },
        fight = true, fails = 0, nextThink = 0, nextNotice = 0, nextSwing = 0, nextPath = 0, swings = 0, errors = 0,
        checkAt = now + Npc.CHECK_MS, nextSnapshot = now + Npc.CHECK_MS }
    table.insert(K.npcs, npc)
    return npc
end

function Npc.spawn(square)
    local female = ZombRand(2) == 0
    local body = KinNative.spawn(square:getX(), square:getY(), square:getZ(), female)
    if not body then
        K.log("no NPC: " .. tostring(KinNative.lastError()))
        return nil
    end
    local desc = body:getDescriptor()
    local npc = Npc.adopt(body, desc:getForename() .. " " .. desc:getSurname())
    local ok, err = pcall(K.Past.make, npc)
    K.log("spawned at " .. square:getX() .. "," .. square:getY() .. "," .. square:getZ() .. (female and ", a woman, " or ", a man, ")
        .. tostring(desc:getVoicePrefix()) .. " " .. tostring(desc:getVoiceType()) .. ", " .. K.Mend.supply(body)
        .. " bandages, fitness " .. body:getPerkLevel(Perks.Fitness) .. ", strength " .. body:getPerkLevel(Perks.Strength), npc)
    if not ok then K.log("ERROR could not equip: " .. tostring(err), npc) end
    return npc
end

-- What the NPC is doing right now, everything in one line
function Npc.snapshot(npc)
    local b, o = npc.body, npc.order
    local near = KinNative.threats(b, Npc.NOTICE_TILES)
    return string.format("at %.1f,%.1f,%d; %s, order %s%s; body %s; health %.0f; action %s; fails %d; last swing %s; zombies: %s",
        b:getX(), b:getY(), math.floor(b:getZ()), tostring(npc.state), o.kind,
        o.kind == "go" and string.format(" %d,%d,%d", o.x, o.y, o.z) or "",
        tostring(b:getCurrentActionContextStateName()), b:getBodyDamage():getOverallBodyHealth(),
        npc.action and tostring(npc.action.Type) or "none", npc.fails, KinNative.attackResult(b),
        near == "" and "none" or near)
end

local function busy(npc)
    return npc.action ~= nil and ISTimedActionQueue.hasAction(npc.action)
end

-- Stop what the hands and feet do. Only our own action is cancelled, and only when there is one.
local function halt(npc)
    if busy(npc) then ISTimedActionQueue.clear(npc.body) end
    npc.action = nil
    K.Windows.letGo(npc.body)
end

local function start(npc, action)
    halt(npc)
    npc.action = action
    ISTimedActionQueue.add(action)
end

local function walk(npc, square)
    -- With the weapon up a body does not get anywhere (seen in game, 0.0.44: 45 minutes before an open door)
    if npc.aiming then
        npc.aiming = false
        npc.aimSince = clock
        KinNative.aim(npc.body, false)
    end
    npc.moved, npc.wayKnown, npc.slipped = nil, nil, nil
    npc.walkAt = clock
    -- On its way already: only the goal changes. A new walk would stop the body until the game has found the way, and
    -- a flight was nothing but such stops (seen in game, 0.0.17)
    local walking = npc.action
    if walking and walking.location and walking.result == BehaviorResult.Working and busy(npc) then
        if walking.location ~= square then
            walking.location = square
            npc.body:getPathFindBehavior2():pathToLocation(square:getX(), square:getY(), square:getZ())
        end
        return
    end
    start(npc, Walk:new(npc.body, square))
end

local function setAim(npc, on, now)
    if npc.aiming == on then return end
    npc.aiming = on
    npc.aimSince = now
    KinNative.aim(npc.body, on)
end

local function setState(npc, state, why)
    if npc.state == state then return end
    K.note(npc, tostring(npc.state) .. " -> " .. state .. (why and (": " .. why) or ""))
    npc.state = state
end

local function setOrder(npc, order)
    halt(npc)
    if npc.order.hurry then KinNative.run(npc.body, false) end
    npc.order = order
    npc.fails = 0
    npc.slips, npc.slipped = 0, nil
    npc.flights = 0
    npc.aside, npc.detour = nil, nil
    npc.loot, npc.lootAt = nil, nil
    npc.need, npc.needAt = nil, nil
    npc.leisure, npc.meeting = nil, nil
    if not order.own and (order.kind == "go" or order.strict) then npc.heading = nil end
    npc.entry, npc.triedWindows, npc.windowsTried, npc.deadEnds, npc.gotInto = nil, nil, nil, nil, nil
    local here = npc.body:getCurrentSquare()
    order.from = here and here:getRoom() or nil
end

local function takeOut(npc)
    for i = #K.npcs, 1, -1 do
        if K.npcs[i] == npc then table.remove(K.npcs, i) end
    end
    ISTimedActionQueue.queues[npc.body] = nil
    K.Loot.inured[npc.body] = nil
    KinNative.despawn(npc.body)
end

-- For good
function Npc.remove(npc, why)
    halt(npc)
    takeOut(npc)
    K.log("removed (" .. why .. ")", npc)
end

-- Out of the world, into the save. broken: not back before the game is loaded again
function Npc.store(npc, why, broken)
    local ok, err = pcall(halt, npc)
    if not ok then K.log("ERROR could not stop: " .. tostring(err), npc) end
    K.Save.put(npc, why, broken)
    takeOut(npc)
end

-- The square itself, or the nearest one in the same room somebody can stand on: the pathfinder refuses a goal under
-- furniture at once, from wherever it is asked
local function standable(square)
    if square:isFree(false) then return square end
    local best, bestGap
    for x = square:getX() - 2, square:getX() + 2 do
        for y = square:getY() - 2, square:getY() + 2 do
            local s = getCell():getGridSquare(x, y, square:getZ())
            if s and s:getRoom() == square:getRoom() and s:isFree(false) then
                local gap = distance(square, x, y)
                if not best or gap < bestGap then best, bestGap = s, gap end
            end
        end
    end
    return best
end

Npc.standable = standable

function Npc.go(npc, wanted)
    local square = standable(wanted)
    if not square then
        K.log(string.format("order refused: nobody can stand at %d,%d or near it", wanted:getX(), wanted:getY()), npc)
        npc.body:Say(getText("IGUI_KinWastes_NoWay"))
        return
    end
    if square ~= wanted then
        K.note(npc, string.format("%d,%d is taken, going next to it", wanted:getX(), wanted:getY()))
    end
    local room = square:getRoom()
    setOrder(npc, { kind = "go", x = square:getX(), y = square:getY(), z = square:getZ() })
    K.log(string.format("order: go to %d,%d,%d, %.1f tiles away, %s", npc.order.x, npc.order.y, npc.order.z,
        distance(npc.body, npc.order.x, npc.order.y), room and "in a room: " .. tostring(room:getName()) or "outside"), npc)
end

-- An order the NPC gives itself: it gives up without a word
local function goTo(npc, wanted, why, shelter)
    local square = standable(wanted)
    if not square then return false end
    setOrder(npc, { kind = "go", x = square:getX(), y = square:getY(), z = square:getZ(), own = true, shelter = shelter,
        start = npc.body:getCurrentSquare() })
    K.log(string.format("my own idea: go to %d,%d,%d, %.1f tiles away. %s", npc.order.x, npc.order.y, npc.order.z,
        distance(npc.body, npc.order.x, npc.order.y), why), npc)
    return true
end

local function say(npc, key)
    if not npc.order.own then npc.body:Say(getText(key)) end
end

-- Stop going where it sent itself
function Npc.rest(npc)
    setOrder(npc, { kind = "hold" })
end

function Npc.hold(npc)
    setOrder(npc, { kind = "hold", strict = true })
    K.log("order: hold", npc)
end

function Npc.toggleFight(npc)
    npc.fight = not npc.fight
    K.log("order: fight zombies " .. tostring(npc.fight), npc)
end

-- A walk that begins while the arms are still up ends at once
local function settling(npc, now)
    if not npc.settleUntil or now >= npc.settleUntil or npc.bodyState == "idle" or npc.bodyState == "movement" then
        npc.settleUntil = nil
        return false
    end
    return true
end

local act = { halt = halt, start = start, walk = walk, busy = busy, setAim = setAim, setState = setState,
    settling = settling, goTo = goTo }

-- Once per walk, when the game has found the way: is it worth going? Until then the length is that of the straight line.
local function tooFarRound(npc)
    if npc.wayKnown or npc.entry or not npc.action.location then return false end
    local straight = distance(npc.body, npc.order.x + 0.5, npc.order.y + 0.5)
    local way = npc.body:getPathFindBehavior2():getPathLength()
    if way < straight + 1 then return false end
    npc.wayKnown = true
    local limit = Npc.ROUND_TILES + Npc.ROUND_TIMES * straight
    K.note(npc, string.format("the way there: %.0f tiles, %.0f as the crow flies%s", way, straight,
        way > limit and ": I am not going all the way round" or ""))
    return way > limit
end

-- The way leads over a tall fence, and those behind it are only waiting for that (seen in game, 0.0.11)
local function guarded(npc, now)
    if npc.entry or not npc.action.location or now - npc.walkAt < Npc.LOOK_MS then return false end
    local x, y = npc.order.x + 0.5, npc.order.y + 0.5
    if KinNative.barred(npc.body, Npc.BARRED_TILES) == 0 or not KinNative.fenceTo(npc.body, x, y, Npc.BARRED_TILES) then
        return false
    end
    return npc.body:getPathFindBehavior2():getPathLength() < distance(npc.body, x, y) + 3
end

-- Zombies that beat at a fence do not leave while they see somebody, and draw others: go out of their way
local function stepAside(npc, now)
    if npc.aside then
        if busy(npc) then return true end
        npc.aside, npc.action = nil, nil
        return false
    end
    if npc.order.strict or (npc.asideAt and now < npc.asideAt) then return false end
    local barred = KinNative.barred(npc.body, Npc.BARRED_TILES)
    -- Those it does not want to fight (KinWastes/Tactics): away before they notice it
    local idle = npc.letBe and now - npc.letBe.at < 1000 or K.Stealth.shy(npc, now)
    if barred == 0 and not idle then return false end
    npc.asideAt = now + Npc.ASIDE_MS
    local square = KinNative.aside(npc.body, K.Combat.LEASH, Npc.ASIDE_TILES)
    if not square then
        K.note(npc, (idle and "zombies that have not noticed me" or "zombies behind the fence") .. ", and nowhere to go from here")
        return false
    end
    npc.aside = true
    setState(npc, "moving away", string.format("%s, going to %d,%d", idle and "they have not noticed me" or string.format("%d behind the fence", barred), square:getX(), square:getY()))
    walk(npc, square)
    return true
end

-- The game loads 104 to 152 tiles across, by the size of the screen (IsoChunkMap.CalcChunkWidth). Until 0.0.18 an NPC
-- kept within 28 of the player whatever that was, and soon had nothing left to search.
local function measure()
    local map = getCell():getChunkMap(0)
    local width = map and map:getWidthInTiles() or 0
    if width == Npc.width or width <= 0 then return end
    Npc.width = width
    Npc.FAR_TILES = math.max(45, math.floor(width / 2) - Npc.EDGE_TILES)
    K.Combat.LEASH = math.max(30, math.min(Npc.FLEE_MOST, Npc.FAR_TILES - Npc.FLEE_EDGE))
    K.Loot.LEASH = math.max(28, K.Combat.LEASH - Npc.LOOT_EDGE)
    K.Loot.HOUSE_TILES = math.max(40, K.Loot.LEASH)     -- the next house was 44 tiles away, 0.0.22
    K.note(nil, string.format("the game has loaded %d tiles across: NPCs live within %d tiles of the player, run no farther than %d, look for things within %d",
        width, Npc.FAR_TILES, K.Combat.LEASH, K.Loot.LEASH))
end

-- To the side of where it is stuck, across the way it wanted to go; or back
local function sideOf(npc)
    local body, goal = npc.body, npc.action.location
    local x, y, z = body:getX(), body:getY(), math.floor(body:getZ())
    local dx, dy = goal:getX() + 0.5 - x, goal:getY() + 0.5 - y
    local far = math.max(0.1, math.sqrt(dx * dx + dy * dy))
    dx, dy = dx / far, dy / far
    local here, turn = body:getCurrentSquare(), ZombRand(2) == 0 and 1 or -1
    for _, way in ipairs({ { -dy * turn, dx * turn }, { dy * turn, -dx * turn }, { -dx, -dy } }) do
        for _, tiles in ipairs(Npc.ROUND) do
            local sx, sy = math.floor(x + way[1] * tiles), math.floor(y + way[2] * tiles)
            local square = getCell():getGridSquare(sx, sy, z)
            if here and square and square:isFree(false) and square:getRoom() == here:getRoom()
                    and KinNative.crowd(body, sx, sy, K.Loot.CROWD_TILES) == 0 then return square end
        end
    end
    return nil
end

-- On its way and not getting on: a player tries another way round, and does not push against the fence for an hour. (Seen in
-- game, 0.0.44: two hours at one fence, and from there 14 windows it never got to.) "round", "lost", or nil: it does get on
local function bogged(npc, now)
    local m = npc.moved
    if not busy(npc) or not npc.action.location or not m or now - m.at < Npc.BOGGED_MS + (npc.passing and Npc.PASS_MS or 0) then return nil end
    if getTimestampMs() - m.real < Npc.BOGGED_REAL_MS then return nil end
    local x, y, bog = npc.body:getX(), npc.body:getY(), npc.bog
    if not bog or distance(npc.body, bog.x, bog.y) > Npc.BOG_TILES or now - bog.at > Npc.BOG_MS then
        bog = { x = x, y = y, times = 0 }
        npc.bog = bog
    end
    bog.times, bog.at = bog.times + 1, now
    local square = bog.times <= Npc.DETOURS and sideOf(npc)
    if not square then return "lost" end
    K.log(string.format("I do not get on here, at %.1f,%.1f: round it, by way of %d,%d", x, y, square:getX(), square:getY()), npc)
    halt(npc)
    walk(npc, square)
    npc.detour = npc.action
    return "round"
end

-- One beats at the house, but it is not this one it wants. A player looks for a while, then goes out and puts an end to it, or
-- gets used to it. (Seen in game, 0.0.44: seven hours on guard because of a single one, without eating or sitting down)
local function besieged(npc, now, thumper)
    local siege = npc.siege
    if not siege or now - siege.seen > 1000 then
        siege = { since = now }
        npc.siege = siege
    end
    siege.seen = now
    if now - siege.since < Npc.SIEGE_MS then return end
    npc.siege = nil
    local why = not npc.fight and "I am not to fight" or npc.goOut and "I do not get to it" or K.Combat.unfit(npc.body, thumper)
    if why then
        npc.goOut = nil
        K.Loot.inured[npc.body] = getGameTime():getWorldAgeHours() + Npc.SIEGE_H
        K.log("it beats and beats, but it does not want me. I leave it alone, " .. why .. ", and go on with my own things", npc)
    else
        npc.goOut, npc.meetAt = thumper, nil
        K.log("it does not stop beating at the house, and it is alone: I go out to it", npc)
    end
end

local function calm(npc, now)
    local body, order = npc.body, npc.order
    setAim(npc, false, now)
    if settling(npc, now) then return end
    if order.kind ~= "go" then
        if stepAside(npc, now) then return end
        if K.Combat.meet(npc, now, act) then return end
        if K.Leisure.think(npc, now, act) then return end
        halt(npc)
        -- Knocked down where it cannot be got at: it will be up again (seen in game, 0.0.24: went through a composter meanwhile)
        local fallen = KinNative.fallen(body, K.Loot.BEHIND_TILES)
        local thumper = not K.Loot.used(body) and KinNative.thumper(body, K.Loot.BEHIND_TILES) or nil
        local hunter = KinNative.hunter(body, Npc.GUARD_TILES) or thumper
        if fallen and not hunter then
            setState(npc, "on guard", "one lies there and will get up. " .. KinNative.threats(body, Npc.GUARD_TILES))
            body:faceThisObject(fallen)
            return
        end
        if hunter then
            -- Seen in game, 0.0.15: stood for 23 s right behind the window it came in by
            local square = not order.strict and now >= (npc.roomAt or 0) and distance(body, hunter:getX(), hunter:getY()) < Npc.ROOM_TILES
                and KinNative.aside(body, K.Combat.LEASH, Npc.ROOM_TILES + 0.5)
            if square then
                npc.aside, npc.roomAt = true, now + Npc.ASIDE_MS
                setState(npc, "making room", string.format("one is right behind the wall, going to %d,%d", square:getX(), square:getY()))
                walk(npc, square)
                return
            end
            if hunter == thumper then besieged(npc, now, thumper) end
            setState(npc, "on guard", (hunter == thumper and "one beats at the house. " or "somebody wants to get at me. ") .. KinNative.threats(body, Npc.GUARD_TILES))
            body:faceThisObject(hunter)
            return
        end
        setState(npc, "holding", order.strict and "told to stay" or "nothing to do")
        return
    end
    local here, goal = body:getCurrentSquare(), getCell():getGridSquare(order.x, order.y, order.z)
    if distance(body, order.x + 0.5, order.y + 0.5) < 0.9 and math.floor(body:getZ()) == order.z
            and here and goal and here:getRoom() == goal:getRoom() then    -- not yet there on the other side of the wall
        setOrder(npc, { kind = "hold" })
        K.log("arrived", npc)
        return
    end
    -- It wanted a roof over its head, not this very room
    if order.shelter and here and goal and here:getRoom() and here:getBuilding() == goal:getBuilding() then
        setOrder(npc, { kind = "hold" })
        halt(npc)
        K.log("inside, that will do", npc)
        return
    end
    if npc.detour and npc.detour == npc.action and not busy(npc) then npc.detour, npc.action = nil, nil end
    local stuck = bogged(npc, now)
    if stuck == "lost" then
        say(npc, "IGUI_KinWastes_NoWay")
        K.log(string.format("gave up: I do not get on from %.1f,%.1f, whichever way I try", body:getX(), body:getY()), npc)
        setOrder(npc, { kind = "hold" })
        return
    end
    if stuck or npc.detour and npc.detour == npc.action then return end
    npc.detour = nil
    if busy(npc) then
        if guarded(npc, now) then
            say(npc, "IGUI_KinWastes_Danger")
            setOrder(npc, { kind = "hold" })
            K.log("gave up: they wait right behind the fence. " .. KinNative.threats(body, Npc.BARRED_TILES), npc)
            return
        end
        if not tooFarRound(npc) then return end
        halt(npc)
        npc.fails = Npc.MAX_FAILS
    end
    local square = getCell():getGridSquare(order.x, order.y, order.z)
    if npc.entry then
        npc.action = nil
        setState(npc, "opening a window", "no other way")
        local result = K.Windows.step(npc, now, start, walk)
        if result == "busy" then return end
        npc.fails = result == "ready" and 0 or Npc.MAX_FAILS
    elseif npc.action then
        npc.action = nil
        if npc.slipped and npc.slips < Npc.MAX_SLIPS then
            npc.slips = npc.slips + 1
            K.note(npc, string.format("slipped off the fence, once more (%d)", npc.slips))
        else
            npc.fails = npc.fails + 1
            K.note(npc, string.format("the walk ended %.1f tiles short of the goal (%d)",
                distance(body, order.x + 0.5, order.y + 0.5), npc.fails))
        end
        npc.slipped = nil
    end
    if npc.fails >= Npc.MAX_FAILS or not square then
        if square and K.Windows.begin(npc) then return end
        say(npc, "IGUI_KinWastes_NoWay")
        setOrder(npc, { kind = "hold" })
        K.log("gave up: " .. (square and "no way there" or "the goal is not loaded")
            .. (body:getClimbingFailChanceInt() < 1 and ", and too weak for tall fences" or ""), npc)
        return
    end
    setState(npc, order.hurry and "leaving the alarm" or "walking", "the goal is " .. string.format("%.1f tiles away", distance(body, order.x, order.y)))
    walk(npc, square)
    if order.hurry then KinNative.run(body, K.Alarm.hurries(npc)) end
end

-- The game gives experience to real players only (IsoGameCharacter.XP.AddXP); a body learns from the same deeds and as
-- much. All of the game's Lua, and that of other mods, goes through this one function.
local function teach()
    if K.gameAddXp or not addXp then return end
    K.gameAddXp = addXp
    addXp = function(player, perk, amount)
        if not (KinNative and instanceof(player, "IsoPlayer") and KinNative.isBody(player)) then
            return K.gameAddXp(player, perk, amount)
        end
        player:getXp():AddXP(perk, amount, true, true, false)
        for _, npc in ipairs(K.npcs) do
            if npc.body == player then npc.learned = (npc.learned or 0) + amount end
        end
    end
end

-- Running, and moving with the weapon up, teach too, but the game tells its Lua only of steps the player takes
local function practise(npc)
    local x, y = npc.body:getX(), npc.body:getY()
    local moved = npc.lastX and (x ~= npc.lastX or y ~= npc.lastY)
    npc.lastX, npc.lastY = x, y
    if not moved or K.noPractice or not (xpUpdate and xpUpdate.onPlayerMove) then return end
    local lastX, lastY = xpUpdate.lastX, xpUpdate.lastY
    local ok, err = pcall(xpUpdate.onPlayerMove, npc.body)
    xpUpdate.lastX, xpUpdate.lastY = lastX, lastY
    if not ok then
        K.noPractice = true
        K.log("ERROR no practice from moving: " .. tostring(err), npc)
    end
end

-- The one that stands in the way: another survivor or the player
local function inTheWay(npc)
    local body = npc.body
    local function near(other)
        return other ~= body and not other:isDead() and math.floor(other:getZ()) == math.floor(body:getZ())
            and distance(body, other:getX(), other:getY()) < Npc.BLOCKED_TILES
    end
    for _, other in ipairs(K.npcs) do
        if near(other.body) then return other.name end
    end
    local player = getSpecificPlayer(0)
    return player and near(player) and "the player" or nil
end

-- Two that meet head-on in a doorway push each other back for ever: the game parts bodies along the line between them, and
-- the way of each leads through the other (75 s in game, 0.0.27). A player turns the shoulder and walks round; so does it
local function squeeze(npc, now)
    local body, p = npc.body, npc.passing
    local danger = KinNative.nearestZombie(body, Npc.PASS_TILES) ~= nil
    if p then
        if danger or now - p.since > Npc.PASS_MS or not inTheWay(npc) then
            KinNative.solid(body, true)
            npc.passing, npc.slowAt = nil, nil
            K.note(npc, string.format("past %s after %.1f s%s", p.who, (now - p.since) / 1000, danger and ", a zombie is close" or ""))
        end
        return
    end
    local walks = busy(npc) and npc.action and npc.action.location ~= nil and not npc.bodyState:find("^climb")
    local s = npc.slowAt
    if not walks or not s or distance(body, s.x, s.y) > 0.3 then
        npc.slowAt = walks and { x = body:getX(), y = body:getY(), at = now } or nil
        return
    end
    if now - s.at < Npc.BLOCKED_MS or danger then return end
    local who = inTheWay(npc)
    if not who then return end
    npc.passing = { who = who, since = now }
    KinNative.solid(body, false)
    K.note(npc, who .. " is in my way: squeezing past")
end

local STEPS = { idle = true, movement = true }

-- How things stand, one of them each time it thinks: all at once would be felt as a jerk with many of them
local FACTS = {
    { "has", function(npc) return K.Loot.describe(npc) end },
    { "food and water", function(npc) return K.Kitchen.describe(npc) end },
    { "feels", function(npc) return K.Needs.describe(npc) end },
    { "a fight now", function(npc) return K.Tactics.describe(npc) end },
}

local function takeStock(npc, now)
    if now >= npc.nextSnapshot then
        npc.nextSnapshot = now + (npc.fighting and Npc.FIGHT_SNAPSHOT_MS or npc.order.kind == "go" and Npc.WALK_SNAPSHOT_MS or Npc.SNAPSHOT_MS)
        K.Journal.fact(npc, "now", Npc.snapshot(npc))
        if now >= (npc.nextFacts or 0) then npc.nextFacts, npc.factDue = now + Npc.SNAPSHOT_MS, 1 end
    elseif npc.factDue then
        local fact = FACTS[npc.factDue]
        npc.factDue = FACTS[npc.factDue + 1] and npc.factDue + 1 or nil
        K.Journal.fact(npc, fact[1], fact[2](npc))
    end
end

-- How long it has lived here, in days of the game. While it waits far from the player no time goes by for it
local function live(npc)
    local hours = getGameTime():getWorldAgeHours()
    local before = npc.lived or 0
    npc.lived = before + math.max(0, hours - (npc.livedAt or hours)) / 24
    npc.livedAt = hours
    local days = math.floor(npc.lived)
    if days > math.floor(before) then
        K.log(string.format("ALIVE for %d day%s now%s: health %.0f, %s", days, days == 1 and "" or "s", days == Npc.GOAL_DAYS and ", THAT WAS THE GOAL" or "",
            npc.body:getBodyDamage():getOverallBodyHealth(), K.Loot.describe(npc)), npc)
    end
end

-- What happened to the body since the last look
local function watch(npc, now)
    local body = npc.body
    local state = tostring(body:getCurrentActionContextStateName())
    if state ~= npc.bodyState then
        -- That it goes and stands is no news, but in a fight
        local quiet = not npc.fighting and STEPS[state] and STEPS[npc.bodyState]
        if npc.bodyState and not quiet then K.note(npc, "body: " .. npc.bodyState .. " -> " .. state) end
        npc.bodyState = state
    end
    local damage = body:getBodyDamage()
    local health = damage:getOverallBodyHealth()
    local wounds = string.format("bites %d, scratches %d, bleeding %d, infected %s", damage:getNumPartsBitten(),
        damage:getNumPartsScratched(), damage:getNumPartsBleeding(), tostring(damage:IsInfected()))
    if npc.wounds and (wounds ~= npc.wounds or health < npc.health - 5) then
        local line = string.format("hurt: health %.1f -> %.1f, %s", npc.health, health, wounds)
        if wounds ~= npc.wounds then K.log(line, npc) else K.note(npc, line) end
        npc.health = health
    end
    npc.wounds = wounds
    npc.health = npc.health and math.max(npc.health, health) or health
    if state:find("^climb") then
        npc.moved = nil
        if not npc.climbFrom then npc.climbFrom = { x = body:getX(), y = body:getY(), wall = state == "climbwall" } end
    elseif npc.climbFrom then
        local from = npc.climbFrom
        K.note(npc, string.format("climbed from %.1f,%.1f to %.1f,%.1f", from.x, from.y, body:getX(), body:getY()))
        npc.slipped = from.wall and distance(body, from.x, from.y) < 0.6
        npc.climbFrom = nil
    end
    if busy(npc) and npc.action.location then
        local m = npc.moved
        if not m or distance(body, m.x, m.y) > 0.3 then
            npc.moved = { x = body:getX(), y = body:getY(), at = now, real = getTimestampMs() }
        elseif now - m.at > Npc.STUCK_MS and not m.told then
            m.told = true
            K.log("PROBLEM walking on the spot for " .. Npc.STUCK_MS / 1000 .. " s. " .. Npc.snapshot(npc), npc)
        elseif m.told and npc.order.kind ~= "go" and now - m.at > 2 * Npc.STUCK_MS then
            -- What it was at sees that the walk has ended short of the goal, and counts it as a try
            K.note(npc, "I leave off walking, I do not get on")
            ISTimedActionQueue.clear(body)
            npc.moved = nil
        end
    end
    takeStock(npc, now)
    live(npc)
end

local function readBridge(npc)
    local line = KinNative.takeNote(npc.body)
    while line do
        K.note(npc, line)
        line = KinNative.takeNote(npc.body)
    end
end

local function think(npc, player, now)
    local body = npc.body
    readBridge(npc)
    if body:isDead() then
        if not npc.dead then
            npc.dead = true
            halt(npc)
            K.log(string.format("died after %.1f days here. %s", npc.lived or 0, Npc.snapshot(npc)), npc)
        end
        return
    end
    if distance(body, player:getX(), player:getY()) > Npc.FAR_TILES then
        Npc.store(npc, "too far from the player")
        return
    end
    if npc.checkAt and now >= npc.checkAt then
        npc.checkAt = nil
        K.log(KinNative.describe(body), npc)
    end
    watch(npc, now)
    squeeze(npc, now)
    practise(npc)
    if now >= npc.nextNotice then
        npc.nextNotice = now + Npc.NOTICE_MS
        KinNative.notice(body, Npc.NOTICE_TILES)
    end
    K.Stealth.think(npc, now)
    K.Memory.look(npc, now)
    -- Half through a window nothing else can be done
    if npc.bodyState:find("^climb") then return end
    K.Alarm.listen(npc, now)
    -- Asleep, sitting or getting up: first onto the feet
    if K.Needs.guard(npc, now, act) then return end
    if K.Combat.think(npc, now, act) then return end
    -- An order that leads into them again and again is not worth dying for
    if npc.order.kind == "go" and (npc.flights or 0) >= (npc.order.own and Npc.OWN_FLIGHTS or K.Combat.MAX_FLIGHTS) then
        say(npc, "IGUI_KinWastes_Danger")
        setOrder(npc, { kind = "hold" })
        K.log("gave up: too dangerous there", npc)
    end
    if npc.rings and not K.Mend.urgent(body) then K.Alarm.think(npc, now, act) end
    if K.Mend.think(npc, now, act, false) then return end
    if K.Mend.sweep(npc, now, act) then return end
    -- On the way to one that does not come: see it through. In 0.0.19 the next cupboard and this one took turns, a step
    -- to either side for as long as 16 s
    if npc.meeting and npc.meeting.going and not npc.aside and K.Combat.meet(npc, now, act) then return end
    -- With an alarm in the ears nobody sits down to eat or goes through cupboards
    if not npc.rings and not npc.order.hurry then
        if K.Needs.think(npc, now, act) then return end
        if K.Loot.think(npc, now, act) then return end
    end
    calm(npc, now)
end

-- The game took the body away. Normal when its place unloads; anything else is a mistake of ours, not to be repeated
-- for ever (0.0.21: a loaded body came and went each second)
local function lost(npc)
    local body = npc.body
    if not getCell():getGridSquare(math.floor(body:getX()), math.floor(body:getY()), math.floor(body:getZ())) then
        Npc.store(npc, "the world around it is gone")
        return
    end
    npc.losses = (npc.losses or 0) + 1
    K.log("PROBLEM the body is gone although its place is loaded, time " .. npc.losses, npc)
    Npc.store(npc, "the game took the body away", npc.losses >= Npc.MAX_LOSSES)
end

local nextSweep = 0
local nextCost = 0
local function onTick()
    if not KinNative then return end
    local news = KinNative.takeNews()
    if news then K.note(nil, news) end
    local player = getSpecificPlayer(0)
    if not player or getGameSpeed() == 0 then return end
    measure()
    K.Save.tick(player)
    if #K.npcs == 0 then return end
    local now = passing()
    if now >= nextSweep then
        nextSweep = now + 1000
        KinNative.sweep()
    end
    if now >= nextCost then
        nextCost = now + 300000
        K.note(nil, "bridge: " .. KinNative.report())
    end
    for i = #K.npcs, 1, -1 do
        local npc = K.npcs[i]
        if not KinNative.isBody(npc.body) then
            if npc.dead or npc.body:isDead() then
                table.remove(K.npcs, i)
                ISTimedActionQueue.queues[npc.body] = nil
                K.log("body left the world (a corpse now)", npc)
            else
                lost(npc)
            end
        elseif now >= npc.nextThink then
            npc.nextThink = now + Npc.THINK_MS
            local ok, err = pcall(think, npc, player, now)
            if not ok then
                npc.errors = npc.errors + 1
                K.log("ERROR in state " .. tostring(npc.state) .. ", order " .. npc.order.kind .. ": " .. tostring(err), npc)
                if npc.errors >= Npc.MAX_ERRORS then Npc.store(npc, "too many errors", true) end
            end
        end
    end
end

Events.OnTick.Add(onTick)
Events.LevelPerk.Add(function(character, perk, level)
    for _, npc in ipairs(K.npcs) do
        if npc.body == character then K.log("learned: " .. tostring(perk) .. " is now " .. tostring(level), npc) end
    end
end)
Events.OnGameStart.Add(function()
    K.npcs = {}
    teach()
    if KinNative and not K.problem() then
        KinNative.reset()
        local share = KinNative.sprinterShare()
        K.note(nil, share > 0 and string.format("%.0f%% of the zombies here are sprinters", share * 100) or "no sprinters in this world by its settings")
        K.Save.load()
    end
end)
