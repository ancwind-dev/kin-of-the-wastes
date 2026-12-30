-- How an NPC fights. The game swings the weapon only at a zombie farther than its shortest range (0.61 for a bat) and
-- shoves a closer one, which hurts nobody. So distance is everything:
--   ready     the weapon is up before the zombie arrives, and the zombie is let come;
--   fighting  swing at one within reach; between swings step back, face to the enemy, if there are several;
--   closing in  only on one that does not come by itself; never over a fence: that one is let come, or left alone;
--             never into a group either: those are let be until they come;
--   fleeing   too many of them, or badly hurt: run until nobody is after it any more, and sprint while one is close;
--   mending   bleeding, and those behind are far enough or all on the ground: a bandage first, then on (KinWastes/Mend);
--   breaking free  held by one while running: shove it off, then run on.
-- One behind a tall fence is no enemy at all: only spears and knives get through (KinNative.nearestZombie knows).
-- One at a window is hit through it, as a player does; the glass breaks with the first blow. Only with several outside it
-- is left whole as long as it holds. And with one or two after it that do not come, it goes to meet them (C.meet).
-- How many are too many, whom to let be and when to hold a doorway is up to KinWastes/Tactics.
-- Where to step is KinNative.wayBack, where to run KinNative.retreat: away from all of them, round corners, over fences
-- and out of windows too, and not too far from the player.

require "KinWastes/Journal"
require "KinWastes/Mend"
require "KinWastes/Gear"
require "KinWastes/Tactics"

local K = KinWastes
local C = {
    AIM_MS = 400,           -- weapon up for this long before the first swing
    SWING_MS = 150,         -- between tries; the game itself decides when the arms are free
    READY_TILES = 3.5,      -- a zombie this close is awaited with the weapon up ...
    WAIT_MS = 1800,         -- ... unless it is no closer for this long
    TIGHT = 0.12,           -- closer than the weapon's shortest range plus this: no room to swing
    SHOVE_MS = 900,         -- without room this long: shove after all
    STOMP_TILES = 0.55,     -- the foot meets one on the ground from this close (the game: 0.6) ...
    FOOT = 50,              -- with nobody else close it is the foot in so many cases of a hundred, else the weapon ...
    FOOT_WORN = 80,         -- ... in so many when the weapon has less left than ...
    WORN_PART = 0.4,        -- ... this part of what it can take
    CHANGE = 2,             -- after so many blows it makes up its mind anew
    CLOSER_MS = 1500,       -- ... stepping up to its head takes no longer, or there is something between: then its body
    HURRY_MS = 700,         -- the same with others close
    SPRINT_TILES = 5,       -- on the run with one this close: sprint ...
    SPRINT_FAR = 8,         -- ... until nobody is closer than this
    SPRINT_BREATH = 0.6,    -- not with less breath than this; the game itself allows it down to a half
    SHOVE_TILES = 1,        -- the arms reach this far without a weapon
    FALL_MS = 5000,         -- nobody falls for longer than this (seen: 1 to 4.5 s): then it is hit at all the same
    LULL_MS = 1000,         -- the last one is out of sight, not dead: the fight is over after so long
    CROWD_TILES = 3,        -- zombies this close count as "several at once"
    KEEP_TILES = 2.2,       -- against several: step back while the next one is closer than this
    STEP_TILES = 1.5,       -- room needed behind for a step back
    REPATH_MS = 700,        -- while chasing something that moves
    CHASE_MS = 5000,        -- a zombie not one step closer for this long cannot be reached ...
    IGNORE_MS = 8000,       -- ... and is left alone for a while
    FRUITLESS_MS = 15000,   -- fighting without hurting anything
    COMPANY = 3,            -- so many together ...
    COMPANY_TILES = 4,      -- ... this close to each other are not walked up to
    MISSES = 3,             -- swings in a row that met nothing: something is between
    QUICK_READY = 6,        -- one of those is awaited with the weapon up from this far
    LAST_BREATH = 0.5,      -- with less breath than this it cannot sprint, and one that does is faster than its run ...
    NEXT_BREATH = 0.6,      -- ... until there is so much again
    HEELS_TILES = 5,        -- ... which matters once it is so close
    LIMP = 0.8,             -- less than this left of a healthy sprint: a sprinter is faster (measured: 3.5 tiles a second against 4.2)
    WEAK = 0.3,             -- less than this left of a blow (tired, aching arms) ...
    WEAK_MANY = 2,          -- ... and so many are too many: a shove at one leaves the other its bite ...
    WEAK_PART = 0.7,        -- ... if that is so much of what it can take. (Seen in game, 0.0.36: fled from two with a sore
                            -- hand, though good for more than three, and killed both when they caught up)
    AROUND_TILES = 7,       -- once one is after it or in sight, all this close count, behind walls and windows too: a house does not hold them long
    FEW = 2,                -- so many that are still after it are no reason to run on ...
    LEAD_MS = 3000,         -- ... after so long a run ...
    LEAD_TILES = 8,         -- ... with nobody on its feet closer than this
    TURN_TILES = 3.5,       -- this close to the end of a straight stretch the next one is looked for, without a stop
    TURN_MS = 300,          -- not more often than this ...
    SAME_MS = 1000,         -- ... or than this, when there was nothing new
    LOST_MS = 3000,         -- in a place none of them comes to for so long the flight is over
    LINGER = 1,             -- a fight goes on until they are so much farther than where it begins
    HURT = 45,              -- health below which one is too many
    WORN = 70,              -- health below which three are, or one while it bleeds
    HUNT_TILES = 12,        -- those after the NPC count as far as this
    RERUN_MS = 4000,        -- while running: look for the best way again
    SAFE_TILES = 11,        -- nobody closer than this ...
    LOST_TILES = 18,        -- ... and nobody closer than this still after it: safe
    FLEE_MS = 30000,        -- think again after this long at the latest
    NOWHERE_MS = 2000,      -- no way out: look for one again after this long
    CLIMB_MS = 1200,        -- a climb begins within this time, or not at all
    HELD_TILES = 1.2,       -- one this close can hold a runner ...
    HELD_MS = 600,          -- ... that has not moved for this long
    FENCE_MS = 3000,        -- one this close pulls it off a fence, too: first shove it away, but not more often than this
    BREAK_MS = 3000,        -- breaking free takes no longer
    BREAKS = 2,             -- held so often on one flight: that one first (seen in game, 0.0.41: turned from it to the
                            -- window five times, and was scratched or bitten each time, by one it could have killed) ...
    TURN_ON_MS = 6000,      -- ... for so long, or until it lies there ...
    TURN_ON_MOST = 2,       -- ... if there are no more than so many this close
    TURN_ON_TILES = 4,
    LEASH = 30,             -- do not run farther than this from the player (Npc.lua: more, when more is loaded)
    PANE_TILES = 8,         -- one at a window this close is dealt with
    PANE_MOST = 2,          -- with more about than this the glass is not broken from inside (one more, once it has begun)
    PANE_EDGE = 0.35,       -- as close to the window as a body gets
    BACK_MS = 1500,         -- on the run: not back to where it was going before, so soon
    STUCK_MS = 1200,        -- on the run and not half a tile from here for so long: say why
    MEET_TILES = 14,        -- one after it within this, and not coming closer ...
    MEET_WAIT_MS = 3000,    -- ... for so long: go to meet it ...
    MEET_CLOSER = 0.7,      -- ... unless it does come, so much in that time
    MEET_WAY = 30,          -- not by a way longer than this ...
    MEET_MS = 20000,        -- ... nor for longer
    MEET_AGAIN_MS = 30000,  -- it did not work: not again for so long
    MEET_BREATH = 0.6,      -- with less breath, or weaker arms than half, it waits
    MAX_FLIGHTS = 3,        -- from one order: then the order is given up
}
K.Combat = C

