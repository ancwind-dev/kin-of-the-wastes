package kinwastes;

import java.io.IOException;
import java.lang.reflect.Field;
import java.lang.reflect.Method;
import java.nio.ByteBuffer;
import java.util.ArrayList;
import java.util.Collection;
import java.util.IdentityHashMap;
import java.util.Iterator;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Set;
import java.util.concurrent.ThreadLocalRandom;

import zombie.AttackType;
import zombie.CombatManager;
import zombie.ai.AIBrainPlayerControlVars;
import zombie.ai.states.OpenWindowState;
import zombie.ai.states.SwipeStatePlayer;
import zombie.characters.IsoGameCharacter;
import zombie.characters.IsoLivingCharacter;
import zombie.characters.IsoPlayer;
import zombie.characters.IsoZombie;
import zombie.characters.SurvivorDesc;
import zombie.characters.SurvivorFactory;
import zombie.characters.component.AIComponent;
import zombie.characters.component.CharacterInputComponent;
import zombie.core.Core;
import zombie.core.skinnedmodel.population.VoiceStyle;
import zombie.core.skinnedmodel.population.VoiceStyles;
import zombie.inventory.types.HandWeapon;
import zombie.iso.IsoCamera;
import zombie.iso.IsoCell;
import zombie.iso.IsoGridSquare;
import zombie.iso.IsoMovingObject;
import zombie.iso.IsoWorld;
import zombie.iso.fboRenderChunk.FBORenderCell;
import zombie.iso.objects.IsoWindow;
import zombie.pathfind.PathFindBehavior2;
import zombie.scripting.objects.MoodleType;

/**
 * Our NPC bodies: IsoPlayer objects the game updates by itself, plus what it takes to keep them from acting as "the
 * player". Everything runs on the game's main thread. Public because the @Patch advice is copied into game classes.
 *
 * What an IsoPlayer does in its update that an NPC must not (42.23.0, IsoPlayer.updateInternal2):
 *   - makes itself IsoPlayer.instance and the camera character: put back when the update ends (exitUpdate);
 *   - touches per-player things by playerIndex (cursor, reticle): index INSIDE during the update, 0 the rest of the
 *     time, because zombies read the square's light through the target's index and only index 0 is lit;
 *   - reads the keyboard, which goes to every IsoPlayer with index 0: InputHook;
 *   - drives the music by the zombies around it: MusicHook / ThreatHook;
 *   - runs updateLOS, which sets how visible things are for the real player: skipped through the game's own "remote"
 *     check. PZ_Optimization edits updateLOS and its caller, so those two are left alone. The flag is up only from
 *     ThreatHook to BaseUpdateHook.
 *
 * What the game does only for a "local player" (one in IsoPlayer.players) and a body needs too: hits, see Fight; being
 * seen by zombies, see Senses. Both do nothing but call the game's own methods.
 *
 * And one more: the renderer skips every object whose class is exactly IsoPlayer and
 * draws only those in IsoPlayer.players, so renderBodies draws ours.
 */
public final class Bridge {
    /** The fourth split-screen slot: nobody's in single player. */
    private static final int INSIDE = 3;

    private static final Map<IsoPlayer, Npc> BODIES = new IdentityHashMap<>();

    static String lastError;
    static long updates;
    static long nanos;

    /** Bytes for the points of one way, 16 each: the game's own 3072 are too few. */
    private static final int PATH_BYTES = 65536;
    private static Field pathBuffer;
    private static boolean pathFailed;

    private static Method renderPlayer;
    private static boolean renderFailed;

    private Bridge() {}

    // ----- called by the patches: must be public, cheap for everyone who is not ours, and never throw -----

    public static void enterUpdate(IsoPlayer body) {
        if (BODIES.isEmpty()) return;
        Npc n = BODIES.get(body);
        if (n == null) return;
        Hooks.update++;
        n.savedInstance = IsoPlayer.getInstance();
        n.savedCamera = IsoCamera.getCameraCharacter();
        // With this option off a player has to hold a key to hit one that lies on the ground, and a body has no keys
        n.proneOff = !Core.getInstance().isOptionAutoProneAtk();
        if (n.proneOff) Core.getInstance().setOptionAutoProneAtk(true);
        n.inUpdate = true;
        n.updateStart = System.nanoTime();
        body.playerIndex = INSIDE;
    }

