-- What it wears. As a player does with the clothing window open, an NPC weighs each piece against what it has on:
--   warmth for the weather, on each part of the body. Layers add up; wet, worn and torn things warm less (Thermoregulator);
--   against teeth and nails: what the game counts on each part (Clothing:getDefForPart), and how often that part is bitten;
--   what it costs: slower legs and blows, discomfort, weight, a narrow view. The more there is of it, the more each bit counts.
-- What has to come off for it (two jackets do not fit) is counted, too. So a leather jacket is worn in summer, but not
-- in a heat wave; a padded one only in the cold; and nobody ends up as a tank, the legs have to outrun sprinters.
-- Not everybody weighs alike: a firefighter carries more than a burglar would.
-- It puts on what is worth it, takes off what is too warm, and keeps a warm thing in the bag for a cold night.
-- Things are judged by what they do, not by name, so those of other mods count, too.

require "KinWastes/Journal"

local K = KinWastes
local D = {
    MILD = 21,              -- degrees: from here down it wants clothes for warmth ...
    LAYER = 18,             -- ... so many degrees less, and it is a whole layer of insulation 1 more
    FULL = 1.5,             -- more warmth than this on one part nobody looks for
    HOT = 0.55,             -- so much more than it needs is still pleasant
    GUARD = 1.25,           -- what one percent less of teeth is worth, against one percent of speed
    DRY = 40,               -- and what it is worth to stay dry in heavy rain
    GAIN = 2,               -- a piece must be worth so much more than what comes off for it ...
    OFF = 3,                -- ... and to take one off, it must be so much of a burden
    COLD = { 0.15, 0.15 },  -- it freezes, and looks for clothes: so much warmth missing, and more the colder it is
    FEEL = { cold = 5, wind = 3, hot = 4 },     -- so many degrees for each level of the game's moodles
    KEEP = 0.5,             -- what is this warm, or this waterproof, goes into the bag when it comes off ...
    KEEP_WEIGHT = 3.2,      -- ... unless it is heavier than this
    SLOW_SHOES = 0.85,      -- slippers, flip-flops: nothing to run in
    STATE_MS = 10000,       -- the weather, and what it wears, looked at anew
    LOOK_MS = 15000,        -- into its own bag, and what could come off
}
K.Dress = D

-- By BloodBodyPartType:index(): hands, forearms, upper arms, torso up and down, head, neck, groin, thighs, shins, feet, back.
-- A standing zombie goes for anything from the hands to the neck, one time in ten lower (BodyDamage.AddRandomDamageFromZombie)
local RISK = { [0] = 1, 1, 1, 1, 1, 1, 1, 1, 0.8, 1, 0.8, 0.35, 0.35, 0.35, 0.35, 0.1, 0.1, 0.5 }
-- Where the cold gets in first
local SKIN = { [0] = 1.5, 1.5, 1, 1, 1, 1, 1, 1, 2.5, 1.5, 1, 1, 1, 1, 1, 1.5, 1.5, 1 }
local LAST, TORSO, GROIN = 17, 6, 10
local ALL_RISK, ALL_SKIN = 0, 0
for i = 0, LAST do ALL_RISK, ALL_SKIN = ALL_RISK + RISK[i], ALL_SKIN + SKIN[i] end
local REGIONS = { { "arms", 2, 5 }, { "hands", 0, 1 }, { "torso", 6, 7 }, { "neck", 9, 9 }, { "head", 8, 8 }, { "legs", 11, 14 } }

-- How much somebody minds being slowed down
local CARE = { athlete = 1.5, burglar = 1.5, teacher = 1.1, soldier = 0.75, firefighter = 0.65, police = 0.85 }

local function places(names)
    local out = {}
    for name in names:gmatch("%S+") do
        local place = ItemBodyLocation[name]
        if place then out[place] = true end
    end
    return out
end
-- Costumes, skirts, suits against gas: not for this life
local NEVER = places("BATH_ROBE FULL_ROBE BODY_COSTUME DRESS LONG_DRESS SKIRT LONG_SKIRT SHORTS_SHORT FULL_SUIT FULL_SUIT_HEAD FULL_SUIT_HEAD_SCBA FULL_TOP SCBA SCBANOTANK TAIL WOUND BANDAGE ZED_DMG")
-- Changed, but not simply taken off
local DECENT = places("PANTS PANTS_SKINNY PANTS_EXTRA SHORT_PANTS BOILERSUIT SHIRT SHORT_SLEEVE_SHIRT TSHIRT TANK_TOP SHOES SOCKS")

