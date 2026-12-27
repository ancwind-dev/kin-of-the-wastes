-- A flat fake world for the brain: walking moves one step per tick, a zombie dies after three swings.
now = 1000
gameSpeed = 1
handlers = { OnTick = {}, OnGameStart = {}, OnFillWorldObjectContextMenu = {}, OnMouseDown = {}, OnRightMouseDown = {},
    OnKeyPressed = {} }
Events = {}
for name, list in pairs(handlers) do Events[name] = { Add = function(f) table.insert(list, f) end } end
function fire(name, ...) for _, f in ipairs(handlers[name]) do f(...) end end
function require() end
function isClient() return false end
function isServer() return false end
function getTimestampMs() return now end
function getGameSpeed() return gameSpeed end
function getDebug() return true end
function getText(k) return k end
function ZombRand(n) return 0 end
function instanceof(o, class) return o ~= nil and o.class == class end
blocked = false
allowed = nil
squares = {}
function square(x, y, z)
    local key = x .. "," .. y .. "," .. z
    squares[key] = squares[key] or { getX = function() return x end, getY = function() return y end, getZ = function() return z end,
        getWindow = function(s) return s.window end, getRoom = function(s) return s.room end, getBuilding = function(s) return s.room end,
        isFree = function(s) return not s.taken end, isOutside = function(s) return s.room == nil end }
    return squares[key]
end
function getCell() return { getGridSquare = function(_, x, y, z) return square(x, y, z) end } end
-- files, the clock, the interface: just enough to run
files = {}
local function out(name)
    return { write = function(_, t) files[name] = (files[name] or "") .. t end, close = function() end }
end
function getModStorage()
    return { writer = function(_, name) files[name] = "" return out(name) end, appender = function(_, name) return out(name) end,
        reader = function(_, name) return files[name] and { readLine = function() return files[name] end, close = function() end } end }