local function gapTo(body, zombie)
    local dx, dy = body:getX() - zombie:getX(), body:getY() - zombie:getY()
    return math.sqrt(dx * dx + dy * dy)
end

-- Shortest and longest distance to swing from
local function range(body)
    local weapon = body:getPrimaryHandItem()
    if weapon and instanceof(weapon, "HandWeapon") then
        return weapon:getMinRange() + C.TIGHT, math.max(0.8, weapon:getMaxRange() - 0.1)
    end
    return 0, 0.8
end

function C.reach(body)
    local _, far = range(body)
    return far
end

local function begin(npc, now, act)
    act.halt(npc)
    -- As the game does for a player who is in danger; nobody fights well while a minute passes in a second
    if getGameSpeed() > 1 then
        setGameSpeed(1)
        K.note(npc, "time goes at its normal pace again: I am in danger")
    end
    npc.fighting = { since = now, hits = KinNative.hits(npc.body), swings = npc.swings, steps = 0, flights = 0,
        missed = 0, touched = KinNative.touched(npc.body), learned = npc.learned or 0,
        health = npc.body:getBodyDamage():getOverallBodyHealth() }
    npc.letBe = nil
    K.note(npc, "zombies are close. " .. KinNative.threats(npc.body, K.Npc.FIGHT_TILES))
end

local function stopStep(npc)
    local f = npc.fighting
    if not f or not f.stepping then return end
    KinNative.step(npc.body, -1)
    local dx, dy = npc.body:getX() - f.stepX, npc.body:getY() - f.stepY
    local moved = math.sqrt(dx * dx + dy * dy)
    local along = dx * math.cos(f.stepAngle) + dy * math.sin(f.stepAngle)
    local spent = f.now - f.stepping
    f.stepping = nil
    if not f.closing then f.steps = f.steps + 1 end
    local line = string.format("stepped %s %.1f tiles in %.1f s, %.1f of them the way I wanted, body %s",
        f.closing and "closer" or "back", moved, spent / 1000, along, tostring(npc.body:getCurrentActionContextStateName()))
    if not f.lame and ((spent > 700 and moved < 0.2) or along < -0.3) then
        f.lame = true
        K.log("PROBLEM " .. line, npc)
    else
        K.note(npc, line)
    end
end

function C.finish(npc, why, now, act)
    local f = npc.fighting
    f.now = now
    stopStep(npc)
    KinNative.run(npc.body, false)
    K.log(string.format("fight over (%s): %.1f s, %d swings asked, %d hits, %d steps back, %d flights, health %.0f, force %.2f, learned %.1f",
        why, (now - f.since) / 1000, npc.swings - f.swings, KinNative.hits(npc.body) - f.hits, f.steps, f.flights,
        npc.body:getBodyDamage():getOverallBodyHealth(), KinNative.force(npc.body), (npc.learned or 0) - f.learned), npc)
    K.Tactics.learn(npc)
    K.Loot.escaped(npc, now)
    npc.fighting = nil
    npc.quarry = nil
    npc.noFlight = nil
    npc.mendAt = nil    -- look for wounds at once
    npc.fails = 0
    npc.settleUntil = now + K.Npc.SETTLE_MS
    act.halt(npc)
end

-- It has been thrown down and is not there yet: no blow meets it, neither one at the ground nor one at the standing. (Seen
-- in game, 0.0.30: every shove was followed by a blow into the air)
local function falls(npc, zombie, now)
    if not KinNative.falling(zombie) then return false end
    local f = npc.fighting
    if not f then return true end
    if f.falls ~= zombie or now - f.fallSeen > 500 then
        f.falls, f.fallAt = zombie, now
        K.note(npc, "it falls: I wait until it lies there")
    end
    f.fallSeen = now
    return now - f.fallAt < C.FALL_MS
end

-- True while stepping; false when there is no room behind
local function stepBack(npc, now)
    local f = npc.fighting
    if f.closing then stopStep(npc) end
    f.closing = nil
    local angle = KinNative.wayBack(npc.body, C.STEP_TILES, C.LEASH)
    if K.Tactics.tied(npc, angle) then
        stopStep(npc)
        return false
    end
    if angle < 0 then
        if not f.cornered then
            f.cornered = true
            K.note(npc, "no room behind me")
        end
        stopStep(npc)
        return false
    end
    if not f.stepping then
        f.stepping, f.stepX, f.stepY, f.stepAngle = now, npc.body:getX(), npc.body:getY(), angle
    end
    KinNative.step(npc.body, angle)
    return true
end

-- False when the zombie cannot be reached
local function chase(npc, zombie, gap, now, act)
    stopStep(npc)
    if npc.quarry ~= zombie or gap < npc.quarryGap - 0.3 then
        npc.quarry, npc.quarryGap, npc.quarryAt = zombie, gap, now
    elseif now - npc.quarryAt > C.CHASE_MS then
        K.log(string.format("PROBLEM no closer than %.1f tiles to the zombie for %d s, leaving it alone", gap,
            C.CHASE_MS / 1000), npc)
        npc.quarry = nil
        npc.ignoreUntil = now + C.IGNORE_MS
        return false
    end
    act.setState(npc, "closing in", string.format("the zombie is %.1f tiles away", gap))
    act.setAim(npc, false, now)
    -- A walk that begins while the arms are still up ends at once: ask again soon
    if now >= npc.nextPath or (not act.busy(npc) and now >= npc.nextPath - C.REPATH_MS + 200) then
        npc.nextPath = now + C.REPATH_MS
        act.walk(npc, zombie:getCurrentSquare())
    end
    return true
