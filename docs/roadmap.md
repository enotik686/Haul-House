# Haul House roadmap: phases 11-17 in detail

Read this before starting any phase from 11 on. CLAUDE.md has the short list and
the progress; this file says what to build, how, with which assets, and how to
check it. The owner's concept doc still wins on any conflict.

## Rules for every phase below

- **The sim stays pure and authoritative.** Everything in phases 11-12 is view
  only: it reads `CarrySim`, `MonsterSim`, `NoiseModel` and EventBus events and
  never writes back. A visual effect must never change positions, noise or
  timing, or online games and replays drift apart. `Engine.time_scale` is off
  limits online (it would slow the sim on one machine only).
- **Data, not code.** New looks, sounds, reviews, orders and monsters go into
  Resources (`.tres`) with generic scripts, same as the rest of the game.
- **Settings for comfort.** Every screen effect gets a switch in
  `SettingsManager` and the settings scene: camera shake, flashes and slow-mo,
  film grain, tilt-shift blur, and a quality preset. Defaults are on, except
  that the Low preset turns off the heavy ones.
- **Assets.**
  - Prefer CC0: Kenney, Quaternius, Poly Haven, ambientCG, Kenney audio,
    freesound with the CC0 filter.
  - CC-BY is fine with a credit line.
  - Never use NC or ND licenses, ripped or "free for personal use" assets, or
	AI-generated art without the owner's OK.
  - Every file gets a line in `resources/credits.json`.
  - Folders: `assets/models/<kit>/`, `assets/textures/`, `assets/audio/sfx|music|ambience/`,
	`assets/fonts/`.
  - Fonts must have Cyrillic.
- **Net and replay formats.** Adding a field to a mover, item or monster
  changes `MOVER_F`, `ITEM_F` or `MONSTER_F` in `NetShift` snapshots and in
  `scripts/replay.gd`. Update both, add a `version` to the replay clip, and let
  old clips fail gracefully.
- **Saves.** A new save field means a `SaveData.save_version` bump plus a step
  in `migrate()`, with a test.
- **Check every sub-phase.**
  - Headless tests must stay green.
  - Run a smoke run through MCP.
  - Take before/after screenshots with `tools/screenshot.gd`, several houses
	and `mode=local`.
  - For online changes, run `tools/net_test.gd` at latency=150.
  - Commit and push per sub-phase, and update Progress in CLAUDE.md.

## Style bible: "cartoon suburbia at night" (owner request 2026-09-30)

**Idea:** closer to *Neighbors: Suburban Warfare*: a bright, saturated,
exaggerated cartoon of a 1950s-60s American suburb (mid-century design:
pastel clapboard houses, white picket fences, trimmed lawns, googie
signs, starbursts, boomerang shapes). The house still stands on a toy plinth
cut open towards the camera. Night is a saturated indigo, never black; the
fear comes from sound, glowing eyes and silhouettes, the fun from clumsy
movers. Never gore, never gritty horror.

References:
- Neighbors: Suburban Warfare: the main one (colours, shapes, mid-century).
- Fortnite / Overwatch cartoon night: readable, colourful darkness.
- Luigi's Mansion 3: comic monsters, warm light in rooms.

**Palette** (constants in `View3D`):

| Role | Colour | Where |
|---|---|---|
| Night ambient | `#2B3A7A` | ambient, unlit rooms (dimmed, still readable: VEIL 0.72) |
| Moonlight | `#A8C8FF` | window light, yard |
| Lamp | `#FFC75A` | room lamps, lit windows |
| Dawn | `#FF8F6B` -> `#FFE6B8` | sky and sun at the end |
| Loot | `#FFE14D` | outline and shimmer of items to carry |
| Danger | `#FF4F5E` | noise ring at 80+, catch flash |
| Pastels | mint `#9EE6C0`, coral `#FF8A7A`, sky `#8CC8FF`, butter `#FFD966`, lilac `#C9A8FF`, salmon `#FFB09E`, teal `#3CC8C0` | facades, doors, fences, UI (`View3D.PASTELS`) |

**Accents:** each house one pastel facade + a contrasting roof (family: mint +
tomato, attic: butter + teal, mansion: salmon + navy); each monster one glow
colour (`MonsterData.glow_color`).

