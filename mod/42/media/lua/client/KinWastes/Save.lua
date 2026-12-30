-- NPCs live as long as the save does. The game itself writes and reads the body, exactly as it does the player's
-- (IsoPlayer.save and load behind KinNative.pack and unpack): things, wounds, skills, needs, looks, voice. Here is the
-- rest: what the NPC knows, its orders, and who is where.
--   when       with the game (sleep, quit), and every 10 s, as the game does with the player: a crash costs no more
--   far away   the world around an NPC unloads: it waits in S.stored and comes back when the player does. Time stands
--              still for it meanwhile
--   trouble    whoever cannot be brought back stays in the file, for a later version of the mod
-- The game does not write such bodies with the map (IsoGridSquare.save knows corpses only), so nobody is there twice.

require "KinWastes/Journal"

local K = KinWastes
local S = {
    EVERY_MS = 10000,       -- PlayerDB.saveToDbPeriod
    LOOK_MS = 1000,
    BACK_TILES = 6,         -- back so much nearer than it was taken out, or it would come and go
    SLOW_MS = 20,           -- a save that takes longer is written down
    stored = {},            -- records of those who are not in the world now
}
K.Save = S

-- The body in one line: must be the same before and after
local function outline(body)
    local function name(item) return item and item:getType() or "nothing" end
    local hung = 0
    local items = body:getInventory():getItems()
    for i = 0, items:size() - 1 do
        if body:isAttachedItem(items:get(i)) then hung = hung + 1 end
    end
    return string.format("%d things, %.1f kg, %d worn, %d on the belt or back, %s and %s in hands, health %.0f, fitness %d, strength %d",
        items:size(), body:getInventoryWeight(), body:getWornItems():size(), hung, name(body:getPrimaryHandItem()),
        name(body:getSecondaryHandItem()), body:getBodyDamage():getOverallBodyHealth(), body:getPerkLevel(Perks.Fitness),
        body:getPerkLevel(Perks.Strength))
end

local function hoursNow()
    return getGameTime():getWorldAgeHours()
end

-- Everything about an NPC that can be written down. What is measured in this session's milliseconds is left out.
local function record(npc)
    local body, o = npc.body, npc.order
    local packed = KinNative.pack(body)
    if not packed then
        if not npc.packTold then K.log("PROBLEM cannot be saved: " .. tostring(KinNative.lastError()), npc) end
        npc.packTold = true
        return npc.lastRecord       -- as it was the last time, better than nothing
    end
    npc.packTold = nil
    local going = o.kind == "go" and not o.own
    npc.lastRecord = { body = packed, name = npc.name, x = body:getX(), y = body:getY(), z = math.floor(body:getZ()),
        hours = hoursNow(), outline = outline(body), fight = npc.fight == true, noLoot = npc.noLoot == true,
        learned = npc.learned or 0, losses = npc.losses, known = npc.known, shuns = npc.shuns, past = npc.past, lived = npc.lived,
        order = going and { kind = "go", x = o.x, y = o.y, z = o.z } or { kind = "hold", strict = o.strict == true } }
    return npc.lastRecord
end

-- Out of the world, but not lost
function S.put(npc, why, broken)
    local r = record(npc)
    if not r then
        K.log("PROBLEM lost: " .. why, npc)
        return
    end
    r.broken = broken
    table.insert(S.stored, r)
    K.log(string.format("waits outside the world at %.0f,%.0f,%d (%s): %s", r.x, r.y, r.z, why, r.outline), npc)
end

local lastCount, troubleTold = 0, nil

