# Haul House

Working title. Russian name: "Грузчики".
2.5D cooperative Steam game, 1-4 players (solo with a bot): a crew of movers carries furniture out of haunted houses before dawn. Noise wakes a monster.
A run ("shift") ends at dawn. Money from delivered furniture feeds permanent progression (garage, van, tools).

Full design doc (source of truth, owner edits it): https://claude.ai/code/artifact/8c962d3c-3cad-4223-b290-c8733ba4031c
Browser prototype (owner considers it bad: do NOT copy its code, layout or look; the concept doc wins on any conflict; only its numbers match the doc): https://claude.ai/artifact/DiC6tBLF3ycg1zZpfsrcz7 (sources: haulhouse/sim.js, render.js, app.js)

## Engine and code rules

- Godot 4.7.2 stable (pinned), GDScript only. The simulation is a flat side view (house pixels, depth lanes); the look is a 3D diorama over it (Forward+): a dollhouse cut open towards the camera (see the 3D view below).
- Static typing everywhere: `var noise: float`, `func add_noise(amount: float) -> void`. Use `class_name` for reusable types.
- Composition over inheritance. One generic script per behavior + a `Resource` with parameters. A new furniture item / house / monster / tool = a new `.tres` file, NOT new code.
- All balance numbers (mass, price, noise, speeds, thresholds) live in Resources / `Curve`, never hardcoded in scripts.
- Systems talk through `EventBus` autoload signals, not direct references.
- Keep the simulation pure: carry, noise and monster logic are separate scripts that do not depend on scene nodes, so they can be tested headless (like `sim.js` in the prototype).
- Host authoritative: the host simulates items and the monster, clients send only their own input/state. Never trust a client for item positions or noise.
- Comment non-obvious logic (carry tension, noise sources, fog).
- UI text: written in Russian in the code, wrapped in `tr()`; the Russian string is the message id, translations live in `locale/en.po` (English default). Code/identifiers/comments in English.

## Folder structure

```
res://
  autoloads/      EventBus, AudioBus, SteamService, NetService, SettingsManager, SaveManager, GameManager, NoiseManager, VoiceService
  scenes/         main_menu/, lobby/, garage/, house/, results/, settings/, tests/
  scripts/        carry.gd, monster.gd, bot.gd, nav_graph.gd, house.gd, ..., view3d/ (3D views), net/, ui/, voice/
  resources/
	classes/      ItemData, HouseData, MonsterData, ToolData, ShiftResult, SaveData
	items/  houses/  monsters/  tools/   (*.tres)
  assets/         sprites/, audio/, shaders/
  tests/          headless simulation tests
docs/roadmap.md   detailed plan for phases 11-17 + style bible
```

## Dependency map (what depends on what)

Autoload order matters (see `project.godot`): EventBus -> AudioBus -> SteamService -> NetService -> SettingsManager -> SaveManager -> GameManager -> NoiseManager -> VoiceService. An autoload may only call autoloads above it in `_ready()`.

