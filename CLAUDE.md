# Haul House

Working title. Russian name: "Грузчики".
2.5D cooperative Steam game, 1-4 players (solo with a bot): a crew of movers carries furniture out of haunted houses before dawn. Noise wakes a monster.
A run ("shift") ends at dawn. Money from delivered furniture feeds permanent progression (garage, van, tools).

Full design doc (source of truth, owner edits it): https://claude.ai/code/artifact/8c962d3c-3cad-4223-b290-c8733ba4031c
Browser prototype (owner considers it bad: do NOT copy its code, layout or look; the concept doc wins on any conflict; only its numbers match the doc): https://claude.ai/artifact/DiC6tBLF3ycg1zZpfsrcz7 (sources: haulhouse/sim.js, render.js, app.js)

## Engine and code rules

- Godot 4.7.2 stable (pinned), GDScript only. 2D scenes with layers for the 2.5D look (parallax, shadows, Light2D). Renderer: Forward+ or Mobile, decide after a laptop test.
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
  scripts/        carry.gd, noise_source.gd, monster.gd, fog.gd, bot.gd, item.gd, character.gd, ...
  resources/
	classes/      ItemData, HouseData, MonsterData, ToolData, ShiftResult, SaveData
	items/  houses/  monsters/  tools/   (*.tres)
  assets/         sprites/, audio/, shaders/
  tests/          headless simulation tests
