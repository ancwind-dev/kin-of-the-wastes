-- The life of those few who have a home (KinWastes/Road, settler). Everybody else carries all they own.
--   stores    a big cupboard in the house, a second one when it is full. What it brings and does not need on its way goes
--             in there; when it runs short it takes from there, and comes home for that. It knows what it has put in, not
--             what is in there now: that it sees when it opens the cupboard;
--   supplies  so it goes on looking when others have enough: until there is food and water at home for some days, too;
--   windows   on the ground floor it nails boards over them, from inside, one board on each and then a second one. One
--             window stays free: the way out when they come in by the door. That is loud, as it is for a player, so only by
--             day and with nobody in sight.
-- By the player's rules: a hammer, a board and two nails (the game's recipe BarricadePlanks), its time, noise and practice.
-- Nobody goes through the stores of others who is not starving.
-- Kept in npc.known.home, so it is saved: texts, numbers and tables of them only.

require "KinWastes/Journal"
require "KinWastes/Loot"
require "KinWastes/Memory"
require "KinWastes/Gear"
require "KinWastes/Road"
require "TimedActions/ISBaseTimedAction"
require "TimedActions/ISTimedActionQueue"

local K = KinWastes
local L, G = K.Loot, K.Gear
local H = {
    KEEP = { food = 6, water = 4, bandage = 4 },    -- so much more than its own stock it wants at home
    WORTH = 0.5,            -- less than this, in kg, is not worth opening the cupboard
    ROOM = 10,              -- a cupboard for stores has room for so much, in kg ...
    ROOM_WORTH = 0.2,       -- ... each kg more is worth so many tiles ...
    ROOM_MOST = 50,         -- ... up to here
    UNSEEN = 10,            -- one it has not looked into yet: so many tiles worse
    STASHES = 3,
    BATCH = 40,             -- things in one go
    PLANKS = 2,             -- boards on a window
    NAILS = 2,              -- for each
    CARRY = 3,              -- boards it takes out of the stores at once
    BOARDS = 6,             -- it wants no more boards than this at home ...
    NAILS_MOST = 20,        -- ... and nails; so many stay in its pockets
    BOARD_TIME = 200,       -- BarricadePlanks
    XP = 10,                -- ... and what it teaches
    NOISE = 20, NOISE_S = 6,    -- ISBuildAction
    QUIET_TILES = 16,       -- it does not begin with one of them this close
    BREATH = 0.5,
    LOOK_MS = 5000,         -- nothing to do in the house: look again after this long
    WINDOWS_MS = 15000,
    PAUSE_MS = 120000,      -- it did not work, or there are some about
    TRIES = 3,
}
K.Home = H

-- Nobody keeps things in there
local BAD = {}
for name in ("stove microwave woodstove fireplace barbecue barbecuepropane campfire bin trashcan dumpster toilet dishwasher clothingwasher clothingdryer clothingdryerbasic postbox vendingsnack vendingpop"):gmatch("%w+") do
    BAD[name] = true
end

local PARTS = { ["Base.Plank"] = "boards", ["Base.Nails"] = "nails", ["Base.NailsBox"] = "nails" }
local BOX, BOX_HOLDS = "Base.NailsBox", 100

local function each(list, f)
    for i = 0, list:size() - 1 do f(list:get(i)) end
end

local function homeOf(npc)
    return npc.past and npc.past.life == "settler" and npc.known and npc.known.home or nil
end

local function atHome(npc)
    local home, house = homeOf(npc), L.houseOf(npc.body:getCurrentSquare())
    return home ~= nil and house ~= nil and npc.body:getCurrentSquare():getRoom() ~= nil and house:getIDString() == home.id
end

----- what it has at home -----

-- What a thing is good for on a building site: "hammer", "nails", "boards", and how many; or nil
function H.part(item)
    if item:hasTag(ItemTag.HAMMER) then return not item:isBroken() and "hammer" or nil, 1 end
    return PARTS[item:getFullType()], item:getFullType() == BOX and BOX_HOLDS or 1
end

