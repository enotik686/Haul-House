class_name MoverState
extends RefCounted
## One mover (player or bot) inside CarrySim. Position is the feet point.

var id: int = 0
var pos: Vector2 = Vector2.ZERO
var vel: Vector2 = Vector2.ZERO
var prev_x: float = 0.0
## 1 = facing right, -1 = facing left.
var face: int = 1
var grounded: bool = true
## False for movers driven by the network (their state is written from
## snapshots); CarrySim then skips their input and physics.
var simulated: bool = true
## False once the player behind this mover left the session.
var present: bool = true
## Emote being shown (Character3D.EMOTES index, -1 = none): cosmetic only,
## no noise, no effect on movement; synced and replayed.
var emote: int = -1
## The emote that cups the hands for a mate's jump (Character3D.EMOTES).
const BOOST_EMOTE: int = 6

# Shift stats for the funny awards on the results screen.
var noise_made: float = 0.0
var damage_caused: float = 0.0
## Let go of a 2-grip item while a friend still held the other end.
var abandons: int = 0
var times_caught: int = 0
var hauled_value: int = 0
## A monster locked on (hunted), hiding spots used, mates dragged back to the
## van, deliveries packed as the loader.
var times_hunted: int = 0
var hides_used: int = 0
var rescues: int = 0
var loads: int = 0
## True while walking on a staircase (see WalkSurfaces for the 2.5D rule).
var on_stairs: bool = false
## Took off from a flight (the last jump): it may land on the slope from below.
var from_stairs: bool = false
## Depth lane (0 = the front row of rooms; see WalkSurfaces). lane_stamp is the
## CarrySim tick of the last lane change: of two holders in different lanes
## the one who stepped through a door last leads the other.
var lane: int = 0
var lane_stamp: int = 0
## How far into its row of rooms (0 = the walking line at the front, 1 = the
## back wall; only a doorway lets you that far). W / S move it.
var depth: float = 0.0
## Speed into the room (depth units per second, + = deeper).
var vdepth: float = 0.0
## Tool this mover brought (null = none).
var tool: ToolData = null
var item: ItemState = null
var grip: int = -1
var stun: float = 0.0
## Fear 0..1: an awake monster close by (MonsterSim.fear_of, set by the scene
## every step on every machine). Arms tire faster, the figure trembles.
var fear: float = 0.0
## In a hiding spot (Phase 15A.3a; index into CarrySim.hides, -1 = not): the
## body stays put and monsters cannot see it (sounds still carry).
var hide: int = -1
## Health (0..GameBalance.max_hp). At 0 the mover is down: out cold on the
## floor until someone drags them into the van's drop zone (CarrySim).
var hp: float = 100.0
var down: bool = false
## The downed mover this one drags by the collar (-1 = none), and who drags
## this one (-1 = nobody).
var dragging: int = -1
var dragged_by: int = -1
## Seconds spent in the current hiding spot (the host lets nobody stay forever).
var hide_time: float = 0.0
var hidden: bool:
	get:
		return hide >= 0
## 0..1: drains while holding an item, refills with empty hands (CarrySim).
var stamina: float = 1.0
## Seconds of a comic fall (trip, exhaustion): the view flops the figure.
var tumble: float = 0.0
var stub_cooldown: float = 0.0
## Which mishap the current stun is (&"trip", &"exhausted", &"stub", or empty):
## the view picks the pose. Cosmetic, local.
var mishap: StringName = &""
## Current speed multiplier from the carried item (1 when empty-handed).
var speed_mul: float = 1.0
## Walking pace chosen by the player (mouse wheel): share of the max speed.
var pace: float = 1.0
## Grounded flag last step and the fastest fall since leaving the ground: the
## host hears remote movers' jumps and landings from these.
var was_grounded: bool = true
var air_fall_speed: float = 0.0

# Input, written by the scene (or bot) before every step.
## -1..1 horizontal intent.
var move: float = 0.0
var jump: bool = false
var grab: bool = false
## Held to step onto stairs at their foot.
var climb: bool = false
## Held to step back out of a doorway towards the front (S); W (climb) at a
## doorway steps deeper in.
var back: bool = false
var _prev_climb: bool = false
var _prev_back: bool = false
var _prev_jump: bool = false
var _prev_grab: bool = false


## Edge detection for jump/grab: true only on the step the button went down.
## x = jump edge, y = grab edge.
func take_edges() -> Vector2i:
	var jump_edge: bool = jump and not _prev_jump
	var grab_edge: bool = grab and not _prev_grab
	_prev_jump = jump
	_prev_grab = grab
	return Vector2i(int(jump_edge), int(grab_edge))


func is_carrying() -> bool:
	return item != null


## Doorway intent on the step a key went down: +1 deeper (climb), -1 out
## (back), 0 none.
func take_depth_edge() -> int:
	var deeper: bool = climb and not _prev_climb
	var out: bool = back and not _prev_back
	_prev_climb = climb
	_prev_back = back
	return 1 if deeper else (-1 if out else 0)