    public static void exitUpdate(IsoPlayer body) {
        if (BODIES.isEmpty()) return;
        Npc n = BODIES.get(body);
        if (n == null || !n.inUpdate) return;
        n.inUpdate = false;
        if (n.proneOff) Core.getInstance().setOptionAutoProneAtk(false);
        body.playerIndex = 0;
        body.remote = false;
        IsoPlayer.setInstance(n.savedInstance);
        if (n.savedCamera == null) IsoCamera.clearCameraCharacter();
        else IsoCamera.setCameraCharacter(n.savedCamera);
        n.savedInstance = null;
        n.savedCamera = null;
        try {
            Senses.feed(n, body);
        } catch (Throwable t) {
            Log.error("zombies around a body", t);
            n.chasers.clear();
        }
        n.updates++;
        updates++;
        nanos += System.nanoTime() - n.updateStart;
    }

    /** The pathfinding thread of a world begins: a bigger buffer for its answers. */
    public static void roomForPath(Object thread) {
        if (pathFailed) return;
        try {
            if (pathBuffer == null) pathBuffer = findPathBuffer();
            ByteBuffer old = (ByteBuffer) pathBuffer.get(thread);
            if (old.capacity() >= PATH_BYTES) return;
            pathBuffer.set(thread, ByteBuffer.allocateDirect(PATH_BYTES).order(old.order()));
            Hooks.path++;
        } catch (Throwable t) {
            pathFailed = true;
            Log.error("the buffer for long ways stays small", t);
        }
    }

    /** Not public in the game; the build check looks it up too. */
    public static Field findPathBuffer() throws ReflectiveOperationException {
        Field f = Class.forName("zombie.pathfind.nativeCode.PathfindNativeThread").getDeclaredField("pathBb");
        f.setAccessible(true);
        return f;
    }

    /** For the build check: what is read of a house alarm. */
    public static void findAlarm() throws ReflectiveOperationException {
        Senses.findAlarm("x");
        Senses.findAlarm("y");
    }

    /** Draw our bodies with the game's own method for one player (it checks screen, light and cutaways itself). */
    public static void renderBodies(FBORenderCell renderer, int playerIndex) {
        if (BODIES.isEmpty() || renderFailed) return;
        Hooks.render++;
        try {
            if (renderPlayer == null) renderPlayer = findRenderPlayer();
            for (Map.Entry<IsoPlayer, Npc> e : BODIES.entrySet()) {
                renderPlayer.invoke(renderer, playerIndex, e.getKey());
                e.getValue().draws++;
            }
        } catch (Throwable t) {
            renderFailed = true;
            Log.error("cannot draw NPCs, they stay invisible", t);
        }
    }

    /** Private in the game; the build check looks it up too, so a renamed method shows before the game is started. */
    public static Method findRenderPlayer() throws NoSuchMethodException {
        Method m = FBORenderCell.class.getDeclaredMethod("renderPlayer", int.class, IsoPlayer.class);
        m.setAccessible(true);
        return m;
    }

    /** True: skip the method, it is for real players only. */
    public static boolean skipMusic(IsoPlayer body) {
        if (BODIES.isEmpty() || !BODIES.containsKey(body)) return false;
        Hooks.music++;
        return true;
    }

    /** As skipMusic; also asks updateInternal1 to leave updateLOS out. */
    public static boolean skipThreat(IsoPlayer body) {
        if (BODIES.isEmpty()) return false;
        Npc n = BODIES.get(body);
        if (n == null) return false;
        Hooks.threat++;
        if (n.inUpdate) body.remote = true;
        return true;
    }

    /** IsoGameCharacter.update starts: updateLOS is behind us, the body is a normal one again. */
    public static void baseUpdate(IsoGameCharacter character) {
        if (BODIES.isEmpty() || !(character instanceof IsoPlayer body) || !BODIES.containsKey(body)) return;
        Hooks.base++;
        body.remote = false;
    }

    /** Breath is counted as for a player who moves as this body did in the last update; afterwards all is as before. */
    public static void breathBegins(IsoPlayer body) {
        if (BODIES.isEmpty()) return;
        Npc n = BODIES.get(body);
        if (n == null) return;
        Hooks.breath++;
        n.savedSpeed = body.currentSpeed;
        n.savedRunning = body.isRunning();
        n.savedSprinting = body.isSprinting();
        body.currentSpeed = n.moved;
        body.setRunning(n.moved == 1);
        body.setSprinting(n.moved > 1);
    }

