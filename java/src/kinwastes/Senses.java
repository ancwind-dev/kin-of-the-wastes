package kinwastes;

import java.lang.reflect.Field;
import java.util.ArrayList;
import java.util.Collections;
import java.util.Iterator;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import zombie.AmbientStreamManager;
import zombie.GameTime;
import zombie.SandboxOptions;
import zombie.characters.CharacterStat;
import zombie.characters.IsoGameCharacter;
import zombie.characters.IsoPlayer;
import zombie.characters.IsoZombie;
import zombie.characters.Stats;
import zombie.inventory.types.HandWeapon;
import zombie.iso.Alarm;
import zombie.iso.IsoCell;
import zombie.iso.IsoDirections;
import zombie.iso.IsoGridSquare;
import zombie.iso.IsoMovingObject;
import zombie.iso.IsoObject;
import zombie.iso.IsoWorld;
import zombie.iso.LightingJNI;
import zombie.iso.LosUtil;
import zombie.iso.objects.IsoBrokenGlass;
import zombie.iso.objects.IsoDoor;
import zombie.iso.objects.IsoThumpable;
import zombie.iso.objects.IsoWindow;
import zombie.pathfind.PathFindBehavior2;
import zombie.pathfind.PolygonalMap2;

/**
 * Who sees whom. Zombies notice a player from inside the player's updateLOS, which bodies skip, so it is done here in
 * two parts (42.23.0, IsoZombie):
 *   - notice, a few times a second: IsoZombie.spotted(body, true) gives the zombie its target;
 *   - feed, every update: what a real sighting also does and the forced one leaves out. Without timeSinceSeenFlesh = 0
 *     the zombie drops the target in its next update (notice sets it too: the zombie may be updated before the body); without targetSeenTime it lunges but never starts the bite.
 * And isTargetVisible, which asks whether the *player on screen* sees the target's square, answers for bodies here:
 * the bite is called off as soon as it says no.
 */
final class Senses {
    private static final double SIGHT_TILES = 16;
    /** One that stands so close is heard through a wall. */
    private static final double HEARD_TILES = 7;
    private static final double DOWN_TILES = 2.5;
    private static final int DIRECTIONS = 16;
    /** What getting over or through something costs, in tiles that could be walked in the same time: the body ... */
    private static final double LOW_FENCE = 3;
    private static final double TALL_FENCE = 9;
    private static final double DOOR = 1.5;
    /** Two or three seconds: in 0.0.14 it was thought to take twice as long, and a body died next to a free window. */
    private static final double OPEN_WINDOW = 3;
    private static final double SHUT_WINDOW = 6;
    /** Measured in game (0.0.41): 2 seconds until the pane is out, 1.4 for the climb. An ordinary zombie is slow, a sprinter not. */
    private static final double PANE = 3.5;
    private static final double PANE_QUICK = 8;
    /** One that eats is busy: it does not count from farther than this. */
    private static final double MEAL_TILES = 3;
    /** With no better way: one that leaves the zombies this part of the usual lead. */
    private static final double NARROW = 0.5;
    /** ... and a zombie, which has to beat most things down. */
    private static final double ZOMBIE_OVER = 3;
    private static final double ZOMBIE_THROUGH = 10;
    private static final double KEEP_REFUGE = 1.5;
    /** A room may have no other way out: the square must be this much better. */
    private static final double INDOORS = 5;
    /** The map of a place without a way out: so far around, not more often than this, and only with zombies so near. */
    private static final int MAP_TILES = 9;
    private static final long MAP_MS = 60000;
    /** As far as this a zombie may notice a body, and the line between them is looked up so often. */
    private static final double VIEW_TILES = 20;
    private static final long VIEW_MS = 200;
    /** The book is kept of the zombies this close to the player; one that has somebody this close before its eyes sees them. */
    private static final double BOOK_TILES = 45;
    private static final double EYES_TILES = 4;
    /** Combat.lua sprints with more breath than this. */
    private static final double SPRINT_BREATH = 0.5;
    /** One on the ground gets up within this time, or it never does. */
    private static final long FALLEN_MS = 20000;
    /** A corner this close is as good as reached: run for the stretch behind it, at most so long, without a stop. */
    private static final double CORNER_TILES = 4;
    private static final double STRETCH_TILES = 10;

    /** So far past the threshold one is inside, if it is this close; and why there is no doorway is said so often. */
    private static final double THROUGH = 0.3;
    private static final double INSIDE_TILES = 5;
    private static final long DOOR_TOLD_MS = 10000;

    private static Field alarmX;
    private static Field alarmY;
    private static boolean alarmFailed;

    private Senses() {}

    static int notice(Npc n, IsoPlayer body, double radius) {
        IsoCell cell = IsoWorld.instance.currentCell;
        n.chasers.clear();
        if (!body.getCurrentActionContextStateName().startsWith("climb")) Fences.rollForWall(body);
        if (cell == null || body.getCurrentSquare() == null || body.isDead()) return 0;
        for (IsoZombie z : cell.getZombieList()) {
            double d = distSq(z, body);
            if (d > radius * radius || !isEnemy(z, body)) continue;
            if (z.getTarget() == body) n.chasers.add(z);
            if (z.getTarget() == body || d < 16) remember(n, body, z);
        }
        for (Iterator<Map.Entry<IsoZombie, Changes>> it = n.known.entrySet().iterator(); it.hasNext(); ) {
            Map.Entry<IsoZombie, Changes> e = it.next();
            IsoZombie z = e.getKey();
            if (!z.isDead() && distSq(z, body) <= 400) continue;
            for (String line : e.getValue().rest()) n.note(id(z) + ": " + line);
            it.remove();
        }
        return n.chasers.size();
    }

    /** Every update of the body. */
    static void feed(Npc n, IsoPlayer body) {
        // Every zombie after the body adds one per update; updateLOS starts the count over.
        Stats stats = body.getStats();
        stats.setLastNumberChasingZombies(stats.numChasingZombies);
        stats.numChasingZombies = 0;
        show(n, body);
        float seconds = GameTime.getInstance().getRealworldSecondsSinceLastUpdate();
        if (n.run) measure(n, body, seconds);
        for (IsoZombie z : n.chasers) {
            if (z.isDead()) continue;
            if (n.run) measure(n, z, seconds);
            if (z.getTarget() == body) remember(n, body, z);
        }
    }