-- For L.stock: what is at home, as far as it knows; nil for those without one
function H.stored(body)
    local home
    for _, npc in ipairs(K.npcs) do if npc.body == body then home = homeOf(npc) end end
    if not home then return nil end
    local out = { food = 0, raw = 0, shut = 0, water = 0, bandage = 0, hammer = 0, nails = 0, boards = 0, wants = home.wants or 0, tap = false }
    for _, stash in ipairs(home.stash or {}) do
        for kind, much in pairs(stash.has or {}) do if out[kind] then out[kind] = out[kind] + much end end
    end
    for _, npc in ipairs(K.npcs) do
        for _, p in ipairs(npc.body == body and npc.known.places or {}) do
            if p.tap and p.house == home.id then out.tap = true end
        end
    end
    return out
end

-- For L.stock: adds up building material. True for what is no weapon, though the game says so
function H.count(item, s)
    local part, count = H.part(item)
    if not part then return false end
    if part == "hammer" then s.hammer = item else s[part] = s[part] + count end
    return part ~= "nails"
end

-- For L.limit: how much of that is at home already. With water out of the tap nobody needs bottles full of it
function H.has(s, kind)
    local home = s.home
    if kind == "food" then return home.food + home.raw + home.shut end
    if kind == "water" and home.tap then return math.max(home.water, H.KEEP.water) end
    return home[kind]
end

-- What it could live on at home
local function ready(s, kind)
    local home = s.home
    if kind == "food" then return home.food + (s.starter and home.raw or 0) + (s.opener and home.shut or 0) end
    return home[kind] or 0
end

-- What it still needs for the windows
function H.needs(s)
    local out, home = {}, s.home
    if not home or home.wants == 0 then return out end
    if not s.hammer and home.hammer == 0 then table.insert(out, "hammer") end
    if s.nails + home.nails < math.min(H.NAILS_MOST, H.NAILS * home.wants) then table.insert(out, "nails") end
    if s.boards + home.boards < math.min(H.BOARDS, home.wants) then table.insert(out, "boards") end
    return out
end

-- As judge in KinWastes/Loot. false: not a matter of this file
function H.judge(item, s)
    local part = s.home and s.home.wants > 0 and H.part(item)
    if not part then return false end
    local needed = false
    for _, kind in ipairs(H.needs(s)) do needed = needed or kind == part end
    if part == "hammer" then
        if not needed then return false end
        return "hammer", 44, "to board up my windows with"
    end
    if not needed then
        if part == "boards" and s.best == 0 then return false end
        return nil, 0, part .. " enough"
    end
    if part == "nails" then return "nails", item:getFullType() == BOX and 24 or 22, string.format("nails for my windows, I have %d", s.nails + s.home.nails) end
    if s.laden then return nil, 0, "too heavy for me now" end
    return "boards", 21, string.format("for my windows, I have %d of %d", s.boards + s.home.boards, s.home.wants)
end

-- Not to be gone through by this one: its own stores, or those of somebody else
function H.private(npc, mark)
    for _, other in ipairs(K.npcs) do
        local home = not other.dead and homeOf(other)
        for _, stash in ipairs(home and home.stash or {}) do
            if stash.mark == mark then return other == npc or not L.desperate(npc.body) end
        end
    end
    return false
end

----- the stores -----

-- What a thing is to live on: the kind, how much of it, and 1 for what it can have at once, 2 raw, 3 shut. counter: a stock to count with
local function sortOf(counter, own, item)
    local part, count = H.part(item)
    if part then return part, count, 1 end
    if K.Kitchen.isPot(item) or item == own.pot or item == own.kettle then return nil end
    if item:isCanBandage() and item:getBandagePower() > 0 then
        if item:isInfected() or item:getType():find("Dirty") then return nil end
        return "bandage", 1, 1
    end
    if instanceof(item, "HandWeapon") or instanceof(item, "Clothing") or instanceof(item, "InventoryContainer") then return nil end
    local food, raw, shut, water = counter.food, counter.raw, counter.shut, counter.water
    counter.count(item)
    if counter.food > food then return "food", counter.food - food, 1 end
    if counter.raw > raw then return "food", counter.raw - raw, 2 end
    if counter.shut > shut then return "food", counter.shut - shut, 3 end
    if counter.water > water then return "water", counter.water - water, 1 end
    return nil
end

