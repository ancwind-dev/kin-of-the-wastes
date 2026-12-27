-- How an NPC fights. The game swings the weapon only at a zombie farther than its shortest range (0.61 for a bat) and
-- shoves a closer one, which hurts nobody. So distance is everything:
--   ready     the weapon is up before the zombie arrives, and the zombie is let come;
--   fighting  swing at one within reach; between swings step back, face to the enemy, if there are several;
--   closing in  only on one that does not come by itself;
--   fleeing   too many of them, or badly hurt: run, and think again when they are far.
-- Where to step or run is KinNative.wayBack: away from all of them, not into a wall, not away from the player for good.

require "KinWastes/Journal"

local K = KinWastes
local C = {
    AIM_MS = 400,           -- weapon up for this long before the first swing
    SWING_MS = 150,         -- between tries; the game itself decides when the arms are free
    READY_TILES = 3.5,      -- a zombie this close is awaited with the weapon up ...
    WAIT_MS = 1800,         -- ... unless it is no closer for this long
    TIGHT = 0.12,           -- closer than the weapon's shortest range plus this: no room to swing
    SHOVE_MS = 900,         -- without room this long: shove after all
    CROWD_TILES = 3,        -- zombies this close count as "several at once"
    KEEP_TILES = 2.2,       -- against several: step back while the next one is closer than this
    STEP_TILES = 1.5,       -- room needed behind for a step back
    REPATH_MS = 700,        -- while chasing something that moves
    CHASE_MS = 5000,        -- a zombie not one step closer for this long cannot be reached ...
    IGNORE_MS = 8000,       -- ... and is left alone for a while
    FRUITLESS_MS = 15000,   -- fighting without hurting anything
    MANY = 4,               -- standing zombies within FIGHT_TILES that are too many
    HURT = 45,              -- health below which one is too many
    WORN = 70,              -- health below which three are
    FLEE_TILES = { 9, 6, 4 },   -- how far to run, tried in this order
    RERUN_MS = 2500,        -- while running: look for the best way again
    SAFE_TILES = 11,        -- nobody closer: safe
    FLEE_MS = 15000,        -- think again after this long at the latest
    LEASH = 30,             -- do not run farther than this from the player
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
    npc.fighting = { since = now, hits = KinNative.hits(npc.body), swings = npc.swings, steps = 0, flights = 0 }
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
    f.steps = f.steps + 1
    local line = string.format("stepped back %.1f tiles in %.1f s, %.1f of them the way I wanted, body %s", moved,
        spent / 1000, along, tostring(npc.body:getCurrentActionContextStateName()))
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
    K.log(string.format("fight over (%s): %.1f s, %d swings asked, %d hits, %d steps back, %d flights, health %.0f", why,
        (now - f.since) / 1000, npc.swings - f.swings, KinNative.hits(npc.body) - f.hits, f.steps, f.flights,
        npc.body:getBodyDamage():getOverallBodyHealth()), npc)
    npc.fighting = nil
    npc.quarry = nil
    npc.fails = 0
    npc.settleUntil = now + K.Npc.SETTLE_MS
    act.halt(npc)
end

-- True while stepping; false when there is no room behind
local function stepBack(npc, now)
    local f = npc.fighting
    local angle = KinNative.wayBack(npc.body, C.STEP_TILES, C.LEASH)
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
    if f.awaited ~= zombie or gap < f.awaitedGap - 0.3 then
        f.awaited, f.awaitedGap, f.awaitedAt = zombie, gap, now
    elseif now - f.awaitedAt > C.WAIT_MS then
        f.idler = zombie    -- it does not come: go all the way to it, no more waiting
        return false
    end
    act.setState(npc, "ready", string.format("the zombie is %.1f tiles away, let it come", gap))
    act.halt(npc)
    act.setAim(npc, true, now)
    npc.body:faceThisObject(zombie)
    return true
end

-- Why to run, or nil
local function danger(health, standing)
    if standing == 0 then return nil end
    if standing >= C.MANY then return string.format("%d of them", standing) end
    if health < C.HURT then return string.format("health %.0f", health) end
    if health < C.WORN and standing >= 3 then return string.format("%d of them and health %.0f", standing, health) end
    return nil
end

local function runAway(npc, now, act)
    local body, f = npc.body, npc.fighting
    for _, tiles in ipairs(C.FLEE_TILES) do
        local angle = KinNative.wayBack(body, tiles, C.LEASH)
        if angle >= 0 then
            local square = getCell():getGridSquare(math.floor(body:getX() + math.cos(angle) * tiles),
                math.floor(body:getY() + math.sin(angle) * tiles), math.floor(body:getZ()))
            if square then
                f.nextRun = now + C.RERUN_MS
                act.walk(npc, square)
                KinNative.run(body, true)
                return true
            end
        end
    end
    return false
end

-- True while running
local function flee(npc, now, act, why)
    local body, f = npc.body, npc.fighting
    if not f.fleeing then
        if not why or (f.noFlight and now < f.noFlight) then return false end
        stopStep(npc)
        act.setAim(npc, false, now)
        if not runAway(npc, now, act) then
            f.noFlight = now + 2000
            K.note(npc, "I would run (" .. why .. "), but there is nowhere to")
            return false
        end
        f.fleeing = now
        f.flights = f.flights + 1
        npc.flights = (npc.flights or 0) + 1
        act.setState(npc, "fleeing", why)
        K.log("running away: " .. why .. ". " .. KinNative.threats(body, K.Npc.FIGHT_TILES), npc)
        return true
    end
    if KinNative.standing(body, C.SAFE_TILES) == 0 or now - f.fleeing > C.FLEE_MS then
        K.note(npc, string.format("ran for %.1f s", (now - f.fleeing) / 1000))
        f.fleeing = nil
        KinNative.run(body, false)
        act.halt(npc)
        return false
    end
    if (now >= f.nextRun or not act.busy(npc)) and not runAway(npc, now, act) then
        K.note(npc, "nowhere left to run, turning round")
        f.fleeing, f.noFlight = nil, now + 3000
        KinNative.run(body, false)
        act.halt(npc)
        return false
    end
    return true
end

-- One within reach, or nearly: swing, shove or step back
local function strike(npc, zombie, gap, now, act)
    local body, f = npc.body, npc.fighting
    local near = range(body)
    act.setState(npc, "fighting", string.format("within reach, %.1f tiles", gap))
    act.halt(npc)
    act.setAim(npc, true, now)
    body:faceThisObject(zombie)
    local arms = KinNative.arms(body)
    if arms == "swinging" then
        stopStep(npc)
        return
    end
    local crowd = KinNative.standing(body, C.CROWD_TILES) >= 2
    local ready = arms == "ready" and now - npc.aimSince >= C.AIM_MS and now >= npc.nextSwing
    local tight = gap < near and not zombie:isOnFloor()
    if not tight then f.tightSince = nil elseif not f.tightSince then f.tightSince = now end
    if ready and gap <= C.reach(body) then
        local biting = tostring(zombie:getCurrentActionContextStateName()) == "attack"
        local waited = f.tightSince and now - f.tightSince >= C.SHOVE_MS
        if not tight or biting or waited or not stepBack(npc, now) then
            stopStep(npc)
            f.tightSince = nil
            npc.nextSwing = now + C.SWING_MS
            npc.swings = npc.swings + 1
            KinNative.attack(body)
        end
        return
    end
    if tight or (crowd and arms == "recovering" and gap < C.KEEP_TILES) then stepBack(npc, now) else stopStep(npc) end
end

-- Called every think. True: the fight has this moment, nothing else is to be done.
-- act = { halt, walk, busy, setAim, setState } comes from Npc.lua.
function C.think(npc, now, act)
    local body, Npc = npc.body, K.Npc
    local f = npc.fighting
    if f then f.now = now end
    if f and f.fleeing then
        if flee(npc, now, act) then return true end
        -- Safe, or turning round: go on below
    end
    -- One that could not be reached is still hit when it comes by itself
    local ignoring = npc.ignoreUntil and now < npc.ignoreUntil
    local radius = ignoring and C.reach(body) or Npc.FIGHT_TILES
    local zombie = npc.fight and KinNative.nearestZombie(body, radius) or nil
    if not zombie then
        if f then C.finish(npc, ignoring and "out of reach" or "nobody left", now, act) end
        return false
    end
    if not f then
        begin(npc, now, act)
        f = npc.fighting
        f.now = now
    end
    local health = body:getBodyDamage():getOverallBodyHealth()
    if flee(npc, now, act, danger(health, KinNative.standing(body, Npc.FIGHT_TILES))) then return true end

    if now - f.since > C.FRUITLESS_MS and not f.told and KinNative.hits(body) == f.hits and f.flights == 0 then
        f.told = true
        K.log("PROBLEM fighting for " .. C.FRUITLESS_MS / 1000 .. " s and hurt nobody. " .. Npc.snapshot(npc), npc)
    end
    local gap = gapTo(body, zombie)
    local crowd = KinNative.standing(body, C.CROWD_TILES) >= 2
    -- Only while the arms recover: two that just stand there would have it step to and fro for ever
    if gap <= C.reach(body) or (crowd and gap < C.KEEP_TILES and KinNative.arms(body) ~= "ready") then
        npc.quarry, f.idler = nil, nil
        strike(npc, zombie, gap, now, act)
        return true
    end
    stopStep(npc)
    if gap <= C.READY_TILES and not zombie:isOnFloor() and await(npc, zombie, gap, now, act) then return true end
    if chase(npc, zombie, gap, now, act) then return true end
    C.finish(npc, "out of reach", now, act)
    return false
end