    /**
     * The zombies get the same chance to notice a body as the player: what IsoPlayer.updateLOS does for those the player
     * sees or could hear. The game itself decides then, by distance, light, haste, stealth and luck, and it also keeps
     * the memory of those that have noticed. Until 0.0.26 every one that faced the body noticed it, always.
     */
    private static void show(Npc n, IsoPlayer body) {
        IsoCell cell = IsoWorld.instance.currentCell;
        if (cell == null || body.getCurrentSquare() == null || body.isDead() || body.isAsleep()) {
            n.inView.clear();
            return;
        }
        long now = System.currentTimeMillis();
        if (now >= n.nextView) {
            n.nextView = now + VIEW_MS;
            n.inView.clear();
            for (IsoZombie z : cell.getZombieList()) {
                if (distSq(z, body) < VIEW_TILES * VIEW_TILES && isEnemy(z, body) && sees(cell, body, z)) n.inView.add(z);
            }
        }
        if (n.inView.isEmpty()) return;
        double cone = -LightingJNI.calculateVisionCone(body);
        double near = body.getDetectionRange();
        for (IsoZombie z : n.inView) {
            if (z.isDead() || z.getCurrentSquare() == null) continue;
            double dx = z.getX() - body.getX();
            double dy = z.getY() - body.getY();
            double d = Math.hypot(dx, dy);
            if (d < near || dx * body.getForwardDirectionX() + dy * body.getForwardDirectionY() >= cone * d) body.TestZombieSpotPlayer(z);
        }
    }

    // ----- the book of the zombies -----

    private static Ledger ledger = new Ledger();
    private static long tidyAt;

    static void newLedger() {
        ledger = new Ledger();
    }

    /** The clock of the book: while the game stands still nobody hangs in anything (seen in game, 0.0.44: 19 s of a pause). */
    private static long bookNow, bookLast;

    private static long bookTime() {
        long real = System.currentTimeMillis();
        bookNow += Math.max(0, Math.min(1000, real - bookLast));
        bookLast = real;
        return bookNow;
    }

    /** One look at every zombie near the player: lines for the book, or null. */
    static String book(IsoPlayer player) {
        IsoCell cell = IsoWorld.instance.currentCell;
        if (cell == null || player == null) return null;
        long now = bookTime();
        StringBuilder out = new StringBuilder();
        int all = 0;
        int nobody = 0;
        for (IsoZombie z : cell.getZombieList()) {
            if (z.isDead() || z.getCurrentSquare() == null || z.isReanimatedForGrappleOnly() || distSq(z, player) > BOOK_TILES * BOOK_TILES) continue;
            all++;
            IsoMovingObject target = z.getTarget();
            int who = target instanceof IsoPlayer p ? Bridge.isBody(p) ? Ledger.NPC : Ledger.PLAYER : Ledger.NOBODY;
            if (who == Ledger.NOBODY) nobody++;
            String outcome = z.getVariableString("AttackOutcome");
            // The short name can be that of two; and the game keeps one lying as long as others stand on it (ZombieOnGroundState)
            String state = z.getCurrentActionContextStateName();
            if ("onground".equals(state) && z.isBeingSteppedOn()) state = "onground under others";
            for (String line : ledger.see(id(z) + "#" + System.identityHashCode(z), now, state, z.getX(), z.getY(), who,
                    who == Ledger.NOBODY ? 0 : Math.sqrt(distSq(z, target)), who == Ledger.NOBODY && beforeItsEyes(cell, z, player),
                    sprints(z), z.getHealth(), z.isUseless(), outcome == null ? "" : outcome)) {
                out.append(line).append('\n');
            }
        }
        ledger.count(all, nobody);
        if (now >= tidyAt) {
            tidyAt = now + 10000;
            ledger.tidy(now);
        }
        return out.isEmpty() ? null : out.toString();
    }

    static String bookSum() {
        List<String> lines = ledger.sum();
        return lines.isEmpty() ? null : String.join("\n", lines);
    }

    /** Does somebody stand about openly right in front of it? Only for one that is on its feet and has nothing else to do. */
    private static boolean beforeItsEyes(IsoCell cell, IsoZombie z, IsoPlayer player) {
        String state = z.getCurrentActionContextStateName();
        if (!state.equals("idle") && !state.equals("walktoward") || z.isUseless()) return false;
        if (inFront(cell, z, player)) return true;
        for (IsoPlayer body : Bridge.bodies()) if (inFront(cell, z, body)) return true;
        return false;
    }

    private static boolean inFront(IsoCell cell, IsoZombie z, IsoPlayer who) {
        double d = distSq(z, who);
        return d < EYES_TILES * EYES_TILES && d > 0 && !who.isDead() && !who.isGhostMode() && !who.isInvisible() && !who.isSneaking() && !who.isAsleep()
            && who.getVehicle() == null && (int) Math.floor(z.getZ()) == (int) Math.floor(who.getZ())
            && ((who.getX() - z.getX()) * z.getForwardDirectionX() + (who.getY() - z.getY()) * z.getForwardDirectionY()) / Math.sqrt(d) > 0.7
            && sees(cell, z, who);
    }

    static boolean targetVisible(IsoZombie z, IsoPlayer body) {
        IsoCell cell = IsoWorld.instance.currentCell;
        return cell != null && z.getCurrentSquare() != null && body.getCurrentSquare() != null
            && distSq(z, body) < SIGHT_TILES * SIGHT_TILES && sees(cell, z, body);
    }

    /**
     * The zombie to deal with first: the nearest one the body could walk up to and hit; one behind a window is not. One
     * on its feet comes before one lying down, or falling, that is up to DOWN_TILES closer.
     */
    static IsoZombie nearest(IsoPlayer body, double radius) {
        IsoCell cell = IsoWorld.instance.currentCell;
        if (cell == null || body.getCurrentSquare() == null) return null;
        IsoZombie best = null;
        double bestScore = Double.MAX_VALUE;
        for (IsoZombie z : cell.getZombieList()) {
            double d = distSq(z, body);
            if (d > radius * radius || !isEnemy(z, body)) continue;
            double score = Math.sqrt(d) + (lies(z) || falls(z) ? DOWN_TILES : 0);
            if (score >= bestScore || !reachable(cell, body, z)) continue;
            best = z;
            bestScore = score;
        }
        return best;
    }

    /** How many zombies on their feet (or crawling) could get at the body, or are on their way in through a window. */
    static int standing(IsoPlayer body, double radius) {
        IsoCell cell = IsoWorld.instance.currentCell;
        if (cell == null || body.getCurrentSquare() == null) return 0;
        int count = 0;
        for (IsoZombie z : cell.getZombieList()) {
            if (within(z, body, radius) && isEnemy(z, body) && !isDown(z)
                && (reachable(cell, body, z) || entering(z, body))) count++;
        }
        return count;
    }

    /** How many zombies are after the body, those behind a tall fence left out; inSight: only those it could get at. */
    static int hunters(IsoPlayer body, double radius, boolean inSight) {
        IsoCell cell = IsoWorld.instance.currentCell;
        if (cell == null || body.getCurrentSquare() == null) return 0;
        int count = 0;
        for (IsoZombie z : cell.getZombieList()) {
            if (z.getTarget() == body && within(z, body, radius) && isEnemy(z, body) && !isDown(z)
                && (inSight ? reachable(cell, body, z) || entering(z, body) : barrier(cell, body, z) != Fences.TALL)) count++;
        }
        return count;
    }