    public static void breathEnds(IsoPlayer body) {
        if (BODIES.isEmpty()) return;
        Npc n = BODIES.get(body);
        if (n == null) return;
        body.currentSpeed = n.savedSpeed;
        body.setRunning(n.savedRunning);
        body.setSprinting(n.savedSprinting);
    }

    public static boolean keyboardAllowed(CharacterInputComponent input, boolean allowed) {
        if (!allowed || BODIES.isEmpty()) return allowed;
        IsoPlayer owner = input.tryGetECSOwnerEntityAs(IsoPlayer.class);
        if (owner == null || !BODIES.containsKey(owner)) return true;
        Hooks.input++;
        return false;
    }

    /** Right before the game copies the NPC's controls into the body: where a player's attack key would be handled. */
    public static void controls(AIComponent ai, IsoPlayer body) {
        if (BODIES.isEmpty()) return;
        Npc n = BODIES.get(body);
        if (n == null) return;
        Hooks.controls++;
        AIBrainPlayerControlVars vars = ai.getHumanControlVars();
        PathFindBehavior2 way = body.getPathFindBehavior2();
        boolean moving = body.hasPath() && way.shouldBeMoving();
        // Told to go elsewhere the game turns the body on the spot first; a player who runs turns in the stride
        if (n.run && n.ran && !n.aim && !moving && body.hasPath() && !way.stopping) moving = true;
        n.ran = n.run && moving;
        vars.aiming = n.aim;
        boolean stepping = n.stepping && n.aim && !moving && !Fight.swinging(body);
        vars.justMoved = moving || stepping;
        vars.strafeX = 0;
        vars.strafeY = 0;
        if (stepping) Fight.step(n, body, vars);
        vars.running = n.run && moving && !n.aim;
        n.moved = vars.running ? 1 : vars.justMoved ? 0.5f : 0;
        if (vars.running) gait(n, body, vars);
        if (n.wantAttack != null) {
            String how = n.wantAttack;
            n.wantAttack = null;
            n.attackResult = Fight.strike(n, body, how);
        }
        Fight.watch(n, body);
        // The game clears initiateAttack from these vars every update; a started attack has to survive until its state takes over.
        vars.initiateAttack = body.isAttackStarted();
    }

    /** Running or sprinting, as a player with Shift or Alt: the game has cleared both flags earlier in this update. */
    private static void gait(Npc n, IsoPlayer body, AIBrainPlayerControlVars vars) {
        String held = "";
        if (body.getMoodles().getMoodleLevel(MoodleType.ENDURANCE) >= 3) held = "out of breath, I can only walk";
        else if (n.sprint && !body.canSprint()) held = "I cannot sprint, too little breath or something heavy in my hands: I run";
        // A player who sprints through trees falls
        else if (n.sprint && body.isInTrees()) held = "trees: I run and do not sprint";
        if (n.sprint && held.isEmpty()) {
            body.setSprinting(true);
            vars.running = false;
            n.moved = 1.5f;
        }
        if (held.equals(n.gait)) return;
        n.gait = held;
        if (!held.isEmpty()) n.note(held);
    }

    /** What a blow at one on the ground meets; everybody else's is left as it is. */
    public static CombatManager.HitData floorHit(IsoLivingCharacter owner, HandWeapon weapon, IsoMovingObject target,
            CombatManager.HitData data) {
        Npc n = npcOf(owner);
        if (n == null || !owner.isAimAtFloor() || weapon == null || weapon.isRanged()) return data;
        Hooks.floor++;
        try {
            return Fight.floorHit(n, (IsoPlayer) owner, weapon, target, data);
        } catch (Throwable t) {
            Log.error("no telling what the blow meets", t);
            return data;
        }
    }

    /** A swing has just begun. */
    public static void swingBegins(IsoGameCharacter owner) {
        Npc n = npcOf(owner);
        if (n == null) return;
        Hooks.start++;
        try {
            Fight.begins((IsoPlayer) owner);
        } catch (Throwable t) {
            Log.error("no sound for a shove", t);
        }
    }