local function each(list, f)
    for i = 0, list:size() - 1 do f(list:get(i)) end
end

----- the weather -----

-- Degrees to dress for: between this hour and the mean of the day, and how the body feels it. The second: how hard it rains
function D.weather(body)
    local climate = getClimateManager and getClimateManager()
    local season = climate and climate:getSeason()
    if not season then return D.MILD, 0 end
    local moodles = body:getMoodles()
    local function level(kind) return moodles:getMoodleLevel(kind) end
    local hot = level(MoodleType.HYPERTHERMIA)
    local degrees = (climate:getTemperature() + season:getDayMeanTemperature()) / 2
        - D.FEEL.cold * level(MoodleType.HYPOTHERMIA) - D.FEEL.wind * level(MoodleType.WINDCHILL)
        + (hot > 1 and D.FEEL.hot * hot or 0)
    return degrees, climate:getPrecipitationIsSnow() and 0 or climate:getPrecipitationIntensity()
end

----- one piece -----

-- What it does on each part, and what it costs; nil for what is not for wearing
local function facts(item)
    if not instanceof(item, "Clothing") or item:isBroken() or item:isCosmetic() then return nil end
    local place, parts = item:getBodyLocation(), item:getCoveredParts()
    if not place or NEVER[place] or parts:size() == 0 then return nil end
    local f = { item = item, place = place, bite = {}, scratch = {}, heat = {}, water = {},
        run = 100 * (1 - item:getRunSpeedModifier()), blow = 100 * (1 - item:getCombatSpeedModifier()),
        nag = item:getDiscomfortModifier(), weight = item:getEquippedWeight(),
        blind = 2 - item:getVisionModifier() - item:getHearingModifier() }
    local worn = item:getConditionMax() > 0 and item:getCondition() / item:getConditionMax() or 1
    f.warmth = item:getInsulation() * (1 - 0.75 * item:getWetness() / 100) * (0.5 + 0.5 * worn)
    f.dry = item:getWaterResistance()
    local visual = item:getHolesNumber() > 0 and item:getVisual() or nil
    each(parts, function(part)
        local i = part:index()
        if i > LAST then return end
        f.bite[i], f.scratch[i] = item:getDefForPart(part, true, false), item:getDefForPart(part, false, false)
        local whole = not visual or visual:getHole(part) <= 0
        f.heat[i], f.water[i] = whole and f.warmth or 0, whole and f.dry or 0
    end)
    return f
end

----- all it wears -----

-- The more of a burden there already is, the more each bit counts
local function burden(percent)
    return percent > 0 and percent + percent * percent / 40 or percent
end

-- What it would be with these off and that one on
local function weigh(st, off, new)
    local r = { guard = 0, short = 0, warmth = 0, dry = 0, run = 0, blow = 0, nag = 0, weight = 0, blind = 0, torso = false, groin = false }
    local on = {}
    for _, f in ipairs(st.worn) do if not (off and off[f]) then table.insert(on, f) end end
    if new then table.insert(on, new) end
    for i = 0, LAST do
        local bite, scratch, heat, water, covered = 0, 0, 0, 0, false
        for _, f in ipairs(on) do
            if f.heat[i] then
                bite, scratch, heat, water, covered = bite + f.bite[i], scratch + f.scratch[i], heat + f.heat[i], water + f.water[i], true
            end
        end
        r.guard = r.guard + RISK[i] * (0.7 * math.min(100, bite) + 0.3 * math.min(100, scratch))
        r.short = r.short + SKIN[i] * math.max(0, st.want - heat)
        r.warmth = r.warmth + SKIN[i] * heat
        r.dry = r.dry + SKIN[i] * math.min(1, water)
        if i == TORSO then r.torso = covered elseif i == GROIN then r.groin = covered end
    end
    r.guard, r.short, r.warmth, r.dry = r.guard / ALL_RISK, r.short / ALL_SKIN, r.warmth / ALL_SKIN, r.dry / ALL_SKIN
    for _, f in ipairs(on) do
        for _, what in ipairs({ "run", "blow", "nag", "weight", "blind" }) do r[what] = r[what] + f[what] end
    end
    r.hot = math.max(0, r.warmth - st.bear)
    r.score = D.GUARD * r.guard - 100 * r.short - 50 * r.hot + D.DRY * r.dry * math.min(1, 2 * st.rain)
        - st.care * (burden(r.run) + 0.8 * burden(r.blow)) - 10 * r.nag - 20 * r.nag * r.nag - r.weight - 6 * r.blind
    return r