**Shapes and shading:**
- Chunky, rounded, exaggerated props; slightly oversized hands and heads.
- Thick ink outline (`View3D.INK_WIDTH` 0.02) on loot and monsters (players have none: the owner removed it);
  hard toon ramp; saturation 1.35; little grain (0.015), soft SSAO.
- No thin details that shimmer at a distance.
- UI: mid-century signage (rounded panels, starbursts, bold display font).

**Readability, in priority order:** players, loot, monsters, doors and
stairs, decor (always lower in contrast).

---

## Phase 11: Art pass

### 11.1 Palette and light
- **Environment** in `Diorama._environment()`:
  - tonemap ACES or AgX; exposure is tuned so the lamps glow and do not clip;
  - glow on, threshold ~1.0, so lamps and eyes bloom;
  - SSAO on for Medium and up;
  - ambient comes from the palette.
- **Volumetric fog** (Forward+ only): `Environment.volumetric_fog_enabled`, low
  density. The `FogVolume` in each room gets a little denser in unlit rooms.
  - The flashlight tool is a `SpotLight3D` on the character with
    `light_volumetric_fog_energy` > 0, so there is a visible beam with dust.
  - Dust is a `GPUParticles3D` with slow floating specks, one per lit room,
    active only while the room is lit.
- **Moon shafts:** each window has a `SpotLight3D` from outside that makes a
  shaft on the floor (cheap, no shadow on Low).
- **Lamps:** keep one `OmniLight3D` per room. Only lamps in rooms with players
  cast shadows, which caps the shadow count at 4.
- **Mistress:** her `light_kill_radius` makes lamps flicker (random energy dips)
  before they dim, so she is announced.
- **Quality presets** in `SettingsManager.quality` (low/medium/high):
  - Low: no volumetrics, no SSAO, no DOF, shadows 1024, no dust;
  - High: everything on.
  - Apply them in `Diorama` and on `get_viewport()`.
- **Done when:** screenshots of all three houses match the palette table, the
  flashlight beam is visible, and the Low preset keeps 60 fps in the smoke run
  with `--print-fps`.

### 11.2 Shading, outline, miniature look
- **Toon lighting:** `StandardMaterial3D.diffuse_mode = DIFFUSE_TOON` and
  `specular_mode = SPECULAR_TOON` on characters, loot and monsters. Rooms keep
  soft lighting so the contrast separates actors from sets. Put this in
  `View3D` material helpers so all views share it.
- **Outline** as an inverted hull: a `next_pass` material (unshaded, cull
  front, vertex grow along the normal 0.015-0.03).
  - Characters get it in their player colour, loot in `#FFE27A` (it replaces
    or joins the shimmer), monsters in their glow colour.
  - Only these get outlines, never walls or props.
  - Write it as one shader, `assets/shaders/outline.gdshader`, with `color`
    and `width` uniforms.
- **Tilt-shift:** `CameraAttributesPractical` on the diorama camera with DOF
  far and near blur.
  - The focus distance follows the camera target every frame, so the action is
    always sharp and the edges are blurred.
  - Keep it subtle (amount ~0.1); make it a setting.
- **Grading:** `Environment.adjustment_color_correction` with a gradient or 3D
  LUT, warmer in lamps and cooler in shadows. At dawn it shifts to the dawn
  palette, driven by the existing `dawn` value in `Diorama.update`.
- **Film grain and vignette:** one full-screen `ColorRect` shader on a
  `CanvasLayer` (`assets/shaders/screen_fx.gdshader`) with uniforms
  `grain`, `vignette`, `vignette_color` and `flash`. Phase 12 drives
  `vignette` for monster danger and `flash` for a catch.
- **Done when:** a loot item is found at a glance in a dark room screenshot,
  and the house reads as a miniature in a wide shot.

### 11.3 Characters
- Replace the primitive toy in `Character3D` with a rigged CC0 model:
  - first choice: Quaternius "Universal Animation Library" and its base
    characters, or Kenney "Animated Characters";
  - keep toy proportions (scale the head up in the import, or pick a chibi
    model).
  - Put it in `assets/models/characters/`, with a credit line.
- **Keep the public interface** of `Character3D` (`setup`, `set_outfit`,
  `outfit_ids`, `talking`, pace pips, bubble, `_apply_fade`), so House, Replay,
  Garage (`OutfitPreview`) and NetShift need no change.