    /** True: ours, the hit is dealt with. */
    public static boolean swingHits(SwipeStatePlayer state, IsoGameCharacter owner, AttackType type) {
        Npc n = npcOf(owner);
        if (n == null) return false;
        Hooks.swing++;
        try {
            Fight.hit(n, state, (IsoPlayer) owner, type);
        } catch (Throwable t) {
            Log.error("a swing failed", t);
        }
        return true;
    }

    /** True: ours, the sound is played. */
    public static boolean swingSound(IsoGameCharacter owner, String soundId) {
        Npc n = npcOf(owner);
        if (n == null) return false;
        Hooks.sound++;
        try {
            if (!owner.getVariableBoolean("PlayedSwingSound")) {
                owner.setVariable("PlayedSwingSound", true);
                Fight.sound((IsoPlayer) owner, soundId);
            }
        } catch (Throwable t) {
            Log.error("no swing sound", t);
        }
        return true;
    }

    public static boolean targetVisible(IsoZombie zombie, boolean visible) {
        if (BODIES.isEmpty() || !(zombie.getTarget() instanceof IsoPlayer body) || !BODIES.containsKey(body)) return visible;
        Hooks.sight++;
        return Senses.targetVisible(zombie, body);
    }

    /** True: ours, this frame of opening a window is done: what OpenWindowState.execute does, less the player's part. */
    public static boolean holdsWindow(IsoGameCharacter owner) {
        Npc n = npcOf(owner);
        if (n == null) return false;
        Hooks.window++;
        try {
            if (!owner.getVariableBoolean("bOpenWindow")) return true;
            IsoWindow window = owner.get(OpenWindowState.WINDOW);
            if (window == null || window.getObjectIndex() == -1) owner.setVariable("bOpenWindow", false);
            else owner.faceThisObject(window);
        } catch (Throwable t) {
            Log.error("no window to open", t);
        }
        return true;
    }

    public static void windowOpened(IsoGameCharacter owner, IsoWindow window) {
        Npc n = npcOf(owner);
        if (n == null) return;
        try {
            if (window == null || window.getObjectIndex() == -1 || window.IsOpen()) return;
            window.ToggleWindow(owner);
            n.note("the window " + (window.IsOpen() ? "opens" : "should open, but the game keeps it shut"));
        } catch (Throwable t) {
            Log.error("the window did not open", t);
        }
    }

    private static Npc npcOf(IsoGameCharacter character) {
        return BODIES.isEmpty() || !(character instanceof IsoPlayer body) ? null : BODIES.get(body);
    }

    // ----- called from Lua through KinNative -----

    static IsoPlayer spawn(int x, int y, int z, boolean female) {
        lastError = null;
        if (zombie.network.GameClient.client || zombie.network.GameServer.server) return fail("single player only");
        IsoCell cell = IsoWorld.instance.currentCell;
        IsoGridSquare square = cell == null ? null : cell.getGridSquare(x, y, z);
        if (square == null) return fail("that square is not loaded");
        if (!square.isFree(false)) return fail("that square is occupied");
        SurvivorDesc desc = SurvivorFactory.CreateSurvivor(SurvivorFactory.SurvivorType.Neutral, female);
        giveVoice(desc, female);   // before the body: its constructor reads the voice
        IsoPlayer body = new IsoPlayer(cell, desc, x, y, z);   // the constructor puts it on the cell's object list
        BODIES.put(body, new Npc());
        body.setNpc(true);
        body.playerIndex = 0;
        // With -debug the option Cheat.Player.StartInvisible makes every new IsoPlayer unseen by zombies and immortal.
        body.setGhostMode(false);
        body.setGodMod(false);
        body.setCurrentSquareFromPosition();
        body.setSceneCulled(false);
        return body;
    }

    /** A descriptor speaks with a woman's voice unless told otherwise; the choice is the one of character creation. */
    private static void giveVoice(SurvivorDesc desc, boolean female) {
        desc.setVoicePrefix(female ? "VoiceFemale" : "VoiceMale");
        desc.setVoicePitch(ThreadLocalRandom.current().nextInt(-30, 31));   // the game's slider goes from -100 to 100
        if (VoiceStyles.instance == null) return;
        List<VoiceStyle> fitting = new ArrayList<>();
        for (VoiceStyle style : VoiceStyles.instance.styles) {
            // The list also holds a nameless one without any sounds
            if (style.prefix == null || style.prefix.isEmpty() || style.name == null || style.name.isEmpty()) continue;
            if (style.bodyTypeDefault == (female ? 1 : 2)) fitting.add(style);
        }
        if (fitting.isEmpty()) return;
        VoiceStyle style = fitting.get(ThreadLocalRandom.current().nextInt(fitting.size()));
        desc.setVoicePrefix(style.prefix);
        desc.setVoiceType(style.voiceType);
    }

