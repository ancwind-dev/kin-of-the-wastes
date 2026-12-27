-- One NPC: its body, its order ("hold" or "go") and the reflex to fight zombies that come close.
-- Every decision is written to the journal together with its reason (KinWastes/Journal).
-- Not saved: an NPC is gone after the game is closed (docs/PLAN.md, stage 0).

require "KinWastes/Journal"
require "KinWastes/Windows"
require "TimedActions/ISTimedActionQueue"
require "TimedActions/WalkToTimedAction"

local K = KinWastes
local Npc = {
    THINK_MS = 100,
    NOTICE_MS = 400,        -- how often zombies get a chance to see the NPC
    NOTICE_TILES = 14,
    FIGHT_TILES = 7,        -- a zombie this close is fought, farther ones are left alone
    AIM_MS = 400,           -- weapon up for this long before the first swing
    SWING_MS = 300,         -- between tries; the game itself decides when the arms are free
    REPATH_MS = 700,        -- while chasing something that moves
    CHASE_MS = 5000,        -- a zombie not one step closer for this long cannot be reached ...
    IGNORE_MS = 8000,       -- ... and is left alone for a while
    CHECK_MS = 3000,        -- after spawning: one line in the log on whether the body really works
    SETTLE_MS = 2000,       -- after a fight: wait at most this long for the arms to come down before walking
    MAX_FAILS = 2,          -- walks that ended short of the goal before looking for another way
    STUCK_MS = 6000,        -- walking without moving
    FRUITLESS_MS = 15000,   -- fighting without hurting anything
    BUSY_SNAPSHOT_MS = 5000,
    IDLE_SNAPSHOT_MS = 30000,
    MAX_ERRORS = 5,
    FAR_TILES = 45,         -- beyond this the world around the NPC unloads: take it out first
    CLOTHES = { "Base.Tshirt_DefaultTEXTURE_TINT", "Base.Trousers_DefaultTEXTURE_TINT", "Base.Socks_Ankle",
        "Base.Shoes_TrainerTINT" },
    WEAPON = "Base.BaseballBat",
}
K.Npc = Npc
K.npcs = K.npcs or {}

local function distance(a, x, y)
    local dx, dy = a:getX() - x, a:getY() - y
    return math.sqrt(dx * dx + dy * dy)
end

local function equip(body)
    local inventory = body:getInventory()
    for _, name in ipairs(Npc.CLOTHES) do
        local item = inventory:AddItem(name)
        if item then body:setWornItem(item:getBodyLocation(), item) end
    end
    local weapon = inventory:AddItem(Npc.WEAPON)
    if weapon then
        body:setPrimaryHandItem(weapon)
        if weapon:isTwoHandWeapon() then body:setSecondaryHandItem(weapon) end
    end
end

function Npc.spawn(square)
    local female = ZombRand(2) == 0
    local body = KinNative.spawn(square:getX(), square:getY(), square:getZ(), female)
    if not body then
        K.log("no NPC: " .. tostring(KinNative.lastError()))
        return nil
    end
    local desc = body:getDescriptor()
    local now = getTimestampMs()
    local npc = { body = body, name = desc:getForename() .. " " .. desc:getSurname(), order = { kind = "hold" },
        fight = true, fails = 0, nextThink = 0, nextNotice = 0, nextSwing = 0, nextPath = 0, swings = 0, errors = 0,
        checkAt = now + Npc.CHECK_MS, nextSnapshot = now + Npc.CHECK_MS }
    table.insert(K.npcs, npc)
    local ok, err = pcall(equip, body)
    if not ok then K.log("ERROR could not equip: " .. tostring(err), npc) end
    K.log("spawned at " .. square:getX() .. "," .. square:getY() .. "," .. square:getZ() .. (female and ", a woman, " or ", a man, ")
        .. tostring(desc:getVoicePrefix()) .. " " .. tostring(desc:getVoiceType()), npc)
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
    npc.moved = nil
    start(npc, ISWalkToTimedAction:new(npc.body, square))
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
    npc.order = order
    npc.fails = 0
    npc.entry, npc.triedWindows, npc.windowsTried = nil, nil, nil
end

function Npc.remove(npc, why)
    for i = #K.npcs, 1, -1 do
        if K.npcs[i] == npc then table.remove(K.npcs, i) end
    end
    halt(npc)
    ISTimedActionQueue.queues[npc.body] = nil
    KinNative.despawn(npc.body)
    K.log("removed (" .. why .. ")", npc)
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