- **AnimationTree:**
  - a state machine with idle, walk, run, jump, fall, land, stun, trip,
    wave, scared and the emotes from 13.4;
  - walk speed scale = `MoverState.pace` x speed;
  - carrying = an upper-body blend (`Blend2` with a bone filter on the arms
    and spine), with the arms raised to the grip height, so walking and
    carrying mix;
  - item tilt drives hand heights: IK via `SkeletonModifier3D`/`TwoBoneIK3D`,
	or pick "arms high / low" poses by the grip's y offset.
- **Outfits on the rig:**
  - hats and glasses go on a `BoneAttachment3D` on the head bone;
  - tops and bottoms are either material colour swaps on body parts (two
	colours from `CosmeticData`) or small attached meshes per `style` (hood,
	vest, overalls);
  - every existing `CosmeticData` must still show and stay distinct in the
	garage mirror.
- **Hair colour:** add a hair slot to `Outfit`.
  - Encoding "hat,glasses,top,bottom,hair" stays backwards compatible: a
	missing part means the default.
  - Needs SaveData v4 with a migrate step and a test.
  - 6 colours at price 0 go in the wardrobe.
- **Floppy falls:** on stun, trip or a hard landing, enable a
  `PhysicalBoneSimulator3D` for 0.6-1.2 s. This is local and visual only: the
  sim position does not move, and the model blends back to the animation.
- **Done when:**
  - the garage mirror shows every piece;
  - replay and online still show names and outfits;
  - screenshots show walk, carry up stairs, stun and trip.

### 11.4 Breakage
- **ItemData, new fields:**
  - `debris: StringName` (splinters, shards, fluff, water, sparks);
  - `debris_color: Color`;
  - optional `damaged_model` (a model path shown below 40% integrity).
- **Debris FX:** `Fx3D` spawns one-shot `GPUParticles3D` on impact events that
  did damage. The amount scales with the damage; particles bounce on the
  floor plane. There is one preloaded particle scene per debris kind, pooled.
- **Visible wear:** `Item3D` already tints by wear.
  - Add a crack/scratch overlay: a noise texture mask in the item shader,
	revealed as integrity drops.
  - For built models, hide or tilt one part below 40% (a leg off, the door
	ajar).
- **Aquarium:** water drips while spilling.
- **Clock:** the pendulum swings when chiming.
- **Done when:** dropping each item class shows its own debris, and a damaged
  sofa looks damaged in the results photo (13.2).

### 11.5 Living house
- **Portraits:** props with `eyes@x` get two small spheres that turn toward
  the nearest player in the room (view only).
- **Door slams:** listen to `EventBus.house_creaked`. The nearest door frame
  swings shut with a bang sound. The noise is already added by
  `NoiseModel`, so add no sim noise.
- **Cobwebs and dust:** decals or quads in room corners, more in the attic
  (`RoomData.decor` list in the layout, filled by `tools/gen_houses.gd`).
- **More props:** 6-10 per room from the Kenney Furniture Kit plus Quaternius
  "Furniture"/"Ultimate Home".
  - Props sit along the back wall and side walls, never between the camera and
	the walk line.
  - Always regenerate layouts with `tools/gen_houses.gd`, and keep the
	`test_house_scene` checks.
- **Creak points** (`HouseData` creak params, `room_centers`) show faintly
  worn floorboards, so players learn the "loud spots".
- **Plinth plaque:** a brass plate on the plinth front with the house name
  (Label3D in the accent colour, engraved font) and the shift number.
- **Done when:** a room screenshot looks lived-in, and a creak makes a door
  slam somewhere on screen.

### 11.6 Diegetic UI
- **Shift clock:** a `Label3D` or `SubViewport` screen on the van dashboard,
  plus the HUD corner clock as a fallback (the van is off screen deep in the
  house). Style: a digital alarm clock that turns red in the last 60 s.
- **Noise:** replace the bar with an old VU meter in `hud.gd`: needle rotation
  = noise, a red zone at 80+, the needle shakes on peaks. It uses the same
  `noise_changed` signal.
- **Results:** restyled as a crumpled client receipt (paper texture, stamped
  stars, handwritten totals).
  - Font: "Neucha" or "Caveat" (OFL, with Cyrillic) in `assets/fonts/`, with
	a credit line.
  - The receipt layout also carries the review from 13.5.
- **Keep it readable:** all text still goes through `tr()`, and still fits at
  1280x800 (Steam Deck).

---

## Phase 12: Cinematics and sound