local function content(npc, container)
    local own, counter = L.stock(npc.body), L.stock(npc.body)
    local has = { food = 0, raw = 0, shut = 0, water = 0, bandage = 0, hammer = 0, nails = 0, boards = 0, things = container:getItems():size() }
    each(container:getItems(), function(item)
        local kind, much, grade = sortOf(counter, own, item)
        if kind == "food" then kind = ({ "food", "raw", "shut" })[grade] end
        if kind then has[kind] = has[kind] + much end
    end)
    return has
end

local function say(has)
    local out = {}
    local food = has.food + has.raw + has.shut
    if food > 0 then table.insert(out, string.format("food for %.0f%%", food * 100)) end
    if has.water > 0 then table.insert(out, string.format("%.1f l to drink", has.water)) end
    for _, kind in ipairs({ "bandage", "boards", "nails", "hammer" }) do
        if has[kind] > 0 then table.insert(out, string.format("%d %s", has[kind], kind)) end
    end
    return #out > 0 and table.concat(out, ", ") or "nothing"
end

local function containerOf(stash)
    local square, found = getCell():getGridSquare(stash.x, stash.y, stash.z), nil
    if square then L.containersOn(square, function(container) if L.markOf(container, square) == stash.mark then found = container end end) end
    return found, square
end

local function freeIn(body, container)
    return container:getEffectiveCapacity(body) - container:getContentsWeight()
end

-- In front of the open cupboard: is it all there?
local function look(npc, stash, container)
    local has = content(npc, container)
    if stash.has and has.things < stash.has.things then
        K.log(string.format("somebody has been at my stores in %s at %d,%d: %d things fewer. There is %s", stash.name, stash.x, stash.y,
            stash.has.things - has.things, say(has)), npc)
    end
    stash.has = has
end

-- A place for stores, or nil
local function newStash(npc)
    local home, body, best, bestCost = homeOf(npc), npc.body, nil, nil
    if #(home.stash or {}) >= H.STASHES then return nil end
    each(L.houseOf(body:getCurrentSquare()):getRooms(), function(room)
        if not room:getIsoRoom() then return end
        each(room:getIsoRoom():getSquares(), function(at) L.containersOn(at, function(container, square)
            local mark = L.markOf(container, square)
            if instanceof(container:getParent(), "IsoDeadBody") or BAD[tostring(container:getType())] or container:isLockedToCharacter(body)
                    or H.private(npc, mark) or not L.leashed(square) then return end
            local free = freeIn(body, container)
            if free < H.ROOM or not L.standAt(body, square) then return end
            local cost = L.tiles(body, square) - H.ROOM_WORTH * math.min(H.ROOM_MOST, free) + (npc.known.searched[mark] and 0 or H.UNSEEN)
            if not best or cost < bestCost then
                best, bestCost = { mark = mark, x = square:getX(), y = square:getY(), z = square:getZ(), name = tostring(container:getType()) }, cost
            end
        end) end)
    end)
    if not best then return nil end
    home.stash = home.stash or {}
    table.insert(home.stash, best)
    K.Memory.unreachable(npc, best.mark)
    if npc.spotted then npc.spotted[best.mark] = nil end
    K.log(string.format("my stores go in here: %s at %d,%d,%d", best.name, best.x, best.y, best.z), npc)
    return best
end

-- Everything it carries that has its place at home, and what that weighs
local function surplus(npc, s)
    local body, counter, loose, out, weight = npc.body, L.stock(npc.body), {}, {}, 0
    local bag, level = G.bag(body), s.laden and L.WANT or L.STOCK
    local function sift(container)
        each(container:getItems(), function(item)
            if item == body:getPrimaryHandItem() or item == body:getSecondaryHandItem() or item == s.weapon or body:isEquippedClothing(item)
                or body:isAttachedItem(item) then return end
            local kind, much, grade = sortOf(counter, s, item)
            if kind then table.insert(loose, { item = item, from = container, kind = kind, much = much, grade = grade, weight = item:getActualWeight(),
                fresh = kind == "food" and instanceof(item, "Food") and item:getOffAgeMax() < 1000 }) end
        end)
    end
    sift(body:getInventory())
    if bag then sift(bag:getInventory()) end
    -- It keeps what will not last, then what is light
    table.sort(loose, function(a, b)
        if a.grade ~= b.grade then return a.grade < b.grade end
        if a.fresh ~= b.fresh then return a.fresh end
        return a.much / math.max(0.05, a.weight) > b.much / math.max(0.05, b.weight)
    end)
    local kept = { food = 0, water = 0, bandage = 0, nails = 0, hammer = 0, boards = 0 }
    for _, thing in ipairs(loose) do
        local most = thing.kind == "nails" and thing.much == 1 and H.NAILS_MOST or level[thing.kind] or 0
        if kept[thing.kind] < most - 0.01 and thing.grade < 3 then kept[thing.kind] = kept[thing.kind] + thing.much
        else
            table.insert(out, thing)
            weight = weight + thing.weight
        end
    end
    return out, weight
