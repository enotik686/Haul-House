class_name MonsterData
extends Resource
## One monster type. Numbers from the prototype's "shadow".

@export var id: StringName = &""
@export var display_name: String = ""

@export_group("Wake")
@export var wake_noise: float = 100.0
## Noise is set to this right after waking.
@export var noise_after_wake: float = 75.0

@export_group("Senses")
## How much of each kind of noise this monster hears (step, drag, impact, land,
## spill, chime, creak, bump, catch, voice). Missing kinds count fully.
@export var noise_multipliers: Dictionary[StringName, float] = {}
## Noise per second a talking player makes for this monster (x voice level).
## 0 = voice is not a noise (it still carries to other players).
@export var voice_noise_per_sec: float = 0.0
## Screaming (voice level at or over voice_scream_level) is a noise for every
## monster: panic draws them. Per second; the blind Shadow hears it most.
@export_range(0.0, 1.0) var voice_scream_level: float = 0.6
@export var voice_scream_noise_per_sec: float = 6.0

@export_group("Chase")
## Speed = base_speed + speed_per_noise x noise, px/s.
@export var base_speed: float = 28.0
@export var speed_per_noise: float = 0.95
## Speed multiplier while chasing a player who carries a light (flashlight).
@export var light_attraction: float = 1.0

@export_group("Catch")
@export var stun_time: float = 2.3
@export var fine: int = 25
@export var catch_noise: float = 10.0
## Health a catch takes (GameBalance.max_hp; at 0 the mover is down).
@export var hp_damage: float = 45.0
@export var recoil_time: float = 2.5
@export var attack_cooldown: float = 4.0
## A mover within this box around the monster's feet is caught.
@export var catch_reach: Vector2 = Vector2(26.0, 50.0)
## Knockback of a caught mover: x away from the monster, y up.
@export var knockback: Vector2 = Vector2(240.0, 260.0)

@export_group("Hunt")
## A hunter (Phase 15A.3a) locks on to one mover it heard or sensed and
## chases faster; breaking contact (quiet, out of sense range, hidden) for
## lose_time makes it lose them and search where it last had them. It only
## catches the mover it hunts: every catch follows a mistake it noticed.
@export var hunts: bool = false
## A sound a mover makes at least this loud (after hearing) locks it on ...
@export var hunt_hear_min: float = 3.0
## ... if the mover is within this distance (px).
@export var hunt_hear_radius: float = 900.0
## It senses (sees, smells, feels the breath of) a mover this close (px, same
## row, not hidden) without a sound; blind hunters only very close.
@export var sense_radius: float = 110.0
## Chase speed while it hunts (x the noise speed).
@export var hunt_speed_mul: float = 1.35
## A seeing hunter with nobody noticed yet prowls at this share of its speed.
@export var prowl_speed_mul: float = 0.7
## Movers feel it within this distance (px, same row): fear rises to 1 as it
## comes closer (MoverState.fear).
@export var fear_radius: float = 360.0
## Seconds without contact before it loses the mover.
@export var lose_time: float = 3.0
## While hunting it stomps this often (s): heard as it approaches.
@export var stomp_interval: float = 0.7
## Awake but with nobody noticed, it creaks the floor this often while it
## moves (s): heard through walls and ceilings before it is seen.
@export var creep_interval: float = 1.6
## Muttered lines while it searches or sniffs (Russian message ids), every
## mutter_interval seconds or so, shown as a whisper by the monster.
@export var mutters: PackedStringArray = PackedStringArray()
@export var mutter_interval: float = 5.0
## Ambush: having lost the trail and searched, it may slip into the walls
## (lurk_chance) for lurk_time seconds and come out in a room near the crew;
## emerge_warning seconds before, that room's lamp flickers and something
## scratches inside (the tell).
@export var lurks: bool = false
@export_range(0.0, 1.0) var lurk_chance: float = 0.6
@export var lurk_time: float = 7.0
@export var emerge_warning: float = 2.5
## Hiding spots break sight, not noise: a sound from a hidden mover adds
## amount x suspicion_per_noise to its spot (half for a sound near an occupied
## spot), losing the hunted mover right by a spot adds lost_suspicion. It goes
## there and sniffs for sniff_time (the warning: a snuffle, "?"); at
## suspicion_found or more it pulls whoever hides there out.
@export var suspicion_per_noise: float = 0.1
@export var lost_suspicion: float = 0.6
@export var sniff_time: float = 2.5
@export var suspicion_found: float = 1.0
## Suspicion fades by this much per second while it is not sniffing.
@export var suspicion_decay: float = 0.05