end

-- Weapon up and wait: true while the zombie comes closer
local function await(npc, zombie, gap, now, act)
    local f = npc.fighting
    if f.idler == zombie then return false end
    -- Right behind a low fence it is about to climb over: do not lower the weapon now
    local climber = gap < C.KEEP_TILES and zombie:getTarget() == npc.body and KinNative.overFence(npc.body, zombie)
    if f.awaited ~= zombie or gap < f.awaitedGap - 0.3 then
        f.awaited, f.awaitedGap, f.awaitedAt = zombie, gap, now
    elseif now - f.awaitedAt > (climber and C.WAIT_MS * 4 or C.WAIT_MS) then
        f.idler = zombie    -- it does not come: go all the way to it, no more waiting
        return false
    end
    act.setState(npc, "ready", string.format("the zombie is %.1f tiles away, let it come", gap))
    act.halt(npc)
    act.setAim(npc, true, now)
    npc.body:faceThisObject(zombie)
    return true
end

-- Why to run, or nil. quick: how many of them sprint; limit: how many it can take (KinWastes/Tactics)
local function danger(health, standing, bleeding, around, force, quick, limit)
    local extra, fast = quick * K.Tactics.QUICK, (quick > 0 and string.format(", %d of them fast", quick) or "") .. string.format("; I can take %.1f", limit)
    if standing > 0 and force < C.WEAK and standing + extra >= math.max(C.WEAK_MANY, limit * C.WEAK_PART) then
        return string.format("%d of them and little strength left, %.2f", standing, force)
    end
    if around > 0 and around + extra >= limit then return string.format("%d of them around me%s", around, fast) end
    if standing == 0 then return nil end
    if standing + extra >= limit then return string.format("%d of them%s", standing, fast) end
    if health < C.HURT then return string.format("health %.0f", health) end
    if bleeding then return string.format("bleeding, health %.0f", health) end
    if health < C.WORN and standing >= 3 then return string.format("%d of them and health %.0f", standing, health) end
    return nil
end

-- Round corners and over fences; of two ways equally good the one towards the place it was sent to
-- Asked up to three times in one moment and answered once: with many zombies it takes 20 ms (seen in game, 0.0.18)
local function wayOut(npc, now)
    if npc.wayAt == now then return npc.wayTo end
    local o = npc.order
    local goal = o.kind == "go" and o.z == math.floor(npc.body:getZ())
    npc.wayAt, npc.wayTo = now, KinNative.retreat(npc.body, C.LEASH, goal and o.x or -1, goal and o.y or -1)
    return npc.wayTo
end

-- At a fence: true while there is nothing to do but wait for the climb to begin (Npc.lua waits for its end)
local function climbing(npc, now)
    local f = npc.fighting
    if not f.climb then return false end
    if f.climb == "turning" then f.climb = KinNative.climb(npc.body) end
    if f.climb == "refused" or now - f.climbAt > C.CLIMB_MS then
        if f.climb ~= "climbing" then K.note(npc, "the climb did not begin: " .. f.climb) end
        f.climb, f.nextRun, f.movedAt = nil, now, now
        return false
    end
    return true
end

-- Out of a window: true while it is being smashed and climbed through
local function leaving(npc, now, act)
    local f = npc.fighting
    if not f.exit then return false end
    if npc.entry and act.busy(npc) then return true end
    if npc.entry then
        npc.action = nil
        if K.Windows.step(npc, now, act.start, act.walk) == "busy" then return true end
    end
    f.exit, npc.entry = nil, nil
    f.nextRun, f.movedAt = now, now
    return false
end

local function runAway(npc, now, act)
    local body, f = npc.body, npc.fighting
    local square = wayOut(npc, now)
    if not square then return false end
    local fence = KinNative.fence(body)
    if fence == "window" then
        local here = body:getCurrentSquare()
        local window = here:getWindowTo(square)
        if not window or KinNative.climb(body) ~= "window" then return false end
        act.halt(npc)
        KinNative.run(body, false)
        f.sprinting = nil
        K.log("out of the window to " .. square:getX() .. "," .. square:getY(), npc)
        K.Windows.flee(npc, window, here, square)
        f.exit = true
        return leaving(npc, now, act)
    end
    local holder = fence ~= "" and now - (f.fenceShove or -C.FENCE_MS) >= C.FENCE_MS and KinNative.nearestZombie(body, C.HELD_TILES) or nil
    if holder and not holder:isOnFloor() and not KinNative.falling(holder) then
        f.fenceShove, f.breaking, f.shoved = now, now, false
        act.setState(npc, "breaking free", string.format("one is %.1f tiles away and would pull me off the fence", gapTo(body, holder)))
        return true
    end
    if fence ~= "" then
        act.halt(npc)
        K.note(npc, "over a " .. fence .. " fence to " .. square:getX() .. "," .. square:getY())
        f.climb, f.climbAt = "turning", now
        climbing(npc, now)
        return true
    end
    f.nextRun, f.stood, f.turnAt = now + C.RERUN_MS, nil, now + (f.goal == square and C.SAME_MS or C.TURN_MS)
    -- There, and back, and there again gets nobody anywhere
    if f.goal and f.goal ~= square and f.before == square and act.busy(npc) and now - f.goalAt < C.BACK_MS then
        K.note(npc, string.format("not back to %d,%d again, on to %d,%d", square:getX(), square:getY(), f.goal:getX(), f.goal:getY()))
        square = f.goal
    end
    if f.goal ~= square then
        K.note(npc, string.format("running to %d,%d, %.1f tiles%s", square:getX(), square:getY(),
            K.Loot.tiles(body, square), act.busy(npc) and ", in the stride" or ""))
        f.before, f.goalAt = f.goal, now
    end
    -- Still the same place: do not stop for it
    if f.goal ~= square or not act.busy(npc) then act.walk(npc, square) end
    f.goal = square
    KinNative.run(body, true)
    return true
end

