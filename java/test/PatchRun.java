import java.lang.classfile.ClassFile;
import java.lang.instrument.ClassFileTransformer;
import java.lang.instrument.Instrumentation;
import java.lang.reflect.Field;
import java.nio.file.Files;
import java.nio.file.Path;
import java.security.ProtectionDomain;
import java.util.List;
import java.util.Map;
import java.util.TreeMap;

/**
 * Applies our patches with ZombieBuddy's own engine outside the game, then checks the resulting game classes:
 * each calls our Bridge and passes the bytecode verifier. Started by java\check.ps1 as an agent.
 */
public final class PatchRun {
    private static final String[] TARGETS = {
        "zombie.characters.IsoPlayer", "zombie.characters.IsoGameCharacter",
        "zombie.characters.component.AIComponent", "zombie.characters.component.CharacterInputComponent",
        "zombie.iso.fboRenderChunk.FBORenderCell", "zombie.ai.states.SwipeStatePlayer", "zombie.characters.IsoZombie",
        "zombie.ai.states.OpenWindowState", "zombie.pathfind.nativeCode.PathfindNativeThread",
        "zombie.CombatManager" };
    private static final Map<String, Integer> CALLS = Map.of(
        "zombie.characters.IsoPlayer", 4, "zombie.characters.IsoGameCharacter", 1,
        "zombie.characters.component.AIComponent", 1, "zombie.characters.component.CharacterInputComponent", 1,
        "zombie.iso.fboRenderChunk.FBORenderCell", 1, "zombie.ai.states.SwipeStatePlayer", 3,
        "zombie.characters.IsoZombie", 1, "zombie.ai.states.OpenWindowState", 2,
        "zombie.pathfind.nativeCode.PathfindNativeThread", 1,
        "zombie.CombatManager", 1);
    private static Instrumentation inst;
    static volatile int swapped;

    public static void premain(String args, Instrumentation instrumentation) {
        inst = instrumentation;
        String dir = System.getProperty("overrides");
        if (dir == null) return;
        // PZ_Optimization's replacements, swapped in as classes load (the game jar is signed: no mixing on the classpath)
        Path root = Path.of(dir);
        inst.addTransformer(new ClassFileTransformer() {
            @Override
            public byte[] transform(ClassLoader l, String name, Class<?> c, ProtectionDomain d, byte[] bytes) {
                if (name == null || c != null || !java.util.Arrays.asList(TARGETS).contains(name.replace('/', '.'))) return null;
                Path file = root.resolve(name + ".class");
                try {
                    if (!Files.isRegularFile(file)) return null;
                    byte[] out = Files.readAllBytes(file);
                    swapped++;
                    return out;
                } catch (java.io.IOException e) {
                    throw new java.io.UncheckedIOException(e);
                }
            }
        }, false);
    }

    public static void main(String[] args) throws Exception {
        ClassLoader loader = PatchRun.class.getClassLoader();
        Class<?> zb = Class.forName("me.zed_0xff.zombie_buddy.Loader", false, loader);
        Field f = zb.getDeclaredField("g_instrumentation");
        f.setAccessible(true);
        f.set(null, inst);
        Class.forName("me.zed_0xff.zombie_buddy.PatchEngine", true, loader)
            .getMethod("applyPatches", String.class, ClassLoader.class).invoke(null, "kinwastes", loader);

        Map<String, byte[]> seen = new TreeMap<>();
        ClassFileTransformer spy = new ClassFileTransformer() {
            @Override
            public byte[] transform(ClassLoader l, String name, Class<?> c, ProtectionDomain d, byte[] bytes) {
                if (name != null) for (String t : TARGETS) if (name.equals(t.replace('.', '/'))) seen.put(t, bytes);
                return null;
            }
        };
        inst.addTransformer(spy, true);
        int bad = 0;
        for (String t : TARGETS) {
            Class<?> c = Class.forName(t, false, loader);
            inst.retransformClasses(c);
            byte[] bytes = seen.get(t);
            int calls = 0;
            var model = ClassFile.of().parse(bytes);
            for (var m : model.methods()) {
                var code = m.code().orElse(null);
                if (code == null) continue;
                for (var e : code) {
                    if (e instanceof java.lang.classfile.instruction.InvokeInstruction i
                        && i.owner().asInternalName().equals("kinwastes/Bridge")) calls++;
                }
            }
            List<VerifyError> errors = ClassFile.of(ClassFile.ClassHierarchyResolverOption.of(
                java.lang.classfile.ClassHierarchyResolver.ofResourceParsing(loader))).verify(bytes);
            boolean ok = calls >= CALLS.get(t) && errors.isEmpty();
            if (!ok) bad++;
            System.out.println((ok ? "  ok    " : "  FAIL  ") + t + ": " + calls + " bridge call(s), "
                + errors.size() + " verify error(s)" + (new String(bytes, java.nio.charset.StandardCharsets.ISO_8859_1).contains("pzopt/") ? ", PZ_Optimization's version" : ""));
            errors.stream().limit(3).forEach(x -> System.out.println("        " + x.getMessage()));
            if (args.length > 0) Files.write(Path.of(args[0], t + ".class"), bytes);
        }
        // Private game method the bridge calls to draw a body
        Class.forName("zombie.iso.fboRenderChunk.FBORenderCell", false, loader)
            .getDeclaredMethod("renderPlayer", int.class, Class.forName("zombie.characters.IsoPlayer", false, loader));
        System.out.println("  ok    FBORenderCell.renderPlayer(int, IsoPlayer) is there");
        Class.forName("kinwastes.Bridge", false, loader).getMethod("findPathBuffer").invoke(null);
        System.out.println("  ok    PathfindNativeThread.pathBb is there");
        Class.forName("kinwastes.Bridge", false, loader).getMethod("findAlarm").invoke(null);
        System.out.println("  ok    Alarm.x and Alarm.y are there");
        System.out.println("  classes swapped for PZ_Optimization: " + swapped);
        System.exit(bad == 0 ? 0 : 1);
    }
}
