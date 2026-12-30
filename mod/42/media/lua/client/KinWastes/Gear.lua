-- What it carries, and where. When the hands are free an NPC puts its things in order, one after the other, as a player
-- does with the inventory open:
--   a better bag takes the place of the old one: on with it, everything over, the old one stays there. What is of no use to it
--   flies out when it carries too much;
--   the best weapon in hand, a bag on the back, a belt round the waist, other shoes when its own are done for;
--   without a bag it knots one from a sheet (the game's recipe MakeSheetSlingBag), if it has a bandage at all;
--   it puts on what is warmer or safer than what it wears, and takes off what is too warm (KinWastes/Dress);
--   without bandages it tears up sheets and cotton clothes;
--   the spare weapon goes where a player's hotbar has it: on the belt or on the back;
--   food, drink and the rest go into the bag. Bandages stay at hand: Mend looks for them in the pockets only.
-- In a fight it draws the spare weapon when the one in its hands breaks.
-- The game's actions for belts turn to the hotbar of the player at the screen; these do the same without it.

require "KinWastes/Journal"
require "KinWastes/Mend"
require "KinWastes/Dress"
require "TimedActions/ISBaseTimedAction"
require "TimedActions/ISInventoryTransferAction"
require "Hotbar/ISHotbarAttachDefinition"

local K = KinWastes
local G = {
    HANDS_TIME = 50,        -- a weapon out of the pocket (ISInventoryPaneContextMenu), a bag or a belt (ISWearClothing)
    DRAW_TIME = 20,         -- a weapon that hangs at hand (ISHotbar:equipItem)
    ATTACH_TIME = 30,       -- ISAttachItemHotbar; it ends when the thing hangs there, so this only sets the pace ...
    ATTACH_LONGEST = 200,   -- ... unless the animation never says so
    LOOK_MS = 2000,         -- with everything in order: look again after this long
    TRIES = 3,              -- with one thing ...
    PAUSE_MS = 60000,       -- ... then it is left alone this long
    SHOES = 0.3,            -- shoes to change into are at least this good
}
G.SLINGS = { ["Base.Sheet"] = "Base.Bag_SheetSlingBag" }
K.Gear = G

local function each(list, f)
    for i = 0, list:size() - 1 do f(list:get(i)) end
end

function G.bag(body)
    local bag = body:getClothingItem_Back()
    return bag and instanceof(bag, "InventoryContainer") and bag or nil
end

-- For comparing: what it holds, and how much of the weight it takes off
function G.bagWorth(bag)
    return bag:getInventory():getCapacity() * (100 + bag:getWeightReduction()) / 100
end

-- What it would carry with that one on its back, the things of the old one in it, and the old one left behind
function G.withBag(body, new)
    local old = G.bag(body)
    local function onBack(bag, much) return 0.3 * bag:getActualWeight() + much * (100 - bag:getWeightReduction()) / 100 end
    local much = old and old:getInventory():getContentsWeight() or 0
    return body:getInventoryWeight() - (old and onBack(old, much) or 0) + onBack(new, much + new:getInventory():getContentsWeight())
end

----- the places for weapons -----

-- What the clothes offer, as ISHotbar:refresh has it; swap: where things hang on the back when there is a bag, too
local function places(body)
    local out, have, swap = {}, {}, {}
    local function add(kind)
        if have[kind] then return end
        for _, def in ipairs(ISHotbarAttachDefinition) do
            if def.type == kind then
                have[kind] = true
                table.insert(out, def)
                return
            end
        end
    end
    add("Back")
    local worn = body:getWornItems()
    for i = 0, worn:size() - 1 do
        local item = worn:getItemByIndex(i)
        if item and item:getAttachmentsProvided() then each(item:getAttachmentsProvided(), add) end
        if item and item:getAttachmentReplacement() then
            for _, def in ipairs(ISHotbarAttachDefinition.replacements) do
                if def.type == item:getAttachmentReplacement() then
                    for kind, model in pairs(def.replacement) do swap[kind] = model end
                end
            end
        end
    end
    return out, have, swap
end

-- Where this weapon can hang: the place, the spot on the body, the number of the place; or nil
function G.placeFor(body, item)
    local kind = item:getAttachmentType()
    if not kind then return nil end
    local taken = {}
    each(body:getInventory():getItems(), function(other)
        if other ~= item and body:isAttachedItem(other) then taken[tostring(other:getAttachedSlotType())] = true end
    end)
    local list, _, swap = places(body)
    for index, def in ipairs(list) do
        local spot = def.attachments[kind]
        if spot and def.type == "Back" and swap[kind] then spot = swap[kind] end
        if spot and spot ~= "null" and not taken[def.type] then return def, spot, index end
    end
    return nil
end

-- Clothes that offer places it does not have yet: belts, holsters
function G.isBelt(body, item)
    if not instanceof(item, "Clothing") or not item:getAttachmentsProvided() then return false end
    local _, have = places(body)
    local new = false
    each(item:getAttachmentsProvided(), function(kind) if not have[kind] then new = true end end)
    return new
end

function G.isShoes(item)
    return instanceof(item, "Clothing") and item:getBodyLocation() == ItemBodyLocation.SHOES
end

-- Good for a while
function G.goodShoes(item)
    return item:getCondition() >= G.SHOES * item:getConditionMax()
end

-- Shall these go on its feet: for want of others, or because it has slippers on and these are for running
function G.betterShoes(body, item)
    if not G.isShoes(item) or not G.goodShoes(item) then return false end
    if K.Mend.soleless(body) then return true end
    return K.Dress.slowShoes(body:getWornItem(ItemBodyLocation.SHOES)) and not K.Dress.slowShoes(item)
end

local function slotOf(item)
    for _, def in ipairs(ISHotbarAttachDefinition) do
        if def.type == item:getAttachedSlotType() then return def end
    end
    return nil
end

function G.takeOff(body, item)
    body:removeAttachedItem(item)
    item:setAttachedSlot(-1)
    item:setAttachedSlotType(nil)
    item:setAttachedToModel(nil)
end

----- the hands -----

local function action(name)
    local a = ISBaseTimedAction:derive(name)
    function a:isValid() return self.character:getInventory():contains(self.item) end
    function a:complete() return true end
    function a:quiet()
        if self.sound then self.character:getEmitter():stopSound(self.sound) end
        self.sound = nil
    end
    function a:stop()
        self:quiet()
        ISBaseTimedAction.stop(self)
    end
    return a
end

local function newAction(class, body, item, time)
    local o = ISBaseTimedAction.new(class, body)
    o.item, o.maxTime = item, time
    o.stopOnWalk, o.stopOnRun, o.stopOnAim = true, true, true
    return o
end

-- The game's own action, but it would turn the pages of the player's loot window
local Take = ISInventoryTransferAction:derive("KinWastesTake")
G.Take = Take

function Take:waitToStart()
    if not self.place or not self.place:getParent() then return false end
    self.character:faceThisObject(self.place:getParent())
    return self.character:shouldBeTurning()
end

function Take:startActionAnim()
    ISInventoryTransferAction.startActionAnim(self)
    self.selectedContainer = nil
end

function Take:new(character, item, from, to)
    local o = ISInventoryTransferAction.new(self, character, item, from, to)
    local mine, his = from:isInCharacterInventory(character), to:isInCharacterInventory(character)
    -- What there is to turn to: nothing when it goes from the pocket into the bag
    if not (mine and his) then o.place = mine and to or from end
    return o
end

-- A weapon into the hands, a bag onto the back, a belt round the waist: ISEquipWeaponAction and ISWearClothing without
-- the player's windows
local Don = action("KinWastesDon")

function Don:start()
    if self.from then
        self.character:setVariable("AttachItemSpeed", self.animSpeed)
        self.character:setVariable("AttachAnim", self.from.animset)
        self:setActionAnim("DetachItem")
        if self.item:getEquipSound() then self.sound = self.character:playSound(self.item:getEquipSound()) end
    elseif self.place then
        self:setActionAnim("WearClothing")
        self:setAnimVariable("WearClothingLocation", WearClothingAnimations and WearClothingAnimations[self.place] or "")
        self.sound = self.character:playSound("RummageInInventory")
    else
        self:setActionAnim("EquipItem")
    end
    self.character:reportEvent(self.place and "EventWearClothing" or "EventAttachItem")
end

function Don:animEvent(event)
    if event ~= "detachConnect" or not self.from then return end
    self.character:removeAttachedItem(self.item)
    self:setOverrideHandModels(self.item, self.item:isTwoHandWeapon() and self.item or nil)
end

function Don:stop()
    -- Half drawn and left off: it hangs where it hung
    if self.from and not self.character:isAttachedItem(self.item) then
        self.character:setAttachedItem(self.item:getAttachedToModel(), self.item)
    end
    self:quiet()
    ISBaseTimedAction.stop(self)
end

function Don:perform()
    local body, item = self.character, self.item
    if self.place then
        local before, list = {}, body:getWornItems()
        for i = 0, list:size() - 1 do table.insert(before, list:getItemByIndex(i)) end
        body:setWornItem(self.place, item)
        -- What does not go with it has come off (IsoGameCharacter.setWornItem). Nobody carries his old shoes about
        for _, old in ipairs(before) do
            if old ~= item and instanceof(old, "Clothing") and not body:isEquippedClothing(old) then K.Dress.leave(body, old, item) end
        end
        K.Dress.changed(body)
    else
        if self.from or body:isAttachedItem(item) then G.takeOff(body, item) end
        body:setPrimaryHandItem(nil)
        body:setSecondaryHandItem(nil)
        body:setPrimaryHandItem(item)
        if item:isTwoHandWeapon() then body:setSecondaryHandItem(item) end
    end
    if self.place then self:quiet() end
    if item:getEquipSound() and not self.from then body:playSound(item:getEquipSound()) end
    ISBaseTimedAction.perform(self)
end

function Don:new(body, item, place)
    local from = not place and body:isAttachedItem(item) and slotOf(item) or nil
    local o = newAction(self, body, item, from and G.DRAW_TIME or G.HANDS_TIME)
    o.place, o.from = place, from
    if not place then o.stopOnWalk, o.stopOnAim, o.ignoreHandsWounds = false, false, true end
    if from then o.animSpeed = G.DRAW_TIME / o:adjustMaxTime(G.DRAW_TIME) end
    return o
end

G.Don = Don

-- ISUnequipAction for clothes
local Doff = action("KinWastesDoff")

function Doff:start()
    self:setActionAnim("WearClothing")
    self:setAnimVariable("WearClothingLocation", WearClothingAnimations and WearClothingAnimations[self.item:getBodyLocation()] or "")
    self.sound = self.character:playSound("RummageInInventory")
    self.character:reportEvent("EventWearClothing")
end

function Doff:perform()
    self:quiet()
    self.character:removeWornItem(self.item)
    K.Dress.leave(self.character, self.item)
    K.Dress.changed(self.character)
    ISBaseTimedAction.perform(self)
end

-- ISAttachItemHotbar without a hotbar
local Attach = action("KinWastesAttach")

function Attach:start()
    self.character:setVariable("AttachItemSpeed", self.animSpeed)
    self.character:setVariable("AttachAnim", self.def.animset)
    self:setActionAnim("AttachItem")
    self:setOverrideHandModels(self.item, nil)
    self.character:reportEvent("EventAttachItem")
end

function Attach:animEvent(event)
    if event ~= "attachConnect" then return end
    if self.item:getAttachSound() then self.character:playSound(self.item:getAttachSound()) end
    self:setOverrideHandModels(nil, nil)
    self:forceComplete()
end

function Attach:perform()
    self.character:setAttachedItem(self.spot, self.item)
    self.item:setAttachedSlot(self.index)
    self.item:setAttachedSlotType(self.def.type)
    self.item:setAttachedToModel(self.spot)
    ISBaseTimedAction.perform(self)
end

function Attach:new(body, item, def, spot, index)
    local o = newAction(self, body, item, G.ATTACH_LONGEST)
    o.def, o.spot, o.index = def, spot, index
    o.stopOnWalk, o.ignoreHandsWounds = false, true
    o.animSpeed = G.ATTACH_TIME / o:adjustMaxTime(G.ATTACH_TIME)
    return o
end

-- The recipe MakeSheetSlingBag
local Sling = action("KinWastesSling")

function Sling:start()
    self:setActionAnim("Making")
    self:setOverrideHandModels(nil, nil)
    self.sound = self.character:playSound("CraftSheetSlingBag")
end

function Sling:perform()
    self:quiet()
    local inventory = self.character:getInventory()
    inventory:Remove(self.item)
    inventory:AddItem(G.SLINGS[self.item:getFullType()])
    ISBaseTimedAction.perform(self)
end

----- what comes next -----

-- Down with it, out of the pocket or straight out of the bag: ISDropWorldItemAction asks the game where the player points
local Drop = action("KinWastesDrop")

function Drop:isValid() return self.item:getContainer() == self.from end

function Drop:start()
    self:setActionAnim("Loot")
    self:setAnimVariable("LootPosition", "Low")
    self:setOverrideHandModels(nil, nil)
    self.sound = self.character:playSound(self.item:getPlaceOneSound() or "PutItemInBag")
end

function Drop:perform()
    self:quiet()
    self.from:Remove(self.item)
    self.character:getCurrentSquare():AddWorldInventoryItem(self.item, 0.2 + ZombRand(7) / 10, 0.2 + ZombRand(7) / 10, 0)
    ISBaseTimedAction.perform(self)
end

local function drop(body, item, told)
    local o = newAction(Drop, body, item, 15 * math.max(1, math.min(3, item:getActualWeight())))
    o.from = item:getContainer()
    return { item = item, action = o, done = function() return item:getContainer() ~= o.from end, told = told }
end

-- What nobody carries about when it is too heavy
local JUNK = { ["of no use to me"] = true, rotten = true, burnt = true, ["nothing for me to wear"] = true, ["not for the back"] = true,
    ["broken, or not to hit with"] = true, ["cannot be eaten like this"] = true }

-- The heaviest of that in the bag
local function junk(npc, s, now)
    local worst, most
    each(s.bag:getInventory():getItems(), function(item)
        local weight = item:getUnequippedWeight()
        if most and weight <= most or G.clumsy(npc, item, now) then return end
        local kind, _, why = K.Loot.judge(npc.body, item, s)
        if not kind and JUNK[why] then worst, most = item, weight end
    end)
    return worst
end

-- Two bags: the better one onto the back, everything over into it, the other one stays here
local function change(npc, s, other, now)
    local body = npc.body
    if G.bagWorth(other) >= G.bagWorth(s.bag) * K.Loot.BIGGER then
        return { item = other, action = Don:new(body, other, other:canBeEquipped()), done = function() return G.bag(body) == other end,
            told = "put on " .. other:getFullType() .. " instead of " .. s.bag:getFullType() }
    end
    local from, to, thing = other:getInventory(), s.bag:getInventory(), nil
    each(from:getItems(), function(item)
        if not thing and to:hasRoomFor(body, item) and not G.clumsy(npc, item, now) then thing = item end
    end)
    if thing then
        return { item = thing, action = G.Take:new(body, thing, from, to), done = function() return to:contains(thing) end,
            told = "over into the other bag: " .. thing:getFullType() }
    end
    local useless = from:getItems():size() > 0 and junk(npc, s, now)
    if useless then return drop(body, useless, "that makes room, out of the bag: " .. useless:getFullType()) end
    return drop(body, other, "left my old bag here: " .. other:getFullType())
end

-- True for something it failed with lately
local function clumsy(npc, item, now)
    local c = npc.clumsy and npc.clumsy[item]
    return c ~= nil and c.n >= G.TRIES and now < c.till
end
G.clumsy = clumsy

-- { item, action, why, done = is it so now?, told = the line for the journal }
local function choose(npc, now)
    local body = npc.body
    local pockets, hand = body:getInventory(), body:getPrimaryHandItem()
    local s, loose, best = K.Loot.stock(body), {}, nil
    each(pockets:getItems(), function(item)
        if item ~= hand and not body:isEquippedClothing(item) and not clumsy(npc, item, now) then table.insert(loose, item) end
    end)
    local function find(test)
        for _, item in ipairs(loose) do if test(item) then return item end end
        return nil
    end
    local function holds(item) return function() return body:getPrimaryHandItem() == item end end
    local function wears(item) return function() return body:isEquippedClothing(item) end end

    best = s.weapon and s.weapon ~= hand and find(function(item) return item == s.weapon end)
    if best then
        return { item = best, action = Don:new(body, best), done = holds(best), told = "took in hand " .. best:getFullType() }
    end
    if not s.bag then
        local bag = find(function(item)
            return instanceof(item, "InventoryContainer") and item:canBeEquipped() == ItemBodyLocation.BACK
        end)
        if bag then
            return { item = bag, action = Don:new(body, bag, bag:canBeEquipped()), done = function() return G.bag(body) == bag end,
                told = "put on " .. bag:getFullType() }
        end
        -- Without a single bandage the sheet is worth more torn up
        local sheet = s.bandage > 0 and find(function(item) return G.SLINGS[item:getFullType()] ~= nil end)
        if sheet then
            return { item = sheet, action = newAction(Sling, body, sheet, K.Mend.craftTime(body, "MakeSheetSlingBag")),
                done = function() return not pockets:contains(sheet) end,
                told = "made myself a bag of " .. sheet:getFullType() }
        end
    end
    local other = s.bag and find(function(item)
        return item ~= s.bag and instanceof(item, "InventoryContainer") and item:canBeEquipped() == ItemBodyLocation.BACK
    end)
    if other then return change(npc, s, other, now) end
    local belt = find(function(item) return G.isBelt(body, item) end)
    if belt then
        return { item = belt, action = Don:new(body, belt, belt:getBodyLocation()), done = wears(belt),
            told = "put on " .. belt:getFullType() .. ", now I can hang things on it" }
    end
    local shoes = find(function(item) return G.betterShoes(body, item) end)
    if shoes then
        return { item = shoes, action = Don:new(body, shoes, shoes:getBodyLocation()), done = wears(shoes),
            told = "put on " .. shoes:getFullType() .. (K.Mend.soleless(body) and ", the old ones were done for" or ", to run in") }
    end
    local what, piece, told = K.Dress.next(npc, loose, now)
    if what == "on" then
        return { item = piece, action = Don:new(body, piece, piece:getBodyLocation()), done = wears(piece), told = told }
    elseif what == "off" then
        return { item = piece, action = newAction(Doff, body, piece, G.HANDS_TIME), done = function() return not body:isEquippedClothing(piece) end, told = told }
    elseif what == "fetch" then
        return { item = piece, action = Take:new(body, piece, s.bag:getInventory(), pockets), done = function() return pockets:contains(piece) end, told = told }
    end
    if s.bandage < K.Loot.WANT.bandage then
        local cloth = find(K.Mend.tearable)
        if cloth then
            return { item = cloth, action = K.Mend.Rip:new(body, cloth), done = function() return not pockets:contains(cloth) end,
                told = "tore up " .. cloth:getFullType() }
        end
    end
    for _, item in ipairs(loose) do
        if instanceof(item, "HandWeapon") and K.Loot.weaponValue(item) and not (s.home and K.Home.part(item) == "boards") and not K.Kitchen.isVessel(item) then
            local def, spot, index = G.placeFor(body, item)
            if body:isAttachedItem(item) and spot ~= item:getAttachedToModel() then G.takeOff(body, item) end
            if def and not body:isAttachedItem(item) then
                return { item = item, action = Attach:new(body, item, def, spot, index),
                    done = function() return body:isAttachedItem(item) end,
                    told = "hung " .. item:getFullType() .. " on: " .. def.name }
            end
        end
    end
    if s.bag and body:getInventoryWeight() > body:getMaxWeight() then
        local useless = junk(npc, s, now)
        if useless then return drop(body, useless, "too heavy, and of no use to me: " .. useless:getFullType() .. " stays here") end
    end
    if s.bag then
        local inside = s.bag:getInventory()
        local thing = find(function(item)
            -- Boards, too; nails stay in the pocket, one by one that would take for ever
            local part = s.home and K.Home.part(item)
            -- What Mend has just taken out for a wound stays out (seen in game, 0.0.41: out of the bag, into it, out again)
            if npc.fetched and npc.fetched.item == item and now < npc.fetched.till then return false end
            return (not instanceof(item, "HandWeapon") or part == "boards" or K.Kitchen.isVessel(item)) and part ~= "nails" and not instanceof(item, "InventoryContainer") and not body:isAttachedItem(item)
                and not (item:isCanBandage() and item:getBandagePower() > 0) and inside:hasRoomFor(body, item)
        end)
        if thing then
            return { item = thing, action = Take:new(body, thing, pockets, inside), done = function() return inside:contains(thing) end,
                told = "into the bag: " .. thing:getFullType() }
        end
    end
    return nil
end

-- One step of putting things in order; the hands must be free. True while that goes on; false: all is in order.
function G.step(npc, now, act)
    local g = npc.gear
    if g then
        if npc.action == g.action and act.busy(npc) then return true end
        npc.gear, npc.action = nil, nil
        if g.done() then
            K.log(g.told, npc)
        else
            npc.clumsy = npc.clumsy or {}
            local c = npc.clumsy[g.item]
            if not c or now >= c.till then c = { n = 0 } end
            c.n, c.till = c.n + 1, now + G.PAUSE_MS
            npc.clumsy[g.item] = c
            if c.n == G.TRIES then
                K.log(string.format("PROBLEM %d times in vain: %s", c.n, g.told), npc)
            end
        end
    end
    g = choose(npc, now)
    if not g then return false end
    act.start(npc, g.action)
    npc.gear = g
    return true
end

-- With nothing else to do
function G.think(npc, now, act)
    if not npc.gear and npc.gearAt and now < npc.gearAt then return false end
    act.setAim(npc, false, now)
    if act.settling(npc, now) then
        act.halt(npc)
        return true
    end
    if G.step(npc, now, act) then
        act.setState(npc, "sorting my things", "nothing more urgent")
        return true
    end
    npc.gearAt = now + G.LOOK_MS
    return false
end

-- In a fight: the weapon broke, and there is another one. True while drawing it.
function G.arm(npc, now, act)
    local body = npc.body
    if npc.arming and npc.action == npc.arming and act.busy(npc) then return true end
    if npc.arming then
        npc.arming, npc.action = nil, nil
        K.note(npc, "in my hands now: " .. (body:getPrimaryHandItem() and body:getPrimaryHandItem():getFullType() or "nothing"))
    end
    local hand = body:getPrimaryHandItem()
    if hand and instanceof(hand, "HandWeapon") and not hand:isBroken() then return false end
    if npc.armAt and now < npc.armAt then return false end
    npc.armAt = now + G.LOOK_MS
    local s = K.Loot.stock(body)
    if not s.weapon or not body:getInventory():contains(s.weapon) then return false end
    K.log("my weapon is gone, drawing " .. s.weapon:getFullType()
        .. (body:isAttachedItem(s.weapon) and " from: " .. tostring(s.weapon:getAttachedSlotType()) or " from the pocket"), npc)
    act.setAim(npc, false, now)
    act.start(npc, Don:new(body, s.weapon))
    npc.arming = npc.action
    return true
end

-- For the debug window: what hangs where
function G.describe(body)
    local out = {}
    each(body:getInventory():getItems(), function(item)
        if body:isAttachedItem(item) then table.insert(out, item:getType()) end
    end)
    return #out > 0 and "at hand " .. table.concat(out, ", ") or "nothing at hand"
end