    private static IsoPlayer fail(String why) {
        lastError = why;
        return null;
    }

    /** The body as the game itself would write a player: things, wounds, skills, needs, looks, voice, place. */
    static Packed pack(IsoPlayer body) throws IOException {
        return new Packed(Store.bytes(buffer -> body.save(buffer, false)), IsoWorld.getWorldVersion());
    }

    /** A packed body back in the world, on that spot, made the way the game makes the player of a loaded save. */
    static IsoPlayer unpack(Packed packed, float x, float y, float z) throws IOException {
        lastError = null;
        if (zombie.network.GameClient.client || zombie.network.GameServer.server) return fail("single player only");
        IsoCell cell = IsoWorld.instance.currentCell;
        if (cell == null || cell.getGridSquare((int) Math.floor(x), (int) Math.floor(y), (int) Math.floor(z)) == null) {
            return fail("that square is not loaded");
        }
        IsoPlayer before = IsoPlayer.getInstance();
        // This constructor makes a body at 0,0,0, and such a one it does not put on the cell's object list. For the
        // player IsoWorld.init does that after loading; without it the body is never updated nor drawn (0.0.21)
        IsoPlayer body = new IsoPlayer(cell);
        BODIES.put(body, new Npc());
        boolean done = false;
        try {
            body.setNpc(true);
            body.playerIndex = 0;
            IsoPlayer.setInstance(body);   // the game loads a player as "the player", and saves it so too
            ByteBuffer in = ByteBuffer.wrap(packed.bytes);
            body.load(in, packed.world, false);
            if (in.hasRemaining()) Log.warn("a body left " + in.remaining() + " of " + packed.bytes.length + " bytes unread");
            body.setPosition(x, y, z);
            body.setNextX(x);
            body.setNextY(y);
            body.setLastX(x);
            body.setLastY(y);
            body.setLastZ(z);
            body.setGhostMode(false);
            body.setGodMod(false);
            body.setAsleep(false);         // nothing but the flag is saved of its sleep: it lies down again if it is tired
            body.setSneaking(false);
            body.setCurrentSquareFromPosition();
            body.setMovingSquareNow();
            cell.addMovingObject(body);
            if (!inWorld(cell, body)) return fail("the world did not take the body");
            body.getInventory().addItemsToProcessItems();
            body.setSceneCulled(false);
            body.resetModelNextFrame();
            done = true;
            return body;
        } finally {
            IsoPlayer.setInstance(before);
            if (!done) despawn(body);
        }
    }

    static void despawn(IsoPlayer body) {
        if (BODIES.remove(body) == null) return;
        body.getInventory().removeItemsFromProcessItems();
        body.setSceneCulled(true);
        body.removeFromWorld();
        body.removeFromSquare();
    }

    /** On the lists of what the game updates, now or from the next tick on. */
    private static boolean inWorld(IsoCell cell, IsoPlayer body) {
        return cell != null && (cell.getObjectList().contains(body) || cell.getAddList().contains(body));
    }

    /** Forget bodies the game itself took out of the world (a corpse now, or an unloaded chunk). */
    static int sweep() {
        if (BODIES.isEmpty()) return 0;
        IsoCell cell = IsoWorld.instance.currentCell;
        int gone = 0;
        for (Iterator<IsoPlayer> it = BODIES.keySet().iterator(); it.hasNext(); ) {
            IsoPlayer body = it.next();
            if (inWorld(cell, body)) continue;
            it.remove();
            if (!body.isDead()) body.getInventory().removeItemsFromProcessItems();
            gone++;
        }
        return gone;
    }

    static void reset() {
        BODIES.clear();
        Senses.newLedger();
    }

    static Collection<IsoPlayer> bodies() {
        return BODIES.keySet();
    }

    static boolean isBody(IsoPlayer body) {
        return body != null && BODIES.containsKey(body);
    }

    static void aim(IsoPlayer body, boolean on) {
        Npc n = BODIES.get(body);
        if (n != null) n.aim = on;
    }

