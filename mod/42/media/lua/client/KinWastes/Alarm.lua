-- House alarms. Like a player, an NPC cannot know beforehand which house has one: it goes off when a window or door is
-- forced. While it rings, zombies come from hundreds of tiles around, and they stay about afterwards. So: out of there
-- at once and well away, and not back into that house for hours. An order of the player stands, whatever rings.
-- In the game: AmbientStreamManager.doAlarm, zombie.iso.Alarm (it rings for about 49 seconds).

require "KinWastes/Journal"
require "KinWastes/Loot"

local K = KinWastes
local A = {
    LOOK_MS = 500,
    HEAR_TILES = 40,        -- an alarm farther away is no concern
    AWAY_TILES = { 26, 20, 15 },    -- so far from it is good enough, if there is a place; else the next best
    BETTER = 3,             -- a place must be so much farther than here
    AGAIN_MS = 8000,        -- no way there, or nowhere to go: think again after this long
    SHUN_TILES = 18,        -- so far around it does not go by itself ...
    SHUN_HOURS = 6,         -- ... for so many hours of the world
    RUN_BREATH = 0.5,       -- with less breath it walks
}
K.Alarm = A

local function gap(body, ring)
    local dx, dy = body:getX() - ring.x - 0.5, body:getY() - ring.y - 0.5
    return math.sqrt(dx * dx + dy * dy)
end

local function hoursNow()
    return getGameTime():getWorldAgeHours()
end

-- Within earshot of one that rings now? npc.rings is that alarm. Called every think, asleep or not.
function A.listen(npc, now)
    if npc.listenAt and now < npc.listenAt then return end
    npc.listenAt = now + A.LOOK_MS
    local x, y = KinNative.alarm(npc.body):match("^(-?%d+),(-?%d+)$")
    local ring = x and { x = tonumber(x), y = tonumber(y) } or nil
    if ring and gap(npc.body, ring) > A.HEAR_TILES then ring = nil end
    local before = npc.rings
    if not ring then
        npc.rings = nil
        if before then K.log("the alarm is silent, but those it has called are still about", npc) end
        return
    end
    if before and before.x == ring.x and before.y == ring.y then return end
    npc.rings, npc.ringAt = ring, nil
    npc.shuns = npc.shuns or {}
    for i = #npc.shuns, 1, -1 do
        if hoursNow() >= npc.shuns[i].till then table.remove(npc.shuns, i) end
    end
    table.insert(npc.shuns, { x = ring.x, y = ring.y, till = hoursNow() + A.SHUN_HOURS })
    K.log(string.format("a house alarm rings at %d,%d, %.0f tiles away: they will come from everywhere. Not going there for %d h",
        ring.x, ring.y, gap(npc.body, ring), A.SHUN_HOURS), npc)
end

-- Is that square near a house whose alarm went off not long ago?
function A.shunned(npc, square)
    for _, s in ipairs(npc.shuns or {}) do
        local dx, dy = square:getX() - s.x, square:getY() - s.y
        if dx * dx + dy * dy < A.SHUN_TILES * A.SHUN_TILES and hoursNow() < s.till then return true end
    end
    return false
end

-- Under the open sky, away from the alarm and nobody about; the nearest of those
local function refuge(npc, ring)
    local body, here = npc.body, gap(npc.body, npc.rings)
    for _, far in ipairs(A.AWAY_TILES) do
        local best, bestCost
        for i = 0, 15 do
            local angle = math.pi * i / 8
            local x = math.floor(ring.x + 0.5 + math.cos(angle) * far)
            local y = math.floor(ring.y + 0.5 + math.sin(angle) * far)
            local square = far > here + A.BETTER and getCell():getGridSquare(x, y, 0) or nil
            if square and square:isFree(false) and square:isOutside() and K.Loot.leashed(square)
                    and not K.Loot.feared(npc, square) and KinNative.crowd(body, x, y, K.Loot.CROWD_TILES) == 0 then
                local cost = K.Loot.tiles(body, square)
                if not best or cost < bestCost then best, bestCost = square, cost end
            end
        end
        if best then return best end
    end
    return nil
end

-- True when it has just decided to leave: the order it gives itself then takes it there, through doors and windows
function A.think(npc, now, act)
    local ring, order = npc.rings, npc.order
    if not ring or order.hurry or gap(npc.body, ring) >= A.AWAY_TILES[1] or (npc.ringAt and now < npc.ringAt) then return false end
    npc.ringAt = now + A.AGAIN_MS
    if order.strict or (order.kind == "go" and not order.own) then
        if npc.ringTold ~= ring then K.log("I would leave because of the alarm, but I have an order", npc) end
        npc.ringTold = ring
        return false
    end
    npc.lootNow = now
    local square = refuge(npc, ring)
    if not square then
        if npc.ringTold ~= ring then K.log("I would leave because of the alarm, but I know no better place", npc) end
        npc.ringTold = ring
        return false
    end
    K.Loot.drop(npc)
    npc.heading = nil
    if not act.goTo(npc, square, string.format("away from the alarm, now %.0f tiles from it", gap(npc.body, ring))) then return false end
    npc.order.hurry = true
    return true
end

-- On the way there: run while the breath lasts
function A.hurries(npc)
    return npc.order.hurry == true and npc.body:getStats():get(CharacterStat.ENDURANCE) > A.RUN_BREATH
end