-- Run, or sprint as a player does with one at the heels, and catch breath again as soon as there is room
local function pace(npc)
    local body, f = npc.body, npc.fighting
    local breath = body:getStats():get(CharacterStat.ENDURANCE)
    local close = KinNative.around(body, f.sprinting and C.SPRINT_FAR or C.SPRINT_TILES) > 0
    local on = close and (f.sprinting or breath > C.SPRINT_BREATH) and breath > 0.5
    if on == (f.sprinting or false) then return end
    f.sprinting = on
    KinNative.sprint(body, on)
    K.note(npc, string.format(on and "sprinting, one is right behind me, breath %.2f"
        or close and "out of breath, %.2f: running, no sprint" or "some way ahead: running, no sprint, breath %.2f", breath))
end

local function stopRunning(npc, act)
    npc.fighting.sprinting, npc.wayAt = nil, nil
    if npc.fighting.exit then npc.fighting.exit, npc.entry = nil, nil end
    npc.fighting.fleeing, npc.fighting.breaking, npc.fighting.climb, npc.fighting.goal = nil, nil, nil, nil
    KinNative.safe(npc.body)
    KinNative.run(npc.body, false)
    act.halt(npc)
end

-- True while one that holds the runner is being shoved off
local function breakFree(npc, now, act)
    local body, f = npc.body, npc.fighting
    local x, y = body:getX(), body:getY()
    if not f.runX or math.abs(x - f.runX) + math.abs(y - f.runY) > 0.4 then f.runX, f.runY, f.movedAt = x, y, now end
    if not f.breaking and now - f.movedAt < C.HELD_MS then return false end
    local arms = KinNative.arms(body)
    local holder = KinNative.nearestZombie(body, C.HELD_TILES)
    if holder and (holder:isOnFloor() or KinNative.falling(holder)) then holder = nil end
    if not f.breaking and holder then
        f.breaking, f.shoved = now, false
        act.setState(npc, "breaking free", string.format("one is %.1f tiles away and I cannot get off", gapTo(body, holder)))
    end
    if not f.breaking then return false end
    if arms == "stunned" and now - f.breaking < C.FLEE_MS then return true end
    if (f.shoved and arms ~= "swinging") or (not holder and arms ~= "swinging") or now - f.breaking > C.BREAK_MS then
        f.breaking, f.movedAt, f.nextRun = nil, now, now
        local still = KinNative.nearestZombie(body, C.KEEP_TILES)
        if still and not still:isOnFloor() and not KinNative.falling(still) then
            f.breaks = (f.breaks or 0) + 1
            if (f.breaks >= C.BREAKS or f.exit) and KinNative.standing(body, C.TURN_ON_TILES) <= C.TURN_ON_MOST then
                f.breaks, f.turnedOn, npc.noFlight = 0, still, now + C.TURN_ON_MS
                return "turned"
            end
        end
        act.setAim(npc, false, now)
        act.setState(npc, "fleeing", "on again")
        return false
    end
    act.halt(npc)
    act.setAim(npc, true, now)
    if holder then body:faceThisObject(holder) end
    if holder and arms == "ready" and now - npc.aimSince >= C.AIM_MS and not f.shoved then
        f.shoved = true
        npc.swings = npc.swings + 1
        KinNative.attack(body, "shove")
    end
    return true
end

-- One or two sprinters cannot be shaken off when it limps or is out of breath: they run as long as they like. Better to
-- meet them standing, with what is left. From more than two it runs all the same
local function hopeless(npc)
    local body, why = npc.body, nil
    if KinNative.sprinters(body, C.LOST_TILES) > 0 and KinNative.hunters(body, C.LOST_TILES, false) <= C.FEW then
        local breath, pace = body:getStats():get(CharacterStat.ENDURANCE), KinNative.pace(body)
        if pace < C.LIMP then why = string.format("I run at %.0f%% of my best", pace * 100)
        elseif breath < (npc.spent and C.NEXT_BREATH or C.LAST_BREATH) and KinNative.sprinters(body, C.HEELS_TILES) > 0 then why = string.format("%.2f breath left", breath) end
    end
    if why and not npc.spent then
        K.log("no use in running from a sprinter, " .. why .. ": I stand. " .. KinNative.threats(body, C.HUNT_TILES), npc)
    end
    npc.spent = why
    return why ~= nil
end

