package kinwastes;

import java.nio.file.Path;
import java.util.Locale;
import me.zed_0xff.zombie_buddy.Exposer;
import se.krka.kahlua.vm.KahluaTable;
import zombie.Lua.LuaManager;
import zombie.ZomboidFileSystem;
import zombie.characters.IsoPlayer;
import zombie.characters.IsoZombie;
import zombie.core.Core;
import zombie.iso.IsoWorld;

/**
 * The only Java class Lua sees (global KinNative). API_VERSION grows when a method is added or changed; Lua checks it
 * once at start. Numbers are doubles. All decisions live in Lua: this is the body's remote control and nothing else.
 */
@Exposer.LuaClass
public final class KinNative {
    public static final int API_VERSION = 21;

    /** The save whose NPCs were read: nothing is written anywhere else. */
    private static Path folder;
    private static double stored;

    private KinNative() {}

    public static double apiVersion() {
        return API_VERSION;
    }

    public static String version() {
        return State.version;
    }

    public static boolean isReady() {
        return State.ready;
    }

    /** Why the start failed, or null. */
    public static String startError() {
        return State.error;
    }

    /** A new NPC body standing on a loaded, free square, or null (then lastError says why). No clothes, empty hands. */
    public static IsoPlayer spawn(double x, double y, double z, boolean female) {
        try {
            return Bridge.spawn((int) Math.floor(x), (int) Math.floor(y), (int) Math.floor(z), female);
        } catch (Throwable t) {
            Bridge.lastError = "spawn failed: " + t;
            Log.error("spawn failed", t);
            return null;
        }
    }

    public static String lastError() {
        return Bridge.lastError;
    }

    /** Take a body out of the world without a trace. */
    public static void despawn(IsoPlayer body) {
        try {
            Bridge.despawn(body);
        } catch (Throwable t) {
            Log.error("despawn failed", t);
        }
    }

    /** The whole body as something to keep, also one that has just left the world, or null (then lastError says why). */
    public static Packed pack(IsoPlayer body) {
        try {
            return Bridge.pack(body);
        } catch (Throwable t) {
            Bridge.lastError = "pack failed: " + t;
            Log.error("pack failed", t);
            return null;
        }
    }

    /** A packed body back in the world at that place, or null (then lastError says why). */
    public static IsoPlayer unpack(Packed packed, double x, double y, double z) {
        try {
            return Bridge.unpack(packed, (float) x, (float) y, (float) z);
        } catch (Throwable t) {
            Bridge.lastError = "unpack failed: " + t;
            Log.error("unpack failed", t);
            return null;
        }
    }

    private static Path saveFolder() {
        return Path.of(ZomboidFileSystem.instance.getCurrentSaveDir());
    }

    /**
     * The NPCs kept in this save: a list of tables, each with its packed body as "body"; null when there are none.
     * lastError then says what could not be read, or is null.
     */
    public static KahluaTable recall() {
        Bridge.lastError = null;
        folder = null;
        try {
            Path here = saveFolder();
            Store.Found found = Store.read(here, LuaManager.platform::newTable);
            folder = here;   // only now: a file that can be neither read nor put aside is not written over
            if (found == null) return null;
            if (!found.trouble().isEmpty()) Bridge.lastError = found.trouble();
            return found.records();
        } catch (Throwable t) {
            Bridge.lastError = "recall failed: " + t;
            Log.error("recall failed", t);
            return null;
        }
    }

    /** Write such a list into the folder of the save: "" when done, otherwise why not. */
    public static String store(KahluaTable records) {
        try {
            if (Core.getInstance().isNoSave()) return "this game is not saved at all";
            if (folder == null) return "the file of this save could not be read";
            if (!folder.equals(saveFolder())) return "another save is open";
            byte[] bytes = Store.encode(records, IsoWorld.getWorldVersion());
            Store.write(folder, bytes);
            stored = bytes.length;
            return "";
        } catch (Throwable t) {
            Log.error("store failed", t);
            return "store failed: " + t;
        }
    }

