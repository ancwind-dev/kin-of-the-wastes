-- What it keeps in mind of the world, beside where it has been (L.memory in KinWastes/Loot):
--   things   what of use it left in a cupboard or on a corpse, because it had enough or it was too heavy;
--   water    where clean water comes out of a tap;
--   crowds   where many of them stood together.
-- Only what it has seen itself. When it lacks something, such a place is weighed against houses it does not know: a known
-- one may be farther. Where it saw a crowd it does not go for a while, and later rather not.
-- It errs as people do, not by dice: what it knows gets old. Somebody was faster, the food has rotted, the tap ran dry, the
-- crowd has moved on. After a day it knows only the room and no longer the cupboard, after four days only the house. A
-- place that was not as remembered makes it trust its memory less, one that was makes it trust it more.
-- Kept in npc.known.places, so it is saved: texts, numbers and tables of them only.

require "KinWastes/Journal"
require "KinWastes/Loot"

local K = KinWastes
local L = K.Loot
local M = {
    MOST = 40,              -- so many places; then the oldest goes ...
    CROWDS = 8,             -- ... and so many crowds among them
    KEEP = { things = 240, tap = 480, crowd = 48 },    -- hours until it has forgotten
    ROOM_H = 24,            -- older than this: it was somewhere in this room ...
    HOUSE_H = 96,           -- ... and than this: somewhere in this house
    FOOD = 0.1,             -- less than this is not worth keeping in mind ...
    WATER = 0.2,            -- ... nor this, in litres
    WARM = 0.4,             -- clothes this warm are remembered for the winter
    LOOK_MS = 3000,         -- looking about for taps and crowds
    STEP = 6,               -- under the open sky: after so many tiles
    SEEN_TILES = 16,        -- as far as the bridge lets it see zombies
    RING_TILES = 9,         -- where they may stand together: here, and around at this distance
    SAME_TILES = 10,        -- a crowd so close to a known one is the same
    GONE_TILES = 8,         -- so close and none to be seen: they are gone
    BAN_H = 1,              -- where it saw them so lately it does not go ...
    BAN_TILES = 14,         -- ... nor so close to it
    CROWD_HALF = 12,        -- after so many hours it is half as sure of them
    PERIL = 40,             -- a house right there is as good as one so many tiles farther ...
    PERIL_TILES = 24,       -- ... and one so far from it as good as any
    KNOWN = 20,             -- a place it knows may be so many tiles farther than one it does not ...
    PRESSING = 60,          -- ... and so many when it is hungry or thirsty already
    LITTLE = 15,            -- where there is next to nothing: so many tiles worse
    AGAIN_H = 3,            -- not twice to the same place within this time
    TRUST = { 0.4, 1 },     -- how far it trusts its memory: at least, at most ...
    WRONG = 0.8, RIGHT = 0.1,   -- ... times this for a mistake, and so much more when it was right
    MISSES = 2,             -- could not get there so many times: out of mind
    TAP_MS = 2000,          -- at the tap: time to drink and fill the bottles before anything else
}
K.Memory = M

local function each(list, f)
    for i = 0, list:size() - 1 do f(list:get(i)) end
end

local function hours()
    return getGameTime():getWorldAgeHours()
end

local function places(npc)
    local known = L.memory(npc)
    known.places = known.places or {}
    return known.places
end

local function trust(npc)
    return L.memory(npc).trust or M.TRUST[2]
end

local function kindOf(p)
    return p.crowd and "crowd" or p.tap and "tap" or "things"
end

local function age(p)
    return math.max(0, hours() - p.at)
end

local function ago(p)
    local h = age(p)
    if h < 1 then return "a moment ago" end
    return h < 48 and string.format("%.0f h ago", h) or string.format("%.0f days ago", h / 24)
end

local function gapTo(p, x, y)
    local dx, dy = p.x - x, p.y - y
    return math.sqrt(dx * dx + dy * dy)