function S.write(why)
    if not S.open then return end
    local began, all, live = getTimestampMs(), {}, 0
    for _, npc in ipairs(K.npcs) do
        if not npc.dead and not npc.body:isDead() then
            local r = record(npc)
            if r then
                table.insert(all, r)
                live = live + 1
            end
        end
    end
    for _, r in ipairs(S.stored) do table.insert(all, r) end
    -- Nobody now and nobody before: no file in saves without NPCs
    if #all == 0 and lastCount == 0 then return end
    local trouble = KinNative.store(all)
    if trouble ~= "" then
        if trouble ~= troubleTold then K.log("PROBLEM NPCs are not saved: " .. trouble) end
        troubleTold = trouble
        return
    end
    local took = getTimestampMs() - began
    if why or troubleTold or #all ~= lastCount or took > S.SLOW_MS then
        K.note(nil, string.format("saved%s: %d NPCs here, %d outside the world, %.0f KB in %d ms",
            why and " " .. why or "", live, #S.stored, KinNative.storedBytes() / 1024, took))
    end
    lastCount, troubleTold, S.savedAt = #all, nil, getTimestampMs()
end

-- What hung on the belt and back is part of the item, the picture of it is not (ISHotbar does this for the player)
local function hang(body)
    local items = body:getInventory():getItems()
    for i = 0, items:size() - 1 do
        local item = items:get(i)
        local spot = item:getAttachedToModel()
        if spot and not body:isAttachedItem(item) then body:setAttachedItem(spot, item) end
    end
end

local function gapTo(player, r)
    local dx, dy = player:getX() - r.x, player:getY() - r.y
    return math.sqrt(dx * dx + dy * dy)
end

-- Into the world again. Something may stand there now: then next to it.
local function bring(r, square)
    local free = K.Npc.standable(square)
    local x, y = r.x, r.y
    if free and free ~= square then x, y = free:getX() + 0.5, free:getY() + 0.5 end
    local body = KinNative.unpack(r.body, x, y, r.z)
    if not body then
        r.broken = true
        K.log("PROBLEM cannot come back, stays in the file: " .. tostring(KinNative.lastError()), r)
        return
    end
    local npc = K.Npc.adopt(body, r.name)
    npc.fight, npc.noLoot, npc.learned = r.fight ~= false, r.noLoot or nil, r.learned
    npc.known, npc.shuns, npc.losses, npc.past = r.known, r.shuns, r.losses, r.past
    npc.lived = r.lived
    K.Age.ensure(npc)
    npc.lastRecord = r          -- until there is a newer one
    local ok, err = pcall(hang, body)
    if not ok then K.log("ERROR could not hang its things: " .. tostring(err), npc) end
    local now = outline(body)
    K.log(string.format("is back at %.1f,%.1f,%d after %.1f h: %s", x, y, r.z, hoursNow() - r.hours, now), npc)
    if now ~= r.outline then K.log("PROBLEM not the same as before: " .. tostring(r.outline), npc) end
    local o = r.order or {}
    if o.kind == "go" then
        local goal = getCell():getGridSquare(o.x, o.y, o.z)
        if goal then K.Npc.go(npc, goal) else K.log("the place I was sent to is not loaded, staying here", npc) end
    elseif o.strict then
        K.Npc.hold(npc)
    end
end

local nextLook, nextWrite = 0, 0
function S.tick(player)
    local now = getTimestampMs()
    if now >= nextLook then
        nextLook = now + S.LOOK_MS
        for i = #S.stored, 1, -1 do
            local r = S.stored[i]
            if not r.broken and gapTo(player, r) <= K.Npc.FAR_TILES - S.BACK_TILES then
                local square = getCell():getGridSquare(math.floor(r.x), math.floor(r.y), r.z)
                if square then
                    table.remove(S.stored, i)
                    local ok, err = pcall(bring, r, square)
                    if not ok then K.log("ERROR while coming back: " .. tostring(err), r) end
                    if r.broken then table.insert(S.stored, r) end
                    break       -- one at a time
                end
            end
        end
    end
    if now >= nextWrite then
        nextWrite = now + S.EVERY_MS
        S.write()
    end
end

-- The save's own mod list (mods.txt) is written from "currentGame" when a game starts. The game fills that from
-- "default" on the button for a solo game, but not when the last save is deleted and the new game screen opens by
-- itself (LoadGameScreen:onDeleteModalClick): the save then plays with mods once, and without them ever after.
local function listed()
    return ActiveMods.getById("currentGame"):isModActive("KinOfTheWastes")
end

-- We run, so a list without us is not the one in use: do what the button does
Events.OnMainMenuEnter.Add(function()
    S.listFilled = nil
    local default = ActiveMods.getById("default")
    if listed() or not default:isModActive("KinOfTheWastes") then return end
    ActiveMods.getById("currentGame"):copyFrom(default)
    S.listFilled = true
end)

-- A save has been loaded
function S.load()
    S.stored, S.open, S.savedAt = {}, true, nil
    lastCount, troubleTold, nextLook, nextWrite = 0, nil, 0, getTimestampMs() + S.EVERY_MS
    if S.listFilled then K.note(nil, "the game's mod list for a new save was without us, filled in the menu") end
    if not listed() then K.log("PROBLEM this save does not list our mod: the next time it is loaded without mods and NPCs") end
    local list = KinNative.recall()
    local trouble = KinNative.lastError()
    if trouble then K.log("PROBLEM with the saved NPCs: " .. tostring(trouble)) end
    for _, r in ipairs(list or {}) do
        r.broken, r.losses = nil, nil       -- another try each time the game is loaded
        table.insert(S.stored, r)
        K.note(r, string.format("in the save: at %.0f,%.0f,%d, %s", r.x, r.y, r.z, tostring(r.outline)))
    end
    lastCount = #S.stored
    K.log(#S.stored == 0 and "no NPCs in this save" or #S.stored .. " NPCs in this save")
end

-- For the debug window: how many wait elsewhere, seconds since the last save
function S.status()
    return #S.stored, S.savedAt and math.floor((getTimestampMs() - S.savedAt) / 1000) or nil
end

Events.OnSave.Add(function()
    if not KinNative then return end
    S.write("with the game")
    K.Journal.flush()       -- there may be no next tick
end)
