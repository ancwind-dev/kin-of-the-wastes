-- Getting in through a window. The game's pathfinding takes a shut window for a wall, and a locked door for a way in:
-- even next to an open window it leads to the door (seen in game, 0.0.3). So when a walk ends short of the goal, the
-- NPC picks a window that leads there, walks up to it, opens it, or breaks it and clears the glass, and climbs
-- through by itself. Only then the pathfinder is asked again, from the other side.
-- The game's own "open window" is of no use: for anyone but a real player it plays the animation and opens nothing.

require "KinWastes/Journal"
require "TimedActions/ISBaseTimedAction"
require "TimedActions/ISSmashWindow"
require "TimedActions/ISRemoveBrokenGlass"
require "TimedActions/ISClimbThroughWindow"

local K = KinWastes
local W = {
    NEAR_NPC = 8,           -- tiles searched around the NPC ...
    NEAR_GOAL = 12,         -- ... and around its goal
    MAX_TRIED = 4,          -- windows per order
    OPEN_BONUS = 15,        -- an open window is worth this many tiles more
    MAX_WORK = 5,           -- actions on one window
    MAX_CLIMBS = 3,         -- tries to get through one window
    CLIMB_START_MS = 1500,  -- the body may take this long to begin climbing ...
    CLIMB_MS = 12000,       -- ... and this long to be through
}
K.Windows = W

KinOpenWindowAction = ISBaseTimedAction:derive("KinOpenWindowAction")

function KinOpenWindowAction:isValid()
    return self.window:getObjectIndex() ~= -1 and not self.window:IsOpen() and not self.window:isSmashed()
end

function KinOpenWindowAction:waitToStart()
    self.character:faceThisObject(self.window)
    return self.character:shouldBeTurning()
end

function KinOpenWindowAction:start()
    self:setActionAnim("Loot")
    self.character:SetVariable("LootPosition", "Mid")
    self:setOverrideHandModels(nil, nil)
end

function KinOpenWindowAction:perform()
    self.window:ToggleWindow(self.character)
    if self.window:IsOpen() then self.character:playSound("OpenWindow") end
    ISBaseTimedAction.perform(self)
end

function KinOpenWindowAction:new(character, window)
    local o = ISBaseTimedAction.new(self, character)
    o.window = window
    o.maxTime = 50
    o.useProgressBar = false
    return o
end

local function passable(window)
    return window:IsOpen() or (window:isSmashed() and window:isGlassRemoved())
end

local function distance(square, x, y)
    local dx, dy = square:getX() - x, square:getY() - y
    return math.sqrt(dx * dx + dy * dy)
end

local function where(square)
    return string.format("%d,%d", square:getX(), square:getY())
end

-- A window stands on the north or the west edge of its square
local function otherSide(window)
    local s = window:getSquare()
    if not s then return nil end
    if window:isNorth() then return getCell():getGridSquare(s:getX(), s:getY() - 1, s:getZ()) end
    return getCell():getGridSquare(s:getX() - 1, s:getY(), s:getZ())
end

-- Would this window help? Its far side must be in the building the goal is in, or outside if the goal is.
local function consider(npc, window, list)
    local a, b = window:getSquare(), otherSide(window)
    if not a or not b or npc.triedWindows[window] then return end
    if window:isInvincible() or window:isBarricaded() then return end
    local body, goal = npc.body, npc.order
    local here = body:getCurrentSquare()
    local target = getCell():getGridSquare(goal.x, goal.y, goal.z)
    if not here or not target then return end
    local room = here:getRoom()
    local near, far = a, b
    local aSame, bSame = a:getRoom() == room, b:getRoom() == room
    if (bSame and not aSame) or (aSame == bSame
            and distance(b, body:getX(), body:getY()) < distance(a, body:getX(), body:getY())) then
        near, far = b, a
    end
    if far:getBuilding() ~= target:getBuilding() then return end
    table.insert(list, { window = window, near = near, far = far,
        cost = distance(near, body:getX(), body:getY()) + distance(far, goal.x, goal.y)
            - (passable(window) and W.OPEN_BONUS or 0) })
end

local function search(npc, cx, cy, radius, list, seen)
    local z, cell = npc.order.z, getCell()
    for x = math.floor(cx) - radius, math.floor(cx) + radius do
        for y = math.floor(cy) - radius, math.floor(cy) + radius do
            local square = cell:getGridSquare(x, y, z)
            local window = square and square:getWindow()
            if window and not seen[window] then
                seen[window] = true
                consider(npc, window, list)
            end
        end
    end
