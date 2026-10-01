class_name GameBalance
extends Resource
## Global balance numbers that are not tied to one item, house or monster.
## Values are taken from the browser prototype (sim.js), px and seconds.

@export_group("World")
@export var gravity: float = 1100.0

@export_group("Movement")
@export var base_walk_speed: float = 165.0
## Pace (mouse wheel): the slowest share of full speed and one wheel step.
@export var pace_min: float = 0.3
@export var pace_step: float = 0.1
@export var accel: float = 1500.0
@export var decel: float = 2400.0
@export var jump_speed: float = 440.0
@export var jump_speed_carrying: float = 400.0

@export_group("Carry")
## Ideal spacing between hands = item length x this.
@export var grip_spacing_ratio: float = 0.84
## Hands farther than ideal x this start pulling both movers together.
@export var tension_start: float = 1.1
## Hands farther than ideal x this: the grip breaks and the item falls.
@export var tension_break: float = 2.6
## Hands farther than ideal x this: the one lagging behind loses their end,
## that corner drops and the other keeps dragging (walk in step!).
@export var slip_ratio: float = 1.45
## A dropped corner hits the floor: noise and a little damage (x fragility).
@export var corner_drop_noise: float = 7.0
## Extra spacing before a slip when a holder is remote: the host sees remote
## movers a latency + interpolation late, so a pair in step looks stretched.
@export var slip_net_slack: float = 90.0
@export var corner_drop_damage: float = 3.0
## Speed multiplier when one mover drags a 2-grip item alone.
@export var drag_speed_mul: float = 0.55
## Van gear rack: reach of a hook (feet distance) and tools one mover may carry.
@export var rack_reach: float = 24.0
@export var max_tools_per_mover: int = 4
## A pass: letting go of a 1-grip item while running at least this fast
## (px/s) throws it on at toss_speed and up at toss_lift; catch it with E.
@export var toss_min_speed: float = 120.0
@export var toss_speed: float = 280.0
@export var toss_lift: float = 260.0
## Radius in which a mover can reach a grip point.
@export var grab_radius: float = 54.0

@export_group("Departure")
## The crew can bank its loaded cargo by holding the departure key at the van.
@export var departure_radius: float = 175.0
@export var departure_height_tolerance: float = 48.0
@export var departure_hold_seconds: float = 1.8

@export_group("Health")
## Every mover's health. Monster catches (MonsterData.hp_damage) and hard
## landings hurt; at 0 the mover is down and has to be dragged by a teammate
## into the van's drop zone, where they come to with revive_share of it.
@export var max_hp: float = 100.0
@export_range(0.0, 1.0) var revive_share: float = 0.34
## Very slow: a shift heals only part of it.
@export var hp_regen_per_sec: float = 0.12
## Landing faster than this (px/s) hurts: (speed - fall_hurt_speed) x this.
@export var fall_hurt_speed: float = 620.0
@export var fall_hurt_per_speed: float = 0.14
## Carrying a downed mover on your back: reach (px), walk speed share,
## puffing noise/s (the body rides on the carrier, up and down stairs too).
@export var drag_reach: float = 55.0
@export var drag_body_speed_mul: float = 0.72
@export var drag_body_noise_per_sec: float = 1.2
## Going down is heard.
@export var down_noise: float = 8.0

@export_group("Hiding")
## Hiding spots (wardrobes, bushes; HouseLayout.hide_spots): E within this
## distance (px) with empty hands gets in, E again gets out.
@export var hide_radius: float = 45.0
## Getting in is heard: this much noise, more when you run in (up to x2) and
## more for a spot used lately (x (1 + hide_repeat_mul per use in
## hide_repeat_window seconds)); getting out a little.
@export var hide_noise: float = 3.0
@export var hide_exit_noise: float = 2.0
@export var hide_repeat_mul: float = 0.6
@export var hide_repeat_window: float = 45.0
## Nobody holds out for long: after this many seconds you burst out, loudly.
@export var hide_max_seconds: float = 20.0
@export var hide_burst_noise: float = 9.0

