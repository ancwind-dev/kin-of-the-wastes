-- Time to itself: nobody about, nothing to look for, no need. Until 0.0.18 an NPC then stood where it was. Now it does
-- what a player does while waiting:
--   out in the open: into the nearest house it has been in, when nobody stands about there. Not into a strange one:
--   breaking in only to sit down is not worth an alarm, unless it is hurt or weak or it gets dark;
--   short of breath: it sits down (KinWastes/Needs);
--   in a house: first it shuts the doors behind it (KinWastes/Road), then a look out of a window, then a rest on a chair, then the next window;
--   in a cellar: up again, there is nothing to see down there;
--   no house to go to: it looks around, now this way, now that.
-- Only when KinWastes/Loot has found nothing to do or is switched off, and not when told to stay. Anything else,
-- a zombie first of all, ends it at once.

require "KinWastes/Journal"
require "KinWastes/Loot"
require "KinWastes/Needs"
require "KinWastes/Road"

local K = KinWastes
local S = {
    WATCH_MS = 20000,       -- at one window
    SIT_MS = { 60000, 150000 },     -- it stays on its chair for a while. (Until 0.0.44 it got up every 45 s, only to sit down again)
    UP_TILES = 12,          -- a room above the cellar may be so far to the side
    UP_MS = 120000,
    TURN_MS = 6000,         -- looking around: another way after this long
    BREATH = 0.85,          -- less than this is worth sitting down for
    WINDOW_TILES = 20,      -- a window farther away is not worth the way
    SHELTER_MS = 120000,    -- no house to go to: look for one again after this long ...
    NO_WAY_MS = 600000,     -- a house it did not get into is left alone so long
    FRAIL_MS = 20000,       -- ... and so soon when it is hurt or weak: the street is no place for it
    TRIES = 2,              -- walks to one window
    GAP_MS = 500,           -- it was at something else if so long has passed
}
K.Leisure = S

local L, N = K.Loot, K.Needs

local SIDES = { { 0, -1 }, { 1, 0 }, { 0, 1 }, { -1, 0 } }

-- A window of this house to look out of, not one it has just looked out of, and the square to stand on
local function pickWindow(npc)
    local body, here = npc.body, npc.body:getCurrentSquare()
    local house = L.houseOf(here)
    local best, bestGap
    if not house then return nil end
    local rooms = house:getRooms()
    for i = 0, rooms:size() - 1 do
        local room = rooms:get(i):getIsoRoom()
        local squares = room and rooms:get(i):getZ() == here:getZ() and room:getSquares()
        for j = 0, squares and squares:size() - 1 or -1 do
            local square = squares:get(j)
            local gap = L.tiles(body, square)
            if gap < S.WINDOW_TILES and (not best or gap < bestGap) and square:isFree(false) then
                for _, d in ipairs(SIDES) do
                    local out = getCell():getGridSquare(square:getX() + d[1], square:getY() + d[2], square:getZ())
                    local window = out and out:isOutside() and square:getWindowTo(out)
                    if window and not npc.lookedOut[window] and not window:isBarricaded() then
                        local curtain = window:HasCurtains()
                        if not curtain or curtain:IsOpen() then
                            best, bestGap = { window = window, square = square, out = out, tries = 0 }, gap
                        end
                    end
                end
            end
        end
    end
    return best
end

local function drop(npc)
    npc.leisure = nil
end
S.drop = drop

local function watch(npc, now, act)
    local job, body = npc.leisure, npc.body
    if body:getCurrentSquare() ~= job.square then
        if act.busy(npc) and npc.action == job.action then return true end
        job.tries = job.tries + 1
        if job.tries > S.TRIES or job.since then
            npc.lookedOut[job.window] = true
            drop(npc)
            return false
        end
        act.setState(npc, "going to the window", string.format("at %d,%d, nothing else to do", job.square:getX(), job.square:getY()))
        act.walk(npc, job.square)
        job.action = npc.action
        return true
    end
    if act.busy(npc) and npc.action == job.action and not job.since then return true end    -- the last steps
    if not job.since then
        job.since = now
        act.halt(npc)
        act.setState(npc, "keeping a lookout", string.format("at the window at %d,%d", job.square:getX(), job.square:getY()))
    end
    body:faceLocation(job.out:getX(), job.out:getY())
    if now - job.since < S.WATCH_MS then return true end
    npc.lookedOut[job.window] = true
    npc.sitNext = true
    drop(npc)
    return false
end

local function sit(npc, now, act)
    return N.sit(npc, now, act, "nothing to do for now", S.SIT_MS[1] + ZombRand(S.SIT_MS[2] - S.SIT_MS[1] + 1))