```

## Dependency map (what depends on what)

Autoload order matters (see `project.godot`): EventBus -> AudioBus -> SteamService -> NetService -> SettingsManager -> SaveManager -> GameManager -> NoiseManager -> VoiceService. An autoload may only call autoloads above it in `_ready()`.

- `EventBus`: signals only, depends on nothing. Everyone emits/listens here.
- `AudioBus`: bus volumes, one-shot sounds, creates the `Voice` and muted `Mic` buses. Used by SettingsManager and VoiceService.
- `SteamService`: GodotSteam 4.22.1 GDExtension (`addons/godotsteam`, win64/linux64/macOS only) reached via `Engine.get_singleton("Steam")`, no-op without Steam or in headless runs. App id = project setting `haul_house/steam/app_id` (480 Spacewar for dev). Friends-only lobbies (`create_lobby`, `join_lobby`, `invite_friends` overlay, `join_requested`, `+connect_lobby` launch arg), rich presence (`connect`, `status`), achievements (`on_shift_result`), Steam Cloud save (`on_save_written`, `read_cloud_save`). Lifecycle on EventBus `steam_*`.
- `NetService`: transport behind `host()/join()` (ENet by address) or `host_steam(lobby)/join_steam(lobby)` (SteamMultiplayerPeer), `close()`/send(to, kind, data, reliable)`, `received` signal; artificial `latency_ms`/`jitter_ms` on every received message (reliable stays ordered). Lifecycle on EventBus `net_*`.
- `SettingsManager`: `user://settings.cfg`, applies volume/locale/window via AudioBus, emits `settings_changed`.
- `SaveManager`: `user://save.json` <-> `SaveData` (JSON, not a Resource, so a save cannot carry scripts; `SaveData.migrate()` handles `save_version`). `record_shift(ShiftResult)` adds money and best score.
- `GameManager`: loads `resources/balance.tres` (`GameBalance`), state MENU/SHIFT/RESULTS, `start_shift(HouseData)` switches to `HouseData.scene`, on `shift_ended` stores the result and calls SaveManager. Network: `start_net_shift(house)` (host) sends "start" with `seats` (peer ids in mover order); clients follow any "start" (also a drop-in); Steam lobby created -> `NetService.host_steam`, joined -> `join_steam`; host gone -> menu.
- `NoiseManager`: drives a pure `NoiseModel` (`scripts/noise_model.gd`: level, decay after the last loud sound, creaks from `HouseData`, `take_peak()` for the wake check). Adds every `noise_emitted`, emits `noise_changed` and `house_creaked`. `begin_shift(house, creak_points)` / `end_shift()` are called by `House`.
- `VoiceService`: proximity voice. Captures the mic (Steam Voice when Steam is up, else Godot `AudioEffectCapture` on the muted `Mic` bus -> 16 kHz mono mu-law via `VoiceMath`), voice gate or push-to-talk (V) per `SettingsManager.voice_mode` (open/ptt/off), sends unreliable "voice" packets, decodes into the registered `VoiceSpeaker` (`scripts/voice/voice_speaker.gd`, AudioStreamGenerator at the speaker's mover, own gain, `Voice` bus). `House.add_voice` is called by `NetShift` for every remote seat; `House._update_voices` sets each gain from `VoiceMath.proximity_gain` (distance `GameBalance.voice_full_distance`..`voice_max_distance`, different rooms = silence) and the talk arcs on `Character`. `test_tone_hz` replaces the mic for tests.
- Data: `GameBalance` (global numbers: gravity, walk, tension 1.1/2.6, drag 0.55, impacts, noise decay, fog, star thresholds). `HouseData` -> `MonsterData` + `Array[ItemData]` + `item_positions` + creak params + `scene`. `ItemData` (shape, grips, speed factor, carry noise, price, fragility). `ToolData` (multipliers). `ShiftResult.compute_stars()`.
- Content (Phase 8): `Catalog` (`resources/catalog.tres`: houses and tools in menu order; add a line there for new content) loaded by `GameManager.catalog`; menu picks `GameManager.selected_house` and `selected_tool` (the local player's `MoverState.tool`; clients send theirs to the host, snapshots carry all tools). Generic data-driven behaviors: `ItemData` specials (`tilt_noise_per_sec`/`tilt_damage_per_sec` = aquarium spill, `chime_noise` + interval = striking clock), noise kinds on every sound (`EventBus.noise_emitted(..., kind)`) weighted by `MonsterData.noise_multipliers` in `NoiseManager`, `MonsterData.voice_noise_per_sec` (talking is noise, host-side in `House._voice_noise`), `MonsterData.light_attraction` (faster towards a flashlight), `ToolData` (speed, stairs speed, step/drag noise, grip break, light radius per player in the fog shader, radio = voice across the house + voice noise), `HouseData.rule_text` (toast at shift start) and `noise_decay_mul`. Houses: family_house (Shadow), collector_attic (steep stairs, attic, fragile, Fiddler), mansion (3 floors, 2 staircases, Mistress); each scene has `fallback_house` for direct runs. House scenes are generated-style `.tscn` (Backdrop/Rooms rects, Floors/Stairs/Walls Line2D, Van, Spawn, CreakPoints, MonsterSpawns, AtticEyes, Fog, Overlay, Hints, Camera2D, Hud).
- Progression (Phase 9): `Company` (`scripts/company.gd`, pure, over `SaveData` + `Catalog.economy` = `EconomyData` in `resources/economy.tres`): `record_shift` books money, best score and the week (rent after `shifts_per_week` shifts: paid -> next week, rent grows; short -> week 1 again, cash and `best_week` kept), `house_unlocked` (`HouseData.min_week` <= `best_week`), shop (`buy_tool`, `toggle_equipped` within `tool_slots` = 1 + van level, `buy_van_upgrade`, `buy_or_wear` caps = `CosmeticData`), `loadout()` = `ToolData.combine` of equipped tools (ids joined by "+", `Catalog.tools_by_ids`). `SaveManager.company()` wraps the live save; `record_shift` keeps `last_report` for the results screen. `GameManager.selected_tool` is the loadout. `SaveData` v2 (migrates v1). Garage hub `scenes/garage` (cash, week, rent, job pick, tools, van, caps, start). Caps sync over the network (tool message + snapshot `caps`).
- `scenes/main_menu` (main scene): Play -> garage, Play with friends -> lobby, Quit.
- Pure sim (no nodes, tested headless): `WalkSurfaces` (floors, stairs, walls; stairs are a back-wall depth lane: seen only when allowed) <- `MoverState`, `ItemState` <- `CarrySim` (`scripts/carry.gd`: walk, grab, tilt, tension, drag, fall, impacts, delivery; writes `events`, reads `GameBalance` + `ItemData`).
- Monster (pure): `NavGraph` (`scripts/nav_graph.gd`, paths over floors + stairs from `WalkSurfaces`, also for Bob) <- `MonsterSim` (`scripts/monster.gd`, `MonsterData`: wake at the farthest `MonsterSpawns` marker, chase speed by noise, catch = stun/drop/fine, recoil, cooldown, leave after quiet; walks via `CarrySim.walk_body`). `House` wakes it when `NoiseModel.take_peak()` reaches `MonsterData.wake_noise`, then sets noise to `noise_after_wake`.
- Bob (pure): `BotBrain` (`scripts/bot.gd`, `BotData` in `resources/bots/bob.tres`, linked from `GameBalance.bot`) writes input into its own `MoverState` in `CarrySim`: takes the free end when the player lifts a 2-grip item, keeps spacing along floor/stairs (`hold_spot`), walks via `NavGraph`, releases after the player, trips (+noise), `summon()` on Q. `House` spawns him when `GameBalance.bot` is set.
- Results: `House._finish` builds `ShiftResult` (money, stars, per-item list, stats) -> `EventBus.shift_ended` -> `GameManager` stores it, `SaveManager.record_shift` adds money and sets `new_best` -> after 1.6 s `GameManager.show_results()` opens `scenes/results` (earnings, stars, damage list, stats, Again / Menu).
- Fog: `Fog` (`scripts/fog.gd` + `assets/shaders/fog.gdshader`) dims rooms (`Backdrop/Rooms/*` rects) without players, light circle per player; `MonsterView` BODY (under fog, only in lit rooms) and EYES (above fog: eyes in the dark, blinking in the attic while asleep); `NoiseRing` for every loud sound >= `ring_min_noise`.
- `House` (`scripts/house.gd`, root of `scenes/house/*.tscn`): builds `WalkSurfaces` from `Floors/*`, `Stairs/*`, `Walls/*` Line2D, delivery rect from `Van/DeliveryZone`, spawns items from `HouseData`, feeds input to `CarrySim`, turns `events` into EventBus signals, runs the shift clock, emits `shift_ended`. Views: `Character` (MoverState), `Item` (ItemState), `Hud` (money, dawn, noise, pause, result).
- Controls (InputMap in project.godot): move_left/right A D, climb W (hold at a stair foot), jump Space, grab E, call_bot Q, pause Esc; gamepad too.
- Network (Phase 5, host authoritative): `NetShift` (`scripts/net/net_shift.gd`, child of `House` when online). Host simulates items, monster, noise, money, clock and sends snapshots 30/s + reliable events; clients move their own mover locally, send only its state and explicit grab/release requests (`CarrySim.request_grab`, idempotent). `CarrySim.authority=false` on clients: no noise/damage/delivery, only poses items held by a local mover. Remote movers/items go through `SnapshotBuffer` (`scripts/net/snapshot_buffer.gd`, 100 ms interpolation delay). The host computes remote step noise itself. `House` applies net state before reading input (a grant and a click in one frame must agree). Lobby: `scenes/lobby` (host/join 127.0.0.1, latency preset).
- Drop-in: host `NetShift` seats a peer that joins mid-shift (`House.add_seat`), sends it "start" with the seat list; snapshots carry `seats` and per-mover `present`; a leaver drops their item and disappears (`MoverState.present`, skipped by monster and fog).
- `tools/steam_check.gd`: Steam init + lobby + SteamMultiplayerPeer host + cloud round trip (needs Steam client, windowed). Joining a Steam lobby needs a second Steam account (friend); on one PC test joining with ENet.
- `tools/net_test.gd`: two-process acceptance test (host + client driven by Bob's brain carry a sofa up the stairs, both log per-frame velocity change of the sofa to `user://net_test_<role>.json`). Run host then client: `godot --headless --path . --max-fps 60 -s res://tools/net_test.gd -- role=host latency=150` and `... role=client latency=150` (add `shot=<png>@9` without --headless for a picture, `dropin=1` for host-starts-alone + client joins mid-shift, `voice=1` for a 440 Hz voice tone from the client with packet/gain stats).
- `tools/screenshot.gd`: run a scene with scripted input and save a PNG (`godot --path . -s res://tools/screenshot.gd -- scene=... out=... time=... press="move_right@0-2;grab@2-2.1" noise=100@3`).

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
10. **Viral polish:** last-15-seconds auto replay, funny awards, spectator mode, art pass, sound, trailer.
11. **Demo and store page:** demo with one house, wishlist push, Next Fest.
12. **Early Access:** release and updates.

## Progress (keep this up to date!)

**Current phase: 10 (Viral polish).** Phase 1 done 2026-09-29: folders, 8 autoloads, resource classes + .tres, main menu, en.po, headless test runner. Phase 2 done 2026-09-29: pure CarrySim + WalkSurfaces, own two-floor family house scene (hall with stairs, kitchen, living room, bedroom, kids room, van), player walk/stairs/jump, 1- and 2-grip carry, tilt, tension, drag, falls and damage, delivery, shift timer, HUD with pause/result, 20 headless tests. Phase 3 done 2026-09-29: NoiseModel (decay, creaks, peak), NavGraph, MonsterSim (wake, chase across floors, catch, leave), fog of war shader by room, monster body/eyes, noise rings, HUD monster state, 32 headless tests. Phase 4 done 2026-09-29: BotData + BotBrain (Bob takes the free end, keeps spacing up and down stairs, trips, follows, Q summon, lets go after the player), speech bubbles, results scene with per-item damage list and record, 40 headless tests.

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
- [~] Phase 10: Viral polish (done: awards, synthesized SFX, spectator on stun, dawn sky, 15 s replay + save-to-video; left: verify replay/video in-game, art pass. Next owner request: sprites, real 2.5D depth rooms with cutaway walls, 8-15 rooms per house)
- [ ] Phase 11: Demo and store page
- [ ] Phase 12: Early Access

## Open questions (owner decides)

Roles for players, max players (4 or more), side view only or top-down houses too, price and Early Access, platforms (Steam Deck), cosmetics monetization.