    /** All on their feet within the radius, whatever they want, but for those behind a tall fence. */
    static int around(IsoPlayer body, double radius) {
        IsoCell cell = IsoWorld.instance.currentCell;
        if (cell == null || body.getCurrentSquare() == null) return 0;
        int count = 0;
        for (IsoZombie z : cell.getZombieList()) {
            if (within(z, body, radius) && isEnemy(z, body) && !isDown(z) && !eats(z, body) && barrier(cell, body, z) != Fences.TALL) count++;
        }
        return count;
    }

    /** Those of them that are seen to sprint, whomever they are after. */
    static int fastAround(IsoPlayer body, double radius) {
        IsoCell cell = IsoWorld.instance.currentCell;
        if (cell == null || body.getCurrentSquare() == null) return 0;
        int count = 0;
        for (IsoZombie z : cell.getZombieList()) {
            if (within(z, body, radius) && sprints(z) && isEnemy(z, body) && !isDown(z) && !eats(z, body)
                && barrier(cell, body, z) != Fences.TALL) count++;
        }
        return count;
    }

    /** At a corpse, and not after the body. */
    private static boolean eats(IsoZombie z, IsoPlayer body) {
        return "eatbody".equals(z.getCurrentActionContextStateName()) && z.getTarget() != body && distSq(z, body) > MEAL_TILES * MEAL_TILES;
    }

    /** The nearest one that beats at a door, a window or a wall, whomever it is after, or null. */
    static IsoZombie thumper(IsoPlayer body, double radius) {
        IsoCell cell = IsoWorld.instance.currentCell;
        if (cell == null || body.getCurrentSquare() == null) return null;
        IsoZombie best = null;
        double least = radius * radius;
        for (IsoZombie z : cell.getZombieList()) {
            double d = distSq(z, body);
            if (d > least || !"thump".equals(z.getCurrentActionContextStateName()) || !isEnemy(z, body)) continue;
            best = z;
            least = d;
        }
        return best;
    }

    /**
     * Does it run? The game lets a sprinter run only when it is after something (shouldSprint) and shows it as any other
     * until then: nobody can know before, unless all of them sprint.
     */
    static boolean sprints(IsoZombie z) {
        String walk = z.getWalkType();
        return walk != null && walk.startsWith("sprint") && !z.isCrawling() && (z.getTarget() != null || sprinterShare() >= 1);
    }

    static double sprinterShare() {
        int speed = SandboxOptions.instance.lore.speed.getValue();
        return speed == IsoZombie.SPEED_SPRINTER ? 1
            : speed == IsoZombie.SPEED_RANDOM ? SandboxOptions.instance.lore.sprinterPercentage.getValue() / 100.0 : 0;
    }

    private static boolean within(IsoZombie z, IsoPlayer body, double radius) {
        double d = distSq(z, body);
        if (d <= radius * radius) return true;
        double far = radius * Escape.haste(1, true);
        return z.getTarget() == body && d <= far * far && sprints(z);
    }

    static int sprinters(IsoPlayer body, double radius) {
        IsoCell cell = IsoWorld.instance.currentCell;
        if (cell == null || body.getCurrentSquare() == null) return 0;
        int count = 0;
        for (IsoZombie z : cell.getZombieList()) {
            if (z.getTarget() == body && within(z, body, radius) && sprints(z) && isEnemy(z, body) && !isDown(z)
                && barrier(cell, body, z) != Fences.TALL) count++;
        }
        return count;
    }

    /** Has it the breath to sprint for a while? Without it a sprinter is a little faster than the body. */
    static boolean sprints(IsoPlayer body) {
        return body.canSprint() && body.getStats().get(CharacterStat.ENDURANCE) > SPRINT_BREATH;
    }

    static double pace(IsoPlayer body) {
        return Escape.pace(body.getVariableFloat("RunSpeed", 1), body.getVariableFloat("WalkInjury", 0));
    }

    private static void measure(Npc n, IsoGameCharacter who, float seconds) {
        double[] m = n.meters.get(who);
        String state = who.getCurrentActionContextStateName();
        boolean moves = state != null && (state.equals("run") || state.equals("sprint") || state.equals("walktoward")
            || state.equals("pathfind") || state.equals("lunge"));
        if (m == null) n.meters.put(who, m = new double[] {who.getX(), who.getY(), 0, 0});
        double step = Math.hypot(who.getX() - m[0], who.getY() - m[1]);
        m[0] = who.getX();
        m[1] = who.getY();
        if (!moves || step > 1 || seconds <= 0) return;
        m[2] += step;
        m[3] += seconds;
    }

    /** After a flight: how fast everybody really was, to check the numbers in Escape against the game. */
    static void tellSpeeds(Npc n, IsoPlayer body) {
        StringBuilder out = new StringBuilder();
        for (Map.Entry<IsoGameCharacter, double[]> e : n.meters.entrySet()) {
            double[] m = e.getValue();
            if (m[3] < 1.5) continue;
            String who = e.getKey() instanceof IsoZombie z ? id(z) + (sprints(z) ? " (a sprinter)" : "") : "I";
            out.append(out.isEmpty() ? "" : ", ").append(String.format(Locale.ROOT, "%s %.1f", who, m[2] / m[3]));
        }
        n.meters.clear();
        if (!out.isEmpty()) n.note("tiles a second on the run: " + out);
    }

    /** Those within the radius of a place that the body can see from where it is. */
    static int crowd(IsoPlayer body, double x, double y, double radius) {
        IsoCell cell = IsoWorld.instance.currentCell;
        if (cell == null || body.getCurrentSquare() == null) return 0;
        int count = 0;
        for (IsoZombie z : cell.getZombieList()) {
            if (Math.hypot(z.getX() - x, z.getY() - y) <= radius && isEnemy(z, body) && !isDown(z)
                && distSq(z, body) <= SIGHT_TILES * SIGHT_TILES && sees(cell, body, z)) count++;
        }
        return count;
    }

    /**
     * Who stands about along the way the game has found. The body knows of those it sees, and of those close enough to be
     * heard through a wall; and they matter where they will see it: with a wall all along between them they do not.
     */
    static ArrayList<IsoZombie> onTheWay(IsoPlayer body, double tiles, double radius) {
        ArrayList<IsoZombie> out = new ArrayList<>();
        IsoCell cell = IsoWorld.instance.currentCell;
        zombie.pathfind.Path way = body.getPath2();
        if (cell == null || body.getCurrentSquare() == null || way == null || way.size() == 0) return out;
        double[][] nodes = new double[way.size()][];
        for (int i = 0; i < nodes.length; i++) nodes[i] = new double[] {way.getNode(i).x, way.getNode(i).y, Math.floor(way.getNode(i).z)};
        List<double[]> steps = Escape.ahead(nodes, body.getX(), body.getY(), Math.floor(body.getZ()), tiles);
        List<Integer> places = new ArrayList<>();
        for (IsoZombie z : cell.getZombieList()) {
            double d = distSq(z, body);
            if (d > SIGHT_TILES * SIGHT_TILES || !isEnemy(z, body) || isDown(z) || d > HEARD_TILES * HEARD_TILES && !sees(cell, body, z)) continue;
            for (int i = 0; i < steps.size(); i++) {
                double[] p = steps.get(i);
                if (Math.hypot(z.getX() - p[0], z.getY() - p[1]) > radius || !clear(LosUtil.lineClear(cell, (int) Math.floor(p[0]), (int) Math.floor(p[1]),
                    (int) p[2], (int) Math.floor(z.getX()), (int) Math.floor(z.getY()), (int) Math.floor(z.getZ()), false))) continue;
                int at = 0;
                while (at < places.size() && places.get(at) <= i) at++;
                places.add(at, i);
                out.add(at, z);
                break;
            }
        }
        return out;
    }

