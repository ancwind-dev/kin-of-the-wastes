-- The book of the zombies: a second file next to the journal, about them and not about the NPCs. The bridge looks at every
-- zombie near the player ten times a second and only looks (Ledger.java). Here it is written down:
--   PROBLEM zombie ...   what a healthy zombie never does: hangs in an animation, does not come although it is after
--                        somebody, does not see who stands before it, heals. Also in the journal.
--   after the player / after the NPCs   how far off they notice, how fast they come, how they attack, for how long they
--                        remember: both sides should look alike. If they do not, the mod treats zombies unfairly.
-- Works without any NPC too: that is how zombies are by themselves.

require "KinWastes/Journal"

local K = KinWastes
local H = {
    LOOK_MS = 100,
    SUM_MS = 60000,
    MAX_LINES = 20000,
    pending = {},
    lines = 0,
    last = {},              -- the last sum, for the debug window
    problems = 0,
}
K.Herd = H

local function write(text)
    if not H.file or H.lines >= H.MAX_LINES then return end
    H.lines = H.lines + 1
    local time = getGameTime()
    table.insert(H.pending, string.format("%8.2f %02d:%02d | %s", (getTimestampMs() - (K.Journal.startedAt or 0)) / 1000,
        time:getHour(), time:getMinutes(), text))
end

local function flush()
    if not H.file or #H.pending == 0 then return end
    local writer = getModStorage():appender(H.file)
    if writer then
        writer:write(table.concat(H.pending, "\r\n") .. "\r\n")
        writer:close()
    end
    H.pending = {}
end

local function each(text, what)
    for line in string.gmatch(text or "", "[^\n]+") do what(line) end
end

-- What there is to say now: at the end of a minute, and when the game is saved
function H.sum()
    local text = KinNative and KinNative.bookSum()
    if text then
        H.last = {}
        each(text, function(line)
            table.insert(H.last, line)
            write(line)
        end)
    end
    flush()
end

local nextLook, nextSum = 0, 0
local function tick()
    if not KinNative or not H.file or getGameSpeed() == 0 then return end
    local now = getTimestampMs()
    if now < nextLook then return end
    nextLook = now + H.LOOK_MS
    local player = getSpecificPlayer(0)
    if not player then return end
    each(KinNative.book(player), function(line)
        H.problems = H.problems + 1
        write(line)
        K.note(nil, line)
    end)
    if now >= nextSum then
        nextSum = now + H.SUM_MS
        H.sum()
    end
end

Events.OnGameStart.Add(function()
    H.pending, H.lines, H.last, H.problems, H.file = {}, 0, {}, 0, nil
    nextLook, nextSum = 0, getTimestampMs() + H.SUM_MS
    if K.problem() or not K.Journal.slot then return end
    H.file = string.format("KinWastes_zombies_%d.txt", K.Journal.slot)
    local writer = getModStorage():writer(H.file)
    writer:write("Kin of the Wastes, the zombies. The two sides should look alike. Columns: real seconds, game clock | what\r\n")
    writer:close()
    K.note(nil, "the zombies have a book of their own: " .. H.file)
end)
Events.OnTick.Add(tick)
Events.OnSave.Add(function() if H.file then H.sum() end end)
