local K, Npc = KinWastes, KinWastes.Npc
fire("OnGameStart")
-- Who they were comes later: at first all are the same
local realMake = K.Past.make
local CLOTHES = { "Base.Tshirt_DefaultTEXTURE_TINT", "Base.Trousers_DefaultTEXTURE_TINT", "Base.Socks_Ankle", "Base.Shoes_TrainerTINT" }
function K.Past.make(n)
    local body = n.body
    for _, perk in ipairs({ "Fitness", "Strength" }) do body:setPerkLevelDebug(perk, 6) end
    for _, name in ipairs(CLOTHES) do
        local item = body:getInventory():AddItem(name)
        body:setWornItem(item:getBodyLocation(), item)
    end
    body:setPrimaryHandItem(body:getInventory():AddItem("Base.BaseballBat"))
    K.Mend.equip(body)
end
local STOCK, leisure = K.Loot.STOCK, K.Leisure.think
K.Loot.STOCK = K.Loot.WANT      -- and so do stocks and spare time
K.Leisure.think = function() return false end
-- Everybody goes looking for things; at first they shall not
local spawnFree = Npc.spawn
function Npc.spawn(where)
    local n = spawnFree(where)
    n.noLoot = true
    return n
end
local npc = Npc.spawn(square(12, 12, 0))
assert(files["KinWastes_journal_1.txt"], "a journal is begun")
assert(npc and #K.npcs == 1 and worn == #CLOTHES and npc.body.hand == bat, "spawned, dressed and armed")

Npc.go(npc, square(18, 12, 0))
tick(100)
assert(npc.order.kind == "hold" and math.abs(npc.body.x - 18.5) < 1, "walks to the point")

zombie = newZombie(22.5, 12.5)
Npc.go(npc, square(12, 12, 0))
tick(300)
assert(zombie == nil, "kills a zombie that is close")
assert(npc.body.aim == false, "lowers the weapon afterwards")
assert(math.abs(npc.body.x - 12.5) < 1, "goes on with the order after the fight")

npc.fight = false
zombie = newZombie(13.5, 12.5)
tick(50)
assert(zombie.hits == 0, "does not fight when told not to")
zombie = nil
npc.fight = true

blocked = true
Npc.go(npc, square(30, 12, 0))
tick(50)
assert(npc.order.kind == "hold" and npc.body.said == 1, "gives up when there is no way")
blocked = false

-- a way round is gone when it is short, and refused when it leads round half the town
assert(npc.body:getClimbingFailChanceInt() >= 1, "fit enough for tall fences")
detour = 30
Npc.go(npc, square(24, 12, 0))
tick(200)
assert(math.abs(npc.body.x - 24.5) < 1, "goes a short way round")
detour, npc.body.said = 200, 0
Npc.go(npc, square(12, 12, 0))
tick(100)
assert(npc.order.kind == "hold" and npc.body.said == 1 and npc.body.x > 23, "refuses a very long one: " .. npc.body.x)
detour = nil

-- the goal is in a room that only a window leads to
local function house(locked)
    K.npcs, live = {}, {}
    local room = {}
    room.getName = function() return "kitchen" end
    for x = 20, 24 do for y = 10, 14 do square(x, y, 0).room = room end end
    local w = newWindow(square(20, 12, 0))
    w.locked = locked
    wall = true     -- as in the game: the pathfinder never uses the window, open or not
    npc = Npc.spawn(square(12, 12, 0))
    Npc.go(npc, square(22, 12, 0))
    tick(700)
    return w
end
local shut = house(false)
assert(shut.open and not shut.smashed, "opens a window that is not locked")
assert(npc.order.kind == "hold" and math.abs(npc.body.x - 22.5) < 1, "and gets in")
shut = house(true)
assert(letGos == 1, "pulls at a locked one until tired, then lets go: " .. letGos)
assert(shut.smashed and shut.cleared, "breaks a locked one and clears the glass")
assert(math.abs(npc.body.x - 22.5) < 1, "and gets in too")
assert(climbs == 2, "one climb each: " .. climbs)
-- the window is broken already; a second one leads into another house
K.npcs, live = {}, {}
local other = newWindow(square(16, 12, 0))
square(16, 12, 0).room, square(15, 12, 0).room = nil, {}
npc = Npc.spawn(square(12, 12, 0))
Npc.go(npc, square(22, 12, 0))
tick(400)
assert(climbs == 3 and math.abs(npc.body.x - 22.5) < 1, "uses the broken window again")
assert(not other.open and not other.smashed, "leaves alone a window that does not lead to the goal")
square(16, 12, 0).window, square(15, 12, 0).room = nil, nil
-- the goal is under furniture
square(22, 12, 0).taken = true
Npc.go(npc, square(22, 12, 0))
assert(npc.order.x ~= 22 or npc.order.y ~= 12, "takes a square next to a taken one")
assert(square(npc.order.x, npc.order.y, 0).room == square(22, 12, 0).room, "in the same room")
square(22, 12, 0).taken = nil
-- the climbing fails
stuck = true
K.npcs, live = {}, {}
npc = Npc.spawn(square(12, 12, 0))
Npc.go(npc, square(22, 12, 0))
local seen = K.Journal.problems
tick(400)
assert(climbs == 6 and K.Journal.problems == seen + 1 and npc.order.kind == "hold", "gives up a window after three climbs")
stuck = nil
wall = nil
described = 1
Npc.go(npc, square(12, 12, 0))
tick(150)

gameSpeed = 3
Npc.go(npc, square(18, 12, 0))
tick(100)
assert(npc.order.kind == "hold" and math.abs(npc.body.x - 18.5) < 1 and gameSpeed == 3, "walks on while time flies")
zombie = newZombie(npc.body.x + 3, npc.body.y)
tick(5)
assert(gameSpeed == 1, "somebody comes: time slows down")
zombie = nil
tick(50)

-- a zombie that never gets hurt, one that cannot be reached
zombie = newZombie(npc.body.x + 1, npc.body.y)
zombie.tough = true
local before = K.Journal.problems
tick(400)
assert(K.Journal.problems == before + 1, "notices a fruitless fight, once: " .. K.Journal.problems - before)
zombie = newZombie(npc.body.x + 5, npc.body.y)
blocked = true
tick(130)
assert(K.Journal.problems == before + 2 and not npc.fighting, "leaves alone what it cannot reach")
zombie, blocked = nil, false
tick(200)

-- several at once: the weapon is up in time, it steps back between swings and seldom shoves
local home = npc.body.x
steps, attacks, shoves, crowd = 0, 0, 0, 2
zombie = newZombie(home + 6, npc.body.y)
zombie.after, zombie.speed, zombie.tough = npc.body, 0.03, true
tick(300)
assert(attacks >= 5 and steps > 10, "swings and steps back: " .. attacks .. " " .. steps)
assert(shoves <= attacks / 3, "keeps room for the weapon: " .. shoves .. " shoves of " .. attacks)
assert(npc.body.x < home, "backs off from them")
-- in a corner it fights on
cornered, attacks = true, 0
tick(200)
assert(attacks >= 3 and not npc.body.step, "fights with its back to the wall: " .. attacks)
cornered = nil
zombie = nil
tick(5)
assert(not npc.fighting and not npc.body.step and not npc.body.aim, "stands easy afterwards")

-- too many: runs until they are far, then stops running
crowd = 5
zombie = newZombie(npc.body.x + 4, npc.body.y)
zombie.after, zombie.speed = npc.body, 0
attacks = 0
tick(3)
assert(npc.state == "fleeing" and npc.body.running and not npc.body.aim, "runs from five")
assert(npc.body.sprints, "and sprints with one so close")
halts, turns = 0, 0
for _ = 1, 40 do if npc.state == "fleeing" then tick(1) end end
assert(npc.body.sprints == false or npc.state ~= "fleeing", "but no longer than it has to")
assert(turns > 0 and halts <= 1, "a new goal does not stop it: " .. turns .. " turns, " .. halts .. " stops")
tick(200)
assert(math.abs(npc.body.x - zombie.x) > 10 and not npc.body.running and attacks == 0, "until it is safe")
-- those that are after it are seen from afar, and it runs until nobody is after it
zombie = newZombie(npc.body.x + 10, npc.body.y)
zombie.after, zombie.speed = npc.body, 0.02
tick(4)
assert(npc.state == "fleeing", "does not wait until they are all around")
for _ = 1, 200 do
    tick(1)
    if npc.state ~= "fleeing" then break end
end
assert(math.abs(npc.body.x - zombie.x) > 18, "runs until they have lost it: " .. math.abs(npc.body.x - zombie.x))
-- held by one: shoves it off and runs on
zombie = newZombie(npc.body.x + 0.8, npc.body.y)
zombie.after, zombie.speed, zombie.tough = npc.body, 0, true
held, attacks = true, 0
tick(60)
assert(attacks >= 1 and not held, "breaks free")
tick(100)
assert(attacks <= 2 and math.abs(npc.body.x - zombie.x) > 5, "and runs on: " .. attacks)
zombie = newZombie(npc.body.x + 4, npc.body.y)
tick(200)
crowd = nil
-- in a yard: over the fence, once, and on
zombie = nil
tick(5)
npc.body.x = 12.5
yard, crowd = true, 5
zombie = newZombie(npc.body.x + 5, npc.body.y)
zombie.after, zombie.speed = npc.body, 0.02
tick(4)
for _ = 1, 300 do
    tick(1)
    if npc.state ~= "fleeing" then break end
end
assert(fenceClimbs == 1 and math.abs(npc.body.x - zombie.x) > 18, "climbs over a fence and runs on: " .. fenceClimbs)
crowd = nil
-- one that is shoved away comes back to a weapon that is still up
zombie = newZombie(npc.body.x + 3, npc.body.y)
zombie.after, zombie.speed, zombie.tough = npc.body, 0.05, true
tick(60)
local lowered = 0
for _ = 1, 8 do
    zombie.x = npc.body.x + 1.45
    for _ = 1, 30 do
        tick(1)
        if not npc.body.aim then lowered = lowered + 1 end
    end
end
assert(lowered == 0, "keeps the weapon up between blows: " .. lowered)
zombie = nil
tick(5)
npc.body.x = 12.5
crowd = 5
zombie = newZombie(npc.body.x + 4, npc.body.y)
tick(200)
-- an order that leads back to them is given up after a while
local danger = square(math.floor(zombie.x), 12, 0)
npc.body.said = 0
Npc.go(npc, danger)
tick(3000)
assert(npc.order.kind == "hold" and npc.body.said == 1, "gives up an order that is too dangerous")
zombie, crowd = nil, nil
Npc.go(npc, square(12, 12, 0))
tick(400)
bites, health = 1, 80
tick(5)
bites, health = 0, 100

-- fences: one over a low fence is let come or left alone, blows that get to nobody are not repeated for ever
npc.order, health = { kind = "hold" }, 100
npc.ignoreUntil, npc.vainUntil = nil, nil
zombie = newZombie(npc.body.x + 3, npc.body.y)
zombie.fenced, zombie.tough, home = "low", true, npc.body.x
local tired = 0
for _ = 1, 300 do
    tick(1)
    if npc.body.aim then tired = tired + 1 end
end
assert(npc.body.x < home - 5, "does not climb over to it, and does not stand there either: " .. npc.body.x - home)
assert(tired > 10 and tired < 200, "waits for it, but not all the time: " .. tired)
zombie = nil
tick(200)
zombie = newZombie(npc.body.x + 1, npc.body.y)
zombie.fenced, attacks, seen = "unseen", 0, K.Journal.problems
tick(150)
assert(attacks == K.Combat.MISSES and K.Journal.problems == seen + 1 and not npc.fighting, "stops hitting the fence: " .. attacks)
zombie = nil
tick(200)
-- three together that do not come are not walked up to; an order right among them is given up, another one is not
company, zombie = 3, newZombie(npc.body.x + 5, npc.body.y)
zombie.tough, home = true, npc.body.x
tick(100)
assert(npc.body.x < home - 5 and not npc.fighting, "does not walk into a group, but out of its way: " .. npc.body.x - home)
npc.ignoreUntil, npc.body.said, npc.asideAt = nil, 0, nil
zombie.x, home = npc.body.x + 5, npc.body.x
Npc.go(npc, square(math.floor(zombie.x), 12, 0))
tick(100)
assert(npc.order.kind == "hold" and npc.body.said == 1 and npc.body.x < home + 1, "nor is it sent there")
company, zombie, npc.ignoreUntil = nil, nil, nil
tick(100)
-- behind a tall fence: does not climb over to them, goes out of their way, but stays when told to
npc.body.x, npc.body.y, npc.body.said, barred = 12.5, 12.5, 0, 2
Npc.go(npc, square(16, 12, 0))
tick(12)
assert(npc.order.kind == "hold" and npc.body.said == 1 and npc.body.x < 14.5, "does not climb over to them: " .. npc.body.x)
tick(10)
assert(npc.state == "moving away", "goes away: " .. tostring(npc.state))
home = npc.body.x
barred = nil
tick(200)
assert(npc.body.x < home - 5 and npc.state == "holding", "far enough: " .. home - npc.body.x)
barred, home = 2, npc.body.x
Npc.hold(npc)
tick(100)
assert(math.abs(npc.body.x - home) < 0.2, "stays when told to")
barred, npc.asideAt = nil, nil
npc.order = { kind = "hold" }
-- with aching arms three are too many
crowd, zombie = 3, newZombie(npc.body.x + 4, npc.body.y)
zombie.tough = true
tick(3)
assert(npc.state ~= "fleeing", "stands up to three: " .. npc.state)
force = 0.2
tick(3)
assert(npc.state == "fleeing", "but not when it is worn out: " .. npc.state)
force, crowd, zombie = nil, nil, nil
tick(700)
-- one on the ground: up to it and the foot, that spares the weapon
local function lying(gap, more)
    zombie, hows = newZombie(npc.body.x + gap, npc.body.y), {}
    zombie.down = true
    for k, v in pairs(more or {}) do zombie[k] = v end
end
lying(1.1)
tick(400)
assert(zombie == nil and (hows.stomp or 0) >= 3 and not hows.weapon and not npc.body.step, "stomps: " .. tostring(hows.stomp))
-- the head lies farther off than the hips: over the head first; one whose head is out of reach gets it on the body
parts = {}
lying(0.9, { head = 0.8 })
tick(300)
assert(zombie == nil and parts.head and not parts.body and not parts.legs, "stomps on the head")
parts, barefoot = {}, true
lying(0.9, { head = 0.9 })
tick(300)
assert(zombie == nil and hows.weapon and parts.head and not parts.legs, "and so does the weapon")
parts, barefoot = {}, nil
lying(0.9, { headless = true })
tick(300)
assert(zombie == nil and parts.body and not parts.legs, "else the body, not the legs")
-- with another one close the weapon is quicker; without shoes the foot would suffer
crowd = 2
lying(1.1, { after = npc.body, speed = 0 })
local standing = KinNative.standing
KinNative.standing = function() return 2 end
tick(200)
assert(zombie == nil and hows.weapon >= 3 and not hows.stomp, "the weapon in a crowd")
KinNative.standing, crowd, barefoot = standing, nil, true
lying(1.1)
tick(200)
assert(zombie == nil and hows.weapon >= 3 and not hows.stomp, "the weapon without shoes")
-- something in the way: not for ever
barefoot, rubble = nil, 0.7
lying(1.1)
tick(300)
assert(zombie == nil and hows.weapon and not hows.stomp, "the weapon where the foot does not get to")
rubble = nil
-- weak arms: a shove, and when it lies the foot
force, topples = 0.1, true
zombie, hows = newZombie(npc.body.x + 0.9, npc.body.y), {}
tick(400)
assert(zombie == nil and hows.shove == 1 and hows.stomp >= 3 and not hows.weapon, "weak arms: shoves, then stomps")
force, topples = nil, nil
tick(100)
-- slipping off a tall fence is no reason to give up; too often is
npc.body.x, npc.body.y, npc.body.said, slips = 12.5, 12.5, 0, 4
Npc.go(npc, square(18, 12, 0))
tick(400)
assert(slips == 0 and npc.body.said == 0 and math.abs(npc.body.x - 18.5) < 1, "tries the fence again: " .. slips)
slips = 100
Npc.go(npc, square(12, 12, 0))
tick(600)
assert(npc.body.said == 1 and npc.order.kind == "hold", "but not for ever: " .. slips)
slips = 0
Npc.go(npc, square(12, 12, 0))
tick(200)
-- it learns like a player, and the player still does
addXp(npc.body, "Blunt", 3)
addXp(player, "Blunt", 3)
assert(npc.body.xp.Blunt == 3 and gameXp == 1 and npc.learned >= 3, "gets the experience the game keeps from it")
assert(npc.body.xp.Nimble > 10 and npc.body.xp.Nimble <= moves and xpUpdate.lastX == 1, "moving teaches too: " .. tostring(moves))
fire("LevelPerk", npc.body, "Blunt", 1)

-- wounds: the bleeding one first, with a torn shirt; then the scratch; the trousers stay on
local parts, bag = npc.body.parts, npc.body.inventory
parts[1].scratch, parts[2].bleeds, wraps = 5, 10, 0
tick(20)
assert(npc.state == "mending" and npc.body.said >= 0, "sees to its wounds: " .. tostring(npc.state))
for _ = 1, 100 do if not parts[2].wrapped then tick(1) end end
assert(parts[2].wrapped and not parts[1].wrapped and bag:count("Tshirt_DefaultTEXTURE_TINT") == 0, "the bleeding one first")
tick(150)
assert(parts[1].wrapped and wraps == 2 and npc.state == "holding", "then the other one: " .. wraps)
assert(bag:count("Socks_Ankle") == 1 and bag:count("Trousers_DefaultTEXTURE_TINT") == 1, "nothing but the shirt")
-- a dirty bandage is changed, once
parts[2].stale = true
bag:AddItem("Base.RippedSheets")
tick(200)
assert(parts[2].wrapped and not parts[2].stale and wraps == 4 and npc.state == "holding", "changes a dirty bandage: " .. wraps)
-- an order waits for the bandage and is carried out then
parts[3].bleeds = 10
bag:AddItem("Base.Tshirt_DefaultTEXTURE_TINT")
Npc.go(npc, square(18, 12, 0))
tick(20)
assert(npc.state == "mending", "a bandage before the way")
tick(300)
assert(parts[3].wrapped and npc.order.kind == "hold" and math.abs(npc.body.x - 18.5) < 1, "and then it goes")
assert(bag:count("Tshirt_DefaultTEXTURE_TINT") == 0 and bag:count("Trousers_DefaultTEXTURE_TINT") == 1, "the spare shirt, but no trousers")
-- on the run, with a lead; a zombie that comes close interrupts it
parts[1].wrapped, parts[1].scratch, parts[1].bleeds, crowd, wraps = false, nil, 10, 5, 0
npc.body.x = 12.5
zombie = newZombie(npc.body.x + 6, npc.body.y)
zombie.after, zombie.speed = npc.body, 0.02
local mended
tick(4)
assert(npc.state == "fleeing", "runs first: " .. npc.state)
for _ = 1, 400 do
    tick(1)
    if npc.state == "mending" and npc.fighting then mended = true end
    if npc.state ~= "fleeing" and npc.state ~= "mending" then break end
end
assert(mended and parts[1].wrapped and wraps == 1, "bandages on the run")
zombie = nil
tick(20)
parts[1].wrapped, crowd = false, nil
bag:AddItem("Base.RippedSheets")
npc.mendAt = nil
for _ = 1, 100 do if npc.state ~= "mending" then tick(1) end end
tick(4)
assert(npc.state == "mending", "begins")
zombie = newZombie(npc.body.x + 3, npc.body.y)
tick(4)
assert(npc.state ~= "mending" and not parts[1].wrapped, "leaves off for a zombie: " .. npc.state)
tick(400)
assert(zombie == nil and parts[1].wrapped, "and goes on afterwards")
-- losing blood in a fight: with the zombie down the bandage comes first; from one on its feet it runs
parts[1].wrapped, health = false, 60
bag:AddItem("Base.RippedSheets")
zombie = newZombie(npc.body.x + 1.2, npc.body.y)
zombie.down, zombie.tough = true, true
for _ = 1, 120 do if not parts[1].wrapped then tick(1) end end
assert(parts[1].wrapped and zombie, "bandages while they are down: " .. npc.state)
parts[1].wrapped, zombie.down = false, nil
bag:AddItem("Base.RippedSheets")
tick(10)
assert(npc.state == "fleeing" or npc.state == "breaking free", "a bleeding one runs from one zombie: " .. npc.state)
zombie, health = nil, 100
tick(300)
assert(parts[1].wrapped, "and bandages when it is safe")
-- in vain; and nothing left
parts[2].wrapped, parts[2].bleeds, fumbles = false, 10, true
bag:AddItem("Base.RippedSheets")
seen = K.Journal.problems
tick(500)
assert(K.Journal.problems == seen + 1, "notices bandaging in vain, once: " .. K.Journal.problems - seen)
fumbles, npc.mendAt = nil, nil
for _, kind in ipairs({ "RippedSheets", "RippedSheetsDirty" }) do
    for _, item in ipairs(bag:getItems().t) do if item.kind == kind then bag:Remove(item) break end end
end
assert(heldCloth == K.Mend.CLOTH, "holds a cloth while tearing")
-- before it bleeds to death it gives the trousers, too
npc.mendAt = nil
for _ = 1, 200 do if bag:count("Trousers_DefaultTEXTURE_TINT") > 0 or not parts[2].wrapped then tick(1) end end
assert(bag:count("Trousers_DefaultTEXTURE_TINT") == 0 and parts[2].wrapped, "the trousers are the last thing to go")
parts[2].wrapped = false
while bag:count("RippedSheets") > 0 do
    for _, item in ipairs(bag:getItems().t) do if item.kind == "RippedSheets" then bag:Remove(item) break end end
end
npc.body.said = 0
tick(200)
assert(npc.body.said == 1 and npc.state == "holding", "says once that there is nothing left: " .. npc.body.said)
parts[2].bleeds = nil

local options = 0
ISContextMenu.getNew = function() return context end
context = { addOption = function() options = options + 1 return {} end, addSubMenu = function() end }
fire("OnFillWorldObjectContextMenu", 0, context, { { getSquare = function() return square(1, 1, 0) end } }, false)
assert(options == 5, "the menu has all its options: " .. options)

fire("OnKeyPressed", 37)
local w = K.panel
assert(w and w.visible, "the key opens the window")
local function press(key)
    for _, b in ipairs(w.buttons) do if b.def.key == key then b.f(b.target, b) return end end
    error("no button " .. key)
end
local function frame() now = now + 250 w:prerender() w:render() end
frame()
assert(w.chosen == npc and #w.people.items == 1 and #w.log.items > 10 and w.texts > 5, "shows the NPC and the journal")
mouseX, mouseY = 15.5, 13.5
press("Spawn") frame()
fire("OnMouseDown", 0, 0)
assert(#K.npcs == 2 and w.chosen == K.npcs[2] and not w.picking, "puts an NPC where the mouse is")
mouseX = 17.5
press("Go") fire("OnMouseDown", 0, 0)
assert(w.chosen.order.x == 17, "sends the chosen one")
tick(2)
assert(highlights > 0, "shows the goal")
press("Go") fire("OnRightMouseDown", 0, 0)
assert(not w.picking, "the right button cancels")
press("LootIsOn") frame()
assert(w.chosen.noLoot == false, "looting can be switched")
press("LootIsOn") frame()
for _, key in ipairs({ "Come", "Hold", "Wound", "FightIsOn", "Filter", "Report", "Mark" }) do press(key) frame() end
assert(w.chosen.fight == false and K.Journal.marks == 1, "the buttons work")
press("Remove") frame()
assert(#K.npcs == 1 and w.chosen == npc, "and the last one takes the NPC away")
fire("OnKeyPressed", 37)
assert(not w.visible, "the key closes the window")

table.insert(news, "ERROR from Java")
tick(30)
local story = files[K.Journal.file]
for _, part in ipairs({ "order: go to 22,12,0", "not going all the way round", "climbed from", "window: trying to open it", "window: does not give in 15 s", "breaking free", "over a low fence", "running away: bleeding, health 60", "tearing up Tshirt_DefaultTEXTURE_TINT", "bandaging Hand_L with RippedSheets", "nothing left to bandage", "disturbed while", "wounded by the player", "breaking it", "22,12 is taken", "window: I am through", "could not climb through in 3 tries", "swing: hit", "hurt: health 100.0 -> 80.0, bites 1",
    "PROBLEM fighting", "leaving it alone", "stepped back", "no room behind me", "running away: 5 of them", "too dangerous", "=== MARK 1", "ERROR from Java", "fight over", "now: at",
    "learned: Blunt is now 1", "it stays behind the fence", "met nothing", "slipped off the fence", "little strength left",
    "they wait right behind the fence", "and I let them be: 3 together", "behind the fence, going to", "tearing up Trousers" }) do
    assert(story:find(part, 1, true), "the journal tells about: " .. part)
end

-- looking for things: what lies about first, then the house, room by room
K.npcs, live, squares, fills = {}, {}, {}, 0
Npc.spawn = spawnFree
newHouse("A", 20, 22, { "kitchen", "bedroom" })
local axe, bag2, worse = newWeapon("Axe", 2), newBag("Bag_Schoolbag"), newWeapon("Plank", 0.5)
local rags = {}
for i = 1, 7 do rags[i] = newItem("RippedSheets", nil, 2) end
local corpse = newContainer(square(14, 24, 0), "inventorymale", { worse, newWeapon("Pistol", 3, { isRanged = true }) }, true)
local counter = newContainer(square(22, 22, 0), "counter", { newFood("Crisps", 0.15), newFood("Apple", 0.2, { isRotten = true }),
    newFood("Steak", 0.4, { isbDangerousUncooked = true }), newTin("TinnedBeans"), newFood("Flour", 0), newDrink("Bleach", 1, "water", true),
    newDrink("WaterBottle", 1, "water"), newDrink("Whiskey", 1, "alcohol") })
local closet = newContainer(square(29, 22, 0), "wardrobe", { bag2, axe, newBag("Bag_Second"), newThing("Spoon", "InventoryItem", {}) })
local cabinet = newContainer(square(29, 26, 0), "medicine", rags)
local shut2 = newContainer(square(22, 26, 0), "crate", { newWeapon("Katana", 9) })
shut2.locked = true
npc = Npc.spawn(square(12, 24, 0))
local first = newWeapon("BaseballBat", 1)
npc.body.inventory:put(first)
npc.body.hand = first
tick(4)
assert(npc.state == "going to search" and npc.loot.container == corpse, "the corpse first: " .. tostring(npc.state))
-- somebody comes: leaves off, and goes on afterwards
zombie = newZombie(npc.body.x + 7.7, npc.body.y)
tick(3)
-- (standing idle for one that knows nothing of it, too far for a fight, was the mark of 0.0.36)
assert(npc.loot and npc.body.sneaks, "goes on for one that has not noticed it, but crouched: " .. npc.state)
zombie.after, zombie.speed = npc.body, 0
tick(3)
assert(npc.loot == nil and npc.state ~= "going to search", "not with one after it: " .. npc.state)
zombie.x = npc.body.x + 20
tick(4)
assert(npc.loot, "begins again")
zombie.x = npc.body.x + 3
tick(400)
assert(zombie == nil and corpse.explored and corpse:contains(worse), "leaves a weapon that is no better")
for _ = 1, 3000 do if not npc.content and not npc.told then tick(1) end end
local pockets = npc.body.inventory
assert(npc.body.back == bag2 and closet:count("Bag_Second") == 1, "one bag, on its back")
assert(npc.body.hand == axe and pockets:contains(first), "the better weapon in hand, the old one for spare")
assert(K.Mend.supply(npc.body) == 5 and cabinet:count("RippedSheets") == 2, "takes no more bandages than it wants: " .. K.Mend.supply(npc.body))
assert(counter:count("Crisps") == 0 and counter:count("WaterBottle") == 0, "food and water")
assert(counter:count("Apple") == 1 and counter:count("Steak") == 1 and counter:count("Flour") == 1 and counter:count("Bleach") == 1
    and counter:count("Whiskey") == 0, "nothing rotten, raw or poisonous; whiskey is for wounds")
assert(counter:count("TinnedBeans") == 0, "a can may be of use later")
assert(not shut2.explored and fills == 4, "looks into each once, but not into a locked one: " .. fills)
assert(npc.told and npc.state == "holding" and npc.body.said == 0, "then it rests: " .. npc.state)
-- a third weapon: the worst stays where the best was
local sword = newWeapon("Sword", 4)
newContainer(square(math.floor(npc.body.x), 23, 0), "counter", { sword })
npc.lootAt = nil
tick(300)
assert(npc.body.hand == sword and pockets:contains(axe) and not pockets:contains(first), "no third weapon without a place for it")
-- too heavy; and one that does not come loose
npc.body.load = 11.5
local heavy = newContainer(square(math.floor(npc.body.x), 25, 0), "counter", { newWeapon("Sledge", 9) })
npc.lootAt = nil
tick(200)
assert(heavy:count("Sledge") == 1, "leaves what is too heavy")
npc.body.load, jammed, seen = 5, true, K.Journal.problems
local stiff = newContainer(square(math.floor(npc.body.x), 22, 0), "crate", { newWeapon("Halberd", 20) })
npc.lootAt = nil
tick(400)
assert(stiff:count("Halberd") == 1 and K.Journal.problems == seen + 1 and npc.loot == nil, "gives up a thing it cannot take")
jammed = nil
-- told to stay it stays; told not to look it does not; sent somewhere it goes
local more = newContainer(square(math.floor(npc.body.x), 24, 0), "crate", { newFood("Bread", 0.3) })
Npc.hold(npc)
tick(100)
assert(not more.explored, "stay means stay")
npc.order = { kind = "hold" }
K.Loot.toggle(npc)
tick(100)
assert(not more.explored and npc.noLoot, "switched off")
K.Loot.toggle(npc)
tick(4)
assert(npc.loot, "switched on again")
Npc.go(npc, square(25, 24, 0))
assert(not npc.loot, "an order comes first")
tick(200)
assert(more.explored, "and then it looks on: " .. npc.body.x)
-- called out of a room half searched: it comes back for the rest
K.npcs, live = {}, {}
newHouse("B", 20, 30, { "parlour", "store" })
player.x, player.y = 20, 28
local one, two = newContainer(square(26, 31, 0), "crate", {}), newContainer(square(28, 33, 0), "crate", {})
npc = Npc.spawn(square(22, 32, 0))
npc.body.inventory:put(newWeapon("BaseballBat", 1))
for _ = 1, 400 do if not one.explored then tick(1) end end
Npc.go(npc, square(21, 32, 0))
tick(1)
assert(one.explored and not two.explored, "called away")
tick(400)
assert(two.explored, "comes back for the rest")
tick(30)
story = files[K.Journal.file]
for _, part in ipairs({ "searched a corpse at 14,24,0", "a weapon no better than mine, 0.60 against 1.20", "I cannot shoot yet",
    "my own idea: go to", "a house I have not been to", "the next room: bedroom", "took Axe from wardrobe", "took in hand Axe",
    "put on Bag_Schoolbag", "food for 15%", "rotten", "raw", "cannot be eaten like this", "not to drink", "bandages enough", "I have a bag", "of no use to me",
    "somebody is close: leaving a corpse for later", "disturbed at a corpse", "one spare weapon is enough", "too heavy for me now", "PROBLEM could not take Halberd",
    "nothing left to search around here", "has: ", "order: look for things false" }) do
    assert(story:find(part, 1, true), "the journal tells about: " .. part)
end

-- a porch is no room; and "sheets" to tear up make bandages
K.npcs, live = {}, {}
newHouse("C", 40, 40, { "porch", "bath" })
player.x, player.y = 44, 38
for x = 40, 44 do for y = 40, 44 do square(x, y, 0).room = nil end end
local linen = newContainer(square(49, 42, 0), "dresser", { newItem("Sheet", "InventoryItem", nil, "sheet"), newFood("Jam", 0.3) })
npc = Npc.spawn(square(38, 38, 0))
npc.body.inventory:put(newWeapon("BaseballBat", 1))
for _ = 1, 600 do if not linen.explored then tick(1) end end
tick(200)
assert(linen.explored and linen:count("Sheet") == 0 and K.Mend.supply(npc.body) >= 5, "tears up a sheet: " .. K.Mend.supply(npc.body))
story = files[K.Journal.file]
assert(not story:find("the next room: porch", 1, true) and story:find("tore up Sheet", 1, true), "never minds the porch")
-- somebody beats at the walls: it keeps an eye on him, does not search on, and says why
Npc.rest(npc)
npc.heading, npc.body.x, npc.body.y = nil, 47.5, 42.5
sieger = newZombie(npc.body.x + 4, npc.body.y)
npc.told, npc.lootAt = nil, nil
tick(5)
assert(npc.state == "on guard" and npc.body.facing == sieger, "on guard: " .. npc.state)
-- right behind the wall: a step away from it, and on guard again
local stood = npc.body.x
sieger.x = stood + 1.2
tick(2)
assert(npc.state == "making room", "makes room: " .. npc.state)
tick(60)
assert(npc.state == "on guard" and npc.body.x < stood - 1, "and watches from there: " .. npc.state)
npc.body.x, sieger.x = stood, stood + 4
-- four of them: out of the window, over the glass if need be, and it does not come back at once
local pane = newWindow(square(math.floor(npc.body.x) + 1, math.floor(npc.body.y), 0))
exit, crowd, climbs, overGlass = pane, 4, 0, 0
local before = npc.body.x
tick(80)
assert(climbs == 1 and overGlass == 1 and npc.body.x > before, "out of the window: " .. climbs .. " " .. npc.state)
exit, sieger, crowd = nil, nil, nil
tick(200)
assert(not npc.fighting and #npc.fears == 1 and npc.entry == nil, "and safe: " .. npc.state)
-- while the game stands still nothing happens to those who walk
Npc.go(npc, square(60, 41, 0))
tick(10)
seen, held = K.Journal.problems, true
gameSpeed = 0
now = now + 60000
fire("OnTick")
gameSpeed, held = 1, nil
tick(3)
assert(K.Journal.problems == seen, "a pause is no walking on the spot")
-- one that was let be and now comes is fought to the end, not again and again
K.npcs, live = {}, {}
npc = Npc.spawn(square(38, 60, 0))
npc.noLoot = true
npc.body.inventory:put(newWeapon("BaseballBat", 1))
tick(3)
npc.ignoreUntil = 1e12
zombie = newZombie(npc.body.x + 1, npc.body.y)
tick(3)
assert(npc.ignoreUntil == nil and npc.fighting, "it counts again")
zombie.x = npc.body.x + 3
tick(3)
assert(npc.fighting, "the fight goes on")
tick(300)
assert(zombie == nil and not npc.fighting, "until it is over")
story = files[K.Journal.file]
for _, part in ipairs({ "somebody wants to get at me", "4 of them around me", "out of the window to", "window: I am through" }) do
    assert(story:find(part, 1, true), "the journal tells about: " .. part)
end

-- on the other side of the wall it has not arrived, however near that is
K.npcs, live = {}, {}
player.x, player.y = 58, 62
square(56, 60, 0).room = { getName = function() return "shed" end }
npc = Npc.spawn(square(55, 60, 0))
npc.body.x = 55.9
blocked = true
Npc.go(npc, square(56, 60, 0))
tick(50)
assert(npc.order.kind == "hold" and npc.body.said == 1, "near the goal, but not in the room")
blocked = false

-- glass without a sash is not pulled at
K.npcs, live = {}, {}
newHouse("D", 60, 80, { "shop" })
player.x, player.y = 58, 80
local glass = newWindow(square(60, 82, 0))
glass.pane, wall, letGos = true, nil, 0
npc = Npc.spawn(square(56, 82, 0))
npc.order = { kind = "go", x = 62, y = 82, z = 0 }
assert(K.Windows.begin(npc), "a window to go through")
npc.entry.near = square(59, 82, 0)
npc.body.x = 59.5
tick(60)
assert(glass.smashed and not glass.open and npc.body.x > 60, "through the glass")
story = files[K.Journal.file]
assert(story:find("only glass, nothing to open", 1, true), "and says so")

-- the floor, a bag of a sheet, the belt, things into the bag
K.npcs, live = {}, {}
newHouse("E", 60, 100, { "bedroom" })
player.x, player.y = 58, 102
local knife = newWeapon("HuntingKnife", 0.5)
knife.hangs = "Knife"
local belt, linen2 = newBelt(), newItem("Sheet", "InventoryItem", nil, "sheet")
local bread, stone = drop(square(61, 101, 0), newFood("Bread", 0.3)), drop(square(61, 102, 0), newThing("Stone", "InventoryItem", {}))
drop(square(63, 103, 0), linen2)
local chest = newContainer(square(64, 101, 0), "wardrobe", { belt, knife })
npc = Npc.spawn(square(62, 102, 0))
local club = newWeapon("BaseballBat", 1)
npc.body.inventory:put(club)
npc.body.hand = club
npc.body.inventory:put(newItem("RippedSheets", nil, 2))
tick(500)
pockets = npc.body.inventory
assert(#square(61, 101, 0).floor == 0 and #square(61, 102, 0).floor == 1, "picks up what it wants, leaves the rest")
assert(npc.body.back and npc.body.back.kind == "Bag_SheetSlingBag" and not pockets:contains(linen2), "knots a bag of a sheet")
assert(npc.body.back:getInventory():count("Bread") == 1 and pockets:count("Bread") == 0, "the bread goes into the bag")
assert(times["RipSheets Tshirt_DefaultTEXTURE_TINT"] == 200 and times["Making Sheet"] == 250, "crafts no faster than a player")
assert(math.abs(times["Loot Bread"] - 120 * 0.2 * 0.5) < 0.01, "picks up as fast as a player")
assert(npc.body.clothing[belt] and npc.body.hung[knife] == "Belt Left Upside" and npc.body.hand == club, "the knife hangs on the belt")
-- the club breaks in a fight
club.isBroken = function() return true end
zombie = newZombie(npc.body.x + 2, npc.body.y)
tick(25)
assert(npc.body.hand == knife and not npc.body.hung[knife], "draws the knife: " .. npc.state)
assert(times["DetachItem HuntingKnife"] == 20, "from the belt, as quick as a player")
tick(300)
assert(zombie == nil, "and fights on")

-- the cellar; and a house with a throng before it is let be
K.npcs, live = {}, {}
newHouse("F", 80, 120, { "parlour", "cellar" })
player.x, player.y = 82, 122
local below = square(87, 122, 0):getRoom():getRoomDef()
below.getZ = function() return -1 end
npc = Npc.spawn(square(82, 122, 0))
throng = function(x) return (x < 80 or x > 85) and 3 or 0 end
tick(5)
assert(npc.order.kind == "hold", "not among them")
throng, npc.lootAt = nil, nil
tick(5)
assert(npc.order.own and npc.order.x == 87, "down into the cellar")
-- needs: the bottle and the bread out of the bag, the tap, the chair, the bed
K.npcs, live = {}, {}
newHouse("G", 60, 200, { "kitchen", "bedroom" })
player.x, player.y = 62, 202
npc = Npc.spawn(square(62, 202, 0))
npc.noLoot = true
local sack = newBag("Bag_Schoolbag")
npc.body.back = sack
local bottle, loaf, apple = newDrink("WaterBottle", 0.8, "water"), newFood("Bread", 0.6), newFood("Apple", 0.15, { getOffAgeMax = 8 })
for _, item in ipairs({ bottle, loaf, apple }) do sack:getInventory():put(item) end
local body = npc.body
tick(80)
assert(npc.need == nil and npc.state == "holding", "wants nothing yet: " .. npc.state)
body.stats.THIRST = 0.18
tick(150)
assert(body.stats.THIRST < 0.12 and math.abs(bottle:getFluidContainer():getAmount() - 0.4) < 0.01, "drinks half of the bottle, no more")
body.stats.HUNGER = 0.4
tick(250)
assert(not sack:getInventory():contains(apple) and not body.inventory:contains(apple), "what spoils is eaten first")
assert(body.stats.HUNGER < 0.15 and math.abs(loaf:getHungChange() + 0.3) < 0.01, "then half of the loaf: " .. loaf:getHungChange())
body.moods.eaten, body.stats.HUNGER, eaten = 3, 0.3, nil
tick(150)
assert(eaten == nil, "nobody eats when full")
body.moods.eaten, body.stats.HUNGER = 0, 0
-- a tap: drinks there and fills the bottle
local foul = newObject(square(61, 201, 0), { hasWater = function() return true end, tainted = true })
local sink = newObject(square(64, 203, 0), { hasWater = function() return true end })
npc.needAt, npc.needFailed = nil, nil
body.stats.THIRST = 0.3
tick(400)
assert(taps == 2 and body.stats.THIRST == 0 and bottle:getFluidContainer():getAmount() == 1, "drinks from the tap and fills the bottle: " .. tostring(taps))
-- a tap that gives nothing is not tried for ever
dry, body.stats.THIRST = true, 0.3
bottle:getFluidContainer():set(0)
tick(600)
assert(files[K.Journal.file]:find("PROBLEM drinking came to nothing", 1, true), "gives a dry tap up")
dry, body.stats.THIRST = nil, 0
square(64, 203, 0).things = nil
-- out of breath: a chair, and up again with its breath back
newObject(square(63, 201, 0), { seat = true })
body.stats.ENDURANCE = 0.4
tick(150)
assert(body.state == "sitonfurniture" and npc.state == "resting", "sits on the chair: " .. npc.state)
body.stats.ENDURANCE = 0.96
tick(30)
assert(body.state == nil and npc.need == nil, "gets up rested")
noSeat, body.stats.ENDURANCE = true, 0.4
npc.needAt = nil
tick(150)
assert(body.state == "sitonground-sitting", "or sits on the ground: " .. tostring(body.state))
-- a zombie: first up, then the fight (the world here asserts that nobody swings sitting)
zombie = newZombie(body.x + 5, body.y)
body.stats.ENDURANCE = 1
tick(300)
assert(zombie == nil and body.state == nil, "gets up and kills it")
-- tired: onto the bed in the other room, as long as a player sleeps
noSeat = nil
newObject(square(67, 202, 0), { bed = true, BedType = "goodBed" })
body.stats.FATIGUE = 0.7
body.moods.pain, npc.needAt = 2, nil
tick(80)
assert(not body.asleep and npc.need == nil, "too much pain to sleep")
body.moods.pain = 0
tick(400)
assert(body.asleep and body.state == "sitonfurniture" and body.x > 67, "asleep on the bed, sitting: " .. npc.state)
assert(math.abs(slept - 7) < 0.01 and math.abs(body.wakes - 19) < 0.01, "for as long as a player: " .. slept)
tick(100)
assert(body.asleep, "sleeps on")
hours = 19.1
tick(60)
assert(not body.asleep and body.state == nil and npc.need == nil, "wakes and gets up: " .. tostring(body.state))
-- no way into the bed: beside it; and a zombie wakes it, farther ones do not
noSeat, body.stats.FATIGUE, hours = true, 0.7, 12
npc.needAt = nil
tick(500)
assert(body.asleep and body.state == "sitonground-sitting", "sleeps beside the bed: " .. npc.state)
zombie = newZombie(body.x + 6, body.y)
tick(60)
assert(body.asleep, "does not notice one six tiles away")
zombie.x = body.x + 2
for _ = 1, 400 do if zombie then tick(1) end end
assert(not body.asleep and zombie == nil and body.stats.PANIC >= 70, "wakes, and fights for its life")
body.stats.PANIC = 0
-- an order wakes it, too
noSeat, body.stats.FATIGUE = nil, 0.7
npc.needAt, npc.needFailed = nil, nil
for _ = 1, 600 do if not body.asleep then tick(1) end end
assert(body.asleep, "asleep again")
Npc.go(npc, square(61, 202, 0))
for _ = 1, 300 do if npc.order.kind == "go" then tick(1) end end
assert(not body.asleep and math.abs(body.x - 61.5) < 1, "gets up and goes")
-- outside at bedtime: into the house; told to stay, it sleeps where it stands
K.npcs, live = {}, {}
npc = Npc.spawn(square(50, 202, 0))
npc.noLoot, npc.body.stats.FATIGUE = true, 0.7
for _ = 1, 900 do if not npc.body.asleep then tick(1) end end
assert(npc.body.asleep and npc.body.x > 60, "goes to sleep in the house: " .. npc.body.x)
K.npcs, live = {}, {}
npc = Npc.spawn(square(50, 202, 0))
Npc.hold(npc)
npc.body.stats.FATIGUE = 0.7
tick(200)
assert(npc.body.asleep and math.abs(npc.body.x - 50.5) < 0.1, "sleeps where it was told to stay")
story = files[K.Journal.file]
for _, part in ipairs({ "drinking: thirst 0.18, 50% of my WaterBottle", "drank 50% of WaterBottle", "ate 100% of Apple", "ate 50% of Bread",
    "drank from the tap", "filled WaterBottle", "thirst 0 -> 1 of 4", "hungry, and nothing I can eat", "resting: breath 0.40, there is a seat",
    "I have my breath back", "the ground will do", "too much pain to sleep", "asleep on goodBed, body sitonfurniture, for 7.0 h", "I cannot sit down on the bed, sleeping beside it", "slept enough", "a zombie is very close",
    "an order", "not out here: into that house", "feels: thirst" }) do
    assert(story:find(part, 1, true), "the journal tells about: " .. part)
end

-- a house alarm: out of there, running, and not back for hours; told to stay it stays; a sleeper wakes
K.npcs, live = {}, {}
newHouse("H", 60, 300, { "kitchen", "bedroom" })
player.x, player.y = 56, 302
newContainer(square(61, 303, 0), "crate", {})
newContainer(square(63, 303, 0), "crate", {})
npc = Npc.spawn(square(62, 302, 0))
tick(10)
assert(npc.loot, "looks for things: " .. npc.state)
ringing = "62,302"
tick(12)
assert(npc.order.hurry and npc.order.own and npc.state == "leaving the alarm" and npc.body.running, "leaves at once: " .. npc.state)
npc.body.stats.THIRST = 0.3
for _ = 1, 600 do if npc.order.hurry then tick(1) end end
local dx, dy = npc.body.x - 62.5, npc.body.y - 302.5
local away = math.sqrt(dx * dx + dy * dy)
assert(away > 14 and not npc.body.running and npc.order.kind == "hold" and not npc.need, "far enough, and stands: " .. away)
ringing = nil
tick(400)
assert(not npc.rings and square(npc.order.x or 0, npc.order.y or 0, 0).room == nil and not square(math.floor(npc.body.x), math.floor(npc.body.y), 0).room, "does not go back in")
hours = hours + 7
npc.lootAt = nil
for _ = 1, 600 do if not npc.body:getCurrentSquare().room then tick(1) end end
assert(npc.body:getCurrentSquare().room, "but does so hours later: " .. npc.state)
K.npcs, live = {}, {}
npc = Npc.spawn(square(62, 302, 0))
Npc.hold(npc)
ringing = "62,302"
tick(60)
assert(npc.order.strict and math.abs(npc.body.x - 62.5) < 0.1, "stays when told to")
ringing = "200,302"
tick(20)
assert(not npc.rings, "one far off is no concern")
ringing, npc.body.stats.FATIGUE = nil, 0.7
npc.needAt = nil
for _ = 1, 600 do if not npc.body.asleep then tick(1) end end
assert(npc.body.asleep, "asleep: " .. npc.state)
ringing = "62,302"
tick(60)
assert(not npc.body.asleep, "wakes when it rings")
ringing = nil
-- thirsty with one after it, not close: drinks all the same
K.npcs, live = {}, {}
npc = Npc.spawn(square(50, 302, 0))
npc.noLoot = true
npc.body.inventory:put(newDrink("WaterBottle", 0.8, "water"))
npc.body.stats.THIRST = 0.3
zombie = newZombie(npc.body.x + 10, npc.body.y)
zombie.after, zombie.speed = npc.body, 0
tick(100)
assert(npc.body.stats.THIRST < 0.12, "a mouthful is quick: " .. npc.state)
zombie = nil
story = files[K.Journal.file]
for _, part in ipairs({ "a house alarm rings at 62,302", "my own idea: go to", "away from the alarm", "the alarm is silent", "I have an order", "waking up: a house alarm rings",
    "sprinting, one is right behind me", "then the body" }) do
    assert(story:find(part, 1, true), "the journal tells about: " .. part)
end

-- two that are still after it are no reason to run on: it lets them come
K.npcs, live = {}, {}
npc = Npc.spawn(square(38, 160, 0))
npc.noLoot = true
npc.body.inventory:put(newWeapon("BaseballBat", 1))
player.x, player.y = 38, 158
tick(3)
crowd, zombie = 5, newZombie(npc.body.x - 5, npc.body.y)
zombie.after, zombie.speed = npc.body, 0.03
tick(10)
assert(npc.state == "fleeing", "runs from five: " .. npc.state)
-- with weak arms two are still a reason
crowd, force = 2, 0.2
for _ = 1, 300 do if math.abs(npc.body.x - zombie.x) < 10 then tick(1) end end
tick(40)
assert(npc.state == "fleeing", "runs on from two with weak arms: " .. npc.state)
force = nil
crowd = 1
for _ = 1, 300 do if npc.state == "fleeing" then tick(1) end end
assert(math.abs(npc.body.x - zombie.x) < 18, "does not run on from one: " .. npc.body.x - zombie.x)
tick(600)
assert(zombie == nil, "but turns and kills it")
story = files[K.Journal.file]
for _, part in ipairs({ "picked up Bread from the floor", "made myself a bag of Sheet", "put on Belt2", "hung HuntingKnife on: Belt Left",
    "into the bag: Bread", "a spare one, ", "my weapon is gone, drawing HuntingKnife", "in the cellar", "but where zombies stand about",
    "let them come, one by one", "with the foot: nobody else is close", "with the foot: my arms are weak", "my foot does not get to it", "stepped closer", "making room", "time goes at its normal pace" }) do
    assert(story:find(part, 1, true), "the journal tells about: " .. part)
end

-- one beats at the window: up to it and through the glass, before it is in
K.npcs, live = {}, {}
newHouse("P", 60, 400, { "kitchen", "bedroom" })
player.x, player.y = 62, 402
npc = Npc.spawn(square(62, 402, 0))
npc.noLoot = true
npc.body.inventory:put(newWeapon("BaseballBat", 1))
local shield = newWindow(square(60, 402, 0))
tick(3)
zombie = newZombie(59.6, 402.5)
zombie.after, zombie.speed, zombie.sill, hows, attacks = npc.body, 0, square(60, 402, 0), {}, 0
tick(100)
assert(zombie == nil and shield.smashed and hows.weapon >= 3, "hits it through the glass: " .. npc.state .. " " .. attacks)
assert(npc.body.x > 60 and not npc.body.step and not npc.fighting, "and stays inside: " .. npc.body.x)
-- with three about the glass is left whole, but a broken one keeps nobody out
shield.smashed, crowd, attacks = nil, 3, 0
zombie = newZombie(59.6, 402.5)
zombie.after, zombie.speed, zombie.sill = npc.body, 0, square(60, 402, 0)
tick(100)
assert(attacks == 0 and not shield.smashed and npc.state == "on guard", "leaves the glass whole: " .. npc.state)
shield.smashed = true
tick(100)
assert(attacks >= 3 and zombie == nil, "hits through the hole: " .. attacks)
crowd, shield.smashed = nil, nil
-- told to stay, it does not go to the window; one that climbs in is awaited
npc.body.x, npc.body.y, attacks = 63.5, 402.5, 0
Npc.hold(npc)
zombie = newZombie(59.6, 402.5)
zombie.after, zombie.speed, zombie.sill = npc.body, 0, square(60, 402, 0)
tick(60)
assert(attacks == 0 and math.abs(npc.body.x - 63.5) < 0.1, "stays when told to")
npc.order, zombie.state = { kind = "hold" }, "climbwindow"
tick(20)
assert(npc.state == "ready" and npc.body.aim and math.abs(npc.body.x - 63.5) < 0.1, "lets it climb in: " .. npc.state)
zombie = nil
tick(20)
-- it cannot get to the window: not for ever
blocked, attacks = true, 0
zombie = newZombie(59.6, 402.5)
zombie.after, zombie.speed, zombie.sill = npc.body, 0, square(60, 402, 0)
tick(130)
assert(attacks == 0 and npc.ignoreUntil and not npc.fighting, "gives that up: " .. npc.state)
blocked, zombie, npc.ignoreUntil = false, nil, nil
tick(20)

-- one that is after it and does not come: goes to meet it; not two too many, and not the long way round
npc.body.x, stalks = 63.5, true
zombie = newZombie(npc.body.x + 11, npc.body.y)
zombie.after, zombie.speed = npc.body, 0
tick(40)
assert(npc.state == "on guard" and math.abs(npc.body.x - 63.5) < 0.1, "waits first: " .. npc.state)
tick(400)
assert(zombie == nil and npc.body.x > 70, "then goes and kills it: " .. npc.body.x)
zombie = newZombie(npc.body.x + 11, npc.body.y)
zombie.after, zombie.speed, crowd, home = npc.body, 0, 3, npc.body.x
tick(200)
assert(math.abs(npc.body.x - home) < 0.1 and npc.state == "on guard", "not up to three: " .. npc.state)
crowd, detour = nil, 100
tick(200)
assert(math.abs(npc.body.x - home) < 3 and npc.meetAt and npc.state == "on guard", "nor so far round: " .. npc.state)
detour, npc.meetAt = nil, nil
zombie.speed = 0.02
tick(40)
assert(math.abs(npc.body.x - home) < 3 and not (npc.meeting and npc.meeting.going), "lets one come that does")
tick(600)
assert(zombie == nil, "and kills it")
-- one behind a wall, and the way to it leads away from it first: the way there and the next cupboard do not take turns (seen in game, 0.0.19)
npc.noLoot, npc.lootAt, npc.meeting = nil, nil, nil
local row = {}
for x = 61, 69, 2 do table.insert(row, newContainer(square(x, 404, 0), "crate", { newWeapon("Sledge", 30) })) end
zombie = newZombie(npc.body.x + 4.8, npc.body.y)
zombie.after, zombie.speed, zombie.hidden = npc.body, 0, true
local turns, was = 0, npc.state
for _ = 1, 120 do
    tick(1)
    if npc.state ~= was and npc.state == "going to meet it" then turns = turns + 1 end
    was = npc.state
    zombie.x = npc.body.x + (was == "going to meet it" and 5.3 or 4.8)
end
assert(turns == 1 and npc.state == "going to meet it", "sees it through: " .. turns .. " " .. npc.state)
zombie = nil
npc.noLoot = true
stalks = nil

-- nothing left to look for: a stock, then a look out of the windows and a rest in between
K.npcs, live = {}, {}
K.Loot.STOCK, K.Leisure.think = STOCK, leisure
newHouse("Q", 60, 500, { "kitchen", "bedroom" })
player.x, player.y = 62, 502
local pantry = newContainer(square(62, 500, 0), "counter", { newFood("Ham", 0.9), newFood("Cheese", 0.9), newFood("Cake", 0.9), newFood("Pie", 0.9), newFood("Rice", 0.9) })
local seen1, seen2 = newWindow(square(60, 502, 0)), newWindow(square(69, 502, 0))
square(60, 502, 0).window, square(59, 502, 0).window = nil, seen1
square(69, 502, 0).window, square(70, 502, 0).window = nil, seen2
npc = Npc.spawn(square(62, 502, 0))
npc.body.inventory:put(newWeapon("BaseballBat", 1))
npc.body.back = newBag("Bag_Schoolbag")
npc.body.inventory:put(newDrink("WaterBottle", 1, "water"))
for _ = 1, 5 do npc.body.inventory:put(newItem("RippedSheets", nil, 2)) end
npc.body.stats.THIRST = 0
newContainer(square(64, 504, 0), "crate", { newItem("RippedSheets", nil, 2), newFood("Soup", 0.9) })
for _ = 1, 600 do if pantry:getItems():size() ~= 1 then tick(1) end end
assert(K.Loot.stock(npc.body).food >= 3 and pantry:getItems():size() == 1, "but not for more: " .. K.Loot.stock(npc.body).food)
local function until_(state, most)
    for _ = 1, most do if npc.state ~= state then tick(1) end end
    assert(npc.state == state, "wanted " .. state .. ", but: " .. npc.state)
end
until_("keeping a lookout", 900)
assert(K.Mend.supply(npc.body) == 6, "goes on for a stock of bandages, too: " .. K.Mend.supply(npc.body))
npc.body.inventory:put(newItem("Stone", "InventoryItem"))
npc.body.load = 10
assert(K.Loot.describe(npc):find("wants: nothing", 1, true), "wants no more when it is laden: " .. K.Loot.describe(npc))
npc.body.load = nil
assert(npc.body.looks == "70,502" and npc.body.x > 69, "at the nearest window: " .. npc.body.looks)
until_("resting", 700)
until_("keeping a lookout", 1500)
assert(npc.body.looks == "59,502", "then the other one: " .. npc.body.looks)
-- a zombie ends it, a drawn curtain hides nothing worth seeing
zombie = newZombie(npc.body.x + 4, npc.body.y)
tick(5)
assert(npc.fighting, "a zombie comes first: " .. npc.state)
tick(200)
assert(zombie == nil, "and is killed")
seen1.curtain, seen2.curtain = { IsOpen = function() return false end }, { IsOpen = function() return false end }
npc.lookedOut = {}
until_("resting", 900)
-- out in the open: into the house; none: looks around
Npc.go(npc, square(50, 502, 0))
until_("walking", 600)
for _ = 1, 900 do if npc.body.x > 51 or npc.order.kind == "go" then tick(1) end end
for _ = 1, 900 do if not npc.body:getCurrentSquare().room then tick(1) end end
assert(npc.body:getCurrentSquare().room, "does not stand about outside: " .. npc.state)
K.npcs, live = {}, {}
player.x, player.y = 300, 500
npc = Npc.spawn(square(300, 500, 0))
npc.body.inventory:put(newWeapon("BaseballBat", 1))
tick(20)
assert(npc.state == "looking around" and npc.body.looks, "looks around: " .. npc.state)
-- with looking for things switched off it passes the time all the same (seen in game, 0.0.19: 95 s on one spot)
K.npcs, live = {}, {}
player.x, player.y = 62, 502
npc = Npc.spawn(square(62, 502, 0))
npc.body.inventory:put(newWeapon("BaseballBat", 1))
npc.noLoot = true
seen1.curtain, seen2.curtain = nil, nil
until_("keeping a lookout", 300)
-- on the run it does not turn back and forth between two places, and says so when it gets nowhere
local realRetreat, flip, asked = KinNative.retreat, false, {}
KinNative.retreat = function()
    flip = not flip
    return square(flip and 66 or 63, 503, 0)
end
crowd = 5
zombie = newZombie(npc.body.x + 3, npc.body.y)
zombie.after, zombie.speed = npc.body, 0
tick(60)
assert(npc.state == "fleeing" or npc.state == "breaking free", "runs: " .. npc.state)
KinNative.retreat, crowd, zombie = realRetreat, nil, nil
tick(400)
-- more is loaded on a large screen
loadedTiles = 152
tick(40)
assert(Npc.FAR_TILES == 68 and K.Combat.LEASH == 56 and K.Loot.LEASH == 48, "a longer leash: " .. K.Loot.LEASH)
loadedTiles = 104
tick(40)
assert(Npc.FAR_TILES == 45 and K.Combat.LEASH == 33 and K.Loot.LEASH == 28, "and a shorter one: " .. K.Combat.LEASH)
story = files[K.Journal.file]
for _, part in ipairs({ "one is at the window, ", "through the glass before it is in", "through the open window before it is in", "the glass shall hold them",
    "I do not get at the one behind the window", "it climbs in, let it come", "it does not come: going to meet it", "I would go to meet it, but: 3 of them",
    "tiles to it, not worth it", "not back to ", "running to ", "for a stock of ", "nothing to do for now", "into that house", "the game has loaded 152 tiles across" }) do
    assert(story:find(part, 1, true), "the journal tells about: " .. part)
end

npc.body.dead = true
tick(5)
live[npc.body] = nil
tick(5)
assert(#K.npcs == 0, "a dead body is let go")

-- out of the world when the player is far, and back again: the same one with all it has and knows
player.x, player.y = 12, 12
K.Save.stored = {}
local function tell(from)
    local all = files[K.Journal.file]
    return all:sub(from or 1)
end
local far = Npc.spawn(square(12, 12, 0))
Npc.toggleFight(far)
far.noLoot = true
far.known = { searched = { ["12,12,0 crate 1"] = true }, rooms = { r = true }, houses = {}, been = { h = true } }
far.shuns = { { x = 1, y = 2, till = hours + 5 } }
local axe = newWeapon("Axe", 2, { getAttachedToModel = "Big Weapon On Back" })
far.body.inventory:put(axe)
far.body:setAttachedItem("Big Weapon On Back", axe)
far.body.stats.HUNGER = 0.2
local things = far.body.inventory:getItems():size()
player.x = 200
tick(5)
assert(#K.npcs == 0 and not live[far.body] and #K.Save.stored == 1, "taken out when the player is far")
player.x = 12 + Npc.FAR_TILES - 2
tick(50)
assert(#K.npcs == 0, "does not come and go at the edge")
player.x = 20
unloaded = function() return true end
tick(50)
assert(#K.npcs == 0 and #K.Save.stored == 1, "waits for the ground under its feet")
unloaded = nil
tick(50)
npc = K.npcs[1]
assert(#K.npcs == 1 and #K.Save.stored == 0 and npc.body ~= far.body and live[npc.body], "back with the player")
assert(npc.name == far.name and npc.noLoot and not npc.fight and npc.known.rooms.r and npc.known.searched["12,12,0 crate 1"]
    and npc.shuns[1].x == 1 and npc.body.stats.HUNGER >= 0.2 and npc.body.inventory:getItems():size() == things, "the same one")
assert(npc.body.hung[axe] == "Big Weapon On Back", "the axe hangs on its back again")
assert(math.abs(npc.body.x - 12.5) < 1, "where it was")

-- the game is saved, closed and loaded: OnSave, then a new world
local function reload()
    tick(25)        -- the journal gets to the file
    fire("OnSave")
    live, current = {}, {}
    fire("OnGameStart")
end
Npc.go(npc, square(30, 12, 0))
tick(20)
local from = npc.body.x
assert(from > 13 and from < 29, "on its way")
reload()
assert(#K.npcs == 0 and #K.Save.stored == 1, "in the save")
tick(3)
npc = K.npcs[1]
assert(#K.npcs == 1 and math.abs(npc.body.x - disk[1].x) < 0.7 and disk[1].x > from and npc.order.kind == "go" and npc.order.x == 30, "goes on with the order")
tick(200)
assert(math.abs(npc.body.x - 30.5) < 1 and #K.npcs == 1, "and gets there, once")
Npc.hold(npc)
reload()
tick(3)
assert(K.npcs[1].order.strict and K.npcs[1].order.kind == "hold", "holds where it was told to")
-- a second save right after the first changes nothing
fire("OnSave") fire("OnSave")
assert(#disk == 1, "saved once")

-- the containers of the game are new objects after loading: what was searched stays searched
K.npcs, live, K.Save.stored = {}, {}, {}
player.x, player.y = 400, 400
npc = spawnFree(square(400, 400, 0))
local shelf = square(402, 400, 0)
newContainer(shelf, "crate", { newItem("Rock") })
drop(square(401, 402, 0), newItem("Rock"))
newContainer(square(400, 403, 0), "none", { newItem("Rock") }, true)
tick(600)
local function searches(text)
    local c = 0
    for _ in text:gmatch("searched [%w ]+ at") do c = c + 1 end
    return c
end
assert(searches(tell(#tell() - 6000)) >= 2, "searched the crate and the corpse")
shelf.things = nil
newContainer(shelf, "crate", { newItem("Rock") })
square(400, 403, 0).corpses = nil
newContainer(square(400, 403, 0), "none", { newItem("Rock") }, true)
reload()
tick(600)
npc = K.npcs[1]
assert(npc and searches(files[K.Journal.file]) == 0, "does not search them again")

-- a crash: no OnSave. What was so ten seconds ago is in the file
npc.noLoot = true
npc.body.stats.THIRST = 0.11
tick(K.Save.EVERY_MS / 50 + 5)
assert(#disk == 1 and disk[1].body.stats.THIRST >= 0.11, "saved every ten seconds, as the player is")

-- its square is taken: next to it
K.Save.stored = {}
fire("OnSave")
local spot = square(math.floor(npc.body.x), math.floor(npc.body.y), 0)
live = {}
fire("OnGameStart")
spot.taken = true
tick(3)
spot.taken = nil
assert(#K.npcs == 1 and K.npcs[1].body:getCurrentSquare() ~= spot, "not into the furniture")

-- one cannot be brought back: the other comes, and this one stays in the file and is tried again next time
local good = K.npcs[1]
local bad = Npc.spawn(square(398, 398, 0))
bad.name = "Bad One"
bad.body.stats.HUNGER = 0.123
ruined = function(p) return p.stats.HUNGER >= 0.123 and p.stats.HUNGER < 0.13 end
reload()
tick(100)
assert(#K.npcs == 1 and K.npcs[1].name == good.name and #K.Save.stored == 1, "the good one is there")
tick(25)
assert(tell():find("PROBLEM cannot come back, stays in the file: unpack failed", 1, true), "and says so")
fire("OnSave")
assert(#disk == 2, "the bad one is not thrown away")
ruined = nil
reload()
tick(100)
assert(#K.npcs == 2 and #K.Save.stored == 0, "tried again after loading")

-- the body cannot be packed now: as it was the last time. The disk is full: said once
unpackable = true
fire("OnSave")
assert(#disk == 2, "the last good record is kept")
unpackable = nil
full = true
for _ = 1, 5 do fire("OnSave") end
full = nil
tick(25)
local _, told = tell():gsub("PROBLEM NPCs are not saved: the disk is full", "")
assert(told == 1, "said once: " .. told)

-- the world around one unloads before it is taken out: it is not lost
local gone = K.npcs[1]
local goneX = math.floor(gone.body.x)
unloaded = function(x) return x == goneX end
live[gone.body] = nil
tick(2)
assert(#K.npcs == 1 and #K.Save.stored == 1 and K.Save.stored[1].name == gone.name, "kept when its chunk is gone")
unloaded = nil
tick(50)
assert(#K.npcs == 2 and not tell():find("the body is gone although", 1, true), "and back at once, the ground is there")

-- a body the game does not take into its world (seen in game, 0.0.21): said aloud, three tries, and it is not lost
offWorld = true
reload()
tick(400)
assert(#K.npcs == 0 and #K.Save.stored == 2 and K.Save.stored[1].broken and K.Save.stored[2].broken, "gives up for now")
local _, cries = tell():gsub("PROBLEM the body is gone although its place is loaded", "")
assert(cries == 6 and K.Journal.problems >= 6, "says so each time: " .. cries)
offWorld = nil
reload()
tick(100)
assert(#K.npcs == 2 and #K.Save.stored == 0 and not K.npcs[1].losses, "and both are back after loading again")
gone = K.npcs[1]

-- too many errors: out of the world, into the save, and no second try before loading
local think = K.Needs.guard
K.Needs.guard = function(n, ...) if n == gone then error("on purpose") end return think(n, ...) end
gone = K.npcs[1]
tick(100)
K.Needs.guard = think
assert(#K.npcs == 1 and #K.Save.stored == 1 and K.Save.stored[1].broken, "waits for the next loading")
reload()
tick(100)
assert(#K.npcs == 2, "and gets its chance")

-- the dead are the game's business, the removed stay removed
K.npcs[1].body.dead = true
Npc.remove(K.npcs[2], "by the player")
fire("OnSave")
assert(#disk == 0, "nobody left to save")
live, K.npcs = {}, {}
reload()
tick(50)
assert(#K.npcs == 0 and #K.Save.stored == 0, "nobody comes back")
local before = stores
tick(500)
fire("OnSave")
assert(stores == before, "no file is written where there are no NPCs")

-- a changed body is noticed; a damaged file is told
npc = Npc.spawn(square(400, 400, 0))
fire("OnSave")
disk[1].outline = "something else"
damaged = "damaged: wrong checksum"
live = {}
fire("OnGameStart")
tick(25)
damaged = nil
assert(tell():find("PROBLEM not the same as before: something else", 1, true), "tells the difference")
assert(tell():find("PROBLEM with the saved NPCs: damaged: wrong checksum", 1, true), "tells of the damage")
for _, part in ipairs({ "in the save: at 400,400,0", "is back at 400.5,400.5,0 after 0.0 h: " }) do
    assert(tell():find(part, 1, true), "the journal tells about: " .. part)
end
K.togglePanel()
K.panel:prerender()
K.panel:render()

-- a lonely house: the next one is 44 tiles away, too far on a small screen, not on a large one (seen in game, 0.0.22)
K.npcs, live, K.Save.stored = {}, {}, {}
newHouse("R", 744, 700, { "kitchen" })
player.x, player.y = 700, 702
npc = spawnFree(square(700, 702, 0))
tick(400)
assert(npc.order.kind == "hold", "too far on a small screen")
tick(25)
assert(tell():find("(no other house within 40 tiles of me and 28 of the player)", 1, true), "says why it stays")
loadedTiles = 152
local went
for _ = 1, 1200 do
    tick(1)
    went = went or npc.order.kind == "go" and npc.order.x >= 744
end
assert(went, "goes there when so much is loaded: " .. npc.state)
loadedTiles = 104

-- the last save deleted, a new game: the game would write an empty mod list into it (seen in game, 0.0.23)
modLists.currentGame = {}
fire("OnGameStart")
tick(25)
assert(tell():find("PROBLEM this save does not list our mod", 1, true), "warns of a save that will lose us")
fire("OnMainMenuEnter")
assert(#modLists.currentGame == 2, "the new save gets the mods in use")
fire("OnGameStart")
tick(25)
assert(tell():find("the game's mod list for a new save was without us, filled in the menu", 1, true), "tells of it")
assert(not tell():find("PROBLEM this save", 1, true), "nothing to warn of any more")
modLists.currentGame = { "Another", "KinOfTheWastes" }
fire("OnMainMenuEnter")
assert(modLists.currentGame[1] == "Another", "a list with us in it is left alone")
-- hurt and weak: no journey to a strange house, first a roof, then rest (died of it in game, 0.0.24)
K.npcs, live, K.Save.stored, zombie, health = {}, {}, {}, nil, 100
newHouse("F", 1012, 1000, { "parlour" })
newHouse("G", 1030, 1000, { "parlour" })
player.x, player.y = 1015, 1002
npc = spawnFree(square(1005, 1002, 0))
health = 36
local farthest = 0
for _ = 1, 1500 do
    tick(1)
    farthest = math.max(farthest, npc.body.x)
end
local lines = tell()
assert(lines:find("in no state to go far or to search out here: health 36", 1, true), "says how it is")
assert(lines:find("in no state to stay out here, health 36: into that house", 1, true), "goes under a roof")
assert(lines:find("the next house has to wait: health 36", 1, true), "says why it stays")
assert(npc.body:getCurrentSquare():getRoom() and farthest < 1020, "and stays there: " .. farthest)
assert(K.Loot.describe(npc):find("in no state to go far (health 36)", 1, true), "the window shows it")
health = 75
tick(400)
assert(npc.frail and farthest < 1020, "a little better is not well")
-- thirst does not wait
npc.body.stats.THIRST = 0.6
npc.lootAt = nil
for _ = 1, 1800 do tick(1) farthest = math.max(farthest, npc.body.x) end
assert(tell():find("in no state to go, health 75, but I have to: thirst", 1, true), "says that it must")
assert(farthest >= 1030, "goes after all: " .. farthest)
npc.body.stats.THIRST = 0
health = 100
Npc.rest(npc)
tick(100)
assert(not npc.frail and tell():find("well enough again", 1, true), "well again")

-- on the way it sees who stands there: back, and not there again (walked up to seven of them in game, 0.0.24)
K.npcs, live = {}, {}
newHouse("H", 1130, 1100, { "parlour" })
player.x, player.y = 1115, 1102
npc = spawnFree(square(1105, 1102, 0))
tick(3)
for _ = 1, 200 do if npc.heading then break end tick(1) end
assert(npc.heading and npc.order.own, "sets out: " .. npc.state)
tick(60)
throng = function(x) return x > 1118 and 5 or 0 end
farthest = 0
for _ = 1, 600 do tick(1) farthest = math.max(farthest, npc.body.x) end
throng = nil
lines = tell()
assert(lines:find("5 of them stand about on my way", 1, true), "sees them on the way")
assert(lines:find("back to where I came from", 1, true), "turns back")
assert(farthest < 1122 and npc.body.x < 1110, "keeps away: " .. farthest)
assert(K.Loot.feared(npc, square(1132, 1102, 0)), "the house is shunned for a while")

-- a flight on a journey: where it was going is shunned too, the house next to it as well
K.npcs, live = {}, {}
npc = spawnFree(square(1105, 1102, 0))
for _ = 1, 200 do if npc.heading then break end tick(1) end
assert(npc.heading, "sets out")
K.Loot.fear(npc, npc.lootNow)
assert(#npc.fears == 2 and K.Loot.feared(npc, square(1136, 1101, 0)), "not to the neighbours either")

-- one lies behind the fence, knocked down: keep an eye on it, no cupboards meanwhile
K.npcs, live = {}, {}
newContainer(square(1203, 1200, 0), "crate", { newDrink("Water", 1, "water") })
player.x, player.y = 1200, 1200
npc = spawnFree(square(1200, 1200, 0))
downed = newZombie(1198.5, 1200.5)
tick(100)
assert(npc.state == "on guard" and npc.body.facing == downed and not npc.loot, "watches it: " .. npc.state)
assert(tell():find("one lies there and will get up", 1, true), "says so")
downed = nil
tick(100)
assert(npc.state ~= "on guard", "then goes on: " .. npc.state)
-- sprinters: two are fought, three are run from; the same three of the ordinary kind are not
K.npcs, live, zombie = {}, {}, nil
local function told() K.Journal.flush() return tell() end
local function chased(count, sprints, more, away)
    K.npcs, live, zombie = {}, {}, nil
    player.x, player.y = 1300, 1300
    npc = spawnFree(square(1300, 1300, 0))
    for k, v in pairs(more or {}) do npc.body.stats[k] = v end
    tick(2)
    zombie = newZombie(1300 + (away or 5), 1300.5)
    zombie.after, zombie.speed, zombie.sprints, zombie.tough, crowd = npc.body, 0.02, sprints, true, count
    tick(4)
end
chased(3, false)
assert(npc.state ~= "fleeing", "three ordinary ones are met: " .. npc.state)
chased(2, true)
assert(npc.state == "ready", "two sprinters are met, the weapon up in time: " .. npc.state)
chased(1, true, nil, 6)
assert(npc.state == "ready", "one that runs is awaited from farther away: " .. npc.state)
chased(1, false, nil, 6)
assert(npc.state ~= "ready", "one that walks is not: " .. npc.state)
chased(3, true)
assert(npc.state == "fleeing" and told():find("3 of them around me, 3 of them fast", 1, true), "three are run from: " .. npc.state)
-- hurt it would run from one, but not when that is no use
health = 40
chased(1, true)
assert(npc.state == "fleeing", "runs when hurt: " .. npc.state)
npc.body.stats.ENDURANCE = 0.2
tick(4)
assert(npc.state ~= "fleeing" and told():find("no use in running from a sprinter, 0.20 breath left", 1, true), "out of breath it turns: " .. npc.state)
npc.body.stats.ENDURANCE = 0.4
tick(4)
assert(npc.state ~= "fleeing", "and does not begin again at once: " .. npc.state)
npc.body.stats.ENDURANCE = 0.6
tick(4)
assert(npc.state == "fleeing", "with breath again it runs: " .. npc.state)
-- ... but with the sprinter still some way off it uses the lead
chased(1, true, { ENDURANCE = 0.2 }, 10)
assert(npc.state == "fleeing", "runs while there is a lead: " .. npc.state)
limp = 0.56
chased(1, true)
assert(npc.state ~= "fleeing" and told():find("I run at 56% of my best", 1, true), "limping it stands: " .. npc.state)
chased(1, false)
assert(npc.state == "fleeing", "but an ordinary one it outruns: " .. npc.state)
limp = nil
chased(4, true, { ENDURANCE = 0.2 })
assert(npc.state == "fleeing", "from four it runs all the same: " .. npc.state)
health, crowd, zombie = 100, nil, nil
-- where most of them sprint two are a crowd already
assert(K.Loot.crowd() == 3, "three elsewhere")
share = 0.6
assert(K.Loot.crowd() == 2, "two where most sprint")
share = 1
fire("OnGameStart")
tick(25)
assert(told():find("100% of the zombies here are sprinters", 1, true), "knows its world")
share = nil
K.spawnZombie(square(5, 5, 0))
assert(not sprintersMade, "an ordinary one")
K.spawnZombie(square(5, 5, 0), true)
assert(sprintersMade == 1 and told():find("a sprinter was put at 5,5", 1, true), "a sprinter from the window")
-- inside already: no pane is broken for a room it has been through (three of them in game, 0.0.26)
K.npcs, live, zombie, health = {}, {}, nil, 100
newHouse("R", 1100, 1100, { "shop", "parlour", "mechanic" })
player.x, player.y = 1107, 1102
local pane, pane2 = newWindow(square(1105, 1101, 0)), newWindow(square(1105, 1103, 0))
npc = Npc.spawn(square(1107, 1102, 0))
npc.order = { kind = "go", x = 1112, y = 1102, z = 0 }
npc.known = { rooms = { Rshop = true }, searched = {}, houses = {}, been = {} }
assert(not K.Windows.begin(npc), "the shop is known, it does not lead there")
npc.known.rooms = {}
assert(K.Windows.begin(npc) and npc.entry.far:getRoom():getName() == "shop", "a room not seen yet may")
npc.entry = nil
assert(not K.Windows.begin(npc), "but not a second pane into the same one")
npc.body.x, npc.order, npc.entry, npc.gotInto = 1090, { kind = "hold" }, nil, nil
-- a house it did not get into is not tried again and again; hurt it looks for another one soon
K.npcs, live = {}, {}
newHouse("S", 1212, 1000, { "parlour" })
player.x, player.y = 1215, 1002
npc = spawnFree(square(1205, 1002, 0))
health, npc.denGoal = 36, "S"
told()
tick(300)
assert(npc.noWayIn and npc.noWayIn.S and not told():find("into that house", 1, true), "not that one again")
npc.noWayIn.S = 0
tick(420)
assert(told():find("in no state to stay out here, health 36: into that house", 1, true), "but later it is worth a try")
health = 100
-- who they were, and what the year has made of them
do
    local P, A, dice = K.Past, K.Age, ZombRand
    local seed = 7
    local function rolls(a, b)
        seed = (seed * 1103 + 12345) % 65536
        local low, high = b and a or 0, b or a
        return high > low and low + seed % (high - low) or low
    end
    local weapons = {}
    for _, trade in ipairs(P.TRADES) do
        for _, w in ipairs(trade.weapons) do weapons[w[1]] = w[2] end
        for _, name in ipairs(trade.spare) do weapons[name] = weapons[name] or "none" end
    end
    local function make(trade, year, warm, age, female, skin)
        degrees = warm
        local n = { body = newBody(5, 5), name = "Somebody" }
        n.body.female, n.body.looks.skin = female, skin
        local inventory = n.body:getInventory()
        local function add(box)
            return function(_, full)
                local kind = full:gsub("^Base%.", "")
                assert(kind ~= full or full == K.Mend.RAG, "without the module: " .. full)
                local item
                if weapons[kind] then
                    item = newWeapon(kind, 1, { getConditionMax = 20 })
                    item.skill = weapons[kind]
                    item.setCondition = function(_, v) item.getCondition = function() return v end end
                elseif kind:find("^Bag_") then
                    item = newBag(kind)
                    local inside = item:getInventory()
                    inside.AddItem = add(inside)
                elseif kind == "WaterBottle" or kind:find("^Canteen") then
                    item = newDrink(kind, 0.2, "water")
                    local fluid = item:getFluidContainer()
                    fluid.Empty = function() fluid:set(0) end
                    fluid.addFluid = function(_, what, much) assert(what == "Water") fluid:set(much) end
                elseif KINDS[kind] or kind:find("^%u%l+_") or kind:find("^Shoulder") or kind:find("^%a+_") or kind == "Dungarees" or kind == "LongJohns" or kind:find("^Ice") or kind == "Trousers" or kind == "Boilersuit" or kind == "HolsterSimple" then
                    local place = (kind:find("^Trousers") or kind:find("^Shorts") or kind == "Dungarees") and "pants" or kind:find("^Jacket") and "jacket"
                        or kind:find("Mask") and "mask" or kind:find("^Hat_") and "hat" or kind
                    item = newThing(kind, "Clothing", { getBodyLocation = place, getCanHaveHoles = true, getConditionMax = 24 })
                    item.left = 24
                    item.getCondition = function() return item.left end
                    item.getCondLossPerHole = function() return kind:find("^Shoes") and 12 or 4 end
                    item.addRandomHole = function() item.left = math.max(0, item.left - item:getCondLossPerHole()) end
                    for _, what in ipairs({ "addRandomDirt", "addRandomBlood" }) do
                        item[what] = function()
                            assert(item:getCoveredParts():size() > 0, "the game throws: Index 0 out of bounds for " .. kind)
                            item[what .. "s"] = (item[what .. "s"] or 0) + 1
                        end
                    end
                    local bare = kind:find("^Belt") or kind:find("^Holster")
                    item.getCoveredParts = function() return list(bare and {} or { { index = function() return 6 end } }) end
                else
                    item = newThing(kind, "InventoryItem", {})
                end
                box:put(item)
                return item
            end
        end
        inventory.AddItem = add(inventory)
        realMake(n, trade, year, age)
        return n, n.body
    end
    ZombRand = rolls
    told()
    -- everybody can be made, in the cold and in the heat, and stands there dressed, armed and able
    for _, trade in ipairs(P.TRADES) do
        for _, year in ipairs(P.YEARS) do
            for _, warm in ipairs({ -10, 10, 25 }) do
                local n, b = make(trade.id, year.id, warm)
                assert(n.past.trade == trade.id and n.past.year == year.id, "is who it shall be")
                assert(b.hand and weapons[b.hand:getType()], "armed: " .. trade.id)
                local part = b.hand:getCondition() / b.hand:getConditionMax() * 100
                assert(part >= year.worn[1] - 5 and part <= year.worn[2] + 0.01, "worn by the year: " .. part)
                local fit = b:getPerkLevel("Fitness")
                assert(fit >= math.max(A.LEAST_BODY, year.body[1] - 2) and fit <= 10 and b:getPerkLevel(b.hand.skill) >= year.level[1], "has learned with its weapon")
                for skill, range in pairs(trade.skills) do assert(b:getPerkLevel(skill) >= range[1] - 1, trade.id .. " knows " .. skill) end
                local on = {}
                for item in pairs(b.clothing) do on[item:getType()] = item end
                for item in pairs(b.clothing) do assert(not item.left or item.left > 0, "wears what is done for: " .. item:getType()) end
                assert((on.Socks_Heavy ~= nil) == (warm < P.COLD), "dressed for the weather")
                local rags = b:getInventory():count("RippedSheets")
                assert(rags >= year.rags[1] and rags <= year.rags[2], "bandages at hand: " .. rags)
                assert(year.id == "bare" or K.Gear.bag(b), "a bag")
            end
        end
    end
    -- no two alike, as the season is, and nothing in the pockets that did not fit
    local function crowd_(year, warm)
        local looks, count, pieces = {}, 0, {}
        for _ = 1, 80 do
            local _, b = make(nil, year, warm)
            local names, places = {}, {}
            for item in pairs(b.clothing) do
                if instanceof(item, "Clothing") then
                    local place = item:getBodyLocation()
                    assert(not places[place], "two in one place: " .. item:getType())
                    places[place] = true
                    table.insert(names, item:getType())
                    pieces[item:getType()] = (pieces[item:getType()] or 0) + 1
                end
            end
            assert(places.pants or b.clothing and (pieces.Boilersuit or pieces.Boilersuit_BlueRed), "nobody goes without trousers")
            for i = 0, b.inventory:getItems():size() - 1 do
                local item = b.inventory:getItems():get(i)
                assert(not instanceof(item, "Clothing") or item:getType() == "RippedSheets" or item:getType():find("^Necklace") or b.clothing[item], "left in the pockets: " .. item:getType())
            end
            table.sort(names)
            local look = table.concat(names, " ")
            if not looks[look] then looks[look], count = true, count + 1 end
        end
        local function of(pattern) local c = 0 for name, n in pairs(pieces) do if name:find(pattern) then c = c + n end end return c end
        return count, of
    end
    local count, of = crowd_("hard", 28)
    assert(count > 70 and of("^Shorts") > 5 and of("Padded") <= 6 and of("^Scarf") == 0 and of("^Jumper") == 0, "summer: " .. count .. " " .. of("^Shorts") .. " " .. of("Padded"))
    assert(of("^Vambrace") + of("^Greave") + of("Pad_") + of("pad_") + of("Helmet") > 40, "armed against teeth")
    count, of = crowd_("bare", -8)
    assert(count > 70 and of("^LongJohns") > 60 and of("^Jacket") == 80 and of("^Shorts") == 0 and of("^Vambrace") == 0, "winter, without armour: " .. count .. " " .. of("^Jacket") .. " " .. of("^LongJohns") .. " " .. of("^Vambrace"))
    local story = told()
    assert(story:find("before all this I was a nurse; a year out here: hardened. Skills: ", 1, true) and story:find("dressed for -10 degrees: ", 1, true)
        and story:find("in my hands: ", 1, true), "the journal tells it")
    -- a hardened one is better off than one that just gets by, on the average
    local function average(year, what)
        local all = 0
        for _ = 1, 60 do local _, b = make(nil, year, 20) all = all + what(b) end
        return all / 60
    end
    local function levels(b) return b:getPerkLevel("Sneak") + b:getPerkLevel("Doctor") + b:getPerkLevel(b.hand.skill) end
    assert(average("hard", levels) > average("bare", levels) + 4, "has learned more")
    assert(average("hard", function(b) return K.Loot.weaponValue(b.hand, b) end) > 1.5 * average("bare", function(b) return K.Loot.weaponValue(b.hand, b) end), "hits harder")
    local seen = {}
    for _ = 1, 400 do local year = P.pickYear() seen[year.id] = (seen[year.id] or 0) + 1 end
    assert(seen.bare > 60 and seen.steady > seen.hard and seen.hard > 40, "some of each")
    -- the skill decides between two weapons
    local axeman = newBody(5, 5)
    axeman.levels = { Axe = 6 }
    local axe, bat2 = newWeapon("HandAxe", 1), newWeapon("BaseballBat", 1.4)
    axe.skill = "Axe"
    assert(K.Loot.weaponValue(axe) < K.Loot.weaponValue(bat2) and K.Loot.weaponValue(axe, axeman) > K.Loot.weaponValue(bat2, axeman), "what it is good with")
    -- how old: as people are, and nobody too young or too old for what it did
    local bands = {}
    for _, trade in ipairs(P.TRADES) do
        local span = assert(A.TRADES[trade.id], "no age for " .. trade.id)
        assert(span[1] <= 26 and span[2] >= 37, "somebody from before fits every trade")
        for _ = 1, 100 do
            local age = A.pick(trade.id)
            assert(age >= span[1] and age <= span[2], trade.id .. " of " .. age)
            bands[A.band(age).id] = (bands[A.band(age).id] or 0) + 1
        end
    end
    assert(bands.adult > bands.middle and bands.middle > bands.old and bands.young > bands.old and bands.old > 60, "some of each age")
    assert(A.band(25).id == "young" and A.band(26).id == "adult" and A.band(55).id == "old" and A.band(99).id == "old", "the borders")
    -- the body goes down with the years, the trade goes up
    local function mean(age, what, trade)
        local all = 0
        for _ = 1, 60 do local _, b = make(trade or "nurse", "steady", 10, age) all = all + b:getPerkLevel(what) end
        return all / 60
    end
    for _, what in ipairs({ "Fitness", "Sprinting" }) do
        assert(mean(23, what) > mean(33, what) + 0.4 and mean(33, what) > mean(65, what) + 0.4, "younger is quicker: " .. what)
    end
    assert(mean(33, "Fitness") > mean(48, "Fitness") + 0.4 and mean(33, "Strength") > mean(65, "Strength") + 0.4, "and stronger")
    assert(mean(22, "Doctor") < mean(33, "Doctor") - 0.4 and mean(33, "Doctor") < mean(60, "Doctor") - 0.4, "practice")
    assert(A.schooled(65, "athlete", "Nimble") == 0 and A.schooled(47, "nurse", "Doctor") == 1 and A.schooled(46, "nurse", "Doctor") == 0
        and A.schooled(24, "nurse", "Doctor") == -1 and A.schooled(25, "nurse", "Doctor") == 0, "years in the trade")
    assert(A.body(70, { Fitness = 3, Strength = 2 }).Fitness == 2 and A.body(70, { Fitness = 3, Strength = 2 }).Strength == 2
        and A.body(70, { Fitness = 9 }).Sprinting == 0 and A.body(20, { Fitness = 10 }).Fitness == 10, "within bounds")
    -- looks: how many of a hundred
    local function share(count_, age, female, skin)
        local all = 0
        for _ = 1, 100 do local n, b = make(nil, "steady", 10, age, female, skin) if count_(b.looks, b, n) then all = all + 1 end end
        return all
    end
    local function among(list_) return function(looks) for _, name in ipairs(list_) do if looks.HairModel == name then return true end end end end
    local function greyed(looks) return looks.HairColor.b > 0.5 end
    local thin = among(A.HAIR.men.thin)
    assert(share(function(l, b, n) return n.past.colour > 2 and greyed(l) end, 30) == 0 and share(greyed, 70) == 100, "grey with the years")
    local half = share(function(l, b, n) return A.grey(47, n.past.greys) > 0 end, 47)
    assert(half > 85 and share(function(l, b, n) return A.grey(33, n.past.greys) > 0.05 end, 33) == 0, "but not all at the same time: " .. half)
    assert(share(function(l) return l.BeardColor.b >= l.HairColor.b end, 45) == 100 and share(function(l) return l.BeardColor.b > l.HairColor.b end, 45) > 70, "the beard first")
    assert(share(function(l) return l.HairColor == l.NaturalHairColor and l.BeardColor == l.NaturalBeardColor end, 45) == 100, "what grows is of the same colour")
    assert(share(thin, 20) == 0 and share(thin, 65) > 25 and share(thin, 65, true) == 0, "men lose their hair")
    assert(share(function(l) return l.BeardModel ~= "" end, 40) > 60 and share(function(l) return l.BeardModel ~= "" end, 19) < 55
        and share(function(l) return l.BeardModel == "LongScruffy" end, 19) == 0, "a beard takes years")
    assert(share(function(l) return l.BeardModel or l.BodyHairIndex end, 40, true) == 0, "none on a woman")
    assert(share(function(l) return l.BodyHairIndex == 0 end, 40) > 50 and share(function(l) return l.BodyHairIndex == 0 end, 19) == 0, "the chest")
    assert(share(function(l) return l.HairColor.r < 0.25 end, 25, nil, 4) == 100 and share(function(l) return l.HairColor.r < 0.25 end, 25, nil, 0) < 80, "goes with the skin")
    skinned = 4
    assert(share(function(l) return l.HairColor.r < 0.25 end, 25) == 100, "the game is asked for the skin first")
    skinned = nil
    assert(share(among({ "MohawkShort", "Spike", "Cornrows" }), 22, true) > 5 and share(among({ "MohawkShort", "Spike", "Cornrows" }), 60, true) == 0, "to everybody its own")
    local function glasses(_, b) for item in pairs(b.clothing) do if item:getType() == "Glasses_Reading" then return true end end end
    assert(share(glasses, 60) > share(glasses, 30) + 5, "reading glasses")
    -- traits: the game's own, on the body
    assert(share(function(_, b) return b.traits.slow end, 60) > 25 and share(function(_, b) return b.traits.awake end, 60) > 20
        and share(function(_, b) return b.traits.slow or b.traits.awake or b.traits.fast or b.traits.clever end, 30) == 0
        and share(function(_, b) return b.traits.fast end, 20) > 15 and share(function(_, b) return b.traits.slow end, 20) == 0, "heals by its age")
    story = told()
    assert(story:find("60 years old, before all this I was ", 1, true) and story:find("%% grey, worn ") and story:find("; SLOW_HEALER", 1, true), "the journal tells the age")
    -- the button: the same person, older
    local n, b = make("cook", "hard", 10, 40, false, 0)
    n.past.colour, n.past.greys = 10, 40
    local cooks, bald = b:getPerkLevel("Cooking"), n.past.bald
    A.older(n)
    assert(n.past.age == 55 and n.past.colour == 10 and n.past.greys == 40 and n.past.bald == bald and b:getPerkLevel("Cooking") == cooks and math.abs(b.looks.HairColor.r - (27 + (166 - 27) * 0.6) / 255) < 0.001, "15 years on")
    A.older(n)
    assert(n.past.age == 70 and told():find("the player has made me 70: black hair, 100% grey", 1, true), "and on")
    A.older(n)
    assert(n.past.age == 20 and b.looks.HairColor.r < 0.11, "and round")
    ZombRand, degrees = dice, nil
    -- it is remembered over a save, and the window shows it
    K.npcs, live, K.Save.stored = {}, {}, {}
    player.x, player.y = 1500, 1500
    npc = Npc.spawn(square(1500, 1500, 0))
    npc.past = { trade = "nurse", year = "hard", age = 61, colour = 7, greys = 40, bald = 12 }
    fire("OnSave")
    fire("OnGameStart")
    tick(10)
    assert(K.npcs[1] and K.npcs[1].past and K.npcs[1].past.trade == "nurse" and K.npcs[1].past.age == 61 and K.npcs[1].past.colour == 7, "knows who it was")
    K.npcs[1].body.levels.Doctor = 9
    if not (K.panel and K.panel.visible) then fire("OnKeyPressed", 37) end
    K.panel.chosen, K.panel.nextRefresh = K.npcs[1], 0
    K.panel:prerender()
    local lines = table.concat(K.panel.lines, "|")
    assert(lines:find("LinePast", 1, true) and lines:find("LineHerd", 1, true), "the window shows who it is, and the book: " .. lines)
    assert(P.best(K.npcs[1].body, 1, PerkFactory.getPerkName) == "the skill Doctor 9", "the best first")
    fire("OnKeyPressed", 37)
    -- one saved before anybody had an age gets one, and looks as it did
    K.npcs[1].past.age, K.npcs[1].body.looks = nil, {}
    told()
    fire("OnSave")
    fire("OnGameStart")
    tick(10)
    local age = K.npcs[1].past.age
    assert(age and age >= 26 and age <= 37 and not K.npcs[1].body.looks.HairModel and told():find("my age was never written down: " .. string.format("%d", age), 1, true), "an old acquaintance")
end
-- the zombies' own book
do
    local name = K.Herd.file
    assert(name and name:find("^KinWastes_zombies_%d+%.txt$") and told():find("a book of their own: " .. name, 1, true), "a second file")
    booked, bookSays = 0, "PROBLEM zombie z9 hangs in climbfence\nPROBLEM zombie z8 has more health"
    tick(3)
    assert(K.Herd.problems == 2 and told():find("PROBLEM zombie z8 has more health", 1, true), "problems are in the journal, too")
    tick(10)
    assert(booked >= 5 and booked <= 11, "looks often, not all the time: " .. booked)
    sumSays = "3 zombies around\nafter the NPCs: 4 noticed"
    fire("OnSave")
    assert(files[name]:find("z9 hangs", 1, true) and files[name]:find("after the NPCs: 4 noticed", 1, true) and #K.Herd.last == 2, "written with the save")
    fire("OnSave")
    assert(#K.Herd.last == 2, "no news: the window keeps the last")
end
-- with a spare weapon that hangs nowhere a third one is left alone, and none is taken twice (seen in game, 0.0.27: 65 times)
K.npcs, live, zombie = {}, {}, nil
player.x, player.y = 1700, 1700
do
    local axe2, hatchet, plank = newWeapon("BigAxe", 10), newWeapon("Hatchet", 3), newWeapon("Plank", 1)
    plank.hangs = "BigWeapon"
    local heap = newContainer(square(1702, 1700, 0), "crate", { plank })
    npc = spawnFree(square(1700, 1700, 0))
    npc.body.inventory:put(axe2)
    npc.body.inventory:put(hatchet)
    npc.body.hand = axe2
    local placeFor, before = K.Gear.placeFor, told()
    K.Gear.placeFor = function(b, item) if item == plank then return { name = "Back" } end end
    tick(600)
    assert(heap.explored and heap:contains(plank), "leaves the plank")
    lines = told()
    assert(not lines:find("took Plank", 1, true) and lines:find("my spare one has no place as it is", 1, true), "and says why")
    -- a better one it takes, leaves the worst, and does not want that back
    local club = newWeapon("Club", 30)
    local other = newContainer(square(1701, 1702, 0), "crate", { club })
    npc.lootAt = nil
    tick(1500)
    lines = told()
    assert(npc.body.hand == club and other:contains(hatchet), "the worst stays: " .. npc.state)
    local _, times = lines:gsub("took Hatchet", "")
    assert(times == 0 and npc.shed[hatchet], "for good")
    K.Gear.placeFor = placeFor
end
-- two head-on: one turns the shoulder, and is solid again when it is past; not with a zombie about
K.npcs, live = {}, {}
player.x, player.y = 1750, 1705
do
    npc = Npc.spawn(square(1750, 1700, 0))
    local other = Npc.spawn(square(1754, 1700, 0))
    npc.noLoot, other.noLoot = true, true
    Npc.hold(other)
    told()
    Npc.go(npc, square(1760, 1700, 0))
    tick(15)
    held, other.body.x = true, npc.body.x + 0.7
    tick(10)
    assert(not npc.body.loose, "not at once")
    zombie = newZombie(npc.body.x + 2, npc.body.y + 2)
    zombie.hidden = nil
    npc.fight = false
    tick(20)
    assert(not npc.body.loose and not told():find("squeezing", 1, true), "not with a zombie at hand")
    zombie = nil
    tick(8)
    assert(npc.body.loose and not other.body.loose and told():find("is in my way: squeezing past", 1, true), "squeezes past")
    held = nil
    tick(30)
    assert(not npc.body.loose and not npc.passing and told():find("past " .. other.name, 1, true), "solid again")
    held, other.body.x = true, npc.body.x + 0.7
    tick(20)
    assert(npc.body.loose, "once more")
    tick(85)
    assert(told():find("after 4", 1, true), "but not for ever")
    held = nil
    held, other.body.x = nil, 1770
    -- the player in the door is no wall either
    tick(200)
    Npc.go(npc, square(1740, 1700, 0))
    tick(10)
    held, player.x, player.y = true, npc.body.x - 0.7, npc.body.y
    tick(26)
    assert(npc.body.loose and told():find("the player is in my way", 1, true), "nor is the player")
    held = nil
end
-- no breath left on its own way: sits down first, then goes on to the same house
K.npcs, live = {}, {}
newHouse("Z", 1830, 1800, { "parlour" })
player.x, player.y = 1815, 1802
npc = spawnFree(square(1805, 1802, 0))
for _ = 1, 200 do if npc.heading then break end tick(1) end
assert(npc.heading, "sets out")
tick(20)
noSeat, npc.body.stats.ENDURANCE = true, 0.45
tick(60)
assert(npc.state == "resting" and npc.body.x < 1815, "gets its breath back first: " .. npc.state)
npc.body.stats.ENDURANCE = 0.96
tick(200)
assert(npc.body.x > 1815, "then on: " .. npc.body.x)
-- told to go it goes
npc.body.stats.ENDURANCE = 0.45
Npc.go(npc, square(1805, 1802, 0))
tick(60)
assert(npc.state == "walking", "an order is an order: " .. npc.state)
noSeat = nil
-- the way leads round a corner into them: straight ahead there is nobody (died of it in game, 0.0.27)
K.npcs, live = {}, {}
newHouse("Y", 1930, 1900, { "parlour" })
player.x, player.y = 1915, 1902
npc = spawnFree(square(1905, 1902, 0))
for _ = 1, 200 do if npc.heading then break end tick(1) end
tick(40)
lurkers = { newZombie(1914, 1908), newZombie(1915, 1908), newZombie(1915, 1909) }
tick(20)
lurkers = nil
assert(told():find("3 of them stand about on my way, at 1914,1908", 1, true) and not (npc.heading and npc.heading.x > 1925), "sees them round the corner")
-- to a shelter it looks ahead, too
K.npcs, live = {}, {}
health = 60
npc = spawnFree(square(1905, 1902, 0))
for _ = 1, 400 do if npc.order.own then break end tick(1) end
assert(npc.order.own and not npc.heading and told():find("into that house", 1, true), "sets out for a roof: " .. tostring(npc.state))
tick(10)
lurkers = { newZombie(1914, 1908), newZombie(1915, 1908) }
tick(30)
lurkers, health = nil, 100
assert(told():find("2 of them stand about on my way", 1, true), "weak, and on the way to a shelter, one fewer is enough")
-- weak arms: from two it runs, one it meets
force = 0.2
chased(2, false)
assert(npc.state == "fleeing" and told():find("2 of them and little strength left", 1, true), "two are too many for weak arms: " .. npc.state)
chased(1, false)
assert(npc.state ~= "fleeing", "one is not: " .. npc.state)
force, crowd, zombie = nil, nil, nil
-- at a fence with one at its back: that one first, then over
K.npcs, live = {}, {}
player.x, player.y = 2000, 2000
npc = spawnFree(square(2000, 2000, 0))
tick(2)
zombie, yard, crowd = newZombie(2001.0, 2000.5), true, 5
zombie.after, zombie.speed, zombie.tough = npc.body, 0, true
hows, fenceClimbs = {}, 0
tick(4)
assert(npc.state == "breaking free" and fenceClimbs == 0, "not up the fence with one at its back: " .. npc.state)
for _ = 1, 60 do if fenceClimbs > 0 then break end tick(1) end
assert(hows.shove == 1 and fenceClimbs == 1, "a shove, and over")
zombie, yard, crowd = nil, nil, nil
-- cans: with an opener, with a knife at a table, by hand; what is missing it says
local function cook(x, y, things)
    K.npcs, live = {}, {}
    fires, outside, rain, light = {}, {}, nil, nil
    player.x, player.y = x, y
    local who = spawnFree(square(x, y, 0))
    who.noLoot = true
    for _, item in ipairs(things) do who.body.inventory:put(item) end
    told()
    return who
end
local function until_(limit, f)
    for i = 1, limit do if f() then return i end tick(1) end
    return nil
end
local Kit = K.Kitchen
npc = cook(2100, 2100, { newTin("TinnedBeans") })
assert(Kit.ways["Base.TinnedBeans"] and #Kit.ways["Base.TinnedBeans"] == 2 and Kit.ways["Base.ModdedStew"], "knows the recipes, those of mods, too")
assert(Kit.ways["Base.CandyPackage"][1].food > 0.09 and not Kit.ways["Base.EggCarton"] and not Kit.ways["Base.NailsBox"] and not Kit.ways["Base.Carrots"]
    and not Kit.ways["Base.Pot"], "but only what becomes something to eat")
npc.body.stats.HUNGER = 0.3
tick(80)
assert(npc.need == nil and told():find("nothing to open my TinnedBeans with", 1, true), "without a tool nothing")
local s = K.Loot.stock(npc.body)
assert(s.shut > 0.2 and s.food == 0 and s.cans == 0, "shut is no food: " .. s.shut)
npc.body.inventory:put(newTool("TinOpener", "opener"))
s = K.Loot.stock(npc.body)
assert(s.shut == 0 and math.abs(s.food - 0.24) < 0.001 and s.cans == 1 and s.opener, "with an opener it is")
crafts, eaten, npc.needAt = 0, nil, nil
assert(until_(200, function() return eaten end), "opens it and eats: " .. npc.state)
local lines = told()
assert(crafts == 1 and npc.body.stats.HUNGER < 0.15 and lines:find("opening: my TinnedBeans, with TinOpener", 1, true)
    and lines:find("opened TinnedBeans with TinOpener", 1, true), "one can: " .. lines)
-- out of the bag, both of them
npc = cook(2110, 2100, {})
local pack = newBag("Bag_Schoolbag")
npc.body.back = pack
pack:getInventory():put(newTin("TinnedBeans"))
pack:getInventory():put(newTool("TinOpener", "opener"))
npc.body.stats.HUNGER, eaten = 0.3, nil
assert(until_(300, function() return eaten end), "takes both out of the bag: " .. npc.state)
-- a knife needs a table and light, and must be sharp; by hand is better still
local table_ = newObject(square(2126, 2100, 0), { top = true })
local knife = newWeapon("KitchenKnife", 0.4)
knife.dull = true
npc = cook(2120, 2100, { newTin("TinnedBeans"), knife })
npc.body.stats.HUNGER, eaten = 0.3, nil
tick(80)
assert(npc.need == nil and told():find("nothing to open", 1, true), "a blunt knife is none")
knife.dull, light, npc.needAt = false, 0.2, nil
tick(80)
assert(npc.need == nil and told():find("too dark to open", 1, true), "not in the dark")
light, npc.needAt = nil, nil
assert(until_(400, function() return eaten end) and npc.body.x > 2124, "at the table: " .. npc.body.x)
assert(told():find("at a table, mind the fingers", 1, true), "and careful")
table_.top = false
npc = cook(2120, 2100, { newTin("TinnedBeans"), knife })
npc.body.stats.HUNGER, eaten = 0.3, nil
tick(80)
assert(npc.need == nil and told():find("no table to open", 1, true), "no table, no can")
npc.body.inventory:put(newTin("CannedSardines"))
npc.needAt = nil
assert(until_(200, function() return eaten end) and npc.body.inventory:count("TinnedBeans") == 1 and told():find("my CannedSardines, by hand", 1, true), "sardines need nothing")
-- a dented one only when very hungry; and one that does not open is left alone
npc = cook(2130, 2100, { newTin("DentedCan"), newTool("TinOpener", "opener") })
npc.body.stats.HUNGER, eaten = 0.4, nil
tick(80)
assert(npc.need == nil and eaten == nil and npc.body.inventory:count("DentedCan") == 1 and K.Loot.stock(npc.body).food == 0, "not yet")
npc.body.stats.HUNGER, npc.needAt = 0.5, nil
assert(until_(200, function() return eaten end) and told():find("dented or not", 1, true), "now it does")
npc = cook(2130, 2100, { newTin("TinnedBeans"), newTool("TinOpener", "opener") })
npc.body.stats.HUNGER, wasted, crafts = 0.4, true, 0
tick(400)
assert(crafts == 1 and told():find("it is as it was before", 1, true), "once, not for ever: " .. crafts)
wasted, forbidden, npc.needFailed, npc.needAt = nil, true, nil, nil
tick(100)
assert(crafts == 1 and told():find("the game says it cannot be done", 1, true), "asks the game first")
forbidden = nil
-- a jar that would still hunger, but is shut
npc = cook(2130, 2100, { newTin("TinnedSoup") })
npc.body.stats.HUNGER, eaten = 0.4, nil
tick(80)
assert(eaten == nil and K.Loot.stock(npc.body).food == 0, "nobody eats through the lid")
-- a tablet that does nothing: not one after the other
npc = cook(2130, 2100, { newVessel("WaterBottle", 1, 0.8, true), newTool("WaterPurificationTablets", "tablets") })
npc.body.stats.THIRST, wasted, crafts = 0.3, true, 0
tick(300)
assert(crafts == 1 and told():find("it is as it was before", 1, true), "one tablet: " .. crafts)
wasted = nil
-- something to drink that is shut
npc = cook(2130, 2100, { newPop() })
assert(math.abs(K.Loot.stock(npc.body).water - 0.3) < 0.001, "counts as drink")
npc.body.stats.THIRST = 0.2
assert(until_(300, function() return npc.body.stats.THIRST < 0.12 end), "opens it and drinks: " .. npc.state)
-- dirty water: a tablet
local flask = newVessel("WaterBottle", 1, 0.8, true)
npc = cook(2140, 2100, { flask, newTool("WaterPurificationTablets", "tablets") })
foulDrinks = 0
npc.body.stats.THIRST = 0.3
assert(until_(300, function() return npc.body.stats.THIRST < 0.12 end) and foulDrinks == 0, "clean first")
assert(told():find("a tablet for the 0.8 l in my WaterBottle", 1, true), "and says how")
-- nothing to clean it with: only when it is that or death
flask = newVessel("WaterBottle", 1, 0.8, true)
npc = cook(2140, 2100, { flask })
npc.body.stats.THIRST = 0.5
tick(100)
assert(foulDrinks == 0 and told():find("nothing to drink here", 1, true), "rather not")
npc.body.stats.THIRST, npc.needAt = 0.75, nil
tick(200)
assert(foulDrinks == 1 and told():find("is dirty, but I have no other", 1, true), "but before it dies of thirst: " .. foulDrinks)
-- a pot on the stove: switched on, boiled, taken off, switched off
local stove = newFire(square(2154, 2100, 0), { class = "IsoStove", power = true })
local pot = newVessel("Pot", 1.5, 1.2, true, true, 0.8)
npc = cook(2150, 2100, { pot })
fires, switches, foulDrinks = { stove }, 0, 0
npc.body.stats.THIRST = 0.2
assert(until_(300, function() return stove.box:contains(pot) end) and stove.lit, "puts it on: " .. npc.state)
tick(20)
assert(npc.state == "boiling water" and npc.pot and npc.body.facing == stove, "and waits: " .. npc.state)
assert(Kit.describe(npc):find("on the fire", 1, true), "the window shows it")
assert(until_(400, function() return npc.body.stats.THIRST < 0.12 end), "drinks it: " .. npc.state)
lines = told()
assert(foulDrinks == 0 and switches == 2 and not stove.lit and not npc.pot and npc.body.inventory:contains(pot), "and leaves no stove on: " .. switches)
assert(lines:find("took my Pot off the fire: 1.2 l, clean", 1, true) and lines:find("boiled the water in", 1, true), "the story of a pot: " .. lines)
-- it does not boil: not for ever
boilTicks = 100000
pot = newVessel("Pot", 1.5, 1.2, true, true, 0.8)
npc = cook(2150, 2100, { pot })
fires = { stove }
npc.body.stats.THIRST = 0.2
assert(until_(300, function() return npc.need and npc.need.step == "wait" end), "on it is")
hours = hours + 1.6
tick(100)
assert(npc.body.inventory:contains(pot) and not stove.lit and not npc.pot and told():find("it does not boil", 1, true), "takes it off: " .. npc.state)
stove.power = false
-- a hearth: a light and paper; that burns too short, so once more. The bandages stay
local hearth = newFire(square(2164, 2100, 0), { hearth = true })
pot = newVessel("Pot", 1.5, 1, true, true, 0.8)
local matches = newTool("Matches", "fire", { uses = 5 })
local function paper() return newTool("Magazine", "paper", { burns = 8 }) end
local rag = newItem("RippedSheets", nil, 2)
rag.burns = 50
npc = cook(2160, 2100, { pot, matches, rag, paper(), paper(), paper() })
fires, lightings, logs, boilTicks = { hearth }, 0, 0, 130
npc.body.stats.THIRST = 0.2
assert(until_(900, function() return npc.body.stats.THIRST < 0.12 end), "over a fire of paper: " .. npc.state)
assert(lightings == 2 and logs == 0 and npc.body.inventory:contains(rag) and npc.body.inventory:count("Magazine") == 1, "lit twice: " .. lightings .. ", " .. logs)
-- too little paper: not begun at all
hearth.lit, hearth.left = false, 0
npc = cook(2160, 2100, { newVessel("Pot", 1.5, 1, true, true, 0.8), matches, newTool("Magazine", "paper", { burns = 3 }) })
fires, lightings = { hearth }, 0
npc.body.stats.THIRST = 0.2
tick(200)
assert(lightings == 0 and not npc.pot and npc.body.inventory:count("Magazine") == 1, "a fire that goes out at once is none")
-- everything burnt and still dirty: takes the pot along and leaves it for a while
boilTicks, hearth.lit = 1000, false
pot = newVessel("Pot", 1.5, 1, true, true, 0.8)
npc = cook(2160, 2100, { pot, matches, paper() })
fires = { hearth }
npc.body.stats.THIRST = 0.2
assert(until_(900, function() return npc.need and npc.need.quit end), "gives up")
tick(60)
assert(npc.body.inventory:contains(pot) and not npc.pot and npc.need == nil and told():find("nothing left to light the fire with", 1, true), "with the pot in its hands: " .. npc.state)
-- chased from the fire: it comes back for the pot
boilTicks, hearth.lit = 200, false
pot = newVessel("Pot", 1.5, 1, true, true, 0.8)
npc = cook(2160, 2100, { pot, matches, paper(), paper(), paper(), paper() })
fires, npc.fight = { hearth }, false
npc.body.stats.THIRST = 0.2
assert(until_(500, function() return hearth.box:contains(pot) and npc.need and npc.need.step == "wait" end), "on again")
zombie = newZombie(npc.body.x + 5, npc.body.y + 1)
tick(20)
assert(npc.need == nil and npc.pot, "leaves it: " .. npc.state)
zombie = nil
assert(until_(900, function() return npc.body.inventory:contains(pot) end) and not pot:getFluidContainer().foul, "and comes back: " .. npc.state)
assert(told():find("it is still on the fire", 1, true), "remembers")
square(2164, 2100, 0).things = nil
-- a microwave, a stove without current, a barbecue without gas: no fire
boilTicks = nil
npc = cook(2170, 2100, { newVessel("Pot", 1.5, 1, true, true, 0.8), matches, paper() })
fires = { newFire(square(2171, 2101, 0), { class = "IsoStove", power = true, micro = true }), newFire(square(2172, 2101, 0), { class = "IsoStove" }),
    newFire(square(2173, 2101, 0), { class = "IsoBarbecue", hearth = true, gas = false }) }
npc.body.stats.THIRST = 0.2
tick(100)
assert(npc.need == nil and not npc.pot and told():find("nothing to drink here", 1, true), "nothing to boil it on: " .. npc.state)
-- an empty pot, a barrel of dirty water and a barbecue on gas
local grill = newFire(square(2184, 2100, 0), { class = "IsoBarbecue", hearth = true, gas = true })
newObject(square(2180, 2104, 0), { hasWater = function() return true end, tainted = true })
pot = newVessel("Pot", 1.5, 0, nil, true, 0.8)
npc = cook(2180, 2100, { pot })
fires, foulDrinks, switches, npc.needFailed = { grill }, 0, 0, nil
tick(3)
assert(until_(900, function() return pot:getFluidContainer():getAmount() == 1.5 and not pot:getFluidContainer().foul and npc.need == nil end),
    "scoops, boils, all for the stock: " .. npc.state)
assert(switches == 2 and not grill.lit and foulDrinks == 0, "and turns the gas off")
-- an empty can boils water, too; and with the debug window it gets all of it at once
grill.lit = false
local can = newVessel("TinCanEmpty", 0.3, 0, nil, true, 0)
npc = cook(2180, 2100, { can })
fires = { grill }
assert(K.Loot.stock(npc.body).pot == nil and until_(900, function() return can:getFluidContainer():getAmount() > 0 and not can:getFluidContainer().foul end), "makes do with a can")
square(2184, 2100, 0).things, square(2180, 2104, 0).things = nil, nil
-- rain: puts the pot out, waits for it at home, fetches it; its own things it does not pick up as found
newHouse("K", 2200, 2100, { "kitchen" })
newHouse("L", 2215, 2100, { "parlour" })
pot = newVessel("Pot", 1.5, 0, nil, true, 0.8)
npc = cook(2202, 2102, { pot })
npc.noLoot, outside, rain = false, { pot }, 1
npc.body.inventory:put(newWeapon("BaseballBat", 1))
assert(until_(600, function() return npc.pot end), "out with the pot: " .. npc.state)
assert(pot.lies:getSquare():isOutside() and npc.pot.kind == "rain" and Kit.describe(npc):find("in the rain", 1, true), "under the sky")
tick(200)
assert(npc.body:getCurrentSquare():getRoom(), "waits under the roof: " .. npc.state)
assert(npc.pot and npc.pot.item == pot and npc.body.x < 2206 and pot.lies, "does not go away without it: " .. npc.state)
do      -- nor does another one take it for a find
    local finder = spawnFree(square(2198, 2101, 0))
    tick(100)
    assert(pot.lies and not finder.body.inventory:contains(pot), "somebody's pot is not lying about")
    K.npcs[#K.npcs], live[finder.body] = nil, nil
end
assert(until_(2000, function() return npc.body.inventory:contains(pot) and not npc.pot end), "fetches it: " .. npc.state)
assert(pot:getFluidContainer():getAmount() >= 1.2 and told():find("it is full, 1.", 1, true) and not npc.pot, "when it is full")
-- the rain stops: fetches it with what there is. Snow is no rain
pot = newVessel("Pot", 1.5, 0, nil, true, 0.8)
npc = cook(2202, 2102, { pot })
outside, rain, snow = { pot }, 1, true
tick(100)
assert(not npc.pot, "not in the snow")
snow, npc.needFailed, npc.needAt = nil, nil, nil
assert(until_(2000, function() return npc.pot end), "but in the rain")
tick(150)
rain = nil
assert(until_(2000, function() return npc.body.inventory:contains(pot) and not npc.pot end) and told():find("the rain is over", 1, true), "in again: " .. npc.state)
-- driven far away it does not come back for a pot
pot = newVessel("Pot", 1.5, 0, nil, true, 0.8)
npc = cook(2202, 2102, { pot })
outside, rain = { pot }, 1
assert(until_(2000, function() return npc.pot end), "and out")
tick(100)
npc.body.x = npc.body.x + 45
player.x = npc.body.x
tick(1500)
assert(not npc.pot and pot.lies and told():find("too far away now, leaving it", 1, true), "a pot is not worth that")
-- somebody takes it
pot = newVessel("Pot", 1.5, 0, nil, true, 0.8)
npc = cook(2202, 2102, { pot })
outside, rain = { pot }, 1
assert(until_(2000, function() return npc.pot end), "once more")
pot.lies = nil
tick(1500)
assert(not npc.pot and told():find("somebody has taken it", 1, true), "gone is gone")
rain, outside, fires, boilTicks = nil, {}, {}, nil
-- dry beans: into the pot, onto the fire, wood to it, and eaten when done
do
    local function book() return newTool("Book", "paper", { burns = 15 }) end
    local function lentils() return newDry("DriedLentils", true) end
    local function beans() return newDry("DriedBlackBeans", true) end
    local function kettle(litres, foul) return newVessel("Pot", 1.5, litres, foul, true, 0.8) end
    local hearth = newFire(square(2304, 2100, 0), { hearth = true })
    local mark = 1
    local function since() K.Journal.flush() return tell(mark) end
    local function heard(line) return since():find(line, 1, true) ~= nil end
    local function at(things)
        local who = cook(2300, 2100, things)
        hearth.lit, hearth.left = false, 0
        fires, lightings, logs, eaten = { hearth }, 0, 0, nil
        who.body.stats.HUNGER = 0.4
        mark = #told() + 1
        return who
    end
    local half = beans()
    half.getHungChange = function() return -0.3 end
    npc = at({ kettle(1.5, true), lentils(), half, matches, book(), book(), book(), book(), book(), book() })
    local s = K.Loot.stock(npc.body)
    assert(#Kit.soups == 2 and Kit.soups[1].minutes == 50, "the soups, the quickest first; no tea, no pie, no secrets: " .. #Kit.soups)
    assert(math.abs(s.raw - 0.9) < 0.001 and s.food == 0 and s.kettle and s.burn == 90, "beans are no food yet: " .. s.raw .. ", " .. s.burn)
    assert(until_(600, function() return npc.body.inventory:count("PotOfSoup") == 1 and npc.need and npc.need.kind == "boil" end), "makes a soup: " .. npc.state)
    local soup = npc.need.item
    assert(#soup.parts == 6 and math.abs(soup:getHungChange() + 0.6) < 0.001, "six things in it: " .. #soup.parts)
    local kinds = {}
    for _, name in ipairs(soup.parts) do kinds[name] = (kinds[name] or 0) + 1 end
    assert(kinds["Base.DriedLentils"] == 3 and kinds["Base.DriedBlackBeans"] == 3, "of everything the same")
    assert(not K.Loot.edible(soup) and select(2, K.Loot.edible(soup)) == "not cooked yet", "nobody eats it like this")
    assert(until_(300, function() return hearth.box:contains(soup) end), "on the fire: " .. npc.state)
    assert(lightings == 1 and logs == 3 and npc.body.inventory:count("Book") == 2, "enough wood before it is lit, and no more: " .. logs)
    tick(20)
    assert(npc.state == "cooking" and Kit.describe(npc):find("PotOfSoup on the fire", 1, true), "waits for it: " .. npc.state)
    assert(until_(1200, function() return eaten end), "eats it: " .. npc.state)
    assert(npc.body.stats.HUNGER < 0.15 and not hearth.box:contains(soup) and not npc.pot, "and is no longer hungry")
    local lines = since()
    assert(lines:find("made PotOfSoup of 6 things, food for 60%", 1, true) and lines:find("took my PotOfSoup off the fire: food for 60%, cooked", 1, true)
        and lines:find("cooked PotOfSoup in", 1, true) and not lines:find("PROBLEM", 1, true), "the story of a soup: " .. lines)

    -- water first; dirty will do
    newObject(square(2300, 2106, 0), { hasWater = function() return true end, tainted = true })
    npc = at({ kettle(0), lentils(), matches, book(), book(), book(), book(), book() })
    assert(until_(1500, function() return eaten end) and (foulDrinks or 0) >= 0, "fills the pot and cooks: " .. npc.state)
    assert(heard("water for a soup into my Pot"), "says so")
    square(2300, 2106, 0).things = nil

    -- what is missing, it says; and does not begin
    local function lacks(things, line)
        npc = at(things)
        tick(200)
        local said = since()
        assert(npc.need == nil and lightings == 0 and not eaten and said:find(line, 1, true), "says that it lacks something: " .. line .. " / " .. said)
    end
    lacks({ lentils(), matches, book(), book(), book(), book(), book() }, "no pot to cook in")
    lacks({ kettle(0.5), lentils(), matches, book(), book(), book(), book(), book() }, "no water for a soup")
    lacks({ kettle(1.5), lentils(), book(), book(), book(), book(), book() }, "nothing to light a fire with")
    lacks({ kettle(1.5), lentils(), matches, book(), book() }, "I have wood and paper for 30")
    fires = {}
    square(2304, 2100, 0).things = nil
    lacks({ kettle(1.5), lentils(), matches, book(), book(), book(), book(), book() }, "nothing here to cook on")
    square(2304, 2100, 0).things = { hearth }

    -- the smallest log that is enough; and the paper it lights the fire with it does not put under it
    local function wood(burns) return newTool("UnusableWood", "wood", { burns = burns, wood = true }) end
    npc = at({ kettle(1.5), lentils(), matches, wood(100), wood(40), book() })
    assert(until_(1500, function() return eaten end) and logs == 1 and K.Loot.stock(npc.body).burn == 100, "the small log: " .. npc.state)
    npc = at({ kettle(1.5), lentils(), matches, wood(4), wood(4), newTool("Magazine", "paper", { burns = 45 }) })
    assert(until_(1500, function() return eaten end) and logs == 2 and lightings == 1, "small wood, and paper to light it: " .. npc.state)
    -- one pot at a time
    npc.pot = { kind = "rain" }
    npc.body.inventory:put(newMeat("Trout", 0.4))
    assert(Kit.planCook(npc, 0, 2) == nil and not npc.needFailed, "first the pot in the rain")
    npc.pot = nil

    -- it does not go in: once, not for ever
    npc = at({ kettle(1.5), lentils(), matches, book(), book(), book(), book(), book() })
    clumsy = true
    tick(400)
    assert(heard("it does not go into the pot") and npc.need == nil, "leaves it: " .. npc.state)
    clumsy = nil

    -- dry noodles: cooked if that is possible, else as they are
    npc = at({ kettle(1.5), newDry("Pasta"), matches, book(), book(), book(), book(), book() })
    assert(until_(1500, function() return eaten end) and npc.body.inventory:count("Pasta") == 0, "noodles in soup: " .. npc.state)
    assert(heard("cooked PotOfSoup"), "cooked")
    npc = at({ newDry("Pasta") })
    assert(until_(300, function() return eaten end) and heard("of my Pasta"), "or dry")

    -- a fish: straight on the fire. A rat only when it is starving
    local fish, rat = newMeat("Trout", 0.4), newMeat("DeadRat", 0.3)
    rat.tags = { vermin = true }
    npc = at({ fish, matches, book(), book(), book() })
    assert(until_(1200, function() return eaten end) and fish.done, "fried: " .. npc.state)
    npc = at({ rat, matches, book(), book(), book() })
    tick(200)
    assert(npc.need == nil and not eaten and K.Loot.stock(npc.body).raw == 0, "no rats")
    npc.body.stats.HUNGER, npc.needFailed, npc.needAt = 0.5, nil, nil
    assert(until_(1200, function() return eaten end) and rat.done, "but before it starves: " .. npc.state)

    -- driven from the fire, and too late: what is burnt stays there
    fish = newMeat("Trout", 0.4)
    npc = at({ fish, matches, book(), book(), book(), book() })
    npc.fight = false
    assert(until_(600, function() return hearth.box:contains(fish) and npc.need and npc.need.step == "wait" end), "on it is")
    zombie = newZombie(npc.body.x + 5, npc.body.y + 1)
    tick(20)
    assert(npc.need == nil and npc.pot, "leaves it: " .. npc.state)
    fish.black, fish.done = true, false
    zombie = nil
    mark = #told() + 1
    assert(until_(900, function() return not npc.pot end), "comes back")
    tick(30)
    assert(hearth.box:contains(fish) and not npc.body.inventory:contains(fish) and not eaten and heard("it is burnt"), "and leaves it there: " .. npc.state)
    hearth.box:Remove(fish)

    -- it does not get done: not for ever
    fish, cold = newMeat("Trout", 0.4), true
    npc = at({ fish, matches, book(), book(), book(), book() })
    assert(until_(600, function() return npc.need and npc.need.step == "wait" end), "on it is again")
    hours = hours + 2
    tick(100)
    assert(npc.body.inventory:contains(fish) and not npc.pot and heard("it does not get done"), "takes it along: " .. npc.state)
    cold = nil

    -- a stove with current wants no wood, and is switched off. With the window's button it cooks before it opens a can
    square(2304, 2100, 0).things = nil
    local stove = newFire(square(2304, 2100, 0), { class = "IsoStove", power = true })
    npc = at({ newMeat("Trout", 0.4) })
    fires, switches = { stove }, 0
    assert(until_(1200, function() return eaten end) and switches == 2 and not stove.lit and logs == 0, "on a stove: " .. npc.state)
    npc = at({ kettle(1.5), lentils(), newTin("TinnedBeans"), newTool("TinOpener", "opener") })
    fires, crafts, npc.cookFirst = { stove }, 0, true
    assert(until_(1500, function() return eaten end) and crafts == 0 and not npc.cookFirst, "soup first: " .. npc.state)
    square(2304, 2100, 0).things = nil

    -- the window's other button: everything for it, and a barbecue
    npc = at({})
    fires = {}
    local real, pockets, sprite = npc.body.inventory.AddItem, npc.body.inventory, nil
    pockets.AddItem = function(s, name)
        local made = { Pot = function() return kettle(0) end, DriedLentils = lentils, DriedBlackBeans = beans, Lighter = function() return matches end,
            Book = book, Magazine = paper }
        local item = made[name:gsub("^Base%.", "")]()
        item:getFluidContainer()
        if item:getFluidContainer() then item:getFluidContainer().addFluid = function(f, what, much) f:set(much) f.foul = what == "TaintedWater" end end
        s:put(item)
        return item
    end
    function getSprite(name) sprite = name return name end
    IsoBarbecue = { new = function(_, where) return newFire(where, { class = "IsoBarbecue", hearth = true }) end }
    square(2302, 2100, 0).AddTileObject = function(s, o) assert(o:getSquare() == s, "the barbecue stands here") end
    npc.body.inventory:put(newFood("Apple", 0.4))
    Kit.giveSoup(npc)
    pockets.AddItem = real
    assert(sprite == "appliances_cooking_01_35" and #fires == 1, "a barbecue on charcoal")
    assert(until_(2000, function() return eaten end) and npc.body.inventory:count("Apple") == 1 and heard("cooked PotOfSoup"), "soup, not the apple: " .. npc.state)
    square(2302, 2100, 0).things = nil

    -- what it takes along for that
    npc = cook(2300, 2100, {})
    local body = npc.body
    local function judged(item) return Kit.judge(body, item, K.Loot.stock(body)) end
    local log = wood(40)
    body.inventory:put(matches)
    assert(judged(log) == false, "no wood without anything to cook")
    body.inventory:Remove(matches)
    assert(judged(lentils()) == "food" and judged(newMeat("Trout", 0.4)) == false and judged(log) == false, "beans; no raw fish without a light, no wood without anything to cook")
    body.inventory:put(lentils()) body.inventory:put(beans())
    assert(judged(lentils()) == nil and judged(kettle(0)) == "vessel", "no more of it without a pot")
    body.inventory:put(kettle(0))
    assert(judged(lentils()) == "food" and judged(log) == false, "now more")
    body.inventory:put(matches)
    assert(judged(newMeat("Trout", 0.4)) == "food" and judged(log) == "tinder", "and wood, and fish")
    body.inventory:put(log) body.inventory:put(newTool("UnusableWood", "wood", { burns = 40, wood = true }))
    local stock = K.Loot.stock(body)
    assert(stock.burn == 80 and stock.tinder == 0 and judged(log) == false, "wood enough")
    local plank = newWeapon("Plank", 0.5)
    plank.burns, plank.wood = 100, true
    body.inventory:put(plank)
    assert(K.Loot.stock(body).burn == 80, "a plank is a weapon")
end
fires = {}
-- what it takes along for all this
do
    npc = cook(2230, 2100, {})
    local body = npc.body
    local stock = K.Loot.stock(body)
    local function judged(item) local kind, _, why = Kit.judge(body, item, stock) return kind, why end
    assert(judged(newTool("TinOpener", "opener")) == "tool" and judged(newTin("TinnedBeans")) == "food", "an opener, a can")
    assert(judged(matches) == "tool" and judged(newTool("WaterPurificationTablets", "tablets")) == "tool", "a light, tablets")
    assert(judged(newVessel("Pot", 1.5, 0, nil, true, 0.8)) == "vessel" and judged(newVessel("WaterBottle", 1, 0)) == "vessel", "a pot, a bottle")
    assert(judged(newVessel("Bucket", 10, 0, nil, true, 1)) == false and judged(paper()) == false, "no bucket, no paper without a light")
    for _, item in ipairs({ newTool("TinOpener", "opener"), matches, newVessel("Pot", 1.5, 0, nil, true, 0.8), newVessel("WaterBottle", 1, 0) }) do body.inventory:put(item) end
    stock = K.Loot.stock(body)
    assert(judged(newTool("TinOpener", "opener")) == false and judged(newVessel("Pot", 1.5, 0, nil, true, 0.8)) == nil and judged(paper()) == "tinder", "one of each, and paper")
    assert(judged(newVessel("Mug", 0.3, 0)) == false, "no mugs")
    stock.food = 3
    assert(judged(newTin("TinnedBeans")) == nil, "cans enough")
end
-- sizing up: what it can take
local T = K.Tactics
local function near(a, b) return math.abs(a - b) < 0.05 end
local function fresh(year, trade)
    force, crowd, zombie, share, doorAt, inside, doorShut, company, health = nil, nil, nil, nil, nil, nil, nil, nil, 100
    K.npcs, live = {}, {}
    player.x, player.y = 1300, 1300
    npc = spawnFree(square(1300, 1300, 0))
    npc.past, npc.body.hand = { year = year or "steady", trade = trade or "cook" }, bat
    tick(2)
end
local function many(count, sprints, away, after)
    zombie, crowd = newZombie(npc.body.x + (away or 5), npc.body.y), count
    zombie.speed, zombie.sprints, zombie.tough = 0.03, sprints, true
    if after ~= false then zombie.after = npc.body end
end
fresh()
assert(near(T.limit(npc), 4), "somebody common: " .. T.limit(npc))
npc.past.age = 20
assert(near(T.limit(npc), 4.32) and T.describe(npc):find("20 years old", 1, true), "the young think too much of themselves: " .. T.limit(npc))
npc.past.age = 62
assert(near(T.limit(npc), 3.68), "the old do not")
npc.past.age = 30
assert(near(T.limit(npc), 4) and not T.describe(npc):find("years old", 1, true), "nothing to say")
npc.past.age, npc.body.hand = nil, nil
assert(near(T.limit(npc), 2.8), "with bare hands: " .. T.limit(npc))
npc.body.inventory:put(newWeapon("Axe", 1.17))
assert(near(T.limit(npc), 4), "one on the belt counts")
npc.body.hand, health = bat, 50
assert(near(T.limit(npc), 2.8), "hurt: " .. T.limit(npc))
health, npc.body.stats.ENDURANCE = 100, 0.2
assert(near(T.limit(npc), 3.28), "out of breath: " .. T.limit(npc))
npc.body.stats.ENDURANCE, force = 1, 0.5
local minds = T.limit(npc)
npc.past.year = "bare"
assert(near(minds, 3.2) and T.limit(npc) > minds and T.describe(npc):find("it will do", 1, true), "one new to this takes no notice: " .. T.limit(npc))
npc.past.lesson = -0.08
assert(T.limit(npc) < minds, "until it has paid for it: " .. T.limit(npc))
force, npc.past = nil, { year = "hard", trade = "cook", lesson = 0.12 }
npc.body.levels.Blunt = 10
assert(T.limit(npc) == T.MOST and T.MOST < 4.5, "three sprinters are too many for anybody: " .. T.limit(npc))
force, health, npc.body.hand, npc.body.inventory = 0.1, 20, nil, newInventory()
assert(T.limit(npc) == T.LEAST and T.LEAST > 1.5, "and one is for nobody")
-- the same two sprinters: met with a bat, run from with bare hands; both say what they reckoned with
fresh()
many(2, true)
tick(4)
assert(npc.state == "ready" and told():find("sizing it up: 2 of them, 2 fast, that makes 3.0; I can take 4.0", 1, true), "with a bat: " .. npc.state)
fresh()
npc.body.hand = nil
many(2, true)
tick(4)
assert(npc.state == "fleeing" and told():find("2 of them fast; I can take 2.8", 1, true), "with bare hands: " .. npc.state)
-- those that have not noticed it: one is attacked, three are not; where all sprint two are not either
local function idle(count, set)
    fresh()
    if set then set() end
    company = count
    many(1, false, 5, false)
    zombie.speed = 0
    local x = npc.body.x
    tick(8)
    return npc.letBe ~= nil and not npc.fighting and npc.body.x < x and npc.state == "moving away"
end
assert(not idle(2) and npc.fighting, "two are a fight: " .. npc.state)
assert(idle(3) and told():find("I let them be: 3 together, that makes 3.0, and I begin nothing above 2.8", 1, true), "three are not: " .. npc.state)
assert(npc.fears and near(npc.fears[1].x, zombie.x), "and it does not come back soon")
zombie.after, zombie.speed, company = npc.body, 0.03, 1
tick(4)
assert(npc.fighting and not npc.letBe, "one that has noticed it is fought: " .. npc.state)
assert(idle(2, function() share = 1 end), "two that would sprint: " .. npc.state)
assert(not idle(1, function() share = 1 end) and npc.fighting, "one that would")
assert(idle(1, function() health = 60 end) and told():find("I let them be: health 60", 1, true), "not even one when hurt: " .. npc.state)
assert(not idle(3, function() npc.past.year = "hard" npc.past.lesson = 0.12 end), "somebody sure of itself takes on three")
-- with somebody after it already it is no longer a matter of choice
fresh()
sieger, company = newZombie(1306, 1300.5), 3
many(1, false, 5, false)
zombie.speed = 0
tick(4)
assert(not npc.letBe, "the fight is on")
sieger = nil
-- five that have not noticed it: away on tiptoe; with one of them right there, or on its way somewhere, it runs
local function unseen(away, order)
    fresh()
    company, npc.order = 5, order or npc.order
    many(5, false, away, false)
    zombie.speed = 0
    tick(6)
    return npc.state
end
assert(unseen(5) == "moving away" and not npc.fighting and not npc.body.running, "quietly away: " .. npc.state)
assert(unseen(2) == "fleeing", "too close for that: " .. npc.state)
assert(unseen(5, { kind = "go", x = 1310, y = 1300, z = 0 }) == "fleeing", "on its way: " .. npc.state)
fresh()
npc.order = { kind = "hold", strict = true }
company = 3
many(1, false, 5, false)
local stood = npc.body.x
tick(40)
assert(npc.body.x == stood and not npc.fighting, "told to stay it stays")
-- a doorway: goes there, holds it, is not drawn out of it
fresh("hard")
doorAt = { 1297, 1300 }
many(3, true, 9)
zombie.speed = 0.02
tick(4)
assert(npc.state == "to the doorway" and npc.body.running and npc.fighting.flights == 0, "goes to the doorway: " .. npc.state)
for _ = 1, 80 do if npc.fighting.hold and npc.fighting.hold.there then break end tick(1) end
tick(4)
assert(npc.state == "holding the doorway" and npc.body.aim and not npc.body.running, "holds it: " .. npc.state)
local post, farthest = npc.fighting.hold.x, 0
attacks, steps, zombie.speed = 0, 0, 0.06
for _ = 1, 400 do
    tick(1)
    farthest = math.max(farthest, math.abs(npc.body.x - post))
end
assert(attacks >= 5 and npc.fighting.hold and npc.fighting.flights == 0, "fights there: " .. attacks .. ", " .. npc.state)
assert(farthest < 0.8 and steps > 0, "and keeps its place: " .. farthest .. ", steps " .. steps)
assert(T.describe(npc):find("doorway 1297,1300", 1, true), "the window shows it")
-- shoved out a little it goes back
zombie.x, zombie.speed = npc.body.x + 5, 0
npc.body.x = post - 0.7
tick(40)
assert(math.abs(npc.body.x - post) < 0.4, "back to its place: " .. npc.body.x - post)
-- they are in: away from there, and not back at once
inside, doorsSought = 3, 0
tick(6)
assert(npc.state == "fleeing" and not npc.fighting.hold and told():find("leaving the doorway: 3 are on this side of it; held it for", 1, true), "leaves it: " .. npc.state)
tick(40)
assert(doorsSought == 0, "does not look for the next one at once")
-- two inside are borne for a moment only
local function holding(count, sprints, year)
    fresh(year or "hard")
    doorAt = { 1300, 1300 }
    many(count, sprints, 4)
    zombie.speed = 0
    tick(8)
    return npc.fighting ~= nil and npc.fighting.hold ~= nil and npc.fighting.hold.there ~= nil
end
assert(holding(3, true), "stands in it already: " .. npc.state)
inside = 2
tick(20)
assert(npc.fighting.hold, "two for a moment")
tick(60)
assert(not npc.fighting.hold, "but not for long")
for what, set in pairs({ ["my weapon is gone"] = function() npc.body.hand = nil end, ["health 40"] = function() health = 40 end, ["my arms are done"] = function() force = 0.2 end,
        ["too many even here"] = function() crowd = 9 end, ["I am out of it"] = function() npc.body.x = npc.body.x - 3 end }) do
    assert(holding(3, true), "holds: " .. npc.state)
    set()
    tick(4)
    assert(not npc.fighting.hold and told():find(what, 1, true), "leaves it: " .. what)
end
health, force = 100, nil
-- nobody comes any more: the fight is over
assert(holding(3, true), "holds")
zombie = nil
tick(60)
assert(npc.fighting and npc.fighting.hold, "waits a little")
tick(120)
assert(not npc.fighting and told():find("nobody is after me any more", 1, true), "and is done: " .. npc.state)
-- one lying there waits while others stand
assert(holding(3, true), "holds")
local standing = KinNative.standing
KinNative.standing = function() return 1 end
zombie.x, zombie.down, attacks = npc.body.x + 0.5, true, 0
tick(20)
assert(attacks == 0 and npc.state == "holding the doorway", "not the one on the ground: " .. npc.state)
KinNative.standing = standing
tick(20)
assert(attacks > 0, "then that one: " .. npc.state)
assert(holding(3, true), "holds")
tick(300)
assert(npc.fighting.hold, "they may still come")
tick(120)
assert(not npc.fighting.hold and told():find("they do not come through here", 1, true), "but not for ever: " .. npc.state)
-- how many: more with a way out behind it
assert(holding(5, true), "five with a way out: " .. npc.state)
local function shut(count) doorShut = nil local held = nil fresh("hard") doorShut, doorAt = true, { 1300, 1300 } many(count, true, 4) zombie.speed = 0 tick(8) held = npc.fighting.hold return held ~= nil end
assert(not shut(5) and npc.state == "fleeing" and told():find("no way out behind it, and 7.5 of them", 1, true), "not without one: " .. npc.state)
assert(shut(3) and told():find("but there is no way out behind it", 1, true), "three without one")
assert(not holding(2, false), "two ordinary ones need no doorway")
-- who does not know it runs; nor does it with weak arms, or when told to stay
doorsSought = 0
assert(not holding(3, true, "steady") and npc.state == "fleeing" and doorsSought == 0, "one that does not know: " .. npc.state)
T.teach(npc)
tick(25)
assert(npc.fighting.hold and told():find("I stop running and go to the doorway", 1, true), "in the middle of a flight: " .. npc.state)
fresh(nil, "police")
assert(T.knows(npc), "a police officer knows")
fresh("hard")
doorAt, npc.order = { 1300, 1300 }, { kind = "hold", strict = true }
many(3, true, 4)
tick(4)
assert(not npc.fighting.hold, "told to stay")
doorsSought = 0
fresh("hard")
doorAt, force = { 1300, 1300 }, 0.4
many(3, true, 4)
tick(4)
assert(not npc.fighting.hold and told():find("I would hold a doorway, but: weak arms", 1, true), "with weak arms")
for _, set in ipairs({ function() npc.rings = "1,1" end, function() npc.mending = {} end }) do
    fresh("hard")
    doorAt = { 1300, 1300 }
    many(3, true, 4)
    npc.fighting = { since = now, hits = 0, swings = 0 }
    set()
    assert(T.seek(npc, now, {}, 3, 3) == false and doorsSought == 0, "not with an alarm, nor in the middle of a bandage")
end
-- one gets there first
fresh("hard")
doorAt = { 1290, 1300 }
many(3, true, 3)
zombie.speed = 0.3
tick(26)
assert(not npc.fighting.hold and told():find("not to the doorway: one is", 1, true), "one at its heels: " .. npc.state)
-- what it learns from it
fresh("bare")
many(2, true, 3)
tick(20)
assert(npc.fighting, "a fight")
health = 78
for _ = 1, 200 do if attacks > 0 and landed > npc.fighting.hits then break end tick(1) end
zombie = nil
tick(4)
assert(not npc.fighting and near(npc.past.lesson, -0.08) and npc.past.doorway and told():find("it cost 22 health: that was dear", 1, true), "dear: " .. tostring(npc.past.lesson))
fresh()
many(2, true, 3)
zombie.tough = nil
for _ = 1, 400 do if not zombie then break end tick(1) end
tick(4)
assert(not zombie and not npc.fighting and near(npc.past.lesson or 0, 0.04) and not npc.past.doorway, "well done: " .. tostring(npc.past.lesson))
fresh()
many(1, false, 3)
zombie.tough = nil
for _ = 1, 400 do if not zombie then break end tick(1) end
tick(4)
assert(not zombie and npc.past.lesson == nil, "one alone teaches nothing")
fresh()
-- 0.0.31. One that is thrown down is not hit until it lies there (seen in game: a blow into the air after every shove)
local function L31(item, own) return K.Loot.weaponValue(item, own and npc.body or nil) end
local function thrown(gap, more)
    fresh()
    zombie, hows, steps = newZombie(npc.body.x + gap, npc.body.y), {}, 0
    zombie.after, zombie.speed, zombie.falls = npc.body, 0, true
    for k, v in pairs(more or {}) do zombie[k] = v end
    now = now + 5000
end
thrown(1.2, { fallTicks = 60, tough = true })
tick(50)
assert(zombie.falls and attacks and not hows.weapon and not hows.shove and not hows.stomp, "no blow at one that falls")
assert(told():find("it falls: I wait until it lies there", 1, true) and npc.body.aim, "says so, with the weapon up")
assert(steps > 0 and zombie.x - npc.body.x < 0.6 and zombie.x - npc.body.x > 0.3, "and is over its head already: " .. zombie.x - npc.body.x)
tick(60)
assert(zombie.down and (hows.stomp or 0) >= 1, "then the foot")
-- with a second one close: no step towards it
thrown(1.2, { tough = true })
crowd = 2
local standing2, arms2 = KinNative.standing, KinNative.arms
KinNative.standing = function() return 2 end
tick(20)
assert(zombie.x - npc.body.x > 1.15 and not hows.weapon, "keeps where it is with others about: " .. zombie.x - npc.body.x)
KinNative.arms = function() return "recovering" end
tick(20)
assert(zombie.x - npc.body.x > 1.4, "or makes room: " .. zombie.x - npc.body.x)
KinNative.standing, KinNative.arms, crowd = standing2, arms2, nil
-- one farther off is not awaited, it does not come now
thrown(3.2, { tough = true })
tick(5)
assert(npc.state == "closing in", "goes there meanwhile: " .. npc.state)
-- and one that never lands is hit in the end
thrown(1, { tough = true })
endless = true
tick(80)
assert(not hows.weapon and not hows.shove, "five seconds are given to it")
tick(60)
assert((hows.weapon or 0) + (hows.shove or 0) >= 1, "not more")
endless = nil
-- on the run: one that falls holds nobody
fresh()
many(5, false, 0.9)
zombie.speed, zombie.falls, hows, blocked = 0, true, {}, true
tick(60)
assert(npc.fighting.fleeing and not npc.fighting.breaking and not hows.shove, "no shove at one that falls: " .. npc.state)
zombie.falls = nil
tick(60)
assert(hows.shove, "but at one that stands")
blocked = false

-- out of sight for a moment is not gone; dead is
fresh()
many(1, false, 2)
zombie.speed = 0
tick(6)
local fight = npc.fighting
assert(fight, "a fight")
zombie.hidden = true
tick(15)
assert(npc.fighting == fight and npc.state == "ready" and npc.body.aim, "keeps the weapon up: " .. npc.state)
zombie.hidden = nil
tick(4)
zombie.hidden = true
tick(15)
assert(npc.fighting == fight, "counts anew")
tick(12)
assert(not npc.fighting, "not for ever: " .. npc.state)
zombie.hidden = nil
tick(6)
assert(npc.fighting, "again")
zombie = nil
tick(2)
assert(not npc.fighting, "a dead one is not waited for: " .. npc.state)

-- the weapon in the hands says nothing about how well it handles another one
fresh()
local pipe, knife = newWeapon("LeadPipe", 1.2), newWeapon("HuntingKnife", 1)
pipe.skill, knife.skill = "SmallBlunt", "SmallBlade"
npc.body.levels = { SmallBlunt = 3 }
npc.body.hand = pipe
npc.body.inventory:put(pipe)
npc.body.inventory:put(knife)
assert(near(L31(pipe), L31(pipe, true) / 2) and near(L31(knife), L31(knife, true)), "a skill is for its own kind only")
tick(60)
assert(npc.body.hand == pipe, "keeps the better one")
npc.body.levels = { SmallBlade = 9, Axe = 9 }
npc.gearAt = nil
tick(60)
assert(npc.body.hand == knife, "and changes when the other one is")
npc.body.levels = { SmallBlade = 30 }
assert(near(L31(knife, true), L31(knife) * (1 + 10 / 3)), "ten is the most")

-- a room with no way in from inside: not in at the next window of the same house (seen in game: eight windows for one parlour)
K.npcs, live, zombie, health = {}, {}, nil, 100
newHouse("S", 1400, 1400, { "shop", "parlour", "store" })
player.x, player.y = 1402, 1402
local front, side = newWindow(square(1400, 1402, 0)), nil
npc = Npc.spawn(square(1397, 1402, 0))
npc.known = { rooms = {}, searched = {}, houses = {}, been = {} }
local function wants(own, start) npc.triedWindows, npc.windowsTried, npc.deadEnds, npc.gotInto, npc.entry = nil, nil, nil, nil, nil
    npc.order = { kind = "go", x = 1407, y = 1402, z = 0, own = own, start = start } return K.Windows.begin(npc) end
assert(not wants(true, square(1402, 1402, 0)), "it has just come from there")
assert(wants(true, square(1390, 1402, 0)), "from outside it is a way in")
assert(wants(nil, square(1402, 1402, 0)), "and the player knows what he wants")
side = newWindow(square(1405, 1402, 0))
assert(wants(true, square(1402, 1402, 0)) and npc.entry.window == side, "one right into it is good")
square(1400, 1402, 0).window, square(1405, 1402, 0).window = nil, nil
-- then only that room is left out, not the whole house
npc.entry, npc.order, npc.body.x, npc.lootAt = nil, { kind = "hold" }, 1397.5, nil
npc.heading = { room = "Shall", house = "S", x = 1407, y = 1402, from = square(1402, 1402, 0) }
tick(3)
assert(npc.known.rooms.Shall and not npc.known.houses.S, "the rest of the house is still there")
npc.order, npc.known, npc.lootAt = { kind = "hold" }, { rooms = {}, searched = {}, houses = {}, been = {} }, nil
npc.heading = { room = "Shall", house = "S", x = 1407, y = 1402, from = square(1390, 1402, 0) }
tick(3)
assert(npc.known.houses.S, "one it never got into is left alone")

-- under a roof: any room will do
K.npcs, live = {}, {}
npc = spawnFree(square(1396, 1402, 0))
npc.noLoot = true
npc.order = { kind = "go", x = 1412, y = 1402, z = 0, own = true, shelter = true, start = square(1396, 1402, 0) }
for _ = 1, 200 do if npc.order.kind == "go" then tick(1) end end
assert(npc.order.kind == "hold" and npc.body.x < 1402 and npc.body:getCurrentSquare():getRoom() and told():find("inside, that will do", 1, true), "stops inside: " .. npc.body.x)

-- glass in a wound: out with it, or it bleeds for ever (seen in game: two hours, from 100 to 47)
local function cut(more)
    fresh()
    npc.noLoot = true
    local part = npc.body.parts[3]
    part.bleeds, part.glass, pulledBare = 10, true, nil
    for k, v in pairs(more or {}) do part[k] = v end
    for _ = 1, 3 do npc.body.inventory:put(newItem("RippedSheets", nil, 2)) end
    return part
end
local wound = cut()
for _ = 1, 200 do if wound.glass then tick(1) end end
assert(not wound.glass and pulledBare == true and not wound.wrapped, "with the fingers, before the bandage")
tick(100)
assert(wound.wrapped and told():find("pulling the glass out of Foot_R with my fingers", 1, true) and told():find("on my feet: Shoes 5/24", 1, true), "then the bandage")
wound = cut({ wrapped = true })
npc.body.inventory:put(newItem("Tweezers"))
tick(300)
assert(not wound.glass and pulledBare == false and wound.wrapped, "off with the bandage, out with the glass, on with a new one")
wound = cut()
many(5, false, 11)
zombie.speed = 0
tick(10)
assert(npc.fighting and npc.fighting.fleeing, "runs: " .. npc.state)
tick(120)
assert(wound.glass, "no time for that on the run")
-- off the broken glass on the floor first, when the shoes are gone
local function shards(on) for x = 1299, 1301 do for y = 1299, 1301 do square(x, y, 0).shards = on end end end
shards(true)
wound = cut()
for _ = 1, 60 do if not npc.mending then tick(1) end end
assert(npc.body.x == 1300.5 and npc.mending, "good shoes do not mind")
for _, how in ipairs({ "barefoot", "tatters" }) do
    if how == "barefoot" then barefoot = true else tatters = true end
    wound = cut()
    for _ = 1, 60 do if not npc.mending then tick(1) end end
    assert(npc.mending and not npc.body:getCurrentSquare().shards, how .. ": goes off it first")
    tick(300)
    assert(wound.wrapped and not wound.glass, how .. ": and then sees to it")
    barefoot, tatters = nil, nil
end
shards(nil)

-- no thirst left when the last sip is down: nothing to complain about
fresh()
seen = K.Journal.problems
npc.body.stats.THIRST = 0.3
local flask = newDrink("CanteenMilitary", 1, "water")
npc.body.inventory:put(flask)
npc.noLoot = true
for _ = 1, 400 do if not npc.need then tick(1) end end
assert(npc.need and npc.need.kind == "drink", "drinks")
npc.need.before = 0
tick(200)
assert(K.Journal.problems == seen and told():find("no thirst any more", 1, true), "a false alarm")

-- the last sip went down while it took the bottle out
fresh()
seen, npc.body.stats.THIRST, npc.noLoot = K.Journal.problems, 0.3, true
local dregs = newDrink("CanteenMilitary", 1, "water")
npc.body.inventory:put(dregs)
for _ = 1, 400 do if not npc.need then tick(1) end end
assert(npc.need and npc.need.kind == "drink", "drinks")
npc.need.before = 0.1
dregs:getFluidContainer():set(0)
npc.body.stats.THIRST = 0.25
tick(200)
assert(K.Journal.problems == seen and told():find("the bottle is empty by now", 1, true), "no fault of ours")

-- without shoes: glass on the way is picked up, not walked over (seen in game, 0.0.32: 26 times into the same shards)
local function across(how, hunted)
    fresh()
    if hunted then
        zombie = newZombie(1293, 1300.5)
        zombie.after, zombie.speed = npc.body, 0
    end
    npc.noLoot, picked, stepped = true, 0, 0
    tatters = how == "tatters" or nil
    for y = 1296, 1304 do square(1303, y, 0).shards = true end
    npc.order = { kind = "go", x = 1306, y = 1300, z = 0 }
    for _ = 1, 900 do
        if npc.order.kind == "go" then tick(1) end
        if npc.body:getCurrentSquare().shards then stepped = stepped + 1 end
    end
    for y = 1296, 1304 do square(1303, y, 0).shards = nil end
end
across("good")
assert(picked == 0 and stepped > 0 and npc.order.kind == "hold", "good shoes do not mind")
across("tatters")
assert(picked == 1 and stepped == 0 and npc.order.kind == "hold" and npc.body.x > 1305.5, "clears the way and goes on: " .. picked .. " " .. stepped .. " " .. npc.state)
assert(npc.body.inventory:count("BrokenGlass") == 0 and told():find("picked up the broken glass on my way at 1303,1300", 1, true), "and does not carry it about")
across("tatters", true)
assert(picked == 0, "no kneeling down with one after it")
fumbles, seen = true, K.Journal.problems
across("tatters")
assert(K.Journal.problems > seen and told():find("I cannot get the broken glass out of my way", 1, true), "says so when it cannot")
assert(K.Loot.describe(npc):find("lacking.*shoes"), "wants shoes: " .. K.Loot.describe(npc))
fumbles, tatters = nil, nil

-- and it looks for other shoes, on the dead, too, whom it has searched before
local function shoes(kind, left)
    local o = newThing(kind, "Clothing", { getBodyLocation = "shoes", getConditionMax = 24 })
    o.getCondition = function() return left end
    return o
end
fresh()
square(1302, 1300, 0).corpses, square(1300, 1300, 0).floor = nil, nil
local ruined1, trainers = shoes("Shoes_Black", 24), shoes("Shoes_TrainerTINT", 20)
local dead = newContainer(square(1302, 1300, 0), "inventoryfemale", { shoes("Shoes_Brown", 2), trainers }, true)
npc.body.shoes, npc.body.clothing[ruined1] = ruined1, true
npc.body.inventory:put(ruined1)
tick(600)
assert(dead:contains(trainers) and told():find("my shoes will do", 1, true), "takes no shoes without need")
ruined1.getCondition = function() return 0 end
npc.lootAt = nil
tick(900)
story = told()
assert(npc.body.shoes == trainers and dead:count("Shoes_Brown") == 1, "changes into the good ones")
assert(story:find("off the dead if need be", 1, true) and story:find("mine are done for", 1, true) and story:find("the old ones were done for", 1, true), "tells it")
assert(not npc.body.inventory:contains(ruined1), "leaves the old ones there")
square(1302, 1300, 0).corpses = nil

-- at a window with glass under it: not in such shoes
K.npcs, live = {}, {}
player.x, player.y, tatters = 62, 402, true
npc = Npc.spawn(square(62, 402, 0))
npc.noLoot = true
npc.body.inventory:put(newWeapon("BaseballBat", 1))
tick(3)
square(60, 402, 0).window.smashed, square(60, 402, 0).shards = true, true
zombie = newZombie(59.6, 402.5)
zombie.after, zombie.speed, zombie.sill, attacks = npc.body, 0, square(60, 402, 0), 0
tick(100)
assert(attacks == 0 and npc.body.x > 61 and told():find("there is glass on the floor", 1, true), "waits inside: " .. npc.state .. " " .. attacks)
square(60, 402, 0).shards, tatters = nil, nil
tick(100)
assert(attacks > 0, "without glass there it goes to the window")
zombie = nil

-- looting as a player does. A row of cupboards: it stands once, looks into all of them, takes all it wants in one go
local function row(id, x, y, names)
    K.npcs, live = {}, {}
    newHouse(id, x, y, names or { "kitchen" })
    player.x, player.y = x + 2, y + 2
    npc = Npc.spawn(square(x, y + 4, 0))
    npc.body.inventory:put(newWeapon("BaseballBat", 1))
    grips = 0
end
local function untilTrue(most, f)
    for i = 1, most do
        if f() then return i end
        tick(1)
    end
    return most + 1
end
row("L1", 1400, 1400)
local bare = {}
for i = 0, 2 do
    square(1400 + i, 1400, 0).taken = true
    bare[i] = newContainer(square(1400 + i, 1400, 0), "counter", {})
end
bare[1].creaks, played = "CupboardOpen", {}
local hum = npc.body.playSound
local creaks = 0
npc.body.playSound = function(s, name) if name == "CupboardOpen" then creaks = creaks + 1 end return hum(s, name) end
local larder = newContainer(square(1402, 1400, 0), "counter", { newFood("Crisps", 0.1), newFood("Bread", 0.1), newFood("Jam", 0.1), newThing("Spoon", "InventoryItem", {}) })
local stood = {}
local spent = untilTrue(400, function()
    local at = npc.body:getCurrentSquare()
    if npc.state == "searching" then stood[at:getX() .. "," .. at:getY()] = true end
    return larder:count("Jam") == 0 and larder.explored
end)
local places = 0
for _ in pairs(stood) do places = places + 1 end
assert(places == 1 and bare[0].explored and bare[1].explored and bare[2].explored, "one place to stand for all four: " .. places)
assert(grips == 1 and larder:count("Crisps") == 0 and larder:count("Bread") == 0 and larder:count("Spoon") == 1, "in one go: " .. grips)
assert(creaks <= 1 and spent < 120, "a glance is enough for what is empty: " .. spent)
for i = 0, 2 do square(1400 + i, 1400, 0).taken = nil end

-- no more in one go than fits: the weight of what it already has in the hand counts
row("L2", 1410, 1400)
npc.body.load = 9.5
local bricks = {}
for i = 1, 6 do bricks[i] = newFood("Ham", 0.05, { getActualWeight = 1 }) end
local fridge = newContainer(square(1412, 1402, 0), "fridge", bricks)
untilTrue(300, function() return grips == 1 end)
assert(fridge:count("Ham") == 4, "two in one go, a third would be too heavy: " .. fridge:count("Ham"))
npc.body.load = 11.5
tick(200)
assert(fridge:count("Ham") == 4 and told():find("too heavy for me now", 1, true), "and leaves the rest: " .. fridge:count("Ham"))

-- cotton only for as many rags as it lacks, counted by what it has already taken
row("L3", 1420, 1400)
local shirts = {}
for i = 1, 8 do shirts[i] = newItem("Tshirt", "Clothing", nil, "cotton", 4) end
local rail = newContainer(square(1422, 1402, 0), "wardrobe", shirts)
untilTrue(300, function() return grips == 1 end)
assert(rail:count("Tshirt") == 5 and grips == 1, "three shirts make the bandages it wants: " .. rail:count("Tshirt") .. " " .. grips)

-- on its way to another room it sees what is in reach, stops for what it can use and then goes on
row("L4", 1430, 1400, { "parlour", "store" })
local shelf = newContainer(square(1434, 1402, 0), "shelves", { newDrink("WaterBottle", 1, "water") })
local dull = newContainer(square(1432, 1402, 0), "shelves", { newThing("Spoon", "InventoryItem", {}) })
local goalBox = newContainer(square(1438, 1402, 0), "crate", {})
npc.body.x, npc.body.y = 1430.5, 1402.5
npc.order = { kind = "go", x = 1437, y = 1402, z = 0, own = true, start = square(1430, 1402, 0) }
npc.heading = { room = "none", house = "L4", x = 1437, y = 1402, from = square(1430, 1402, 0) }
untilTrue(300, function() return npc.body.inventory:count("WaterBottle") == 1 end)
story = told()
assert(shelf.explored and shelf:count("WaterBottle") == 0 and story:find("on my way: there is WaterBottle in shelves", 1, true), "stops for the water")
assert(dull.explored and not story:find("on my way: there is Spoon", 1, true) and story:find("searched shelves at 1432,1402,0: took 0", 1, true), "but not for a spoon")
untilTrue(400, function() return goalBox.explored end)
assert(goalBox.explored, "and goes on")

-- sent by the player it does not stop for anything
row("L5", 1450, 1400, { "parlour", "store" })
local bait = newContainer(square(1454, 1402, 0), "shelves", { newDrink("WaterBottle", 1, "water") })
npc.body.x, npc.body.y = 1450.5, 1402.5
Npc.go(npc, square(1458, 1402, 0))
untilTrue(300, function() return npc.order.kind == "hold" end)
assert(npc.body.x > 1457 and not bait.explored, "an order is an order")

-- two of them do not reach into the same place: one takes, the other looks elsewhere
row("L6", 1470, 1400)
local shared = newContainer(square(1472, 1402, 0), "shelves", { newFood("Crisps", 0.1), newFood("Bread", 0.1) })
local mate = Npc.spawn(square(1474, 1404, 0))
mate.body.inventory:put(newWeapon("BaseballBat", 1))
seen = K.Journal.problems
local both = 0
for _ = 1, 300 do
    tick(1)
    if npc.loot and mate.loot and npc.loot.place and mate.loot.place and npc.loot.place.container == mate.loot.place.container then both = both + 1 end
end
assert(shared.explored and both == 0 and shared:count("Crisps") + shared:count("Bread") == 0 and K.Journal.problems == seen, "one at a time: " .. both)

-- what somebody else takes while it is looking is gone, and that is no mishap
row("L7", 1490, 1400)
local raided = newContainer(square(1492, 1402, 0), "shelves", { newFood("Crisps", 0.1), newFood("Bread", 0.1) })
untilTrue(200, function() return npc.gaze ~= nil end)
for _, item in ipairs(raided.secret) do raided:Remove(item) end
seen = K.Journal.problems
tick(200)
assert(raided.explored and K.Journal.problems == seen and not npc.loot, "somebody was faster: " .. npc.state)

-- what somebody else has the hands in is left alone, also when he set out for the cupboard next to it
row("L8", 1510, 1400)
local his = newContainer(square(1512, 1402, 0), "shelves", { newFood("Crisps", 0.1) })
mate = Npc.spawn(square(1514, 1404, 0))
mate.nextThink = 1e15
mate.loot = { place = { container = his }, container = {}, name = "a cupboard", square = square(1514, 1404, 0) }
npc.body.x, npc.body.y = 1511.5, 1402.5
tick(150)
assert(his:count("Crisps") == 1 or not his.explored, "his hands are in there")
assert(npc.body.x < 1511, "it goes elsewhere: " .. npc.state)

-- a glance cut short does not count; and doors are heard when it stands there
row("L9", 1530, 1400)
local full = {}
for n = 1, 20 do full[n] = newThing("Spoon", "InventoryItem", {}) end
local deep = newContainer(square(1532, 1402, 0), "shelves", full)
deep.creaks, creaks = "CupboardOpen", 0
npc.body.playSound = function(s, name) if name == "CupboardOpen" then creaks = creaks + 1 end return hum(s, name) end
npc.body.x, npc.body.y = 1531.5, 1402.5
untilTrue(100, function() return npc.gaze ~= nil end)
assert(npc.gaze and npc.state == "searching" and creaks == 1, "opens it: " .. creaks)
Npc.go(npc, square(1534, 1404, 0))
tick(4)
assert(npc.gaze == nil, "called away")
npc.order.strict = true
npc.body.x, npc.body.y = 1534.5, 1404.5
tick(20)
assert(not told():find("searched shelves at 1532,1402,0", 1, true), "it has not seen all of it")
npc.order, npc.lootAt = { kind = "hold" }, nil
tick(200)
assert(told():find("searched shelves at 1532,1402,0: took 0, left 20", 1, true), "but then it has")
row("L11", 1570, 1400, { "parlour", "store" })
local rushed = {}
for n = 1, 20 do rushed[n] = newThing("Spoon", "InventoryItem", {}) end
local passed = newContainer(square(1573, 1402, 0), "shelves", rushed)
npc.body.x, npc.body.y = 1570.5, 1402.5
npc.order = { kind = "go", x = 1578, y = 1402, z = 0, own = true, start = square(1570, 1402, 0) }
npc.heading = { room = "none", house = "L11", x = 1578, y = 1402, from = square(1570, 1402, 0) }
untilTrue(300, function() return npc.order.kind == "hold" end)
assert(passed.explored and not told():find("searched shelves at 1573,1402,0", 1, true), "too much in it to see it all in passing")

-- seen while still walking that there is nothing in it: straight on to the next, and never looks while the feet still go
row("L10", 1550, 1400)
local near1, far1 = newContainer(square(1552, 1402, 0), "crate", {}), newContainer(square(1554, 1401, 0), "crate", {})
newContainer(square(1554, 1402, 0), "crate", {})
newContainer(square(1554, 1403, 0), "crate", {})
npc.body.x, npc.body.y = 1550.5, 1402.5
local slides = 0
untilTrue(120, function()
    if npc.state == "searching" and npc.gaze and npc.action and ISTimedActionQueue.hasAction(npc.action) then slides = slides + 1 end
    return false
end)
assert(near1.explored and far1.explored and slides == 0, "both: " .. slides)
assert(not told():find("searching: crate at 1552,1402", 1, true), "does not stop at the empty one")

-- nothing to look for: what it does to pass the time goes on
fresh()
local pastime = { character = npc.body, ticks = 1000, perform = function() end }
npc.known = { searched = {}, rooms = {}, houses = {}, been = {} }
square(1300, 1300, 0).floor = nil
tick(100)
ISTimedActionQueue.clear(npc.body)
npc.action, npc.lootAt = pastime, nil
ISTimedActionQueue.add(pastime)
K.Loot.think(npc, npc.lootNow + 100000, { busy = function() return true end, halt = function() error("broken off") end, setAim = function() end,
    settling = function() return false end, setState = function() end, start = function() end, goTo = function() return false end })
assert(npc.lootAt, "has looked around")

-- one on the ground: now the foot, now the weapon, as the dice fall; and after two blows they fall anew
local fair = ZombRand
local function finishing(roll, condition)
    fresh()
    local thrown = {}
    ZombRand = function(a, b)
        if a ~= 100 or b then return fair(a, b) end
        table.insert(thrown, roll)
        return roll
    end
    local club = newWeapon("Club", 1, { getCondition = condition or 10, getConditionMax = 10 })
    npc.body.hand, npc.noLoot = club, true
    zombie, hows = newZombie(npc.body.x + 1.1, npc.body.y), {}
    zombie.down = true
    now = now + 5000
    for _ = 1, 400 do if zombie then tick(1) end end
    ZombRand = fair
    return #thrown
end
local throws = finishing(20)
assert(zombie == nil and hows.stomp and not hows.weapon and throws == math.ceil(hows.stomp / 2), "the foot: " .. throws .. " " .. tostring(hows.stomp))
throws = finishing(70)
assert(zombie == nil and hows.weapon and not hows.stomp, "the weapon")
assert(told():find("with the weapon this time: nobody else is close", 1, true), "says so")
finishing(70, 3)
assert(zombie == nil and hows.stomp and not hows.weapon, "a worn weapon is spared more often")
finishing(90, 3)
assert(zombie == nil and hows.weapon and not hows.stomp, "but not always")

-- a tablet is for one litre: two for a pot of 1.5 l, and that is no mishap (seen in game, 0.0.34)
npc = cook(2130, 2100, { newVessel("Pot", 1.5, 1.5, true, true), newTool("WaterPurificationTablets", "tablets") })
npc.body.stats.THIRST, tablets, seen = 0.1, 0, K.Journal.problems
tick(600)
story = told()
assert(tablets == 2 and K.Journal.problems == seen, "two tablets: " .. tablets)
assert(story:find("0.5 l of it are still dirty", 1, true), "tells what is left")

-- after a flight: not back along its own track, and first its breath
fresh()
npc.fighting = { trail = { { x = 1320, y = 1300 }, { x = 1310, y = 1300 }, { x = 1303, y = 1300 } } }
npc.lootNow = now
K.Loot.escaped(npc, now)
npc.fighting = nil
assert(K.Loot.feared(npc, square(1318, 1302, 0)) and K.Loot.feared(npc, square(1340, 1300, 0)), "not to them, and not through them")
assert(not K.Loot.feared(npc, square(1300, 1330, 0)) and not K.Loot.feared(npc, square(1290, 1300, 0)) and not K.Loot.feared(npc, square(1302, 1301, 0)), "elsewhere it may")
npc.lootNow = now + K.Loot.FEAR_MS + 1
assert(not K.Loot.feared(npc, square(1318, 1302, 0)), "and not for ever")
newHouse("R1", 1290, 1310, { "kitchen" })
local function setsOut(breath)
    fresh()
    npc.body.inventory:put(newWeapon("BaseballBat", 1))
    npc.known = { searched = {}, rooms = {}, houses = {}, been = {} }
    K.Npc.rest(npc)
    npc.heading, npc.gearAt, npc.ranAt = nil, nil, assert(npc.lootNow)
    for _ = 1, 60 do
        npc.body.stats.ENDURANCE = breath
        tick(1)
        if npc.heading then return true end
    end
    return false
end
assert(setsOut(1), "with its breath it goes on")
assert(not setsOut(0.78) and told():find("I have run, breath 0.78: first I get it back", 1, true), "without it waits")

-- the track of a real flight
chased(3, true)
assert(npc.state == "fleeing", "runs: " .. npc.state)
npc.noLoot = true
local ran = 0
for _ = 1, 600 do
    if npc.fighting then tick(1) end
    ran = math.max(ran, math.abs(npc.body.x - 1300) + math.abs(npc.body.y - 1300))
    if ran > 25 then zombie = nil end
end
local marks = 0
for _, fear in ipairs(npc.fears or {}) do if fear.track then marks = marks + 1 end end
assert(not npc.fighting and npc.ranAt and marks >= 1, "knows where it has come along: " .. marks .. " " .. ran)
crowd, zombie = nil, nil

-- paper for a fire is no reason to stop on the way
row("L12", 1590, 1400, { "parlour", "store" })
local match, sheet = newItem("Lighter", "InventoryItem"), newItem("Newspaper", "Literature")
match.uses, sheet.burns = 5, 5
npc.body.inventory:put(match)
local papers = newContainer(square(1593, 1402, 0), "shelves", { sheet })
npc.body.x, npc.body.y = 1590.5, 1402.5
npc.order = { kind = "go", x = 1598, y = 1402, z = 0, own = true, start = square(1590, 1402, 0) }
npc.heading = { room = "none", house = "L12", x = 1598, y = 1402, from = square(1590, 1402, 0) }
untilTrue(300, function() return npc.order.kind == "hold" end)
assert(papers.explored and npc.body.x > 1597 and not told():find("there is Newspaper", 1, true), "walks past it: " .. npc.body.x)
untilTrue(400, function() return papers:count("Newspaper") == 0 end)
assert(papers:count("Newspaper") == 0, "but takes it when it searches there")

-- on the road: all it needs in its bag, it stops in a house, shuts itself in, and goes on by day, rested and with nobody about
-- (a function of its own: this file has as many locals as Lua allows)
function road()
local R = K.Road
local stocked = K.Loot.stock
local function stop(id, x, y, more)
    row(id, x, y, { "parlour", "den" })
    npc.past = { trade = "cook", year = "steady", life = more }
    npc.noLoot, npc.lootAt, npc.body.back = nil, nil, newBag("Bag_Schoolbag")
    npc.body.x, npc.body.y = x + 2.5, y + 2.5
    K.Loot.stock = function(body)
        local s = stocked(body)
        s.food, s.water, s.bandage, s.best = 99, 99, 99, 99
        return s
    end
    told()
end
local function sheltered(id) local h = K.Loot.houseOf(npc.body:getCurrentSquare()) return h ~= nil and h:getIDString() == id end
assert(R.pickLife() == "wanderer", "most have no home")
local dice2 = ZombRand
ZombRand = function(n) return n - 1 end
assert(R.pickLife() == "settler", "a few have")
ZombRand = dice2

hours = 34
dawn, dusk = 6, 20
newHouse("M2", 1670, 1400, { "parlour" })
stop("M1", 1650, 1400)
square(1652, 1400, 0).room = square(1651, 1400, 0).room
local leaf, cloth = newLeaf("IsoDoor", true), newLeaf("IsoCurtain", true)
leaf.at, square(1650, 1403, 0).door = square(1650, 1403, 0), leaf
local pane = newWindow(square(1652, 1400, 0))
pane.curtain, cloth.at = cloth, square(1652, 1400, 0)
untilTrue(400, function() return not leaf.open end)
tick(4)
assert(not leaf.open and told():find("shut the door at 1650,1403", 1, true), "shuts the door behind it: " .. npc.state)
tick(300)
assert(cloth.open and sheltered("M1") and npc.known.camp.id == "M1", "looks out by day, and stays")
assert(R.describe(npc):find("stops here for another 1.0 h", 1, true), "says for how long: " .. R.describe(npc))
-- the time is up, but it is night: it draws the curtain and waits
hours = 46
npc.shutAt = nil
untilTrue(900, function() return not cloth.open end)
assert(not cloth.open, "draws the curtain at night: " .. npc.state)
untilTrue(2000, function() return npc.notYet end)
assert(sheltered("M1") and npc.notYet == "dark" and told():find("it is dark out there", 1, true), "waits for the day: " .. tostring(npc.notYet))
-- by day, but they stand about the house
hours, throng = 58, function(x) return x < 1662 and 3 or 0 end
untilTrue(2000, function() return npc.notYet ~= "dark" end)
assert(sheltered("M1") and npc.notYet == "beset", "waits for them to go: " .. tostring(npc.notYet))
throng = nil
-- out of breath
npc.body.stats.ENDURANCE = 0.6
assert(R.notYet(npc, npc.lootNow) and npc.notYet == "breath", "waits for its breath: " .. tostring(npc.notYet))
npc.body.stats.ENDURANCE = 1
untilTrue(2500, function() return sheltered("M2") end)
assert(sheltered("M2") and told():find("on the road again", 1, true), "and goes on: " .. npc.state)
assert(npc.known.bearing.x > 0.9, "that is where it is heading")
tick(400)
assert(npc.known.camp.id == "M2", "stops there, too")
-- and nowhere it has not been: stays, and says so once
hours = 62
tick(3400)
assert(sheltered("M2") and told():find("there is no house I have not been to", 1, true), "nowhere to go")
tick(700)
assert(select(2, told():gsub("there is no house I have not been to", "")) == 1, "said once")

-- straight on rather than back, if both are as far
hours = 82
newHouse("M4", 1702, 1450, { "parlour" })
newHouse("M5", 1754, 1450, { "parlour" })
stop("M3", 1727, 1450)
player.x = 1731
npc.known = nil
K.Loot.memory(npc).bearing = { x = 1, y = 0 }
npc.known.camp = { id = "M3", till = 0 }
untilTrue(200, function() return npc.heading end)
assert(npc.heading and npc.heading.house == "M5", "straight on: " .. tostring(npc.heading and npc.heading.house))
stop("M3", 1727, 1450)
player.x = 1731
K.Loot.memory(npc).bearing = { x = -1, y = 0 }
npc.known.camp = { id = "M3", till = 0 }
untilTrue(200, function() return npc.heading end)
assert(npc.heading and npc.heading.house == "M4", "and the other way: " .. tostring(npc.heading and npc.heading.house))

-- in the dark and dying of thirst it does not wait; surrounded it does not wait for ever
hours = 95
stop("M3", 1727, 1450)
tick(4)
npc.body.stats.THIRST = 0.6
assert(not R.notYet(npc, npc.lootNow), "thirst does not wait for the day")
npc.body.stats.THIRST = 0
assert(R.notYet(npc, npc.lootNow), "without it, it waits")
hours, throng = 82, function() return 3 end
assert(R.notYet(npc, npc.lootNow) and R.notYet(npc, npc.lootNow + R.QUIET_MS - 1) and not R.notYet(npc, npc.lootNow + R.QUIET_MS), "but not for ever")
throng = nil

-- a door that jams, one of its own making and a garage are left alone
stop("M6", 1770, 1500)
local jam, own, garage = newLeaf("IsoDoor", true), newLeaf("IsoThumpable", true), newLeaf("IsoDoor", true)
jam.jammed, garage.garage, toggles = true, 1, 0
for i, d in ipairs({ jam, own, garage }) do d.at, square(1770, 1500 + i, 0).door = square(1770, 1500 + i, 0), d end
tick(900)
assert(toggles == 1 and own.open and garage.open, "tries once: " .. toggles)

-- before it sleeps: door and curtain, even by day
stop("M7", 1770, 1540)
local leaf2, cloth2, pane2 = newLeaf("IsoDoor", true), newLeaf("IsoCurtain", true), newWindow(square(1773, 1540, 0))
leaf2.at, square(1770, 1541, 0).door = square(1770, 1541, 0), leaf2
pane2.curtain, cloth2.at = cloth2, square(1773, 1540, 0)
npc.body.stats.FATIGUE = 0.9
npc.needAt = nil
untilTrue(900, function() return npc.need and npc.need.kind == "sleep" end)
assert(npc.need and npc.need.kind == "sleep" and not leaf2.open and not cloth2.open, "shut in before it sleeps: " .. npc.state)

-- a settler: the house where it had all it needs is home, and it comes back
hours = 106
newHouse("M9", 1830, 1500, { "parlour" })
stop("M8", 1810, 1500, "settler")
tick(20)
assert(npc.known.home and npc.known.home.id == "M8" and told():find("this house shall be my home", 1, true), "settles")
hours = 130
tick(900)
assert(sheltered("M8"), "and stays")
npc.body.x, npc.lootAt = 1832.5, nil
untilTrue(900, function() return sheltered("M8") end)
assert(sheltered("M8") and told():find("away. home", 1, true), "comes home: " .. npc.state)
-- also when it did not find what it was after
K.Loot.stock = stocked
npc.known.houses.M8, npc.known.houses.M9, npc.homeAt = true, true, nil
npc.body.x, npc.lootAt = 1832.5, nil
untilTrue(1500, function() return sheltered("M8") end)
assert(sheltered("M8"), "with empty hands, too: " .. npc.state)
R.change(npc)
assert(npc.past.life == "wanderer" and not npc.known.home, "the window changes it")
K.Loot.stock = stocked
dawn, dusk = nil, nil
end
road()

-- treatment and not being noticed (0.0.37)
function care()
local M, H = K.Mend, K.Stealth
local function wipes() return newThing("AlcoholWipes", "DrainableComboItem", { getAlcoholPower = 4 }) end
local function sewing(kind, tag) return newTool(kind, tag) end
local function ill(what, ...)
    fresh()
    npc.order = { kind = "hold", strict = true }
    npc.noLoot, cured, npc.body.dulled, npc.body.fights = true, "", nil, nil
    local part = npc.body.parts[3]
    for k, v in pairs(what) do part[k] = v end
    for _, item in ipairs({ ... }) do npc.body.inventory:put(item) end
    told()
    return part
end
local function rag() return newItem("RippedSheets", nil, 2) end

-- a deep wound: disinfected, sewn, bandaged; then there is nothing more to do
local part = ill({ deep = true, bleeds = 10 }, wipes(), newItem("SutureNeedle"), rag(), rag())
tick(500)
assert(cured == "disinfect stitch " and part.sewn, "the whole of it: " .. cured .. npc.state)
assert(told():find("sewing up Foot_R with SutureNeedle", 1, true), "tells")
-- under a bandage: off with it first; needle and thread do, out of the bag, too
part = ill({ deep = true, wrapped = true }, sewing("Needle", "sews"), rag(), rag())
npc.body.back = newBag("Bag_Schoolbag")
npc.body.back:getInventory():put(sewing("Thread", "thread"))
tick(600)
assert(cured == "stitch " and told():find("out of the bag with it: Thread", 1, true), "with needle and thread: " .. cured)
-- nothing to put on afterwards: the bandage stays
part = ill({ deep = true, wrapped = true }, newItem("SutureNeedle"))
tick(300)
assert(cured == "" and part.wrapped, "not without another bandage: " .. cured)
-- bleeding to death: the bandage first
part = ill({ deep = true, bleeds = 10 }, newItem("SutureNeedle"), rag(), rag(), rag())
health = 30
for _ = 1, 200 do if not npc.mending then tick(1) end end
assert(npc.mending and npc.mending.kind == "bandage", "first things first")
health = 100
-- somebody about, not close enough to matter for a bandage: that has to wait
part = ill({ deep = true, wrapped = true }, newItem("SutureNeedle"), rag(), rag())
zombie = newZombie(npc.body.x + 10, npc.body.y)
tick(300)
assert(cured == "" and part.wrapped, "no sewing with one in sight: " .. cured)
zombie = nil
tick(500)
assert(cured == "stitch ", "but afterwards: " .. cured)
part = ill({ deep = true, wrapped = true }, newItem("SutureNeedle"), rag(), rag())
npc.order = { kind = "go", x = 1316, y = 1300, z = 0 }
tick(60)
assert(cured == "" and part.wrapped and npc.body.x > 1302, "nor in the middle of the street: " .. cured)
-- what festers; an arm only under a roof, it hurts too much
part = ill({ foul = true, scratch = 1, wrapped = true }, wipes(), rag(), rag())
tick(500)
assert(cured == "disinfect " and part.wrapped, "a wound that festers: " .. cured)
ill({}, wipes(), rag(), rag())
part = npc.body.parts[2]
part.foul, part.scratch, part.wrapped = true, 1, true
tick(400)
assert(cured == "" and part.wrapped, "not the arm out here: " .. cured)
local arm, things = npc.body.parts[2], npc.body.inventory
row("C1", 1850, 1400, { "parlour" })
npc.body.parts[2], npc.body.inventory, npc.noLoot, npc.order = arm, things, true, { kind = "hold", strict = true }
tick(500)
assert(cured == "disinfect " and part.wrapped, "under a roof: " .. cured)
-- the same without alcohol, with pills; once is enough
part = ill({ foul = true, scratch = 1, wrapped = true }, newFood("Antibiotics", 0, { getReduceInfectionPower = 50 }), newFood("Antibiotics", 0, { getReduceInfectionPower = 50 }))
tick(500)
assert(cured == "antibiotics ", "antibiotics, once: " .. cured)
-- pain: a pill, one; none for a little
ill({}, newItem("Pills"))
npc.body.moods.pain = 1
tick(200)
assert(cured == "", "bears a little: " .. cured)
npc.body.moods.pain = 3
tick(500)
assert(cured == "pill ", "one pill: " .. cured)
-- bones and burns
part = ill({ broken = true }, newWeapon("Plank", 0.5), rag())
tick(300)
assert(cured == "splint " and part.splint, "a splint of a plank: " .. cured)
part = ill({}, newItem("Splint"))
npc.body.parts[1].broken = true
tick(200)
assert(cured == "", "nobody splints a head: " .. cured)
part = ill({ burnt = true }, rag())
tick(200)
assert(cured == "", "the last bandage is no cloth to wash with: " .. cured)
part = ill({ burnt = true }, rag(), rag())
tick(300)
assert(cured == "wash ", "washes a burn: " .. cured)
assert(M.describe(npc):find("no medicine", 1, true), M.describe(npc))

-- what it takes along
fresh()
local body = npc.body
local s = K.Loot.stock(body)
local function wants(item) local kind, worth = K.Loot.judge(body, item, s) return kind, worth end
for _, item in ipairs({ wipes(), newDrink("Disinfectant", 1, "alcohol", true), newItem("Pills"), newFood("Antibiotics", 0, { getReduceInfectionPower = 50 }), newItem("SutureNeedle"), newItem("Tweezers") }) do
    assert(wants(item) == "medicine", "takes " .. item.kind)
end
assert(wants(newDrink("Disinfectant", 0.1, "alcohol", true)) == nil, "not an empty bottle")
assert(wants(newWeapon("Plank", 0.1)) ~= "medicine", "a plank is no medicine")
body.inventory:put(newItem("Pills"))
body.inventory:put(newItem("SutureNeedle"))
s = K.Loot.stock(body)
assert(wants(newItem("Pills")) == nil and wants(sewing("Needle", "sews")) == nil and wants(newItem("SutureNeedle")) == "medicine", "and not all of them")
-- ill, it looks for them
body.parts[3].broken, body.parts[1].foul = true, true
s = K.Loot.stock(body)
local _, urgent = wants(wipes())
assert(wants(newWeapon("Plank", 0.1)) == "medicine" and urgent == 110 and K.Loot.describe(npc):find("medicine", 1, true), "needs it: " .. K.Loot.describe(npc))
for _, kind in ipairs({ "AlcoholWipes", "Pills", "Antibiotics", "SutureNeedle", "Tweezers", "Splint", "Bandage" }) do KINDS[kind] = KINDS[kind] or { "InventoryItem" } end
M.give(npc)
M.maul(npc)
assert(npc.body.inventory:count("AlcoholWipes") == 1 and npc.body.parts[1].deep, "the buttons")

-- the log of 0.0.36: bleeding, and only slow ones after it, eight tiles away
local function flight(sprints, away)
    local p = cut({ glass = false })
    many(5, sprints, away)
    zombie.speed = 0
    tick(10)
    assert(npc.fighting and npc.fighting.fleeing, "runs: " .. npc.state)
    local x = npc.body.x
    for _ = 1, 100 do zombie.x = npc.body.x + away if not npc.mending then tick(1) end end
    return npc.mending ~= nil
end
assert(flight(false, 8), "slow ones leave time for a bandage")
assert(not flight(true, 8), "fast ones do not")
assert(not flight(false, 6.5), "nor slow ones that are close")
-- weak arms: two are too many for some, but not for one that can take on more than three
local function weak(limit)
    fresh()
    local real = K.Tactics.limit
    K.Tactics.limit = function() return limit, "test" end
    force = 0.2
    many(2, false, 5)
    tick(4)
    K.Tactics.limit = real
    local flees = npc.state == "fleeing"
    force = nil
    return flees
end
assert(weak(2.5) and not weak(3.2), "by what it can take")

-- crouched past those that have not noticed it
local function creeping(away, year, trade, more)
    fresh(year, trade)
    npc.order = { kind = "go", x = 1310, y = 1300, z = 0 }
    many(1, false, away, false)
    zombie.speed = 0
    for k, v in pairs(more or {}) do npc.body.stats[k] = v end
    tick(4)
    return npc.body.sneaks == true
end
assert(creeping(10) and told():find("crouching: 1 about", 1, true), "from afar")
assert(not creeping(10, "bare") and creeping(12, "hard") and not creeping(12) and creeping(12, "steady", "burglar"), "by what it knows")
assert(not creeping(10, "steady", "cook", { ENDURANCE = 0.2 }), "not out of breath")
assert(creeping(10), "again")
for _ = 1, 60 do zombie.x = npc.body.x + 12.5 tick(1) end
assert(npc.body.sneaks, "a little farther still counts")
zombie.after = npc.body
tick(4)
assert(not npc.body.sneaks and told():find("noticed", 1, true), "up when it is noticed")
assert(creeping(10), "again")
zombie = nil
tick(10)
assert(npc.body.sneaks, "not up at once")
tick(50)
assert(not npc.body.sneaks, "nobody left: up")
-- those it wants to leave alone are left crouched, and none it runs from
fresh()
Npc.rest(npc)
npc.noLoot, npc.heading, company = true, nil, 3
many(1, false, 5, false)
zombie.speed = 0
tick(8)
assert(npc.state == "moving away" and npc.body.sneaks, "away on tiptoe: " .. npc.state)
company = nil
fresh()
many(5, false, 5)
tick(6)
assert(npc.state == "fleeing" and not npc.body.sneaks, "runs upright")

-- the door behind it, on the run
local function through(more)
    fresh()
    npc.noLoot = true
    local leaf = newLeaf("IsoDoor", true)
    for k, v in pairs(more or {}) do leaf[k] = v end
    leaf.getZ = nil
    square(1298, 1300, 0).door = leaf
    player.x, player.y = 1330, 1300
    if leaf.friend then player.x = 1300 end
    many(5, false, leaf.near or 6)
    zombie.speed = leaf.near and 0.2 or 0
    tick(60)
    square(1298, 1300, 0).door = nil
    return leaf
end
local leaf = through()
assert(not leaf.open and told():find("shut the door behind me", 1, true), "shuts it: " .. npc.state .. npc.body.x)
assert(through({ friend = true }).open, "not before the player's nose")
assert(through({ garage = 1 }).open, "no garage doors")
assert(through({ near = 2 }).open, "not with one at its heels")
assert(H.describe(npc):find("creeps from 11 tiles on", 1, true), H.describe(npc))
end
care()

-- what it wears
function clothes()
local D = K.Dress
-- Only what is new in the journal
local whole, upto = told, 0
local function told()
    local all = whole()
    local new = all:sub(upto + 1)
    upto = #all
    return new
end
local PADDED = { bite = 10, scratch = 20, warmth = 1, run = 0.89, blow = 0.96, weight = 3 }
local LEATHER = { bite = 20, scratch = 40, warmth = 0.4, run = 0.95, blow = 0.97, weight = 2 }
local JUMPER = { scratch = 5, warmth = 0.6, weight = 1 }
local shirt, jeans
-- With a T-shirt and jeans on, far from everything, and enough bandages
local spot = 5000
local function stand(warm, trade, bag)
    fresh("steady", trade)
    spot = spot + 200
    K.npcs, live, player.x, player.y = {}, {}, spot, 5000
    npc = spawnFree(square(spot, 5000, 0))
    npc.past, npc.body.hand = { year = "steady", trade = trade or "cook" }, bat
    degrees, hour, rain = warm, nil, nil
    shirt = newGarment("Tshirt", "tshirt", { 4, 5, 6, 7, 17 }, { warmth = 0.2 })
    jeans = newGarment("Jeans", "pants", LEGS, { bite = 10, scratch = 20, warmth = 0.7, run = 0.98 })
    npc.body.clothing, npc.body.inventory = {}, newInventory()
    for _, item in ipairs({ shirt, jeans }) do
        npc.body.inventory:put(item)
        npc.body.clothing[item] = true
    end
    if bag then npc.body.back = newBag("Bag_Schoolbag") npc.body.clothing[npc.body.back] = true end
    for _ = 1, 8 do npc.body.inventory:put(newItem("RippedSheets", nil, 2)) end
    npc.dress, npc.dressAt, npc.gearAt = nil, nil, nil
    told()
end
local function give(kind, place, parts, d, fabric)
    local item = newGarment(kind, place, parts, d, fabric)
    npc.body.inventory:put(item)
    return item
end
local function on(item) return npc.body.clothing[item] == true end
local function inBag(item) return npc.body.back:getInventory():contains(item) end
local function floored(item)
    for _, o in ipairs(square(math.floor(npc.body.x), math.floor(npc.body.y), 0).floor or {}) do if o:getItem() == item then return true end end
    return false
end
local function later() tick((D.STATE_MS + D.LOOK_MS) / 50 + 200) end

-- for the cold: on they go, one after the other, and it says why
stand(-5)
assert(D.cold(npc.body), "freezes in a T-shirt")
local padded, jumper = give("Padded", "bulky", WHOLE_ARMS, PADDED), give("Jumper", "sweater", WHOLE_ARMS, JUMPER)
tick(300)
local story = told()
assert(on(padded) and on(jumper) and on(shirt) and on(jeans), "all of it: " .. story)
assert(story:find("put on Padded: warmer for -5 degrees, ", 1, true), story:sub(-700))
assert(D.describe(npc):find("-5 degrees, warmth ", 1, true) and D.describe(npc):find("speed -13%", 1, true), D.describe(npc))
-- and off again in the heat; without a bag they stay behind, what is decent stays on
degrees = 30
later()
story = told()
assert(not on(padded) and not on(jumper) and on(shirt) and on(jeans), "takes off what is too warm: " .. story)
assert(floored(padded) and floored(jumper) and story:find("took off Padded: cooler for 30 degrees", 1, true), story:sub(-700))
-- with a bag they come along, and out again in the next cold
stand(4, nil, true)
jumper = give("Jumper", "sweater", WHOLE_ARMS, JUMPER)
tick(200)
assert(on(jumper), "warm")
degrees = 32
later()
assert(not on(jumper) and inBag(jumper) and told():find("into the bag: Jumper", 1, true), "kept for a cold night")
later()
assert(inBag(jumper), "stays there")
degrees = 4
later()
story = told()
assert(on(jumper) and story:find("out of the bag: Jumper, warmer", 1, true), "and there it is: " .. story)
-- half a degree more or less, and nothing changes
local before = worn
for i = 1, 6 do hour = i % 2 == 0 and 9 or 1 later() end
assert(worn == before and not told():find("took off", 1, true), "no dressing up and down")
-- the hour counts as well as the day
hour, degrees = 4, 24
npc.dress = nil
assert(near(D.weather(npc.body), 14), "in between")
npc.body.moods = { freezing = 1, windy = 1 }
assert(near(D.weather(npc.body), 6), "it feels colder")
npc.body.moods = { sweating = 1 }
assert(near(D.weather(npc.body), 14), "warm from running is no reason")
npc.body.moods = { sweating = 2 }
assert(near(D.weather(npc.body), 22), "but this is too hot")

-- against teeth, in mild weather, too; armour on the legs is not worth the speed
stand(20)
local guard = give("VambraceMagazine", "fore", { 2 }, { bite = 80, scratch = 90, warmth = 0.35, blow = 0.97, nag = 0.1, weight = 0.6 })
local thigh = give("ThighMagazine", "thigh", { 11 }, { bite = 80, scratch = 90, warmth = 0.35, run = 0.9, nag = 0.1, weight = 0.6 })
local leather = give("Leather", "jacket", WHOLE_ARMS, LEATHER)
tick(400)
story = told()
assert(on(guard) and on(leather) and not on(thigh), "arms, not legs: " .. story)
assert(story:find("put on Leather: safer from teeth, ", 1, true), story:sub(-700))
-- not a second jacket, unless it is better: then the old one stays behind
local worse = newGarment("Rag", "jacket", WHOLE_ARMS, { bite = 5, scratch = 10, warmth = 0.3 })
local gain, why = D.worth(npc.body, worse)
assert(not gain and why:find("no better than what I wear", 1, true), tostring(why))
local good = give("LeatherNew", "jacket", WHOLE_ARMS, { bite = 35, scratch = 60, warmth = 0.4, run = 0.95, blow = 0.97, weight = 2 })
tick(200)
assert(on(good) and not on(leather) and floored(leather) and told():find("put on LeatherNew instead of Leather: ", 1, true), "the better one")
-- a hole there, and it helps nobody
good.torn = { [2] = true, [3] = true, [4] = true, [5] = true, [6] = true }
npc.dress = nil
assert(D.worth(npc.body, leather), "the whole one is better than the torn one")
-- wet wool warms less
stand(5)
jumper = newGarment("Jumper", "sweater", WHOLE_ARMS, JUMPER)
local dry = D.worth(npc.body, jumper)
npc.dress, jumper.wet = nil, 100
local wet = D.worth(npc.body, jumper)
assert(dry and (not wet or wet < dry - 3), "dry ones are better")
jumper.wet, jumper.left, npc.dress = 0, 1, nil
assert((D.worth(npc.body, jumper) or 0) < dry - 2, "and whole ones")
jumper.left, jumper.torn, npc.dress = 10, { [2] = true, [3] = true, [4] = true }, nil
assert((D.worth(npc.body, jumper) or 0) < dry - 3, "through a hole the cold gets in")
-- a warmer one instead: the old one is not carried along, and it knows at once what it wears now
stand(-5, nil, true)
local thin = give("Thin", "sweater", WHOLE_ARMS, { warmth = 0.55 })
npc.body.clothing[thin] = true
D.describe(npc)
local thick = give("Thick", "sweater", WHOLE_ARMS, { warmth = 1.1 })
tick(30)
assert(on(thick) and floored(thin) and not inBag(thin), "leaves the old one: " .. told():sub(-500))
assert(npc.dress and npc.dress.worn[1].item ~= thin and npc.dress.worn[2].item ~= thin and (npc.dress.worn[3] or {}).item ~= thin, "knows what it wears")

-- a firefighter bears more than a burglar
local HEAVY = { bite = 50, scratch = 70, warmth = 0.85, run = 0.87, blow = 0.9, nag = 0.1, weight = 4 }
for trade, wears in pairs({ firefighter = true, burglar = false }) do
    stand(17, trade)
    local coat = give("Fireman", "jacket", WHOLE_ARMS, HEAVY)
    tick(200)
    assert(on(coat) == wears, trade .. ": " .. told())
end

-- never without trousers; no costumes; nothing for show; not in place of the bag
stand(20, nil, true)
assert(not D.worth(npc.body, newGarment("Plate", "overalls", { 6, 7 }, { bite = 100, scratch = 100 })), "keeps its trousers on")
assert(not D.worth(npc.body, newGarment("Dress", "dress", TORSO, { bite = 100, scratch = 100 })), "no dresses")
assert(not D.worth(npc.body, newGarment("Ring", "ring", TORSO, { bite = 100, scratch = 100, vain = true })), "nothing for show")
gain, why = D.worth(npc.body, newGarment("Pads", "pad", TORSO, { bite = 100, scratch = 100 }))
assert(not gain and why:find("my bag", 1, true), "the bag stays")
npc.body.clothing[npc.body.back], npc.body.back = nil, nil
npc.dress = nil
assert(D.worth(npc.body, newGarment("Pads", "pad", TORSO, { bite = 100, scratch = 100 })), "without one it would")
assert(not D.fits(npc.body, newGarment("Pants", "pants", LEGS, {})) and D.fits(npc.body, newGarment("Cap", "hat", { 8 }, {})), "what fits")

-- a poncho for the rain, and back into the bag; not for snow
stand(18, nil, true)
local poncho = newGarment("Poncho", "poncho", { 4, 5, 6, 7, 8, 10, 11, 12, 17 }, { scratch = 10, warmth = 0.15, run = 0.9, rain = 1 })
npc.body.back:getInventory():put(poncho)
tick(200)
assert(inBag(poncho), "no rain")
rain, snow = 0.8, true
later()
assert(inBag(poncho), "it snows")
snow = nil
later()
assert(on(poncho) and told():find("against the rain", 1, true), "it rains")
rain = nil
later()
assert(not on(poncho) and inBag(poncho), "over")

-- cotton that comes off is torn up when bandages are lacking
stand(4)
while npc.body.inventory:count("RippedSheets") > 1 do npc.body.inventory:Remove(npc.body.inventory:getItems():get(npc.body.inventory:getItems():size() - 1)) end
local old = give("Old", "sweater", WHOLE_ARMS, { warmth = 0.3 }, "cotton")
npc.body.clothing[old] = true
give("Jumper", "sweater", WHOLE_ARMS, JUMPER)
tick(600)
story = told()
assert(story:find("put on Jumper instead of Old", 1, true) and story:find("tore up Old", 1, true), story:sub(-700))

-- shoes to run in
stand(20)
local slippers, boots = newGarment("Slippers", "shoes", { 15, 16 }, { run = 0.7 }), newGarment("Boots", "shoes", { 15, 16 }, { run = 0.95 })
npc.body.shoes, npc.body.clothing[slippers] = slippers, true
npc.body.inventory:put(slippers)
npc.body.inventory:put(boots)
tick(200)
assert(on(boots) and not on(slippers) and floored(slippers) and told():find("to run in", 1, true), "no slippers")
npc.body.inventory:put(newGarment("Boots2", "shoes", { 15, 16 }, { run = 1 }))
tick(100)
assert(on(boots), "good ones stay")

-- it takes along from a wardrobe what it wants to wear: one jacket, not three; and looks for it when it is cold
stand(2)
local one, two, three = newGarment("JacketA", "jacket", WHOLE_ARMS, LEATHER), newGarment("JacketB", "jacket", WHOLE_ARMS, { bite = 20, scratch = 40, warmth = 0.7, run = 0.95, blow = 0.97 }),
    newGarment("JacketC", "jacket", WHOLE_ARMS, LEATHER)
local robe = newContainer(square(spot + 2, 5000, 0), "wardrobe", { one, two, three })
assert(K.Loot.describe(npc):find("lacking.*clothes"), K.Loot.describe(npc))
tick(900)
story = told()
assert(on(two) and robe:contains(one) and robe:contains(three), "the best one: " .. story)
assert(story:find("there may be clothes in it", 1, true) and story:find("took JacketB from wardrobe: warmer for 2 degrees", 1, true)
    and story:find("JacketA, JacketC (no better than what I wear", 1, true), story:sub(-700))

-- the wardrobe it has gone through in the warmth comes to mind again when it is cold
stand(19)
one = newGarment("Sweater", "sweater", WHOLE_ARMS, { warmth = 0.6, run = 0.97 })
robe = newContainer(square(spot + 2, 5000, 0), "wardrobe", { one })
tick(400)
assert(robe:contains(one) and told():find("searched wardrobe", 1, true), "too warm for it")
degrees = -2
later()
tick(300)
story = told()
assert(on(one) and story:find("I am cold: ", 1, true), story:sub(-700))

-- the debug window: a heap at its feet; and what any wardrobe holds has a name
stand(10)
instanceItem = function(full) return newGarment(full:sub(6), "x", TORSO, {}) end
D.give(npc)
assert(#square(spot, 5000, 0).floor == 8, "a heap")
degrees, hour, rain = nil, nil, nil, nil
end
clothes()

-- what it remembers (KinWastes/Memory): left behind, water, crowds; and how it errs
function mind()
local M, X = K.Memory, 6000
local whole, upto = told, 0
local function told()
    local all = whole()
    local new = all:sub(upto + 1)
    upto = #all
    return new
end
local function has(story, line) assert(story:find(line, 1, true), line .. " is missing in: " .. story:sub(-900)) end
local function hasnt(story, line) assert(not story:find(line, 1, true), line .. " should not be in: " .. story:sub(-900)) end
-- A new one in the last house of a row; it lacks nothing but what the test says
local stocked, rests = K.Loot.stock, K.Leisure.think
K.Leisure.think = function() return false end      -- no chairs here
local lack
local function begin(names, more)
    X = X + 300
    hours = 1000
    throng = nil
    row("K" .. X, X, 6000, names or { "kitchen" })
    npc.body.back = newBag("Bag_Schoolbag")
    npc.body.x, npc.body.y = X + 2.5, 6002.5
    npc.past = { year = "steady", trade = "cook", life = "settler" }
    lack = { food = 9 }
    K.Loot.stock = function(body)
        local s = stocked(body)
        s.water, s.bandage, s.best, s.shoes, s.cold, s.slippers, s.ails = 99, 99, 99, true, nil, nil, nil
        for k, v in pairs(lack) do s[k] = v end
        return s
    end
    told()
end
local function placeOf(kind)
    for _, p in ipairs(npc.known and npc.known.places or {}) do if p[kind] then return p end end
    return nil
end
local function again() npc.lootAt, npc.needAt, npc.need, npc.body.state, npc.rising = nil, nil, nil, nil, nil end

-- food enough: the bread stays, but not forgotten; hungry, it comes back for it, though the house is searched
begin()
local bread, shelf = newFood("Bread", 0.6), nil
shelf = newContainer(square(X + 4, 6000, 0), "counter", { bread })
lack = { food = 9, water = 0 }
untilTrue(600, function() return placeOf("food") end)
local p = placeOf("food")
assert(p and math.abs(p.food - 0.6) < 0.01 and p.x == X + 4 and p.at == 1000 and p.house == "K" .. X, "keeps the bread in mind")
has(told(), "keeping in mind: food for 60% in counter at " .. X + 4 .. ",6000")
tick(200)
assert(shelf:contains(bread), "and leaves it")
hours, lack = 1012, { food = 0 }
again()
untilTrue(600, function() return npc.body.back:getInventory():contains(bread) end)
tick(60)
local story = told()
assert(npc.body.back:getInventory():contains(bread), "comes back for it: " .. story:sub(-900))
has(story, "I remember food for 60% at " .. X + 4 .. ",6000, seen 12 h ago")
has(story, "as I remembered: food for 60%")
tick(20)
assert(not placeOf("food"), "nothing left there, nothing to remember")

-- somebody was faster: it says so, forgets it and trusts itself less
begin()
bread = newFood("Bread", 0.6)
shelf = newContainer(square(X + 4, 6000, 0), "counter", { bread })
untilTrue(600, function() npc.lootAt = nil lack = { food = 9, water = 0 } return placeOf("food") end)
assert(placeOf("food"))
shelf:Remove(bread)
hours, lack = 1010, { food = 0 }
again()
untilTrue(600, function() return not placeOf("food") end)
story = told()
has(story, "not as I remember it, somebody was here or I mix it up: food for 60%, seen 10 h ago. I trust my memory 80%")
assert(math.abs(npc.known.trust - 0.8) < 0.001 and not npc.seeking)
tick(300)
hasnt(told(), "I remember")

-- too heavy: it does not run back at once for what it could not take
begin()
local rock = newFood("Bread", 0.6)
shelf = newContainer(square(X + 4, 6000, 0), "counter", { rock })
lack = { food = 0 }
npc.body.back:getInventory().full, npc.body.inventory.full = true, true
tick(500)
p = placeOf("food")
assert(p and p.visited == 1000, "it wanted that and could not")
hasnt(told(), "I remember")
npc.body.back:getInventory().full, npc.body.inventory.full = nil, nil
hours = 1002
again() tick(100)
assert(shelf:contains(rock), "not yet")
hours = 1003.5
again() untilTrue(400, function() return not shelf:contains(rock) end)
assert(not shelf:contains(rock), "later it tries again: " .. told():sub(-500))

-- after a day it knows only the room, after four days only the house: it looks through all of it again
for _, days in ipairs({ 2, 5 }) do
    begin({ "kitchen", "parlour" })
    bread = newFood("Bread", 0.6)
    shelf = newContainer(square(X + 4, 6000, 0), "counter", { bread })
    local other = newContainer(square(X, 6004, 0), "counter", { newItem("Rock") })
    local third = newContainer(square(X + 9, 6000, 0), "counter", { newItem("Rock") })
    lack = { food = 9, water = 0 }
    untilTrue(1500, function() return placeOf("food") and npc.known.houses["K" .. X] end)
    assert(npc.known.houses["K" .. X], "all searched")
    -- the bread is gone, so it has to go through all it may have been in
    shelf:Remove(bread)
    npc.body.x, npc.body.y = X + 7.5, 6002.5
    npc.loot, npc.gaze, npc.spotted, npc.heading = nil, nil, nil, nil
    K.Npc.rest(npc)
    hours, lack = 1000 + 24 * days, { food = 0 }
    told()
    again()
    untilTrue(1500, function() return not placeOf("food") end)
    tick(300)
    story = told()
    has(story, days == 2 and "somewhere in that room, seen 2 days ago" or "somewhere in that house, seen 5 days ago")
    has(story, "searched counter at " .. X .. ",6004")
    local all = story:find("searched counter at " .. X + 9 .. ",6000", 1, true) ~= nil
    assert(all == (days == 5), days .. " days: the other room, too? " .. story:sub(-900))
    has(story, "not as I remember it")
    assert(story:find("searched counter at " .. X + 4 .. ",6000", 1, true) and story:find("not as I remember it", 1, true) > (story:find("searched counter at " .. X + 4 .. ",6000", 1, true)), "not before it has looked into that one")
end
-- and one day it is forgotten
begin()
shelf = newContainer(square(X + 4, 6000, 0), "counter", { newFood("Bread", 0.6) })
lack = { food = 9, water = 0 }
untilTrue(600, function() return placeOf("food") end)
hours, lack = 1000 + 24 * 10, { food = 0 }
again() tick(200)
assert(not placeOf("food"), "forgotten after ten days")
hasnt(told(), "I remember")

-- a known place against an unknown house: worth a longer way, but not any
begin()
local s = K.Loot.stock(npc.body)
s.food, s.opener, s.hold, s.dirty = 0, nil, 0, 0
local function put(dx, more)
    npc.known = nil
    local r = { mark = "x", x = X + 2 + dx, y = 6002, z = 0, at = hours }
    for k, v in pairs(more) do r[k] = v end
    K.Loot.memory(npc).places = { r }
    npc.lootNow = 0
    return r
end
local need = { "food" }
player.x = X + 12
local r = put(20, { food = 1 })
local best, cost = M.best(npc, s, need)
assert(best and best.place == r and near(cost, 0) , "twenty tiles for nothing: " .. tostring(cost))
npc.body.stats.HUNGER = 0.3
assert(near(select(2, M.best(npc, s, need)), -40), "hungry, it counts for more")
npc.body.stats.HUNGER = 0
r.food = 0.5
assert(near(select(2, M.best(npc, s, need)), 7.5), "little is worth less")
r.food, r.at = 1, hours - 120
assert(near(select(2, M.best(npc, s, need)), 20 / 0.65 - 20), "an old memory is worth less: " .. select(2, M.best(npc, s, need)))
r.at, npc.known.trust = hours, 0.5
assert(near(select(2, M.best(npc, s, need)), 20), "and so is one it does not trust")
npc.known.trust = nil
assert(not M.best(npc, s, { "water" }) and not M.best(npc, s, need, true), "not what it needs; not in this house")
r.visited = hours - 1
assert(not M.best(npc, s, need), "just been there")
r.visited = nil
K.Loot.shun(npc, 0, r.x, r.y)
assert(not M.best(npc, s, need), "it has run from there")
npc.fears = nil
M.crowd(npc, r.x + 5, r.y, 5)
assert(not M.best(npc, s, need), "it has seen them there")
hours = hours + 2
assert(M.best(npc, s, need), "they may be gone by now")
hours = hours - 2
r = put(60, { food = 1 })
assert(not M.best(npc, s, need), "beyond the leash")
-- cans count only with something to open them, medicine only when it is ill with that, warm things only when it is cold
r = put(10, { cans = 1 })
assert(not M.best(npc, s, need), "no opener")
s.opener = true
assert(M.best(npc, s, need), "with an opener")
r = put(10, { medicine = { antibiotics = 1 } })
s.ails = { alcohol = true }
assert(not M.best(npc, s, { "medicine" }), "not against that")
s.ails = { antibiotics = true }
assert(M.best(npc, s, { "medicine" }).what == "antibiotics", "against that")
r = put(10, { clothes = 1 })
assert(not M.best(npc, s, { "clothes" }), "warm enough")
s.cold = true
assert(M.best(npc, s, { "clothes" }), "cold")
r = put(10, { tap = true })
assert(not M.best(npc, s, { "water" }), "neither thirsty nor a bottle")
s.hold, s.water, s.dirty = 1, 0.2, 0
assert(M.best(npc, s, { "water" }), "a bottle to fill")
s.dirty = 0.7
assert(not M.best(npc, s, { "water" }), "it is full of dirty water")
npc.body.stats.THIRST = 0.3
assert(M.best(npc, s, { "water" }), "thirsty")
npc.body.stats.THIRST = 0

-- crowds: what it saw it does not walk into for an hour, then rather not, and in two days it is forgotten
put(0, { food = 1 })
npc.known.places = {}
M.crowd(npc, X + 30, 6002, 5)
M.crowd(npc, X + 33, 6002, 7)
assert(#npc.known.places == 1 and npc.known.places[1].crowd == 7 and npc.known.places[1].x == X + 33, "the same crowd")
local spot = square(X + 33, 6002, 0)
local worse, ban = M.peril(npc, spot)
assert(ban and near(worse, 40), "not there")
hours = hours + 12
worse, ban = M.peril(npc, spot)
assert(not ban and near(worse, 20), "half as sure: " .. worse)
assert(near(M.peril(npc, square(X + 45, 6002, 0)), 10), "and less farther away")
assert(M.peril(npc, square(X + 60, 6002, 0)) == 0, "none far away")
hours = hours + 37
assert(M.peril(npc, spot) == 0, "forgotten")
for i = 1, 60 do
    hours = hours + 0.01
    M.crowd(npc, X + 100 * i, 0, 3)
end
assert(#npc.known.places == M.CROWDS, "not more than a few of them: " .. #npc.known.places)
assert(npc.known.places[M.CROWDS].x == X + 6000, "the last ones")

-- it sees them by itself, and later that they are gone
begin()
npc.known = nil
throng = function(x, y) return x > X + 6 and x < X + 14 and 4 or 0 end
npc.body.x = X + 2.5
KinNative.crowd, crowdWas = function(b, x, y, radius) return radius == M.SEEN_TILES and throng and 4 or throng and throng(x, y) or 0 end, KinNative.crowd
npc.rememberAt = nil
M.look(npc, 0)
p = placeOf("crowd")
assert(p and p.crowd == 4 and p.x > X + 6 and p.x < X + 14, "sees where they stand")
has(told(), "keeping in mind: 4 of them at")
throng = nil
npc.body.x = p.x - 6
M.look(npc, 100000)
local wall = K.Loot.houseOf(square(math.floor(p.x), 6002, 0))
npc.body.x, npc.body.y = p.x + 3, 6010
M.look(npc, 200000)
assert(not placeOf("crowd"), "they are gone")
has(told(), "the 4 of them I saw here a moment ago are gone")
-- out of a room it cannot know what is behind the wall
npc.body.x, npc.body.y = X + 2.5, 6002.5
M.crowd(npc, X + 7, 6002, 4)
M.look(npc, 300000)
assert(placeOf("crowd"), "behind the wall they may still be")
KinNative.crowd = crowdWas

-- the house where it saw them has to wait, the other one is farther
begin()
newHouse("KB" .. X, X + 15, 6000, { "parlour" })
newHouse("KC" .. X, X - 24, 6000, { "parlour" })
player.x = X
lack = { food = 0 }
npc.known = nil
M.crowd(npc, X + 17, 6002, 4)
untilTrue(600, function() return npc.heading end)
assert(npc.heading and npc.heading.house == "KC" .. X, "not to them: " .. tostring(npc.heading and npc.heading.house))
-- dying of hunger it cannot be choosy
begin()
newHouse("KB" .. X, X + 15, 6000, { "parlour" })
player.x = X
lack = { food = 0 }
npc.known = nil
M.crowd(npc, X + 17, 6002, 4)
tick(300)
assert(not npc.heading, "waits")
has(told(), "nothing left to search around here but where I have seen a crowd")
npc.body.stats.HUNGER = 0.5
again() untilTrue(300, function() return npc.heading end)
assert(npc.heading and npc.heading.house == "KB" .. X, "has to")

-- water: the tap of the other house comes to mind when it is thirsty
begin()
newHouse("KT" .. X, X + 15, 6000, { "kitchen" })
player.x = X + 8
npc.known = nil
local sink = newObject(square(X + 17, 6000, 0), { hasWater = function(o) return not o.gone end })
npc.body.x = X + 17.5
M.look(npc, 400000)
p = placeOf("tap")
assert(p and p.x == X + 17 and p.house == "KT" .. X, "sees the tap")
has(told(), "keeping in mind: clean water at " .. X + 17 .. ",6000")
npc.body.x = X + 2.5
npc.known.houses["KT" .. X], npc.known.rooms["KT" .. X .. "kitchen"] = true, true
hours, lack, taps = 1005, { food = 9, water = 0 }, 0
npc.body.stats.THIRST = 0.3
again()
untilTrue(1500, function() return npc.body.stats.THIRST < 0.1 end)
story = told()
assert(npc.body.stats.THIRST < 0.1 and taps > 0, "drinks there: " .. story:sub(-900))
has(story, "I remember clean water at " .. X + 17 .. ",6000, seen 5 h ago")
has(story, "as I remembered: clean water")
-- and when it has run dry
sink.gone = true
npc.body.x = X + 2.5
npc.body.stats.THIRST, hours = 0.3, 1010
again()
untilTrue(1500, function() return not placeOf("tap") end)
story = told()
assert(not placeOf("tap"), "forgets it: " .. story:sub(-900))
has(story, "no water here any more: clean water")

-- it is saved with everything else: the test writes it down and reads it again
begin()
bread = newFood("Bread", 0.6)
shelf = newContainer(square(X + 4, 6000, 0), "counter", { bread, newThing("AlcoholWipes", "DrainableComboItem", { getAlcoholPower = 4 }) })
lack = { food = 9, water = 0, medicine = { alcohol = 9 } }
untilTrue(600, function() return placeOf("food") end)
M.crowd(npc, X + 80, 6002, 4)
npc.known.trust = 0.7
K.Save.stored = {}
upto = 0     -- a new journal
reload()
tick(3)
npc = K.npcs[1]
p = placeOf("food")
assert(p and near(p.food, 0.6) and p.medicine.alcohol == 1 and placeOf("crowd") and npc.known.trust == 0.7, "still in mind after loading")

-- the debug window
story = M.describe(npc)
has(story, "things in 1 places, water in 0, crowds in 1; trusts itself 70%")
M.tell(npc)
story = told()
has(story, "food for 60%, alcohol in counter at " .. X + 4 .. ",6000,0")
p.visited = hours
M.older(npc, 24)
assert(near(p.at, hours - 24) and near(p.visited, hours - 24), "older")

-- not more than it can keep: the oldest goes
local function opened(c) ItemPicker.fillContainer(c, npc.body) c:setExplored(true) return c end
begin()
npc.known = nil
for i = 1, M.MOST + 3 do
    hours = hours + 1
    M.left(npc, { mark = "m" .. i, name = "crate", square = square(X + 1, 6001, 0), taken = 0, container = opened(newContainer(square(X + 60, 6050 + i, 0), "crate", { newFood("Bread", 0.6) })) }, false)
end
assert(#npc.known.places == M.MOST and npc.known.places[1].mark == "m4", "the oldest are gone: " .. #npc.known.places)
-- a coat it has just found no better than its own is no help against the cold
local coat = opened(newContainer(square(X + 60, 6040, 0), "crate", { newGarment("Coat", "jacket", TORSO, { warmth = 0.7 }) }))
local coldWas = K.Dress.cold
for _, cold in ipairs({ true, false }) do
    K.Dress.cold = function() return cold end
    M.left(npc, { mark = "coat", name = "crate", square = square(X + 1, 6001, 0), taken = 0, container = coat }, false)
    assert((placeOf("clothes") == nil) == cold, "a coat for the winter")
end
K.Dress.cold = coldWas

-- did not get there: twice, then it gives that up. Driven off, it does not judge
npc.known = nil
r = { mark = "far", x = X + 20, y = 6002, z = 0, at = hours, food = 1, house = "elsewhere" }
K.Loot.memory(npc).places = { r }
r.visited = hours
local goal = { recall = r, how = "exact", x = X + 20, y = 6002, z = 0, house = "", room = "" }
M.arrived(npc, 0, goal)
assert(placeOf("food") and not r.visited, "another try")
npc.seeking = { place = r, how = "exact" }
M.over(npc, false)
assert(placeOf("food") and not npc.seeking and not npc.known.trust, "it was not there, so it does not know")
M.arrived(npc, 0, goal)
assert(not placeOf("food"), "no more")
-- in the house where it must be somewhere: that house counts as not searched
r = { mark = "old", x = X + 2, y = 6002, z = 0, at = hours, food = 1, house = "K" .. X, room = "K" .. X .. "kitchen" }
npc.known.places, npc.known.houses["K" .. X], npc.known.rooms["K" .. X .. "kitchen"] = { r }, true, true
npc.body.x, npc.body.y = X + 2.5, 6002.5
M.arrived(npc, 0, { recall = r, how = "house", x = X + 2, y = 6002, z = 0, house = "K" .. X, room = "" })
assert(not npc.known.houses["K" .. X] and not npc.known.rooms["K" .. X .. "kitchen"] and npc.seeking, "all of it again")
npc.seeking = nil

-- a cupboard nobody can stand next to
begin()
npc.known = nil
shelf = newContainer(square(X, 6000, 0), "counter", { newFood("Bread", 0.6) })
K.Loot.memory(npc).places = { { mark = K.Loot.markOf(shelf, square(X, 6000, 0)), x = X, y = 6000, z = 0, at = hours, food = 0.6, house = "K" .. X, visited = hours } }
for x = X - 1, X + 1 do for y = 5999, 6001 do square(x, y, 0).taken = true end end
lack = { food = 0 }
again() tick(200)
has(told(), "nobody can stand next to it")
assert(not placeOf("food"), "out of mind")

-- in its own house, weak and at night it still takes what it left there
begin()
bread = newFood("Bread", 0.6)
shelf = newContainer(square(X + 4, 6000, 0), "counter", { bread })
lack = { food = 9, water = 0 }
untilTrue(600, function() return placeOf("food") end)
lack = { food = 0 }
local frailWas = K.Loot.frail
K.Loot.frail = function() return "weak" end
again()
untilTrue(400, function() return not shelf:contains(bread) end)
K.Loot.frail = frailWas
assert(not shelf:contains(bread), "that is no journey")

-- a house next door against a doubtful memory; and nobody goes back for a mere stock
for _, case in ipairs({ { 1, 0, "known" }, { 0.4, 0, "new" }, { 1, 2, nil } }) do
    begin()
    newHouse("KN" .. X, X - 24, 6000, { "parlour" })
    newHouse("KR" .. X, X + 20, 6000, { "parlour" })
    K.Loot.memory(npc).houses["KN" .. X] = case[2] == 2 or nil
    player.x = X
    npc.known.houses["KR" .. X], npc.known.rooms["KR" .. X .. "parlour"] = true, true
    npc.known.places, npc.known.trust = { { mark = "x", x = X + 22, y = 6002, z = 0, at = hours, food = 1, house = "KR" .. X, room = "KR" .. X .. "parlour" } }, case[1]
    lack = { food = case[2] }
    npc.known.rooms["K" .. X .. "kitchen"] = true
    again()
    untilTrue(200, function() return npc.heading end)
    local to = npc.heading and (npc.heading.recall and "known" or "new") or nil
    assert(to == case[3], "trust " .. case[1] .. ", food " .. case[2] .. ": " .. tostring(to))
end

-- a crowd of half a day ago makes the nearer house the worse one; a shelter among them is none
begin()
newHouse("KB" .. X, X + 15, 6000, { "parlour" })
newHouse("KC" .. X, X - 20, 6000, { "parlour" })
player.x = X
npc.known = nil
M.crowd(npc, X + 17, 6002, 4)
npc.lootNow = 0
npc.body.x = X + 11
assert(K.Needs.findShelter(npc, { ["K" .. X] = true }).id == "KC" .. X, "not among them")
npc.body.x = X + 2.5
hours, lack = hours + 12, { food = 0 }
again()
untilTrue(300, function() return npc.heading end)
assert(npc.heading and npc.heading.house == "KC" .. X, "rather not there: " .. tostring(npc.heading and npc.heading.house))
-- on the way: who stands there is kept in mind
npc.rememberAt, npc.known.places = 1e15, {}
throng = function(x) return x < X - 2 and 4 or 0 end
untilTrue(200, function() return not npc.heading end)
assert(placeOf("crowd"), "keeps those on its way in mind")
throng = nil

-- it looks about without being told; one tap a room, the last one seen
begin()
npc.known, npc.lookedFrom, npc.rememberAt = nil, nil, nil
npc.noLoot = true
sink = newObject(square(X + 4, 6004, 0), { hasWater = function(o) return not o.gone end })
newObject(square(X, 6000, 0), { hasWater = function() return true end, tainted = true })
tick(100)
p = placeOf("tap")
assert(p and p.x == X + 4, "sees the tap, and not the foul one")
sink.gone, npc.lookedFrom, npc.rememberAt = true, nil, nil
newObject(square(X + 1, 6004, 0), { hasWater = function() return true end })
tick(100)
assert(#npc.known.places == 1 and placeOf("tap").x == X + 1, "the one that runs")

K.Loot.stock, K.Leisure.think, hours, throng = stocked, rests, nil, nil
end
mind()

-- a plan for the day (KinWastes/Plan): what for, where to, when; and what came of it
function days()
local Q, M, X = K.Plan, K.Memory, 60000
local whole, upto = told, 0
local function told()
    local all = whole()
    if #all < upto then upto = 0 end
    local new = all:sub(upto + 1)
    upto = #all
    return new
end
local function has(story, line) assert(story:find(line, 1, true), line .. " is missing in: " .. story:sub(-1200)) end
local function hasnt(story, line) assert(not story:find(line, 1, true), line .. " should not be in: " .. story:sub(-1200)) end
local stocked, rests = K.Loot.stock, K.Leisure.think
local lack
-- By day from 6 to 20 o'clock, in a house that is searched; it lacks nothing but what the test says
local function begin(clock, year, life)
    X = X + 300
    hours, dawn, dusk, throng, rain, thunder = 2400 + clock, 6, 20, nil, nil, nil
    row("P" .. X, X, 6000)
    npc.body.back = newBag("Bag_Schoolbag")
    npc.body.x, npc.body.y = X + 2.5, 6002.5
    npc.past = { year = year or "hard", trade = "cook", life = life or "wanderer" }
    K.Leisure.think = function() return false end
    K.Loot.memory(npc).houses["P" .. X], npc.known.rooms["P" .. X .. "kitchen"] = true, true
    lack = {}
    K.Loot.stock = function(body)
        local s = stocked(body)
        s.food, s.water, s.bandage, s.best, s.shoes, s.cold, s.slippers, s.ails, s.laden = 9, 9, 99, 99, true, nil, nil, nil, false
        for k, v in pairs(lack) do s[k] = v end
        return s
    end
    told()
end
local function again() npc.lootAt, npc.needAt, npc.gearAt, npc.body.hand = nil, nil, 1e15, bat end
local function plan() return npc.known.plan end
local function remember(dx, more, house)
    local p = { mark = "p" .. dx, x = X + dx, y = 6002, z = 0, at = hours, house = house }
    for k, v in pairs(more) do p[k] = v end
    npc.known.places = npc.known.places or {}
    table.insert(npc.known.places, p)
    return p
end

-- the numbers: what a day costs, and how long a way takes
begin(8)
local food, water = Q.days({ food = 0.6, water = 1 })
assert(food > 0.9 and food < 1.2 and water > 0.9 and water < 1.1, "a day: " .. food .. " " .. water)
assert(near(Q.trip(npc, 48, true), 0.6) and near(Q.trip(npc, 48), 0.2), "how long: " .. Q.trip(npc, 48, true))
npc.past.year = "bare"
assert(near(Q.trip(npc, 48, true), 0.36), "somebody without practice thinks it is quicker")
assert(near(Q.light(), 12) and not Q.evening())
hours = 2400 + 19.5
assert(near(Q.light(), 0.5) and Q.evening())
hours = 2400 + 23
assert(Q.light() == 0)

-- in the morning: what runs out first, where to, and what else
begin(8)
newHouse("PA" .. X, X + 15, 6000, { "parlour" })
newHouse("PB" .. X, X - 20, 6000, { "bedroom", "grocery" })
player.x = X
lack = { food = 0.2, water = 0.9 }
again() tick(3)
local story = told()
assert(Q.purpose(npc) == "food", "food runs out first: " .. tostring(plan() and plan().purpose))
has(story, "my plan for today: food. I have food for 0.3 days. First: a place with a sign, grocery")
has(story, "It gets dark at 20:00")
untilTrue(200, function() return npc.heading end)
assert(npc.heading.house == "PB" .. X, "to the shop, though it is farther: " .. npc.heading.house)
has(story, "If that comes to nothing: a house I have not been to, ")
has(story, "there is a sign, grocery, still lacking food")
assert(plan().trips == 1 and plan().trip.kind == "sign", "on its way")
-- nothing there: it says so, and expects less of shops
hours = hours + 1.2
untilTrue(1500, function() return not plan().trip or plan().trips > 1 end)
story = told()
has(story, "nothing there for me: food; of such places I expect 70% now")
has(story, "that took 1.2 h, I had counted")
assert(near(npc.known.hope, 0.7) and plan().vain == 1 and npc.known.count > 1.1, "learns: " .. tostring(npc.known.count))
-- the plan stays until the next dawn, then there is another one; the days are kept
hours = 2424 + 5
npc.heading = nil K.Npc.rest(npc)
local gaveUp = plan().vain
again() tick(3)
assert(plan().closed, "the night")
has(told(), "the day is over. It was: food.")
assert(#npc.known.days == 1 and npc.known.days[1].purpose == "food" and npc.known.days[1].vain == gaveUp + 1)
hours = 2424 + 7
lack = { food = 0.9, water = 0.1 }
npc.heading = nil K.Npc.rest(npc)
again() tick(3)
assert(plan().purpose == "water" and not plan().closed, "a new day")
has(told(), "my plan for today: water. I have water for 0.1 days")

-- the place it remembers, and a house if that comes to nothing
begin(8)
newHouse("PA" .. X, X + 15, 6000, { "parlour" })
newHouse("PB" .. X, X - 20, 6000, { "parlour" })
npc.known.houses["PB" .. X], npc.known.rooms["PB" .. X .. "parlour"] = true, true
player.x = X
remember(-18, { food = 1 }, "PB" .. X)
lack = { food = 0.2 }
again() tick(3)
story = told()
has(story, "First: food where I remember it, ")
has(story, "If that comes to nothing: a house I have not been to, ")
untilTrue(200, function() return npc.heading end)
assert(npc.heading.recall and plan().trip.kind == "known", "to what it knows")

-- for something else than the day is for, it needs a better reason
begin(8)
newHouse("PA" .. X, X + 15, 6000, { "parlour" })
newHouse("PB" .. X, X - 20, 6000, { "parlour" })
npc.known.houses["PB" .. X] = true
player.x = X
remember(-16, { water = 1 }, "PB" .. X)
lack = { food = 0, water = 0.9 }
npc.lootNow = 0
Q.think(npc, K.Loot.stock(npc.body), { "food", "water" })
local go = Q.choose(npc, K.Loot.stock(npc.body), { "food", "water" })
assert(plan().purpose == "food" and go.kind == "known", "water on the way is all right, " .. go.kind)
npc.known.trust = 0.6
assert(Q.choose(npc, K.Loot.stock(npc.body), { "food", "water" }).kind == "house", "but not that far")

-- too late: it stays; thirst does not wait; outside it goes on
begin(19)
newHouse("PA" .. X, X + 15, 6000, { "parlour" })
player.x = X
lack = { food = 0.2 }
again() tick(200)
assert(not npc.heading and npc.notYet == "late", "too late: " .. tostring(npc.notYet))
story = told()
has(story, "it gets dark in 1.0 h, and that would take 0.5: not today any more")
npc.body.stats.THIRST = 0.55
again() untilTrue(100, function() return npc.heading end)
assert(npc.heading, "it has to")

-- before it goes: something to eat and drink, once
begin(8)
newHouse("PA" .. X, X + 15, 6000, { "parlour" })
player.x = X
lack = { bandage = 0 }
local loaf, flask = newFood("Bread", 0.6), newDrink("WaterBottle", 0.8, "water")
npc.body.inventory:put(loaf) npc.body.inventory:put(flask)
npc.body.stats.HUNGER, npc.body.stats.THIRST = 0.1, 0.09
again()
untilTrue(40, function() return npc.notYet == "packing" end)
assert(npc.notYet == "packing" and not npc.heading, "first it eats: " .. tostring(npc.notYet))
untilTrue(1500, function() return npc.heading end)
assert(npc.heading and npc.body.stats.HUNGER < Q.HUNGER and npc.body.stats.THIRST < Q.THIRST, "then it goes: " .. npc.body.stats.HUNGER .. " " .. npc.body.stats.THIRST)
has(told(), "before I go I eat and drink something")
assert(plan().packed and not npc.packing, "once a day")
-- and it does not wait for ever
npc.known.plan.packed, npc.body.stats.HUNGER = nil, 0.1
assert(select(2, Q.hindrance(npc, 0)) == "packing" and select(2, Q.hindrance(npc, Q.PACK_MS - 1)) == "packing" and not Q.hindrance(npc, Q.PACK_MS), "no longer than that")
-- without food there is nothing to wait for
npc.known.plan.packed, npc.packing, lack = nil, nil, { food = 0, water = 0 }
assert(not Q.hindrance(npc, 0), "nothing to eat")

-- a storm: it waits some hours when it can afford that
begin(8)
lack = { food = 1, water = 1, bandage = 0 }
again() tick(3)
rain = 0.7
assert(select(2, Q.hindrance(npc, 0)) == "storm", "waits")
hours = hours + 3.1
assert(not Q.hindrance(npc, 0), "not all day")
begin(8)
lack = { food = 1, water = 0.1, bandage = 0 }
again() tick(3)
thunder = true
assert(not Q.hindrance(npc, 0), "no water: it has to go")
lack = { food = 1, water = 1, bandage = 0 }
assert(select(2, Q.hindrance(npc, 0)) == "storm", "thunder")
thunder = nil
assert(not Q.hindrance(npc, 0), "over")

-- three times for nothing: something else
begin(8)
lack = { food = 0.2, water = 0.9 }
again() tick(3)
assert(plan().purpose == "food")
for i = 1, 3 do
    assert(plan().purpose == "food", "still")
    Q.setOut(npc, K.Loot.stock(npc.body), "house", 20)
    Q.arrived(npc)
    Q.back(npc, K.Loot.stock(npc.body), { "food", "water" })
end
assert(plan().purpose == "water" and plan().given.food and plan().vain == 3, "gives it up: " .. plan().purpose)
has(told(), "3 ways for nothing, I give that up for today: food. Now: water, I have water for 0.9 days")
-- something found counts from the beginning again; not got there is no reason to think ill of shops
Q.setOut(npc, K.Loot.stock(npc.body), "sign", 20)
Q.back(npc, K.Loot.stock(npc.body), { "food", "water" })
has(told(), "I did not get there")
assert(plan().missed == 1 and not npc.known.hope, "that says nothing about shops")
Q.setOut(npc, K.Loot.stock(npc.body), "sign", 20)
Q.arrived(npc)
lack.water = 0.98
Q.back(npc, K.Loot.stock(npc.body), { "food", "water" })
assert(plan().missed == 0 and near(npc.known.hope, 1.15), "worth it")
-- whoever has slept on the way learns nothing about time
local count = npc.known.count
Q.setOut(npc, K.Loot.stock(npc.body), "house", 20)
Q.arrived(npc)
hours = hours + 7
Q.back(npc, K.Loot.stock(npc.body), { "food", "water" })
assert(npc.known.count == count, "that was no way")

-- enough of it, hurt, well again, and thirst that cannot wait
begin(8)
lack = { food = 0.2, water = 2 }
again() tick(3)
lack = { bandage = 0 }
again() tick(3)
assert(plan().purpose == "bandage")
has(told(), "enough of that for now, food. Now: bandage, I have 0 bandages")
npc.frail = "health 40"
Q.think(npc, K.Loot.stock(npc.body), { "bandage" })
assert(plan().purpose == "rest" and not Q.purpose(npc))
npc.frail = nil
Q.think(npc, K.Loot.stock(npc.body), { "bandage" })
assert(plan().purpose == "bandage")
npc.known.plan.purpose, lack = "food", { food = 0.6, water = 0 }
npc.body.stats.THIRST = 0.4
Q.think(npc, K.Loot.stock(npc.body), { "food", "water" })
assert(plan().purpose == "water", "that cannot wait")
npc.body.stats.THIRST = 0
-- all it needs: the road, or home
lack = {}
Q.think(npc, K.Loot.stock(npc.body), {})
assert(plan().purpose == "on")
begin(8, "hard", "settler")
again() tick(3)
assert(plan().purpose == "home", "a settler stays")

-- somebody with a home turns back in time
npc.known.home = { id = "P" .. X, x = X + 2, y = 6002, z = 0 }
assert(not K.Road.homeTime(npc), "it is at home")
newHouse("PA" .. X, X + 20, 6000, { "parlour" })
newHouse("PC" .. X, X + 32, 6000, { "parlour" })
player.x = X + 15
npc.body.x = X + 22.5
npc.known.houses["PA" .. X], npc.known.rooms["PA" .. X .. "parlour"] = true, true
assert(not K.Road.homeTime(npc), "early in the day")
hours = 2400 + 18.95
assert(K.Road.homeTime(npc), "time to go home")
lack = { food = 0.2 }
npc.homeAt = nil
again()
untilTrue(200, function() return npc.order.own end)
assert(npc.order.own and npc.order.x < X + 5, "home, not into the next house: " .. tostring(npc.order.x))

-- outside with the night coming: into any house
begin(19.5)
K.Leisure.think = rests
newHouse("PA" .. X, X + 15, 6000, { "parlour" })
npc.known.houses["PA" .. X] = true
npc.body.x, npc.body.y, player.x = X + 11, 6012, X + 8
npc.denAt, npc.dens = nil, nil
npc.known.houses["P" .. X] = true
again()
untilTrue(300, function() return npc.order.own end)
assert(npc.order.own, "under a roof")
has(told(), "it gets dark, and I am out here: into that house")

-- it is saved, and the debug window shows it
begin(8)
lack = { food = 0.2 }
again() tick(3)
npc.known.count, npc.known.hope, npc.known.days = 1.5, 0.5, { { at = 1, purpose = "water", trips = 2, vain = 1, food = 0.5, water = 1, health = 90 } }
K.Save.stored = {}
reload() tick(3)
npc = K.npcs[1]
assert(plan() and plan().purpose == "food" and npc.known.count == 1.5 and #npc.known.days == 1, "after loading")
has(Q.describe(npc), "food; 0 ways, 0 for nothing; dark in 12.0 h; counts 150% of the time, expects 50% of shops")
Q.tell(npc)
has(told(), "day 1 of those I remember: water; 2 ways, 1 for nothing; in the evening food 50%, water 1.0 l, health 90")
Q.anew(npc)
assert(not plan())
untilTrue(200, plan)
assert(plan(), "a new one")
npc.gear, npc.loot = nil, nil
for i = 1, 12 do npc.known.plan, hours = nil, 2400 + 24 * i + 8 again() tick(3) hours = hours + 13 again() tick(3) end
assert(#npc.known.days == Q.DAYS, "not all the days: " .. #npc.known.days)

-- the shop behind a nearer house is seen, too; for clothes it goes to other shops than for food
begin(8)
newHouse("PA" .. X, X - 16, 6000, { "parlour" })
newHouse("PB" .. X, X + 18, 6000, { "grocery" })
newHouse("PC" .. X, X - 28, 6000, { "clothingstore" })
player.x = X
lack = { food = 0.2 }
npc.lootNow = 0
Q.think(npc, K.Loot.stock(npc.body), { "food" })
go = Q.choose(npc, K.Loot.stock(npc.body), { "food" })
assert(go.kind == "sign" and go.way.sign == "grocery", "the shop farther off: " .. go.kind)
lack = { cold = true }
Q.think(npc, K.Loot.stock(npc.body), { "clothes" })
go = Q.choose(npc, K.Loot.stock(npc.body), { "clothes" })
assert(go.kind == "sign" and go.way.sign == "clothingstore", "for clothes: " .. go.kind)
npc.known.hope = 0.2
assert(Q.choose(npc, K.Loot.stock(npc.body), { "clothes" }).kind == "house", "it expects little of shops")

-- the thirsty one needs water sooner than its bottle says
lack = { food = 0.4, water = 0.7 }
assert(near(Q.light(), 12))
npc.known.plan = nil
Q.think(npc, K.Loot.stock(npc.body), { "food", "water" })
assert(plan().purpose == "food")
npc.known.plan, npc.body.stats.THIRST = nil, 0.3
Q.think(npc, K.Loot.stock(npc.body), { "food", "water" })
assert(plan().purpose == "water", "thirsty: " .. plan().purpose)
-- dying of it, it does not give up; nor is anything new begun in the evening
npc.body.stats.THIRST = 0.55
plan().missed = 2
Q.setOut(npc, K.Loot.stock(npc.body), "house", 20)
Q.back(npc, K.Loot.stock(npc.body), { "food", "water" })
assert(plan().purpose == "water" and plan().missed == 3, "goes on looking")
npc.body.stats.THIRST, plan().missed = 0, 2
Q.setOut(npc, K.Loot.stock(npc.body), "house", 20)
hours, story = 2400 + 21, told()
Q.think(npc, K.Loot.stock(npc.body), { "food", "water" })
story = told()
assert(plan().closed and plan().purpose == "water", "the day was for water")
hasnt(story, "I give that up")

-- moving on is only the way, and it is over when it is there with all it needs
begin(8)
again() tick(3)
assert(plan().purpose == "on")
newHouse("PB" .. X, X + 20, 6000, { "parlour" })
player.x = X + 10
npc.known.camp = { id = "P" .. X, till = 0 }
again()
untilTrue(100, function() return npc.heading end)
local trip = plan().trip
assert(trip and trip.kind == "on" and trip.est < 0.15, "on the road: " .. tostring(trip and trip.est))
untilTrue(600, function() return not npc.heading end)
again() tick(5)
assert(not plan().trip and plan().vain == 0, "it is there")

-- home it goes in the evening, too, and without a meal first
begin(19, nil, "settler")
npc.known.home = { id = "elsewhere", x = X + 12, y = 6002, z = 0 }
newHouse("PH" .. X, X + 10, 6000, { "parlour" })
npc.known.home.id = "PH" .. X
npc.known.houses["PH" .. X] = true
player.x = X
npc.lootNow, npc.homeAt = 0, nil
Q.think(npc, K.Loot.stock(npc.body), {})
npc.body.stats.HUNGER = 0.1
assert(select(2, Q.hindrance(npc, 0)) == "late" and not Q.hindrance(npc, 0, true), "nothing keeps it from going home")
npc.body.stats.HUNGER = 0
again()
untilTrue(100, function() return npc.order.own end)
assert(npc.order.own and npc.order.x == X + 12, "home before dark")

K.Loot.stock, K.Leisure.think, hours, dawn, dusk, rain, thunder, throng = stocked, rests, nil, nil, nil, nil, nil, nil
end
days()

-- the life of those with a home: stores, and boards over the windows (KinWastes/Home)
function homes()
local H, Q, X = K.Home, K.Plan, 90000
local whole, upto = told, 0
local function told()
    local all = whole()
    if #all < upto then upto = 0 end
    local new = all:sub(upto + 1)
    upto = #all
    return new
end
local function has(story, line) assert(story:find(line, 1, true), line .. " is missing in: " .. story:sub(-1500)) end
local function hasnt(story, line) assert(not story:find(line, 1, true), line .. " should not be in: " .. story:sub(-1500)) end
local rests, chest = K.Leisure.think, nil
-- In its home by day, all searched, with a cupboard for the stores
local function begin(clock, life, names)
    X = X + 300
    hours, dawn, dusk, throng, zombie, brittle = 4800 + (clock or 10), 6, 20, nil, nil, nil
    row("H" .. X, X, 6000, names)
    npc.body.back = newBag("Bag_Schoolbag")
    npc.body.x, npc.body.y = X + 2.5, 6002.5
    npc.past = { year = "hard", trade = "cook", life = life or "settler" }
    K.Leisure.think = function() return false end
    K.Loot.memory(npc).home = { id = "H" .. X, x = X + 2, y = 6002, z = 0 }
    npc.known.houses["H" .. X] = true
    for _, name in ipairs(names or { "kitchen" }) do npc.known.rooms["H" .. X .. name] = true end
    chest = newContainer(square(X, 6000, 0), "wardrobe", {})
    chest.explored = true
    npc.known.searched[K.Loot.markOf(chest, square(X, 6000, 0))] = true
    npc.body.shoes = newItem("Shoes_TrainerTINT", "Clothing")
    npc.body.shoes.getCondition, npc.body.shoes.getConditionMax = function() return 5 end, function() return 5 end
    npc.gearAt, npc.lootAt, npc.houseAt = 1e15, nil, nil
    npc.body.hand = bat
    told()
end
local function pockets() return npc.body.inventory end
local function bag() return npc.body.back:getInventory() end
local function give(count, make, to) for _ = 1, count do (to or pockets()):put(make()) end end
local function can(still) return function() return newFood("Ham", still or 1, { getActualWeight = 0.5 }) end end
local function bandage() return newItem("RippedSheets", nil, 2) end
local function water() return newDrink("WaterBottle", 1, "water") end
local function kit() give(3, can()) give(2, water) give(8, bandage) end
local function stock() return K.Loot.stock(npc.body) end
local function material(name) return MATERIAL[name] end
local function again() npc.lootAt, npc.houseAt, npc.gearAt, npc.windowsAt = nil, nil, 1e15, nil end

-- a wanderer has none, and wants no more than before
begin(10, "wanderer")
assert(stock().home == nil and K.Loot.limit(stock(), "food") == 3 and H.describe(npc) == "none")
kit() give(4, can())
again() tick(100)
assert(chest:getItems():size() == 0, "a wanderer keeps all with it")
assert(H.judge(MATERIAL.Plank(), stock()) == false and K.Loot.judge(npc.body, MATERIAL.Nails(), stock()) == nil)

-- what is beyond its own stock goes into the cupboard, out of pockets and bag; it knows what is there
begin()
kit() give(4, can()) give(3, water) give(3, bandage)
again()
untilTrue(300, function() return chest:getItems():size() >= 10 end)
tick(30)
assert(chest:count("Ham") == 4 and chest:count("WaterBottle") == 3 and chest:count("RippedSheets") == 3, "into the stores: " .. chest:count("Ham") .. " " .. chest:count("WaterBottle") .. " " .. chest:count("RippedSheets"))
assert(pockets():count("Ham") == 3 and pockets():count("WaterBottle") == 2 and pockets():count("RippedSheets") == 8, "its own it keeps")
local story = told()
has(story, "my stores go in here: wardrobe at " .. X .. ",6000,0")
has(story, "into my stores, wardrobe at " .. X .. ",6000: ")
has(story, "There is now food for 400%, 3.0 l to drink, 3 bandage")
local stash = npc.known.home.stash[1]
assert(stash.has.food == 4 and stash.has.water == 3 and stash.has.things == 10 and #npc.known.home.stash == 1)
onDisk(npc.known)
-- so much more it still wants: 3 + 6 - 4
assert(near(K.Loot.limit(stock(), "food"), 5) and near(K.Loot.limit(stock(), "water"), 3) and near(K.Loot.limit(stock(), "bandage"), 9), "limits")
local s = stock()
s.laden = true
assert(K.Loot.limit(s, "food") == 1, "laden it wants no more than it needs")
assert(select(1, Q.days(stock())) > 10, "the days count what is at home")
-- it leaves its own cupboard alone, others too, unless they starve
assert(H.private(npc, stash.mark) and not H.private(npc, "another"))
local thief = { body = newBody(X + 3, 6003, 0), known = { searched = {} } }
table.insert(K.npcs, thief)
assert(H.private(thief, stash.mark), "not what belongs to somebody")
thief.body.stats.HUNGER = 0.6
assert(not H.private(thief, stash.mark), "starving it does")
table.remove(K.npcs)
npc.known.searched[stash.mark] = nil
again() tick(100)
assert(chest:count("Ham") == 4 and not (npc.loot and npc.loot.container == chest), "does not search its own stores")

-- a trifle is not worth it; what it keeps is what rots first
begin()
kit() give(1, function() return newFood("Crisps", 0.1, { getActualWeight = 0.1 }) end)
again() tick(300)
assert(chest:getItems():size() == 0 and not npc.known.home.stash, "a trifle " .. tostring(pockets():count("Crisps")) .. K.Loot.describe(npc))
local loose, heavy = H.surplus(npc, stock())
assert(#loose == 1 and near(heavy, 0.1), "one thing too much: " .. #loose)
-- cans it cannot open stay at home, all of them
begin()
give(2, water) give(8, bandage) give(4, function() return newTin("TinnedBeans") end)
again() tick(200)
assert(chest:count("TinnedBeans") == 4 and npc.known.home.stash[1].has.shut > 0 and npc.known.home.stash[1].has.food == 0, "cans: " .. chest:count("TinnedBeans"))
begin()
give(3, can()) give(3, function() return newFood("Steak", 1, { getOffAgeMax = 5, getActualWeight = 2 }) end)
again() tick(150)
assert(chest:count("Ham") == 3 and pockets():count("Steak") == 3, "what lasts goes into the cupboard: " .. chest:count("Ham"))

-- laden: down to what it needs for a day
begin()
npc.body.load = 10
kit()
again() tick(200)
assert(pockets():count("Ham") == 1 and chest:count("Ham") == 2 and pockets():count("WaterBottle") == 1 and pockets():count("RippedSheets") == 5, "makes itself light")
npc.body.load = 5
again() tick(100)
assert(pockets():count("Ham") == 1, "and does not take it all out again")

-- short of something at home: out of the stores, and no more than its stock
begin()
npc.known.home.stash = { { mark = K.Loot.markOf(chest, square(X, 6000, 0)), x = X, y = 6000, z = 0, name = "wardrobe" } }
give(5, can(), chest) give(4, water, chest) give(9, bandage, chest)
npc.known.home.stash[1].has = { food = 5, raw = 0, shut = 0, water = 4, bandage = 9, hammer = 0, nails = 0, boards = 0, things = 18 }
again()
untilTrue(300, function() return pockets():count("Ham") + bag():count("Ham") > 0 end)
tick(100)
assert(stock().food == 3 and stock().water == 2 and stock().bandage == 8, "takes its stock: " .. stock().food .. " " .. stock().water .. " " .. stock().bandage)
assert(chest:count("Ham") == 2)
story = told()
has(story, "out of my stores, wardrobe")
hasnt(story, "somebody has been")
-- somebody was at it: it sees that when it opens it
chest:Remove(chest:getItems():get(0))
for i = pockets():getItems():size() - 1, 0, -1 do pockets():Remove(pockets():getItems():get(i)) end
for i = bag():getItems():size() - 1, 0, -1 do bag():Remove(bag():getItems():get(i)) end
assert(stock().home.food == 2, "it does not know yet")
again() tick(200)
has(told(), "somebody has been at my stores in wardrobe at " .. X .. ",6000: 1 things fewer")
-- the cupboard itself is gone
square(X, 6000, 0).things = {}
npc.known.home.stash[1].has.food = 3
for i = bag():getItems():size() - 1, 0, -1 do bag():Remove(bag():getItems():get(i)) end
again() tick(60)
has(told(), "my stores are gone: wardrobe")
assert(#npc.known.home.stash == 0 and stock().home.food == 0)

-- out there and short of it: home, not into the next house
begin()
newHouse("N" .. X, X + 25, 6000, { "parlour" })
npc.known.home.stash = { { mark = "?", x = X, y = 6000, z = 0, name = "wardrobe", has = { food = 5, raw = 0, shut = 0, water = 0, bandage = 0, hammer = 0, nails = 0, boards = 0, things = 5 } } }
give(2, water) give(8, bandage)
npc.body.x = X + 14.5
player.x = X + 14
again() untilTrue(100, function() return npc.order.own end)
assert(npc.order.own and npc.order.x == X + 2, "goes home for it: " .. tostring(npc.order.x))
has(told(), "I am short of food, and there is some at home")
-- raw or shut things are of no use without a fire or an opener
npc.known.home.stash[1].has.food, npc.known.home.stash[1].has.raw, npc.known.home.stash[1].has.shut = 0, 5, 5
Npc.rest(npc)
npc.homeAt = nil
assert(not H.turnBack(npc, now, nil, stock()), "nothing it could eat there")

-- its stores make it look further by day, when others have enough
begin()
newHouse("N" .. X, X + 15, 6000, { "parlour" })
kit()
again() untilTrue(200, function() return npc.heading end)
assert(npc.heading and npc.heading.house == "N" .. X, "out for the stores")
has(told(), "for a stock of bandage, food, water")
-- for the stores it goes back to what it remembers, too
begin()
npc.known.home.stash = { { mark = "?", x = X, y = 6000, z = 0, name = "wardrobe", has = { food = 0, raw = 0, shut = 0, water = 4, bandage = 4, hammer = 0, nails = 0, boards = 0, things = 5 } } }
kit()
npc.known.places = { { mark = "f", x = X + 20, y = 6002, z = 0, at = hours, food = 2, name = "crate" } }
again() untilTrue(200, function() return npc.heading end)
assert(npc.heading and npc.heading.recall and npc.heading.recall.mark == "f", "to what it left there")
-- with the stores full it stays
begin()
newHouse("N" .. X, X + 15, 6000, { "parlour" })
kit()
npc.known.home.stash = { { mark = "?", x = X, y = 6000, z = 0, name = "wardrobe", has = { food = 6, raw = 0, shut = 0, water = 4, bandage = 4, hammer = 0, nails = 0, boards = 0, things = 5 } } }
again() tick(200)
assert(not npc.heading and npc.content and npc.known.plan.purpose == "home", "stays at home: " .. npc.known.plan.purpose)
-- a tap at home is as good as bottles
npc.known.home.stash[1].has.water = 0
assert(K.Loot.limit(stock(), "water") == 6)
npc.known.places = { { tap = true, mark = "t", x = X, y = 6001, z = 0, at = hours, house = "H" .. X } }
assert(K.Loot.limit(stock(), "water") == 2, "a tap")
npc.known.places[1].house = "elsewhere"
assert(K.Loot.limit(stock(), "water") == 6, "not in this house")
-- given up for today: no more ways for the stores alone
npc.known.plan.purpose = "water"
for _ = 1, 3 do
    Q.setOut(npc, stock(), "house", 20)
    Q.arrived(npc)
    Q.back(npc, stock(), { "water" })
end
again() tick(100)
assert(not npc.heading and npc.known.plan.purpose == "home" and Q.stays(npc, stock()), "enough for today: " .. npc.known.plan.purpose)
npc.known.plan.closed = true
assert(not Q.stays(npc, stock()))
npc.known.plan.closed = nil

-- windows: the last one stays free, those without glass first, by day only
local function windowed(clock)
    begin(clock)
    kit()
    npc.known.home.stash = { { mark = K.Loot.markOf(chest, square(X, 6000, 0)), x = X, y = 6000, z = 0, name = "wardrobe",
        has = { food = 6, raw = 0, shut = 0, water = 4, bandage = 4, hammer = 0, nails = 0, boards = 0, things = 0 } } }
    local a, b, c = newWindow(square(X, 6002, 0)), newWindow(square(X + 4, 6002, 0)), newWindow(square(X + 4, 6004, 0))
    return a, b, c
end
local a, b, c = windowed()
c.smashed = true
again() tick(5)
assert(npc.known.home.wants == 4, "two windows, two boards each: " .. tostring(npc.known.home.wants))
has(told(), "my house has 3 windows on the ground floor, it takes 4 more boards; one window stays free")
-- what it needs for that
local need = H.needs(stock())
assert(need[1] == "hammer" and need[2] == "nails" and need[3] == "boards" and #need == 3)
again() tick(5)
local function judged(name) return K.Loot.judge(npc.body, MATERIAL[name](), stock()) end
assert(judged("Hammer") == "hammer" and judged("Plank") == "boards" and judged("Nails") == "nails" and judged("NailsBox") == "nails")
assert(Q.signs(npc) and npc.known.plan.purpose == "hammer", "that is what the day is for: " .. npc.known.plan.purpose)
local shed = { getRooms = function() return list({ { getName = function() return "shed" end } }) end }
assert(Q.signs(npc)(shed) > 0, "a shed has tools")
give(1, material("Hammer")) give(3, material("Plank")) give(9, material("Nails"))
s = stock()
assert(s.hammer and s.boards == 3 and s.nails == 9 and #s.weapons == 1, "material is no weapon: " .. #s.weapons)
assert(judged("Plank") == "boards" and judged("Hammer") ~= "hammer" and judged("Nails") == nil)
noises, nailed = 0, 0
again()
untilTrue(400, function() return nailed == 1 end)
assert(c.boards and c.boards.count == 1 and not a.boards, "the one without glass first")
untilTrue(400, function() return nailed == 2 end)
tick(5)
assert(a.boards and a.boards.count == 1 or b.boards and b.boards.count == 1, "one on each")
untilTrue(400, function() return nailed == 3 end)
tick(60)
assert(nailed == 3 and pockets():count("Plank") == 0 and pockets():count("Nails") == 3, "a board and two nails each: " .. pockets():count("Nails"))
assert(noises == 3 and heard == "Hammering" and npc.body.xp.Woodwork == 30 and npc.body.works == "heavy", "loud, and it learns: " .. noises .. " " .. tostring(npc.body.xp.Woodwork))
assert(not (a.boards and b.boards), "one stays free")
assert(npc.known.home.wants == 1, "one more board: " .. npc.known.home.wants)
story = told()
has(story, "nailed a board over the window at " .. X + 4 .. ",6004, 1 on it now")
has(story, "nailed a board over the window at " .. X + 4 .. ",6004, 2 on it now")
give(2, material("Plank"))
again() tick(400)
assert(nailed == 4 and npc.known.home.wants == 0, "done: " .. nailed)
assert(#H.needs(stock()) == 0, "nothing more")
assert(chest:count("Plank") == 1 and chest:count("Hammer") == 1, "what is left goes into the stores")
assert(pockets():count("Nails") == 1, "nails stay in the pocket")

-- out of the stores and out of the bag, a box of nails
a, b = windowed()
give(1, material("Hammer"), bag()) give(2, material("Plank"), chest) give(1, material("NailsBox"), chest)
local h = npc.known.home.stash[1].has
h.boards, h.nails, h.things = 2, 100, 3
nailed = 0
again()
untilTrue(1200, function() return nailed == 2 end)
assert(nailed == 2, "fetches it: " .. nailed .. " " .. tostring(npc.state) .. told())
assert(pockets():count("NailsBox") + bag():count("NailsBox") + chest:count("NailsBox") == 0, "the box is open")

-- not at night, not with one of them about, not out of breath
for _, case in ipairs({ "night", "zombies", "breath", "crowd", "frail" }) do
    a, b = windowed(case == "night" and 22 or 10)
    give(1, material("Hammer")) give(2, material("Plank")) give(4, material("Nails"))
    if case == "zombies" then throng = function() return 1 end end
    if case == "breath" then npc.body.stats.ENDURANCE = 0.45 K.Needs.think, rested = function() return false end, K.Needs.think end
    if case == "crowd" then npc.known.places = { { mark = "c", crowd = 5, x = X + 5, y = 6005, z = 0, at = hours } } K.Memory.look, looked = function() end, K.Memory.look end
    if case == "frail" then health = 60 end
    nailed = 0
    again() tick(300)
    assert(nailed == 0 and not a.boards and not b.boards, "no hammering: " .. case)
    hasnt(told(), "they hear me")
    if case == "breath" then K.Needs.think = rested end
    if case == "crowd" then K.Memory.look = looked end
    health, throng = 100, nil
end
-- they come while it hammers: it stops
a, b = windowed()
give(1, material("Hammer")) give(2, material("Plank")) give(4, material("Nails"))
nailed = 0
again()
untilTrue(400, function() return npc.action and npc.action.window end)
throng = function() return 1 end
tick(3)
assert(not (npc.housework and npc.housework.kind == "board") and npc.boardAt > now and nailed == 0, "they hear it")
has(told(), "they hear me: no more hammering for now")
throng = nil
-- the board falls off, three times: that window is left alone
a, b = windowed()
give(1, material("Hammer")) give(8, material("Plank")) give(16, material("Nails"))
brittle, nailed = true, 0
again()
untilTrue(1500, function() return npc.unboarded end)
assert(npc.unboarded and nailed == 3, "gives it up: " .. nailed)
has(told(), "PROBLEM the board does not hold")
brittle = nil
-- somebody has closed them already, or from outside with metal
a, b, c = windowed()
a.barricaded, a.boards = true, newBarricade(4)
b.barricaded, b.boards = true, newBarricade(1, true)
again() tick(5)
assert(npc.known.home.wants == 0, "one is open, that is the way out: " .. npc.known.home.wants)
c.barricaded, c.boards = true, newBarricade(1)
again() tick(5)
assert(npc.known.home.wants == 1, "one that was begun: " .. npc.known.home.wants)

-- the hammer is a weapon for somebody without one; boards are no arsenal
begin()
npc.body.hand, bat.gone = nil, true
npc.known.home.wants = 4
for i = pockets():getItems():size() - 1, 0, -1 do pockets():Remove(pockets():getItems():get(i)) end
give(1, material("Hammer")) give(2, material("Plank"))
s = stock()
assert(s.weapon and s.weapon.kind == "Hammer" and s.best > 0 and s.hammer == s.weapon, "better than nothing")
give(1, function() return newWeapon("Axe", 2) end)
s = stock()
assert(s.weapon.kind == "Axe" and #s.weapons == 1, "with an axe they are tools again")
bat.gone = nil

-- things of that kind it has left somewhere come to its mind
begin()
npc.known.home.wants = 4
K.Memory.left(npc, { mark = "m1", name = "crate", square = square(X + 20, 6002, 0), taken = 0,
    container = { getItems = function() return list({ MATERIAL.Plank(), MATERIAL.Plank(), MATERIAL.NailsBox() }) end } })
local p = npc.known.places[#npc.known.places]
assert(p.build.boards == 2 and p.build.nails == 100, "keeps it in mind")
onDisk(npc.known)
npc.lootNow = 0
local best = K.Memory.best(npc, stock(), { "boards" })
assert(best and best.what == "boards" and best.place == p, "and goes there")
assert(not K.Memory.best(npc, stock(), { "hammer" }))
npc.past.life = "wanderer"
K.Memory.left(npc, { mark = "m2", name = "crate", square = square(X + 20, 6002, 0), taken = 0, container = { getItems = function() return list({ MATERIAL.Plank() }) end } })
assert(npc.known.places[#npc.known.places].mark ~= "m2", "a wanderer does not care")

-- a second cupboard when the first is full; none that is too small, a stove or locked
begin()
chest.most = 0
local stove = newContainer(square(X + 1, 6000, 0), "stove", {})
local small = newContainer(square(X + 2, 6000, 0), "counter", {}) small.most = 5
local locked = newContainer(square(X + 3, 6000, 0), "locker", {}) locked.locked = true
local big = newContainer(square(X + 4, 6000, 0), "crate", {}) big.explored = true
for i = 1, 4 do npc.known.searched[K.Loot.markOf(({ stove, small, locked, big })[i], square(X + i, 6000, 0))] = true end
kit() give(4, can())
again() tick(250)
assert(big:count("Ham") == 4 and npc.known.home.stash[1].name == "crate", "the one with room")
-- no room at all is said once
begin()
chest.most = 9
kit() give(4, can())
again() tick(50) again() tick(50)
local _, times = told():gsub("no room for more stores in my house", "")
assert(times == 1, "said once: " .. times)

-- all of it by itself: out for supplies and boards, home with them, into the cupboard and onto the windows
begin()
newHouse("N" .. X, X + 15, 6000, { "shed" })
player.x = X + 8
npc.gearAt = nil
local left, right = newWindow(square(X, 6002, 0)), newWindow(square(X + 4, 6002, 0))
local crate = newContainer(square(X + 17, 6001, 0), "crate", { newFood("Ham", 1, { getActualWeight = 0.5 }), newFood("Ham", 1, { getActualWeight = 0.5 }), newFood("Ham", 1, { getActualWeight = 0.5 }),
    MATERIAL.Hammer(), MATERIAL.Plank(), MATERIAL.Plank(), MATERIAL.NailsBox(), newDrink("WaterBottle", 1, "water"), newDrink("WaterBottle", 1, "water") })
kit()
again()
nailed = 0
local spent = untilTrue(6000, function() return nailed == 2 and chest:count("Ham") == 3 and chest:count("WaterBottle") == 2 end)
assert(spent < 6000, "a day of a settler: " .. nailed .. " boards, " .. chest:count("Ham") .. " " .. chest:count("WaterBottle") .. " of 3 and 2, left in the crate " .. crate:getItems():size() .. "; " .. tostring(npc.state) .. told():sub(-3000))
story = told()
hasnt(story, "PROBLEM") hasnt(story, "ERROR")
local grip = grips
again() tick(1500)
assert(grips <= grip + 2, "and then it is quiet, nothing goes to and fro: " .. grips - grip .. told():sub(-3000))

-- something comes in between: it begins anew
begin()
kit() give(4, can())
again()
untilTrue(200, function() return npc.housework end)
npc.action = nil
ISTimedActionQueue.clear(npc.body)
npc.housework.action = {}
assert(not H.work(npc, now, nil) and not npc.housework, "not its own action any more")
again() tick(200)
assert(chest:count("Ham") == 4, "in the end it is done")

-- the bag takes boards, nails stay in the pocket, one by one that would take for ever
begin()
npc.known.home.wants = 4
npc.body.hand = nil
npc.gearAt = nil
H.start, started = function() return false end, H.start
give(1, material("Plank")) give(2, material("Nails"))
tick(200)
assert(bag():count("Plank") == 1 and pockets():count("Nails") == 2, "boards into the bag: " .. bag():count("Plank"))
H.start = started

-- the debug window
begin(10, "wanderer")
npc.known.home = nil
H.settle(npc)
assert(npc.past.life == "settler" and npc.known.home.id == "H" .. X, "at home here")
H.give(npc)
assert(pockets():count("Hammer") == 1 and pockets():count("Plank") == 2 and pockets():count("Nails") == 8)
assert(H.describe(npc):find("boards still wanted for the windows: not looked yet", 1, true), H.describe(npc))
npc.body.x = X + 30.5
H.settle(npc)
has(told(), "but this is no house")
assert(npc.known.home.id == "H" .. X)

K.Leisure.think, hours, dawn, dusk, throng = rests, nil, nil, nil, nil
end
homes()

-- what the long run of 0.0.41 has shown
function hunted()
local X, whole, upto = 100000, told, 0
local rests, away = K.Leisure.think, KinNative.retreat
hours, dawn, dusk = 5000 + 10, 6, 20
local function told()
    local all = whole()
    if #all < upto then upto = 0 end
    local new = all:sub(upto + 1)
    upto = #all
    return new
end
local function out(more)
    X = X + 100
    K.npcs, live, zombie, crowd, swarm, thumps, exit = {}, {}, nil, nil, nil, nil, nil
    player.x, player.y = X, 7000
    npc = spawnFree(square(X, 7000, 0))
    npc.noLoot, npc.gearAt = true, 1e15
    tick(2)
    told()
end
local function near(gap, speed)
    zombie = newZombie(npc.body.x + gap, npc.body.y)
    zombie.after, zombie.speed, zombie.tough = npc.body, speed or 0.02, true
end
-- one does not let it get away: the second time it turns round and stays with that one, until it lies there
out()
KinNative.retreat = function() npc.body.x = X + 0.5 return square(X + 20, 7000, 0) end
near(1)
zombie.speed, swarm = 1, 8
local breaks, turnedAt = 0, nil
for i = 1, 400 do
    local before = npc.state
    npc.body.x = X + 0.5
    if zombie then zombie.x = X + 1.3 end
    tick(1)
    if npc.state == "breaking free" and before ~= npc.state then breaks = breaks + 1 end
    if not turnedAt and npc.noFlight and npc.fighting and npc.fighting.turnedOn then turnedAt = i break end
end
local story = told()
assert(turnedAt and breaks == 2, "held twice, then it turns round: " .. breaks .. " " .. npc.state)
assert(story:find("it does not let me get away: that one first", 1, true), story:sub(-800))
hows = {}
for _ = 1, 60 do
    npc.body.x, zombie.x = X + 0.5, X + 1.3
    tick(1)
    assert(npc.state ~= "fleeing" and npc.state ~= "breaking free", "stays with it: " .. npc.state)
end
assert((hows.weapon or 0) > 0, "and strikes")
zombie.down = true
tick(10)
assert(not npc.noFlight, "it lies there: now the way is free")
-- with more of them about it runs all the same
out()
near(1)
zombie.speed, swarm, crowd = 1, 8, 3
for _ = 1, 300 do
    npc.body.x, zombie.x = X + 0.5, X + 1.3
    tick(1)
    assert(not (npc.fighting and npc.fighting.turnedOn), "not among three")
end
-- held on its way out of a window: the first time already
out()
near(1)
swarm = 8
for _ = 1, 200 do
    npc.body.x, zombie.x = X + 0.5, X + 1.3
    tick(1)
    if npc.state == "breaking free" then npc.fighting.exit = true break end
end
assert(npc.state == "breaking free", "held: " .. npc.state)
for _ = 1, 100 do
    npc.body.x, zombie.x = X + 0.5, X + 1.3
    tick(1)
    if npc.state ~= "breaking free" then break end
end
assert(npc.fighting.turnedOn == zombie and not npc.fighting.exit, "at a window at once")
KinNative.retreat = away

-- sprinters that are after somebody else are sprinters
out()
near(5, 0)
crowd, swarm = 3, 3
tick(3)
assert(told():find("3 of them, 3 fast, that makes 4.5", 1, true), "all of them are fast")
-- and three far off that are after it are three, not one
out()
near(6, 0)
local sprinters = KinNative.sprinters
KinNative.sprinters = function() return 3 end
tick(3)
KinNative.sprinters = sprinters
assert(told():find("3 of them, 3 fast, that makes 4.5", 1, true), "three are three")

-- a saucepan is no weapon: it stays, is counted as water, and nobody carries a dozen
local function pan(litres)
    local v = newVessel("Saucepan", 1, litres, nil, true)
    local w = newWeapon("Saucepan", 0.5)
    for k, f in pairs(w) do if v[k] == nil or k == "class" then v[k] = f end end
    v.hangs = "BigWeapon"
    return v
end
out()
local pockets = npc.body.inventory
local mine = pan(0.6)
npc.body.hand = nil
for _, item in ipairs({ mine, newWeapon("BaseballBat", 1), newWeapon("Crowbar", 0.9) }) do pockets:put(item) end
local s = K.Loot.stock(npc.body)
local arms = #s.weapons
assert(K.Kitchen.isVessel(mine) and s.pot == mine and math.abs(s.water - 0.6) < 0.01, "to drink from: " .. s.water)
for _, thing in ipairs(s.weapons) do assert(thing.item ~= mine, "no weapon") end
assert(K.Gear.placeFor(npc.body, mine), "it could hang on the back")
local few = K.Loot.stock(npc.body)
few.weapons, few.homeless = {}, false
assert(K.Loot.judge(npc.body, pan(0.5), few) ~= "weapon", "nor one with water in it")
local use, _, why = K.Loot.judge(npc.body, pan(0), s)
assert(use ~= "weapon", "a second one is no spare weapon: " .. tostring(why))
use = K.Loot.judge(npc.body, pan(0.5), s)
assert(use == "water" or use == nil, "but what is in it is water: " .. tostring(use))
-- with nothing else it is better than bare hands
for _, thing in ipairs(s.weapons) do pockets:Remove(thing.item) end
s = K.Loot.stock(npc.body)
assert(s.weapon == mine, "better than nothing")
assert(arms >= 2)
-- into the bag with it, not onto the belt
out()
npc.body.back = newBag("Bag_Schoolbag")
npc.body.hand = newWeapon("BaseballBat", 1)
mine = pan(0.6)
npc.body.inventory:put(npc.body.hand)
npc.body.inventory:put(mine)
npc.gearAt, npc.noLoot, npc.lootAt = nil, nil, nil
tick(200)
assert(npc.body.back:getInventory():contains(mine), "into the bag: " .. told():sub(-600))

-- pills taken out of the bag stay at hand until they are taken
out()
npc.body.back = newBag("Bag_Schoolbag")
local pills = newFood("Antibiotics", 0, { getReduceInfectionPower = 50 })
npc.body.inventory:put(pills)
npc.fetched = { item = pills, till = 1e15 }
npc.gearAt, npc.noLoot, npc.lootAt = nil, nil, nil
tick(60)
assert(npc.body.inventory:contains(pills), "stays at hand")
npc.fetched.till = 0
tick(60)
npc.gearAt, npc.noLoot, npc.lootAt = nil, nil, nil
tick(200)
assert(npc.body.back:getInventory():contains(pills), "but not longer than need be")
out()
npc.order = { kind = "hold", strict = true }
npc.body.back = newBag("Bag_Schoolbag")
npc.body.back:getInventory():put(pills)
npc.body.parts[3].foul, npc.body.parts[3].scratch, npc.body.parts[3].wrapped = true, 1, true
for _ = 1, 200 do if npc.fetched then break end tick(1) end
assert(npc.fetched and npc.fetched.item == pills, "Mend says what it has fetched")

-- somebody beats at the door, whomever he is after: nobody stays on the floor
row("K1", 101000, 7000, { "parlour" })
npc.body.x, npc.body.y, npc.noLoot, npc.gearAt = 101002.5, 7002.5, true, 1e15
tick(2)
K.Leisure.think = function(n, at, act)
    if not K.Loot.safe(n.body) then return false end
    return n.need == nil and K.Needs.sit(n, at, act, "nothing to do for now", 45000) or n.need ~= nil
end
for _ = 1, 100 do if npc.body.state == "sitonground-sitting" then break end tick(1) end
assert(npc.state == "resting", "sits: " .. npc.state)
told()
thumps = newZombie(npc.body.x + 4, npc.body.y)
tick(60)
assert(npc.state == "on guard" and npc.body.facing == thumps, "gets up and watches: " .. npc.state)
assert(told():find("one beats at the house", 1, true))
thumps.x = npc.body.x + 9
tick(60)
assert(npc.state == "resting", "too far to matter: " .. npc.state)
thumps = nil
K.Leisure.think = rests

-- no house it knows: soon a strange one will do
out()
row("K2", 101200, 7000, { "parlour" })
npc.noLoot, npc.gearAt = true, 1e15
npc.body.x = 101190.5
npc.known = npc.known or nil
K.Loot.memory(npc).been = {}
npc.dens, npc.denless, npc.denAt = nil, nil, nil
told()
tick(100)
assert(npc.denless and npc.state == "looking around", "not at once: " .. npc.state)
for _ = 1, 600 do if npc.body:getCurrentSquare().room then break end tick(1) end
assert(told():find("I have stood about out here long enough: into that house", 1, true), "in it goes: " .. npc.state)
tick(20)
assert(npc.body:getCurrentSquare().room and not npc.denless, "and forgets about it inside")
zombie, crowd, swarm, hours, dawn, dusk = nil, nil, nil, nil, nil, nil
end
hunted()

-- the journal itself: short lines, nothing twice, and room for a long run
function journal()
    local J = K.Journal
    K.npcs, live = {}, {}
    player.x, player.y = 110000, 110000
    hours = 12
    npc = Npc.spawn(square(110000, 110000, 0))
    npc.name = "Ann"
    tick(300)
    assert(#K.npcs == 1 and npc.errors == 0, "lives")
    local function lines()
        J.flush()
        local all = files[J.file]
        files[J.file] = ""
        return all
    end
    lines()
    K.note(npc, "a detail of Base.Axe, (Base.Saw) and MyBase.Thing")
    K.log("matters", npc)
    K.log("PROBLEM bad", npc)
    assert(files[J.file]:find("! 07-09 12:05", 1, true), "a problem is written at once")
    local out = lines()
    assert(out:find("^  07%-09 12:05 +[%d%.]+ | Ann              | a detail of Axe, %(Saw%) and MyBase.Thing\r\n%* 07%-09") and out:find("\n! 07%-09 12:05 +[%d%.]+ | Ann +| PROBLEM bad\r\n$"), "marks and columns: " .. out)
    -- the same again and again is one line
    local serial, count = J.serial, #J.recent
    for _ = 1, 3 do K.note(npc, "once more") end
    K.note(nil, "once more")
    out = lines()
    assert(out:find("once more  (x3)\r\n", 1, true) and out:find("| -                | once more\r\n", 1, true) and #J.recent == count + 2 and J.serial == serial + 4, "counted: " .. out)
    K.note(nil, "once more")
    assert(lines():find("once more\r\n", 1, true), "but what is written is written")
    for _ = 1, 2 do K.log("WARN odd") end
    assert(select(2, lines():gsub("WARN odd", "")) == 2, "each problem at its time")
    -- a new day has a heading
    today = 9
    K.note(nil, "early")
    K.note(nil, "later")
    out = lines()
    assert(out:find("^\r\n======== 1994%-07%-10 =+\r\n  07%-10 12:05 ") and select(2, out:gsub("====== ", "")) == 0 or select(2, out:gsub("1994", "")) == 1, "one heading: " .. out)
    today = nil
    lines()
    -- how things stand: only what has changed
    J.fact(npc, "has", "one") J.fact(npc, "has", "one") J.fact(npc, "feels", "one") J.fact(npc, "has", "two")
    out = lines()
    assert(select(2, out:gsub("has: ", "")) == 2 and out:find("feels: one", 1, true) and not out:find("(x", 1, true), "only changes: " .. out)
    -- while nothing happens nothing is written, but for what goes up by itself
    npc.noLoot, npc.fight = true, false
    tick(1300)
    lines()
    local real = K.Needs.describe
    K.Needs.describe = function() return "well" end
    tick(1300)
    lines()
    tick(1300)
    out = lines()
    assert(not out:find("Ann", 1, true), "silence: " .. out)
    -- one at a time
    local at = {}
    npc.facts, npc.nextSnapshot, npc.nextFacts = nil, 0, 0
    for _, name in ipairs({ "Loot", "Kitchen", "Needs", "Tactics" }) do
        local module, before = K[name], K[name].describe
        module.describe = function(n) at[name] = at[name] or now return before(n) end
    end
    tick(40)
    assert(at.Loot and at.Loot < at.Kitchen and at.Kitchen < at.Needs and at.Needs < at.Tactics, "not all in one moment: " .. tostring(at.Loot) .. " " .. tostring(at.Kitchen) .. " " .. tostring(at.Needs) .. " " .. tostring(at.Tactics))
    at.Loot, npc.nextSnapshot = nil, 0
    tick(40)
    assert(not at.Loot and npc.nextSnapshot > 0, "and not each time it says where it is")
    lines()
    -- walking and standing is no news, unless in a fight
    npc.bodyState = "movement"
    tick(4)
    assert(npc.bodyState == "idle" and not lines():find("body: ", 1, true), "steps")
    npc.bodyState = "climbwall"
    tick(4)
    assert(lines():find("body: climbwall -> idle", 1, true), "but this is")
    K.Needs.describe = real
    -- no file for a while: nothing is lost
    local storage = getModStorage
    getModStorage = function() return { appender = function() end } end
    K.note(nil, "waits for the disk")
    J.flush()
    getModStorage = storage
    assert(lines():find("waits for the disk", 1, true), "written later")
    -- nearly full: what matters still gets in
    local had = J.lines
    J.lines = J.MAX_LINES - 1
    K.note(npc, "the last detail")
    K.note(npc, "too much")
    K.log("matters", npc)
    out = lines()
    assert(out:find("the last detail", 1, true) and out:find("nearly full", 1, true) and out:find("matters\r\n$") and not out:find("too much", 1, true), "what matters: " .. out)
    J.lines = J.MAX_ALL
    K.log("nothing more", npc)
    assert(lines() == "", "the end")
    J.lines = had
    for _ = 1, 700 do K.note(nil, "line " .. _) end
    assert(#J.recent <= J.RECENT * 1.5 and J.recent[#J.recent].text == "line 700" and #J.pending < J.FLUSH_LINES, "kept short")
    lines()
    -- how long it has lived, over a save, and not while it was away
    hours, npc.lived, npc.livedAt = 100, 0.9, nil
    tick(4)
    hours = 101
    tick(4)
    assert(npc.lived > 0.94 and npc.lived < 0.943 and not lines():find("ALIVE", 1, true), "an hour more: " .. npc.lived)
    hours = 103
    tick(4)
    assert(lines():find("ALIVE for 1 day now: health 100, ", 1, true), "a day")
    npc.lived = 6.99
    fire("OnSave")
    hours = 203
    fire("OnGameStart")
    tick(10)
    npc = K.npcs[1]
    assert(npc.lived > 6.98 and npc.lived < 7, "the time away does not count: " .. npc.lived)
    hours = 204
    tick(4)
    assert(lines():find("ALIVE for 7 days now, THAT WAS THE GOAL: ", 1, true), "seven")
    -- the window: only what is new is added
    if K.panel then K.panel:close() K.panel = nil end
    fire("OnKeyPressed", 37)
    local w = K.panel
    local function frame(ms) now = now + (ms or 250) w:prerender() w:render() end
    local function press(key) for _, b in ipairs(w.buttons) do if b.def.key == key then b.f(b.target, b) return b end end error("no button " .. key) end
    frame()
    local list_, clears = w.log, 0
    local clear = list_.clear
    list_.clear = function(s) clears = clears + 1 clear(s) end
    local n = #list_.items
    K.note(npc, "quiet") K.log("loud", npc) K.log("loud", npc) K.log("WARN odd", npc)
    frame()
    assert(#list_.items == n + 3 and clears == 0 and list_.items[n + 1].text:find("^12:05  Ann: quiet$") and list_.items[n + 2].text:find("loud  (x2)", 1, true), "added: " .. #list_.items - n)
    assert(list_.items[n + 1].colour < list_.items[n + 2].colour and list_.items[n + 3].colour ~= list_.items[n + 2].colour, "colours")
    K.note(npc, "again") frame() K.note(npc, "again") frame()
    assert(#list_.items == n + 4 and list_.items[n + 4].text:find("(x2)", 1, true), "the same line counts on")
    local b = press("Details") frame()
    assert(clears == 1 and b.title:find("DetailsOff", 1, true), "all anew")
    for _, item in ipairs(list_.items) do assert(item.item.mark ~= " ", "no details: " .. item.text) end
    press("Filter") frame()
    assert(list_.items[#list_.items].text == "12:05  WARN odd", "no name when there is only one: " .. list_.items[#list_.items].text)
    for i = 1, 100 do for j = 1, 20 do K.log("much " .. i .. " " .. j, npc) end frame() end
    assert(#list_.items <= J.RECENT * 2 + 20, "does not grow for ever: " .. #list_.items)
    -- what takes long to find out is not asked five times a second
    local asked, plans = 0, K.Plan.describe
    K.Plan.describe = function(who) asked = asked + 1 return plans(who) end
    for _ = 1, 20 do frame() end
    assert(asked >= 4 and asked <= 6, "once a second: " .. asked)
    K.Plan.describe = plans
    fire("OnKeyPressed", 37)
    hours = nil
end
journal()

-- it does not behave like a fool any more (0.0.45)
function wits()
local X, whole, upto, rests = 120000, told, 0, K.Leisure.think
local function told()
    local all = whole()
    if #all < upto then upto = 0 end
    local new = all:sub(upto + 1)
    upto = #all
    return new
end
local function has(story, line) assert(story:find(line, 1, true), line .. " is missing in: " .. story:sub(-1500)) end
local function hasnt(story, line) assert(not story:find(line, 1, true), line .. " should not be in: " .. story:sub(-1500)) end
local function well() assert(#K.npcs == 1 and npc.errors == 0, "nothing went wrong: " .. whole():sub(-600)) end
local function food(kind) return newFood(kind or "Ham", 1, { getActualWeight = 0.5 }) end
local function give(count, make, to) for _ = 1, count do to:put(make()) end end
-- In a house of these rooms, with all it needs but what the test takes away
local function begin(names, life)
    X = X + 300
    hours, dawn, dusk, throng, zombie, crowd, thumps, share, mire = 6000 + 10, 6, 20, nil, nil, nil, nil, nil, nil
    K.npcs, live = {}, {}
    newHouse("W" .. X, X, 7000, names or { "kitchen" })
    player.x, player.y = X + 2, 7002
    npc = Npc.spawn(square(X + 2, 7002, 0))
    local club = newWeapon("BaseballBat", 2)
    npc.body.inventory:put(club)
    npc.body.hand, npc.body.back = club, newBag("Bag_Schoolbag")
    npc.past = { year = "hard", trade = "cook", life = life or "wanderer" }
    npc.body.shoes = newItem("Shoes_TrainerTINT", "Clothing")
    npc.body.shoes.getCondition, npc.body.shoes.getConditionMax = function() return 5 end, function() return 5 end
    npc.gearAt = 1e15
    K.Leisure.think = function() return false end
    told()
end
local function pockets() return npc.body.inventory end
local function kit(what)
    if what ~= "food" then give(3, food, npc.body.back:getInventory()) end
    if what ~= "water" then give(2, function() return newDrink("WaterBottle", 1, "water") end, npc.body.back:getInventory()) end
    if what ~= "bandage" then give(8, function() return newItem("RippedSheets", nil, 2) end, pockets()) end
end
local function bandageless()
    for _, item in ipairs({ unpack(pockets():getItems().t) }) do if item.kind == "RippedSheets" then pockets():Remove(item) end end
end
local function cupboard(dx, dy, kind, things, corpse) return newContainer(square(X + dx, 7000 + dy, 0), kind, things, corpse) end

----- the backpack on the dead -----
begin()
kit()
local hiking, ham, stones = newBag("Bag_NormalHikingBag"), food("Pork"), newThing("Stone", "InventoryItem", { getActualWeight = 4 })
hiking.getInventory().getCapacity = function() return 20 end
hiking.getWeightReduction = function() return 70 end
hiking.getInventory():put(ham)
hiking.getInventory():put(stones)
hiking.getInventory().inside = 5
local old = npc.body.back
pockets():put(old)
local dead = cupboard(4, 0, "inventorymale", { newBag("Bag_Satchel"), hiking }, true)
npc.wants, npc.gearAt = nil, nil
take = K.Loot.judge(npc.body, hiking, K.Loot.stock(npc.body))
assert(take == "bag", "a better one is worth taking")
assert(not K.Loot.judge(npc.body, newBag("Bag_Satchel"), K.Loot.stock(npc.body)), "one like its own is not")
-- (something it lacks makes it search the dead)
bandageless()
npc.lootAt = nil
tick(1500)
well()
local story = told()
has(story, "a better bag than mine, it holds 20 and mine 15")
has(story, "put on Bag_NormalHikingBag instead of Bag_Schoolbag")
has(story, "left my old bag here: Bag_Schoolbag")
assert(npc.body.back == hiking and not pockets():contains(old) and #old:getInventory():getItems().t == 0, "the old one stays there, empty")
assert(hiking:getInventory():count("Ham") == 3 and hiking:getInventory():count("WaterBottle") == 2 and hiking:getInventory():contains(ham), "all is in the new one")
assert(hiking:getInventory():contains(stones), "not too heavy: nothing flies out")
assert(dead:count("Bag_Satchel") == 1 and select(2, story:gsub("instead of", "")) == 1, "once")
-- too heavy: what is of no use stays here, what is of use does not
npc.body.load, npc.gearAt = 13, nil
tick(60)
npc.body.load = nil
assert(not hiking:getInventory():contains(stones) and hiking:getInventory():contains(ham), "the stones fly out")
has(told(), "too heavy, and of no use to me: Stone stays here")
tick(200)
assert(hiking:getInventory():count("Ham") == 3, "and nothing else")
-- far too heavy with all that is in it: it stays
begin()
local lead = newBag("Bag_BigHikingBag")
lead.getInventory().getCapacity, lead.getInventory().inside = function() return 27 end, 30
local s = K.Loot.stock(npc.body)
assert(K.Loot.judge(npc.body, lead, s) == "bag" and not K.Loot.destination(npc.body, lead, "bag", s), "too heavy")
lead.getInventory().inside = 5
assert(K.Loot.destination(npc.body, lead, "bag", s) == pockets(), "that will do")

----- it looks where such things are -----
begin({ "kitchen", "bedroom", "laundry" })
kit("food")
local washer, bin, closet = cupboard(1, 0, "clothingwasher", {}), cupboard(2, 0, "bin", { food() }), cupboard(7, 0, "wardrobe", { food() })
local fridge, odd = cupboard(4, 4, "fridge", { food() }), cupboard(4, 0, "SomeModCrate", {})
local dresser, aside = cupboard(3, 4, "dresser", {}), cupboard(0, 4, "dresser", {})
npc.lootAt = nil
tick(1500)
well()
story = told()
assert(fridge.explored and odd.explored, "the fridge, and what it does not know")
assert(dresser.explored, "a glance into what is at its elbow anyway")
assert(not aside.explored, "but not a step out of its way for it")
assert(not npc.wants or not npc.wants.weapon, "with a good weapon it does not look for one")
assert(not washer.explored and not bin.explored and not closet.explored, "but no washing machine, no bin and no wardrobe for food")
assert(npc.body.x < X + 5, "nor into the bedroom")
has(story, "this house is searched")
-- bandages: now the bedroom it is
bandageless()
npc.lootAt, npc.told = nil, nil
tick(900)
assert(closet.explored and not washer.explored, "what it lacks now it may find in the bedroom: " .. tostring(npc.state))
-- starving it goes through everything
npc.body.back = newBag("Bag_Schoolbag")
npc.body.stats.HUNGER, npc.lootAt, npc.needAt = 0.9, nil, 1e15
npc.known.houses["W" .. X] = "food bandage "
tick(1200)
assert(bin.explored and washer.explored, "starving: the bin, too")
npc.body.stats.HUNGER = 0

----- water: a tap is as good as bottles -----
begin()
kit("water")
npc.body.back:getInventory():put(newDrink("Canteen", 0.6, "water"))
local function lacks(kind)
    for _, one in ipairs(K.Loot.lacking(K.Loot.stock(npc.body))) do if one == kind then return true end end
    return false
end
assert(lacks("water"), "0.6 l is little")
npc.known = K.Loot.memory(npc)
npc.known.places = { { mark = "tap", tap = true, x = X + 1, y = 7001, z = 0, at = hours - 2 } }
assert(not lacks("water"), "but enough with a tap at hand")
npc.known.places[1].at = hours - 30
assert(lacks("water"), "who knows whether it still runs")

----- not getting on -----
local function sent(where)
    begin()
    npc.noLoot = true
    npc.body.x = X + 20.5
    tick(2)
    assert(Npc.go(npc, square(X + 40, 7002, 0)) == nil and npc.order.kind == "go", "sent")
    told()
end
sent()
-- a fence across the straight way; two tiles to the side there is none
mire = function(b, goal) return b.x > X + 25 and b.x < X + 26 and goal:getX() > X + 25 and math.abs(b.y - 7002.5) < 1.5 end
tick(1200)
well()
story = told()
has(story, "I do not get on here")
hasnt(story, "PROBLEM")
assert(npc.body.x > X + 39, "round it and there: " .. npc.body.x .. " " .. tostring(npc.state))
-- no way round either: gives up, and soon
sent()
mire = function(b, goal) return b.x > X + 25 end
local at = nil
for i = 1, 1200 do tick(1) if npc.order.kind ~= "go" then at = i break end end
assert(at and at < 600, "gives up: " .. tostring(at))
story = told()
has(story, "gave up: I do not get on")
hasnt(story, "trying the window")
assert(select(2, story:gsub("I do not get on here", "")) == Npc.DETOURS, "after two ways round")
mire = nil

----- the weapon up on the way to the door -----
begin()
npc.noLoot = true
local lowered
K.Leisure.think = function(n, t, act) n.aiming = true act.walk(n, square(X + 3, 7003, 0)) lowered = n.aiming == false return true end
tick(3)
assert(lowered, "nobody walks with the weapon up")
begin()
pockets():Remove(npc.body.hand)
npc.body.hand = newWeapon("Fork", 0.3)
pockets():put(npc.body.hand)
kit("food")
npc.lootAt = nil
tick(3)
assert(npc.wants and npc.wants.weapon and npc.wants.food, "with a poor weapon it has an eye on that, too")
begin()
npc.noLoot = true
tick(2)
local hatch = { class = "IsoDoor", open = true, IsOpen = function(d) return d.open end, isBarricaded = function() return false end }
npc.aiming, npc.settleUntil = true, 1e15
K.Npc.goTo = nil
npc.body.state = "aim"
npc.bodyState = "aim"
local steps, walks = 0, { halt = function() end, busy = function() return false end, setState = function() end, walk = function() steps = steps + 1 end,
    setAim = function(n, on) n.aiming = on end, settling = function() return true end }
assert(K.Road.shutIn(npc, 0, walks) and steps == 0 and npc.aiming == false, "first the arms come down")
npc.settleUntil, npc.body.state, npc.bodyState = nil, nil, nil

----- one that beats at the house -----
begin()
npc.noLoot = true
tick(2)
thumps = newZombie(npc.body.x + 3, npc.body.y)
tick(100)
assert(npc.state == "on guard", "looks for a while: " .. tostring(npc.state))
told()
crowd = 5
zombie = newZombie(npc.body.x + 30, npc.body.y)
force = 0.2     -- arms too weak for a fight
tick(300)
well()
has(told(), "I leave it alone, weak arms")
assert(npc.state ~= "on guard" and K.Loot.safe(npc.body), "goes on with its own things: " .. tostring(npc.state))
hours = hours + 2
tick(5)
assert(npc.state == "on guard" and not K.Loot.safe(npc.body), "later it looks again: " .. tostring(npc.state))
force, crowd, zombie = nil, nil, nil
npc.siege = nil
tick(310)
has(told(), "I go out to it")
tick(80)
assert(npc.state == "going to meet it", "strong enough: out: " .. tostring(npc.state))
thumps = nil
tick(5)
assert(not npc.goOut, "it has stopped")

----- those that stand about are sprinters, too -----
begin()
npc.noLoot = true
npc.body.x = X + 60.5
player.x = X + 60
tick(2)
share, crowd = 0.9, 4
zombie = newZombie(npc.body.x + 5, npc.body.y)
zombie.speed = 0
npc.fighting = nil
local sized, size = nil, K.Tactics.size
K.Tactics.size = function(n, t, count, quick, ...) sized = { count, quick } return size(n, t, count, quick, ...) end
npc.body.x = zombie.x - 1.3
tick(3)
K.Tactics.size = size
assert(sized and sized[1] == 4 and sized[2] == 4, "four of them, and it reckons with four that run: " .. tostring(sized and sized[2]))
share, crowd, zombie = nil, nil, nil

----- filling bottles among them -----
begin()
npc.noLoot = true
local asks = K.Loot.stock
npc.body.stats.THIRST = 0
local tapped = 0
npc.known = K.Loot.memory(npc)
throng = function() return 3 end
npc.needFailed, npc.needAt = nil, nil
tick(20)
assert(not npc.needFailed or not npc.needFailed.fill, "does not even look for a tap with three of them about")
throng, npc.needAt = nil, nil
tick(80)
assert(npc.needFailed and npc.needFailed.fill, "it does when they are gone")

----- a crowd where it is going, seen on the way -----
begin()
kit("food")
newHouse("Y" .. X, X + 25, 7000, { "kitchen" })
npc.known = K.Loot.memory(npc)
npc.known.houses["W" .. X], npc.known.rooms["W" .. X .. "kitchen"] = true, true
npc.lootAt = nil
for _ = 1, 400 do tick(1) if npc.heading then break end end
assert(npc.heading and npc.heading.house == "Y" .. X, "sets out: " .. tostring(npc.state))
tick(40)
hours = hours + 0.1
K.Memory.crowd(npc, X + 33, 7002, 2)
tick(30)
well()
assert(not npc.heading or npc.order.back, "turns back: " .. tostring(npc.state))
has(told(), "stand about on my way")

----- far from home -----
begin(nil, "settler")
npc.known = K.Loot.memory(npc)
npc.known.home = { id = "elsewhere", x = X + 40, y = 7002, z = 0 }
assert(K.Road.homeInReach(npc), "that is not far")
player.x = X - 8
assert(K.Loot.LEASH < 48 and Npc.FAR_TILES - K.Road.EDGE < 48 and not K.Road.homeInReach(npc), "the world ends before that")
player.x = X + 2
loadedTiles = 152
tick(2)
player.x = X - 20
assert(K.Loot.LEASH < 60 and K.Road.homeInReach(npc), "farther than it goes for anything else: " .. K.Loot.LEASH .. " " .. Npc.FAR_TILES)
player.x, loadedTiles = X + 2, 104
tick(2)
-- all it needs, and home out of reach: it goes on looking and does not sit there for the day
kit()
npc.known.home.x = X + 900
Npc.rest(npc)
npc.known.plan = { made = hours, till = hours + 20, given = { bandage = true, food = true, water = true, boards = true, nails = true, hammer = true }, trips = 0, vain = 0, missed = 0, est = 0, took = 0, purpose = "home" }
npc.known.home.wants = 2
npc.wants, npc.lootAt, npc.content = nil, nil, nil
tick(3)
assert(npc.wants and npc.wants.boards, "boards for its windows: " .. tostring(npc.state))
assert(K.Plan.stays(npc, K.Loot.stock(npc.body)), "it would stay at home, were it there: " .. table.concat(K.Loot.lacking(K.Loot.stock(npc.body)), " ") .. " " .. tostring(npc.known.plan and npc.known.plan.purpose) .. " " .. tostring(npc.known.plan and npc.known.plan.closed))
assert(not npc.content, "but it is not: on it goes")

----- sitting, and out of the cellar -----
K.Leisure.think = rests
begin()
K.Leisure.think = rests
npc.noLoot = true
tick(100)
assert(npc.need and npc.need.kind == "rest" and npc.need.least >= 60000, "sits down for longer: " .. tostring(npc.state))
tick(300)
assert(npc.state == "resting", "and stays")
npc.body.stats.HUNGER = 0.2
tick(10)
assert(npc.state ~= "resting", "but not hungry: " .. tostring(npc.state))
npc.body.stats.HUNGER = 0
begin()
K.Leisure.think = rests
npc.noLoot = true
local cellar = square(X + 2, 7002, -1)
cellar.room, npc.body.z = square(X + 2, 7002, 0).room, -1
npc.body.getCurrentSquare = function() return cellar end
tick(4)
has(told(), "nothing more to do down here: up again")
K.Leisure.think, hours, dawn, dusk = rests, nil, nil, nil
end
wits()
fresh()
done = "brain: walk, fight, windows, looting, needs, orders, journal, debug window, death, distance, saving"
