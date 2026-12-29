package kinwastes;

import java.util.ArrayList;
import java.util.List;

/**
 * Escape on drawn maps. A character is a square: # wall, . free, + shut door, w broken window, o shut window (only the body gets out there), f low fence, N the body,
 * z zombies. Things that stand between squares in the game take a square here.
 */
public final class EscapeRun {
    /** Healthy zombies leave no word, broken ones do, and both sides are counted apart. */
    private static void book() {
        Ledger l = new Ledger();
        List<String> said = new ArrayList<>();
        for (int i = 0; i <= 100; i++) {
            long now = 1000 + i * 100L;
            said.addAll(l.see("z1", now, "walktoward", i * 0.35, 0, Ledger.NPC, 10, false, true, 1, false, ""));
            said.addAll(l.see("z2", now, "walktoward", i * 0.07, 5, Ledger.PLAYER, 10, false, false, 1, false, ""));
            said.addAll(l.see("z3", now, "idle", 3, 3, Ledger.NOBODY, 0, false, false, 1, false, ""));
        }
        said.addAll(l.see("z1", 11100, "attack", 35, 0, Ledger.NPC, 0.6, false, true, 0.9, false, "start"));
        said.addAll(l.see("z1", 11200, "attack", 35, 0, Ledger.NPC, 0.6, false, true, 0.9, false, "success"));
        said.addAll(l.see("z1", 11300, "attack", 35, 0, Ledger.NPC, 0.6, false, true, 0.9, false, "success"));
        said.addAll(l.see("z1", 11400, "idle", 35, 0, Ledger.NOBODY, 0, false, true, 0.9, false, ""));
        check("nothing wrong with those: " + said, said.isEmpty() && l.problems == 0, null);
        l.count(3, 2);
        List<String> sum = l.sum();
        said.addAll(l.see("z7#1", 11400, "idle", 1, 1, Ledger.NOBODY, 0, false, false, 1, false, ""));
        said.addAll(l.see("z7#2", 11400, "idle", 1, 1, Ledger.NOBODY, 0, false, false, 2, false, ""));
        said.addAll(l.see("z7#1", 11500, "idle", 1, 41, Ledger.NOBODY, 0, false, false, 3, false, ""));
        check("two of one name, and one put to use again: " + said, said.isEmpty() && l.problems == 0, null);
        check("both sides: " + sum, sum.size() == 3 && sum.get(0).startsWith("3 zombies around, 2 of them after nobody; 0 problems")
            && sum.get(1).contains("1 noticed, at 10.0 tiles; 0 forgot") && sum.get(1).contains("others 0.7 tiles a second; 0 attacks")
            && sum.get(2).contains("1 forgot, after 10.4 s; sprinters 3.5, others - tiles a second; 1 attacks, 1 success"), null);
        check("no news, no sum", l.sum().isEmpty(), null);
        for (int i = 0; i <= 420; i++) {
            long now = 20000 + i * 100L;
            said.addAll(l.see("hangs", now, "climbfence", 1, 1, Ledger.NOBODY, 0, false, false, 1, false, ""));
            said.addAll(l.see("frozen", now, "walktoward", 1, 1, Ledger.NPC, 6, false, false, 1, false, ""));
            said.addAll(l.see("blind", now, "idle", 1, 1, Ledger.NOBODY, 0, true, false, 1, false, ""));
            said.addAll(l.see("thumps", now, "thump", 1, 1, Ledger.PLAYER, 6, false, false, 1, false, ""));
            said.addAll(l.see("lies", now, "onground", 1, 1, Ledger.PLAYER, 6, false, false, 1, false, ""));
            said.addAll(l.see("lies under", now, "onground under others", 1, 1, Ledger.PLAYER, 6, false, false, 1, false, ""));
            said.addAll(l.see("heals#5", now, "idle", 1, 1, Ledger.NOBODY, 0, false, false, i < 5 ? 1 : 2, false, ""));
            said.addAll(l.see("off", now, "idle", 1, 1, Ledger.NOBODY, 0, false, false, 1, i > 5, ""));
        }
        for (String who : List.of("hangs hangs in", "frozen is after an NPC", "blind has somebody", "lies hangs in", "heals has more health", "off was switched off")) {
            check("said once: " + who, said.stream().filter(s -> s.startsWith("PROBLEM zombie " + who)).count() == 1, null);
        }
        check("and no more: " + said, said.size() == 6 && l.problems == 6, null);
    }

