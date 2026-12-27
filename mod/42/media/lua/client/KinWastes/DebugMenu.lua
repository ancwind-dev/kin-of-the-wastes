-- Right click on the ground, in debug mode (-debug): the way to the debug window, and what needs a place.

require "KinWastes/DebugWindow"

local K = KinWastes

Events.OnFillWorldObjectContextMenu.Add(function(playerNum, context, worldobjects, test)
    if test or playerNum ~= 0 or not getDebug() then return end
    local object = worldobjects[1]
    local square = object and object:getSquare()
    if not square then return end
    local problem = K.problem()
    if problem then
        context:addOption(getText("IGUI_KinWastes_Menu") .. ": " .. getText(problem)).notAvailable = true
        return
    end
    local menu = ISContextMenu:getNew(context)
    context:addSubMenu(context:addOption(getText("IGUI_KinWastes_Menu")), menu)
    menu:addOption(getText("IGUI_KinWastes_Panel"), nil, K.togglePanel)
    menu:addOption(getText("IGUI_KinWastes_SpawnHere"), square, K.spawnNpc)
    menu:addOption(getText("IGUI_KinWastes_SpawnZombieHere"), square, K.spawnZombie)
    local chosen = K.panel and K.panel.chosen or K.npcs[1]
    if chosen and not chosen.dead then
        menu:addOption(getText("IGUI_KinWastes_GoHere", chosen.name), chosen, K.Npc.go, square)
    end
end)
