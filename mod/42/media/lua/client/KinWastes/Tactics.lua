-- Thinking before a fight, and in it. Combat.lua knows how to swing, step and run; here it is decided what for:
--   the reckoning  how many of them, how many fast ones, against what this body can take right now: its weapon and its
--                  skill with it, arms, breath, health, and what it has learned. More than that is run from;
--   leaving be     those that have not noticed it and would be too many are not attacked: it goes out of their way;
--   the doorway    a crowd that has to come through one narrow place comes one by one (KinNative.doorway finds the place):
--                  stand on this side of it, fight there, and go when that fails;
--   the lesson     afterwards what it cost is held against the reckoning. A fight that cost dear makes more careful, and
--                  gives the idea with the doorway to one that did not have it. Kept in npc.past, saved with it.
-- Its mistakes have reasons, too: one that is new to this takes no notice of its aching arms until it has paid for that.
-- The numbers come from 144 fights in the journals of 0.0.22 to 0.0.27, nearly all against sprinters: one cost 0.1 health,
-- two 5, three 34, and five of thirteen died.

require "KinWastes/Journal"

local K = KinWastes
local T = {
    BASE = 4,               -- so many ordinary ones at once are too many for somebody healthy with a common weapon
    QUICK = 0.5,            -- a sprinter counts for so much more
    LEAST = 2,              -- one alone, fast or not, is never too many by number ...
    MOST = 4.4,             -- ... three sprinters always are, in the open
    BARE = 0.7,             -- without a weapon
    COMMON = 1.4,           -- the worth of a common weapon (Loot.weaponValue, with skill): bat with nails 1.4, nightstick 1.4 ...
    PER_WORTH = 0.13,       -- ... a metal bat in good hands 3.0, a worn cleaver 0.8
    WORN = 90,              -- health below which every point tells ...
    PER_HEALTH = 0.0075,    -- ... by so much
    BREATH = 0.5,
    YEARS = { bare = 0.93, steady = 1, hard = 1.08 },
    PICK = 0.7,             -- a fight that can be left alone is begun with no more than this part of what it can take
    PICK_TILES = { bare = 4, steady = 6, hard = 7 },    -- so far around it looks who else would come
    PICK_HEALTH = 70,
    QUIET_TILES = 2.5,      -- one closer than this will notice it anyway
    FORGET_MS = 5000,
    COSTLY = 15,            -- health lost: a lesson
    CHEAP = 2,
    HARD = 0.7,             -- a fight as big as this part of the reckoning, won for nothing: more sure of itself
    LESSON = 0.08, PRAISE = 0.04, WARIEST = -0.3, BOLDEST = 0.12,
    -- The doorway
    KNOW = { police = true, soldier = true, firefighter = true, burglar = true },   -- and everybody hardened
    HOLD_FROM = 0.7,        -- from this part of the reckoning on a doorway is better than the open
    HOLD_MOST = 1.9,        -- so many times what it could take in the open; three sprinters or five ordinary ones are fine
    HOLD_SHUT = 1.4,        -- ... with no other way out behind it
    HOLD_HEALTH = 70, HOLD_FORCE = 0.5, HOLD_BREATH = 0.35,
    SEEK_MS = 1000,         -- looking for one takes the computer some milliseconds
    AGAIN_MS = 15000,       -- given up: not again so soon
    GO_MS = 6000,           -- getting there takes no longer
    THERE_TILES = 0.45,
    HEELS_TILES = 1,        -- one this close on the way there: that one first
    ROOM = 0.6,             -- it does not step farther than this from its place: in the doorway they are one by one
    SETTLE = 0.35,          -- and goes back to it from as far as this when nobody is close
    INSIDE = 3,             -- so many on this side of it: it is no doorway any more ...
    INSIDE_MS = 3000,       -- ... or one less for so long
    QUIET_MS = 6000,        -- nobody after it for so long: over
    IDLE_MS = 20000,        -- or nobody comes through
    TELL_MS = 1000,
}
K.Tactics = T

local function year(npc)
    return npc.past and npc.past.year or "steady"
end

----- the reckoning -----