    /** How many bytes that were. */
    public static double storedBytes() {
        return stored;
    }

    public static boolean isBody(IsoPlayer body) {
        return Bridge.isBody(body);
    }

    /** Forget bodies that left the world; how many. */
    public static double sweep() {
        return Bridge.sweep();
    }

    /** Forget all bodies: another save is being loaded. */
    public static void reset() {
        Bridge.reset();
    }

    /** Hold the weapon ready. An attack needs it. */
    public static void aim(IsoPlayer body, boolean on) {
        Bridge.aim(body, on);
    }

    /** Run instead of walk along the path. */
    public static void run(IsoPlayer body, boolean on) {
        Bridge.run(body, on);
    }

    /** While running: sprint, whenever a player could. Over when the run is. */
    public static void sprint(IsoPlayer body, boolean on) {
        Bridge.sprint(body, on);
    }

    /** Step towards an angle of the world (radians, 0 is east) while aiming, still facing the enemy; below 0: stand. */
    public static void step(IsoPlayer body, double angle) {
        Bridge.step(body, angle);
    }

    /** The best direction to get away from the zombies around with so many free tiles, or -1. */
    public static double wayBack(IsoPlayer body, double tiles, double leash) {
        return Bridge.wayBack(body, tiles, leash);
    }

    /** "ready", "swinging", "recovering" or "stunned" (bitten, pushed, down: nothing can be done). */
    public static String arms(IsoPlayer body) {
        return Fight.arms(body);
    }

    /**
     * How many zombies are after the body, but for those behind a tall fence; inSight: only those it could get at.
     * Here, in standing and in around a sprinter after the body counts from as far as it comes in the time an ordinary
     * one needs for the radius.
     */
    public static double hunters(IsoPlayer body, double radius, boolean inSight) {
        return Senses.hunters(body, radius, inSight);
    }

    /**
     * The square to run to from the zombies around, or null. Run there, then ask again; if fence says so, climb first.
     * Rather towards the goal, if there is one (goalX below 0: none).
     */
    public static zombie.iso.IsoGridSquare retreat(IsoPlayer body, double leash, double goalX, double goalY) {
        return Bridge.retreat(body, leash, goalX, goalY);
    }

    /** Where to stand so that all zombies around have to come through one doorway, or null: none that is reached in time. */
    public static zombie.iso.IsoGridSquare doorway(IsoPlayer body, double leash) {
        return Bridge.doorway(body, leash);
    }

    /** Of the doorway found last: the square on the other side, where they come from. */
    public static zombie.iso.IsoGridSquare doorSide(IsoPlayer body) {
        return Bridge.doorSide(body);
    }

    /** ... whether there is another way out behind it. */
    public static boolean doorBehind(IsoPlayer body) {
        return Bridge.doorBehind(body);
    }

    /** ... and how many zombies are on this side of it already. */
    public static double through(IsoPlayer body) {
        return Bridge.through(body);
    }

    /** A square to walk to, so many tiles from all zombies and without climbing, or null. */
    public static zombie.iso.IsoGridSquare aside(IsoPlayer body, double leash, double tiles) {
        return Bridge.aside(body, leash, tiles);
    }

    /** How many zombies are after the body and held up by a tall fence. */
    public static double barred(IsoPlayer body, double radius) {
        return Senses.barred(body, radius);
    }

    /** Is there a tall fence within so many tiles on the straight line to that place? */
    public static boolean fenceTo(IsoPlayer body, double x, double y, double tiles) {
        return Senses.fenceTo(body, x, y, tiles);
    }

    /** How many zombies on their feet stand together with this one, itself included. */
    public static double company(IsoPlayer body, IsoZombie zombie, double radius) {
        return Senses.company(body, zombie, radius);
    }

    /** How many zombies on their feet are this close, whomever they want, but for those behind a tall fence. */
    public static double around(IsoPlayer body, double radius) {
        return Senses.around(body, radius);
    }

