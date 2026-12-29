package kinwastes;

import java.util.ArrayList;
import java.util.HashMap;
import java.util.HashSet;
import java.util.List;
import java.util.Map;
import java.util.PriorityQueue;
import java.util.Set;

/**
 * Where to run from a crowd, as pure geometry: no game classes, so java/test/EscapeRun.java can try it on drawn maps.
 * What counts is not how far the zombies are but how long their way is: a wall or a shut door between is worth a lot.
 */
final class Escape {
    /** No way there at all. */
    static final double NO = 1e9;
    /** Longer ways of zombies than this are all the same: far enough. */
    static final double FAR = 18;
    static final double RUN_TILES = 22;
    /**
     * Speeds in tiles a second, from the clips the game moves them by (42.23.0, media/anims_X and AnimSets): a player runs
     * 3.3, sprints 4.0, runs with a light limp 1.8; an ordinary zombie walks 0.3 to 0.9, a sprinter after somebody runs 2.3 to
     * 2.6. So a sprinter is outrun as well, but slowly, and by a limping body not at all. The ways are reckoned with a
     * reserve: the body is taken to be this much faster than an ordinary zombie, at most ...
     */
    private static final double RUN_RATIO = 2;
    private static final double RATIO_PER_PACE = 3;
    /** Tiles a second, measured in game (0.0.26): a sprinter after somebody, a body on the run, one that sprints. */
    private static final double SPRINTER = 3.5;
    private static final double RUN = 3.3;
    private static final double SPRINT = 4.2;
    /** A zombie is not followed farther from the body than this: nobody runs there. */
    private static final double RING_TILES = RUN_TILES + 3;
    /** A shorter run than this is not worth it, nor one that gains less. */
    private static final double LEAST = 3;
    private static final double GAIN = 1.5;

    /** A step that costs more than this is a climb; a door costs 2.5. */
    private static final double MOST_WALKED = 3;
    /** A narrow place to stand in: no farther than this ... */
    private static final double DOOR_TILES = 14;
    /** ... reached so long before them (tiles of an ordinary zombie) that the weapon is up in time ... */
    private static final double DOOR_LEAD = 2.5;
    /** ... with any other way to its back so much longer (a shut door or window counts for ten) ... */
    private static final double DOOR_ROUND = 8;
    /** ... and rather with a way out behind it, one that leads so far. */
    private static final double BEHIND_TILES = 16;
    private static final double NO_WAY_BEHIND = 4;
    private static final double NO_ROOM_BEHIND = 2;
    /** The ways round are looked up for so many places at most: that takes time. */
    private static final int DOORS_TRIED = 4;

    private Escape() {}

    /** The squares: what a step to a neighbour costs, in tiles walked, or NO. */
    interface Ground {
        double mine(int x, int y, int dx, int dy);

        double theirs(int x, int y, int dx, int dy);

        /** Added to the worth of a square as the end of the way. */
        double worth(int x, int y);

        /** How long the body stands on this square before the step, a pane to be broken first, in tiles run meanwhile. */
        default double stands(int x, int y, int dx, int dy) {
            return 0;
        }
    }

    record Way(int x, int y, double cost, Way from) {}

    /** The next tiles of a way of these corners {x, y, floor}, tile by tile, from where the body is on it to the first stairs. */
    static List<double[]> ahead(double[][] corners, double x, double y, double z, double tiles) {
        List<double[]> out = new ArrayList<>();
        int from = 0;
        double px = x, py = y, least = Double.MAX_VALUE;
        for (int i = 0; i + 1 < corners.length; i++) {
            double[] a = corners[i], b = corners[i + 1];
            if (a[2] != z || b[2] != z) continue;
            double dx = b[0] - a[0], dy = b[1] - a[1], length = dx * dx + dy * dy;
            double part = length == 0 ? 0 : Math.max(0, Math.min(1, ((x - a[0]) * dx + (y - a[1]) * dy) / length));
            double gap = Math.hypot(a[0] + dx * part - x, a[1] + dy * part - y);
            if (gap >= least) continue;
            least = gap;
            from = i;
            px = a[0] + dx * part;
            py = a[1] + dy * part;
        }
        if (least == Double.MAX_VALUE) return out;
        double left = tiles, next = 1;
        for (int i = from + 1; i < corners.length && corners[i][2] == z && left > 0; i++) {
            double length = Math.hypot(corners[i][0] - px, corners[i][1] - py), done = 0;
            while (length - done >= next && left > 0) {
                done += next;
                left -= next;
                next = 1;
                out.add(new double[] {px + (corners[i][0] - px) * done / length, py + (corners[i][1] - py) * done / length, z});
            }
            next -= length - done;
            left -= length - done;
            px = corners[i][0];
            py = corners[i][1];
        }
        return out;
    }