    /** The nearest one on its feet that is after the body, whatever is between them. */
    static IsoZombie hunter(IsoPlayer body, double radius) {
        IsoCell cell = IsoWorld.instance.currentCell;
        if (cell == null || body.getCurrentSquare() == null) return null;
        IsoZombie best = null;
        double least = radius * radius;
        for (IsoZombie z : cell.getZombieList()) {
            double d = distSq(z, body);
            if (z.getTarget() != body || d > least || !isEnemy(z, body) || isDown(z)) continue;
            best = z;
            least = d;
        }
        return best;
    }

    /** The same, but not one behind a tall fence: one it could go and meet. */
    static IsoZombie stalker(IsoPlayer body, double radius) {
        IsoCell cell = IsoWorld.instance.currentCell;
        if (cell == null || body.getCurrentSquare() == null) return null;
        IsoZombie best = null;
        double least = radius * radius;
        for (IsoZombie z : cell.getZombieList()) {
            double d = distSq(z, body);
            if (z.getTarget() != body || d > least || !isEnemy(z, body) || isDown(z) || barrier(cell, body, z) == Fences.TALL) continue;
            best = z;
            least = d;
        }
        return best;
    }

    /** The nearest one after the body that stands at a window which the body can step up to from its side (sill). */
    static IsoZombie besieger(IsoPlayer body, double radius) {
        IsoCell cell = IsoWorld.instance.currentCell;
        if (cell == null || body.getCurrentSquare() == null) return null;
        IsoZombie best = null;
        double least = radius * radius;
        for (IsoZombie z : cell.getZombieList()) {
            double d = distSq(z, body);
            if (z.getTarget() != body || d > least || !isEnemy(z, body) || isDown(z) || sill(body, z) == null) continue;
            best = z;
            least = d;
        }
        return best;
    }

    /**
     * The square on this side of the window that zombie stands at, or null. A player's blow goes through a window, open,
     * broken or whole (it breaks the glass and hits: CombatManager.calculateHitListWeapon, smashWindowBetween), but not
     * through boards or a drawn curtain. The game's sight says "through a window" of an open one, too.
     */
    static IsoGridSquare sill(IsoPlayer body, IsoZombie z) {
        IsoCell cell = IsoWorld.instance.currentCell;
        IsoGridSquare here = body.getCurrentSquare();
        IsoGridSquare out = z == null ? null : z.getCurrentSquare();
        if (cell == null || here == null || out == null) return null;
        IsoGridSquare best = null;
        double least = Double.MAX_VALUE;
        for (int i = 0; i < 4; i++) {
            IsoGridSquare in = cell.getGridSquare(out.getX() + (i == 0 ? 1 : i == 1 ? -1 : 0),
                out.getY() + (i == 2 ? 1 : i == 3 ? -1 : 0), out.getZ());
            IsoWindow w = in == null ? null : out.getWindowTo(in);
            if (w == null || w.isBarricaded() || !standable(in)) continue;
            double d = Math.hypot(in.getX() + 0.5 - body.getX(), in.getY() + 0.5 - body.getY());
            if (d >= least || in != here && !free(cell, body, in.getX() + 0.5, in.getY() + 0.5)) continue;
            if (LosUtil.lineClear(cell, in.getX(), in.getY(), in.getZ(), out.getX(), out.getY(), out.getZ(), false)
                != LosUtil.TestResults.ClearThroughWindow) continue;
            best = in;
            least = d;
        }
        return best;
    }

    /** Only up to the next bend: the rest of the way is seen when it gets there. */
    static IsoBrokenGlass shardsAhead(IsoPlayer body, double tiles) {
        IsoCell cell = IsoWorld.instance.currentCell;
        PathFindBehavior2 way = body.getPathFindBehavior2();
        if (cell == null || way == null || !way.pathNextIsSet) return null;
        double dx = way.pathNextX - body.getX();
        double dy = way.pathNextY - body.getY();
        double far = Math.hypot(dx, dy);
        double most = Math.min(tiles, far);
        IsoGridSquare here = body.getCurrentSquare();
        for (double d = 0; far > 0 && d < most + 0.1; d += 0.1) {
            double part = Math.min(d, most) / far;
            IsoGridSquare square = cell.getGridSquare(body.getX() + dx * part, body.getY() + dy * part, body.getZ());
            if (square != null && square != here && square.getBrokenGlass() != null) return square.getBrokenGlass();
        }
        return null;
    }

    /** How many zombies are after the body and held up by a tall fence. */
    static int barred(IsoPlayer body, double radius) {
        IsoCell cell = IsoWorld.instance.currentCell;
        if (cell == null || body.getCurrentSquare() == null) return 0;
        int count = 0;
        for (IsoZombie z : cell.getZombieList()) {
            if (z.getTarget() == body && distSq(z, body) <= radius * radius && isEnemy(z, body) && !isDown(z)
                && barrier(cell, body, z) == Fences.TALL) count++;
        }
        return count;
    }

    /** Is there a tall fence within so many tiles on the straight line to that place? */
    static boolean fenceTo(IsoPlayer body, double x, double y, double tiles) {
        IsoCell cell = IsoWorld.instance.currentCell;
        double d = Math.hypot(x - body.getX(), y - body.getY());
        if (cell == null || d < 0.01) return false;
        double part = Math.min(1, tiles / d);
        return barrier(cell, body, body.getX() + (x - body.getX()) * part, body.getY() + (y - body.getY()) * part) == Fences.TALL;
    }

    /** How many zombies on their feet are with this one, itself included: those it can see within the radius. */
    static int company(IsoPlayer body, IsoZombie zombie, double radius) {
        IsoCell cell = IsoWorld.instance.currentCell;
        if (cell == null || zombie == null || zombie.getCurrentSquare() == null) return 0;
        int count = 0;
        for (IsoZombie z : cell.getZombieList()) {
            if (z == zombie || distSq(z, zombie) <= radius * radius && isEnemy(z, body) && !isDown(z) && sees(cell, zombie, z)) count++;
        }
        return count;
    }

    private static boolean climbing(IsoZombie z) {
        String state = z.getCurrentActionContextStateName();
        return state != null && state.startsWith("climb");
    }

    /** Climbing in to get the body: a window between them does not hold it any more. */
    private static boolean entering(IsoZombie z, IsoPlayer body) {
        return z.getTarget() == body && climbing(z);
    }

    /** The squares around the body as Escape sees them. */
    private record Ground(IsoCell cell, Npc n, IsoPlayer body, double leash, double goalX, double goalY, int z, boolean quick) implements Escape.Ground {
        IsoGridSquare at(int x, int y) {
            return cell.getGridSquare(x, y, z);
        }