A new `CameraDirector` (`scripts/view3d/camera_director.gd`, child of House)
owns the camera. `Diorama` keeps building the rig, and the director decides the
target, zoom and offsets. It listens to EventBus and never touches the sim.

### 12.1 Shift intro (5-7 s, any key skips)
1. Wide exterior shot: the house on its plinth, all windows lit.
2. The camera arcs around the front (a `Path3D` or tweened orbit).
3. The window lights go out one by one (animate `Diorama` lamps and veils).
4. A title card: house name, rule text, monster hint, with the house accent
   colour and the plaque font.
5. Back to the van and the crew, and the clock starts.

**Online:** the host sends "start" and every machine plays the intro locally.
The shift clock starts after `GameBalance.intro_seconds` on all machines.
Skipping only cuts the camera; the sim waits for the shared intro end so
everyone starts together.

Replays and drop-in joins skip the intro.

### 12.2 Dawn outro (~4 s, before the results)
- `House._finish` runs the outro before `shift_ended` opens the results.
- The sun rises (`dawn` goes to 1), the camera pulls back to the yard, and
  the delivered items stack on and in the van (their Item3D models, tied with
  straps).
- The van drives off-screen with the piano sticking out, and the end theme
  plays.
- Then the crew photo (13.2) is taken and the results open.
- **Lost shift** (everyone caught or time out with nothing): the van leaves
  empty, with a sad trombone.

### 12.3 Event camera
- **Trauma shake:** `trauma += amount / 100` on loud noise events, the offset
  is `trauma² x noise(t)`, and it decays at 1.5/s. Setting: camera shake.
- **Expensive fall:** a price x damage threshold from GameBalance triggers:
  - solo and local: a visual slow-mo on views only (Character3D, Item3D and
	Fx3D animation speeds x0.3 for 0.8 s; the sim runs on normally);
  - online: a zoom punch to the item plus a freeze-frame flash.
- **Monster near:** the vignette from 11.2 grows with the nearest awake
  monster's distance to the local player, tinted with `MonsterData.color`,
  with a heartbeat sound under 150 px.
- **Catch:** a 0.5 s cut to a close-up of the monster in its glow colour, a
  flash, then back to the spectator view that already exists.
- **Stairs:** a slight camera tilt and follow lead while carrying on stairs.

### 12.4 Sound and adaptive music
- **SoundBank Resource** (`resources/audio/sound_bank.tres`): name ->
  `Array[AudioStream]` variants, volume, pitch jitter.
  - `Sfx.play` keeps its API and uses a bank entry when there is one, else
    the synthesized fallback. That way sounds are replaced one by one.
  - Keep the rule: a sound is as loud as the noise it adds.
- **Sources:**
  - Kenney "Impact Sounds", "Interface Sounds" and "RPG Audio" (CC0);
  - freesound CC0 for creaks, doors, piano, glass, a van engine and footsteps
    on wood.
  - Every file gets a credit line.
- **Ambience:** a house tone per house (wind, clock ticking, rain on the attic
  roof), plus outdoor crickets in the yard.
- **Music:** add a `Music` bus with a volume setting.
  - Use `AudioStreamSynchronized` with 3 layers, driven by `noise_changed`
    and the monster state:
    - quiet: pads only, with creaks;
    - 70+: a bass pulse;
    - monster awake: full chase percussion.
  - Silence under noise 20 is intended.
  - Tracks: CC0 or CC-BY (OpenGameArt, freesound), or a commission later; ask
    the owner before buying.
- **Voice ducking:** music -4 dB while someone talks nearby.
- **Done when:** a recorded shift sounds different at noise 10, 75 and during
  a chase, and no synthesized placeholder is left for the core set: steps,
  thud, crash, glass, creak, door, catch, van.

### 12.5 Replay as a sports replay
- In the replay playback (`House._setup_replay`/`_play_replay`):
  - a "ПОВТОР" banner with a red REC dot;
  - a slow zoom on the highlight;
  - a title "Виновник: <name>". The culprit is the mover with the biggest
    noise or damage event in the clip; events carry `by`, and the clip needs
    `names`.
  - a Label3D arrow at the event position: "уронил шкаф здесь".
- Add these titles to the rendered video too (same scene, so free).

---

## Phase 13: Viral features

The goal is a game that makes shareable clips by itself.

### 13.1 Clip button
- **Recording:**
  - `Replay.LENGTH` becomes `GameBalance.replay_seconds` (30).
  - The recording is already sim state, not video, so it is cheap.