-- What it can take in the open, as a number of ordinary zombies, and how that comes about
function T.limit(npc)
    local body, said = npc.body, {}
    local health, force = body:getBodyDamage():getOverallBodyHealth(), KinNative.force(body)
    local breath = body:getStats():get(CharacterStat.ENDURANCE)
    local lesson = npc.past and npc.past.lesson or 0
    local nerve, old = K.Age.nerve(npc)
    local limit = T.BASE * (T.YEARS[year(npc)] or 1) * (1 + lesson) * nerve
    if old then table.insert(said, old) end
    -- One that has to draw it first has it all the same
    local hand = body:getPrimaryHandItem()
    if not hand or not instanceof(hand, "HandWeapon") or hand:isBroken() then hand = K.Loot.stock(body).weapon end
    local worth = hand and K.Loot.weaponValue(hand, body)
    if worth then
        limit = limit * math.max(0.85, math.min(1.15, 1 + (worth - T.COMMON) * T.PER_WORTH))
        table.insert(said, string.format("%s %.1f", hand:getType(), worth))
    else
        limit = limit * T.BARE
        table.insert(said, "no weapon")
    end
    local tired = (0.6 + 0.4 * math.min(1, force)) * (breath < T.BREATH and 0.7 + 0.6 * breath or 1)
    table.insert(said, string.format("arms %.2f, breath %.2f", force, breath))
    if tired < 0.95 and year(npc) == "bare" and lesson >= 0 then
        tired = 1 - (1 - tired) / 3
        table.insert(said, "it will do")
    end
    limit = limit * tired
    if health < T.WORN then limit = limit * math.max(0.5, 1 - (T.WORN - health) * T.PER_HEALTH) end
    table.insert(said, string.format("health %.0f", health))
    if lesson ~= 0 then table.insert(said, string.format("lessons %+.2f", lesson)) end
    return math.max(T.LEAST, math.min(T.MOST, limit)), table.concat(said, ", ")
end

function T.load(count, quick)
    return count + quick * T.QUICK
end

-- Written down when a fight begins and whenever it gets bigger; T.learn compares
function T.size(npc, now, count, quick, limit, how)
    local f, load = npc.fighting, T.load(count, quick)
    if load <= (f.load or 0) then return end
    f.load, f.limit, f.count, f.quick = load, limit, count, quick
    K.note(npc, string.format("sizing it up: %d of them, %d fast, that makes %.1f; I can take %.1f (%s): %s", count, quick, load, limit, how,
        load >= limit and "too many" or load >= limit * T.HOLD_FROM and "just about" or "all right"))
end

-- The one it would attack has not noticed anything: is that a fight worth beginning? True: no, let them be
function T.leave(npc, zombie, now)
    local body, why = npc.body, nil
    if zombie:getTarget() ~= body and not zombie:isOnFloor() and KinNative.hunters(body, K.Combat.HUNT_TILES, false) == 0 then
        local count = KinNative.company(body, zombie, T.PICK_TILES[year(npc)] or 6)
        local limit, how = T.limit(npc)
        local load, health = T.load(count, count * KinNative.sprinterShare()), body:getBodyDamage():getOverallBodyHealth()
        if load > limit * T.PICK then
            why = string.format("%d together, that makes %.1f, and I begin nothing above %.1f (%s)", count, load, limit * T.PICK, how)
        elseif health < T.PICK_HEALTH then why = string.format("health %.0f", health) end
    end
    if not why then
        npc.letBe = nil
        return false
    end
    if not npc.letBe or now - npc.letBe.at > T.FORGET_MS then
        K.log("they have not noticed me, and I let them be: " .. why .. ". " .. KinNative.threats(body, K.Npc.FIGHT_TILES), npc)
        K.Loot.shun(npc, now, zombie:getX(), zombie:getY())
    end
    npc.letBe = { zombie = zombie, at = now }
    return true
end

-- Too many, but none of them has noticed it: running is the surest way to be noticed. Not when it is on its way somewhere:
-- that may lead past them, or closer
function T.quiet(npc)
    local body = npc.body
    if npc.order.kind ~= "hold" or KinNative.hunters(body, K.Combat.LOST_TILES, false) > 0 then return false end
    return KinNative.around(body, T.QUIET_TILES) == 0
end

-- After a fight: did it go as reckoned?
function T.learn(npc)
    local f, past = npc.fighting, npc.past
    if not f.load or not f.health then return end
    local cost = f.health - npc.body:getBodyDamage():getOverallBodyHealth()
    local hits = KinNative.hits(npc.body) - f.hits
    if hits == 0 and cost < T.COSTLY then return end
    local before, line = past and past.lesson or 0, string.format("reckoned %.1f against %.1f, it cost %.0f health", f.load, f.limit, math.max(0, cost))
    if not past then
        K.note(npc, line)
    elseif cost >= T.COSTLY then
        past.lesson = math.max(T.WARIEST, before - T.LESSON)
        K.log(line .. string.format(": that was dear, I will be more careful (%+.2f)", past.lesson), npc)
        if not T.knows(npc) then
            past.doorway = true
            K.log("in a doorway they would have come one by one: I will think of that next time", npc)
        end
    elseif cost < T.CHEAP and f.flights == 0 and f.load >= f.limit * T.HARD then
        past.lesson = math.min(T.BOLDEST, before + T.PRAISE)
        K.log(line .. string.format(": well done (%+.2f)", past.lesson), npc)
    else
        K.note(npc, line)
    end