    /** How many zombies the body can see around a place. */
    public static double crowd(IsoPlayer body, double x, double y, double radius) {
        return Senses.crowd(body, x, y, radius);
    }

    /** The zombies the body knows of and would come close to on the next tiles of the way it is walking; the first on the way first. */
    public static java.util.ArrayList<IsoZombie> onTheWay(IsoPlayer body, double tiles, double radius) {
        return Senses.onTheWay(body, tiles, radius);
    }

    /** Whether others push the body aside, and it them. */
    public static void solid(IsoPlayer body, boolean on) {
        body.setSolid(on);
    }

    /** The nearest zombie that is after the body, walls or not, or null. */
    public static IsoZombie hunter(IsoPlayer body, double radius) {
        return Senses.hunter(body, radius);
    }

    /** The nearest zombie on its feet that is after the body and not behind a tall fence, or null. */
    public static IsoZombie stalker(IsoPlayer body, double radius) {
        return Senses.stalker(body, radius);
    }

    /** The nearest one lying on the ground that is after the body and will get up again, or null. */
    public static IsoZombie fallen(IsoPlayer body, double radius) {
        return Bridge.fallen(body, radius);
    }

    /** The nearest zombie that beats at a door, a window or a wall, whomever it is after, or null. */
    public static IsoZombie thumper(IsoPlayer body, double radius) {
        return Senses.thumper(body, radius);
    }

    /** How many of those that around counts are seen to sprint, whomever they are after. */
    public static double fastAround(IsoPlayer body, double radius) {
        return Senses.fastAround(body, radius);
    }

    /** The nearest zombie after the body that stands at a window it can be hit through, or null. */
    public static IsoZombie besieger(IsoPlayer body, double radius) {
        return Senses.besieger(body, radius);
    }

    /** Where to stand for that: the square on this side of the window, or null. */
    public static zombie.iso.IsoGridSquare sill(IsoPlayer body, IsoZombie zombie) {
        return Senses.sill(body, zombie);
    }

    /** The first broken glass on the floor within so many tiles of the way being walked, or null. */
    public static zombie.iso.objects.IsoBrokenGlass shardsAhead(IsoPlayer body, double tiles) {
        return Senses.shardsAhead(body, tiles);
    }

    /** The way found by the last retreat begins with a fence: "low", "tall", "window", or "" for none. */
    public static String fence(IsoPlayer body) {
        return Bridge.fence(body);
    }

    /** Climb it: "turning" (ask again), "climbing" or "refused"; "window": that is up to Lua. */
    public static String climb(IsoPlayer body) {
        return Bridge.climb(body);
    }

    /** The flight is over: the next one begins without memories of this one. */
    public static void safe(IsoPlayer body) {
        Bridge.safe(body);
    }

    /** How many zombies on their feet could get at the body. */
    public static double standing(IsoPlayer body, double radius) {
        return Senses.standing(body, radius);
    }

    /**
     * Swing at whatever is in front, in the body's next update; attackResult then says how it went.
     * how: "weapon"; "shove", a player's shove key; "stomp", the same key over one that lies at the feet.
     */
    public static void attack(IsoPlayer body, String how) {
        Bridge.attack(body, how);
    }

    /** How far the foot is from the nearest one on the ground in front, as the game measures it, or -1. Stomp below 0.6. */
    public static double stompGap(IsoPlayer body) {
        return Fight.stompGap(body);
    }

    /** Turn the body to the head of one on the ground, or to its hips; how far that is. */
    public static double faceDown(IsoPlayer body, IsoZombie zombie, boolean hips) {
        return Fight.faceDown(body, zombie, hips);
    }

    /** The direction (radians, 0 is east) in which the head of one on the ground is, or its hips. */
    public static double angleDown(IsoPlayer body, IsoZombie zombie, boolean hips) {
        return Fight.angleDown(body, zombie, hips);
    }