    private static int failed;

    private record Drawn(String[] map) implements Escape.Ground {
        char at(int x, int y) {
            return y < 0 || y >= map.length || x < 0 || x >= map[y].length() ? '#' : map[y].charAt(x);
        }

        private double cost(int x, int y, int dx, int dy, double door, double window, double fence, double out) {
            char c = at(x + dx, y + dy);
            if (c == '#' || at(x, y) == '#') return Escape.NO;
            boolean slant = dx != 0 && dy != 0;
            if (c == 'o' || at(x, y) == 'o') return slant ? Escape.NO : 1 + (c == 'o' ? out : 0);
            if (slant && ("#+wf".indexOf(at(x + dx, y)) >= 0 || "#+wf".indexOf(at(x, y + dy)) >= 0 || "+wf".indexOf(c) >= 0
                || "+wf".indexOf(at(x, y)) >= 0)) return Escape.NO;
            return (slant ? 1.41 : 1) + (c == '+' ? door : c == 'w' ? window : c == 'f' ? fence : 0);
        }

        public double mine(int x, int y, int dx, int dy) {
            return cost(x, y, dx, dy, 1.5, Escape.NO, 3, 6);
        }

        public double theirs(int x, int y, int dx, int dy) {
            return cost(x, y, dx, dy, 10, 3, 3, 10);
        }

        public double worth(int x, int y) {
            return 0;
        }

        public double stands(int x, int y, int dx, int dy) {
            return at(x + dx, y + dy) == 'o' ? pane : 0;
        }
    }

    /** What breaking a pane takes, in tiles run meanwhile. */
    private static double pane;

    private static Escape.Way run(String... map) {
        return run(1, map);
    }

    private static Escape.Way run(double lead, String... map) {
        Drawn d = new Drawn(map);
        List<int[]> zombies = new ArrayList<>();
        int bx = 0;
        int by = 0;
        for (int y = 0; y < map.length; y++) {
            for (int x = 0; x < map[y].length(); x++) {
                if (map[y].charAt(x) == 'z') zombies.add(new int[] {x, y});
                if (map[y].charAt(x) == 'N') {
                    bx = x;
                    by = y;
                }
            }
        }
        return Escape.find(d, Escape.zombies(d, zombies), bx, by, lead);
    }

    /** The narrow place to hold, as "x,y from dx,dy" and "!" without another way out; or "none". R: a sprinter. */
    private static String door(String... map) {
        Drawn d = new Drawn(map);
        List<int[]> slow = new ArrayList<>();
        List<int[]> fast = new ArrayList<>();
        int bx = 0;
        int by = 0;
        for (int y = 0; y < map.length; y++) {
            for (int x = 0; x < map[y].length(); x++) {
                char c = map[y].charAt(x);
                if (c == 'z') slow.add(new int[] {x, y});
                if (c == 'R') fast.add(new int[] {x, y});
                if (c == 'N') {
                    bx = x;
                    by = y;
                }
            }
        }
        Escape.Doors seen = new Escape.Doors();
        Escape.Door door = Escape.doorway(d, slow, fast, Escape.haste(1, true), bx, by, 1, seen);
        return door == null ? "none: " + seen.narrow + " narrow, " + seen.late + " late, " + seen.round + " round"
            : door.x() + "," + door.y() + " from " + door.dx() + "," + door.dy() + (door.behind() ? "" : "!");
    }