end

----- the doorway -----

function T.knows(npc)
    local past = npc.past
    return past ~= nil and (past.doorway == true or past.year == "hard" or T.KNOW[past.trade] == true)
end

local function off(npc, x, y)
    local h = npc.fighting.hold
    x, y = x - h.x, y - h.y
    return math.sqrt(x * x + y * y)
end

-- In the doorway: no step that leads away from its place
function T.tied(npc, angle)
    local h, body = npc.fighting.hold, npc.body
    if not h or not h.there or angle < 0 then return false end
    local gone = off(npc, body:getX() + math.cos(angle) * 0.3, body:getY() + math.sin(angle) * 0.3)
    return gone > T.ROOM and gone > off(npc, body:getX(), body:getY())
end

-- Why it is not up to that, or nil
local function unfit(npc)
    local body = npc.body
    local health, force, breath = body:getBodyDamage():getOverallBodyHealth(), KinNative.force(body), body:getStats():get(CharacterStat.ENDURANCE)
    local hand = body:getPrimaryHandItem()
    if health < T.HOLD_HEALTH then return string.format("health %.0f", health) end
    if force < T.HOLD_FORCE then return string.format("weak arms, %.2f", force) end
    if breath < T.HOLD_BREATH then return string.format("out of breath, %.2f", breath) end
    if not hand or not instanceof(hand, "HandWeapon") or hand:isBroken() then return "no weapon in my hands" end
    return nil
end

-- A big fight, or one it is running from: is there a doorway? True: on the way to it
function T.seek(npc, now, act, count, quick)
    local body, f = npc.body, npc.fighting
    if not npc.fight or f.hold or f.breaking or f.climb or f.exit or npc.mending or npc.rings or npc.order.strict or (npc.seekAt and now < npc.seekAt) or not T.knows(npc) then return false end
    local limit, load = T.limit(npc), T.load(count, quick)
    if load < limit * T.HOLD_FROM or KinNative.hunters(body, K.Combat.LOST_TILES, false) == 0 then return false end
    npc.seekAt = now + T.SEEK_MS
    local why = unfit(npc) or load > limit * T.HOLD_MOST and string.format("%.1f are too many even there", load) or nil
    if not why then
        local square = KinNative.doorway(body, K.Combat.LEASH)
        local side = square and KinNative.doorSide(body)
        if not side then return false end
        local behind = KinNative.doorBehind(body)
        local most = limit * (behind and T.HOLD_MOST or T.HOLD_SHUT)
        if load <= most then
            local dx, dy = square:getX() - side:getX(), square:getY() - side:getY()
            f.hold = { square = square, side = side, since = now, seen = now, came = now, most = most, tries = 0, hits = KinNative.hits(body),
                x = square:getX() + 0.5 + dx * 0.2, y = square:getY() + 0.5 + dy * 0.2 }
            K.log(string.format("%s to the doorway at %d,%d: there they come one by one, from %d,%d. %.1f of them, up to %.1f I can hold it, %s. %s",
                f.fleeing and "I stop running and go" or "I go", square:getX(), square:getY(), side:getX(), side:getY(), load, most,
                behind and "and there is a way out behind it" or "but there is no way out behind it", KinNative.threats(body, K.Combat.HUNT_TILES)), npc)
            K.Combat.standFirm(npc, act)
            act.setAim(npc, false, now)
            return true
        end
        why = string.format("no way out behind it, and %.1f of them", load)
    end
    if f.seekTold ~= why then K.note(npc, "I would hold a doorway, but: " .. why) end
    f.seekTold = why
    return false
end

local function letGo(npc, now, why)
    local f = npc.fighting
    local h = f.hold
    f.hold, f.sprinting = nil, nil
    npc.seekAt = now + T.AGAIN_MS
    KinNative.run(npc.body, false)
    K.log(string.format("%s: %s%s. %s", h.there and "leaving the doorway" or "not to the doorway", why,
        h.there and string.format("; held it for %.1f s, %d hits", (now - h.there) / 1000, KinNative.hits(npc.body) - h.hits) or "",
        KinNative.threats(npc.body, K.Combat.HUNT_TILES)), npc)
    return false
end