    /** What a blow would meet now: "head", "body", "legs", or "" for nothing. */
    public static String partInFront(IsoPlayer body, IsoZombie zombie, boolean stomp) {
        return Fight.partInFront(body, zombie, stomp);
    }

    /** The house alarm that rings closest to the body, as "x,y", or "". */
    public static String alarm(IsoPlayer body) {
        return Senses.alarm(body);
    }

    public static String attackResult(IsoPlayer body) {
        return Bridge.attackResult(body);
    }

    /** How many zombies its swings have hurt so far. */
    public static double hits(IsoPlayer body) {
        return Bridge.hits(body);
    }

    /** How many of its swings have met a zombie, shoves and harmless ones too. */
    public static double touched(IsoPlayer body) {
        return Bridge.touched(body);
    }

    /** What is left of a blow for a tired or aching body, 0 to 1. */
    public static double force(IsoPlayer body) {
        return Fight.force(body);
    }

    /** How many sprinters are after the body and not behind a tall fence; the radius counts for them as in hunters. */
    public static double sprinters(IsoPlayer body, double radius) {
        return Senses.sprinters(body, radius);
    }

    /** Is this one known to be a sprinter? As for a player: when it runs, or when all of them do in this world. */
    public static boolean isSprinter(IsoZombie zombie) {
        return zombie != null && Senses.sprints(zombie);
    }

    /** The part of all zombies that sprint in this world, 0 to 1, by its settings. */
    public static double sprinterShare() {
        return Senses.sprinterShare();
    }

    /** A look at every zombie near the player, for the book kept of them: lines about what is wrong with one, or null. */
    public static String book(IsoPlayer player) {
        return Senses.book(player);
    }

    /** What the book says so far, or null when nothing has happened since it was asked last. */
    public static String bookSum() {
        return Senses.bookSum();
    }

    /** What is left of a healthy body's running speed, 0 to 1. */
    public static double pace(IsoPlayer body) {
        return Senses.pace(body);
    }

    /** Is there a low fence between them? Blows pass over it. */
    public static boolean overFence(IsoPlayer body, IsoZombie zombie) {
        return Senses.overFence(body, zombie);
    }

    /** Whether the body is updated, drawn, solid and mortal: one line for the log. */
    public static String describe(IsoPlayer body) {
        return Bridge.describe(body);
    }

    /** Is it on its way to the ground, or up from the dead? Until it is over no blow meets it (Escape.untouchable). */
    public static boolean falling(IsoZombie zombie) {
        return Senses.falls(zombie);
    }

    /** The nearest zombie the body can see and get at (not behind a window or a tall fence), or null. */
    public static IsoZombie nearestZombie(IsoPlayer body, double radius) {
        return Senses.nearest(body, radius);
    }

    /** Let zombies see the body; how many do. Call about twice a second. */
    public static double notice(IsoPlayer body, double radius) {
        return Bridge.notice(body, radius);
    }

    /** The closest zombies, what they do and whom they want, or "". */
    public static String threats(IsoPlayer body, double radius) {
        return Senses.threats(body, radius);
    }

    /** Journal lines written by the bridge, one per call, oldest first; null when there are no more. */
    public static String takeNote(IsoPlayer body) {
        return Bridge.takeNote(body);
    }

    /** The same for warnings and errors of the bridge itself. */
    public static String takeNews() {
        return Log.take();
    }

    /** One line for the log: bodies, cost per update, calls of every patch. */
    public static String report() {
        double ms = Bridge.updates == 0 ? 0 : Bridge.nanos / 1e6 / Bridge.updates;
        return String.format(Locale.ROOT, "bodies=%d updates=%d avg=%.3f ms stuckAttacks=%d | %s",
            Bridge.bodies().size(), Bridge.updates, ms, Fight.stuckAttacks, Hooks.report());
    }

    /** Patches that should have run for a body and did not, or "" when all did. */
    public static String silentPatches() {
        return Hooks.silent();
    }
}