- **Saving:**
  - A new action `clip` (F8 / gamepad Select) saves the rolling window as a
    JSON clip to `user://clips/` with a toast "Клип сохранён".
  - A few clips are also kept automatically per shift, the best moments
    scored by an `interest` function.
  - The `interest` function is pure and tested: catch 100, item fall price x
    damage, corner drop 30, scream 20, monster dash 25.
- **Rendering:**
  - The existing `scenes/replay` Movie Maker path renders a clip.
  - Add `format=vertical`: resolution 1080x1920 and a portrait camera that
    frames the highlight tightly, centred on the highlight time.
  - Movie Maker writes AVI (MJPEG) or OGV.
  - If `ffmpeg` is on PATH, convert to mp4 (H.264) for TikTok. Otherwise keep
    AVI and show a hint.
  - Do not ship ffmpeg without the owner's OK (license).
- **Result screen:** buttons "Смотреть клип", "Сохранить видео 16:9 / 9:16",
  and "Открыть папку" (`OS.shell_show_in_file_manager`).
- **Done when:** a vertical video of a staged catch (screenshot tool with
  `noise=100@3`) plays in a normal player.

### 13.2 Crew photo at dawn
- At the end of the outro (12.2), pose everyone in front of the van: arms
  around shoulders, broken items in front, Bob sheepish.
- Render the pose in an offscreen `SubViewport` at 1920x1080 and add a frame:
  house name, date, week, money, stars, and the top award.
- Save to `user://photos/` and, when Steam is up, add it to the Steam
  screenshot library (`Steam.addScreenshotToLibrary`).
- The photo is shown on the results receipt with a "Сохранить" button.

### 13.3 Voice chat upgrade
The base (Phase 7) already works: proximity gain, room isolation, the radio
tool heard everywhere, voice noise for monsters with `voice_noise_per_sec`,
Steam Voice or Godot capture, and push-to-talk.

- **Screams draw every monster:**
  - `MonsterData.voice_scream_level` (e.g. 0.6) and `voice_scream_noise`:
	above that level, voice counts as a noise for every monster, not only the
	Fiddler. The Shadow gets the highest value because it is blind.
  - Wire this through the existing `House._voice_noise`, and add a test in
	`test_monsters`.
- **Through walls:**
  - Adjacent rooms are muffled instead of silent: `VoiceMath.proximity_gain`
	gets an `adjacent` tier (gain x `GameBalance.voice_wall_gain` ~0.35).
  - `VoiceSpeaker` lowers `attenuation_filter_cutoff_hz` to ~900 Hz for it.
  - Rooms two away stay silent.
- **Room reverb:** a `VoiceRoom` bus with `AudioEffectReverb`; the wet mix
  follows the listener's room size. Big rooms and halls echo.
- **Radio:**
  - Radio voice gets a band-pass plus a crackle.
  - A separate radio push-to-talk key (`radio_talk`, default B); talking on
    the radio also leaks near the speaker.
- **Stunned and spectating players** keep talking and hearing (check
  `VoiceService` gating).
- **Hub voice:** in the garage, when online, voices are non-positional at
  full gain; VoiceService registers speakers without a House.
- **Settings and pause menu:**
  - mic device (`AudioServer.input_device` list);
  - a mic test meter;
  - per-player volume and mute in a "Бригада" tab (by Steam id, saved in
    settings);
  - a talk icon next to names in the HUD.
- **Test:**
  - `net_test voice=1` on one PC;
  - then a real second Steam account with the owner, before Phase 16.

### 13.4 Emotes
- An `emote` action (hold T / D-pad up) opens a radial of 6:
  "Тсс!", point, wave, "Сюда!", faint, dance.
- **Sim state:** `MoverState.emote` (id) and `emote_time` go into snapshots
  (bump `MOVER_F`) and replay. They are cosmetic only; they make no noise and
  change no movement.
- Animations come from 11.3, with an icon bubble above the head.
- Bob answers some of them with a bubble ("Тсс!" makes Bob whisper a line).

### 13.5 Client reviews
- **ReviewData** `.tres` pool in `resources/reviews/`: a condition, a stars
  value, and Russian text with placeholders, wrapped in `tr()`. Conditions:
  - max item damage;
  - a named item broken;
  - catches;
  - a quiet shift (peak noise < 60);
  - everything delivered;
  - time left.