@export_group("Distraction")
## The "Сюда!" emote is a shout: this much noise (a voice, heard by the
## monsters) where the mover stands; a hunter turns to the one who shouts.
@export var shout_noise: float = 7.0
## Bob shouts to draw a monster off the player's hiding spot at most this often.
@export var bob_shout_cooldown: float = 12.0
## Together it is less scary: fear x together_fear_mul with a mate within
## together_radius (px, same row).
@export var together_radius: float = 150.0
@export var together_fear_mul: float = 0.5
## High five: two movers waving within high_five_radius refill their stamina
## (once per pair per high_five_cooldown seconds).
@export var high_five_radius: float = 100.0
@export var high_five_cooldown: float = 20.0
## Handing a tool over: Z next to a mate this close (px, same row) gives
## them the tool you took last (if they have room for it).
@export var give_tool_radius: float = 70.0
## A boost: jumping off a mate who shows "Подсадить" this close (px) goes
## boost_mul higher (below a wall between rooms: over furniture, over a
## monster's head).
@export var boost_radius: float = 45.0
@export var boost_mul: float = 1.4
## Share of shifts with a rarity for the trophy shelf somewhere in the house.
@export var rarity_chance: float = 0.45
## A scream into the mic (voice level 0..1 at or over scream_level) is a
## noise for the whole house, this much per second.
@export var scream_level: float = 0.6
@export var scream_noise_per_sec: float = 14.0
## The same shout at the van is the horn: this loud, from the van, at most
## once per horn_cooldown seconds (a decoy for the blind hunter).
@export var horn_noise: float = 16.0
@export var horn_cooldown: float = 20.0

@export_group("Spare-mover jobs")
## Lighting the way: a free mate with a flashlight within this distance (px)
## keeps carriers from stumbling, the dark from slowing them, and speeds the
## stairs up by this much.
@export var helper_light_radius: float = 220.0
@export var helper_light_stairs_mul: float = 1.15
## Loading: a free mate in the van's drop frame adds this share to every
## delivery (careful packing).
@export var loader_bonus: float = 0.1

@export_group("House events")
## Seconds between one house event ending and the next card of the deck arming.
@export var house_event_gap: float = 30.0

@export_group("Escalation")
## Every wake makes the house jumpier: the next monster wakes this much
## sooner (noise), down to wake_min; and every awake monster is faster by
## rage_per_wake (x chase speed) for each wake so far.
@export var wake_drop_per_wake: float = 10.0
@export var wake_min: float = 60.0
@export var rage_per_wake: float = 0.08
## Harder every week of the company: the house starts this much jumpier per
## week after the first (up to week_wake_drop_max) and monsters this much faster.
@export var week_wake_drop: float = 3.0
@export var week_wake_drop_max: float = 18.0
@export var week_rage: float = 0.03
## The final rush: this many seconds before dawn the whole house wakes (a
## warning final_rush_warning seconds earlier) and every monster rages x
## final_rush_rage. Leave with what you have, or risk one more trip.
@export var final_rush_seconds: float = 40.0
@export var final_rush_warning: float = 6.0
@export var final_rush_rage: float = 1.25

@export_group("Body")
## Hand point relative to the feet (x is mirrored by facing).
@export var hand_offset: Vector2 = Vector2(9.0, -32.0)
## Grab reach is measured from this height above the feet.
@export var reach_height: float = 30.0
## A body steps up onto a surface at most this high.
@export var step_up: float = 12.0
## A walking body sticks to a surface at most this far below its feet.
@export var snap_down: float = 14.0
## Distance from a wall to a body's feet point.
@export var body_margin: float = 10.0
## Movers do not walk through each other: bodies this wide (radius, px) push
## apart on the floor (not on stairs or deep in a doorway, not carriers of the
## same thing, not a body being carried).
@export var body_radius: float = 20.0
## Accel/decel never drop below this share when carrying heavy things.
@export var accel_min_factor: float = 0.5
## Jump height with an item never drops below this share.
@export var jump_carry_min_factor: float = 0.75
## Share of horizontal speed left per second while stunned.
@export var stun_friction: float = 0.05
## Pressing "climb" lets a mover step onto stairs within this distance of their foot.
@export var stairs_entry_radius: float = 28.0
## A body falling below the lowest floor by this much respawns.
@export var fall_limit: float = 600.0