end

local function owner(body)
    for _, npc in ipairs(K.npcs or {}) do if npc.body == body then return npc end end
    return nil
end

-- The weather, and what it wears in it; kept for a while
local function state(body)
    local npc, now = owner(body), getTimestampMs()
    local st, items = npc and npc.dress, body:getWornItems()
    if st and now < st.till and st.count == items:size() then return st end
    st = { worn = {}, fixed = {}, seen = {}, count = items:size(), till = now + D.STATE_MS,
        care = npc and npc.past and CARE[npc.past.trade] or 1 }
    st.degrees, st.rain = D.weather(body)
    local need = (D.MILD - st.degrees) / D.LAYER
    st.want, st.bear = math.max(0, math.min(D.FULL, need)), need + D.HOT
    for i = 0, items:size() - 1 do
        local item = items:getItemByIndex(i)
        -- Belts, holsters, bags: they stay, whatever comes
        local f = item and not (item:getAttachmentsProvided() and item:getAttachmentsProvided():size() > 0) and facts(item)
        if f then table.insert(st.worn, f)
        elseif item then table.insert(st.fixed, instanceof(item, "InventoryContainer") and item:canBeEquipped() or item:getBodyLocation()) end
    end
    st.now = weigh(st)
    if npc then npc.dress = st end
    return st
end

function D.changed(body)
    local npc = owner(body)
    if npc then npc.dress, npc.dressAt = nil, nil end
end

local function clash(group, a, b)
    return a == b and not group:isMultiItem(a) or a ~= b and group:isExclusive(a, b)
end

-- What has to come off for something in this place: a set of facts; or nil when that is not to be had
local function comesOff(body, st, place)
    local group, off = body:getBodyLocationGroup(), {}
    for _, other in ipairs(st.fixed) do if other and clash(group, place, other) then return nil end end
    for _, f in ipairs(st.worn) do if clash(group, place, f.place) then off[f] = true end end
    return off
end

-- Can it be worn over what is on? For KinWastes/Past
function D.fits(body, item)
    local group, items = body:getBodyLocationGroup(), body:getWornItems()
    for i = 0, items:size() - 1 do
        local other = items:getItemByIndex(i)
        local at = instanceof(other, "InventoryContainer") and other:canBeEquipped() or other:getBodyLocation()
        if at and clash(group, item:getBodyLocation(), at) then return false end
    end
    return true
end

-- In words, the main reason first
local function reason(st, a, b)
    local warm, cool, safe = 100 * (a.short - b.short), 50 * (a.hot - b.hot), D.GUARD * (b.guard - a.guard)
    local dry, light = D.DRY * (b.dry - a.dry) * math.min(1, 2 * st.rain), burden(a.run) - burden(b.run)
    local most = math.max(warm, cool, safe, dry, light)
    local why
    if most == warm then why = string.format("warmer for %.0f degrees, %.2f to %.2f of %.2f", st.degrees, a.warmth, b.warmth, st.want)
    elseif most == safe then why = string.format("safer from teeth, %.0f%% to %.0f%%", a.guard, b.guard)
    elseif most == cool then why = string.format("cooler for %.0f degrees, %.2f to %.2f", st.degrees, a.warmth, b.warmth)
    elseif most == dry then why = "against the rain"
    else why = "lighter on the feet" end
    if b.run - a.run >= 1 then why = why .. string.format(", %.0f%% slower", b.run - a.run) end
    return why
end

local function covers(before, after)
    return (after.torso or not before.torso) and (after.groin or not before.groin)
end

-- How much better off it would be with this on, why, and what comes off for it; or nil and why not
function D.worth(body, item)
    local st = state(body)
    local v = st.seen[item]
    if v then return v.gain, v.why, v.off end
    v = {}
    st.seen[item] = v
    local f = facts(item)
    local off = f and comesOff(body, st, f.place)
    if not f then v.why = "nothing for me to wear"
    elseif not off then v.why = "does not go with my bag and belts"
    else
        local then_ = weigh(st, off, f)
        local gain = then_.score - st.now.score
        if gain >= D.GAIN and covers(st.now, then_) then v.gain, v.why, v.off = gain, reason(st, st.now, then_), off
        else v.why = string.format("no better than what I wear, %+.0f", gain) end
    end
    return v.gain, v.why, v.off
end

-- Too little on for this weather
function D.cold(body)
    local st = state(body)
    return st.now.short > D.COLD[1] + D.COLD[2] * st.want
