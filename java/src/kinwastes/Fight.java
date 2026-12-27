package kinwastes;

import java.util.IdentityHashMap;
import java.util.Locale;
import java.util.Map;
import zombie.AttackType;
import zombie.CombatManager;
import zombie.ai.AIBrainPlayerControlVars;
import zombie.ai.states.SwipeStatePlayer;
import zombie.characters.BodyDamage.BodyPartType;
import zombie.characters.CharacterStat;
import zombie.characters.IsoPlayer;
import zombie.characters.IsoZombie;
import zombie.core.skinnedmodel.animation.AnimationPlayer;
import zombie.inventory.types.HandWeapon;
import zombie.iso.IsoCell;
import zombie.iso.IsoWorld;
import zombie.iso.Vector2;
import zombie.network.fields.hit.HitInfo;
import zombie.scripting.objects.MoodleType;

/**
 * A body's swing. The game starts and animates it for any IsoPlayer, but three steps are only done for a "local player"
 * (one in IsoPlayer.players), which a body is not: checking what the weapon hit, the swing sound, and knocking down a
 * zombie by a critical hit. They are done here with the game's own methods (42.23.0: SwipeStatePlayer
 * .OnAnimEvent_AttackCollisionCheck / PlaySwingSound, IsoZombie.hitConsequences).
 */
final class Fight {
    private static final long STUCK_ATTACK_MS = 4000;
    static long stuckAttacks;

    private Fight() {}

    static String strike(Npc n, IsoPlayer body) {
        if (!n.aim) return "not aiming";
        if (body.isAttackStarted()) return "already attacking";
        if (!body.CanAttack()) return "cannot attack now";
        if (body.getRecoilDelay() > 0 || body.getMeleeDelay() > 0) return "recovering";
        body.setDoShove(false);
        body.AttemptAttack(0f);
        if (!body.isAttackStarted()) return "refused by the game";
        n.attacks++;
        n.note("swing " + n.attacks + ": started, " + (body.isDoShove() ? "a shove" : "with the weapon")
            + (body.isAimAtFloor() ? ", at the ground" : "") + ", targets in reach " + body.getHitInfoList().size() + condition(body));
        return "started";
    }

    /** What is left of a blow for a tired or aching body: CombatManager.getDamage and getHitDamage, 1 is all of it. */
    static double force(IsoPlayer body) {
        double pain = armPain(body);
        return worn(body, MoodleType.ENDURANCE) * worn(body, MoodleType.TIRED) / (pain > 10 ? Math.min(30, pain / 10) : 1);
    }

    private static double worn(IsoPlayer body, MoodleType type) {
        return switch (body.getMoodles().getMoodleLevel(type)) {
            case 0 -> 1;
            case 1 -> 0.5;
            case 2 -> 0.2;
            case 3 -> 0.1;
            default -> 0.05;
        };
    }

    private static double armPain(IsoPlayer body) {
        double pain = 0;
        for (int i = BodyPartType.ToIndex(BodyPartType.Hand_L); i <= BodyPartType.ToIndex(BodyPartType.UpperArm_R); i++) {
            pain += body.getBodyDamage().getBodyParts().get(i).getPain();
        }
        return pain;
    }

    private static String condition(IsoPlayer body) {
        return String.format(Locale.ROOT, "; force %.2f (endurance %.2f, pain in the arms %.0f, tired %d, panic %d)", force(body),
            body.getStats().get(CharacterStat.ENDURANCE), armPain(body), body.getMoodles().getMoodleLevel(MoodleType.TIRED),
            body.getMoodles().getMoodleLevel(MoodleType.PANIC));
    }

    static boolean swinging(IsoPlayer body) {
        return body.isAttackStarted() || body.isPerformingAttackAnimation();
    }

    /** What the arms are up to; an attack asked for in any state but "ready" comes to nothing. */
    static String arms(IsoPlayer body) {
        if (swinging(body)) return "swinging";
        String state = body.getCurrentActionContextStateName();
        if (state != null && (state.startsWith("hitreaction") || state.startsWith("bumped") || state.startsWith("knockeddown")
            || state.equals("falldown") || state.equals("onground") || state.startsWith("getup"))) return "stunned";
        return !body.CanAttack() || body.getRecoilDelay() > 0 || body.getMeleeDelay() > 0 ? "recovering" : "ready";
    }