        @Override
        public double mine(int x, int y, int dx, int dy) {
            IsoPlayer player = IsoPlayer.players[0];
            if (player != null && Math.hypot(x + dx + 0.5 - player.getX(), y + dy + 0.5 - player.getY()) > leash) return Escape.NO;
            IsoGridSquare s = at(x, y);
            if (step(cell, s, dx, dy) != null) return dx != 0 && dy != 0 ? 1.41 : 1;
            if (dx != 0 && dy != 0) return Escape.NO;
            IsoGridSquare next = at(x + dx, y + dy);
            if (!standable(next)) return Escape.NO;
            if (opens(s, next, body)) return 1 + DOOR;
            int fence = Fences.between(n, s, next, direction(dx, dy));
            if (fence == Fences.WINDOW) {
                IsoWindow w = s.getWindowTo(next);
                return 1 + (w.IsOpen() || w.isSmashed() ? OPEN_WINDOW : SHUT_WINDOW);
            }
            return fence == 0 ? Escape.NO : 1 + (fence == Fences.LOW ? LOW_FENCE : TALL_FENCE);
        }

        @Override
        public double stands(int x, int y, int dx, int dy) {
            if (dx != 0 && dy != 0) return 0;
            IsoGridSquare s = at(x, y);
            IsoGridSquare next = at(x + dx, y + dy);
            IsoWindow w = s == null || next == null || step(cell, s, dx, dy) != null ? null : s.getWindowTo(next);
            return w == null || w.IsOpen() || w.isSmashed() ? 0 : quick ? PANE_QUICK : PANE;
        }

        @Override
        public double theirs(int x, int y, int dx, int dy) {
            IsoGridSquare s = at(x, y);
            if (step(cell, s, dx, dy) != null) return dx != 0 && dy != 0 ? 1.41 : 1;
            if (dx != 0 && dy != 0) return Escape.NO;
            IsoGridSquare next = at(x + dx, y + dy);
            if (s == null || !standable(next)) return Escape.NO;
            if (s.getDoorTo(next) != null) return 1 + ZOMBIE_THROUGH;
            if (s.isWindowTo(next)) {
                IsoWindow w = s.getWindowTo(next);
                return 1 + (w == null || !w.isBarricaded() && (w.IsOpen() || w.isSmashed()) ? ZOMBIE_OVER : ZOMBIE_THROUGH);
            }
            if (s.isHoppableTo(next)) return 1 + ZOMBIE_OVER;
            return Escape.NO;
        }

        @Override
        public double worth(int x, int y) {
            IsoGridSquare s = at(x, y);
            double worth = s.getRoom() != null && body.getCurrentSquare().getRoom() == null ? -INDOORS : 0;
            if (goalX >= 0) worth -= 0.15 * Math.hypot(x - goalX, y - goalY);
            if (n.refuge != null && s.DistToProper(n.refuge) < 3) worth += KEEP_REFUGE;
            return worth;
        }
    }

    private static IsoDirections direction(int dx, int dy) {
        return dx > 0 ? IsoDirections.E : dx < 0 ? IsoDirections.W : dy > 0 ? IsoDirections.S : IsoDirections.N;
    }

    /** A shut door between them that the body can open; walking there opens it (PathFindBehavior2). */
    private static boolean opens(IsoGridSquare a, IsoGridSquare b, IsoPlayer body) {
        IsoObject door = a.getDoorTo(b);
        return door instanceof IsoDoor d ? d.couldBeOpen(body)
            : door instanceof IsoThumpable t && t.isDoor() && t.couldBeOpen(body);
    }

    /**
     * Where to run (Escape.find): round corners, through doors, over fences and out of windows; or, when that is not in a straight
     * line, the last square on the way there that is, or the one behind the next door. Null: nowhere. When n.fence is
     * set, the way begins with climbing that fence (Fences.climb). Of two ways equally good the one that brings it
     * closer to its goal is taken (goalX, goalY; goalX below 0: no goal).
     */
    static IsoGridSquare retreat(Npc n, IsoPlayer body, double leash, double goalX, double goalY) {
        Fences.settle(n, body);
        n.fence = 0;
        IsoCell cell = IsoWorld.instance.currentCell;
        IsoGridSquare start = body.getCurrentSquare();
        if (cell == null || start == null) return null;
        List<int[]> enemies = new ArrayList<>();
        List<int[]> slow = new ArrayList<>();
        List<int[]> fast = new ArrayList<>();
        double sight = Escape.RUN_TILES + 10;
        for (IsoZombie z : cell.getZombieList()) {
            if (distSq(z, body) <= sight * sight && isEnemy(z, body) && !isDown(z)) place(sprints(z) ? fast : slow, z);
        }
        enemies.addAll(slow);
        enemies.addAll(fast);
        if (enemies.isEmpty()) return null;
        long began = System.nanoTime();
        Ground ground = new Ground(cell, n, body, leash, goalX, goalY, start.getZ(), !fast.isEmpty());
        double pace = pace(body);
        Map<Long, Double> theirs = Escape.zombies(ground, slow, fast, Escape.haste(pace, sprints(body)), start.getX(), start.getY());
        Escape.Way best = Escape.find(ground, theirs, start.getX(), start.getY(), 1, pace);
        double risk = Escape.risk(n.chasers.size());
        if (best == null && Escape.gap(theirs, start.getX(), start.getY()) < risk) {
            best = Escape.find(ground, theirs, start.getX(), start.getY(), NARROW, pace);
            if (best != null && !n.narrow) {
                n.narrow = true;
                n.note("no good way out, but better a narrow one than none");
            }
        }
        double ms = (System.nanoTime() - began) / 1e6;
        if (ms > 15) n.note(String.format(Locale.ROOT, "looking for a way out took %.0f ms, %d zombies", ms, enemies.size()));
        if (best == null) {
            n.refuge = null;
            if (Escape.gap(theirs, start.getX(), start.getY()) < risk && System.currentTimeMillis() - n.mapAt > MAP_MS) {
                n.mapAt = System.currentTimeMillis();
                draw(ground, enemies, start);
            }
            return null;
        }
        n.refuge = ground.at(best.x(), best.y());
        // Up to the first fence only: what is behind it comes after the climb
        Escape.Way last = best;
        Escape.Way over = null;
        for (Escape.Way way = best; way.from() != null; way = way.from()) {
            if (fence(ground, way) != 0) {
                last = way.from();
                over = way;
            }
        }
        if (over != null && last.from() == null) {
            n.fence = fence(ground, over);
            n.fenceFrom = start;
            n.fenceDir = direction(over.x() - last.x(), over.y() - last.y());
            return ground.at(over.x(), over.y());
        }
        List<Escape.Way> steps = new ArrayList<>();
        for (Escape.Way way = last; way.from() != null; way = way.from()) steps.add(way);
        if (steps.isEmpty()) return ground.at(last.x(), last.y());
        Collections.reverse(steps);
        int at = steps.size() - 1;
        while (at > 0 && steps.get(at).cost() >= 3 && !free(cell, body, steps.get(at).x() + 0.5, steps.get(at).y() + 0.5)) at--;
        if (at + 1 < steps.size() && door(ground, steps.get(at + 1))) at++;
        // One that waits for the next stretch until it stands at the corner has to stop there (seen in game, 0.0.17)
        Escape.Way corner = steps.get(at);
        if (Math.hypot(corner.x() + 0.5 - body.getX(), corner.y() + 0.5 - body.getY()) < CORNER_TILES) {
            for (int i = steps.size() - 1; i > at; i--) {
                Escape.Way way = steps.get(i);
                if (way.cost() - corner.cost() > STRETCH_TILES
                    || !free(cell, corner.x() + 0.5, corner.y() + 0.5, start.getZ(), way.x() + 0.5, way.y() + 0.5)) continue;
                at = i;
                break;
            }
        }
        return ground.at(steps.get(at).x(), steps.get(at).y());
    }

