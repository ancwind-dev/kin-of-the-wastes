package kinwastes;

import me.zed_0xff.zombie_buddy.Patch;
import zombie.AttackType;
import zombie.ai.states.SwipeStatePlayer;
import zombie.characters.IsoGameCharacter;

/** The weapon meets its target: the game checks this for real players only. */
@Patch(className = "zombie.ai.states.SwipeStatePlayer", methodName = "OnAnimEvent_AttackCollisionCheck")
public final class SwingHook {
    private SwingHook() {}

    @Patch.OnEnter(skipOn = true)
    public static boolean enter(@Patch.This SwipeStatePlayer self, @Patch.Argument(0) IsoGameCharacter owner,
                                @Patch.Argument(1) AttackType type) {
        return Bridge.swingHits(self, owner, type);
    }
}