-- True while running. why: the reason to begin, or nil
local function flee(npc, now, act, why)
    local body, f = npc.body, npc.fighting
    if not f.fleeing then
        if not why or (npc.noFlight and now < npc.noFlight) then return false end
        if not wayOut(npc, now) then
            npc.noFlight = now + C.NOWHERE_MS
            K.note(npc, "I would run (" .. why .. "), but there is nowhere to")
            return false
        end
        stopStep(npc)
        f.fleeing, f.nextRun = now, now
        f.runX, f.movedAt, f.stood, f.goal, f.before, f.breaks = nil, now, nil, nil, nil, 0
        f.flights = f.flights + 1
        npc.flights = (npc.flights or 0) + 1
        K.Loot.fear(npc, now)
        act.setState(npc, "fleeing", why)
        K.log("running away: " .. why .. ". " .. KinNative.threats(body, C.HUNT_TILES), npc)
        act.setAim(npc, false, now)
    end
    K.Loot.track(npc)
    K.Stealth.slam(npc, now)
    if climbing(npc, now) then return true end
    if not f.breaking and not f.exit and K.Mend.think(npc, now, act, true) then
        f.movedAt, f.nextRun = now, now
        return true
    end
    local held = breakFree(npc, now, act)
    if held == "turned" then
        K.log("it does not let me get away: that one first. " .. KinNative.threats(body, C.HUNT_TILES), npc)
        stopRunning(npc, act)
        return false
    end
    if held then return true end
    if leaving(npc, now, act) then return true end
    if npc.state == "mending" then
        f.sprinting = nil
        act.setState(npc, "fleeing", "on again")
    end
    pace(npc)
    if now - f.movedAt > C.STUCK_MS and f.goal and not f.exit and not f.stood and f.stuckAt ~= f.movedAt then
        f.stuckAt = f.movedAt
        K.log(string.format("PROBLEM running and not getting on: to %d,%d, %.1f tiles, %s, body %s, way %.1f tiles", f.goal:getX(), f.goal:getY(),
            K.Loot.tiles(body, f.goal), act.busy(npc) and "walking" or "no walk", tostring(npc.bodyState), body:getPathFindBehavior2():getPathLength()), npc)
    end
    local spent = now - f.fleeing
    local quick = KinNative.sprinters(body, C.LOST_TILES)
    if not f.climb and not f.exit and hopeless(npc) then
        stopRunning(npc, act)
        return false
    end
    if KinNative.standing(body, C.SAFE_TILES) == 0 and KinNative.hunters(body, C.LOST_TILES, false) == 0
            or spent > C.FLEE_MS then
        K.note(npc, string.format("ran for %.1f s, %d within %d tiles still after me", spent / 1000,
            KinNative.hunters(body, C.LOST_TILES, false), C.LOST_TILES))
        stopRunning(npc, act)
        return false
    end
    if spent > C.LEAD_MS and KinNative.standing(body, C.LEAD_TILES) == 0 then
        local left, health = KinNative.hunters(body, C.LOST_TILES, false), body:getBodyDamage():getOverallBodyHealth()
        -- With weak arms the second one would only make it run again (seen in game, 0.0.15: five times in a row)
        local few = KinNative.force(body) < C.WEAK and C.FEW - 1 or C.FEW
        if left + quick * K.Tactics.QUICK <= few and health >= C.WORN and KinNative.around(body, C.LEAD_TILES) == 0 then
            K.note(npc, string.format("ran for %.1f s, only %d still after me: let them come, one by one", spent / 1000, left))
            stopRunning(npc, act)
            return false
        end
    end
    -- In a place far from all of them it stays until somebody comes closer, and does not run on after every breath
    if f.stood and KinNative.standing(body, C.SAFE_TILES) == 0 and KinNative.around(body, C.LEAD_TILES) == 0 then
        if now - f.stood > C.LOST_MS and KinNative.hunters(body, C.HUNT_TILES, true) == 0 then
            K.note(npc, "nobody comes into sight, enough of running")
            stopRunning(npc, act)
            return false
        end
        return true
    end
    local turn = f.goal and act.busy(npc) and now >= (f.turnAt or 0)
        and math.abs(body:getX() - f.goal:getX() - 0.5) + math.abs(body:getY() - f.goal:getY() - 0.5) < C.TURN_TILES
    if turn or now >= f.nextRun or (not act.busy(npc) and now >= (f.standUntil or 0)) then
        if not runAway(npc, now, act) then
            -- Far from all of them already: stand and watch, ready to run on
            if KinNative.standing(body, C.READY_TILES * 2) == 0 then
                act.halt(npc)
                if not f.stood then
                    f.stood = now
                    K.note(npc, "no better place than this: standing and watching. " .. KinNative.threats(body, C.HUNT_TILES))
                end
                f.standUntil, f.nextRun = now + 500, now + 500
                return true
            end
            K.note(npc, "nowhere left to run, turning round. " .. KinNative.threats(body, C.HUNT_TILES))
            npc.noFlight = now + C.NOWHERE_MS
            stopRunning(npc, act)
            return false
        end
    end
    return true
end

-- A blow. False when the last ones met nothing, and this would be one more
local function blow(npc, now, how, sure)
    local body, f = npc.body, npc.fighting
    stopStep(npc)
    f.tightSince = nil
    local touched = KinNative.touched(body)
    if touched ~= f.touched then f.touched, f.missed = touched, 0 end
    if f.missed >= C.MISSES and not sure then return false end
    f.missed = f.missed + 1
    npc.nextSwing = now + C.SWING_MS
    npc.swings = npc.swings + 1
    KinNative.attack(body, how)
    return true
end

-- Why to finish one on the ground with the foot and not with the weapon; or nil. Aching arms take nothing off a stomp
-- (CombatManager.getHitDamage), and it wears out no weapon; but one has to stand right over it. Where neither is clearly
-- better it is now this, now that, as with players
local function foot(npc, zombie, crowd)
    local body, f = npc.body, npc.fighting
    local weapon = body:getPrimaryHandItem()
    if not weapon or not instanceof(weapon, "HandWeapon") or weapon:isBroken() then return "my hands are empty" end
    if KinNative.force(body) < C.WEAK then return string.format("my arms are weak, %.2f", KinNative.force(body)) end
    if crowd or not body:getWornItem(ItemBodyLocation.SHOES) then return nil end
    local choice = f.choice
    if not choice or choice.zombie ~= zombie or npc.swings - choice.swings >= C.CHANGE then
        local worn = weapon:getCondition() < C.WORN_PART * weapon:getConditionMax()
        local last = choice and choice.foot
        choice = { zombie = zombie, swings = npc.swings, foot = ZombRand(100) < (worn and C.FOOT_WORN or C.FOOT) }
        f.choice = choice
        if not choice.foot and last ~= false then
            f.footWhy = nil
            K.note(npc, "with the weapon this time: nobody else is close")
        end
    end
    return choice.foot and "nobody else is close, that spares the weapon" or nil
end

-- The face towards the enemy: towards the head of one on the ground, or its body when the head is out of reach
local function face(npc, zombie)
    local d = npc.fighting.down
    if zombie:isOnFloor() then KinNative.faceDown(npc.body, zombie, d ~= nil and d.zombie == zombie and d.stage > 1)
    else npc.body:faceThisObject(zombie) end
end

local function stepCloser(npc, angle, now)
    local body, f = npc.body, npc.fighting
    if K.Tactics.tied(npc, angle) then return stopStep(npc) end
    if f.stepping and not f.closing then stopStep(npc) end
    if not f.stepping then
        f.stepping, f.stepX, f.stepY, f.stepAngle, f.closing = now, body:getX(), body:getY(), angle, true
    end
    KinNative.step(body, angle)
end

-- One on the ground: over its head, where a blow counts three times, then the foot (why) or the weapon. The blow meets
-- what is in front of the body, as a player's does. Its head cannot be got at: the body; not that either: whatever is
-- there. False: see blow()
local function finishOff(npc, zombie, why, now, ready, crowd)
    local body, f = npc.body, npc.fighting
    if why and f.footWhy ~= why then
        f.footWhy = why
        K.note(npc, "with the foot: " .. why)
    end
    local stomps, d = why and true or false, f.down
    if not d or d.zombie ~= zombie or d.stomps ~= stomps then
        d = { zombie = zombie, stomps = stomps, stage = 1, at = now, seen = now }
        f.down = d
    end
    -- The time of the blows themselves does not count
    if now - d.seen > 300 then d.at = now end
    d.seen = now
    face(npc, zombie)
    local part, gap = KinNative.partInFront(body, zombie, stomps), stomps and KinNative.stompGap(body) or 0
    if (part == "head" or (d.stage > 1 and part == "body") or d.stage > 2) and gap >= 0 and gap < C.STOMP_TILES then
        d.at = now
        if ready then return blow(npc, now, stomps and "stomp" or "weapon") end
        stopStep(npc)
        return true
    end
    if now - d.at > (crowd and C.HURRY_MS or C.CLOSER_MS) then
        stopStep(npc)
        d.stage, d.at = d.stage + 1, now
        local front = part == "" and "nothing" or part
        if d.stage == 2 then
            K.note(npc, "I do not get to its head (in front of me: " .. front .. "), then the body")
        elseif stomps then
            f.noFoot = zombie
            K.note(npc, string.format("my foot does not get to it (%.2f, in front of me: %s), then with the weapon", gap, front))
        else
            K.note(npc, "nor to its body (in front of me: " .. front .. "), then whatever is there")
        end
        return true
    end
    stepCloser(npc, KinNative.angleDown(body, zombie, d.stage > 1), now)
    return true