function Npc.hold(npc)
    setOrder(npc, { kind = "hold" })
    K.log("order: hold", npc)
end

function Npc.toggleFight(npc)
    npc.fight = not npc.fight
    K.log("order: fight zombies " .. tostring(npc.fight), npc)
end

local function reach(body)
    local weapon = body:getPrimaryHandItem()
    if weapon and instanceof(weapon, "HandWeapon") then return math.max(0.8, weapon:getMaxRange() - 0.15) end
    return 0.8
end

local function beginFight(npc, now)
    halt(npc)
    npc.fighting = { since = now, hits = KinNative.hits(npc.body), swings = npc.swings }
    K.note(npc, "a zombie is close, fighting. " .. KinNative.threats(npc.body, Npc.FIGHT_TILES))
end

local function endFight(npc, why, now)
    local f = npc.fighting
    K.log(string.format("fight over (%s): %.1f s, %d swings asked, %d hits, health %.0f", why, (now - f.since) / 1000,
        npc.swings - f.swings, KinNative.hits(npc.body) - f.hits, npc.body:getBodyDamage():getOverallBodyHealth()), npc)
    npc.fighting = nil
    npc.fails = 0
    npc.settleUntil = now + Npc.SETTLE_MS
    halt(npc)
end

-- False when the zombie cannot be reached
local function chase(npc, zombie, gap, now)
    if npc.quarry ~= zombie or gap < npc.quarryGap - 0.3 then
        npc.quarry, npc.quarryGap, npc.quarryAt = zombie, gap, now
    elseif now - npc.quarryAt > Npc.CHASE_MS then
        K.log(string.format("PROBLEM no closer than %.1f tiles to the zombie for %d s, leaving it alone", gap,
            Npc.CHASE_MS / 1000), npc)
        npc.quarry = nil
        npc.ignoreUntil = now + Npc.IGNORE_MS
        return false
    end
    setState(npc, "closing in", string.format("the zombie is %.1f tiles away", gap))
    setAim(npc, false, now)
    if now >= npc.nextPath then
        npc.nextPath = now + Npc.REPATH_MS
        walk(npc, zombie:getCurrentSquare())
    end
    return true
end

local function fight(npc, zombie, now)
    local body = npc.body
    local gap = distance(body, zombie:getX(), zombie:getY())
    if gap > reach(body) then return chase(npc, zombie, gap, now) end
    npc.quarry = nil
    setState(npc, "fighting", string.format("within reach, %.1f tiles", gap))
    halt(npc)
    setAim(npc, true, now)
    body:faceThisObject(zombie)
    if now - npc.aimSince >= Npc.AIM_MS and now >= npc.nextSwing then
        npc.nextSwing = now + Npc.SWING_MS
        npc.swings = npc.swings + 1
        KinNative.attack(body)
    end
    local f = npc.fighting
    if now - f.since > Npc.FRUITLESS_MS and not f.told and KinNative.hits(body) == f.hits then
        f.told = true
        K.log("PROBLEM fighting for " .. Npc.FRUITLESS_MS / 1000 .. " s and hurt nobody. " .. Npc.snapshot(npc), npc)
    end
    return true
end

-- A walk that begins while the arms are still up ends at once
local function settling(npc, now)
    if not npc.settleUntil or now >= npc.settleUntil or npc.bodyState == "idle" or npc.bodyState == "movement" then
        npc.settleUntil = nil
        return false
    end
    return true
end

local function calm(npc, now)
    local body, order = npc.body, npc.order
    setAim(npc, false, now)
    if settling(npc, now) then return end
    if order.kind ~= "go" then
        halt(npc)
        setState(npc, "holding", "nothing to do")
        return
    end
    if distance(body, order.x + 0.5, order.y + 0.5) < 0.9 and math.floor(body:getZ()) == order.z then
        setOrder(npc, { kind = "hold" })
        K.log("arrived", npc)
        return
    end
    if busy(npc) then return end
    local square = getCell():getGridSquare(order.x, order.y, order.z)
    if npc.entry then
        npc.action = nil
        setState(npc, "opening a window", "no other way")
        local result = K.Windows.step(npc, now, start, walk)
        if result == "busy" then return end
        npc.fails = result == "ready" and 0 or Npc.MAX_FAILS
    elseif npc.action then
        npc.action = nil
        npc.fails = npc.fails + 1
        K.note(npc, string.format("the walk ended %.1f tiles short of the goal (%d)",
            distance(body, order.x + 0.5, order.y + 0.5), npc.fails))
    end
    if npc.fails >= Npc.MAX_FAILS or not square then
        if square and K.Windows.begin(npc) then return end
        setOrder(npc, { kind = "hold" })
        K.log("gave up: " .. (square and "no way there" or "the goal is not loaded"), npc)
        body:Say(getText("IGUI_KinWastes_NoWay"))
        return
    end
    setState(npc, "walking", "the goal is " .. string.format("%.1f tiles away", distance(body, order.x, order.y)))
    walk(npc, square)
