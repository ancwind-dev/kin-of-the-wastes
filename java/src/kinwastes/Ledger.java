package kinwastes;

import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;

/**
 * The book kept of the zombies themselves: do they still behave as the game makes them, and do they treat an NPC as they
 * treat the player? Everything is counted twice, for those after the player and for those after an NPC, side by side.
 * What a healthy zombie never does is written down at once. It only looks on and changes nothing. No game classes, so
 * java/test/EscapeRun.java can try it.
 */
final class Ledger {
    static final int PLAYER = 0;
    static final int NPC = 1;
    static final int NOBODY = -1;

    /** No animation of a zombie lasts longer; seen in game (0.0.26): over a fence 6 s, out of a window 5 s, getting up 4.4 s. */
    private static final long LONGEST_MS = 12000;
    /** On the ground one may lie for long, but not for ever: a player sees them get up. */
    private static final long GROUND_MS = 40000;
    /** After somebody and not a step nearer for so long. */
    private static final long FROZEN_MS = 15000;
    private static final double FROZEN_TILES = 0.4;
    /** Somebody stands in front of its eyes for so long, and it does nothing. */
    private static final long BLIND_MS = 10000;
    /** Between two looks at one zombie: longer, and its speed says nothing. */
    private static final long GAP_MS = 500;
    /** Slower than this it is held up or only begins to move. */
    private static final double MOVING = 0.3;
    /** Faster than this it was put somewhere else. */
    private static final double JUMP = 8;
    private static final long FORGOTTEN_MS = 30000;
    /** So far away all at once: the game has used the same object for another zombie. */
    private static final double ANOTHER_TILES = 20;

    private static final String[] SHORT = {"attack", "hitreaction", "staggerback", "knockeddown", "getup", "climb", "falldown", "bumped", "face-target"};

    private static final class One {
        String state = "";
        long stateAt;
        long at;
        double x;
        double y;
        double stillX;
        double stillY;
        long stillAt;
        int target = NOBODY;
        long targetAt;
        long seesAt;
        double health;
        boolean asleep;
        boolean told;
        boolean stuckTold;
        String outcome = "";
    }

    private static final class Group {
        int noticed;
        double noticedAt;
        int forgot;
        double kept;
        int attacks;
        final Map<String, Integer> outcomes = new java.util.TreeMap<>();
        final double[] tiles = new double[2];
        final double[] seconds = new double[2];
    }

    private final Map<String, One> known = new HashMap<>();
    private final Group[] groups = {new Group(), new Group()};
    private int around;
    private int idle;
    int problems;
    private boolean news;