end

-- Shoes it cannot run in
function D.slowShoes(item)
    return item:getRunSpeedModifier() < D.SLOW_SHOES
end

-- Is what comes off worth carrying? new: what is worn instead
local function kept(body, old, new)
    if not K.Gear.bag(body) or body:getInventoryWeight() > K.Loot.LOAD * body:getMaxWeight() then return false end
    if old:getActualWeight() > D.KEEP_WEIGHT or K.Gear.isShoes(old) then return false end
    return old:getInsulation() >= D.KEEP and (not new or new:getInsulation() < old:getInsulation())
        or old:getWaterResistance() >= D.KEEP and (not new or new:getWaterResistance() < old:getWaterResistance())
end

-- It came off: into the bag later (KinWastes/Gear), to be torn up, or it stays where it falls
function D.leave(body, old, new)
    if kept(body, old, new) or K.Mend.tearable(old) and K.Mend.supply(body) < K.Loot.WANT.bandage then return end
    body:getInventory():Remove(old)
    body:getCurrentSquare():AddWorldInventoryItem(old, 0.5, 0.5, 0)
end

----- what comes next: from KinWastes/Gear, with the hands free -----

-- "on", "fetch" (out of the bag) or "off", the piece, and what is said about it. loose: what it has in the pockets
function D.next(npc, loose, now)
    local body = npc.body
    local function best(list, test)
        local item, most, why, off
        for _, thing in ipairs(list) do
            if instanceof(thing, "Clothing") and not K.Gear.isShoes(thing) and not (test and test(thing)) then
                local gain, reason_, off_ = D.worth(body, thing)
                if gain and (not most or gain > most) then item, most, why, off = thing, gain, reason_, off_ end
            end
        end
        return item, why, off
    end
    local item, why, off = best(loose)
    if item then
        local old = {}
        for f in pairs(off) do table.insert(old, f.item:getFullType()) end
        return "on", item, "put on " .. item:getFullType() .. (#old > 0 and " instead of " .. table.concat(old, ", ") or "") .. ": " .. why
    end
    if npc.dressAt and now < npc.dressAt then return nil end
    npc.dressAt = now + D.LOOK_MS
    local bag = K.Gear.bag(body)
    if bag then
        local inside = {}
        each(bag:getInventory():getItems(), function(thing) table.insert(inside, thing) end)
        item, why = best(inside, function(thing) return K.Gear.clumsy(npc, thing, now) end)
        if item then
            npc.dressAt = nil
            return "fetch", item, "out of the bag: " .. item:getFullType() .. ", " .. why
        end
    end
    local st, most = state(body), nil
    for _, f in ipairs(st.worn) do
        if not DECENT[f.place] and not K.Gear.clumsy(npc, f.item, now) then
            local then_ = weigh(st, { [f] = true })
            local gain = then_.score - st.now.score
            if gain >= D.OFF and (not most or gain > most) and covers(st.now, then_) then
                item, most, why = f.item, gain, reason(st, st.now, then_)
            end
        end
    end
    if item then return "off", item, "took off " .. item:getFullType() .. ": " .. why end
    return nil
end

----- for the debug window -----

-- Something to choose from, at its feet
function D.give(npc)
    if npc.dead then return end
    for _ = 1, 8 do
        local item = instanceItem("Base." .. K.Past.anyClothes())
        if item then npc.body:getCurrentSquare():AddWorldInventoryItem(item, ZombRandFloat(0.2, 0.8), ZombRandFloat(0.2, 0.8), 0) end
    end
    K.log("given by the player: a heap of clothes", npc)
end

function D.describe(npc)
    local st = state(npc.body)
    local r, out = st.now, {}
    for _, region in ipairs(REGIONS) do
        local sum = 0
        for i = region[2], region[3] do
            local bite = 0
            for _, f in ipairs(st.worn) do bite = bite + (f.bite[i] or 0) end
            sum = sum + math.min(100, bite)
        end
        table.insert(out, string.format("%s %.0f", region[1], sum / (region[3] - region[2] + 1)))
    end
    return string.format("%.0f degrees%s, warmth %.2f of %.2f%s; against bites: %s; speed %+.0f%%, blows %+.0f%%", st.degrees,
        st.rain > 0.05 and ", rain" or "", r.warmth, st.want, D.cold(npc.body) and " (cold)" or r.hot > 0.1 and " (too warm)" or "",
        table.concat(out, ", "), -r.run, -r.blow)
end