end

H.surplus = surplus

----- boards -----

-- What a player does with the build menu, on one window
local Board = ISBaseTimedAction:derive("KinWastesBoard")
H.Board = Board

local function nailsIn(inventory)
    local out = {}
    each(inventory:getItems(), function(item)
        if item:getFullType() == "Base.Nails" and #out < H.NAILS then table.insert(out, item) end
    end)
    return out
end

function Board:isValid()
    local pockets = self.character:getInventory()
    if not pockets:contains(self.hammer) or not pockets:contains(self.plank) or #nailsIn(pockets) < H.NAILS then return false end
    local barricade = self.window:getBarricadeForCharacter(self.character)
    return self.window:getObjectIndex() ~= -1 and (not barricade or barricade:canAddPlank())
end

function Board:waitToStart()
    self.character:faceThisObject(self.window)
    return self.character:shouldBeTurning()
end

function Board:start()
    self:setActionAnim("Build")
    self:setOverrideHandModels(self.hammer, nil)
    self.soundAt = 0
end

function Board:update()
    local body = self.character
    body:faceThisObject(self.window)
    body:setMetabolicTarget(Metabolics.HeavyWork)
    if self.soundAt + H.NOISE_S >= getTimestamp() then return end
    self.soundAt = getTimestamp()
    self.sound = body:getEmitter():playSound("Hammering")
    local far = math.ceil(H.NOISE * body:getHammerSoundMod())
    addSound(body, body:getX(), body:getY(), body:getZ(), far, far)
end

function Board:quiet()
    if self.sound then self.character:getEmitter():stopSound(self.sound) end
    self.sound = nil
end

function Board:stop()
    self:quiet()
    ISBaseTimedAction.stop(self)
end

function Board:perform()
    self:quiet()
    local body, pockets = self.character, self.character:getInventory()
    local nails = nailsIn(pockets)
    local barricade = IsoBarricade.AddBarricadeToObject(self.window, body)
    if barricade and barricade:canAddPlank() and #nails == H.NAILS then
        pockets:Remove(self.plank)
        for _, nail in ipairs(nails) do pockets:Remove(nail) end
        barricade:addPlank(body, self.plank)
        body:playSound("BuildWoodenStructureLarge")
        addXp(body, Perks.Woodwork, H.XP)
        self.hammer:damageCheck(body:getPerkLevel(Perks.Woodwork), 6, false)
    end
    ISBaseTimedAction.perform(self)
end

function Board:complete() return true end

function Board:new(body, window, hammer, plank)
    local o = ISBaseTimedAction.new(self, body)
    o.window, o.hammer, o.plank, o.maxTime = window, hammer, plank, H.BOARD_TIME
    o.stopOnWalk, o.stopOnRun, o.stopOnAim = true, true, true
    return o
end

-- Boards on this window, seen from inside; as good as full when it is closed in another way
local function boardsOn(window, square)
    if not window:isBarricaded() then return 0 end
    local barricade
    if window:getSquare() == square then barricade = window:getBarricadeOnSameSquare() else barricade = window:getBarricadeOnOppositeSquare() end
    return barricade and barricade:canAddPlank() and barricade:getNumPlanks() or H.PLANKS
end

local function markOf(window, square)
    return string.format("%d,%d,%d %s", square:getX(), square:getY(), square:getZ(), tostring(window:isNorth()))
end