end

-- One within reach, or nearly: swing, shove or step back. False: the blows do not get to it
local function strike(npc, zombie, gap, now, act)
    local body, f = npc.body, npc.fighting
    local near = range(body)
    act.setState(npc, "fighting", string.format("within reach, %.1f tiles", gap))
    act.halt(npc)
    act.setAim(npc, true, now)
    face(npc, zombie)
    local arms = KinNative.arms(body)
    f.awaited = nil     -- a zombie shoved away is awaited anew, with the weapon still up
    if arms == "swinging" or arms == "stunned" then
        stopStep(npc)
        return true
    end
    local crowd = KinNative.standing(body, C.CROWD_TILES) >= 2
    local ready = arms == "ready" and now - npc.aimSince >= C.AIM_MS and now >= npc.nextSwing
    if zombie:isOnFloor() then
        return finishOff(npc, zombie, f.noFoot ~= zombie and foot(npc, zombie, crowd) or nil, now, ready, crowd)
    end
    if falls(npc, zombie, now) then
        f.tightSince = nil
        -- With others about: room. Else over its head already, where the foot meets it as soon as it lies there
        if crowd then
            if arms == "recovering" and gap < C.KEEP_TILES then stepBack(npc, now) else stopStep(npc) end
        elseif KinNative.partInFront(body, zombie, true) == "head" then stopStep(npc)
        else stepCloser(npc, KinNative.angleDown(body, zombie, false), now) end
        return true
    end
    local tight = gap < near
    if not tight then f.tightSince = nil elseif not f.tightSince then f.tightSince = now end
    if ready and gap <= C.reach(body) then
        local biting = tostring(zombie:getCurrentActionContextStateName()) == "attack"
        local waited = f.tightSince and now - f.tightSince >= C.SHOVE_MS
        -- A blow of weak arms does next to nothing, but a shove may throw it down, under the foot
        if gap <= C.SHOVE_TILES and KinNative.force(body) < C.WEAK then
            return blow(npc, now, "shove", biting)
        end
        if not tight or biting or waited or not stepBack(npc, now) then return blow(npc, now, "weapon", biting) end
        return true
    end
    if tight or (crowd and arms == "recovering" and gap < C.KEEP_TILES) then stepBack(npc, now) else stopStep(npc) end
    return true
end

-- What the doorway needs (KinWastes/Tactics)
C.strike, C.stepCloser, C.stopStep, C.pace = strike, stepCloser, stopStep, pace

-- Neither a step nor a flight any more
function C.standFirm(npc, act)
    stopStep(npc)
    if npc.fighting.fleeing then stopRunning(npc, act) else act.halt(npc) end
end

-- The zombie at a window it could be hit through, and the square to do it from; or nil
local function atWindow(npc)
    local body = npc.body
    if npc.order.kind ~= "hold" then return nil end
    local zombie = KinNative.besieger(body, C.PANE_TILES)
    local sill = zombie and KinNative.sill(body, zombie)
    if not sill or (npc.order.strict and sill ~= body:getCurrentSquare()) then
        npc.paneTold = nil
        return nil
    end
    local window = sill:getWindowTo(zombie:getCurrentSquare())
    local whole = window ~= nil and not window:IsOpen() and not window:isSmashed()
    local weapon, about, why = body:getPrimaryHandItem(), KinNative.around(body, C.AROUND_TILES), nil
    if KinNative.force(body) < C.WEAK then why = "my arms are weak"
    elseif whole and about > C.PANE_MOST + (npc.fighting and npc.fighting.pane == zombie and 1 or 0) then why = string.format("%d of them about, the glass shall hold them as long as it can", about)
    elseif whole and (not weapon or not instanceof(weapon, "HandWeapon") or weapon:isBroken()) then why = "not with bare hands through the glass"
    elseif (whole or sill:getBrokenGlass()) and K.Mend.soleless(body) then why = "my shoes are done for, and there is glass on the floor" end
    if why and npc.paneTold ~= why then K.note(npc, "one is at the window, but " .. why) end
    npc.paneTold = why
    if why then return nil end
    return zombie, sill, whole
end

-- How far the body is from the edge of its square where the window is
local function toEdge(body, sill, zombie)
    local square = zombie:getCurrentSquare()
    local dx, dy = square:getX() - sill:getX(), square:getY() - sill:getY()
    if math.abs(dx) > math.abs(dy) then return dx > 0 and sill:getX() + 1 - body:getX() or body:getX() - sill:getX() end
    return dy > 0 and sill:getY() + 1 - body:getY() or body:getY() - sill:getY()
end