    /** The house alarm that rings closest to the body, as "x,y", or "". */
    static String alarm(IsoPlayer body) {
        if (alarmFailed || !(AmbientStreamManager.instance instanceof AmbientStreamManager sounds)) return "";
        try {
            String best = "";
            double least = Double.MAX_VALUE;
            for (Alarm alarm : sounds.alarmList) {
                if (alarm.finished) continue;
                if (alarmX == null) {
                    alarmY = findAlarm("y");
                    alarmX = findAlarm("x");
                }
                int x = alarmX.getInt(alarm);
                int y = alarmY.getInt(alarm);
                double d = Math.hypot(x - body.getX(), y - body.getY());
                if (d >= least) continue;
                least = d;
                best = x + "," + y;
            }
            return best;
        } catch (Throwable t) {
            alarmFailed = true;
            Log.error("house alarms are not heard", t);
            return "";
        }
    }

    /** Not public in the game; the build check looks them up too. */
    static Field findAlarm(String name) throws NoSuchFieldException {
        Field f = Alarm.class.getDeclaredField(name);
        f.setAccessible(true);
        return f;
    }

    /** Where a zombie is; one that climbs is on the other side already. */
    private static void place(List<int[]> enemies, IsoZombie z) {
        int x = (int) Math.floor(z.getX());
        int y = (int) Math.floor(z.getY());
        enemies.add(new int[] {x, y});
        if (!climbing(z)) return;
        float dx = z.getForwardDirectionX();
        float dy = z.getForwardDirectionY();
        if (Math.abs(dx) > Math.abs(dy)) enemies.add(new int[] {x + (dx > 0 ? 1 : -1), y});
        else enemies.add(new int[] {x, y + (dy > 0 ? 1 : -1)});
    }

    /** A doorway or another narrow place that all zombies around have to come through one by one; the square to stand on, or null. */
    static IsoGridSquare doorway(Npc n, IsoPlayer body, double leash) {
        n.door = null;
        IsoCell cell = IsoWorld.instance.currentCell;
        IsoGridSquare start = body.getCurrentSquare();
        if (cell == null || start == null) return null;
        List<int[]> slow = new ArrayList<>();
        List<int[]> fast = new ArrayList<>();
        double sight = Escape.RUN_TILES;
        for (IsoZombie z : cell.getZombieList()) {
            if (distSq(z, body) <= sight * sight && isEnemy(z, body) && !isDown(z)) place(sprints(z) ? fast : slow, z);
        }
        if (slow.isEmpty() && fast.isEmpty()) return null;
        long began = System.nanoTime();
        Ground ground = new Ground(cell, n, body, leash, -1, -1, start.getZ(), !fast.isEmpty());
        double pace = pace(body);
        Escape.Doors seen = new Escape.Doors();
        n.door = Escape.doorway(ground, slow, fast, Escape.haste(pace, sprints(body)), start.getX(), start.getY(), pace, seen);
        n.doorZ = start.getZ();
        double ms = (System.nanoTime() - began) / 1e6;
        if (ms > 15) n.note(String.format(Locale.ROOT, "looking for a doorway took %.0f ms, %d zombies", ms, slow.size() + fast.size()));
        long now = System.currentTimeMillis();
        if (n.door == null) {
            if (now - n.doorTold > DOOR_TOLD_MS) {
                n.doorTold = now;
                n.note(seen.narrow == 0 ? "no doorway near" : String.format("no doorway to hold: %d narrow places near, %d too late to get to, %d with a way round",
                    seen.narrow, seen.late, seen.round));
            }
            return null;
        }
        return ground.at(n.door.x(), n.door.y());
    }

    /** The square on the other side of it, where they come from. */
    static IsoGridSquare doorSide(Npc n) {
        IsoCell cell = IsoWorld.instance.currentCell;
        return cell == null || n.door == null ? null : cell.getGridSquare(n.door.x() - n.door.dx(), n.door.y() - n.door.dy(), n.doorZ);
    }

    /** How many are on this side of it already, close and in sight. */
    static int through(Npc n, IsoPlayer body) {
        IsoCell cell = IsoWorld.instance.currentCell;
        Escape.Door d = n.door;
        if (cell == null || d == null || body.getCurrentSquare() == null) return 0;
        int count = 0;
        for (IsoZombie z : cell.getZombieList()) {
            double along = (z.getX() - d.x() - 0.5) * d.dx() + (z.getY() - d.y() - 0.5) * d.dy() + 0.5;
            if (along > THROUGH && distSq(z, body) <= INSIDE_TILES * INSIDE_TILES && isEnemy(z, body) && !isDown(z) && reachable(cell, body, z)) count++;
        }
        return count;
    }

    /** A place to walk to, away from zombies that stand behind a fence and will not leave; or null. */
    static IsoGridSquare aside(Npc n, IsoPlayer body, double leash, double tiles) {
        IsoCell cell = IsoWorld.instance.currentCell;
        IsoGridSquare start = body.getCurrentSquare();
        if (cell == null || start == null) return null;
        List<int[]> enemies = new ArrayList<>();
        double sight = Escape.RUN_TILES + tiles;
        for (IsoZombie z : cell.getZombieList()) {
            if (distSq(z, body) <= sight * sight && isEnemy(z, body) && !isDown(z)) place(enemies, z);
        }
        Ground ground = new Ground(cell, n, body, leash, -1, -1, start.getZ(), false);
        Escape.Way way = Escape.aside(ground, Escape.zombies(ground, enemies), enemies, start.getX(), start.getY(), tiles);
        return way == null || way.from() == null ? null : ground.at(way.x(), way.y());
    }