end

local function find(npc, mark)
    for i, p in ipairs(places(npc)) do
        if p.mark == mark then return p, i end
    end
    return nil
end

local function forget(npc, p)
    local _, i = find(npc, p.mark)
    if i then table.remove(places(npc), i) end
end

local function describe(p)
    if p.crowd then return string.format("%d zombies", p.crowd) end
    if p.tap then return "clean water" end
    local out = {}
    if p.food then table.insert(out, string.format("food for %.0f%%", p.food * 100)) end
    if p.cans then table.insert(out, string.format("cans for %.0f%%", p.cans * 100)) end
    if p.water then table.insert(out, string.format("%.1f l to drink", p.water)) end
    if p.bandage then table.insert(out, p.bandage .. " bandages") end
    if p.medicine then
        for name in pairs(p.medicine) do table.insert(out, name) end
    end
    if p.clothes then table.insert(out, "warm clothes") end
    for part, count in pairs(p.build or {}) do table.insert(out, count .. " " .. part) end
    return table.concat(out, ", ")
end

-- Puts it down, in place of what was known of it
local function keep(npc, p)
    local list, old = places(npc), find(npc, p.mark)
    p.at = hours()
    if old then
        p.visited, p.missed = old.visited, nil
        forget(npc, old)
    end
    table.insert(list, p)
    local crowds, worst, oldest = 0, 1, nil
    for i, other in ipairs(list) do
        if other.at < list[worst].at then worst = i end
        if other.crowd then
            crowds = crowds + 1
            if not oldest or other.at < list[oldest].at then oldest = i end
        end
    end
    if crowds > M.CROWDS then table.remove(list, oldest) elseif #list > M.MOST then table.remove(list, worst) end
    return old
end

local function placeOf(square, mark)
    local room, house = square:getRoom(), L.houseOf(square)
    return { mark = mark, x = square:getX(), y = square:getY(), z = square:getZ(),
        room = room and room:getRoomDef() and room:getRoomDef():getIDString() or nil, house = house and house:getIDString() or nil }
end

----- things -----

-- What is in there for somebody who has nothing
local function contents(npc, container, p)
    local f, medicine, bandages, clothes, any = K.Kitchen.nothing(), {}, 0, 0, false
    local builds = L.stock(npc.body).home ~= nil       -- somebody with a house of its own
    f.food, f.water, p.build = 0, 0, nil
    each(container:getItems(), function(item)
        if K.Kitchen.isPot(item) then return end
        local part, count = K.Home.part(item)
        if builds and part then
            p.build = p.build or {}
            p.build[part] = (p.build[part] or 0) + count
        end
        K.Kitchen.count(npc.body, item, f)
        local remedy = K.Mend.remedy(item)
        if remedy then medicine[remedy], any = (medicine[remedy] or 0) + 1, true end
        if item:isCanBandage() and item:getBandagePower() > 0 and not item:isInfected() and not item:getType():find("Dirty") then
            bandages = bandages + 1
        elseif instanceof(item, "Food") then
            if L.edible(item) then f.food = f.food - item:getHungChange() end
        elseif instanceof(item, "Clothing") then
            if not K.Gear.isShoes(item) and item:getInsulation() >= M.WARM then clothes = clothes + 1 end
        else
            local fluid = L.litres(item)
            if fluid and L.drinkable(fluid) then f.water = f.water + fluid:getAmount() end
        end
    end)
    -- Cans it cannot open are of use when it has found something to do that with
    p.food, p.cans, p.water = f.food >= M.FOOD and f.food or nil, f.shut >= M.FOOD and f.shut or nil, f.water >= M.WATER and f.water or nil
    p.bandage, p.clothes, p.medicine = bandages > 0 and bandages or nil, clothes > 0 and not K.Dress.cold(npc.body) and clothes or nil, any and medicine or nil
    return p.food or p.cans or p.water or p.bandage or p.clothes or p.medicine or p.build