    static long key(int x, int y) {
        return ((long) x << 32) ^ (y & 0xffffffffL);
    }

    /** How long the way of the nearest zombie is to every square; those not in the map are farther than FAR. */
    static Map<Long, Double> zombies(Ground ground, List<int[]> from) {
        PriorityQueue<Way> open = new PriorityQueue<>((a, b) -> Double.compare(a.cost, b.cost));
        for (int[] at : from) open.add(new Way(at[0], at[1], 0, null));
        Map<Long, Double> out = new HashMap<>();
        spread(ground, open, out, 1, null);
        return out;
    }

    /** The same for ordinary ones and for sprinters, whose ways count as haste times shorter, around the body. */
    static Map<Long, Double> zombies(Ground ground, List<int[]> slow, List<int[]> fast, double haste, int x, int y) {
        Map<Long, Double> out = new HashMap<>();
        int[] body = {x, y};
        for (int i = 0; i < 2; i++) {
            List<int[]> from = i == 0 ? slow : fast;
            if (from.isEmpty()) continue;
            PriorityQueue<Way> open = new PriorityQueue<>((a, b) -> Double.compare(a.cost, b.cost));
            for (int[] at : from) open.add(new Way(at[0], at[1], 0, null));
            Map<Long, Double> theirs = new HashMap<>();
            spread(ground, open, theirs, i == 0 ? 1 : haste, body);
            theirs.forEach((square, gap) -> out.merge(square, gap, Math::min));
        }
        return out;
    }

    /**
     * CombatManager.calculateHitListWeapon looks for those on their feet, or for those on the ground. One that falls is
     * neither: ZombieFallDownState lays it down only when it ends, after 1 to 4 seconds (0.0.30: 12 of 14 blows at such a
     * one went into the air).
     */
    static boolean untouchable(String state, boolean onFloor) {
        return !onFloor && state != null && (state.contains("knockeddown") || state.equals("reanimate"));
    }

    /** How much faster a body runs than an ordinary zombie walks; pace: 1 for a healthy one, less for one that limps. */
    static double ratio(double pace) {
        return Math.min(RUN_RATIO, RATIO_PER_PACE * pace);
    }

    /** How many tiles of an ordinary zombie one of a sprinter counts for, seen from such a body. */
    static double haste(double pace, boolean sprint) {
        return ratio(pace) * SPRINTER / ((sprint ? SPRINT : RUN) * pace);
    }

    /** What is left of a healthy run: the game blends its clips by the variables RunSpeed (0 a walk, 1 a run) and WalkInjury. */
    static double pace(double runSpeed, double injury) {
        double run = 0.45 + 0.55 * Math.max(0, Math.min(1, runSpeed));
        double limp = Math.min(1, Math.abs(injury));
        return run * (limp <= 0.5 ? 1 - 0.87 * limp : 0.565 - 0.4 * (limp - 0.5));
    }

    private static void spread(Ground ground, PriorityQueue<Way> open, Map<Long, Double> out, double haste, int[] body) {
        while (!open.isEmpty()) {
            Way way = open.poll();
            if (out.putIfAbsent(key(way.x, way.y), way.cost) != null) continue;
            for (int dx = -1; dx <= 1; dx++) {
                for (int dy = -1; dy <= 1; dy++) {
                    if (dx == 0 && dy == 0 || out.containsKey(key(way.x + dx, way.y + dy))) continue;
                    if (body != null && away(body, way.x + dx, way.y + dy) > Math.max(RING_TILES, away(body, way.x, way.y))) continue;
                    // Fences and doors hold a sprinter as long as any other
                    double step = ground.theirs(way.x, way.y, dx, dy);
                    double plain = dx != 0 && dy != 0 ? 1.41 : 1;
                    double cost = way.cost + step - plain + plain / haste;
                    if (cost <= FAR) open.add(new Way(way.x + dx, way.y + dy, cost, null));
                }
            }
        }
    }

    private static double away(int[] from, int x, int y) {
        return Math.hypot(x - from[0], y - from[1]);
    }

    /**
     * With no safe way out, a narrow one between them is taken when they are closer than this. With several after the body
     * the ring only gets tighter, so earlier (seen in game, 0.0.24: stood and watched them for five seconds, then none was left).
     */
    static double risk(int chasers) {
        return chasers >= 2 ? 12 : 8;
    }

    static double gap(Map<Long, Double> zombies, int x, int y) {
        return zombies.getOrDefault(key(x, y), FAR);
    }