    /**
     * The surroundings as the search for a way out sees them, for the journal: a square is N (the body), z, . (free) or
     * # (nobody can stand there); between two of them | or - is a wall, + a door, w a window, f a low fence, F a tall one.
     */
    private static void draw(Ground g, List<int[]> enemies, IsoGridSquare at) {
        n(g, "no way out of here. North is up, the first square is " + (at.getX() - MAP_TILES) + "," + (at.getY() - MAP_TILES));
        for (int y = at.getY() - MAP_TILES; y <= at.getY() + MAP_TILES; y++) {
            StringBuilder squares = new StringBuilder();
            StringBuilder edges = new StringBuilder();
            for (int x = at.getX() - MAP_TILES; x <= at.getX() + MAP_TILES; x++) {
                IsoGridSquare s = g.at(x, y);
                boolean zombie = false;
                for (int[] e : enemies) zombie |= e[0] == x && e[1] == y;
                squares.append(s == at ? 'N' : zombie ? 'z' : standable(s) ? '.' : '#').append(edge(s, g.at(x + 1, y), '|'));
                edges.append(edge(s, g.at(x, y + 1), '-')).append(' ');
            }
            n(g, "map " + squares);
            if (!edges.toString().isBlank()) n(g, "map " + edges);
        }
    }

    private static void n(Ground g, String line) {
        g.n.note(line);
    }

    private static char edge(IsoGridSquare a, IsoGridSquare b, char wall) {
        if (a == null || b == null) return ' ';
        if (a.getDoorTo(b) != null) return '+';
        if (a.isWindowTo(b)) return 'w';
        if (a.getTransparentWallTo(b) != null) return 'F';
        if (a.isHoppableTo(b)) return 'f';
        return a.isBlockedTo(b) ? wall : ' ';
    }

    /** The fence that is climbed to get to this square of the way, or 0. */
    private static int fence(Ground g, Escape.Way way) {
        int dx = way.x() - way.from().x();
        int dy = way.y() - way.from().y();
        IsoGridSquare a = g.at(way.from().x(), way.from().y());
        IsoGridSquare b = g.at(way.x(), way.y());
        if (dx != 0 && dy != 0 || step(g.cell, a, dx, dy) != null || opens(a, b, g.body)) return 0;
        return Fences.between(g.n, a, b, direction(dx, dy));
    }

    private static boolean door(Ground g, Escape.Way way) {
        return opens(g.at(way.from().x(), way.from().y()), g.at(way.x(), way.y()), g.body);
    }

    /** The neighbour, when one can walk there; a corner is not cut. */
    private static IsoGridSquare step(IsoCell cell, IsoGridSquare s, int dx, int dy) {
        if (s == null) return null;
        IsoGridSquare next = cell.getGridSquare(s.getX() + dx, s.getY() + dy, s.getZ());
        if (!standable(next)) return null;
        if (dx == 0 || dy == 0) return shut(s, next) ? null : next;
        IsoGridSquare a = cell.getGridSquare(s.getX() + dx, s.getY(), s.getZ());
        IsoGridSquare b = cell.getGridSquare(s.getX(), s.getY() + dy, s.getZ());
        if (!standable(a) || !standable(b)) return null;
        return shut(s, a) || shut(s, b) || shut(a, next) || shut(b, next) ? null : next;
    }

    private static boolean standable(IsoGridSquare s) {
        return s != null && s.TreatAsSolidFloor() && s.isFree(false) && !s.HasStairs() && !s.isVehicleIntersecting();
    }

    /** Walls, shut doors and windows, and fences (those are up to Fences). */
    private static boolean shut(IsoGridSquare a, IsoGridSquare b) {
        return a.isBlockedTo(b) || a.isWindowTo(b) || a.isHoppableTo(b);
    }

    /**
     * The direction (radians, 0 is east) in which so many tiles are free and which ends farthest from the nearest
     * zombie, or -1. No farther than the leash from the player: beyond it the world is not loaded.
     */
    static double wayBack(Npc n, IsoPlayer body, double tiles, double leash) {
        IsoCell cell = IsoWorld.instance.currentCell;
        if (cell == null || body.getCurrentSquare() == null) return -1;
        List<IsoZombie> enemies = new ArrayList<>();
        double sight = tiles + 8;
        for (IsoZombie z : cell.getZombieList()) {
            if (distSq(z, body) <= sight * sight && isEnemy(z, body) && !isDown(z)) enemies.add(z);
        }
        if (enemies.isEmpty()) return -1;
        IsoPlayer player = IsoPlayer.players[0];
        double now = nearestGap(enemies, body.getX(), body.getY());
        double best = -1;
        double bestScore = now;   // a way that ends closer to one of them is none
        for (int i = 0; i < DIRECTIONS; i++) {
            double angle = 2 * Math.PI * i / DIRECTIONS;
            double x = body.getX() + Math.cos(angle) * tiles;
            double y = body.getY() + Math.sin(angle) * tiles;
            if (player != null && Math.hypot(x - player.getX(), y - player.getY()) > leash) continue;
            double score = nearestGap(enemies, x, y);
            // Halfway too: not past one of them
            score = Math.min(score, nearestGap(enemies, (x + body.getX()) / 2, (y + body.getY()) / 2) + tiles / 4);
            // Keep to the last direction rather than waver between two equal ones
            if (n.stepping) score += 0.2 * Math.cos(angle - n.stepAngle);
            if (score <= bestScore || !free(cell, body, x, y)) continue;
            best = angle;
            bestScore = score;
        }
        return best;
    }

    private static double nearestGap(List<IsoZombie> enemies, double x, double y) {
        double best = Double.MAX_VALUE;
        for (IsoZombie z : enemies) best = Math.min(best, Math.hypot(z.getX() - x, z.getY() - y));
        return best;
    }

    /** Can the body walk there in a straight line? */
    private static boolean free(IsoCell cell, IsoPlayer body, double x, double y) {
        return free(cell, body.getX(), body.getY(), (int) Math.floor(body.getZ()), x, y);
    }

    private static boolean free(IsoCell cell, double fromX, double fromY, int z, double x, double y) {
        IsoGridSquare end = cell.getGridSquare((int) Math.floor(x), (int) Math.floor(y), z);
        if (end == null || !end.isFree(false)) return false;
        LosUtil.TestResults r = LosUtil.lineClear(cell, (int) Math.floor(fromX), (int) Math.floor(fromY), z,
            end.getX(), end.getY(), z, false);
        // True: something is in the way
        return r == LosUtil.TestResults.Clear
            && !PolygonalMap2.instance.lineClearCollide((float) fromX, (float) fromY, (float) x, (float) y, z);
    }

    /** On its way to the ground: out of reach of any blow until it lies there. */
    static boolean falls(IsoZombie z) {
        return Escape.untouchable(z.getCurrentActionContextStateName(), z.isOnFloor());
    }

    private static boolean lies(IsoZombie z) {
        return z.isOnFloor() && !z.isCrawling();
    }

    /**
     * Lying there and out of the fight for a while. One that has tumbled over a fence is not: it is up again in a moment
     * and goes on. Until 0.0.24 it was forgotten as soon as it touched the ground, and the flight or the fight was over.
     */
    private static boolean isDown(IsoZombie z) {
        return lies(z) && !climbing(z);
    }