end

local function judged(npc, p, right, line)
    local known = L.memory(npc)
    known.trust = right and math.min(M.TRUST[2], trust(npc) + M.RIGHT) or math.max(M.TRUST[1], trust(npc) * M.WRONG)
    npc.seeking = nil
    K.log(string.format("%s: %s, seen %s. I trust my memory %.0f%%", line, describe(p), ago(p), known.trust * 100), npc)
end

local WRONG = "not as I remember it, somebody was here or I mix it up"

-- Done with a cupboard (KinWastes/Loot, finish): what is left in it that may be of use some day? refused: it wanted some of
-- that and could not have it
function M.left(npc, place, refused)
    local old = find(npc, place.mark)
    local p = placeOf(place.square, place.mark)
    p.name = place.name
    local something = contents(npc, place.container, p)
    if npc.seeking and npc.seeking.place.mark == place.mark then
        local was = npc.seeking.place
        local right = place.taken > 0 or (was.food or was.cans) and (p.food or p.cans) or was.water and p.water or was.bandage and p.bandage
            or was.medicine and p.medicine or was.clothes and p.clothes or was.build and p.build
        judged(npc, was, right, right and "as I remembered" or WRONG)
    end
    if not something then
        if old then forget(npc, old) end
        return
    end
    keep(npc, p)
    if refused then p.visited = hours() end
    if not old then K.note(npc, string.format("keeping in mind: %s in %s at %d,%d", describe(p), p.name, p.x, p.y)) end
end

----- water -----

local function tapOn(square)
    local tap
    each(square:getObjects(), function(object) if K.Needs.tapWorth(object) then tap = object end end)
    return tap
end

-- One for each room will do
local function noteTaps(npc)
    local here, best, bestGap = npc.body:getCurrentSquare(), nil, nil
    L.inSight(npc.body, function(square)
        local gap = L.tiles(npc.body, square)
        if (not best or gap < bestGap) and tapOn(square) then best, bestGap = square, gap end
    end)
    if not best then return end
    local p = placeOf(best, string.format("tap %d,%d,%d", best:getX(), best:getY(), best:getZ()))
    for _, other in ipairs(places(npc)) do
        if other.tap and (other.mark == p.mark or here:getRoom() and other.room == p.room) then
            other.mark, other.x, other.y, other.at = p.mark, p.x, p.y, hours()
            return
        end
    end
    p.tap = true
    keep(npc, p)
    K.note(npc, string.format("keeping in mind: clean water at %d,%d", p.x, p.y))
end

----- crowds -----

function M.crowd(npc, x, y, count)
    for _, p in ipairs(places(npc)) do
        if p.crowd and gapTo(p, x, y) < M.SAME_TILES then
            p.x, p.y, p.crowd, p.at = x, y, count, hours()
            return
        end
    end
    keep(npc, { mark = string.format("crowd %.0f,%.0f", x, y), x = x, y = y, z = 0, crowd = count })
    K.log(string.format("keeping in mind: %d of them at %.0f,%.0f", count, x, y), npc)
end

local function noteCrowds(npc)
    local body = npc.body
    local bx, by, most = body:getX(), body:getY(), L.crowd()
    if KinNative.crowd(body, bx, by, M.SEEN_TILES) >= most then
        local x, y, count = bx, by, KinNative.crowd(body, bx, by, L.CROWD_TILES)
        for i = 0, 7 do
            local angle = math.pi * i / 4
            local cx, cy = bx + math.cos(angle) * M.RING_TILES, by + math.sin(angle) * M.RING_TILES
            local there = KinNative.crowd(body, cx, cy, L.CROWD_TILES)
            if there > count then x, y, count = cx, cy, there end
        end
        if count >= most then M.crowd(npc, x, y, count) end
    end
    -- Where it remembers some and sees none
    local here, list = body:getCurrentSquare(), places(npc)
    for i = #list, 1, -1 do
        local p = list[i]
        if p.crowd and gapTo(p, bx, by) < M.GONE_TILES and KinNative.crowd(body, p.x, p.y, M.SAME_TILES) == 0 then
            local square = getCell():getGridSquare(math.floor(p.x), math.floor(p.y), here:getZ())
            if square and square:getRoom() == here:getRoom() then
                K.log(string.format("the %d of them I saw here %s are gone", p.crowd, ago(p)), npc)
                table.remove(list, i)
            end
        end
    end