- **Picker:** pure and tested (`scripts/reviews.gd`); it picks the most
  specific matching review for a `ShiftResult`.
  - Example: "Грузчики разбили мне пианино. Одна звезда." ★☆☆☆☆
- Shown on the results receipt and on a review wall in the garage (last 10,
  saved). This feeds 14.7.

### 13.6 Streamer mode (after the demo)
- Host only. It reads Twitch chat anonymously via `WebSocketPeer` (IRC over
  WSS, no login).
- Every 90 s chat votes for one of 3 events: lights out, wake a monster, all
  items slippery, the crew swaps sides.
- Events are data (`ChatEventData`) applied by the host sim.

---

## Phase 14: Content 2

### 14.1 Carry tricks (pure sim first, with tests)
- **Stuck in doorways:**
  - `DoorData.height`, and the item's vertical extent at the door (from its
	tilt and `ItemData.height`/`length`).
  - If it does not fit, the lane step is refused with a thunk and a hint
	"Наклоните!" until the carriers change the height difference.
  - Tested in `test_lanes`.
- **Window throw:**
  - `WindowData` (lane 0, storey, x) in `HouseLayout`, sharing the look with
	`Diorama._window`.
  - Releasing a carried item near a window with forward momentum throws it
	out: it follows a ballistic path to the yard.
  - It lands on a mattress (an item with `ItemData.cushion = true` that
	someone put there) with no damage, otherwise with heavy damage and a big
	noise.
- **Rope:**
  - A rope tool (`ToolData.rope`) at a `BalconyData` point: one player lowers
	a 1-grip item slowly to the yard.
  - Quiet but slow; it needs a hand on the rope.
- **Rolling cart:** a cart let go on stairs rolls down with growing noise and
  crashes at the bottom.

### 14.2 Items (each = `.tres` + a catalog line + positions in houses)
- **Existing:** aquarium, bed, box, chair, dresser, fridge, grandfather clock,
  lamp, piano, portrait, sofa, tv, wardrobe.
- **New:**
  - **bathtub:** 2 grips, very heavy, loud steps, scrapes;
  - **chandelier:** hold E 2 s to unhook it (noise while unhooking), fragile
	crystal;
  - **grand piano:** 2 grips, the longest item, can get stuck in doors (14.1),
	top price;
  - **cursed doll:**
	- 1 grip, high price;
	- whispers on a timer: reuse the `chime_noise` interval with kind
	  `whisper`;
	- raises every monster's hearing by 20% while carried
      (`ItemData.carried_noise_mul`);
  - **cat:**
    - an item with `flee_speed`: it runs away when a mover is near, with a
      small pure `CritterSim` in `scripts/critter.gd`;
    - grab it to carry it; it meows (noise);
    - it counts as a bonus, not a stars item.
- Models: Kenney or Quaternius where they exist, otherwise the Item3D built
  shape.

### 14.3 Monsters (one generic `MonsterSim`, a new trick group per monster)
Every trick needs a fair tell and a test in `test_monsters`.

- **Mimic:**
  - It starts disguised as one of the house items
    (`MonsterData.disguise_item`), listed like loot but with a tell: it
    breathes (slow scale pulse) and blinks once every ~8 s.
  - It wakes when grabbed or on a noise peak, grabs the holder (stun, drop),
    then hunts like normal.
- **Maid:**
  - She never catches players. She walks to items that are left alone outside
    the van zone and carries them back to their start positions.
  - She is noisy (humming), so players hear her coming.
  - Pure: she uses the same carry code as Bob via `BotBrain`-like input.
- **Ghost child:**
  - In dark rooms, when a player is alone, it steals one tool from the rack or
    a player and hides it in a random room.
  - The tool glows faintly there, and it giggles (noise kind `giggle`).
  - It is scared off by a flashlight beam.
- Houses mix monsters via `HouseData.extra_monsters`; the new houses in 14.5
  pick from the pool.

### 14.4 Client orders
- **OrderData** `.tres`: text, condition (item tags, max damage, peak noise
  limit, time limit) and a bonus.
- A job board in the garage offers 3 orders per shift; one is taken.
- `ShiftResult` checks it and pays the bonus. Tested.

### 14.5 Seeded houses
- **HouseGenerator** (`scripts/house_generator.gd`, pure, seeded
  `RandomNumberGenerator`):
  - input: `ThemeData` (wallpaper sets, prop pools, room names, accent);
  - output: a `HouseLayout` with 2-3 lanes, 1-3 storeys, 8-15 rooms, stairs,
    doors, windows, props, and items by a value budget.
