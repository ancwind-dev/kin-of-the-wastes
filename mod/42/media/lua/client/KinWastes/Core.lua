-- Kin of the Wastes, prototype (stage 0 of docs/PLAN.md): is a player's body fit to be an NPC?
-- KinNative is the Java bridge (java/src/kinwastes); nil when ZombieBuddy did not load our jar.

KinWastes = KinWastes or {}
local K = KinWastes

K.NATIVE_API = 11

-- nil when everything needed is there, otherwise a translation key saying what is missing
function K.problem()
    if isClient() or isServer() then return "IGUI_KinWastes_SinglePlayerOnly" end
    if not KinNative then return "IGUI_KinWastes_NoJava" end
    if KinNative.apiVersion() ~= K.NATIVE_API or not KinNative.isReady() then return "IGUI_KinWastes_BadJava" end
    return nil
end
