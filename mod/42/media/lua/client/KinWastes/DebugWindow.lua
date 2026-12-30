-- The debug window (key K, only with -debug): who is around, what they do and why, orders, the end of the journal.

require "ISUI/ISCollapsableWindow"
require "ISUI/ISButton"
require "ISUI/ISScrollingListBox"
require "KinWastes/Npc"
require "KinWastes/Herd"

local K = KinWastes
local Npc, J = K.Npc, K.Journal

local FONT = UIFont.Small
local PAD = 8
local REFRESH_MS = 200
local STANDING_MS = 1000
local LIST_WIDTH = 210
local BINDING = "KinWastes_Panel"

KinWastesDebugWindow = ISCollapsableWindow:derive("KinWastesDebugWindow")
local Window = KinWastesDebugWindow

local function text(key, ...)
    return getText("IGUI_KinWastes_" .. key, ...)
end

local function say(key)
    getSpecificPlayer(0):Say(text(key))
end

----- actions -----

function K.report()
    K.log("bridge: " .. KinNative.report())
    local silent = KinNative.silentPatches()
    if #K.npcs > 0 and silent ~= "" then K.log("WARN patches that never ran: " .. silent) end
    if getPlayer() ~= getSpecificPlayer(0) then K.log("WARN getPlayer() is not the player") end
    for _, npc in ipairs(K.npcs) do
        K.log(Npc.snapshot(npc), npc)
        K.log("feels: " .. K.Needs.describe(npc), npc)
        K.log(KinNative.describe(npc.body), npc)
    end
    J.flush()
end

-- "Something is wrong right now": a line to search for, with the state of everybody at this moment
function K.mark()
    J.marks = J.marks + 1
    K.log("=== MARK " .. J.marks .. ": the player saw a problem ===")
    K.report()
end

function K.spawnZombie(square, sprinter)
    local made = addZombiesInOutfit(square:getX(), square:getY(), square:getZ(), 1, nil, nil)
    if sprinter and made and made:size() > 0 then made:get(0):doSprinter() end
    K.note(nil, (sprinter and "a sprinter" or "a zombie") .. " was put at " .. square:getX() .. "," .. square:getY())
end

function K.spawnNpc(square)
    local npc = Npc.spawn(square)
    if not npc then say("NoSpawn") end
    return npc
end

-- A bleeding cut somewhere, to see what the NPC does about it
function K.wound(npc)
    if npc.dead then return end
    local parts = npc.body:getBodyDamage():getBodyParts()
    local part = parts:get(ZombRand(parts:size()))
    part:setCut(true)
    npc.mendAt = nil
    K.log("wounded by the player: " .. tostring(BodyPartType.ToString(part:getType())), npc)
end

local BUTTONS = {
    { key = "Spawn", pick = function(w, square) w.chosen = K.spawnNpc(square) or w.chosen end },
    { key = "SpawnZombie", pick = function(_, square) K.spawnZombie(square) end },
    { key = "SpawnSprinter", pick = function(_, square) K.spawnZombie(square, true) end },
    { key = "Go", npc = true, pick = function(w, square) if w.chosen then Npc.go(w.chosen, square) end end },
    { key = "Come", npc = true, click = function(w) Npc.go(w.chosen, getSpecificPlayer(0):getCurrentSquare()) end },
    { key = "Hold", npc = true, click = function(w) Npc.hold(w.chosen) end },
    { key = "FightIsOn", npc = true, click = function(w) Npc.toggleFight(w.chosen) end },
    { key = "LootIsOn", npc = true, click = function(w) K.Loot.toggle(w.chosen) end },
    { key = "Wound", npc = true, click = function(w) K.wound(w.chosen) end },
    { key = "Maul", npc = true, click = function(w) K.Mend.maul(w.chosen) end },
    { key = "Medicine", npc = true, click = function(w) K.Mend.give(w.chosen) end },
    { key = "Clothes", npc = true, click = function(w) K.Dress.give(w.chosen) end },
    { key = "Hungry", npc = true, click = function(w) K.Needs.set(w.chosen, { HUNGER = 0.3, THIRST = 0.3 }) end },
    { key = "Kitchen", npc = true, click = function(w) K.Kitchen.give(w.chosen) end },
    { key = "Soup", npc = true, click = function(w) K.Kitchen.giveSoup(w.chosen) end },
    { key = "Doorway", npc = true, click = function(w) K.Tactics.teach(w.chosen) end },
    { key = "Tired", npc = true, click = function(w) K.Needs.set(w.chosen, { FATIGUE = 0.7 }) end },
    { key = "Breathless", npc = true, click = function(w) K.Needs.set(w.chosen, { ENDURANCE = 0.3 }) end },
    { key = "MoveOn", npc = true, click = function(w) K.Road.moveOn(w.chosen) end },
    { key = "Life", npc = true, click = function(w) K.Road.change(w.chosen) end },
    { key = "Home", npc = true, click = function(w) K.Home.settle(w.chosen) end },
    { key = "Boards", npc = true, click = function(w) K.Home.give(w.chosen) end },
    { key = "Plan", npc = true, click = function(w) K.Plan.tell(w.chosen) end },
    { key = "NewPlan", npc = true, click = function(w) K.Plan.anew(w.chosen) end },
    { key = "Memory", npc = true, click = function(w) K.Memory.tell(w.chosen) end },
    { key = "Older", npc = true, click = function(w) K.Memory.older(w.chosen, 24) end },
    { key = "Age", npc = true, click = function(w) K.Age.older(w.chosen) end },
    { key = "Remove", npc = true, click = function(w) Npc.remove(w.chosen, "by the player") end },
    { key = "Filter", click = function(w) w.onlyChosen = not w.onlyChosen; w.shownSerial = -1 end },
    { key = "Details", click = function(w) w.showDetails = not w.showDetails; w.shownSerial = -1 end },
    { key = "Report", click = function() K.report(); say("Reported") end },
    { key = "Mark", click = function() K.mark(); say("Marked") end },
}