- **Validation:** reuse the `test_house_scene` checks at runtime (NavGraph
  reachability, items on floors, no overlaps). Retry with seed+1 if it fails.
- **Determinism:** no iteration over unordered Dictionaries while building,
  and ints from the RNG only. The host sends `seed` in "start" and clients
  generate the same house.
- **Tests:** 200 seeds generate valid houses; two runs of one seed are equal.

### 14.6 House of the day
- Seed = hash of the UTC date. It is offered in the garage with its own
  button.
- Steam leaderboard: `findOrCreateLeaderboard("daily_<yyyymmdd>")`, upload the
  money. Friends-only view in the results.

### 14.7 Company rating
- `SaveData.rating` = the average stars of the last 10 reviews (SaveData
  bump).
- Thresholds in `EconomyData` unlock better contracts: pricier houses and
  orders with bigger bonuses. The rating is shown in the garage with the
  review wall.

---

## Phase 15: Demo prep
- **Play-test telemetry:** per shift, append to `user://playtest.jsonl`:
  - drops, corner drops, catches, peak noise, money, time and pace changes;
  - which monster woke when.
  - Add `tools/playtest_report.gd` to summarise it.
- **Balance numbers to check:**
  - the pace gap before a corner drop (`slip_ratio`);
  - Bob's pace;
  - the tricks: dash speed, charm pull, statue unseen speed;
  - monster count per crew;
  - shift length (4-8 min);
  - prices and rent.
- **Performance:**
  - Target: 60 fps at 1080p Medium on an integrated GPU, and Low on the Steam
	Deck.
  - Merge static room meshes per room, use MultiMesh for repeated props, cap
	shadowed lights, check draw calls.
  - Test the Mobile renderer as a fallback.
- **Steam:**
  - invite, accept, join from the friends list, drop-in, host leaves;
  - voice across 2 accounts;
  - achievements and cloud save.
- **Steam Deck:**
  - the full flow on a gamepad only, including the wardrobe, friends window,
	emote radial and clip button;
  - UI readable at 1280x800;
  - no keyboard prompts when a pad is used.
- **Trailer:**
  - 60-90 s, cut only from real clips (13.1).
  - Shot list:
	1. the cosy house exterior;
	2. lights out;
	3. the crew lifts the sofa;
	4. a stairs fail;
	5. the monster wakes;
	6. chaos montage (the three tricks);
	7. dawn with the van leaving;
	8. the crew photo;
	9. the logo and "Wishlist".
- **Capsule art:** the key image is the dollhouse cut open, with the crew
  carrying a piano and monster eyes in the dark.
  - Sizes: main 616x353, header 460x215, small 231x87, vertical 374x448,
	library 600x900 and 3840x1240.

## Phase 15A: Make every shift a co-op story

The vertical slice is the family house with 1-4 movers. Keep the cheerful
mid-century toy suburb, but make the interior readable and the haunt dangerous.
Every new gameplay event must be telegraphed, have at least one counterplay,
and be replayable through the host-authoritative simulation.

### 15A.1 Readability first
- [x] Compact the money, dawn and noise HUD. Item progress must wrap rather
  than widen its panel; show short event messages away from the house plaque.
- [x] Keep the house plaque inside its frame even for long Russian names. Put
  the van's clock on the van, not above it. Reduce loot bloom enough to see
  the shape of the item, and distinguish movers when they overlap.
- [x] Check solo and local screenshots at 1280x720 and 1280x800 in the family
  house and mansion. Players, route, loot and threat must read at a glance.

### 15A.2 A decision at the van
- [x] With some cargo loaded, let the crew leave before dawn. Show secured
  value, uncollected value and the time left at the van; require a deliberate
  hold or crew vote so grabbing gear cannot depart by accident.
- [~] The host decides and broadcasts departure; results, orders, save,
  replay, daily score and drop-in clients agree on the outcome. Leaving early
  keeps secured cargo, while staying offers the remaining reward at a risk.
  Host/client final tally and vote state are synced; solo/local play checks
  pass. A live online latency and drop-in session remains to validate.

### 15A.3 The house fights back
- [x] A visible escalation occurs after a valuable delivery or at a noise
  milestone. Start with one house event: a warned power outage that changes
  the route or visibility until a player restores the fuse.
