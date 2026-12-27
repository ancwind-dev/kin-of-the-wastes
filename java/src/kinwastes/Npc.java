package kinwastes;

import java.util.ArrayDeque;
import java.util.ArrayList;
import java.util.IdentityHashMap;
import java.util.List;
import java.util.Map;
import zombie.characters.IsoGameCharacter;
import zombie.characters.IsoPlayer;
import zombie.characters.IsoZombie;

/** What the bridge remembers about one body. */
final class Npc {
    private static final int MAX_NOTES = 300;

    boolean aim;
    boolean run;
    boolean wantAttack;
    /** Stepping with the weapon up, in this direction of the world (radians, 0 is east). */
    boolean stepping;
    double stepAngle;
    String attackResult = "none";
    long attacks;
    long landed;
    long attackSince;
    long updates;
    long draws;

    boolean inUpdate;
    long updateStart;
    IsoPlayer savedInstance;
    IsoGameCharacter savedCamera;

    /** Zombies whose target is this body; found by Senses.notice, kept interested by Senses.feed. */
    final List<IsoZombie> chasers = new ArrayList<>();
    boolean forgottenTold;
    /** The last thing noted about each zombie, so that only changes are written down. */
    final Map<IsoZombie, String> known = new IdentityHashMap<>();

    /** Lines for the journal, fetched by Lua. */
    final ArrayDeque<String> notes = new ArrayDeque<>();

    void note(String line) {
        if (notes.size() >= MAX_NOTES) notes.removeFirst();
        notes.addLast(line);
    }
}