----- the window -----

function Window:createChildren()
    ISCollapsableWindow.createChildren(self)
    self.people = ISScrollingListBox:new(PAD, 0, LIST_WIDTH, 100)
    self.log = ISScrollingListBox:new(PAD, 0, 100, 100)
    for _, list in ipairs({ self.people, self.log }) do
        list:initialise()
        list:instantiate()
        list:setFont(FONT, 2)
        list.drawBorder = true
        self:addChild(list)
    end
    self.people:setOnMouseDownFunction(self, function(target, npc) target.chosen = npc; target.shownSerial = -1 end)
    self.buttons = {}
    for _, def in ipairs(BUTTONS) do
        local title = text(def.key)
        local width = getTextManager():MeasureStringX(FONT, title) + 20
        local button = ISButton:new(0, 0, width, self.line + 8, title, self, Window.onButton)
        button.def = def
        button:initialise()
        button:instantiate()
        self:addChild(button)
        table.insert(self.buttons, button)
    end
    self:arrange()
end

function Window:arrange()
    self.arrangedWidth, self.arrangedHeight = self.width, self.height
    local x, y = PAD, self:titleBarHeight() + PAD
    for _, button in ipairs(self.buttons) do
        if x + button.width > self.width - PAD and x > PAD then
            x, y = PAD, y + button.height + 4
        end
        button:setX(x)
        button:setY(y)
        x = x + button.width + 4
    end
    self.hintY = y + self.line + 8 + 4
    self.top = self.hintY + self.line + 4
    self.middle = self.line * 17
    self.people:setY(self.top)
    self.people:setHeight(self.middle)
    local logY = self.top + self.middle + PAD
    self.log:setY(logY)
    self.log:setWidth(self.width - PAD * 2)
    self.log:setHeight(math.max(self.line * 2, self.height - logY - self:resizeWidgetHeight() - PAD))
    for _, list in ipairs({ self.people, self.log }) do
        if list.vscroll then
            list.vscroll:setX(list.width - list.vscroll.width)
            list.vscroll:setHeight(list.height)
        end
    end
end

function Window:onButton(button)
    local def = button.def
    if def.npc and not self.chosen then return end
    self.picking = def.pick and def or nil
    if def.click then def.click(self) end
end

function Window:refresh()
    local alive = {}
    for _, npc in ipairs(K.npcs) do alive[npc] = true end
    if not alive[self.chosen] then
        self.chosen = K.npcs[1]
        self.shownSerial = -1
    end
    self.people:clear()
    for i, npc in ipairs(K.npcs) do
        self.people:addItem(npc.name .. (npc.dead and " +" or "") .. ": " .. tostring(npc.state), npc)
        if npc == self.chosen then self.people.selected = i end
    end
    for _, button in ipairs(self.buttons) do
        button:setEnable(not button.def.npc or self.chosen ~= nil)
        if button.def.key == "FightIsOn" and self.chosen then
            button:setTitle(text(self.chosen.fight and "FightIsOn" or "FightIsOff"))
            button:setWidth(getTextManager():MeasureStringX(FONT, button.title) + 20)
        elseif button.def.key == "LootIsOn" and self.chosen then
            button:setTitle(text(self.chosen.noLoot and "LootIsOff" or "LootIsOn"))
            button:setWidth(getTextManager():MeasureStringX(FONT, button.title) + 20)
        elseif button.def.key == "Filter" then
            button:setTitle(text(self.onlyChosen and "FilterChosen" or "Filter"))
            button:setWidth(getTextManager():MeasureStringX(FONT, button.title) + 20)
        elseif button.def.key == "Details" then
            button:setTitle(text(self.showDetails and "Details" or "DetailsOff"))
            button:setWidth(getTextManager():MeasureStringX(FONT, button.title) + 20)
        end
    end
    self:arrange()
    -- While the mouse is over the journal it stands still, to be read
    if not self.log:isMouseOver() then self:showJournal() end