    static void run(IsoPlayer body, boolean on) {
        Npc n = BODIES.get(body);
        if (n == null) return;
        n.run = on;
        if (!on) {
            n.sprint = false;
            n.gait = "";
        }
        body.setPathfindRunning(on);
    }

    static void sprint(IsoPlayer body, boolean on) {
        Npc n = BODIES.get(body);
        if (n != null) n.sprint = on;
    }

    static void attack(IsoPlayer body, String how) {
        Npc n = BODIES.get(body);
        if (n != null) n.wantAttack = how;
    }

    static String attackResult(IsoPlayer body) {
        Npc n = BODIES.get(body);
        return n == null ? "not ours" : n.attackResult + " (" + n.attacks + " started, " + n.landed + " hit)";
    }

    static long hits(IsoPlayer body) {
        Npc n = BODIES.get(body);
        return n == null ? 0 : n.landed;
    }

    static long touched(IsoPlayer body) {
        Npc n = BODIES.get(body);
        return n == null ? 0 : n.touched;
    }

    /** Everything that decides whether the body can be seen and hurt, in one line. */
    static String describe(IsoPlayer body) {
        Npc n = BODIES.get(body);
        if (n == null) return "not ours";
        return String.format(Locale.ROOT,
            "updated=%d drawn=%d onScreen=%b alpha=%.2f->%.2f model=%b culled=%b square=%b invisible=%b god=%b",
            n.updates, n.draws, body.isOnScreen(), body.getAlpha(0), body.getTargetAlpha(0), body.hasActiveModel(),
            body.isSceneCulled(), body.getCurrentSquare() != null, body.isInvisible(), body.isGodMod());
    }

    static int notice(IsoPlayer body, double radius) {
        Npc n = BODIES.get(body);
        return n == null ? 0 : Senses.notice(n, body, radius);
    }

    /** Step with the weapon up towards an angle of the world; below 0: stand. */
    static void step(IsoPlayer body, double angle) {
        Npc n = BODIES.get(body);
        if (n == null) return;
        n.stepping = angle >= 0;
        n.stepAngle = angle;
    }

    static double wayBack(IsoPlayer body, double tiles, double leash) {
        Npc n = BODIES.get(body);
        return n == null ? -1 : Senses.wayBack(n, body, tiles, leash);
    }

    static IsoGridSquare retreat(IsoPlayer body, double leash, double goalX, double goalY) {
        Npc n = BODIES.get(body);
        return n == null ? null : Senses.retreat(n, body, leash, goalX, goalY);
    }

    static IsoGridSquare doorway(IsoPlayer body, double leash) {
        Npc n = BODIES.get(body);
        return n == null ? null : Senses.doorway(n, body, leash);
    }

    static IsoGridSquare doorSide(IsoPlayer body) {
        Npc n = BODIES.get(body);
        return n == null ? null : Senses.doorSide(n);
    }

    static boolean doorBehind(IsoPlayer body) {
        Npc n = BODIES.get(body);
        return n != null && n.door != null && n.door.behind();
    }

    static int through(IsoPlayer body) {
        Npc n = BODIES.get(body);
        return n == null ? 0 : Senses.through(n, body);
    }

    static String fence(IsoPlayer body) {
        Npc n = BODIES.get(body);
        return n == null ? "" : Fences.kind(n.fence);
    }

    static String climb(IsoPlayer body) {
        Npc n = BODIES.get(body);
        return n == null ? "refused" : Fences.climb(n, body);
    }

    static void safe(IsoPlayer body) {
        Npc n = BODIES.get(body);
        if (n == null) return;
        Fences.settle(n, body);
        n.refuge = null;
        n.fence = 0;
        n.narrow = false;
        n.badFences.clear();
        Senses.tellSpeeds(n, body);
    }

    static IsoZombie fallen(IsoPlayer body, double radius) {
        Npc n = BODIES.get(body);
        return n == null ? null : Senses.fallen(n, body, radius);
    }

    static zombie.iso.IsoGridSquare aside(IsoPlayer body, double leash, double tiles) {
        Npc n = BODIES.get(body);
        return n == null ? null : Senses.aside(n, body, leash, tiles);
    }

    /** The oldest journal line about this body, or null. */
    static String takeNote(IsoPlayer body) {
        Npc n = BODIES.get(body);
        return n == null ? null : n.notes.pollFirst();
    }
}