- `EventBus`: signals only, depends on nothing. Everyone emits/listens here.
- `AudioBus`: bus volumes, one-shot sounds, creates the `Voice` and muted `Mic` buses. Used by SettingsManager and VoiceService.
- `SteamService`: GodotSteam 4.22.1 GDExtension (`addons/godotsteam`, win64/linux64/macOS only) reached via `Engine.get_singleton("Steam")`, no-op without Steam or in headless runs. App id = project setting `haul_house/steam/app_id` (480 Spacewar for dev). Friends-only lobbies (`create_lobby`, `join_lobby`, `invite_friends` overlay, `join_requested`, `+connect_lobby` launch arg), rich presence (`connect`, `status`), achievements (`on_shift_result`), Steam Cloud save (`on_save_written`, `read_cloud_save`). Lifecycle on EventBus `steam_*`.
- `NetService`: transport behind `host()/join()` (ENet by address) or `host_steam(lobby)/join_steam(lobby)` (SteamMultiplayerPeer), `close()`/send(to, kind, data, reliable)`, `received` signal; artificial `latency_ms`/`jitter_ms` on every received message (reliable stays ordered). Lifecycle on EventBus `net_*`.
- `SettingsManager`: `user://settings.cfg`, applies volume/locale/window/quality (shadow atlas, MSAA) via AudioBus, emits `settings_changed`; fields also `quality` (low/medium/high), `tilt_shift`, `film_grain`, `camera_shake`, `camera_flashes`. UI: `SettingsPanel` overlay (main menu, pause).
- `SaveManager`: `user://save.json` <-> `SaveData` (JSON, not a Resource, so a save cannot carry scripts; `SaveData.migrate()` handles `save_version`). `record_shift(ShiftResult)` adds money and best score.
- `GameManager`: loads `resources/balance.tres` (`GameBalance`), state MENU/SHIFT/RESULTS, `start_shift(HouseData)` switches to `HouseData.scene`, on `shift_ended` stores the result and calls SaveManager. Network: `start_net_shift(house)` (host) sends "start" with `seats` (peer ids in mover order); clients follow any "start" (also a drop-in); Steam lobby created -> `NetService.host_steam`, joined -> `join_steam`; host gone -> menu.
- `NoiseManager`: drives a pure `NoiseModel` (`scripts/noise_model.gd`: level, decay after the last loud sound, creaks from `HouseData`, `take_peak()` for the wake check). Adds every `noise_emitted`, emits `noise_changed` and `house_creaked`. `begin_shift(house, creak_points)` / `end_shift()` are called by `House`.
- `VoiceService`: proximity voice. Captures the mic (Steam Voice when Steam is up, else Godot `AudioEffectCapture` on the muted `Mic` bus -> 16 kHz mono mu-law via `VoiceMath`), voice gate or push-to-talk (V) per `SettingsManager.voice_mode` (open/ptt/off), sends unreliable "voice" packets, decodes into the registered `VoiceSpeaker` (`scripts/voice/voice_speaker.gd`, AudioStreamGenerator at the speaker's mover, own gain, `Voice` bus). `House.add_voice` is called by `NetShift` for every remote seat; `House._update_voices` sets each gain from `VoiceMath.proximity_gain` (distance `GameBalance.voice_full_distance`..`voice_max_distance`, different rooms = silence) and the talk arcs on `Character`. `test_tone_hz` replaces the mic for tests.
- Data: `GameBalance` (global numbers: gravity, walk, tension 1.1/2.6, drag 0.55, impacts, noise decay, fog, star thresholds). `HouseData` -> `MonsterData` + `Array[ItemData]` + `item_positions` + creak params + `scene`. `ItemData` (shape, grips, speed factor, carry noise, price, fragility). `ToolData` (multipliers). `ShiftResult.compute_stars()`.
- Content (Phase 8): `Catalog` (`resources/catalog.tres`: houses, tools, cosmetics in menu order; add a line there for new content) loaded by `GameManager.catalog`. Generic data-driven behaviors: `ItemData` specials (`tilt_noise_per_sec`/`tilt_damage_per_sec` = aquarium spill, `chime_noise` + interval = striking clock), noise kinds on every sound (`EventBus.noise_emitted(..., kind)`) weighted by `MonsterData.noise_multipliers` in `NoiseManager`, `MonsterData.voice_noise_per_sec`, `MonsterData.light_attraction`, `ToolData` (speed, stairs speed, step/drag noise, grip break, light radius, radio), `HouseData.rule_text` and `noise_decay_mul`. Houses: family_house (11 rooms, Shadow), collector_attic (9 rooms, steep stairs, Fiddler), mansion (14 rooms, 3 storeys, 2 staircases, Mistress).
- Houses as data (`HouseLayout` in `resources/houses/layouts/*.tres`, linked from `HouseData.layout`; written by `tools/gen_houses.gd`, re-run after editing it): `floor_y` per storey, `RoomData` (lane, storey, x0..x1, wallpaper pattern and colors, floor, lamp, window, Kenney props "model@x"), `StairData` (lane, storey, x_bottom -> x_top; the upper floor has a stairwell hole, `floor_spans`), `DoorData` (doorway between lane and lane+1). Pure helpers: `build_surfaces()`, `room_at(feet, lane)`, `room_centers()` (monster spawns, creaks), `delivery_zone()`, `spawn_point()`, `attic_point()`. `HouseData.item_positions` + `item_lanes`. All houses use `scenes/house/house.tscn` (House + Hud).
- Depth lanes: lane 0 = front row of rooms, lane 1.. deeper. `WalkSurfaces` floors/stairs/walls per lane + doors; `MoverState.lane`/`ItemState.lane`; W in a doorway steps deeper, S steps back out (`CarrySim._step_doorway`); a carrying crew goes through together (`set_lane`, a remote partner leads via `lane_stamp`); `NavGraph` has door edges and returns `depth`; monsters, Bob, net snapshots and replay carry lanes.
- Progression (Phase 9): `Company` (`scripts/company.gd`, pure, over `SaveData` + `Catalog.economy` = `EconomyData`): the week and rent, `house_unlocked`, tool copies (`buy_tool` up to `max_tool_copies`, `load_tool`/`unload_tool` into the van, `van_slots` = `van_base_slots` + `van_slots_per_level` x van level, `van_tools()`), `buy_van_upgrade`, outfit pieces (`buy_or_wear(piece, second)`, `cosmetics_for(slot)`, price 0 = starter). `SaveData` v3 (v1 -> v2 -> v3: cap -> outfit hat). Garage hub `scenes/garage`: cash, week, job, gear shop and van, wardrobe with a 3D mirror (`OutfitPreview`), online crew.
- Gear from the van: `GameManager.van_tool_ids` (the company van, or the host's in "start") hang on a `ToolRack` (`scripts/tool_rack.gd`, pure) behind the van; grab with empty hands and no grip near takes or hangs back the hook's tool, at most `GameBalance.max_tools_per_mover` (4); `MoverState.tool` = `ToolData.combine` of taken tools (`CarrySim.request_gear`, idempotent `gear_request` from clients; snapshots carry hook holders).
- Outfits: `CosmeticData` = one piece (slot hat/glasses/top/bottom/look, `style`, two colors, `player_tint`), 6 per slot (12 looks = Kenney figures); `Outfit` (pure) slot -> id, encoded "hat,glasses,top,bottom,look" for save and net ("outfit" message, snapshot `outfits`); `SaveData.outfit` (+ `outfit_p2`); Bob wears `BotData.outfit`.
- Game modes (`GameManager.mode`): SOLO (with Bob), LOCAL (two on one screen: `p1_*` WASD/pad 0 and `p2_*` arrows, right Ctrl, Enter/pad 1 actions, shared zooming camera, no Bob), ONLINE (Steam only, 1-4, friends-only lobby opened by `start_online`; the garage is the online hub; `FriendsWindow` invites friends one by one, `InvitePopup` shows incoming Steam invites anywhere, "Join game" via rich presence; guests wait in the hub; the host brings everyone back with "hub"). No direct IP connection in the UI (ENet stays for `tools/net_test.gd`).
- Pace (mouse wheel, R/F, -/=, LB/RB): `MoverState.pace` pace_min..1 scales walking; carrying together the tension pull is gentle, so past `slip_ratio` x ideal spacing the carrier behind drops their corner (`corner_drop`: noise, damage) and the other drags on (`slip_net_slack` allows for net lag). Bob always walks at `BotData.pace`. Jumps are noisy (take-off, hard landings; the host hears remote jumps).
- Monsters: several per house (`HouseData.monsters_for(crew)`: `monster` + `extra_monsters`, `monster_count`, +1 at `crowd_players`, max `max_monsters`); each noise peak wakes the next sleeping one. Tricks from `MonsterData` in one generic `MonsterSim`: blind hunter (Shadow: `hear()` sound positions, dashes to loud ones), charm (Fiddler: plays a tune, movers near walk to him; `apply_charm` on every machine for its own movers), statue (Mistress: frozen while faced, fast unseen, dims lights).
- `scenes/main_menu` (main scene): Solo with Bob, Two on one screen, Online (Steam), Credits (`scenes/credits`, from `resources/credits.json`: every third-party asset gets a line there; exports must include `*.json`), Quit.
- Pure sim (no nodes, tested headless): `WalkSurfaces` (floors, stairs, walls and doors per depth lane; stairs stand along the back wall: seen only when allowed) <- `MoverState`, `ItemState` <- `CarrySim` (`scripts/carry.gd`: walk, grab, tilt, tension, drag, fall, impacts, delivery; writes `events`, reads `GameBalance` + `ItemData`).
- Monster (pure): `NavGraph` (`scripts/nav_graph.gd`, paths over floors, stairs and doorways from `WalkSurfaces`, also for Bob) <- `MonsterSim` (`scripts/monster.gd`, `MonsterData`: wake at the room point farthest from the players, chase speed by noise, catch = stun/drop/fine, recoil, cooldown, leave after quiet; walks via `CarrySim.walk_body`). `House` wakes it when `NoiseModel.take_peak()` reaches `MonsterData.wake_noise`, then sets noise to `noise_after_wake`.
- Bob (pure): `BotBrain` (`scripts/bot.gd`, `BotData` in `resources/bots/bob.tres`, linked from `GameBalance.bot`) writes input into its own `MoverState` in `CarrySim`: takes the free end when the player lifts a 2-grip item, keeps spacing along floor/stairs (`hold_spot`), walks via `NavGraph`, releases after the player, trips (+noise), `summon()` on Q. `House` spawns him when `GameBalance.bot` is set.
- Results: `House._finish` builds `ShiftResult` (money, stars, per-item list, stats) -> `EventBus.shift_ended` -> `GameManager` stores it, `SaveManager.record_shift` adds money and sets `new_best` -> after 1.6 s `GameManager.show_results()` opens `scenes/results` (earnings, stars, damage list, stats, Again / Menu).
- 3D view (`scripts/view3d/`): `View3D` (x -> x * 0.007, y -> -y * 0.007, lane -> depth z; materials), `Diorama` (builds the house from the layout: rooms with the `wallpaper.gdshader` patterns, Poly Haven floors, doorways, windows with moonlight, lamps, Kenney props, staircases, roof, the yard with Kenney nature and the van, `night_sky.gdshader` with dawn, a wooden plinth; the fog of war = lamp + black veil per room, lit while someone is inside; the cutaway fades the rows in front of the camera's lane; the camera), `Character3D` (toy figure from primitives with every outfit piece, walk/carry/jump/stun animation, name, pace pips, bubble), `Item3D` (Kenney model or a built one fitted to length x height, lifted in the hands, wear tint, loot shimmer), `Monster3D` (per monster, eyes seen through the dark, trick marks), `Rack3D`, `Fx3D` (noise rings, popups). Views get `diorama` for the cutaway fade. Sounds are `AudioStreamPlayer3D` (`Sfx.play`, `VoiceSpeaker`). Assets: `assets/models/furniture|vehicles|nature` (Kenney, CC0), `assets/textures` (Poly Haven, CC0).
- `House` (`scripts/house.gd`, root of `scenes/house/house.tscn`): builds the surfaces from the layout and the Diorama, spawns items, movers (seats), Bob, monsters, the rack and hints; feeds input to `CarrySim`, turns `events` into EventBus signals, sounds and effects (`_noise` also feeds `MonsterSim.hear` and rings), runs the shift clock, emits `shift_ended`.
- Controls (InputMap in project.godot): move_left/right A D, climb W (stair foot; in a doorway = deeper), back S (doorway = out), jump Space, grab E, call_bot Q, pace wheel/R F, pause Esc; gamepad too; `p1_*`/`p2_*` sets for two on one screen.
- Network (Phase 5, host authoritative): `NetShift` (`scripts/net/net_shift.gd`, child of `House` when online). Host simulates items, monster, noise, money, clock and sends snapshots 30/s + reliable events; clients move their own mover locally, send only its state and explicit grab/release requests (`CarrySim.request_grab`, idempotent). `CarrySim.authority=false` on clients: no noise/damage/delivery, only poses items held by a local mover. Remote movers/items go through `SnapshotBuffer` (`scripts/net/snapshot_buffer.gd`, 100 ms interpolation delay). The host computes remote step noise itself. `House` applies net state before reading input (a grant and a click in one frame must agree). Snapshots also carry lanes, pace, rack holders, outfits and every monster (state, mood, lane).
- Drop-in: host `NetShift` seats a peer that joins mid-shift (`House.add_seat`), sends it "start" with the seat list; snapshots carry `seats` and per-mover `present`; a leaver drops their item and disappears (`MoverState.present`, skipped by monster and fog).
- `tools/steam_check.gd`: Steam init + lobby + SteamMultiplayerPeer host + cloud round trip (needs Steam client, windowed). Joining a Steam lobby needs a second Steam account (friend); on one PC test joining with ENet.
- `tools/net_test.gd`: two-process acceptance test (host + client driven by Bob's brain carry a sofa up the stairs, both log per-frame velocity change of the sofa to `user://net_test_<role>.json`). Run host then client: `godot --headless --path . --max-fps 60 -s res://tools/net_test.gd -- role=host latency=150` and `... role=client latency=150` (add `shot=<png>@9` without --headless for a picture, `dropin=1` for host-starts-alone + client joins mid-shift, `voice=1` for a 440 Hz voice tone from the client with packet/gain stats).
- `tools/screenshot.gd`: run a scene with scripted input and save a PNG (headless it runs the scenario as a window-free smoke test without the image) (`godot --path . -s res://tools/screenshot.gd -- scene=res://scenes/house/house.tscn house=res://resources/houses/mansion.tres mode=local out=... time=... press="move_right@0-2;grab@2-2.1" noise=100@3`; an action may have several windows). `tools/model_sizes.gd` prints .glb sizes. `tools/gen_houses.gd` writes the house layouts.

## Running and testing

- Godot binary on this PC: `C:\Users\User\Desktop\Godot_v4.7.2-stable_win64_console.exe`. Godot MCP (`@coding-solo/godot-mcp`) is configured for this project in local scope (`~/.claude.json`); it loads after a Claude Code restart. Without it, run the binary directly.
- Import/reparse: `godot --headless --path . --import`
- Smoke run: `godot --headless --path . --quit-after 120`
- Tests: `godot --headless --path . -s res://tests/run_tests.gd` (exit code 1 on failure). A test = `tests/test_*.gd` extending `TestCase`, methods `test_*`.

## Core systems (short)

- **Carry:** an item is a rigid bar with 1 or 2 grip points (`ItemData.grips`). Each player holds one end; the item lies between the hands and tilts by the height difference (this is the stairs puzzle). Distances are measured along the real floor, not horizontally. Tension: hands farther than 1.1x ideal spacing pull both players together, at 2.6x the grip breaks and the item falls. One holder of a 2-grip item drags the free end: speed x0.55, creak noise. Release with E at any time.
- **Speed by mass:** base walk 165 px/s times item factor (box 0.92, sofa 0.78, wardrobe 0.58, piano 0.5). Numbers live in `ItemData`.
- **Items:** box (1 grip, fragile), sofa (2, soft), wardrobe (2, heavy and loud), piano (2, slowest, loudest, fragile). Integrity % multiplies the price on delivery. Impacts above 320 px/s vertical speed damage the item, fragile ones take more. Unheld items on stairs slide down.
- **Noise:** one scale 0-100, monster wakes at 100. Instant: impact/fall (up to +40), bump between players (+9), monster grab (+10), house creak every 20-32 s (+18 early, up to +40 late). Continuous per second: dragging +5, heavy steps by item (box 0.8, sofa 2.2, wardrobe 2.6, piano 3.2, x1.8 on stairs). Decay 5/s starting 0.8 s after the last loud sound. Every loud sound is shown as a ring in the scene so players see who caused it.
- **Monster:** wakes at noise 100 at the spawn point farthest from the players (of five). Noise drops to 75 after waking. Walks to the nearest player across floors and stairs, speed = 28 + 0.95 x noise px/s. On catch: player stunned 2.3 s, drops the item, fine $25, monster backs off 2.5 s and cannot attack for 4 s. Leaves when noise stays under 10 for 5 s.
- **Fog of war:** only rooms with players are visible, the rest is dimmed 90%. Light circle around each player (~230 px). Threats are shown by sound, not by picture. Spectator mode after a catch shows the monster.
- **Voice:** proximity chat, volume falls with distance, players in different rooms do not hear each other. AudioEffectCapture -> Opus (or Steam Voice) -> AudioStreamPlayer2D.
- **Solo bot "Bob":** takes the free grip of a 2-grip item, keeps spacing measured along the floor, trips every 11-20 s (0.55 s pause, +9 noise), released 1 s after the player drops the item. Q calls him for 3 s. He never picks items on his own.
- **Shift:** 200 s in the prototype, 4-8 min in release. Score = sum of delivered item prices x integrity; stars 1-3 by share of house maximum.
- **Progression:** shift -> week (3 shifts, garage rent) -> company (garage, van, tool unlocks, cosmetics). Player power does not grow, choice does: tools each have a price in noise or speed (flashlight, straps, cart, slippers, radio).
- **Save:** one file in `user://` via `SaveManager` with `save_version` from day one. Settings in `user://settings.cfg`.
- **Multiplayer:** GodotSteam (GDExtension) + SteamMultiplayerPeer (Steam Networking Sockets), invites through Steam overlay, no own servers. Items and monster synced by MultiplayerSynchronizer, noise events by RPC. Test carry with 100-150 ms artificial latency before anything else is built on it.
- **Steam:** achievements, Steam Cloud saves, rich presence, lobby invites. No-op when Steam client is absent (editor runs).

## Art direction (short; full style bible in docs/roadmap.md)

"Haunted dollhouse": outside a warm cosy toy house on a wooden plinth, inside dark and tense rooms; humour from clumsy movers and physics, fear from sound and darkness, never gore. Palette: night #1B2340, moon #8FA8FF, lamps #FFB866, dawn #FF9E6B, loot #FFE27A, danger #FF4A4A; one accent per house, one glow colour per monster (MonsterData.color). Toon shading + outline only on players (their colour), loot (yellow) and monsters (glow); rooms soft-lit; tilt-shift DOF for the miniature look. Readability order: players > loot > monsters > doors/stairs > decor. Every screen effect is view-only (never touches the sim) and has a settings switch. Assets CC0 first (Kenney, Quaternius, Poly Haven, ambientCG), CC-BY with credit, never NC/ND/ripped; every asset gets a line in resources/credits.json.

## Phases (do ONE phase at a time, don't touch other systems)

0. **Prototype (browser):** solo + Bob, one house, four items, noise, monster, fog. Done, see link above.
1. **Godot skeleton:** project, autoloads, folder structure, base Resource classes (ItemData, HouseData, MonsterData), headless test runner.
2. **Solo core:** one house, character walk on floor/stairs/floors, carry with 1 and 2 grips, tilt, tension, delivery to the van, placeholder graphics. Goal: the prototype's loop in Godot.
3. **Noise and monster:** noise sources, decay, wake, chase, catch, leave; noise rings; fog of war by room.
4. **Bob and results:** bot for solo, results screen, stars, money.
5. **Network test:** two clients on one PC, carry one item over a staircase with 100-150 ms latency. Do not go further until the item does not jitter.
6. **Steam:** GodotSteam, lobby, invites, drop-in.
7. **Voice:** proximity chat with attenuation and room isolation.
8. **Content:** 3-4 houses, 10+ items, 2-3 monsters, tools, per-house rules.
9. **Progression:** week, garage, van, tools shop, cosmetics, saves.
10. **Viral polish:** last-15-seconds auto replay, funny awards, spectator mode, first art pass, sound, owner request 2026-09-30 (modes, gear, outfits, monsters, 3D diorama).
Phases 11-17 in detail (what to build, how, assets, checks, style bible): `docs/roadmap.md`. Read it before starting any of them.

11. **Art pass ("haunted dollhouse"):** cosy toy house outside, dark and tense inside; refs Luigi's Mansion (light, humour), Unpacking (detailed dollhouse), a touch of Little Nightmares (silhouettes).
	- 11.1 Palette and light: warm lamps vs cold blue moon, one accent colour per house, one glow colour per monster; volumetric fog, dust in the flashlight beam, moon shafts on floors, flicker near the Mistress.
	- 11.2 Shading: toon ramp + thin outline on characters and loot (loot reads apart from decor); tilt-shift DOF so the house looks like a real miniature; colour grading LUT, light film grain.
	- 11.3 Characters: stylised rigged CC0 models (Kenney / Quaternius) instead of primitives, animations (walk, carry, trip, drop, scared, wave), outfits fitted on the rig, hair colours, floppy "ragdoll" falls.
	- 11.4 Breakage: splinters, shards, sofa fluff; damage shown on the model (cracks, missing leg), not only as a percent.
	- 11.5 Living house: portraits' eyes follow, cobwebs, doors slam by themselves, creaky boards faintly marked, more props per room, plinth plaque with the house name.
    - 11.6 Diegetic UI: shift clock on the van dashboard, noise as an old VU-meter needle, results as a crumpled client receipt.
12. **Cinematics and sound:**
    - 12.1 Shift intro (5-7 s, skippable): camera flies around the house, window lights go out one by one, the van pulls up, big title card.
    - 12.2 Dawn outro: camera pulls back, sunrise, the van drives off with the piano sticking out, end theme.
    - 12.3 Event camera: slow-mo on an expensive fall, shake on loud sounds, vignette when a monster is near, a half-second close-up of the monster on a catch.
    - 12.4 Adaptive music by noise: quiet = creaks only, 70+ = bass layer, monster awake = full chase theme; silence as a tool; real recorded/CC0 SFX replacing the synthesized ones.
	- 12.5 Replay as a sports replay: "REPLAY" titles, the culprit's name, an arrow "he dropped the wardrobe here".
13. **Viral features:** the game must make clips by itself (Lethal Company / R.E.P.O. / Peak / Content Warning formula: proximity voice + clumsy physics + monster + friends).
	- 13.1 Clip button: one key saves the last 30 s to mp4 in vertical 9:16 for TikTok/Shorts (and 16:9); auto-pick the funniest moment (catch, piano fall).
	- 13.2 Crew photo at dawn: van, broken furniture, everyone in outfits, score and awards; one-click save/share image.
	- 13.3 Voice chat upgrade (base proximity voice is done in Phase 7): every monster can hear voices (screaming draws them, per `MonsterData`), room reverb and muffled voice through walls, walkie-talkie tool across rooms, stunned/spectating players still talk, voice in the garage hub, settings: mic device, per-player volume and mute, talk indicator in the HUD; test with a real second account.
	- 13.4 Emotes: "shh!", point, wave, faint; a quick-wheel on a key/stick.
	- 13.5 Client reviews: funny star reviews after each shift ("The crew broke my piano ★☆☆☆☆"), shown in results and the garage.
	- 13.6 Streamer mode (later): Twitch chat votes for an event (lights on, wake the monster).
14. **Content 2:**
	- 14.1 Carry tricks: items stuck in doorways (tilt or turn to pass), throw through a window onto a mattress (risk/reward), lower on a rope from a balcony, a cart that rolls away if let go.
	- 14.2 Items: fridge, bathtub, chandelier, grand piano, cursed doll (expensive, whispers and calls monsters), a cat that runs away.
	- 14.3 Monsters: Mimic (poses as furniture, you pick him up), Maid (puts items back in place), Ghost child (hides tools).
	- 14.4 Client orders: "only the antiques", "not a single vase broken", quiet bonus.
	- 14.5 Seeded houses: a generator over `HouseLayout` (rooms, stairs, doors, props, items) with connectivity checks from the tests.
	- 14.6 "House of the day": one seed for everyone, Steam leaderboard.
	- 14.7 Company rating from client reviews unlocks better contracts.
15. **Demo prep:** play-tests and balance (pace gap, Bob pace, monster tricks), laptop performance (Forward+ vs Mobile, quality presets), Steam invite/join flow with a second account, Steam Deck check, trailer from real in-game clips, capsule art.
16. **Demo and store page:** demo with one house, wishlist push, Next Fest, price $5-8.
17. **Early Access:** release and updates.

## Progress (keep this up to date!)

**Current phase: 12 (Cinematics and sound).** Phase 1 done 2026-09-29: folders, 8 autoloads, resource classes + .tres, main menu, en.po, headless test runner. Phase 2 done 2026-09-29: pure CarrySim + WalkSurfaces, own two-floor family house scene (hall with stairs, kitchen, living room, bedroom, kids room, van), player walk/stairs/jump, 1- and 2-grip carry, tilt, tension, drag, falls and damage, delivery, shift timer, HUD with pause/result, 20 headless tests. Phase 3 done 2026-09-29: NoiseModel (decay, creaks, peak), NavGraph, MonsterSim (wake, chase across floors, catch, leave), fog of war shader by room, monster body/eyes, noise rings, HUD monster state, 32 headless tests. Phase 4 done 2026-09-29: BotData + BotBrain (Bob takes the free end, keeps spacing up and down stairs, trips, follows, Q summon, lets go after the player), speech bubbles, results scene with per-item damage list and record, 40 headless tests.

Status: `[ ]` not started, `[~]` in progress, `[x]` done.

- [x] Phase 0: Prototype (browser)
- [x] Phase 1: Godot skeleton
- [x] Phase 2: Solo core
- [x] Phase 3: Noise and monster
- [x] Phase 4: Bob and results
- [x] Phase 5: Network test
- [x] Phase 6: Steam
- [x] Phase 7: Voice
- [x] Phase 8: Content
- [x] Phase 9: Progression
- [~] Phase 10: Viral polish. Done: awards, synthesized SFX, spectator on stun, dawn sky, 15 s replay + save-to-video. Owner request 2026-09-30 done: pace + carrying in step, noisy jumps, game modes (solo / two on one screen / Steam invites only, friends window, invite popup), gear from the van (1-4 each), 3 monsters with tricks + several per house, outfits (4 slots x 6), 3D diorama with depth rooms and cutaway, 9-14 rooms per house, Kenney + Poly Haven assets and credits. Replay + video render verified with the 3D view (clip keeps names and outfits). Left items moved: balance, Steam second account and laptop performance -> Phase 15; hair colours, props, plinth plaque -> Phase 11.
- [x] Phase 11: Art pass (code done 2026-09-30, NOT yet checked in a window: first windowed run = screenshots of every house, the flashlight, the Mistress, characters in every look and outfit, the results receipt; tune what looks off. 11.1 palette and light DONE: View3D palette constants, HouseData.accent, MonsterData.glow_color on eyes/notes/halo light, SettingsManager.quality low/medium/high (shadows, MSAA, SSAO, volumetrics), volumetric haze + a FogVolume per room (dense while dark, cleared by the cutaway), dust in lit rooms, moon shafts, flashlight beam on Character3D, Mistress dims/flickers lamps and torches via Diorama.dim_room; NOT yet seen in a window: take screenshots of the three houses + a flashlight + the Mistress when the owner allows windowed runs; 11.2 shading DONE: View3D.toon (Character3D, Item3D, Monster3D), outline.gdshader as material_overlay via View3D.outline/outline_targets/set_outline (players: their colour, loot: LOOT yellow, monsters: glow_color; off while the row fades), tilt-shift DOF on the camera (CameraAttributesPractical, focus follows the target), per-channel grading LUT (Diorama._set_grade, warmer at dawn), screen_fx.gdshader overlay (Diorama.screen_fx: grain, vignette, flash for phase 12), SettingsPanel (scripts/ui/settings_panel.gd, main menu + pause: volumes, voice mode, quality, language, fullscreen, tilt-shift, grain, shake, flashes); shaders not compiled yet (headless) -> check in the first windowed run; 11.3 characters DONE: Kenney Mini Characters (assets/models/characters, CC0, 12 figures with rig + animations) via CharacterModel (scripts/view3d/character_model.gd: bakes body regions into COLOR/UV2, skin colour from hands+face, cached) + character.gdshader (head keeps the model, body recoloured: top/bottom colours and patterns, sleeve and trouser length, toon); Character3D drives the AnimationPlayer by hand (idle/walk/sprint/jump/fall/die, speed by ground speed) with the holding-both arm pose over the walk while carrying, hats/glasses on a head BoneAttachment3D and hood/tie/kilt on the torso bone ("head space"/"torso space" map the old piece coordinates), public API unchanged; new outfit slot "look" (12 free looks = which figure: face + hair; encode is 5 parts, old 4-part strings get look_male_a; Bob look_male_d, player 2 look_female_a). Left for later: ragdoll falls (PhysicalBoneSimulator3D), tune EYE_Y/HEAD_HALF and walk rates on screenshots; 11.4 breakage DONE: ItemData.debris + debris_color (splinters/shards/fluff/water/sparks/paper per item), Fx3D.debris (one-shot GPUParticles3D landing on a GPUParticlesCollisionBox3D at the floor) on damage and aquarium spills, kept in replays as fx "debris:<item>", cracks.gdshader (Voronoi cracks in model space as next_pass of every item material, spreading with wear), a built piano drops a leg under 40%, the clock pendulum swings on a chime (Item3D.chime); 11.5 living house DONE: RoomDecor (scripts/view3d/room_decor.gd, seeded per room: portraits whose eyes follow the nearest mover via Diorama.watch, wall lamps/mirrors, 1-3 small floor things against the back wall on real floor only, cobweb.gdshader in upper corners, always under the roof), door leaves in back-wall doorways that slam on EventBus.house_creaked (Diorama.slam_door_near + thud), the brass plinth plaque with the house name in HouseData.accent (Diorama.plaque); skipped: marking creak spots (creaks come from every room centre, so marks would tell nothing); 11.6 diegetic UI DONE: VuMeter (scripts/ui/vu_meter.gd: the noise as a needle meter with a red zone, kick on peaks, trembling in the red, red needle while a monster is awake), alarm-clock HUD time (red for the last minute, blinking in the last 10 s) + red LED shift clock on the van (House._van_clock), results as a crumpled client receipt (paper.gdshader creases and torn edge, Neucha handwriting font in assets/fonts (OFL), receipt number, red star stamp) 11.2 shading, 11.3 characters, 11.4 breakage, 11.5 living house,)
- [~] Phase 12: Cinematics and sound. 12.1-12.3 DONE: CameraDirector (scripts/view3d/camera_director.gd, applied after Diorama.update: intro fly-around with windows going dark one by one + HUD title card (house, rule, monsters), skip on any press; dawn outro pulls back to the yard, delivered items ride on the van as it drives off, empty van = sad horn; trauma shake from loud noise scaled by distance; zoom punch + flash and offline slow-mo (Engine.time_scale 0.3 for 0.25 s real, never online) on a hit costing >= GameBalance.moment_money; cut to the monster + red flash when it catches a local player; danger vignette in the monster glow colour + heartbeat); numbers in GameBalance "Cinema"; input and the clock wait for the intro (a skip ends it for that machine); drop-ins (NetShift "start" dropin=true -> GameManager.skip_intro), replays and tools/screenshot.gd (unless intro=1) have no intro. Left: 12.4 adaptive music + real SFX, 12.5 replay titles
- [ ] Phase 13: Viral features (13.1 clip 9:16, 13.2 crew photo, 13.3 voice upgrade, 13.4 emotes, 13.5 client reviews, 13.6 streamer mode)
- [ ] Phase 14: Content 2 (14.1 carry tricks, 14.2 items, 14.3 monsters, 14.4 orders, 14.5 seeded houses, 14.6 house of the day, 14.7 company rating)
- [ ] Phase 15: Demo prep (balance, performance, Steam test, Deck, trailer)
- [ ] Phase 16: Demo and store page
- [ ] Phase 17: Early Access

## Open questions (owner decides)

Roles for players, max players (4 or more), side view only or top-down houses too, price and Early Access, platforms (Steam Deck), cosmetics monetization.
