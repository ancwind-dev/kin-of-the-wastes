local K, Npc = KinWastes, KinWastes.Npc
fire("OnGameStart")
local npc = Npc.spawn(square(12, 12, 0))
assert(files["KinWastes_journal_1.txt"], "a journal is begun")
assert(npc and #K.npcs == 1 and worn == #Npc.CLOTHES and npc.body.hand == bat, "spawned, dressed and armed")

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
    tick(400)
    return w
end
local shut = house(false)
assert(shut.open and not shut.smashed, "opens a window that is not locked")
assert(npc.order.kind == "hold" and math.abs(npc.body.x - 22.5) < 1, "and gets in")
shut = house(true)
assert(letGos == 1, "pulls at a locked one first, then lets go: " .. letGos)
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
tick(50)
assert(npc.order.kind == "go" and npc.fails == 0, "waits out fast forward")
gameSpeed = 1
tick(100)
assert(npc.order.kind == "hold", "and then arrives")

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
bites, health = 1, 80
tick(5)
bites, health = 0, 100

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
for _, key in ipairs({ "Come", "Hold", "FightIsOn", "Filter", "Report", "Mark" }) do press(key) frame() end
assert(w.chosen.fight == false and K.Journal.marks == 1, "the buttons work")
press("Remove") frame()
assert(#K.npcs == 1 and w.chosen == npc, "and the last one takes the NPC away")
fire("OnKeyPressed", 37)
assert(not w.visible, "the key closes the window")

table.insert(news, "ERROR from Java")
tick(30)
local story = files[K.Journal.file]
for _, part in ipairs({ "order: go to 22,12,0", "window: trying to open it", "window: does not give", "breaking it", "22,12 is taken", "window: I am through", "could not climb through in 3 tries", "swing: hit", "hurt: health 100.0 -> 80.0, bites 1",
    "PROBLEM fighting", "leaving it alone", "=== MARK 1", "ERROR from Java", "fight over", "now: at" }) do
    assert(story:find(part, 1, true), "the journal tells about: " .. part)
end

npc.body.dead = true
tick(5)
live[npc.body] = nil
tick(5)
assert(#K.npcs == 0, "a dead body is let go")

local far = Npc.spawn(square(12, 12, 0))
player.x = 200
tick(5)
assert(#K.npcs == 0 and not live[far.body], "taken out when the player is far")
done = "brain: walk, fight, windows, orders, journal, debug window, death, distance"
