package kinwastes;

import me.zed_0xff.zombie_buddy.Patch;
import zombie.characters.IsoGameCharacter;

/** As SwingHook, for the sound of the swing. */
@Patch(className = "zombie.ai.states.SwipeStatePlayer", methodName = "OnAnimEvent_PlaySwingSound")
public final class SwingSoundHook {
    private SwingSoundHook() {}

    @Patch.OnEnter(skipOn = true)
    public static boolean enter(@Patch.Argument(0) IsoGameCharacter owner, @Patch.Argument(1) String soundId) {
        return Bridge.swingSound(owner, soundId);
    }
}