end

-- How much worse a place is because of those it saw there, in tiles; and true when it will not go there at all
function M.peril(npc, square)
    local worse, ban = 0, false
    for _, p in ipairs(places(npc)) do
        if p.crowd then
            local gap, h = gapTo(p, square:getX(), square:getY()), age(p)
            if h < M.KEEP.crowd and gap < M.PERIL_TILES then
                worse = worse + M.PERIL * 0.5 ^ (h / M.CROWD_HALF) * (1 - gap / M.PERIL_TILES)
                ban = ban or h < M.BAN_H and gap < M.BAN_TILES
            end
        end
    end
    return worse, ban
end

-- A crowd it has noticed close to that place since then, or nil
function M.crowdNear(npc, square, since)
    for _, p in ipairs(places(npc)) do
        if p.crowd and since and p.at > since and gapTo(p, square:getX(), square:getY()) < M.BAN_TILES then return p end
    end
    return nil
end

-- Does it know of a tap that ran so few hours ago? (For L.stock, which has the body only)
function M.tapKnown(body, most)
    for _, npc in ipairs(K.npcs) do
        for _, p in ipairs(npc.body == body and npc.known and npc.known.places or {}) do
            local square = p.tap and age(p) < most and getCell():getGridSquare(p.x, p.y, p.z)
            if square and L.leashed(square) then return true end
        end
    end
    return false
end

-- With open eyes, now and then. Called all the time by KinWastes/Npc
function M.look(npc, now)
    local here = npc.body:getCurrentSquare()
    if not here or npc.body:isAsleep() or npc.rememberAt and now < npc.rememberAt then return end
    npc.rememberAt = now + M.LOOK_MS
    noteCrowds(npc)
    local last = npc.lookedFrom
    if last and last.room == here:getRoom() and (last.room or L.tiles(npc.body, last.square) < M.STEP) then return end
    npc.lookedFrom = { room = here:getRoom(), square = here }
    noteTaps(npc)
end

----- making use of it -----

local function certain(npc, p)
    return trust(npc) * math.max(0.3, 1 - 0.7 * age(p) / M.KEEP[kindOf(p)])
end

-- What of that it needs is there: how much of what it wants (0 to 1), whether that is pressing, and a word for it
local function use(npc, p, s, wanted)
    local stats, N = npc.body:getStats(), K.Needs
    local thirsty = stats:get(CharacterStat.THIRST) >= N.THIRST[2]
    if p.tap then
        if wanted.water and (thirsty or s.hold - s.water - s.dirty >= N.FILL_LITRES) then return 1, thirsty, "water" end
        return nil
    end
    if p.water and wanted.water then return math.min(1, p.water / L.WANT.water), thirsty, "water" end
    local food = (p.food or 0) + (s.opener and p.cans or 0)
    if food > 0 and wanted.food then
        return math.min(1, food / L.WANT.food), stats:get(CharacterStat.HUNGER) >= N.HUNGER[2], "food"
    end
    if p.medicine and wanted.medicine and s.ails then
        for name in pairs(p.medicine) do
            if s.ails[name] then return 1, true, name end
        end
    end
    if p.bandage and wanted.bandage then return math.min(1, p.bandage / L.WANT.bandage), s.bandage == 0, "bandages" end
    if p.clothes and wanted.clothes and s.cold then return 1, false, "warm clothes" end
    for part in pairs(p.build or {}) do
        if wanted[part] then return 1, false, part end
    end
    return nil