end

-- Out of the cellar: the nearest room above it
local function above(body)
    local best, bestGap
    local bx, by = math.floor(body:getX()), math.floor(body:getY())
    for x = bx - S.UP_TILES, bx + S.UP_TILES do
        for y = by - S.UP_TILES, by + S.UP_TILES do
            local square = getCell():getGridSquare(x, y, 0)
            local gap = square and square:getRoom() and square:isFree(false) and L.tiles(body, square)
            if gap and (not best or gap < bestGap) then best, bestGap = square, gap end
        end
    end
    return best
end

local function lookAround(npc, now, act)
    act.halt(npc)
    act.setState(npc, "looking around", "nothing to do, and no house to go to")
    if not npc.turnAt or now >= npc.turnAt then
        npc.turnAt = now + S.TURN_MS
        local side = SIDES[ZombRand(4) + 1]
        npc.lookX, npc.lookY = math.floor(npc.body:getX()) + side[1] * 5, math.floor(npc.body:getY()) + side[2] * 5
    end
    npc.body:faceLocation(npc.lookX, npc.lookY)
    return true
end

-- True while it is busy with that. act comes from Npc.lua.
function S.think(npc, now, act)
    local body, order = npc.body, npc.order
    if order.kind ~= "hold" or order.strict or npc.rings or not (npc.lootAt or npc.noLoot) or not L.safe(body) then
        drop(npc)
        return false
    end
    npc.lookedOut = npc.lookedOut or {}
    -- Something else came in between: choose anew
    if npc.leisureSeen and now - npc.leisureSeen > S.GAP_MS then drop(npc) end
    npc.leisureSeen = now
    if npc.leisure and (npc.leisure.since or npc.action == npc.leisure.action or not npc.leisure.action) then
        if watch(npc, now, act) then return true end
    end
    drop(npc)
    local here = body:getCurrentSquare()
    if not here then return false end
    if not here:getRoom() then
        if not npc.denAt or now >= npc.denAt then
            -- It set out for one and is still out here: no way in there. (Seen in game, 0.0.26: twice to the same shut
            -- house, two hours in the street in between)
            npc.noWayIn = npc.noWayIn or {}
            if npc.denGoal then npc.noWayIn[npc.denGoal] = now + S.NO_WAY_MS end
            if not npc.dens then
                npc.dens = {}
                for id, till in pairs(npc.noWayIn) do npc.dens[id] = now < till or nil end
            end
            npc.denGoal = nil
            npc.lootNow = now
            local den = npc.known and N.findShelter(npc, npc.dens, npc.known.been)
            -- Hurt and weak, or with the night coming, it is not choosy: any house with nobody about
            local evening = K.Plan.evening()
            local tired = npc.denless ~= nil
            if not den and (npc.frail or evening or tired) then den = N.findShelter(npc, npc.dens) end
            if den then
                npc.dens[den.id], npc.denGoal = true, den.id
                if npc.frail then return act.goTo(npc, den.square, "in no state to stay out here, " .. npc.frail .. ": into that house", true) end
                if evening then return act.goTo(npc, den.square, "it gets dark, and I am out here: into that house", true) end
                if tired then return act.goTo(npc, den.square, "I have stood about out here long enough: into that house", true) end
                return act.goTo(npc, den.square, "nothing to do, and I do not like to stand about out here: into that house", true)
            end
            -- Soon a strange one will do, too (seen in game, 0.0.41: half an hour in the street, sprinters all around)
            npc.dens, npc.denAt = nil, now + ((npc.frail or evening or not tired) and S.FRAIL_MS or S.SHELTER_MS)
            npc.denless = true
        end
        return lookAround(npc, now, act)
    end
    npc.dens, npc.denGoal, npc.denless = nil, nil, nil
    if here:getZ() < 0 and not (npc.upAt and now < npc.upAt) then
        npc.upAt = now + S.UP_MS
        local up = above(body)
        if up and act.goTo(npc, up, "nothing more to do down here: up again") then return true end
    end
    if K.Road.shutIn(npc, now, act) then return true end
    local breath = body:getStats():get(CharacterStat.ENDURANCE)
    if breath < S.BREATH and N.sit(npc, now, act, string.format("catching my breath, %.2f", breath), 0) then return true end
    if npc.sitNext then
        npc.sitNext = nil
        if sit(npc, now, act) then return true end
    end
    local job = pickWindow(npc)
    if not job then
        -- All of them, or there are none: from the first one again, after a rest
        npc.lookedOut = {}
        if sit(npc, now, act) then return true end
        return lookAround(npc, now, act)
    end
    npc.leisure = job
    return watch(npc, now, act)
end
