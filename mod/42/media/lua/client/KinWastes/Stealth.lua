-- Not being noticed, by the player's own means and with the game's own reckoning of it:
--   crouched  as long as there are some in sight that have not noticed it, on its way past them, at a cupboard or walking up
--             to one. The game does the rest: zombies see and hear somebody crouched later, the better the skills, and it
--             costs more breath. It gets up when one is after it, to run, and to strike;
--   doors     on the run it pulls the door shut behind itself, when nobody is at its heels: they have to break it first.
-- How early it thinks of it is a matter of what it has been through: one that is new to this walks upright up to those
-- somebody hardened has long been creeping past.

require "KinWastes/Journal"

local K = KinWastes
local H = {
    TILES = { bare = 7, steady = 11, hard = 14 },   -- from this far on it creeps ...
    KNOWS = { burglar = 3, hunter = 3, soldier = 1 },   -- ... these from farther still
    MORE = 2,               -- and on until they are so much farther away
    UP_MS = 2000,           -- nobody in sight for so long: up again
    HUNTED_TILES = 14,      -- somebody closer than this after it: no use hiding
    STRIKE_TILES = 2.5,     -- in a fight it gets up this close to the next one
    BREATH = 0.25,          -- creeping costs breath
    DOOR_MS = 1500,         -- so long after going through a door it thinks of shutting it
    DOOR_CLEAR = 0.8,       -- out of the doorway by so much ...
    DOOR_REACH = 2,         -- ... and not farther than an arm and a step away
    DOOR_HEELS = 3,         -- with one closer than this there is no time for it
    DOOR_OTHERS = 4,        -- somebody of ours this close still wants to get through
}
K.Stealth = H

local BUSY = { "^climb", "^sit", "^onbed", "^getup", "^openwindow", "^smash" }

local function reach(npc)
    local past = npc.past
    return (H.TILES[past and past.year or "steady"] or H.TILES.steady) + (past and H.KNOWS[past.trade] or 0)
end

-- Why it should be upright, or nil
local function upright(npc)
    local body = npc.body
    if body:isAsleep() then return "asleep" end
    for _, pattern in ipairs(BUSY) do
        if tostring(npc.bodyState):find(pattern) then return "busy" end
    end
    if npc.order.hurry or body:isRunning() or (npc.fighting and npc.fighting.fleeing) then return "running" end
    if KinNative.hunters(body, H.HUNTED_TILES, false) > 0 then return "noticed" end
    if body:getStats():get(CharacterStat.ENDURANCE) < H.BREATH then return "out of breath" end
    if npc.fighting and (npc.aiming or KinNative.nearestZombie(body, H.STRIKE_TILES)) then return "about to strike" end
    return nil
end

function H.think(npc, now)
    local body, c = npc.body, npc.crouched
    local why = upright(npc)
    local count = not why and KinNative.standing(body, reach(npc) + (c and H.MORE or 0)) or 0
    if c then
        if count > 0 then c.seen = now end
        if not why and now - c.seen < H.UP_MS then return end
        body:setSneaking(false)
        npc.crouched = nil
        K.note(npc, string.format("upright again after %.1f s: %s", (now - c.since) / 1000, why or "nobody near any more"))
        return
    end
    if count == 0 then return end
    body:setSneaking(true)
    npc.crouched = { since = now, seen = now }
    K.note(npc, string.format("crouching: %d about that have not noticed me. %s", count, KinNative.threats(body, reach(npc))))
end

-- Some stand close that it cannot get at and that do not know of it (behind a low fence, say): no place to stay
function H.shy(npc, now)
    return npc.ignoreUntil ~= nil and now < npc.ignoreUntil and KinNative.standing(npc.body, K.Npc.FIGHT_TILES) > 0
        and KinNative.hunters(npc.body, K.Combat.HUNT_TILES, false) == 0
end

----- the door behind it -----

local function awaited(body, door)
    local function near(other)
        return other ~= body and not other:isDead() and math.floor(other:getZ()) == math.floor(body:getZ())
            and K.Loot.tiles(other, door.from) < H.DOOR_OTHERS
    end
    for _, npc in ipairs(K.npcs) do if near(npc.body) then return true end end
    local player = getSpecificPlayer(0)
    return player ~= nil and near(player)
end

-- Called all the time while it runs. As a click on the door in passing: that takes a player no time either
function H.slam(npc, now)
    local body, f = npc.body, npc.fighting
    local here, last = body:getCurrentSquare(), f.square
    f.square = here
    if here and last and here ~= last and here:getZ() == last:getZ()
            and math.abs(here:getX() - last:getX()) + math.abs(here:getY() - last:getY()) == 1 then
        local thing = last:getDoorTo(here)
        if thing and instanceof(thing, "IsoDoor") and thing:IsOpen() and not thing:isBarricaded() and IsoDoor.getGarageDoorIndex(thing) == -1 then
            f.door = { thing = thing, from = last, at = now, x = (here:getX() + last:getX()) / 2 + 0.5, y = (here:getY() + last:getY()) / 2 + 0.5 }
        end
    end
    local door = f.door
    if not door then return end
    local dx, dy = body:getX() - door.x, body:getY() - door.y
    local gap = math.sqrt(dx * dx + dy * dy)
    if gap > H.DOOR_REACH or now - door.at > H.DOOR_MS or here == door.from or not door.thing:IsOpen() then
        f.door = nil
        return
    end
    if gap < H.DOOR_CLEAR then return end
    f.door = nil
    if KinNative.around(body, H.DOOR_HEELS) > 0 or awaited(body, door) then return end
    door.thing:ToggleDoor(body)
    K.log(string.format("%s the door behind me at %d,%d", door.thing:IsOpen() and "could not shut" or "shut", door.from:getX(), door.from:getY()), npc)
end

function H.describe(npc)
    return string.format("%s, creeps from %d tiles on", npc.crouched and "crouched" or "upright", reach(npc))
end