    /** The nearest square, no fence in the way, that is so far from all of them in a straight line; or null. */
    static Way aside(Ground ground, Map<Long, Double> zombies, List<int[]> from, int x, int y, double tiles) {
        PriorityQueue<Way> open = new PriorityQueue<>((a, b) -> Double.compare(a.cost, b.cost));
        Set<Long> done = new HashSet<>();
        open.add(new Way(x, y, 0, null));
        while (!open.isEmpty()) {
            Way way = open.poll();
            if (!done.add(key(way.x, way.y))) continue;
            boolean far = true;
            for (int[] at : from) far &= Math.hypot(at[0] - way.x, at[1] - way.y) >= tiles;
            if (far) return way;
            for (int dx = -1; dx <= 1; dx++) {
                for (int dy = -1; dy <= 1; dy++) {
                    if (dx == 0 && dy == 0 || done.contains(key(way.x + dx, way.y + dy))) continue;
                    double step = ground.mine(way.x, way.y, dx, dy);
                    double cost = way.cost + step;
                    if (step > MOST_WALKED || cost > RUN_TILES || gap(zombies, way.x + dx, way.y + dy) < cost / RUN_RATIO + 0.4) continue;
                    open.add(new Way(way.x + dx, way.y + dy, cost, way));
                }
            }
        }
        return null;
    }

    /**
     * The way to the best square that can be reached before any zombie gets there, or null. lead: 1 for a safe way; less
     * lets the zombies come so much closer.
     */
    static Way find(Ground ground, Map<Long, Double> zombies, int x, int y, double lead) {
        return find(ground, zombies, x, y, lead, 1);
    }

    /** Stand at x, y: they can only come from x - dx, y - dy, one at a time. behind: the body has another way out. */
    record Door(int x, int y, int dx, int dy, double cost, boolean behind) {}

    /** What the search has seen, for the journal: narrow places, those too far to be there in time, those with a way round. */
    static final class Doors {
        int narrow;
        int late;
        int round;
    }

    /** The ground without one step, there and back. */
    private record Without(Ground ground, int x, int y, int dx, int dy) implements Ground {
        private boolean gone(int fromX, int fromY, int stepX, int stepY) {
            return fromX == x && fromY == y && stepX == dx && stepY == dy
                || fromX == x + dx && fromY == y + dy && stepX == -dx && stepY == -dy;
        }

        @Override
        public double mine(int fromX, int fromY, int stepX, int stepY) {
            return gone(fromX, fromY, stepX, stepY) ? NO : ground.mine(fromX, fromY, stepX, stepY);
        }

        @Override
        public double theirs(int fromX, int fromY, int stepX, int stepY) {
            return gone(fromX, fromY, stepX, stepY) ? NO : ground.theirs(fromX, fromY, stepX, stepY);
        }

        @Override
        public double worth(int squareX, int squareY) {
            return ground.worth(squareX, squareY);
        }

        @Override
        public double stands(int fromX, int fromY, int stepX, int stepY) {
            return ground.stands(fromX, fromY, stepX, stepY);
        }
    }

    /** Is this step an opening one of them wide: a doorway, a gate, a passage? */
    private static boolean narrow(Ground ground, int x, int y, int dx, int dy) {
        if (ground.theirs(x, y, dx, dy) >= NO || ground.mine(x, y, dx, dy) > MOST_WALKED) return false;
        for (int side = -1; side <= 1; side += 2) {
            int sx = dy * side;
            int sy = dx * side;
            if (ground.theirs(x + sx, y + sy, dx, dy) < NO || ground.theirs(x + dx + sx, y + dy + sy, -dx, -dy) < NO) return false;
        }
        return true;
    }

