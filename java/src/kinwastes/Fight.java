package kinwastes;

import java.util.IdentityHashMap;
import java.util.Locale;
import java.util.Map;
import zombie.AttackType;
import zombie.CombatManager;
import zombie.ai.AIBrainPlayerControlVars;
import zombie.ai.states.SwipeStatePlayer;
import zombie.audio.parameters.ParameterMeleeHitSurface;
import zombie.characters.BodyDamage.BodyPartType;
import zombie.characters.CharacterStat;
import zombie.characters.IsoGameCharacter;
import zombie.characters.IsoPlayer;
import zombie.characters.IsoZombie;
import zombie.core.random.Rand;
import zombie.core.skinnedmodel.animation.AnimationPlayer;
import zombie.inventory.types.HandWeapon;
import zombie.iso.IsoCell;
import zombie.iso.IsoMovingObject;
import zombie.iso.IsoWorld;
import zombie.iso.Vector2;
import zombie.iso.Vector3;
import zombie.network.fields.hit.AttackVars;
import zombie.network.fields.hit.HitInfo;
import zombie.scripting.objects.MoodleType;

/**
 * A body's swing. The game starts and animates it for any IsoPlayer, but some steps are only done for a "local player"
 * (one in IsoPlayer.players), which a body is not: checking what the weapon hit, the sounds, and knocking down a
 * zombie by a critical hit. They are done here with the game's own methods (42.23.0: SwipeStatePlayer.enter /
 * OnAnimEvent_AttackCollisionCheck / PlaySwingSound, CombatManager.playHitSound, IsoZombie.hitConsequences).
 */
final class Fight {
    static final String SHOVE = "shove";
    static final String STOMP = "stomp";
    /** SwipeStatePlayer.enter, CombatManager.calculateAttackVars: farther away the same key is a shove. */
    private static final float STOMP_TILES = 0.6f;
    private static final long STUCK_ATTACK_MS = 4000;
    static long stuckAttacks;

    private Fight() {}

    static String strike(Npc n, IsoPlayer body, String how) {
        if (!n.aim) return "not aiming";
        if (body.isAttackStarted()) return "already attacking";
        if (!body.CanAttack()) return "cannot attack now";
        if (body.getRecoilDelay() > 0 || body.getMeleeDelay() > 0) return "recovering";
        if (STOMP.equals(how)) {
            double gap = stompGap(body);
            if (gap < 0 || gap >= STOMP_TILES) {
                n.note(String.format(Locale.ROOT, "no stomp: %s", gap < 0 ? "nobody lies in front" : "too far, " + gap));
                return "nobody under the foot";
            }
        }
        body.setDoShove(STOMP.equals(how) || SHOVE.equals(how));
        body.AttemptAttack(0f);
        if (!body.isAttackStarted()) {
            body.setDoShove(false);
            return "refused by the game";
        }
        n.attacks++;
        n.note("swing " + n.attacks + ": started, " + (STOMP.equals(how) ? "a stomp" : body.isDoShove() ? "a shove" : "with the weapon")
            + (body.isAimAtFloor() ? ", at the ground" : "") + ", targets in reach " + body.getHitInfoList().size() + condition(body));
        return "started";
    }

    /** As the game sees it when a player presses the shove key: nearest is the head, the hips or the feet; -1: nobody. */
    static double stompGap(IsoPlayer body) {
        if (swinging(body)) return -1;
        boolean was = body.isDoShove();
        body.setDoShove(true);
        try {
            CombatManager.getInstance().calculateAttackVars(body);
            AttackVars vars = body.getAttackVars();
            return vars.targetOnGround.getObject() == null ? -1 : vars.targetDistance;
        } finally {
            body.setDoShove(was);
        }
    }

    /** CombatManager.calculateHitData: what is looked for in front of the foot or the weapon, in this order, and how near. */
    private static final String HEAD = "Bip01_Head";
    private static final String HIPS = "Bip01_Spine";
    private static final String[] LEGS = { "Bip01_L_Calf", "Bip01_R_Calf", "Bip01_L_Foot", "Bip01_R_Foot" };
    private static final float[] LEGS_NEAR = { 0.13f, 0.13f, 0.23f, 0.23f };
    private static final float BODY_NEAR = 0.28f;
    private static final float FOOT_TILES = 0.3f;