-- The next window to board up, how many boards it takes for all, and how many windows there are
local function survey(npc)
    local home, body = homeOf(npc), npc.body
    local ground = getCell():getGridSquare(home.x, home.y, 0)
    local house = ground and L.houseOf(ground)
    local bare, begun, seen, all = {}, {}, {}, 0
    if house then K.Road.edges(house, ground, body, function(square, out)
        local window = square:getWindowTo(out)
        if not window or seen[window] or not square:isFree(false) or not window:isBarricadeAllowed() then return end
        seen[window], all = true, all + 1
        if npc.unboarded and npc.unboarded[markOf(window, square)] then return end
        local dx, dy = square:getX() - home.x, square:getY() - home.y
        local w = { window = window, square = square, planks = boardsOn(window, square), broken = window:isSmashed(), gap = math.sqrt(dx * dx + dy * dy) }
        if w.planks == 0 then table.insert(bare, w) elseif w.planks < H.PLANKS then table.insert(begun, w) end
    end) end
    -- Those without glass first; the last one is the way out
    local function sooner(a, b)
        if a.broken ~= b.broken then return a.broken end
        return a.gap < b.gap
    end
    table.sort(bare, sooner)
    table.sort(begun, sooner)
    table.remove(bare)
    local wants = H.PLANKS * #bare
    for _, w in ipairs(begun) do wants = wants + H.PLANKS - w.planks end
    if wants > (home.wants or -1) then
        K.log(string.format("my house has %d windows on the ground floor, it takes %d more boards; one window stays free", all, wants), npc)
    end
    home.wants = wants
    return bare[1] or begun[1]
end

-- Is this the time for noise?
local function quiet(npc, now)
    local body = npc.body
    if npc.frail or K.Plan.light() == 0 or npc.boardAt and now < npc.boardAt then return false end
    if body:getStats():get(CharacterStat.ENDURANCE) < H.BREATH then return false end
    if KinNative.crowd(body, body:getX(), body:getY(), H.QUIET_TILES) > 0 then return false end
    local _, ban = K.Memory.peril(npc, body:getCurrentSquare())
    return not ban
end

----- doing it -----

local function where(place)
    return string.format("%s at %d,%d", place.name, place.x, place.y)
end

local function pause(npc, now, why)
    npc.houseAt = now + H.PAUSE_MS
    K.note(npc, why)
    return false
end

local function begin(npc, act, step, action)
    act.start(npc, action)
    npc.housework.step = step
    return true
end

-- nil: it is there; true: on its way; false: no way
local function approach(npc, act, there, goal, what)
    if there then return nil end
    local job = npc.housework
    job.tries = job.tries + 1
    if not goal or job.tries > H.TRIES then return false end
    act.setState(npc, "busy at home", what)
    act.walk(npc, goal)
    return true
end

-- In front of its stores: the cupboard, or nothing and what became of it
local function open(npc, now, act)
    local job = npc.housework
    local stash = job.stash
    local container, square = containerOf(stash)
    if not container then
        local home = homeOf(npc)
        for i, one in ipairs(home.stash) do if one == stash then table.remove(home.stash, i) break end end
        K.log("my stores are gone: " .. where(stash), npc)
        return nil, false
    end
    local way = approach(npc, act, L.reaches(npc.body, square), L.standAt(npc.body, square), "to my stores, " .. where(stash))
    if way == false then return nil, pause(npc, now, "I do not get to my stores, " .. where(stash)) end
    if way then return nil, true end
    if not container:isExplored() then
        ItemPicker.fillContainer(container, npc.body)
        container:setExplored(true)
    end
    if not job.step then look(npc, stash, container) end
    return container
end

local function move(npc, act, step, things)
    local job, same = npc.housework, {}
    -- One grip after the other is one action for the game when they come from one place and go to one place; the rest later
    for _, thing in ipairs(things) do if thing.from == things[1].from and thing.to == things[1].to then table.insert(same, thing) end end
    things, job.things = same, same
    begin(npc, act, step, G.Take:new(npc.body, things[1].item, things[1].from, things[1].to))
    for i = 2, #things do ISTimedActionQueue.add(G.Take:new(npc.body, things[i].item, things[i].from, things[i].to)) end
    return true
end

local function moved(job)
    local count, names, order = 0, {}, {}
    for _, thing in ipairs(job.things) do
        if thing.to:contains(thing.item) then
            local name = thing.item:getFullType()
            count = count + 1
            if not names[name] then table.insert(order, name) end
            names[name] = (names[name] or 0) + 1
        end
    end
    for i, name in ipairs(order) do order[i] = names[name] > 1 and names[name] .. " " .. name or name end
    return count, table.concat(order, ", ")