@export_group("Carry physics")
## A 1-grip item hangs this far below the hand.
@export var one_grip_hang: float = 8.0
## Grips sit this far below the item's top edge.
@export var grip_inset: float = 10.0
## How fast tension pulls two holders together (share of excess per second x dt).
@export var tension_pull_rate: float = 1.2
## A dragged end rests this far above the floor and probes this high for it.
@export var drag_end_lift: float = 3.0
@export var drag_end_probe: float = 26.0
## Drag noise and scrape sounds only while the holder moves faster than this.
@export var drag_min_speed: float = 25.0
@export var scrape_interval: float = 0.32
## Step noise with an item only while moving faster than this.
@export var step_noise_min_speed: float = 20.0
## Landing from a jump with an item faster than this makes a loud noise.
@export var carry_land_speed: float = 520.0
@export var carry_land_noise: float = 3.0
## Jumping is noisy: the take-off, and any landing faster than land_noise_speed.
@export var jump_noise: float = 3.0
@export var land_noise_speed: float = 380.0
@export var land_noise: float = 4.0
## A released item keeps this share of the mover's velocity.
@export var release_velocity_keep: float = 0.5
@export var item_friction: float = 300.0
## Share of gravity pulling an unheld item down the stairs.
@export var stairs_slide_factor: float = 0.6
@export var item_max_slide_speed: float = 380.0
## An item sliding off the stairs faster than this hits the floor below.
@export var stairs_bottom_hit_speed: float = 90.0
@export var stairs_bottom_hit_mul: float = 1.1
@export var stairs_bottom_keep: float = 0.25
## Horizontal speed kept after a landing.
@export var landing_keep: float = 0.5
## How fast a lying item turns to match the floor slope.
@export var item_turn_rate: float = 10.0
## Free grips are highlighted within this distance.
@export var grip_hint_radius: float = 110.0

@export_group("Impacts")
## Vertical speed above which a landing is audible.
@export var impact_noise_speed: float = 220.0
## Vertical speed above which a landing damages the item.
@export var impact_damage_speed: float = 320.0
@export var impact_noise_max: float = 40.0
## Impact noise = (speed - offset) / div, capped by impact_noise_max.
@export var impact_noise_offset: float = 120.0
@export var impact_noise_div: float = 9.0
## Damage % = (speed - impact_damage_speed) / div x item fragility.
@export var impact_damage_div: float = 14.0

@export_group("Noise")
@export var noise_max: float = 100.0
## Decay per second, starts noise_decay_delay seconds after the last loud sound.
@export var noise_decay_per_sec: float = 5.0
@export var noise_decay_delay: float = 0.8
@export var stairs_step_noise_mul: float = 1.8
@export var drag_noise_per_sec: float = 5.0
@export var bump_noise: float = 9.0
## Sounds at or above this are shown as a ring in the scene.
@export var ring_min_noise: float = 8.0

@export_group("Solo")
## Helper bot in solo shifts.
@export var bot: BotData

@export_group("Voice")
## Proximity chat: full volume up to this distance, silent at voice_max_distance.
@export var voice_full_distance: float = 160.0
@export var voice_max_distance: float = 900.0
## A voice through one wall (a neighbouring room) at this share, muffled.
@export var voice_wall_gain: float = 0.35

@export_group("Fog")
@export var light_radius: float = 230.0
@export_range(0.0, 1.0) var dim_other_rooms: float = 0.9