    private static void doorways() {
        String[] room = {
            "..........#########............",
            "z.........#.......#............",
            "z.....N........................",
            "z.........#.......#............",
            "..........#########............"};
        String found = door(room);
        check("into the doorway of a room with a back door: " + found, found.equals("10,2 from 1,0"), null);
        room[2] = "z.....N...........#";
        found = door(room);
        check("into a closed room, if need be: " + found, found.equals("10,2 from 1,0!"), null);
        // The same room, but it is in there already and they are in front of the door
        found = door(
            "..........#########",
            "..........#.......#",
            ".....zzz.....N....#",
            "..........#.......#",
            "..........#########");
        check("from inside: " + found, found.startsWith("1") && found.endsWith(",2 from 1,0!"), null);
        found = door(
            "..........#...#####",
            "z.........#.......#",
            "z.....N...........#",
            "z.........#.......#",
            "..........#...#####",
            "...................");
        check("not where they walk round to its back: " + found, found.startsWith("none") && found.contains("round") && !found.contains("0 round"), null);
        found = door(
            "..........#########",
            "z.........#.......#",
            "z.....N............",
            "z.........#.....z.#",
            "..........#########");
        check("not with one of them inside: " + found, !found.startsWith("10,2"), null);
        found = door("....................", "z...N...............", "....................");
        check("none in the open: " + found, found.startsWith("none: 0 narrow"), null);
        found = door(
            "..........#########",
            "..........#.......#",
            "......RN..........#",
            "..........#.......#",
            "..........#########");
        check("not with one at its heels: " + found, found.startsWith("none"), null);
        String[] far = {
            "............#########",
            "............#.......#",
            "..z...N.............#",
            "............#.......#",
            "............#########"};
        check("an ordinary one gives it the time: " + door(far), door(far).startsWith("12,2"), null);
        far[2] = far[2].replace('z', 'R');
        check("a sprinter does not: " + door(far), door(far).startsWith("none"), null);
        found = door(
            "..........#########",
            "z.........#.......#",
            "z.....N...........#",
            "z.........#.......#",
            "..........#.#######",
            "...................",
            "...................",
            "...................");
        check("a hole in its back: " + found, found.startsWith("none"), null);
        found = door(
            "..........#########",
            "z.........#.......#",
            "z.....N...+.......#",
            "z.........#.......#",
            "..........####+####",
            "...................",
            "...................",
            "...................");
        check("a shut door behind it holds them for a while: " + found, found.equals("10,2 from 1,0"), null);
    }

    private static void check(String what, boolean ok, Escape.Way way) {
        if (ok) return;
        failed++;
        System.out.println("  FAIL  " + what + ": " + (way == null ? "nowhere" : way.x() + "," + way.y() + " cost " + way.cost()));
    }

