package kinwastes;

import me.zed_0xff.zombie_buddy.Patch;
import zombie.CombatManager;
import zombie.characters.IsoLivingCharacter;
import zombie.inventory.types.HandWeapon;
import zombie.iso.IsoMovingObject;

/**
 * Where a blow meets somebody on the ground: for a player the game looks what is in front of the foot or the weapon, for
 * an NPC it tosses a coin. Only the answer is replaced; the damage is up to the game.
 */
@Patch(className = "zombie.CombatManager", methodName = "calculateHitData")
public final class FloorHitHook {
    private FloorHitHook() {}

    @Patch.OnExit
    public static void exit(@Patch.Argument(0) IsoLivingCharacter owner, @Patch.Argument(1) HandWeapon weapon,
            @Patch.Argument(2) IsoMovingObject target, @Patch.Return(readOnly = false) CombatManager.HitData data) {
        data = Bridge.floorHit(owner, weapon, target, data);
    }
}