    /** The best narrow place that all of them have to come through and that the body reaches in time, or null. */
    static Door doorway(Ground ground, List<int[]> slow, List<int[]> fast, double haste, int x, int y, double pace, Doors seen) {
        Map<Long, Double> zombies = zombies(ground, slow, fast, haste, x, y);
        double ratio = ratio(pace);
        PriorityQueue<Way> open = new PriorityQueue<>((a, b) -> Double.compare(a.cost, b.cost));
        Set<Long> done = new HashSet<>();
        List<Door> doors = new ArrayList<>();
        open.add(new Way(x, y, 0, null));
        while (!open.isEmpty()) {
            Way way = open.poll();
            if (!done.add(key(way.x, way.y))) continue;
            for (int i = 0; i < 4; i++) {
                int dx = i == 0 ? 1 : i == 1 ? -1 : 0;
                int dy = i == 2 ? 1 : i == 3 ? -1 : 0;
                double theirs = gap(zombies, way.x - dx, way.y - dy) + 1;
                // They have to come that way, or it would be a place to wait for nobody
                if (theirs >= FAR || theirs > gap(zombies, way.x, way.y) + 0.01 || !narrow(ground, way.x - dx, way.y - dy, dx, dy)) continue;
                seen.narrow++;
                if (theirs < way.cost / ratio + DOOR_LEAD) seen.late++;
                else doors.add(new Door(way.x, way.y, dx, dy, way.cost, false));
            }
            for (int dx = -1; dx <= 1; dx++) {
                for (int dy = -1; dy <= 1; dy++) {
                    if (dx == 0 && dy == 0 || done.contains(key(way.x + dx, way.y + dy))) continue;
                    double step = ground.mine(way.x, way.y, dx, dy);
                    double cost = way.cost + step;
                    if (step > MOST_WALKED || cost > DOOR_TILES || gap(zombies, way.x + dx, way.y + dy) < cost / ratio + 0.4) continue;
                    open.add(new Way(way.x + dx, way.y + dy, cost, way));
                }
            }
        }
        Door best = null;
        double bestScore = 0;
        int tried = 0;
        for (Door d : doors) {      // the nearest first
            if (tried >= DOORS_TRIED || best != null && d.cost >= bestScore) break;
            Ground without = new Without(ground, d.x - d.dx, d.y - d.dy, d.dx, d.dy);
            tried++;
            double way = gap(zombies, d.x - d.dx, d.y - d.dy) + 1;
            Double round = zombies(without, slow, fast, haste, x, y).get(key(d.x, d.y));
            if (round != null && round < way + DOOR_ROUND) {
                seen.round++;
                continue;
            }
            boolean behind = leads(without, d.x, d.y);
            double score = d.cost + (behind ? 0 : NO_WAY_BEHIND) + (ground.mine(d.x, d.y, d.dx, d.dy) <= 1 ? 0 : NO_ROOM_BEHIND);
            if (best != null && score >= bestScore) continue;
            best = new Door(d.x, d.y, d.dx, d.dy, d.cost, behind);
            bestScore = score;
        }
        return best;
    }

    /** Does a way from here lead far away? */
    private static boolean leads(Ground ground, int x, int y) {
        PriorityQueue<Way> open = new PriorityQueue<>((a, b) -> Double.compare(a.cost, b.cost));
        Set<Long> done = new HashSet<>();
        open.add(new Way(x, y, 0, null));
        while (!open.isEmpty()) {
            Way way = open.poll();
            if (!done.add(key(way.x, way.y))) continue;
            if (way.cost >= BEHIND_TILES) return true;
            for (int dx = -1; dx <= 1; dx++) {
                for (int dy = -1; dy <= 1; dy++) {
                    if (dx == 0 && dy == 0 || done.contains(key(way.x + dx, way.y + dy))) continue;
                    double step = ground.mine(way.x, way.y, dx, dy);
                    if (step < NO) open.add(new Way(way.x + dx, way.y + dy, way.cost + step, null));
                }
            }
        }
        return false;
    }

    static Way find(Ground ground, Map<Long, Double> zombies, int x, int y, double lead, double pace) {
        double ratio = ratio(pace);
        double now = gap(zombies, x, y);
        if (now >= FAR) return null;    // none of them can get here
        PriorityQueue<Way> open = new PriorityQueue<>((a, b) -> Double.compare(a.cost, b.cost));
        Set<Long> done = new HashSet<>();
        open.add(new Way(x, y, 0, null));
        Way best = null;
        double bestScore = 0;
        while (!open.isEmpty()) {
            Way way = open.poll();
            if (!done.add(key(way.x, way.y))) continue;
            double gap = gap(zombies, way.x, way.y);
            double score = gap - way.cost * 0.15 + ground.worth(way.x, way.y);
            if (way.cost >= LEAST && gap >= Math.min(now + GAIN, FAR) && (best == null || score > bestScore)) {
                best = way;
                bestScore = score;
            }
            for (int dx = -1; dx <= 1; dx++) {
                for (int dy = -1; dy <= 1; dy++) {
                    if (dx == 0 && dy == 0 || done.contains(key(way.x + dx, way.y + dy))) continue;
                    double cost = way.cost + ground.mine(way.x, way.y, dx, dy);
                    if (cost > RUN_TILES || gap(zombies, way.x + dx, way.y + dy) < (cost / ratio + 0.4) * lead) continue;
                    // Seen in game, 0.0.41: a pane takes two seconds, and one that came meanwhile bit it from behind. No
                    // narrow way does with less
                    double stands = ground.stands(way.x, way.y, dx, dy);
                    if (stands > 0 && gap < (way.cost + stands) / ratio + 0.4) continue;
                    open.add(new Way(way.x + dx, way.y + dy, cost, way));
                }
            }
        }
        return best;
    }
}
