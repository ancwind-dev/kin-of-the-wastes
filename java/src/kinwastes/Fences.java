package kinwastes;

import java.util.Locale;
import zombie.SandboxOptions;
import zombie.characters.IsoPlayer;
import zombie.characters.skills.PerkFactory;
import zombie.core.random.Rand;
import zombie.iso.IsoDirections;
import zombie.iso.IsoGridSquare;
import zombie.iso.SpriteDetails.IsoFlagType;
import zombie.iso.objects.IsoWindow;

/**
 * Getting over fences while running away. (On an ordinary walk the game's own pathfinding climbs them.) The low ones
 * are vaulted, the tall ones climbed, with the game's own states and animations.
 */
final class Fences {
    static final int LOW = 1;
    static final int TALL = 2;
    /** Not a fence, but a way out as well: opened or smashed by Lua (KinWastes/Windows). */
    static final int WINDOW = 3;
    /** So often one fence may stop the body before it looks for another way. */
    private static final int TRIES = 2;

    private Fences() {}

    /** Is there a fence between two neighbours that a body can get over? 0, LOW or TALL. */
    static int between(Npc n, IsoGridSquare a, IsoGridSquare b, IsoDirections dir) {
        Integer failed = n.badFences.get(key(a, dir));
        if (failed != null && failed >= TRIES) return 0;
        // A fence stands on the north or the west edge of its square
        IsoGridSquare owner = dir == IsoDirections.N || dir == IsoDirections.W ? a : b;
        boolean north = dir == IsoDirections.N || dir == IsoDirections.S;
        if (a.isWindowTo(b)) {
            IsoWindow w = a.getWindowTo(b);
            return w == null || w.isBarricaded() || w.isInvincible() ? 0 : WINDOW;
        }
        if (a.isDoorTo(b)) return 0;
        if (owner.has(north ? IsoFlagType.HoppableN : IsoFlagType.HoppableW)) {
            return a.isPlayerAbleToHopWallTo(dir, b) ? LOW : 0;
        }
        if (!owner.has(north ? IsoFlagType.TallHoppableN : IsoFlagType.TallHoppableW)) return 0;
        // The same conditions as IsoPlayer.canClimbOverWall, which knows only the square the body is on
        return owner.has(IsoFlagType.CantClimb) || a.haveRoof || b.haveRoof || a.getBuilding() != null
            || b.getBuilding() != null ? 0 : TALL;
    }

    static String kind(int fence) {
        return fence == LOW ? "low" : fence == TALL ? "tall" : fence == WINDOW ? "window" : "";
    }

    /** The plan of Senses.retreat begins with a fence: turn to it, then climb. "turning", "climbing" or "refused". */
    static String climb(Npc n, IsoPlayer body) {
        if (n.fence == 0 || body.getCurrentSquare() != n.fenceFrom) return "refused";
        if (n.fence == WINDOW) {
            n.climbed = true;
            return "window";
        }
        body.faceDirection(n.fenceDir);
        if (body.shouldBeTurning()) return "turning";
        n.climbed = true;
        if (n.fence == LOW) {
            body.climbOverFence(n.fenceDir);
            return "climbing";
        }
        rollForWall(body);
        if (body.climbOverWall(n.fenceDir)) return "climbing";
        settle(n, body);
        return "refused";
    }

    private static final double HELD_TILES = 1.2;

    /** After a climb: is the body on the other side? A fence that stops it again and again is given up. */
    static void settle(Npc n, IsoPlayer body) {
        if (!n.climbed) return;
        n.climbed = false;
        if (body.getCurrentSquare() != n.fenceFrom) {
            n.note(n.fence == WINDOW ? "out of the window" : "over the " + kind(n.fence) + " fence");
            return;
        }
        // Torn off it: that is no fault of the fence (seen in game, 0.0.27)
        if (Senses.standing(body, HELD_TILES) > 0) {
            n.note("did not get over the " + kind(n.fence) + " fence, one of them held me");
            return;
        }
        int failed = n.badFences.merge(key(n.fenceFrom, n.fenceDir), 1, Integer::sum);
        n.note(String.format(Locale.ROOT, "%sdid not get over the fence (%s) at %d,%d to the %s, %d time(s)",
            n.fence == LOW ? "PROBLEM " : "", kind(n.fence), n.fenceFrom.getX(), n.fenceFrom.getY(), n.fenceDir, failed));
    }

    /**
     * Whether a tall fence is mastered: ClimbOverWallState.setParams decides that for real players only, everybody else
     * keeps what was set before, and that is a failure. The same chances here; also before the pathfinding climbs one.
     */
    static void rollForWall(IsoPlayer body) {
        if (SandboxOptions.instance.easyClimbing.getValue()) {
            body.setClimbOverWallStruggle(false);
            body.setClimbOverWallSuccess(true);
            return;
        }
        int ease = body.getClimbingFailChanceInt();
        body.setClimbOverWallStruggle(Rand.NextBool(Math.max(1, ease / 2)));
        body.setClimbOverWallSuccess(ease > 0 ? !Rand.NextBool(ease)
            : Rand.Next(100) <= Math.max(1, body.getPerkLevel(PerkFactory.Perks.Strength)));
    }

    private static String key(IsoGridSquare s, IsoDirections dir) {
        return s.getX() + "," + s.getY() + "," + s.getZ() + dir;
    }
}
