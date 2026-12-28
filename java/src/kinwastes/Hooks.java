package kinwastes;

/** How often each patch did something for one of our bodies: tells in game whether ZombieBuddy applied it. */
final class Hooks {
    static long update;
    static long base;
    static long breath;
    static long controls;
    static long music;
    static long threat;
    static long input;
    static long render;
    static long swing;
    static long start;
    static long sound;
    static long sight;
    static long window;
    static long floor;
    /** Written by the pathfinding thread: one per world. */
    static volatile long path;

    private Hooks() {}

    static String report() {
        return "update=" + update + " base=" + base + " breath=" + breath + " controls=" + controls + " music=" + music
            + " threat=" + threat + " input=" + input + " render=" + render
            + " swing=" + swing + " start=" + start + " sound=" + sound + " sight=" + sight + " window=" + window + " floor=" + floor + " path=" + path;
    }

    /** The patches a living body feeds every update, that have not run although it was updated; empty when all is well. */
    static String silent() {
        if (update == 0) return "update";
        StringBuilder out = new StringBuilder();
        if (base == 0) out.append(" base");
        if (breath == 0) out.append(" breath");
        if (controls == 0) out.append(" controls");
        if (music == 0) out.append(" music");
        if (threat == 0) out.append(" threat");
        if (input == 0) out.append(" input");
        if (render == 0) out.append(" render");
        return out.toString().trim();
    }
}