    /** The step in the body's own terms, x to its right and y ahead: IsoPlayer.updateMovementFromInput while aiming. */
    static void step(Npc n, IsoPlayer body, AIBrainPlayerControlVars vars) {
        AnimationPlayer anim = body.getAnimationPlayer();
        if (anim == null || !anim.isReady()) return;
        Vector2 v = new Vector2((float) Math.cos(n.stepAngle), (float) -Math.sin(n.stepAngle));
        v.rotate(anim.getRenderedAngle());
        vars.strafeX = v.x;
        vars.strafeY = v.y;
    }

    /** An attack whose animation never came would block every later one. */
    static void watch(Npc n, IsoPlayer body) {
        if (!body.isAttackStarted() || body.isPerformingAttackAnimation()) {
            n.attackSince = 0;
            return;
        }
        long now = System.currentTimeMillis();
        if (n.attackSince == 0) {
            n.attackSince = now;
        } else if (now - n.attackSince > STUCK_ATTACK_MS) {
            n.attackSince = 0;
            stuckAttacks++;
            n.note("PROBLEM the swing hung for " + STUCK_ATTACK_MS + " ms, body state "
                + body.getCurrentActionContextStateName() + ": reset");
            body.setAttackStarted(false);
        }
    }

    /** The moment of the swing when the weapon meets the target. */
    static void hit(Npc n, SwipeStatePlayer state, IsoPlayer body, AttackType type) {
        if (Boolean.TRUE.equals(body.get(SwipeStatePlayer.ATTACKED))) return;   // once per swing
        CombatManager combat = CombatManager.getInstance();
        HandWeapon weapon = combat.getWeapon(body);
        if (weapon == null) {
            n.note("PROBLEM swing " + n.attacks + ": the game knows no weapon for it");
            return;
        }
        Map<IsoZombie, Float> before = healthAround(body);
        combat.attackCollisionCheck(body, weapon, state, type);

        StringBuilder out = new StringBuilder();
        for (HitInfo info : body.getHitInfoList()) {
            if (!(info.getObject() instanceof IsoZombie z)) continue;
            float was = before.getOrDefault(z, z.getHealth());
            boolean hurt = z.getHealth() < was;
            if (hurt) n.landed++;
            boolean down = false;
            if (!z.isDead() && (hurt || body.isDoShove())) {
                down = body.isCriticalHit() || z.isOnFloor() || z.isAlwaysKnockedDown();
                z.setKnockedDown(down);
            }
            out.append(String.format(Locale.ROOT, " | %s health %.2f -> %.2f%s%s", Senses.id(z), was, z.getHealth(),
                z.isDead() ? " DEAD" : hurt ? "" : " (no damage)", down ? " knocked down" : ""));
        }
        if (!out.isEmpty()) n.touched++;
        n.note("swing " + n.attacks + ": " + weapon.getType() + ", " + type + (body.isCriticalHit() ? ", critical" : "")
            + (out.isEmpty() ? " | hit nothing" : out.toString()));
    }

    static void sound(IsoPlayer body, String soundId) {
        HandWeapon weapon = CombatManager.getInstance().getWeapon(body);
        if (weapon == null) return;
        String sound = soundId == null || soundId.isBlank() ? null : weapon.getSoundByID(soundId);
        if (sound == null) sound = weapon.getSwingSound();
        if (sound != null) body.playSound(sound);
    }

    private static Map<IsoZombie, Float> healthAround(IsoPlayer body) {
        Map<IsoZombie, Float> out = new IdentityHashMap<>();
        IsoCell cell = IsoWorld.instance.currentCell;
        if (cell == null) return out;
        for (IsoZombie z : cell.getZombieList()) if (Senses.distSq(z, body) < 25) out.put(z, z.getHealth());
        return out;
    }
}