@export_group("Stars")
## Share of the house maximum needed for 1, 2, 3 stars.
@export var star_thresholds: PackedFloat32Array = PackedFloat32Array([0.3, 0.6, 0.9])

@export_group("Cinema")
## The shift intro (fly-around, lights going out, title card). Input and the
## shift clock wait for it on every machine; skipping only cuts the camera.
@export var intro_seconds: float = 6.0
## The dawn outro before the results (the van drives off).
@export var outro_seconds: float = 4.5
## Camera shake: trauma added per point of noise of one loud sound (0..1 scale).
@export var shake_per_noise: float = 0.025
## An item hit costing at least this much money (price x damage %) is a
## "moment": slow-mo offline, a zoom punch online.
@export var moment_money: float = 60.0
## The danger vignette grows when an awake monster is closer than this (px),
## the heartbeat under heartbeat_distance.
@export var danger_distance: float = 420.0
@export var heartbeat_distance: float = 150.0
## How long the camera cuts to the monster when it catches the local player.
@export var catch_closeup_seconds: float = 0.6
## The replay window: the last seconds kept for the auto replay and the clip key.
@export var replay_seconds: float = 30.0

@export_group("Windows")
## A mover this close to a throw window (px) lets go out of it.
@export var window_radius: float = 60.0
## Let go at a window: thrown out this fast (px/s) and a little up.
@export var window_throw_speed: float = 180.0
@export var window_throw_lift: float = 150.0
## Rope: the fall speed cap going down (px/s) and the noise per second.
@export var rope_speed: float = 90.0
@export var rope_noise_per_sec: float = 0.5
## A landing on a cushion (a mattress) keeps this share of its speed.
@export var cushion_keep: float = 0.12
@export_group("Stamina and mishaps")
## Stamina (0..1) drains while holding an item: per second
## stamina_drain x load, load = (stamina_load_base - item speed_factor) / holders
## (a piano alone empties it fast, a box or a sofa for two slowly); standing
## still with it drains at stamina_still_mul. Empty hands refill it.
@export var stamina_drain: float = 0.135
@export var stamina_load_base: float = 1.15
@export var stamina_still_mul: float = 0.5
@export var stamina_regen: float = 0.2
## Full fear (a monster right there) drains stamina this many times faster.
@export var fear_stamina_mul: float = 2.5
## Out of stamina: the item slips out of the hands, a short stagger, noise.
@export var exhausted_stun: float = 1.2
@export var exhausted_noise: float = 12.0
## Tripping while carrying at full pace (chance per second, x on stairs).
@export var trip_chance: float = 0.02
@export var trip_stairs_mul: float = 3.0
## Tiled floors: with a load you slide (acceleration and braking x slick_grip)
## and trip this many times more often.
@export var slick_grip: float = 0.3
@export var slick_trip_mul: float = 2.5
@export var trip_min_pace: float = 0.95
## Only a tired mover trips (stamina below this).
@export var trip_below_stamina: float = 0.6
@export var trip_stun: float = 1.1
@export var trip_noise: float = 10.0
## Walking into a wall this fast (px/s) stubs a toe: a hop and an "ouch".
@export var stub_speed: float = 110.0
@export var stub_stun: float = 0.5
@export var stub_noise: float = 6.0
@export var stub_cooldown: float = 6.0
@export_group("Depth")
## W / S walk into the room and back (MoverState.depth, 0 = the walking line
## near the open front, 1 = the back wall) at the walk speed (CarrySim).
## The back wall: only a doorway lets you further (and through).
## W / S walk this much faster than A / D (rooms are shallow; the owner found
## the depth walk too slow at the same speed).
@export var depth_speed_mul: float = 1.3
## Share of the walk acceleration you still have in the air (steering a jump).
@export var air_control: float = 0.35
@export var depth_free_max: float = 0.95
## A jump up a flight meets its slope from below: this close (px) it still
## lands on the step instead of falling through.
@export var stairs_catch: float = 40.0
## How close to the camera (the open front of the row) you can walk.
@export var depth_min: float = -0.25