end

local function unload(npc, now, act)
    local job = npc.housework
    local container, busy = open(npc, now, act)
    if not container then return busy end
    local stash = job.stash
    if job.step == "put" then
        local count, names = moved(job)
        stash.has = content(npc, container)
        if count == 0 then return pause(npc, now, "PROBLEM I could not put anything into my stores") end
        K.log(string.format("into my stores, %s: %s. There is now %s", where(stash), names, say(stash.has)), npc)
        npc.houseAt = nil
        return false
    end
    local things, room = {}, freeIn(npc.body, container)
    for _, thing in ipairs((surplus(npc, L.stock(npc.body)))) do
        if #things < H.BATCH and thing.weight <= room and container:hasRoomFor(npc.body, thing.item) then
            room = room - thing.weight
            thing.to = container
            table.insert(things, thing)
        end
    end
    if #things == 0 then
        stash.full = true
        return false
    end
    act.setState(npc, "busy at home", "putting things into " .. where(stash))
    return move(npc, act, "put", things)
end

-- What it takes along from there: to live on, or for the windows
local function choose(npc, job, container)
    local body, s, out = npc.body, L.stock(npc.body), {}
    local own, counter, all = L.stock(body), L.stock(body), {}
    each(container:getItems(), function(item)
        local kind, much, grade = sortOf(counter, own, item)
        if kind then table.insert(all, { item = item, from = container, kind = kind, much = much, grade = grade, weight = item:getActualWeight() }) end
    end)
    table.sort(all, function(a, b)
        if a.grade ~= b.grade then return a.grade < b.grade end
        return a.much / math.max(0.05, a.weight) > b.much / math.max(0.05, b.weight)
    end)
    local boards = math.min(H.CARRY, s.home.wants)
    local function wanted(thing)
        if job.parts then
            if thing.kind == "hammer" then return not s.hammer end
            if thing.kind == "boards" then return s.boards < boards end
            return thing.kind == "nails" and s.nails < H.NAILS * boards
        end
        if not L.STOCK[thing.kind] or thing.grade == 2 and not s.starter or thing.grade == 3 and not s.opener then return false end
        local have = s[thing.kind] + (thing.kind == "food" and s.raw or 0)
        return have < (s.laden and L.WANT or L.STOCK)[thing.kind] - 0.01
    end
    for _, thing in ipairs(all) do
        thing.to = #out < H.BATCH and wanted(thing) and L.destination(body, thing.item, thing.kind, s) or nil
        if thing.to then
            L.add(body, s, thing.item, thing.to)
            table.insert(out, thing)
        end
    end
    return out
end

local function fetch(npc, now, act)
    local job = npc.housework
    local container, busy = open(npc, now, act)
    if not container then return busy end
    if job.step == "get" then
        local count, names = moved(job)
        job.stash.has, job.stash.full = content(npc, container), nil
        if count == 0 then return pause(npc, now, "PROBLEM I could not take anything out of my stores") end
        K.log(string.format("out of my stores, %s: %s. That leaves %s", where(job.stash), names, say(job.stash.has)), npc)
        npc.houseAt, npc.needAt = nil, nil      -- and now eat it
        return false
    end
    local things = choose(npc, job, container)
    if #things == 0 then
        if job.parts then npc.boardAt = now + H.PAUSE_MS end
        return pause(npc, now, "nothing in my stores that I could take along now")
    end
    act.setState(npc, "busy at home", "taking things out of " .. where(job.stash))
    return move(npc, act, "get", things)
end

local function giveUp(npc, now, why)
    local w = npc.housework.place
    npc.unboarded = npc.unboarded or {}
    npc.unboarded[markOf(w.window, w.square)], npc.windowsAt = true, nil
    K.log(string.format("leaving the window at %d,%d as it is: %s", w.square:getX(), w.square:getY(), why), npc)
    return false
end

