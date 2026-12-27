package kinwastes;

import java.util.ArrayList;
import java.util.HashSet;
import java.util.Iterator;
import java.util.List;
import java.util.Locale;
import java.util.PriorityQueue;
import java.util.Set;
import zombie.GameTime;
import zombie.characters.IsoPlayer;
import zombie.characters.IsoZombie;
import zombie.characters.Stats;
import zombie.iso.IsoCell;
import zombie.iso.IsoDirections;
import zombie.iso.IsoGridSquare;
import zombie.iso.IsoMovingObject;
import zombie.iso.IsoWorld;
import zombie.iso.LosUtil;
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
    private static final double DOWN_TILES = 2.5;
    private static final int DIRECTIONS = 16;
    private static final double RUN_TILES = 22;
    /** What climbing costs, in tiles that could be run in the same time. */
    private static final double LOW_FENCE = 3;
    private static final double TALL_FENCE = 9;
    private static final double KEEP_REFUGE = 1.5;
    /** A running body is this much faster than a walking zombie. */
    private static final double RUN_RATIO = 2;
    /** A room may have no other way out: the square must be this much better. */
    private static final double INDOORS = 5;

    private Senses() {}

    static int notice(Npc n, IsoPlayer body, double radius) {
        IsoCell cell = IsoWorld.instance.currentCell;
        n.chasers.clear();
        if (!body.getCurrentActionContextStateName().startsWith("climb")) Fences.rollForWall(body);
        if (cell == null || body.getCurrentSquare() == null || body.isDead()) return 0;
        int seen = 0;
        for (IsoZombie z : cell.getZombieList()) {
            double d = distSq(z, body);
            if (d > radius * radius || !isEnemy(z, body)) continue;
            IsoMovingObject target = z.getTarget();
            boolean busy = target != null && target != body && distSq(z, target) <= d;
            if (!busy && facing(z, body, d) && sees(cell, z, body)) {
                z.spotted(body, true);
                // Until 0.0.6 only zombies that had been hit remembered whom they were after
                if (z.getTarget() == body) z.timeSinceSeenFlesh = 0;
                seen++;
            }
            if (z.getTarget() == body) n.chasers.add(z);
            if (z.getTarget() == body || d < 16) remember(n, body, z);
        }
        for (Iterator<IsoZombie> it = n.known.keySet().iterator(); it.hasNext(); ) {
            IsoZombie z = it.next();
            if (z.isDead() || distSq(z, body) > 400) it.remove();
        }
        return seen;
    }

    /** Every update of the body. */
    static void feed(Npc n, IsoPlayer body) {
        // Every zombie after the body adds one per update; updateLOS starts the count over.
        Stats stats = body.getStats();
        stats.setLastNumberChasingZombies(stats.numChasingZombies);
        stats.numChasingZombies = 0;
        if (n.chasers.isEmpty()) return;
        float seconds = GameTime.getInstance().getRealworldSecondsSinceLastUpdate();
        for (IsoZombie z : n.chasers) {
            if (z.isDead()) continue;
            if (z.getTarget() != body) {
                // After a while unseen it may forget; with the sight still fresh it must not
                if (z.getTarget() == null && z.timeSinceSeenFlesh < 10 && !n.forgottenTold && isEnemy(z, body) && targetVisible(z, body)) {
                    n.forgottenTold = true;
                    n.note(String.format(Locale.ROOT, "PROBLEM %s sees me at %.1f tiles and forgot me", id(z),
                        Math.sqrt(distSq(z, body))));
                }
                continue;
            }
            if (targetVisible(z, body)) {
                z.timeSinceSeenFlesh = 0;
                z.setTargetSeenTime(z.getTargetSeenTime() + seconds);
            }
            remember(n, body, z);
        }
    }

    static boolean targetVisible(IsoZombie z, IsoPlayer body) {
        IsoCell cell = IsoWorld.instance.currentCell;
        return cell != null && z.getCurrentSquare() != null && body.getCurrentSquare() != null
            && distSq(z, body) < SIGHT_TILES * SIGHT_TILES && sees(cell, z, body);
    }

    /**
     * The zombie to deal with first: the nearest one the body could walk up to and hit; one behind a window is not. One
     * on its feet comes before one lying down that is up to DOWN_TILES closer.
     */
    static IsoZombie nearest(IsoPlayer body, double radius) {
        IsoCell cell = IsoWorld.instance.currentCell;
        if (cell == null || body.getCurrentSquare() == null) return null;
        IsoZombie best = null;
        double bestScore = Double.MAX_VALUE;
        for (IsoZombie z : cell.getZombieList()) {
            double d = distSq(z, body);
            if (d > radius * radius || !isEnemy(z, body)) continue;
            double score = Math.sqrt(d) + (isDown(z) ? DOWN_TILES : 0);
            if (score >= bestScore || !reachable(cell, body, z)) continue;
            best = z;
            bestScore = score;
        }
        return best;
    }

    /** How many zombies on their feet (or crawling) could get at the body. */
    static int standing(IsoPlayer body, double radius) {
        IsoCell cell = IsoWorld.instance.currentCell;
        if (cell == null || body.getCurrentSquare() == null) return 0;
        int count = 0;
        for (IsoZombie z : cell.getZombieList()) {
            if (distSq(z, body) <= radius * radius && isEnemy(z, body) && !isDown(z) && reachable(cell, body, z)) count++;
        }
        return count;
    }

    /** How many zombies are after the body; inSight: only those with nothing between. */
    static int hunters(IsoPlayer body, double radius, boolean inSight) {
        IsoCell cell = IsoWorld.instance.currentCell;
        if (cell == null || body.getCurrentSquare() == null) return 0;
        int count = 0;
        for (IsoZombie z : cell.getZombieList()) {
            if (z.getTarget() == body && distSq(z, body) <= radius * radius && isEnemy(z, body) && !isDown(z)
                && (!inSight || reachable(cell, body, z))) count++;
        }
        return count;
    }

    /** fence: what was climbed to get to the square, in this direction. */
    private record Way(IsoGridSquare square, double cost, Way from, int fence, IsoDirections dir) {}

    /**
     * Where to run: the square the body can reach before any zombie does and that is farthest from all of them, round
     * corners and over fences too; or, when that is not in a straight line, the last square on the way there that is.
     * Null: nowhere. When n.fence is set, the way begins with climbing that fence (Fences.climb). Of two ways equally
     * good the one that brings it closer to its goal is taken (goalX, goalY; goalX below 0: no goal).
     */
    static IsoGridSquare retreat(Npc n, IsoPlayer body, double leash, double goalX, double goalY) {
        Fences.settle(n, body);
        n.fence = 0;
        IsoCell cell = IsoWorld.instance.currentCell;
        IsoGridSquare start = body.getCurrentSquare();
        if (cell == null || start == null) return null;
        List<IsoZombie> enemies = new ArrayList<>();
        double sight = RUN_TILES + 10;
        for (IsoZombie z : cell.getZombieList()) {
            if (distSq(z, body) <= sight * sight && isEnemy(z, body) && !isDown(z)) enemies.add(z);
        }
        if (enemies.isEmpty()) return null;
        IsoPlayer player = IsoPlayer.players[0];
        double now = nearestGap(enemies, body.getX(), body.getY());
        PriorityQueue<Way> open = new PriorityQueue<>((a, b) -> Double.compare(a.cost, b.cost));
        Set<IsoGridSquare> done = new HashSet<>();
        open.add(new Way(start, 0, null, 0, null));
        Way best = null;
        double bestScore = 0;
        while (!open.isEmpty()) {
            Way way = open.poll();
            if (!done.add(way.square)) continue;
            double gap = nearestGap(enemies, way.square.getX() + 0.5, way.square.getY() + 0.5);
            double score = Math.min(gap, 18) - way.cost * 0.15
                - (way.square.getRoom() != null && start.getRoom() == null ? INDOORS : 0);
            if (goalX >= 0) score -= 0.15 * Math.hypot(way.square.getX() - goalX, way.square.getY() - goalY);
            if (n.refuge != null && way.square.DistToProper(n.refuge) < 3) score += KEEP_REFUGE;
            if (way.cost >= 3 && gap > now + 1.5 && (best == null || score > bestScore)) {
                best = way;
                bestScore = score;
            }
            for (int dx = -1; dx <= 1; dx++) {
                for (int dy = -1; dy <= 1; dy++) {
                    if (dx == 0 && dy == 0) continue;
                    double cost = way.cost + (dx != 0 && dy != 0 ? 1.41 : 1);
                    if (cost > RUN_TILES) continue;
                    IsoGridSquare next = step(cell, way.square, dx, dy);
                    int fence = 0;
                    IsoDirections dir = null;
                    if (next == null && (dx == 0 || dy == 0)) {
                        next = cell.getGridSquare(way.square.getX() + dx, way.square.getY() + dy, way.square.getZ());
                        if (!standable(next)) continue;
                        dir = dx > 0 ? IsoDirections.E : dx < 0 ? IsoDirections.W : dy > 0 ? IsoDirections.S : IsoDirections.N;
                        fence = Fences.between(n, way.square, next, dir);
                        if (fence == 0) continue;
                        cost += fence == Fences.LOW ? LOW_FENCE : TALL_FENCE;
                    }
                    if (next == null || done.contains(next)) continue;
                    double x = next.getX() + 0.5;
                    double y = next.getY() + 0.5;
                    if (player != null && Math.hypot(x - player.getX(), y - player.getY()) > leash) continue;
                    if (nearestGap(enemies, x, y) < cost / RUN_RATIO + 0.4) continue;
                    open.add(new Way(next, cost, way, fence, dir));
                }
            }
        }
        if (best == null) {
            n.refuge = null;
            return null;
        }
        n.refuge = best.square;
        // Up to the first fence only: what is behind it comes after the climb
        Way last = best;
        for (Way way = best; way.from != null; way = way.from) if (way.fence != 0) last = way.from;
        if (last.from == null && last != best) {
            for (Way way = best; way.from != null; way = way.from) {
                if (way.from != last) continue;
                n.fence = way.fence;
                n.fenceFrom = start;
                n.fenceDir = way.dir;
                return way.square;
            }
        }
        for (Way way = last; way.from != null; way = way.from) {
            if (way.cost < 3 || free(cell, body, way.square.getX() + 0.5, way.square.getY() + 0.5)) return way.square;
        }
        return last.square;
    }

    /** The neighbour, when one can walk there; a corner is not cut. */
    private static IsoGridSquare step(IsoCell cell, IsoGridSquare s, int dx, int dy) {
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
        int z = (int) Math.floor(body.getZ());
        IsoGridSquare end = cell.getGridSquare((int) Math.floor(x), (int) Math.floor(y), z);
        if (end == null || !end.isFree(false)) return false;
        LosUtil.TestResults r = LosUtil.lineClear(cell, (int) Math.floor(body.getX()), (int) Math.floor(body.getY()), z,
            end.getX(), end.getY(), z, false);
        // True: something is in the way
        return r == LosUtil.TestResults.Clear
            && !PolygonalMap2.instance.lineClearCollide(body.getX(), body.getY(), (float) x, (float) y, z);
    }

    private static boolean isDown(IsoZombie z) {
        return z.isOnFloor() && !z.isCrawling();
    }

    private static boolean reachable(IsoCell cell, IsoPlayer body, IsoZombie z) {
        LosUtil.TestResults r = line(cell, body, z);
        return clear(r) && r != LosUtil.TestResults.ClearThroughWindow;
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
            out.append(String.format(Locale.ROOT, "%s %.1f tiles, %s, health %.2f", id(z), Math.sqrt(distSq(z, body)),
                doing(z, body), z.getHealth()));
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
        String now = doing(z, body);
        String was = n.known.get(z);
        if (now.equals(was)) return;
        n.known.put(z, now);
        n.note(String.format(Locale.ROOT, "%s at %.1f tiles: %s%s (seen me %.1f s, bite %s)", id(z),
            Math.sqrt(distSq(z, body)), was == null ? "" : was + " -> ", now, z.getTargetSeenTime(),
            z.getVariableString("AttackOutcome")));
    }

    private static boolean facing(IsoZombie z, IsoPlayer body, double d) {
        if (d <= 4) return true;
        double dx = body.getX() - z.getX();
        double dy = body.getY() - z.getY();
        return (dx * z.getForwardDirectionX() + dy * z.getForwardDirectionY()) / Math.sqrt(d) >= 0.2;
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
