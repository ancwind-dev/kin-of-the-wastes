package kinwastes;

import java.util.ArrayDeque;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.IdentityHashMap;
import java.util.List;
import java.util.Map;
import zombie.characters.IsoGameCharacter;
import zombie.characters.IsoPlayer;
import zombie.characters.IsoZombie;
import zombie.iso.IsoDirections;
import zombie.iso.IsoGridSquare;

/** What the bridge remembers about one body. */
final class Npc {
    private static final int MAX_NOTES = 300;

    boolean aim;
    boolean run;
    /** Sprint while running, as far as the game lets a player: Bridge.controls. */
    boolean sprint;
    /** It ran in the last update: it turns in its stride. */
    boolean ran;
    /** How fast it moved in the last update, as IsoPlayer.currentSpeed counts it: 0, 0.5 a walk, 1 a run, 1.5 a sprint. */
    float moved;
    float savedSpeed;
    boolean savedRunning;
    boolean savedSprinting;
    /** Why it does not run or sprint although it should, "" when it does: said once. */
    String gait = "";
    /** The blow Lua has asked for, one of Fight.WEAPON, SHOVE and STOMP, or null. */
    String wantAttack;
    /** The player's option "attack prone zombies by itself" was off and is switched on for this update. */
    boolean proneOff;
    /** Stepping with the weapon up, in this direction of the world (radians, 0 is east). */
    boolean stepping;
    double stepAngle;
    /** The way out chosen last begins with this fence (Fences.LOW, TALL or 0), seen from this square. */
    int fence;
    IsoGridSquare fenceFrom;
    IsoDirections fenceDir;
    boolean climbed;
    /** The way out taken now is one that zombies may cut off: said once per flight. */
    boolean narrow;
    /** Where the flight leads: kept while it is as good as any other, or the body would run to and fro. */
    IsoGridSquare refuge;
    /** The narrow place found last (Escape.doorway), on this floor; and when it was last said why there is none. */
    Escape.Door door;
    int doorZ;
    long doorTold;
    /** When a map of a place without a way out was last written down. */
    long mapAt;
    final Map<String, Integer> badFences = new HashMap<>();
    String attackResult = "none";
    long attacks;
    long landed;
    /** Swings that met a zombie, hurt or not. */
    long touched;
    long attackSince;
    /** What the last blow at one on the ground met. */
    String part = "";
    long updates;
    long draws;

    boolean inUpdate;
    long updateStart;
    IsoPlayer savedInstance;
    IsoGameCharacter savedCamera;

    /** Zombies whose target is this body; found by Senses.notice. */
    final List<IsoZombie> chasers = new ArrayList<>();
    /** Zombies between which and the body nothing blocks the sight; looked up again at this time. */
    final List<IsoZombie> inView = new ArrayList<>();
    long nextView;
    /** The one on the ground that is waited for, and since when. */
    IsoZombie fallen;
    long fallenAt;
    /** What was noted about each zombie, so that only changes are written down. */
    final Map<IsoZombie, Changes> known = new IdentityHashMap<>();

    /** On the run: how far each came in how many seconds (x, y, tiles, seconds), the body itself too. */
    final Map<IsoGameCharacter, double[]> meters = new IdentityHashMap<>();

    /** Lines for the journal, fetched by Lua. */
    final ArrayDeque<String> notes = new ArrayDeque<>();

    void note(String line) {
        if (notes.size() >= MAX_NOTES) notes.removeFirst();
        notes.addLast(line);
    }
}