end

-- Choose a window for the present order; false when there is none left to try
function W.begin(npc)
    npc.triedWindows = npc.triedWindows or {}
    npc.windowsTried = npc.windowsTried or 0
    if npc.windowsTried >= W.MAX_TRIED or math.floor(npc.body:getZ()) ~= npc.order.z then return false end
    local list, seen = {}, {}
    search(npc, npc.body:getX(), npc.body:getY(), W.NEAR_NPC, list, seen)
    search(npc, npc.order.x, npc.order.y, W.NEAR_GOAL, list, seen)
    local best
    for _, c in ipairs(list) do
        if not best or c.cost < best.cost then best = c end
    end
    if not best then
        K.note(npc, "windows: none that would lead there")
        return false
    end
    npc.triedWindows[best.window] = true
    npc.windowsTried = npc.windowsTried + 1
    npc.entry = { window = best.window, near = best.near, far = best.far, walks = 0, work = 0, climbs = 0 }
    K.log("trying the window at " .. where(best.window:getSquare()) .. " (" .. #list .. " to choose from), from "
        .. where(best.near) .. " to " .. where(best.far), npc)
    return true
end

local function drop(npc, why, problem)
    K.log((problem and "PROBLEM window: " or "window: ") .. why, npc)
    npc.entry = nil
    return "failed"
end

-- Is the body on the far side of the window by now?
local function across(body, e)
    local s = e.window:getSquare()
    local inside                            -- on the window's own square's side of its edge
    if e.window:isNorth() then inside = body:getY() >= s:getY() else inside = body:getX() >= s:getX() end
    return inside == (e.far == s)
end

local function climb(npc, e, now, start)
    if e.climbs >= W.MAX_CLIMBS then return drop(npc, "could not climb through in " .. e.climbs .. " tries", true) end
    if not e.window:canClimbThrough(npc.body) then
        return drop(npc, "it is open, but the game will not let me climb", true)
    end
    e.climbs = e.climbs + 1
    e.climbAt = now
    K.note(npc, "window: the way is open, climbing")
    start(npc, ISClimbThroughWindow:new(npc.body, e.window, 0))
    return "busy"
end

-- After climb(): nil when it has to be tried again
local function climbing(npc, e, now)
    local body = npc.body
    local state = tostring(body:getCurrentActionContextStateName())
    local spent = now - e.climbAt
    if state:find("climb") or state == "falldown" or state == "onground" or state == "getup" then
        if spent < W.CLIMB_MS then return "busy" end
        return drop(npc, "stuck in it, body " .. state, true)
    end
    if across(body, e) then
        K.log(string.format("window: I am through, %.1f s", spent / 1000), npc)
        npc.entry = nil
        return "ready"
    end
    if spent < W.CLIMB_START_MS then return "busy" end
    K.note(npc, "window: still on the same side, body " .. state)
    e.climbAt = nil
    return nil
end

-- One step of the present window; called while no action is running. "busy", "ready" (on the other side) or "failed".
-- start(npc, action) and walk(npc, square) come from Npc.lua.
function W.step(npc, now, start, walk)
    local e, body = npc.entry, npc.body
    local window = e.window
    if e.climbAt then
        local result = climbing(npc, e, now)
        if result then return result end
    end
    if window:getObjectIndex() == -1 then return drop(npc, "it is gone") end
    local here = body:getCurrentSquare()
    if here ~= e.near then
        if e.walks >= 3 then return drop(npc, "cannot get to it") end
        e.walks = e.walks + 1
        walk(npc, e.near)
        return "busy"
    end
    if window:isBarricaded() then return drop(npc, "it is barricaded") end
    if passable(window) then return climb(npc, e, now, start) end
    if e.work >= W.MAX_WORK then return drop(npc, "still shut after " .. e.work .. " tries", true) end
    e.work = e.work + 1
    if window:isSmashed() then
        K.note(npc, "window: clearing the glass")
        start(npc, ISRemoveBrokenGlass:new(body, window))
    elseif window:isPermaLocked() or (window:isLocked() and here:isOutside()) or e.work > 2 then
        K.note(npc, "window: " .. (e.work > 2 and "does not open" or "locked") .. ", breaking it")
        start(npc, ISSmashWindow:new(body, window))
    else
        K.note(npc, "window: opening")
        start(npc, KinOpenWindowAction:new(body, window))
    end
    return "busy"
end