-- Up to the window and at it. False: that does not work
local function throughWindow(npc, zombie, sill, whole, gap, now, act)
    local body, f = npc.body, npc.fighting
    if f.pane ~= zombie then
        f.pane, f.paneAt, f.atSill = zombie, now, nil
        K.log(string.format("one is at the window, %.1f tiles away: hitting it through the %s before it is in. %s", gap,
            whole and "glass" or "open window", KinNative.threats(body, C.PANE_TILES)), npc)
    end
    if body:getCurrentSquare() == sill then f.atSill = true end
    if f.atSill and gap <= C.reach(body) then
        f.paneAt = now
        return strike(npc, zombie, gap, now, act)
    end
    -- On its way in already: it lands in front of the window, where the weapon waits for it
    if tostring(zombie:getCurrentActionContextStateName()):find("^climb") then
        stopStep(npc)
        act.setState(npc, "ready", "it climbs in, let it come")
        act.halt(npc)
        act.setAim(npc, true, now)
        body:faceThisObject(zombie)
        return true
    end
    if now - f.paneAt > C.CHASE_MS then return false end
    if f.atSill then
        act.setState(npc, "fighting", string.format("at the window, %.1f tiles", gap))
        act.halt(npc)
        act.setAim(npc, true, now)
        body:faceThisObject(zombie)
        -- Pressed against the wall already: it has to come closer itself
        if toEdge(body, sill, zombie) <= C.PANE_EDGE then
            stopStep(npc)
            return true
        end
        local angle = math.atan2(zombie:getY() - body:getY(), zombie:getX() - body:getX())
        stepCloser(npc, angle < 0 and angle + 2 * math.pi or angle, now)
        return true
    end
    stopStep(npc)
    act.setState(npc, "closing in", string.format("to the window at %d,%d", sill:getX(), sill:getY()))
    act.setAim(npc, false, now)
    if now >= npc.nextPath or (not act.busy(npc) and now >= npc.nextPath - C.REPATH_MS + 200) then
        npc.nextPath = now + C.REPATH_MS
        act.walk(npc, sill)
    end
    return true
end

-- Why not to walk up to those that are after it, or nil
local function unfit(body, zombie)
    local health, breath = body:getBodyDamage():getOverallBodyHealth(), body:getStats():get(CharacterStat.ENDURANCE)
    local hunters = math.max(KinNative.hunters(body, C.MEET_TILES, false), KinNative.around(body, C.AROUND_TILES))
    if hunters + KinNative.sprinters(body, C.MEET_TILES) * K.Tactics.QUICK > C.FEW then return string.format("%d of them", hunters) end
    if KinNative.company(body, zombie, C.COMPANY_TILES) >= C.COMPANY then return "it is not alone" end
    if health < C.WORN then return string.format("health %.0f", health) end
    if KinNative.force(body) < 0.5 then return string.format("weak arms, %.2f", KinNative.force(body)) end
    if breath < C.MEET_BREATH then return string.format("out of breath, %.2f", breath) end
    return nil
end

C.unfit = unfit

-- One or two are after it, but beat at a door or stand about somewhere: until 0.0.18 it stood and waited for them for as
-- long as they took. Called when there is nothing better to do. True while on the way.
function C.meet(npc, now, act)
    local body, m = npc.body, npc.meeting
    if m and now - m.seen > 1000 then m, npc.meeting = nil, nil end
    if not npc.fight or npc.rings or npc.order.kind ~= "hold" or npc.order.strict or (npc.meetAt and now < npc.meetAt)
            or (npc.ignoreUntil and now < npc.ignoreUntil) or (npc.vainUntil and now < npc.vainUntil) then return false end
    -- Or the one that beats at the house and wants somebody else (Npc.lua, besieged)
    if npc.goOut and KinNative.thumper(body, C.MEET_TILES) ~= npc.goOut then npc.goOut = nil end
    local zombie = KinNative.stalker(body, C.MEET_TILES) or npc.goOut
    if not zombie then
        npc.meeting, npc.meetTold = nil, nil
        return false
    end
    local gap, why = gapTo(body, zombie), unfit(body, zombie)
    if why then
        if npc.meetTold ~= why then K.note(npc, "I would go to meet it, but: " .. why) end
        npc.meeting, npc.meetTold = nil, why
        return false
    end
    if not m or m.zombie ~= zombie then
        m = { zombie = zombie, gap = gap, since = now, fails = 0 }
        npc.meeting = m
    end
    m.seen = now
    if not m.going then
        if gap < m.gap - C.MEET_CLOSER then m.gap, m.since = gap, now end
        if now - m.since < C.MEET_WAIT_MS then return false end
        m.going, m.pathAt = now, now
        K.log(string.format("it does not come: going to meet it, %.1f tiles. %s", gap, KinNative.threats(body, C.MEET_TILES)), npc)
    end
    local way = act.busy(npc) and now - m.going > K.Npc.LOOK_MS and body:getPathFindBehavior2():getPathLength() or 0
    if way > C.MEET_WAY or now - m.going > C.MEET_MS or m.fails > 2 then
        K.note(npc, way > C.MEET_WAY and string.format("%.0f tiles to it, not worth it", way) or "I do not get to it, let it come")
        npc.meeting, npc.meetAt = nil, now + C.MEET_AGAIN_MS
        act.halt(npc)
        return false
    end
    act.setState(npc, "going to meet it", string.format("%.1f tiles away", gap))
    if now >= m.pathAt then
        if m.walked and not act.busy(npc) then m.fails = m.fails + 1 end
        m.pathAt, m.walked = now + C.REPATH_MS, true
        act.walk(npc, zombie:getCurrentSquare())
    end
    return true
end

-- Does its order lead right among them?
local function among(npc, zombie)
    local o = npc.order
    if o.kind ~= "go" then return false end
    local dx, dy = o.x + 0.5 - zombie:getX(), o.y + 0.5 - zombie:getY()
    return dx * dx + dy * dy < C.COMPANY_TILES * C.COMPANY_TILES
end