local function going(npc, now, act, zombie, gap)
    local body, f = npc.body, npc.fighting
    local h = f.hold
    local x, y = body:getX() - h.square:getX() - 0.5, body:getY() - h.square:getY() - 0.5
    if math.sqrt(x * x + y * y) < T.THERE_TILES and math.floor(body:getZ()) == h.square:getZ() then
        h.there, h.seen, h.came = now, now, now
        f.sprinting = nil
        KinNative.run(body, false)
        act.halt(npc)
        K.note(npc, string.format("in the doorway after %.1f s", (now - h.since) / 1000))
        return true
    end
    if zombie and gap < T.HEELS_TILES and not zombie:isOnFloor() then return letGo(npc, now, string.format("one is %.1f tiles away already", gap)) end
    if now - h.since > T.GO_MS then return letGo(npc, now, "it takes too long") end
    act.setState(npc, "to the doorway", string.format("%d,%d", h.square:getX(), h.square:getY()))
    if not act.busy(npc) then
        h.tries = h.tries + 1
        if h.tries > 3 then return letGo(npc, now, "I do not get there") end
        act.walk(npc, h.square)
        KinNative.run(body, true)
    end
    K.Combat.pace(npc)
    return true
end

-- Why to leave it, or nil
local function broken(npc, now, load, bleeding)
    local body, h, C = npc.body, npc.fighting.hold, K.Combat
    local health, force = body:getBodyDamage():getOverallBodyHealth(), KinNative.force(body)
    if health < C.HURT then return string.format("health %.0f", health) end
    if bleeding then return string.format("bleeding, health %.0f", health) end
    if force < C.WEAK then return string.format("my arms are done, %.2f", force) end
    local hand = body:getPrimaryHandItem()
    if not hand or hand:isBroken() then return "my weapon is gone" end
    if load > h.most then return string.format("%.1f of them now, too many even here", load) end
    local inside = KinNative.through(body)
    if inside < T.INSIDE - 1 then h.insideAt = nil elseif not h.insideAt then h.insideAt = now end
    if inside >= T.INSIDE or (h.insideAt and now - h.insideAt > T.INSIDE_MS) then return string.format("%d are on this side of it", inside) end
    if off(npc, body:getX(), body:getY()) > 2 then return "I am out of it" end
    if KinNative.hunters(body, C.LOST_TILES, false) > 0 then h.seen = now end
    if now - h.seen > T.QUIET_MS then return "nobody is after me any more" end
    if now - h.came > T.IDLE_MS then return "they do not come through here" end
    return nil
end

-- While it holds a doorway, or is on its way there. True: this moment is taken
function T.hold(npc, now, act, zombie, gap, count, quick, bleeding)
    local body, f, C = npc.body, npc.fighting, K.Combat
    local h = f.hold
    if not h.there then return going(npc, now, act, zombie, gap) end
    local why = broken(npc, now, T.load(count, quick), bleeding)
    if why then return letGo(npc, now, why) end
    act.halt(npc)
    act.setAim(npc, true, now)
    if zombie and gap < C.READY_TILES then h.came = now end
    -- One lying there can wait while others stand
    if zombie and gap <= C.reach(body) and not (zombie:isOnFloor() and KinNative.standing(body, C.CROWD_TILES) > 0) then
        if C.strike(npc, zombie, gap, now, act) then return true end
        return letGo(npc, now, "my blows meet nothing")
    end
    act.setState(npc, "holding the doorway", "they come from " .. h.side:getX() .. "," .. h.side:getY())
    if zombie and not zombie:isOnFloor() then body:faceThisObject(zombie) else body:faceLocation(h.side:getX(), h.side:getY()) end
    if off(npc, body:getX(), body:getY()) > T.SETTLE then
        local angle = math.atan2(h.y - body:getY(), h.x - body:getX())
        C.stepCloser(npc, angle < 0 and angle + 2 * math.pi or angle, now)
    else
        C.stopStep(npc)
    end
    return true
end

----- the debug window -----

function T.describe(npc)
    local limit, how = T.limit(npc)
    local f = npc.fighting
    local out = string.format("I can take %.1f (%s)", limit, how)
    if f and f.load then out = string.format("%d of them, %d fast, makes %.1f; ", f.count, f.quick, f.load) .. out end
    if f and f.hold then out = out .. string.format("; doorway %d,%d", f.hold.square:getX(), f.hold.square:getY())
    elseif npc.letBe then out = out .. "; letting some be" end
    return out .. (T.knows(npc) and "; knows about doorways" or "")
end

-- The button: one that knows how to do it, to try it out
function T.teach(npc)
    npc.past = npc.past or {}
    npc.past.doorway = true
    npc.seekAt = nil
    K.log("told by the player: hold a doorway against many", npc)
end