    public static void main(String[] args) {
        check("no blow at one that falls", Escape.untouchable("staggerback-knockeddown", false) && Escape.untouchable("knockeddown-headleft", false)
            && Escape.untouchable("reanimate", false), null);
        check("but at one that lies, stands or staggers", !Escape.untouchable("staggerback-knockeddown", true) && !Escape.untouchable("onground", true)
            && !Escape.untouchable("staggerback", false) && !Escape.untouchable("getup-fromonback", false) && !Escape.untouchable(null, false), null);
        Escape.Way way = run("....................", "z...N...............", "....................");
        check("away from one in the open", way != null && way.x() > 10, way);
        // Seen in game, 0.0.10: a crowd at the window of a room whose only other way out is a shut door
        way = run(
            "zzzz######.........",
            "zzzz#....#.........",
            "zzzzwN...+.........",
            "zzzz#....#.........",
            "zzzz######.........");
        check("through a shut door", way != null && way.x() >= 9, way);
        way = run(
            "zzz#####",
            "zzzwN..#",
            "zzz#####");
        check("no way out of a closed room", way == null || way.x() < 8, way);
        // Seen in game, 0.0.13: they come through the door, and nobody thinks of the window
        way = run(
            "zz####.............",
            "zz+.No.............",
            "zz####.............");
        check("out of a shut window", way != null && way.x() >= 5, way);
        // Seen in game, 0.0.14: a free window right behind it, one of them five tiles from there outside
        String[] bedroom = {
            "#############......",
            "#z.....#....#......",
            "#...N..#....#......",
            "####o########......",
            "..........z........",
            "...................",
            "..................."};
        way = run(bedroom);
        if (way == null) way = run(0.5, bedroom);
        check("out of the window behind it", way != null && way.y() > 2, way);
        // Seen in game, 0.0.41: turned to a locked window with a sprinter five tiles behind, and was bitten there
        String[] shut = {
            "###########.............",
            "#z.......No.............",
            "###########............."};
        pane = 3.5;
        way = run(shut);
        check("time enough to break the pane", way != null && way.x() >= 10, way);
        way = run(bedroom);
        if (way == null) way = run(0.5, bedroom);
        check("for the one in the bedroom, too, or it stays", way == null || way.y() > 2, way);
        shut[1] = "#......z.No.............";
        way = run(0.5, shut);
        check("no time to break the pane, not even by a narrow way", way == null, way);
        pane = 0;
        way = run(0.5, shut);
        check("but through an open one", way != null && way.x() > 10, way);
        way = run(0.5,
            "#########",
            "#zzz.N.z#",
            "#########");
        check("no narrow way through them", way == null, way);
        way = run(
            "zz####z............",
            "zz+.Nozz...........",
            "zz####z............");
        check("but not to those outside", way == null, way);
        way = run(
            "#########",
            "#zzz.N.z#",
            "#########");
        check("nowhere between two", way == null, way);
        way = run(
            "zz.......#..........",
            "zz....N..f..........",
            "zz.......#..........",
            "##########..........");
        check("over a fence", way != null && way.x() > 9, way);
        way = run(
            "...........",
            ".#########.",
            ".#zzzzzzz#.",
            ".#########.",
            "....N......");
        check("those behind walls are no reason to run", way == null, way);
        way = run(
            "zzzzz......",
            "#######+###",
            "#......N..#",
            "#.........#",
            "#######.###",
            "...........",
            "...........");
        check("out of the back, not towards them", way != null && way.y() > 3, way);
        Drawn d = new Drawn(new String[] {
            "zz#.................",
            "zz#N................",
            "zz#................."});
        List<int[]> behind = List.of(new int[] {1, 0}, new int[] {1, 1}, new int[] {1, 2});
        way = Escape.aside(d, Escape.zombies(d, behind), behind, 3, 1, 10);
        check("out of the way of those behind a fence", way != null && way.x() == 11, way);
        d = new Drawn(new String[] {"#####", "z#N.#", "#####"});
        behind = List.of(new int[] {0, 1});
        way = Escape.aside(d, Escape.zombies(d, behind), behind, 2, 1, 10);
        check("no such place in a closet", way == null, way);
        // Seen in game, 0.0.24: ringed by several eight tiles off, and it waited until they were there
        String[] ring = {
            "z........z.......................",
            ".................................",
            "................................",
            ".................................",
            "....................#############",
            "z...................z...........#",
            "..........N.....................#",
            "z...................z...........#",
            ".................................",
            ".................................",
            ".................................",
            "z........z.........z............."};
        check("not out of the ring at leisure", Escape.risk(1) < 9 && Escape.risk(2) > 9, null);
        way = run(0.5, ring);
        check("through the ring while it is wide", way != null, way);
        Changes c = new Changes();
        List<String> said = new ArrayList<>();
        for (int i = 0; i < 100; i++) said.addAll(c.see(i % 2 == 0 ? "idle" : "attack", i * 16L));
        said.addAll(c.see("attack", 2600));
        said.addAll(c.see("lunge", 9000));
        check("a flicker is one line: " + said, said.equals(List.of("idle", "idle -> attack",
            "to and fro, idle <-> attack, 98 times in 1.6 s", "attack -> lunge")), null);
        // Speeds: a sprinter is outrun by a healthy body, not by one that limps, but a fence holds it as long as any other
        double limping = Escape.pace(1, -0.5);
        check("the pace of a limp: " + limping, Escape.pace(1, 0) == 1 && limping > 0.5 && limping < 0.6 && Escape.pace(0, 0) < 0.5, null);
        check("a sprinter counts more, for one that limps even more", Escape.haste(1, true) > 1.5 && Escape.haste(1, false) > 2.05 && Escape.haste(limping, true) > 2.2, null);
        Drawn field = new Drawn(new String[] {".".repeat(40), ".".repeat(40), ".".repeat(40)});
        List<int[]> one = List.of(new int[] {2, 1});
        way = Escape.find(field, Escape.zombies(field, List.of(), one, Escape.haste(1, true), 8, 1), 8, 1, 1, 1);
        check("from a sprinter in the open", way != null && way.x() > 20, way);
        way = Escape.find(field, Escape.zombies(field, List.of(), one, Escape.haste(limping, true), 8, 1), 8, 1, 1, limping);
        check("not far when limping", way == null || way.x() < 24, way);
        java.util.Map<Long, Double> slow = Escape.zombies(field, one, List.of(), 1, 8, 1);
        java.util.Map<Long, Double> fast = Escape.zombies(field, List.of(), one, 2, 8, 1);
        java.util.Map<Long, Double> both = Escape.zombies(field, List.of(new int[] {10, 1}), one, 2, 8, 1);
        check("twice as fast is half as far", Math.abs(Escape.gap(slow, 12, 1) - 10) < 0.01 && Math.abs(Escape.gap(fast, 12, 1) - 5) < 0.01, null);
        check("the faster one passes the nearer one", Math.abs(Escape.gap(both, 12, 1) - 2) < 0.01 && Math.abs(Escape.gap(both, 24, 1) - 11) < 0.01, null);
        Drawn yard = new Drawn(new String[] {"####f####", "#..z....#".replace('z', '.'), "#########"});
        fast = Escape.zombies(yard, List.of(), List.of(new int[] {4, 1}), 2, 4, 0);
        check("a fence holds it as long", Math.abs(Escape.gap(fast, 4, 0) - 3.5) < 0.01, null);
        book();
        doorways();
        double[][] corners = {{0.5, 0.5, 0}, {4.5, 0.5, 0}, {4.5, 6.5, 0}, {4.5, 8.5, 1}, {4.5, 20.5, 1}};
        List<double[]> steps = Escape.ahead(corners, 2.5, 0.9, 0, 5);
        StringBuilder drawn = new StringBuilder();
        for (double[] p : steps) drawn.append(String.format(java.util.Locale.ROOT, "%.1f,%.1f ", p[0], p[1]));
        check("the next tiles, round the corner: " + drawn, drawn.toString().equals("3.5,0.5 4.5,0.5 4.5,1.5 4.5,2.5 4.5,3.5 "), null);
        check("as far as the stairs", Escape.ahead(corners, 4.5, 4.4, 0, 9).size() == 2 && Escape.ahead(corners, 4.5, 9, 1, 3).size() == 3, null);
        check("no way on this floor", Escape.ahead(corners, 1, 1, 2, 9).isEmpty() && Escape.ahead(new double[0][], 1, 1, 0, 9).isEmpty(), null);
        long began = System.nanoTime();
        String[] wide = new String[70];
        for (int y = 0; y < 70; y++) wide[y] = ".".repeat(70);
        wide[35] = ".".repeat(35) + "N" + ".".repeat(34);
        for (int y = 5; y < 60; y += 3) if (y != 35) wide[y] = "z" + wide[y].substring(1, 20) + "z" + wide[y].substring(21);
        run(wide);
        System.out.printf("  %s  ways out on drawn maps, a wide one in %.0f ms%n", failed == 0 ? "ok  " : "FAIL",
            (System.nanoTime() - began) / 1e6);
        System.exit(failed);
    }
}