    /** CombatManager.DoSwingCollisionBoneCheck: along the way the body faces, as far as the foot or the weapon reaches. */
    private static boolean meets(IsoPlayer body, IsoGameCharacter target, String bone, float near, float reach) {
        Vector3 at = CombatManager.getBoneWorldPos(target, bone, new Vector3());
        for (int i = 1; i <= 10; i++) {
            double x = body.getX() + body.getForwardDirectionX() * reach * i / 10;
            double y = body.getY() + body.getForwardDirectionY() * reach * i / 10;
            if (Math.hypot(at.x - x, at.y - y) < near) return true;
        }
        return false;
    }

    private static String part(IsoPlayer body, IsoGameCharacter target, float reach) {
        AnimationPlayer anim = target.getAnimationPlayer();
        if (anim == null || !anim.isReady()) return "";
        if (meets(body, target, HEAD, BODY_NEAR, reach)) return "head";
        if (meets(body, target, HIPS, BODY_NEAR, reach)) return "body";
        for (int i = 0; i < LEGS.length; i++) if (meets(body, target, LEGS[i], LEGS_NEAR[i], reach)) return "legs";
        return "";
    }

    private static float floorReach(HandWeapon weapon, boolean foot) {
        return foot || weapon == null ? FOOT_TILES : weapon.weaponLength + 0.5f;
    }

    static String partInFront(IsoPlayer body, IsoZombie zombie, boolean stomp) {
        return part(body, zombie, floorReach(CombatManager.getInstance().getWeapon(body), stomp));
    }

    /** The answer a player would get. */
    static CombatManager.HitData floorHit(Npc n, IsoPlayer body, HandWeapon weapon, IsoMovingObject target, CombatManager.HitData data) {
        if (!(target instanceof IsoGameCharacter character)) return data;
        String part = part(body, character, floorReach(weapon, body.isDoShove()));
        n.part = part.isEmpty() ? "nothing" : part;
        // For the head there is twice the blood; the first half is there already
        if (part.equals("head")) CombatManager.getInstance().splash(target, weapon, body);
        byte head = (byte) (part.equals("head") ? Rand.Next(0, 3) + 1 : 0);
        return new CombatManager.HitData(head, part.equals("legs"), data.isIgnoreDamage(), data.isPiercedTargetDamageReduction(),
            !part.isEmpty(), data.isMiss());
    }

    static double faceDown(IsoPlayer body, IsoZombie zombie, boolean hips) {
        Vector3 at = CombatManager.getBoneWorldPos(zombie, hips ? HIPS : HEAD, new Vector3());
        double gap = Math.hypot(at.x - body.getX(), at.y - body.getY());
        if (gap > 0.05) body.faceLocationF(at.x, at.y);
        return gap;
    }

    static double angleDown(IsoPlayer body, IsoZombie zombie, boolean hips) {
        Vector3 at = CombatManager.getBoneWorldPos(zombie, hips ? HIPS : HEAD, new Vector3());
        double angle = Math.atan2(at.y - body.getY(), at.x - body.getX());
        return angle < 0 ? angle + 2 * Math.PI : angle;
    }

    /** SwipeStatePlayer.enter has run: a shove and a stomp have their sound from there, not from the animation. */
    static void begins(IsoPlayer body) {
        if (!body.isDoShove() || body.isGrappling()) return;
        boolean stomp = body.isAimAtFloor() && body.targetOnGround != null && body.getAttackVars().targetDistance < STOMP_TILES;
        body.playSound(stomp ? "AttackStomp" : "AttackShove");
        body.setShoveStompAnim(stomp);
    }

    /** CombatManager.playHitSound is silent for an NPC that hits one on the ground: the same as it does for a player. */
    private static void floorSound(IsoPlayer body, HandWeapon weapon) {
        String sound = weapon.getHitFloorSound();
        if (sound == null || sound.isEmpty()) sound = weapon.getZombieHitSound();
        if (sound == null || sound.isEmpty()) return;
        if (weapon.getSwingSound() != null) body.getEmitter().stopSoundByName(weapon.getSwingSound());
        body.setMeleeHitSurface(ParameterMeleeHitSurface.Material.Body);
        body.getEmitter().playSoundImpl(sound, null);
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
        n.part = "";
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
        if (!out.isEmpty() && !n.part.equals("nothing")) n.touched++;
        if (!out.isEmpty() && body.isAimAtFloor() && !weapon.isRanged()) floorSound(body, weapon);
        n.note("swing " + n.attacks + ": " + weapon.getType() + ", " + type + (body.isCriticalHit() ? ", critical" : "")
            + (n.part.isEmpty() ? "" : ", met: " + n.part)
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