end
function getGameTime() return { getHour = function() return 12 end, getMinutes = function() return 5 end } end
function getCore() return { getVersion = function() return "test" end, isKey = function(_, name, key) return key == 37 end } end
function getActivatedMods() return { size = function() return 1 end, get = function() return "KinOfTheWastes" end } end
function getTextManager() return { getFontHeight = function() return 14 end, MeasureStringX = function(_, _, t) return #t * 7 end } end
function getMouseXScaled() return 0 end
function getMouseYScaled() return 0 end
function isKeyDown() return false end
highlights = 0
function addAreaHighlightForPlayer() highlights = highlights + 1 end
ISCoordConversion = { ToWorld = function() return mouseX or 0, mouseY or 0 end }
Keyboard = { KEY_K = 37, KEY_LSHIFT = 42 }
UIFont = { Small = 1 }
keyBinding = {}
Element = {}
Element.__index = Element
function Element:derive() local c = {} setmetatable(c, self) c.__index = c self.__index = self return c end
function Element:new(x, y, w, h)
    local o = { x = x, y = y, width = w, height = h, children = {}, visible = true, texts = 0 }
    setmetatable(o, self) self.__index = self return o
end
for _, name in ipairs({ "initialise", "instantiate", "setFont", "prerender", "render", "setStencilRect", "clearStencilRect",
    "addToUIManager", "removeFromUIManager", "ensureVisible", "setItemTextColorRGBA" }) do Element[name] = function() end end
function Element:addChild(c) table.insert(self.children, c) end
function Element:addToUIManager() if #self.children == 0 then self:createChildren() end end
function Element:createChildren() end
function Element:setX(v) self.x = v end
function Element:setY(v) self.y = v end
function Element:setWidth(v) self.width = v end
function Element:setHeight(v) self.height = v end
function Element:setVisible(v) self.visible = v end
function Element:getIsVisible() return self.visible end
function Element:isMouseOver() return false end
function Element:titleBarHeight() return 16 end
function Element:resizeWidgetHeight() return 8 end
function Element:setTitle(t) self.title = t end
function Element:setEnable(v) self.enable = v end
function Element:drawText(t) assert(type(t) == "string") self.texts = self.texts + 1 end
ISCollapsableWindow = Element:derive()
ISScrollingListBox = Element:derive()
function ISScrollingListBox:clear() self.items = {} self.selected = 1 end
function ISScrollingListBox:addItem(t, item) table.insert(self.items, { text = t, item = item }) end
function ISScrollingListBox:setOnMouseDownFunction(target, f) self.target, self.f = target, f end
ISButton = Element:derive()
function ISButton:new(x, y, w, h, title, target, f)
    local o = Element.new(self, x, y, w, h) o.title, o.target, o.f = title, target, f return o
end
ISBaseTimedAction = Element:derive()
function ISBaseTimedAction:new(character) local o = { character = character } setmetatable(o, self) self.__index = self return o end
function ISBaseTimedAction:perform() end
-- Pulls at the window: an unlocked one opens, a locked one is pulled at for ever
letGos = 0
ISOpenCloseWindow = { new = function(_, c, w) return { character = c, window = w, perform = function()
    if clumsy then return end
    c.state, c.stateTicks = "openwindow", w.locked and 100000 or 20
    if not w.locked then w.open = true end
end } end }
ISSmashWindow = { new = function(_, c, w) return { character = c, window = w, perform = function() w.smashed = true end } end }
ISRemoveBrokenGlass = { new = function(_, c, w) return { character = c, window = w, perform = function() w.cleared = true end } end }
-- The body is in the window for a while, then on the other side
ISClimbThroughWindow = { new = function(_, c, w) return { character = c, window = w, perform = function()
    assert(w.open or w.cleared, "climbs through a shut window")
    climbs = climbs + 1
    if stuck then return end
    c.state, c.stateTicks, c.x = "climbwindow", 20, w:getSquare():getX() + (c.x < w:getSquare():getX() and 0.5 or -0.5)
end } end }
climbs = 0
function newWindow(near)
    local w = { near = near, getSquare = function(s) return s.near end, isNorth = function() return false end,
        IsOpen = function(s) return s.open == true end, isSmashed = function(s) return s.smashed == true end,
        isGlassRemoved = function(s) return s.cleared == true end, isInvincible = function() return false end,
        isBarricaded = function(s) return s.barricaded == true end, isLocked = function(s) return s.locked == true end,
        isPermaLocked = function() return false end, getObjectIndex = function() return 1 end,
        canClimbThrough = function() return true end, ToggleWindow = function(s) s.open = true end }
    near.window = w
    return w
end
player = { x = 10, y = 10, getZ = function() return 0 end,
    getCurrentSquare = function(s) return square(math.floor(s.x), math.floor(s.y), 0) end, getX = function(s) return s.x end, getY = function(s) return s.y end, Say = function() end }
function getSpecificPlayer() return player end
function getPlayer() return player end
function addZombiesInOutfit() end
bat = { class = "HandWeapon", getMinRange = function() return 0.61 end, getMaxRange = function() return 1.4 end, isTwoHandWeapon = function() return true end }
worn = 0
function newBody(x, y, z)
    return { class = "IsoPlayer", x = x + 0.5, y = y + 0.5, z = z, said = 0,
        getX = function(s) return s.x end, getY = function(s) return s.y end, getZ = function(s) return s.z end,
        isDead = function(s) return s.dead == true end,
        getCurrentSquare = function(s) return square(math.floor(s.x), math.floor(s.y), 0) end,
        getCurrentActionContextStateName = function(s) return s.state or "idle" end, playSound = function() end,
        setVariable = function(s, name, v)
            if name == "bOpenWindow" and not v and s.state == "openwindow" then s.state, s.stateTicks = nil, nil letGos = letGos + 1 end
        end, faceThisObject = function(s, o) s.facing = o end,
        Say = function(s) s.said = s.said + 1 end,
        getInventory = function() return { AddItem = function(_, n)
            if n == "Base.BaseballBat" then return bat end
            return { getBodyLocation = function() return "loc" end } end } end,
        setWornItem = function() worn = worn + 1 end,
        setPrimaryHandItem = function(s, i) s.hand = i end, setSecondaryHandItem = function() end,
        getPrimaryHandItem = function(s) return s.hand end,
        getBodyDamage = function() return { getOverallBodyHealth = function() return health end, getNumPartsBitten = function() return bites end,
            getNumPartsScratched = function() return 0 end, getNumPartsBleeding = function() return 0 end, IsInfected = function() return false end } end,
        getDescriptor = function() return { getForename = function() return "Test" end, getSurname = function() return "Body" end,
            getVoicePrefix = function() return "VoiceMale" end, getVoiceType = function() return 1 end } end }
end
zombie, live, health, bites, landed = nil, {}, 100, 0, 0
described, notes, news = 0, {}, {}
KinNative = {
    apiVersion = function() return 5 end, version = function() return "test" end, isReady = function() return true end,
    startError = function() return nil end, lastError = function() return "none" end, reset = function() end,
    sweep = function() return 0 end, notice = function() return 0 end, run = function() end,
    spawn = function(x, y, z) local b = newBody(x, y, z) live[b] = true return b end,
    despawn = function(b) live[b] = nil end, isBody = function(b) return live[b] == true end,
    aim = function(b, on) b.aim = on end,
    run = function(b, on) b.running = on end,
    step = function(b, angle) b.step = angle >= 0 and angle or nil if b.step then steps = steps + 1 end end,
    wayBack = function(b, tiles)
        if cornered or not zombie then return -1 end
        return b.x >= zombie.x and 0 or math.pi
    end,
    arms = function(b) return now < (b.armsUntil or 0) and "recovering" or "ready" end,
    hunters = function(b, r)
        if not zombie or not zombie.after or math.abs(zombie.x - b.x) > r then return 0 end
        return crowd or 1
    end,
    retreat = function(b)
        if cornered or not zombie then return nil end
        return square(math.floor(b.x + (b.x >= zombie.x and 8 or -8)), math.floor(b.y), 0)
    end,
    standing = function(b, r)
        if not zombie or math.abs(zombie.x - b.x) > r then return 0 end
        return crowd or 1
    end,
    attack = function(b)
        assert(b.aim, "swing without aiming")
        assert(b.facing == zombie, "swing without facing")
        b.armsUntil = now + 1000
        attacks = attacks + 1
        held = nil
        if math.abs(zombie.x - b.x) < 0.61 then shoves = shoves + 1 return end
        if zombie.tough then return end
        zombie.hits = zombie.hits + 1
        landed = landed + 1
        table.insert(notes, "swing: hit")
        if zombie.hits >= 3 then zombie = nil end
    end,
    attackResult = function() return "started" end,
    hits = function() return landed end, threats = function() return zombie and "z1 near; z2 far" or "" end,
    takeNote = function() return table.remove(notes, 1) end, takeNews = function() return table.remove(news, 1) end,
    describe = function() described = described + 1 return "fine" end,
    nearestZombie = function(b, r)
        if zombie and math.abs(zombie.x - b.x) <= r and math.abs(zombie.y - b.y) <= r then return zombie end
        return nil
    end,
    report = function() return "bodies=1 updates=5 avg" end, silentPatches = function() return "" end,
}
steps, attacks, shoves = 0, 0, 0
function newZombie(x, y)
    return { x = x, y = y, hits = 0, isOnFloor = function() return false end, getTarget = function(s) return s.after end,
        getCurrentActionContextStateName = function(s) return s.state or "idle" end, getX = function(s) return s.x end, getY = function(s) return s.y end,
        getCurrentSquare = function(s) return square(math.floor(s.x), math.floor(s.y), 0) end }
end
ISWalkToTimedAction = { new = function(_, c, l) return { character = c, location = l } end }
current = {}
ISTimedActionQueue = { queues = {}, clear = function(c) current[c] = nil end,
    add = function(a) assert(current[a.character] == nil, "two walks at once") current[a.character] = a end,
    hasAction = function(a) return current[a.character] == a end }
ISContextMenu = {}
function tick(n)
    for _ = 1, n do
        now = now + 50
        for b in pairs(live) do
            if b.stateTicks then
                b.stateTicks = b.stateTicks - 1
                if b.stateTicks == 0 then b.state, b.stateTicks = nil, nil end
            end
        end
        for b in pairs(live) do
            if b.step then b.x = b.x + math.cos(b.step) * 0.05 b.y = b.y + math.sin(b.step) * 0.05 end
        end
        if zombie and zombie.after then
            local d = zombie.after.x - zombie.x
            if math.abs(d) > 0.4 then zombie.x = zombie.x + (d > 0 and 1 or -1) * zombie.speed end
        end
        for b, a in pairs(current) do
            if not a.location then current[b] = nil a:perform()
            else
            local dx, dy = a.location:getX() + 0.5 - b.x, a.location:getY() + 0.5 - b.y
            local d = math.sqrt(dx * dx + dy * dy)
            if (wall and (a.location:getX() >= 20) ~= (b.x >= 20)) or (blocked and a.location ~= allowed) or d < 0.2 then current[b] = nil
            elseif not held then b.x = b.x + dx / d * 0.15 b.y = b.y + dy / d * 0.15 end
            end
        end
        fire("OnTick")
    end
end