end

local PROBLEM, MATTERS, DETAIL = { 1, 0.5, 0.3 }, { 1, 1, 1 }, { 0.6, 0.6, 0.6 }

-- Only what is new goes into the list; all of it again when something else is to be shown, or when it gets too long
function Window:showJournal()
    if self.shownSerial == J.serial then return end
    local list = self.log
    if self.shownSerial < 0 or self.shownSerial > J.serial or #list.items > J.RECENT * 2 then
        list:clear()
        self.shownSerial = -1
    end
    for _, entry in ipairs(J.recent) do
        if entry.serial > self.shownSerial and (not self.onlyChosen or entry.npc == self.chosen or not entry.npc) and (self.showDetails or entry.mark ~= " ") then
            local at = entry.at
            local line = string.format("%02d:%02d  %s%s%s", at.hour, at.minute, entry.npc and not self.onlyChosen and entry.npc.name .. ": " or "", entry.text,
                entry.times > 1 and "  (x" .. entry.times .. ")" or "")
            local last = list.items[#list.items]
            if last and last.item == entry then
                last.text, last.tooltip = line, J.line(entry)       -- the same once more
            else
                list:addItem(line, entry, J.line(entry))
                local c = entry.problem and PROBLEM or entry.matters and MATTERS or DETAIL
                list:setItemTextColorRGBA(#list.items, c[1], c[2], c[3], 1)
            end
        end
    end
    self.shownSerial = J.serial
    if #list.items > 0 then
        list.selected = #list.items
        list:ensureVisible(#list.items)
    end
end

-- What changes from one moment to the next
local function moment(npc)
    local b, o, out = npc.body, npc.order, {}
    table.insert(out, text("LineName", npc.name .. (npc.dead and " +" or ""), string.format("%.1f", npc.lived or 0)))
    table.insert(out, text("LineState", tostring(npc.state), (o.kind == "go" and string.format("%d,%d,%d", o.x, o.y, o.z) or o.kind)
        .. (o.own and text("OwnIdea") or "")))
    table.insert(out, text("LineBody", string.format("%.1f, %.1f, %d", b:getX(), b:getY(), math.floor(b:getZ())),
        tostring(b:getCurrentActionContextStateName()), npc.action and tostring(npc.action.Type) or "-"))
    table.insert(out, text("LineHealth", string.format("%.0f", b:getBodyDamage():getOverallBodyHealth()), npc.wounds or "-", string.format("%d", K.Mend.supply(b))))
    table.insert(out, text("LineSwing", KinNative.attackResult(b)))
    return out
end

-- What takes time to find out and does not change so fast
local function standing(npc)
    local b, out = npc.body, {}
    table.insert(out, text("LineMend", K.Mend.describe(npc)))
    table.insert(out, text("LineDress", K.Dress.describe(npc)))
    table.insert(out, text("LineStealth", K.Stealth.describe(npc)))
    table.insert(out, text("LinePast", npc.past and npc.past.age or "-", npc.past and text("Trade_" .. npc.past.trade) or "-", npc.past and text("Year_" .. npc.past.year) or "-",
        K.Past.best(b, 8, PerkFactory.getPerkName)))
    table.insert(out, text("LineRoad", K.Road.describe(npc)))
    table.insert(out, text("LineHome", K.Home.describe(npc)))
    table.insert(out, text("LinePlan", K.Plan.describe(npc)))
    table.insert(out, text("LineMemory", K.Memory.describe(npc)))
    table.insert(out, text("LineNeeds", K.Needs.describe(npc)))
    table.insert(out, text("LineLoot", K.Loot.describe(npc)))
    table.insert(out, text("LineKitchen", K.Kitchen.describe(npc)))
    table.insert(out, text("LineTactics", K.Tactics.describe(npc)))
    return out
end

local function around(npc)
    local out = { text("LineZombies") }
    local near = KinNative.threats(npc.body, Npc.NOTICE_TILES)
    for part in near:gmatch("[^;]+") do table.insert(out, "  " .. part:gsub("^%s+", "")) end
    return out
end

local function herd()
    local out = { text("LineHerd", string.format("%d", K.Herd.problems), K.Herd.file or "-") }
    for _, line in ipairs(K.Herd.last) do table.insert(out, "  " .. line) end
    return out
end

function Window:prerender()
    ISCollapsableWindow.prerender(self)
    if self.isCollapsed then return end
    local now = getTimestampMs()
    if now >= self.nextRefresh or self.width ~= self.arrangedWidth or self.height ~= self.arrangedHeight then
        self.nextRefresh = now + REFRESH_MS
        self:refresh()
        local npc = self.chosen
        if npc ~= self.standingOf or now >= self.nextStanding then
            self.standingOf, self.nextStanding = npc, now + STANDING_MS
            self.standing = npc and standing(npc) or {}
        end
        self.lines = {}
        for _, part in ipairs({ npc and moment(npc) or {}, self.standing, npc and around(npc) or {}, herd() }) do
            for _, line in ipairs(part) do table.insert(self.lines, line) end
        end
    end
end

local function saved()
    local away, ago = K.Save.status()
    return " " .. text("Saved", string.format("%d", away), ago and string.format("%d", ago) or "-")
end

function Window:render()
    ISCollapsableWindow.render(self)
    if self.isCollapsed then return end
    local hint = self.picking and text("PickHint", text(self.picking.key))
        or text("Status", string.format("%d", #K.npcs), string.format("%d", J.problems), J.file and (J.FOLDER .. J.file) or "-") .. saved()
    self:drawText(hint, PAD, self.hintY, 1, self.picking and 0.8 or 1, self.picking and 0.3 or 1, 1, FONT)
    local x, y = PAD * 2 + LIST_WIDTH, self.top
    self:setStencilRect(x, y, self.width - x - PAD, self.middle)
    for i, line in ipairs(self.lines or {}) do
        self:drawText(line, x, y + (i - 1) * self.line, 0.9, 0.9, 0.9, 1, FONT)
    end
    self:clearStencilRect()
end

function Window:close()
    self.picking = nil
    self:setVisible(false)
    self:removeFromUIManager()
end

function Window:new(x, y, width, height)
    local o = ISCollapsableWindow.new(self, x, y, width, height)
    o.line = getTextManager():getFontHeight(FONT)
    o.minimumWidth, o.minimumHeight = 480, 360
    o.nextRefresh, o.nextStanding, o.shownSerial, o.showDetails = 0, 0, -1, true
    o:setTitle(text("Menu") .. " " .. tostring(KinNative.version()))
    return o
end

function K.togglePanel()
    local problem = K.problem()
    if problem then
        getSpecificPlayer(0):Say(text("Menu") .. ": " .. getText(problem))
        return
    end
    local w = K.panel
    if w and w:getIsVisible() then
        w:close()
        return
    end
    if not w then
        w = Window:new(60, 120, 760, 560)
        w:initialise()
        K.panel = w
    end
    w:addToUIManager()
    w:setVisible(true)
end

----- picking a square with the mouse -----

local function squareUnderMouse()
    local z = math.floor(getSpecificPlayer(0):getZ())
    local x, y = ISCoordConversion.ToWorld(getMouseXScaled(), getMouseYScaled(), z)
    return getCell():getGridSquare(math.floor(x), math.floor(y), z)
end

local function highlight(square, r, g, b)
    if not square then return end
    local x, y = square:getX(), square:getY()
    addAreaHighlightForPlayer(0, x, y, x + 1, y + 1, square:getZ(), r, g, b, 0.6)
end

local function open()
    local w = K.panel
    return w and w:getIsVisible() and getSpecificPlayer(0) and w or nil
end

Events.OnMouseDown.Add(function()
    local w = open()
    if not w or not w.picking or w:isMouseOver() then return end
    local square = squareUnderMouse()
    if square then w.picking.pick(w, square) end
    if not isKeyDown(Keyboard.KEY_LSHIFT) then w.picking = nil end
end)

Events.OnRightMouseDown.Add(function()
    local w = open()
    if w then w.picking = nil end
end)

-- On the ground: where a click would land, where the chosen one is going and which window it is after
Events.OnTick.Add(function()
    local w = open()
    if not w then return end
    if w.picking and not w:isMouseOver() then highlight(squareUnderMouse(), 1, 0.8, 0.3) end
    local npc = w.chosen
    if not npc or npc.dead then return end
    highlight(npc.body:getCurrentSquare(), 0.3, 1, 0.3)
    if npc.order.kind == "go" then
        highlight(getCell():getGridSquare(npc.order.x, npc.order.y, npc.order.z), 0.3, 0.6, 1)
    end
    if npc.entry then highlight(npc.entry.near, 1, 1, 0.3) end
    if npc.fighting and npc.fighting.hold then highlight(npc.fighting.hold.square, 1, 0.3, 0.3) end
end)

----- the key -----

if getDebug() then
    table.insert(keyBinding, { value = "[KinWastes]" })
    table.insert(keyBinding, { value = BINDING, key = Keyboard.KEY_K })
    Events.OnKeyPressed.Add(function(key)
        if getCore():isKey(BINDING, key) and getSpecificPlayer(0) then K.togglePanel() end
    end)
end

Events.OnGameStart.Add(function() K.panel = nil end)