-- Called every think. True: the fight has this moment, nothing else is to be done.
-- act = { halt, walk, busy, setAim, setState } comes from Npc.lua.
function C.think(npc, now, act)
    local body, Npc = npc.body, K.Npc
    local f = npc.fighting
    if f then f.now = now end
    if f and f.fleeing then
        if K.Tactics.seek(npc, now, act, KinNative.hunters(body, C.LOST_TILES, false), KinNative.sprinters(body, C.LOST_TILES)) then return true end
        if flee(npc, now, act) then return true end
        -- Safe, or turning round: go on below
    end
    -- Those that are after it count from farther away: do not wait until they are all around
    local health = body:getBodyDamage():getOverallBodyHealth()
    local standing = math.max(KinNative.standing(body, Npc.FIGHT_TILES), KinNative.hunters(body, C.HUNT_TILES, true))
    local bleeding = health < C.WORN and K.Mend.urgent(body)
    local around = (standing > 0 or KinNative.hunters(body, C.HUNT_TILES, false) > 0) and KinNative.around(body, C.AROUND_TILES) or 0
    -- Those after somebody else are as fast (seen in game, 0.0.41: "3 of them, 0 fast", and they were all sprinters)
    local quick = math.max(KinNative.sprinters(body, C.HUNT_TILES), around > 0 and KinNative.fastAround(body, C.AROUND_TILES) or 0)
    -- A sprinter after it counts from farther away: it will be here in a moment
    if standing > 0 or around > 0 then around = math.max(around, quick) end
    -- Those that stand about look all alike; it knows how many of them run in this world. (Seen in game, 0.0.44: "4 of them, 0
    -- fast", and it went for them. They were sprinters, and it died)
    local calm = around - KinNative.hunters(body, C.AROUND_TILES, false)
    if calm > 0 then quick = math.min(around, math.max(quick, math.floor(KinNative.sprinters(body, C.AROUND_TILES) + calm * KinNative.sprinterShare() + 0.5))) end
    local count = math.max(standing, around)
    if f and f.turnedOn and (f.turnedOn:isDead() or f.turnedOn:isOnFloor()) then f.turnedOn, npc.noFlight = nil, nil end
    local limit, how
    if count > 0 then limit, how = K.Tactics.limit(npc) end
    local why = npc.fight and count > 0 and danger(health, standing, bleeding, around, KinNative.force(body), quick, limit) or nil
    if why and hopeless(npc) then why = nil end
    if why and not f and K.Tactics.quiet(npc) then why = nil end
    -- One that could not be reached is still hit when it comes by itself
    local ignoring = npc.ignoreUntil and now < npc.ignoreUntil
    local radius = ignoring and C.reach(body) or Npc.FIGHT_TILES + (f and C.LINGER or 0)
    if npc.vainUntil and now < npc.vainUntil then radius = 0 end
    local zombie = npc.fight and KinNative.nearestZombie(body, radius) or nil
    -- It has come after all: from now on it counts again, or the fight would be over after every shove (0.0.13)
    if ignoring and zombie then npc.ignoreUntil, ignoring = nil, false end
    if f and f.hold and K.Tactics.hold(npc, now, act, zombie, zombie and gapTo(body, zombie), count, quick, bleeding) then return true end
    if not zombie and why and not (npc.noFlight and now < npc.noFlight) then
        if not wayOut(npc, now) then
            npc.noFlight = now + C.NOWHERE_MS
            why = nil
        end
    elseif not zombie then
        why = nil
    end
    local sill, whole
    if not zombie and not why and npc.fight and not ignoring and radius > 0 then zombie, sill, whole = atWindow(npc) end
    if f and zombie then f.last, f.goneAt = zombie, nil end
    if not zombie and not why then
        -- Behind a corner for a moment, not dead: the arms stay up. (Seen in game, 0.0.30: a fight over after 0.2 s, and the
        -- next one begun half a second later)
        if f and not ignoring and radius > 0 and f.last and not f.last:isDead() then
            f.goneAt = f.goneAt or now
            if now - f.goneAt < C.LULL_MS then
                stopStep(npc)
                act.setState(npc, "ready", "it is out of sight, but not gone")
                act.halt(npc)
                act.setAim(npc, true, now)
                return true
            end
        end
        if f then C.finish(npc, ignoring and "out of reach" or "nobody left", now, act) end
        return false
    end
    if not f and not why and not sill and K.Tactics.leave(npc, zombie, now) then
        -- Sent right among them: Npc.lua gives such an order up
        if among(npc, zombie) then npc.flights = C.MAX_FLIGHTS end
        return false
    end
    if not f then
        begin(npc, now, act)
        f = npc.fighting
        f.now = now
    end
    if count > 0 then K.Tactics.size(npc, now, count, quick, limit, how) end
    if not sill and K.Tactics.seek(npc, now, act, count, quick) then return true end
    if flee(npc, now, act, why) then return true end
    -- All of them are down: the wound first. One that gets up is run from (seen in game, 0.0.9: bled to death over them)
    if npc.mending or (bleeding and standing == 0) then
        if npc.aiming then npc.settleUntil = now + Npc.SETTLE_MS end
        stopStep(npc)
        if K.Mend.think(npc, now, act, true) then return true end
    end
    if not zombie then
        C.finish(npc, "nobody close", now, act)
        return false
    end

    if K.Gear.arm(npc, now, act) then
        act.setState(npc, "drawing a weapon", "my hands are empty")
        return true
    end

    if now - f.since > C.FRUITLESS_MS and not f.told and KinNative.hits(body) == f.hits and f.flights == 0 then
        f.told = true
        K.log("PROBLEM fighting for " .. C.FRUITLESS_MS / 1000 .. " s and hurt nobody. " .. Npc.snapshot(npc), npc)
    end
    local gap = gapTo(body, zombie)
    if sill then
        if throughWindow(npc, zombie, sill, whole, gap, now, act) then return true end
        K.note(npc, "I do not get at the one behind the window, let it come")
        npc.ignoreUntil = now + C.IGNORE_MS
        C.finish(npc, "it stays behind the window", now, act)
        return false
    end
    local crowd = KinNative.standing(body, C.CROWD_TILES) >= 2
    -- Only while the arms recover: two that just stand there would have it step to and fro for ever
    if gap <= C.reach(body) or (crowd and gap < C.KEEP_TILES and KinNative.arms(body) ~= "ready") then
        npc.quarry, f.idler = nil, nil
        if strike(npc, zombie, gap, now, act) then return true end
        K.log(string.format("PROBLEM %d blows in a row met nothing, leaving it alone. %s", C.MISSES, Npc.snapshot(npc)), npc)
        npc.vainUntil = now + C.IGNORE_MS
        C.finish(npc, "my blows do not get to it", now, act)
        return false
    end
    stopStep(npc)
    -- Several that come by themselves are awaited from afar: walking into them only helps them to get all around
    local coming = zombie:getTarget() == body and standing >= 2
    if (gap <= (KinNative.isSprinter(zombie) and C.QUICK_READY or C.READY_TILES) or coming) and not zombie:isOnFloor()
            and not falls(npc, zombie, now) and await(npc, zombie, gap, now, act) then return true end
    if KinNative.overFence(body, zombie) then
        npc.ignoreUntil = now + C.IGNORE_MS
        C.finish(npc, "it stays behind the fence", now, act)
        return false
    end
    local company = zombie:isOnFloor() and 0 or KinNative.company(body, zombie, C.COMPANY_TILES)
    if company >= C.COMPANY then
        npc.ignoreUntil = now + C.IGNORE_MS
        if among(npc, zombie) then npc.flights = C.MAX_FLIGHTS end
        C.finish(npc, string.format("%d of them together, I am not walking into that", company), now, act)
        return false
    end
    if chase(npc, zombie, gap, now, act) then return true end
    C.finish(npc, "out of reach", now, act)
    return false
end