@export_group("Trick: blind hunter")
## Blind: never sees players, walks to the last sound it heard (at least
## hear_min after hearing multipliers) and dashes at dash_speed to a sound of
## dash_trigger or more. Standing still and quiet next to it is safe.
@export var blind: bool = false
@export var hear_min: float = 2.0
@export var dash_trigger: float = 6.0
@export var dash_speed: float = 330.0
## Sniffs around a spot this long before it gives up on it.
@export var search_time: float = 1.6

@export_group("Trick: charm")
## Plays a tune for charm_play_time, rests charm_rest_time. While it plays it
## stands still and every mover within charm_radius (walking distance) is
## pulled towards it: their own input counts only charm_resist.
@export var charm_radius: float = 0.0
@export var charm_pull: float = 0.55
@export_range(0.0, 1.0) var charm_resist: float = 0.35
@export var charm_play_time: float = 3.5
@export var charm_rest_time: float = 4.5

@export_group("Trick: statue")
## Moves only while nobody looks at it: a mover within look_range, roughly on
## its level and facing it, freezes it. Unseen it is unseen_speed_mul faster.
@export var freeze_when_seen: bool = false
@export var look_range: float = 520.0
@export var unseen_speed_mul: float = 1.0
## Flashlights (and every light circle) within this range fade to light_kill_scale.
@export var light_kill_radius: float = 0.0
@export var light_kill_scale: float = 0.35

@export_group("Trick: mimic")
## Waits disguised as a piece of furniture (disguise_model, a Kenney furniture
## model) until someone tries to pick it up (bitten at once) or a noise peak
## wakes it; leaving, it turns back into furniture where it stands.
@export var disguise: bool = false
@export var disguise_model: String = "cabinetBedDrawer"

@export_group("Trick: tidy")
## Never catches anyone: walks to things left lying away from where they were
## and carries them back (at least tidy_distance px off). Hums as she goes.
@export var tidy: bool = false
@export var tidy_distance: float = 150.0
@export var hum_interval: float = 4.0

@export_group("Trick: thief")
## Sneaks up on a mover alone (nobody within lonely_radius) carrying a tool and
## takes one back to the van rack instead of catching. Runs from a flashlight
## within light_fear_radius.
@export var steals_tools: bool = false
## With nothing to steal it wanders the rooms and every prank_interval s
## shoves a lying thing near it (prank_noise; 0 = never).
@export var prank_interval: float = 0.0
@export var prank_noise: float = 12.0
@export var lonely_radius: float = 380.0
@export var fears_light: bool = false
@export var light_fear_radius: float = 240.0

@export_group("Look")
@export var color: Color = Color(0.1, 0.1, 0.14)
## Eyes, trick marks and the danger vignette: one colour per monster, so a
## player knows who is near by the glow alone.
@export var glow_color: Color = Color(1.0, 0.85, 0.35)
## Russian message id: a one-line hint on the monster, shown when it wakes.
@export var trick_text: String = ""

@export_group("Leave")
## Leaves when noise stays below leave_noise for leave_time seconds.
@export var leave_noise: float = 10.0
@export var leave_time: float = 5.0

## Noise per second a player talking at `level` (0..1) makes for this monster.
func voice_noise(level: float) -> float:
	var rate: float = voice_noise_per_sec * level
	if level >= voice_scream_level:
		rate = maxf(rate, voice_scream_noise_per_sec)
	return rate

func hearing(kind: StringName) -> float:
	return noise_multipliers.get(kind, 1.0)

func chase_speed(noise: float) -> float:
	return base_speed + speed_per_noise * minf(noise, 100.0)