end

-- The best place it remembers for what it needs, and what it costs to go there, in tiles. near: only in this house
function M.best(npc, s, need, near)
    local body, wanted, here = npc.body, {}, L.houseOf(npc.body:getCurrentSquare())
    local home = here and here:getIDString()
    for _, kind in ipairs(need) do wanted[kind] = true end
    local list, best, bestCost = places(npc), nil, nil
    for i = #list, 1, -1 do
        local p = list[i]
        if age(p) >= M.KEEP[kindOf(p)] then table.remove(list, i)
        elseif not p.crowd and not (p.visited and hours() - p.visited < M.AGAIN_H) and (p.house ~= nil and p.house == home or not near)
                and not (p.tap and p.house ~= nil and p.house == home) then      -- the taps of the house KinWastes/Needs finds itself
            local much, pressing, what = use(npc, p, s, wanted)
            local square = much and getCell():getGridSquare(p.x, p.y, p.z)
            if square and L.leashed(square) and not L.feared(npc, square) then
                local worse, ban = M.peril(npc, square)
                local cost = L.tiles(body, square) / certain(npc, p) + worse + M.LITTLE * (1 - much) - (pressing and M.PRESSING or M.KNOWN)
                if (not ban or p.house ~= nil and p.house == home) and (not best or cost < bestCost) then
                    best, bestCost = { place = p, square = square, what = what, home = p.house ~= nil and p.house == home }, cost
                end
            end
        end
    end
    return best, bestCost
end

-- How well it still knows where that was
local function precision(p)
    if p.tap or not p.room or age(p) < M.ROOM_H then return "exact" end
    return age(p) < M.HOUSE_H and "room" or "house"
end

local function eachRoom(square, f)
    local house = L.houseOf(square)
    if house then each(house:getRooms(), function(room) if room:getIsoRoom() then f(room) end end) end
end

local function nearestRoom(npc, square)
    local best, bestGap
    eachRoom(square, function(room)
        local free = room:getFreeSquare()
        local gap = free and free:getRoom() and L.tiles(npc.body, free)
        if gap and L.leashed(free) and (not best or gap < bestGap) then best, bestGap = free, gap end
    end)
    return best
end

-- Off to it. act comes from Npc.lua
function M.go(npc, act, best)
    local p, square = best.place, best.square
    local how = precision(p)
    local goal
    if how == "house" then goal = nearestRoom(npc, square)
    elseif how == "room" then goal = square:getRoom() and square:getRoom():getRoomDef():getFreeSquare() end
    goal = goal or L.standAt(npc.body, square)
    p.visited = hours()
    local where = how == "exact" and string.format(" at %d,%d", p.x, p.y) or how == "room" and ", somewhere in that room" or ", somewhere in that house"
    if not goal or not act.goTo(npc, goal, string.format("I remember %s%s, seen %s", describe(p), where, ago(p))) then
        K.note(npc, "I remember " .. describe(p) .. ", but I do not get there")
        forget(npc, p)
        return true
    end
    npc.heading = { recall = p, how = how, x = goal:getX(), y = goal:getY(), z = goal:getZ(), room = p.room or "", house = p.house or "",
        from = npc.body:getCurrentSquare() }
    return true
end

-- KinWastes/Needs is at the water already. Is it what it came for?
function M.found(npc, tap)
    local p = npc.heading and npc.heading.recall
    if not p or not p.tap or npc.order.kind == "go" or gapTo(p, tap:getSquare():getX(), tap:getSquare():getY()) > M.SAME_TILES then return end
    judged(npc, p, true, "as I remembered")
    p.at = hours()
end

local function reopen(npc, square)
    local searched = L.memory(npc).searched
    L.containersOn(square, function(container) searched[L.markOf(container, square)] = nil end)
end