    /** One look at one zombie. key: its name in the book, and behind a # what no other one has. gap: tiles to its target; sees: somebody it should notice stands right in front of it. */
    List<String> see(String key, long now, String state, double x, double y, int target, double gap, boolean sees,
            boolean sprints, double health, boolean asleep, String outcome) {
        List<String> out = new ArrayList<>();
        String id = key.contains("#") ? key.substring(0, key.indexOf('#')) : key;
        One z = known.get(key);
        if (z == null || now - z.at > FORGOTTEN_MS || Math.hypot(x - z.x, y - z.y) > ANOTHER_TILES) {
            z = new One();
            known.put(key, z);
            z.stateAt = z.stillAt = z.at = now;
            z.stillX = z.x = x;
            z.stillY = z.y = y;
            z.health = health;
            z.asleep = asleep;
            z.state = state;
        }
        if (!state.equals(z.state)) {
            if (state.equals("attack") && target >= 0) {
                groups[target].attacks++;
                news = true;
            }
            z.state = state;
            z.stateAt = now;
            z.stuckTold = false;
            z.outcome = "";
        }
        if (state.equals("attack") && target >= 0 && !outcome.isEmpty() && !outcome.equals("start") && !outcome.equals(z.outcome)) {
            groups[target].outcomes.merge(outcome, 1, Integer::sum);
            z.outcome = outcome;
        }
        long in = now - z.stateAt;
        if (!z.stuckTold && (isShort(state) && in > LONGEST_MS || state.equals("onground") && in > GROUND_MS)) {
            z.stuckTold = true;
            out.add(problem(String.format(Locale.ROOT, "%s hangs in \"%s\" for %.0f s at %.1f,%.1f, after %s", id, state, in / 1000.0, x, y, who(target))));
        }

        double dt = (now - z.at) / 1000.0;
        if (dt > 0 && now - z.at <= GAP_MS && target >= 0 && target == z.target && isWalk(state)) {
            double tiles = Math.hypot(x - z.x, y - z.y);
            if (tiles / dt > MOVING && tiles / dt < JUMP) {
                groups[target].tiles[sprints ? 1 : 0] += tiles;
                groups[target].seconds[sprints ? 1 : 0] += dt;
                news = true;
            }
        }

        if (target != z.target) {
            if (z.target >= 0 && target == NOBODY) {
                groups[z.target].forgot++;
                groups[z.target].kept += (now - z.targetAt) / 1000.0;
            }
            if (target >= 0) {
                groups[target].noticed++;
                groups[target].noticedAt += gap;
            }
            z.target = target;
            z.targetAt = now;
            news = true;
            z.stillAt = now;
            z.told = false;
        }
        if (Math.hypot(x - z.stillX, y - z.stillY) > FROZEN_TILES || !isWalk(state) && !state.equals("idle") || target == NOBODY || gap < 1.5) {
            z.stillX = x;
            z.stillY = y;
            z.stillAt = now;
        } else if (!z.told && now - z.stillAt > FROZEN_MS) {
            z.told = true;
            out.add(problem(String.format(Locale.ROOT, "%s is after %s, %.1f tiles away, and has not moved for %.0f s: \"%s\" at %.1f,%.1f",
                id, who(target), gap, (now - z.stillAt) / 1000.0, state, x, y)));
        }

        if (!sees || target != NOBODY) z.seesAt = 0;
        else if (z.seesAt == 0) z.seesAt = now;
        else if (z.seesAt > 0 && now - z.seesAt > BLIND_MS) {
            z.seesAt = -1;
            out.add(problem(String.format(Locale.ROOT, "%s has somebody right before its eyes for %.0f s and does nothing: \"%s\" at %.1f,%.1f",
                id, BLIND_MS / 1000.0, state, x, y)));
        }

        if (health > z.health + 0.01) {
            out.add(problem(String.format(Locale.ROOT, "%s has more health than before: %.2f -> %.2f", id, z.health, health)));
        }
        if (asleep && !z.asleep) out.add(problem(id + " was switched off (useless), not by the game"));
        z.health = health;
        z.asleep = asleep;
        z.x = x;
        z.y = y;
        z.at = now;
        return out;
    }

    /** How many there are at the moment, and how many of them have nobody in mind. */
    void count(int all, int nobody) {
        around = all;
        idle = nobody;
    }

    /** What has been counted so far, one line for each side; empty when nothing has happened since the last time. */
    List<String> sum() {
        List<String> out = new ArrayList<>();
        if (!news) return out;
        news = false;
        out.add(String.format(Locale.ROOT, "%d zombies around, %d of them after nobody; %d problems so far", around, idle, problems));
        for (int i = 0; i < 2; i++) out.add("after " + (i == PLAYER ? "the player: " : "the NPCs:   ") + line(groups[i]));
        return out;
    }

    void tidy(long now) {
        known.values().removeIf(z -> now - z.at > FORGOTTEN_MS);
    }

    private String line(Group g) {
        StringBuilder out = new StringBuilder(String.format(Locale.ROOT, "%d noticed, at %s tiles; %d forgot, after %s s; sprinters %s, others %s tiles a second; %d attacks",
            g.noticed, mean(g.noticedAt, g.noticed), g.forgot, mean(g.kept, g.forgot),
            mean(g.tiles[1], g.seconds[1]), mean(g.tiles[0], g.seconds[0]), g.attacks));
        g.outcomes.forEach((what, times) -> out.append(", ").append(times).append(' ').append(what));
        return out.toString();
    }

    private static String mean(double sum, double count) {
        return count < 0.5 ? "-" : String.format(Locale.ROOT, "%.1f", sum / count);
    }

    private String problem(String text) {
        problems++;
        return "PROBLEM zombie " + text;
    }

    private static String who(int target) {
        return target == PLAYER ? "the player" : target == NPC ? "an NPC" : "nobody";
    }

    private static boolean isShort(String state) {
        for (String s : SHORT) if (state.startsWith(s)) return true;
        return false;
    }

    private static boolean isWalk(String state) {
        return state.equals("walktoward") || state.equals("pathfind") || state.equals("lunge");
    }
}