end

-- What happened to the body since the last look
local function watch(npc, now)
    local body = npc.body
    local state = tostring(body:getCurrentActionContextStateName())
    if state ~= npc.bodyState then
        if npc.bodyState then K.note(npc, "body: " .. npc.bodyState .. " -> " .. state) end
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
    if busy(npc) and npc.action.location then
        local m = npc.moved
        if not m or distance(body, m.x, m.y) > 0.3 then
            npc.moved = { x = body:getX(), y = body:getY(), at = now }
        elseif now - m.at > Npc.STUCK_MS and not m.told then
            m.told = true
            K.log("PROBLEM walking on the spot for " .. Npc.STUCK_MS / 1000 .. " s. " .. Npc.snapshot(npc), npc)
        end
    end
    if now >= npc.nextSnapshot then
        npc.nextSnapshot = now + ((npc.fighting or npc.order.kind == "go") and Npc.BUSY_SNAPSHOT_MS or Npc.IDLE_SNAPSHOT_MS)
        K.note(npc, "now: " .. Npc.snapshot(npc))
    end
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
            K.log("died. " .. Npc.snapshot(npc), npc)
        end
        return
    end
    if distance(body, player:getX(), player:getY()) > Npc.FAR_TILES then
        Npc.remove(npc, "too far from the player")
        return
    end
    if npc.checkAt and now >= npc.checkAt then
        npc.checkAt = nil
        K.log(KinNative.describe(body), npc)
    end
    watch(npc, now)
    if now >= npc.nextNotice then
        npc.nextNotice = now + Npc.NOTICE_MS
        KinNative.notice(body, Npc.NOTICE_TILES)
    end
    -- Half through a window nothing else can be done
    if npc.bodyState:find("^climb") then return end
    -- One that could not be reached is still hit when it comes by itself
    local ignoring = npc.ignoreUntil and now < npc.ignoreUntil
    local zombie = npc.fight and KinNative.nearestZombie(body, ignoring and reach(body) or Npc.FIGHT_TILES) or nil
    if zombie then
        if not npc.fighting then beginFight(npc, now) end
        if fight(npc, zombie, now) then return end
    end
    if npc.fighting then endFight(npc, zombie and "out of reach" or "nobody left", now) end
    calm(npc, now)
end

local nextSweep = 0
local nextCost = 0
local function onTick()
    if not KinNative then return end
    local news = KinNative.takeNews()
    if news then K.note(nil, news) end
    if #K.npcs == 0 then return end
    local player = getSpecificPlayer(0)
    -- Above speed 2 the game cancels walking for everybody: wait it out.
    if not player or getGameSpeed() == 0 or getGameSpeed() > 2 then return end
    local now = getTimestampMs()
    if now >= nextSweep then
        nextSweep = now + 1000
        KinNative.sweep()
    end
    if now >= nextCost then
        nextCost = now + 60000
        K.note(nil, "bridge: " .. KinNative.report())
    end
    for i = #K.npcs, 1, -1 do
        local npc = K.npcs[i]
        if not KinNative.isBody(npc.body) then
            table.remove(K.npcs, i)
            ISTimedActionQueue.queues[npc.body] = nil
            K.log("body left the world" .. (npc.dead and " (a corpse now)" or ""), npc)
        elseif now >= npc.nextThink then
            npc.nextThink = now + Npc.THINK_MS
            local ok, err = pcall(think, npc, player, now)
            if not ok then
                npc.errors = npc.errors + 1
                K.log("ERROR in state " .. tostring(npc.state) .. ", order " .. npc.order.kind .. ": " .. tostring(err), npc)
                if npc.errors >= Npc.MAX_ERRORS then Npc.remove(npc, "too many errors") end
            end
        end
    end
end

Events.OnTick.Add(onTick)
Events.OnGameStart.Add(function()
    K.npcs = {}
    if KinNative then KinNative.reset() end
end)