-- The journey there is over (KinWastes/Loot, arrived)
function M.arrived(npc, now, goal)
    local body, p, known = npc.body, goal.recall, L.memory(npc)
    local square = getCell():getGridSquare(p.x, p.y, p.z)
    local here = body:getCurrentSquare()
    if not square or not here or here:getZ() ~= goal.z or math.abs(here:getX() - goal.x) > 1 or math.abs(here:getY() - goal.y) > 1 then
        p.missed = (p.missed or 0) + 1
        K.log("did not get to where I remember " .. describe(p), npc)
        if p.missed >= M.MISSES then forget(npc, p) else p.visited = nil end
        return
    end
    if p.tap then
        if tapOn(square) then
            judged(npc, p, true, "as I remembered")
            p.at = hours()
            npc.needAt, npc.lootAt = nil, now + M.TAP_MS
            if npc.needFailed then npc.needFailed.fill = nil end
        else
            judged(npc, p, false, "no water here any more")
            forget(npc, p)
        end
        return
    end
    -- It looks again at all that it may have been
    if goal.how == "exact" then reopen(npc, square)
    elseif goal.how == "room" then
        if square:getRoom() then each(square:getRoom():getSquares(), function(s) reopen(npc, s) end) end
    else
        known.houses[goal.house] = nil
        eachRoom(square, function(room)
            known.rooms[room:getIDString()] = nil
            each(room:getIsoRoom():getSquares(), function(s) reopen(npc, s) end)
        end)
    end
    npc.seeking = { place = p, how = goal.how }
end

-- It cannot get at that cupboard
function M.unreachable(npc, mark)
    local p = find(npc, mark)
    if not p then return end
    if npc.seeking and npc.seeking.place.mark == mark then npc.seeking = nil end
    forget(npc, p)
end

-- All in sight is searched; more: there are other rooms here. What it came for has not turned up
function M.over(npc, more)
    local seeking = npc.seeking
    if not seeking or seeking.how == "house" and more then return end
    local p, here = seeking.place, npc.body:getCurrentSquare()
    local house = L.houseOf(here)
    npc.seeking = nil
    -- Driven off, it does not know
    if p.house and (not house or house:getIDString() ~= p.house) or not p.house and gapTo(p, here:getX(), here:getY()) > L.OUT_TILES then return end
    judged(npc, p, false, WRONG)
    forget(npc, p)
end

----- for the debug window -----

function M.describe(npc)
    local count, near = { things = 0, tap = 0, crowd = 0 }, nil
    for _, p in ipairs(places(npc)) do
        local gap = gapTo(p, npc.body:getX(), npc.body:getY())
        count[kindOf(p)] = count[kindOf(p)] + 1
        if not near or gap < near.gap then near = { gap = gap, place = p } end
    end
    return string.format("things in %d places, water in %d, crowds in %d; trusts itself %.0f%%", count.things, count.tap, count.crowd, trust(npc) * 100)
        .. (near and string.format("; nearest: %s, %.0f tiles, %s", describe(near.place), near.gap, ago(near.place)) or "")
end

-- All of it into the journal
function M.tell(npc)
    K.log("I remember: " .. M.describe(npc), npc)
    for _, p in ipairs(places(npc)) do
        K.log(string.format("  %s%s at %.0f,%.0f,%d, seen %s, %s", describe(p), p.name and " in " .. p.name or "", p.x, p.y, p.z, ago(p),
            p.crowd and string.format("%.0f%% sure", 100 * 0.5 ^ (age(p) / M.CROWD_HALF)) or string.format("%.0f%% sure", certain(npc, p) * 100)), npc)
    end
end

-- The same as if so many hours had gone by, to see it err
function M.older(npc, by)
    for _, p in ipairs(places(npc)) do
        p.at = p.at - by
        if p.visited then p.visited = p.visited - by end
    end
    npc.lootAt = nil
    K.log(string.format("changed by the player: all I remember is %d h older", by), npc)
end
