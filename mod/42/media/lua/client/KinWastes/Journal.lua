-- The journal: the story of every NPC, written to be read afterwards, when nobody can look at the screen any more.
-- %USERPROFILE%\Zomboid\mod_storage\kinofthewastes\KinWastes_journal_<1..5>.txt (the game gives each mod its own
-- folder), a new one each session, the oldest is overwritten.
--   K.log   what matters: also goes to console.txt
--   K.note  everything else: the journal only
-- Write down changes and reasons, not repetitions. Lines that begin with PROBLEM, WARN or ERROR are what to look for.

require "KinWastes/Core"

local K = KinWastes
local J = {
    FOLDER = "Zomboid/mod_storage/kinofthewastes/",
    SLOTS = 5,
    FLUSH_MS = 1000,        -- the file is closed after every write, so a crash loses a second at most
    MAX_LINES = 60000,      -- about 6 MB
    RECENT = 200,           -- lines kept for the debug window
    recent = {},
    pending = {},
    lines = 0,
    problems = 0,
    marks = 0,
    serial = 0,             -- grows with every line: tells the window there is something new
}
K.Journal = J

local function clock()
    local seconds = (getTimestampMs() - (J.startedAt or getTimestampMs())) / 1000
    local time = getGameTime()
    return string.format("%8.2f %02d:%02d", seconds, time:getHour(), time:getMinutes())
end

local function isProblem(text)
    return text:find("^PROBLEM") ~= nil or text:find("^WARN") ~= nil or text:find("^ERROR") ~= nil
end

function K.note(npc, text)
    text = tostring(text)
    local problem = isProblem(text)
    if problem then J.problems = J.problems + 1 end
    J.serial = J.serial + 1
    local line = clock() .. " | " .. (npc and npc.name or "-") .. " | " .. text
    table.insert(J.recent, { npc = npc, text = text, line = line, problem = problem })
    if #J.recent > J.RECENT then table.remove(J.recent, 1) end
    if not J.file or J.lines >= J.MAX_LINES then return end
    J.lines = J.lines + 1
    if J.lines == J.MAX_LINES then line = line .. "\r\n(the journal is full)" end
    table.insert(J.pending, line)
end

function K.log(text, npc)
    print("[Kin] " .. (npc and (npc.name .. ": ") or "") .. tostring(text))
    K.note(npc, text)
end

function J.flush()
    if not J.file or #J.pending == 0 then return end
    local writer = getModStorage():appender(J.file)
    if writer then
        writer:write(table.concat(J.pending, "\r\n") .. "\r\n")
        writer:close()
    end
    J.pending = {}
end

local function nextSlot()
    local name = "KinWastes_journal_slot.txt"
    local slot = 0
    local reader = getModStorage():reader(name)
    if reader then
        slot = tonumber(reader:readLine() or "") or 0
        reader:close()
    end
    slot = slot % J.SLOTS + 1
    local writer = getModStorage():writer(name)
    writer:write(string.format("%d", slot))
    writer:close()
    return slot
end

local function modList()
    local mods, out = getActivatedMods(), {}
    for i = 0, mods:size() - 1 do table.insert(out, tostring(mods:get(i))) end
    return table.concat(out, ", ")
end

function J.start()
    J.recent, J.pending, J.lines, J.problems, J.marks = {}, {}, 0, 0, 0
    J.startedAt = getTimestampMs()
    J.nextFlush = 0
    local ok, slot = pcall(nextSlot)
    if not ok then
        J.file, J.slot = nil, nil
        K.log("WARN no journal file: " .. tostring(slot))
        return
    end
    J.file = string.format("KinWastes_journal_%d.txt", slot)
    local writer = getModStorage():writer(J.file)   -- empties what the slot held
    writer:write("Kin of the Wastes journal. Columns: real seconds, game clock | who | what\r\n")
    writer:close()
    J.slot = slot
    K.log("journal: " .. J.FOLDER .. J.file)
    K.note(nil, "game " .. getCore():getVersion() .. ", debug " .. tostring(getDebug()) .. ", mods: " .. modList())
end

local function tick()
    if not J.file then return end
    local now = getTimestampMs()
    if now < J.nextFlush then return end
    J.nextFlush = now + J.FLUSH_MS
    J.flush()
end

-- First among our handlers: the others already write
Events.OnGameStart.Add(function()
    J.start()
    local problem = K.problem()
    if problem then
        K.log("WARN off: " .. problem .. (KinNative and (" " .. tostring(KinNative.startError())) or ""))
    else
        K.log("ready, bridge " .. tostring(KinNative.version()))
    end
end)
Events.OnTick.Add(tick)