- [x] Add a small seeded event deck per house (blocked door, moving furniture,
  false loot) only after the first event works. Never close every route or
  trigger an event without an audio/visual warning and a countermeasure.
  Deck done (HouseEvents): outage, jammed door, moving furniture and false
  loot; each shift draws two, one at a time.
- [x] Record event state in net snapshots and clips; test solo, local, online
  latency and old replays. Event states are in snapshots ("ev") and clips;
  solo and couch checked in a window, headless tests, and online at 150 ms
  with tools/net_test.gd events=1 (client fixes the fuse, both agree).

#### 15A.3a Monster hunts and hiding
- [x] Make the first monster more dangerous in a readable way: telegraph its
  approach, then let it chase faster after it sees or hears a mover. Breaking
  line of sight must offer a real escape; a catch must follow a visible or
  audible mistake, never an unseen instant attack.
- [x] Add fixed wardrobes indoors and bushes in the yard as marked hiding
  spots. Show an interaction prompt, entry/exit animation and a clear hidden
  state. Carrying a large item blocks entry: the mover drops it first, leaving
  cargo exposed and giving the crew a reason to return.
- [x] Let a hiding spot break sight but not erase noise. A loud entry, a nearby
  crash, voice chat or repeated use can draw a searching monster. Give every
  search a warning and a short chance to react; do not make hiding an
  indefinite safe pause.
- [x] Give teammates counterplay: one mover can distract the monster or guide
  a hidden teammate out while others recover the cargo. Bob needs a simple
  solo response so the player is not stranded. Different monsters may search
  differently only after this first hunt works.
- [~] Keep hunt target, suspicion, hiding state and reveal events consistent
  between host, clients and replay. Check solo, couch co-op, online latency and
  drop-in; playtest whether hiding creates tense choices instead of waiting.
  Snapshots and clips carry them; online at 150 ms tools/net_test.gd hide=1
  (a client hides, host and client agree). Play-tests still to do.

### 15A.4 Roles, rescue and cargo stories
- [x] Give spare movers useful jobs while two carry: hold a door, light the
  stairs, distract the monster, prepare the van. Show the benefit immediately.
  Light the way (a free mate with a flashlight: no stumbling, the dark does
  not slow carriers, stairs x1.15, "💡 Свечу!"), load the van (a free mate in
  the drop frame: deliveries +10%, toast), distract (the "Сюда!" shout).
- [~] Replace a simple catch penalty with a short rescue window. Teammates can
  save a caught mover or cargo by taking a noisy risk; no one waits as a
  spectator. Scale the rescue for solo with Bob.
  Done as health (owner request 2026-09-30): catches and hard landings hurt;
  at 0 a mover is down and a teammate drags them into the drop frame at the
  van, where they come to with a third of their health (very slow regen);
  Bob drags the player in solo; the whole crew down ends the shift. Still to
  tune from play-tests.
- [x] Give a few high-value items legible handling rules (chiming on tilt,
  attracting one monster, requiring a route setup). Teach the rule at the
  object before the crew commits to lifting it.
  ItemData.rule_text on every special item (aquarium, clock, doll,
  chandelier, cat, pianos, mattress, TV) shows under the grab hint.

### 15A.5 Playtest gate
- [ ] In 3-4 player sessions, note whether the crew changes its plan after
  the event, whether all players have a job, and whether they debate leaving
  versus taking one more item. Record repeated dead time and unfair surprises.
- [ ] Keep the features that produce understandable stories. Tune the horror
  peaks and comic recovery from observed play, not from feature count.
- [ ] For hunts, record how often players hide, get found, escape, distract the
  monster and recover abandoned cargo; remove unavoidable catches and long
  stretches spent waiting in a hiding spot.

## Phase 16: Demo and store page
- The demo has one house (the family house), all modes and the clip button.
  Progress carries over to the full game.
- Store page: short description, 5+ screenshots from 11-13, trailer, tags
  (Co-op, Horror, Comedy, Physics, Online Co-Op, Proximity Voice).
- Wishlist push, Steam Next Fest, price $5-8 (the owner decides), with a
  friend-pack if Steam allows.

## Phase 17: Early Access
- Release with 4-6 houses, 5-6 monsters, seeded houses and the daily house.
- Regular updates: a new house or monster every 4-6 weeks, seasonal
  outfits.