    /** The nearest one lying there that is after the body, not behind a tall fence; not the same one for ever. */
    static IsoZombie fallen(Npc n, IsoPlayer body, double radius) {
        IsoCell cell = IsoWorld.instance.currentCell;
        if (cell == null || body.getCurrentSquare() == null) return null;
        IsoZombie best = null;
        double least = radius * radius;
        for (IsoZombie z : cell.getZombieList()) {
            double d = distSq(z, body);
            if (z.getTarget() != body || d > least || !lies(z) || !isEnemy(z, body) || barrier(cell, body, z) == Fences.TALL) continue;
            best = z;
            least = d;
        }
        long now = System.currentTimeMillis();
        if (best != n.fallen) {
            n.fallen = best;
            n.fallenAt = now;
        }
        return now - n.fallenAt > FALLEN_MS ? null : best;
    }

    /**
     * Could the body hit it, or walk up to it and do so? A see-through wall (a tall wire fence) lets sight through but
     * only spears and knives (CombatManager.calculateHitListWeapon); one lying behind a low fence is out of reach too.
     */
    private static boolean reachable(IsoCell cell, IsoPlayer body, IsoZombie z) {
        LosUtil.TestResults r = line(cell, body, z);
        if (!clear(r) || r == LosUtil.TestResults.ClearThroughWindow) return false;
        int fence = barrier(cell, body, z);
        if (fence == Fences.LOW) return !lies(z);
        return fence == 0 || !lies(z) && body.getPrimaryHandItem() instanceof HandWeapon w
            && w.canAttackPierceTransparentWall(body, w) && distSq(z, body) <= w.getMaxRange(body) * w.getMaxRange(body);
    }

    static boolean overFence(IsoPlayer body, IsoZombie z) {
        IsoCell cell = IsoWorld.instance.currentCell;
        return cell != null && z != null && barrier(cell, body, z) == Fences.LOW;
    }

    /** The fence on the straight line between them: Fences.TALL, LOW or 0. Only one floor, and what can be seen through. */
    private static int barrier(IsoCell cell, IsoMovingObject from, IsoMovingObject to) {
        return barrier(cell, from, to.getX(), to.getY());
    }

    private static int barrier(IsoCell cell, IsoMovingObject from, double toX, double toY) {
        int x = (int) Math.floor(from.getX());
        int y = (int) Math.floor(from.getY());
        int z = (int) Math.floor(from.getZ());
        int dx = (int) Math.floor(toX) - x;
        int dy = (int) Math.floor(toY) - y;
        int steps = Math.max(Math.abs(dx), Math.abs(dy));
        int found = 0;
        IsoGridSquare a = cell.getGridSquare(x, y, z);
        for (int i = 1; i <= steps; i++) {
            IsoGridSquare b = cell.getGridSquare(x + Math.round((float) dx * i / steps), y + Math.round((float) dy * i / steps), z);
            if (a != null && b != null) {
                if (a.getTransparentWallTo(b) != null) return Fences.TALL;
                if (hoppable(cell, a, b)) found = Fences.LOW;
            }
            a = b;
        }
        return found;
    }

    private static boolean hoppable(IsoCell cell, IsoGridSquare a, IsoGridSquare b) {
        if (a.getX() == b.getX() || a.getY() == b.getY()) return a.isHoppableTo(b);
        IsoGridSquare c = cell.getGridSquare(b.getX(), a.getY(), a.getZ());
        IsoGridSquare d = cell.getGridSquare(a.getX(), b.getY(), a.getZ());
        return (c == null || a.isHoppableTo(c) || c.isHoppableTo(b)) && (d == null || a.isHoppableTo(d) || d.isHoppableTo(b));
    }

    /** The closest zombies around, what they do and whom they want: for the journal and the debug window. */
    static String threats(IsoPlayer body, double radius) {
        IsoCell cell = IsoWorld.instance.currentCell;
        if (cell == null) return "";
        List<IsoZombie> near = new ArrayList<>();
        for (IsoZombie z : cell.getZombieList()) if (!z.isDead() && distSq(z, body) <= radius * radius) near.add(z);
        near.sort((a, b) -> Double.compare(distSq(a, body), distSq(b, body)));
        StringBuilder out = new StringBuilder();
        for (IsoZombie z : near.subList(0, Math.min(6, near.size()))) {
            if (!out.isEmpty()) out.append("; ");
            out.append(String.format(Locale.ROOT, "%s %.1f tiles, %s, health %.2f%s", id(z), Math.sqrt(distSq(z, body)),
                doing(z, body), z.getHealth(), sprints(z) ? ", a sprinter" : ""));
        }
        if (near.size() > 6) out.append("; and ").append(near.size() - 6).append(" more");
        return out.toString();
    }

    /** Short and stable while the zombie lives; the game reuses the objects afterwards. */
    static String id(IsoZombie z) {
        return "z" + System.identityHashCode(z) % 10000;
    }

    static double distSq(IsoMovingObject a, IsoMovingObject b) {
        double dx = a.getX() - b.getX();
        double dy = a.getY() - b.getY();
        return dx * dx + dy * dy;
    }

    private static String doing(IsoZombie z, IsoPlayer body) {
        IsoMovingObject t = z.getTarget();
        String who = t == null ? "nobody" : t == body ? "me" : t == IsoPlayer.players[0] ? "the player" : "someone else";
        return z.getCurrentActionContextStateName() + ", wants " + who + (z.isUseless() ? ", useless" : "");
    }

    private static void remember(Npc n, IsoPlayer body, IsoZombie z) {
        for (String line : n.known.computeIfAbsent(z, k -> new Changes()).see(doing(z, body), System.currentTimeMillis())) {
            n.note(String.format(Locale.ROOT, "%s at %.1f tiles: %s (seen me %.1f s, bite %s)", id(z),
                Math.sqrt(distSq(z, body)), line, z.getTargetSeenTime(), z.getVariableString("AttackOutcome")));
        }
    }

    /** One put to sleep by another mod ("useless", e.g. Hivelight) or played by one (Bandits, A-Life) is left alone. */
    private static boolean isEnemy(IsoZombie z, IsoPlayer body) {
        return z.getCurrentSquare() != null && !z.isDead() && !z.isUseless() && !z.isReanimatedForGrappleOnly()
            && (int) Math.floor(z.getZ()) == (int) Math.floor(body.getZ())
            && !z.getVariableBoolean("Bandit") && !"true".equals(z.getVariableString("ALifeActor"));
    }

    private static boolean sees(IsoCell cell, IsoMovingObject from, IsoMovingObject to) {
        return clear(line(cell, from, to));
    }

    private static boolean clear(LosUtil.TestResults r) {
        return r != LosUtil.TestResults.Blocked && r != LosUtil.TestResults.ClearThroughClosedDoor;
    }

    private static LosUtil.TestResults line(IsoCell cell, IsoMovingObject from, IsoMovingObject to) {
        return LosUtil.lineClear(cell,
            (int) Math.floor(from.getX()), (int) Math.floor(from.getY()), (int) Math.floor(from.getZ()),
            (int) Math.floor(to.getX()), (int) Math.floor(to.getY()), (int) Math.floor(to.getZ()), false);
    }
}