local function board(npc, now, act)
    local job, body = npc.housework, npc.body
    local pockets, w, bag = body:getInventory(), job.place, G.bag(body)
    if job.step == "board" then
        local planks = boardsOn(w.window, w.square)
        if planks <= w.planks then
            job.fails = (job.fails or 0) + 1
            if job.fails >= H.TRIES then return giveUp(npc, now, "PROBLEM the board does not hold") end
        else
            K.log(string.format("nailed a board over the window at %d,%d, %d on it now", w.square:getX(), w.square:getY(), planks), npc)
            npc.houseAt, npc.windowsAt = nil, nil
            return false
        end
    end
    if not quiet(npc, now) then
        npc.boardAt = now + H.PAUSE_MS
        K.note(npc, "not now with the hammer")
        return false
    end
    -- All of it at hand
    local have, stowed = { nails = {}, boards = {}, hammer = {} }, { nails = {}, boards = {}, hammer = {} }
    local box
    local function sift(container, into)
        each(container:getItems(), function(item)
            local part = H.part(item)
            if item:getFullType() == BOX then box = box or { item = item, from = container, to = pockets }
            elseif part then table.insert(into[part], { item = item, from = container, to = pockets }) end
        end)
    end
    sift(pockets, have)
    if bag then sift(bag:getInventory(), stowed) end
    local bring = {}
    for part, count in pairs({ hammer = 1, boards = 1, nails = H.NAILS }) do
        for i = 1, math.min(count - #have[part], #stowed[part]) do table.insert(bring, stowed[part][i]) end
    end
    local short = #have.nails + #stowed.nails < H.NAILS
    if short and box and box.from ~= pockets then table.insert(bring, box) end
    if #bring > 0 then
        job.brought = (job.brought or 0) + 1
        if job.brought > H.TRIES then return pause(npc, now, "PROBLEM I do not get my tools out of the bag") end
        act.setState(npc, "busy at home", "getting out hammer and nails")
        return move(npc, act, "bring", bring)
    end
    if short and box then
        local open = job.step ~= "box" and K.Kitchen.craft(body, getScriptManager():getCraftRecipe("OpenBox100"), box.item)
        if not open then return pause(npc, now, "PROBLEM I cannot open the box of nails") end
        act.setState(npc, "busy at home", "opening a box of nails")
        return begin(npc, act, "box", open)
    end
    if #have.hammer == 0 or #have.boards == 0 or short then return pause(npc, now, "hammer, boards or nails are missing") end
    local way = approach(npc, act, body:getCurrentSquare() == w.square, w.square, string.format("to the window at %d,%d with a board", w.square:getX(), w.square:getY()))
    if way == false then return giveUp(npc, now, "I do not get to it") end
    if way then return true end
    act.setState(npc, "busy at home", string.format("nailing a board over the window at %d,%d", w.square:getX(), w.square:getY()))
    return begin(npc, act, "board", Board:new(body, w.window, have.hammer[1].item, have.boards[1].item))
end

local DOES = { unload = unload, fetch = fetch, board = board }

-- What there is to do in the house
local function next(npc, now, s)
    local home, body = homeOf(npc), npc.body
    local function stashWith(test)
        for _, stash in ipairs(home.stash or {}) do if stash.has and test(stash.has) then return stash end end
        return nil
    end
    for _, kind in ipairs(L.lacking(s)) do
        if L.STOCK[kind] and ready(s, kind) > 0 then
            local stash = stashWith(function(has)
                if kind ~= "food" then return has[kind] > 0 end
                return has.food > 0 or s.starter and has.raw > 0 or s.opener and has.shut > 0
            end)
            if stash then return { kind = "fetch", stash = stash } end
        end
    end
    if not npc.windowsAt or now >= npc.windowsAt then
        npc.windowsAt = now + H.WINDOWS_MS
        npc.nextWindow = survey(npc)
        s = L.stock(body)
    end
    local h = s.home
    if npc.nextWindow and (s.hammer or h.hammer > 0) and s.boards + h.boards > 0 and s.nails + h.nails >= H.NAILS and quiet(npc, now) then
        if s.hammer and s.boards > 0 and s.nails >= H.NAILS then return { kind = "board", place = npc.nextWindow } end
        local stash = stashWith(function(has)
            return not s.hammer and has.hammer > 0 or s.boards == 0 and has.boards > 0 or s.nails < H.NAILS and has.nails > 0
        end)
        if stash then return { kind = "fetch", stash = stash, parts = true } end
    end
    local things, weight = surplus(npc, s)
    if weight >= H.WORTH then
        local least = things[1].weight
        for _, thing in ipairs(things) do least = math.min(least, thing.weight) end
        for _, stash in ipairs(home.stash or {}) do
            local container = containerOf(stash)
            if container and stash.full and freeIn(body, container) >= H.ROOM then stash.full = nil end
            if not container or not stash.full and freeIn(body, container) >= least then return { kind = "unload", stash = stash } end
        end
        local stash = newStash(npc)
        if stash then return { kind = "unload", stash = stash } end
        if not npc.noStash then K.log("no room for more stores in my house", npc) end
        npc.noStash = true
    end
    return nil
end

-- The next thing to do in the house, if it is at home. True while it is busy with that. act comes from Npc.lua
function H.start(npc, now, act)
    if not atHome(npc) or npc.houseAt and now < npc.houseAt then return false end
    local job = next(npc, now, L.stock(npc.body))
    if not job then
        npc.houseAt = now + H.LOOK_MS
        return false
    end
    act.halt(npc)
    job.tries = 0
    npc.housework = job
    return H.work(npc, now, act)
end

function H.work(npc, now, act)
    local job = npc.housework
    if not job then return false end
    -- Something else came in between
    if npc.action ~= job.action or not atHome(npc) then
        npc.housework = nil
        return false
    end
    if job.action and act.busy(npc) then
        if job.step ~= "board" or KinNative.crowd(npc.body, npc.body:getX(), npc.body:getY(), H.QUIET_TILES) == 0 then return true end
        K.log("they hear me: no more hammering for now. " .. KinNative.threats(npc.body, H.QUIET_TILES), npc)
        act.halt(npc)
        npc.housework, npc.boardAt = nil, now + H.PAUSE_MS
        return false
    end
    npc.action, job.action = nil, nil
    act.setAim(npc, false, now)
    if act.settling(npc, now) then
        act.halt(npc)
        return true
    end
    if DOES[job.kind](npc, now, act) then
        job.action = npc.action
        return true
    end
    npc.housework = nil
    -- One thing after the other, before anything goes back into the bag
    return H.start(npc, now, act)
end

-- Out there and short of something that it has at home. True when it has set out for it
function H.turnBack(npc, now, act, s)
    if not s.home or atHome(npc) then return false end
    for _, kind in ipairs(L.lacking(s)) do
        if L.STOCK[kind] and ready(s, kind) > 0 and K.Road.homeward(npc, now, act) then
            K.log(string.format("I am short of %s, and there is some at home", kind), npc)
            return true
        end
    end
    return false
end

----- for the debug window -----

function H.describe(npc)
    local home = homeOf(npc)
    if not home then return "none" end
    local s = L.stock(npc.body).home
    return string.format("in %d places: %s%s; boards still wanted for the windows: %s", #(home.stash or {}), say(s), s.tap and ", water from the tap" or "",
        home.wants and tostring(home.wants) or "not looked yet")
end

-- This house is its home from now on
function H.settle(npc)
    local here = npc.body:getCurrentSquare()
    local house = here and here:getRoom() and L.houseOf(here)
    if npc.dead or not npc.past then return end
    if not house then
        K.log("told by the player to settle here, but this is no house", npc)
        return
    end
    npc.past.life = "settler"
    L.memory(npc).home = { id = house:getIDString(), x = here:getX(), y = here:getY(), z = here:getZ() }
    npc.lootAt, npc.houseAt, npc.windowsAt, npc.boardAt, npc.unboarded, npc.noStash = nil, nil, nil, nil, nil, nil
    K.log(string.format("told by the player to settle here, %d,%d", here:getX(), here:getY()), npc)
end

function H.give(npc)
    if npc.dead then return end
    local pockets = npc.body:getInventory()
    pockets:AddItem("Base.Hammer")
    for _ = 1, 2 do pockets:AddItem("Base.Plank") end
    for _ = 1, 8 do pockets:AddItem("Base.Nails") end
    npc.houseAt, npc.boardAt, npc.windowsAt, npc.lootAt = nil, nil, nil, nil
    K.log("given by the player: a hammer, two boards and nails", npc)
end
