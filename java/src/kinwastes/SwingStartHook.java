package kinwastes;

import me.zed_0xff.zombie_buddy.Patch;
import zombie.characters.IsoGameCharacter;

/** A shove and a stomp are heard as they begin: the game plays that for real players only. */
@Patch(className = "zombie.ai.states.SwipeStatePlayer", methodName = "enter")
public final class SwingStartHook {
    private SwingStartHook() {}

    @Patch.OnExit
    public static void exit(@Patch.Argument(0) IsoGameCharacter owner) {
        Bridge.swingBegins(owner);
    }
}
