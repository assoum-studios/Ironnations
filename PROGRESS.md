# Iron Nations — Progress

## Status: Milestone 3 (Units and combat) — COMPLETE (25 Dec 2026). Next: milestone 4.
Branch: `claude/pensive-archimedes-lxknqo` (based on `claude/wonderful-pascal-123kdo`). Still no CI run or APK build: owner must say "start".

## Done in milestone 3
- **Economy pacing fix:** scripted run now reaches Bronze at 6.4 min and Crowns at 12.6 min (brief ~6 / ~13). New rates/caps in `data/resources.json`, age costs in `data/ages.json`.
- **Combat sim** (`scripts/sim/combat.gd`, `nav_grid.gd`): 6 unit lines Dawn–Crowns with free automatic age upgrades, counters (`bonus_vs`), damage vs buildings, siege, 3 stances, attack-move, auto-formation group moves, A* on a 2 m nav grid + stuck-move recovery, 8 m spatial hash, arrows from Settlements/Lookouts/Bastions, walls block movement and gates let the owner through, Shrine healing, attrition on enemy land, worker flee + garrison in Settlements, the General (one per player, aura), nation unique units (Legionary, Hoplite, Immortal, Camel Rider; Janissary/Fire Lancer data for Powder), basic capture and defeat (no Settlement left).
- **Opponent** `ArmyBot` (`scripts/sim/army_bot.gd`, extends EconomyBot): builds Garrison/Paddock/Engine Works/Lookouts/Shrine, trains a mixed army sized by difficulty, defends its land, attacks the nearest enemy Settlement, retreats when beaten.
- **Animated characters:** Quaternius RPG characters + horse (CC0) baked by `tools/units/bake_units.gd` into bone-matrix animation textures and skinned on the GPU in one MultiMesh per model (`assets/shaders/unit_vat.gdshader`, `scripts/view/unit_view.gd`, `unit_models.gd`). Team colour from a mask in the atlas alpha (`tools/units/make_unit_textures.py`). Clips: idle, walk/run, attack, shoot, work, build, death, ride. Cavalry and the General ride horses. LOD mesh when zoomed out. Corpses sink, arrows/stones fly, health bars, selection rings. Preview: `tools/unit_gallery.tscn`.
- **Buildings:** models for Garrison, Paddock, Engine Works, Lookout, Bastion, Shrine, wall segments (palisade → stone) and gates, turned along their line.
- **HUD/controls:** Military build tab, wall placement (tap start, tap end), train cards for soldiers and the General (age names and unique names), queue icons, Release button for garrisoned workers, army panel (counts, total HP, strong/weak vs) with Attack (attack-move), Move, Stop and stance cards. Tap enemy = attack, box select prefers soldiers, double tap = same kind on screen. New icons in `tools/make_icons.py`.
- **Tests:** `tests/test_combat.gd` (each counter, siege vs buildings, stances, age upgrade, General, flee/garrison, arrows, attrition/healing, walls/gates, capture/defeat, 500-unit stress ≈ 17–21 ms/tick) and `tests/test_match.gd` (ArmyBot hard vs normal: first fight 15.2 min, 113/67 deaths, winner at 34.0 min). `tools/check.sh`: 53 tests / 1583 checks, headless scenes clean — PASSED.
- Debug flags: `--battle` (two armies in front of your Capital, military buildings and a wall), `--select=army`, `--buildmil`.

## Not yet verified (needs owner's "start")
- No APK, no phone test: touch feel, GPU skinning on Mali/Adreno and frame rate with 300+ animated units are unmeasured (desktop llvmpipe only).
- Warrior (Man-at-Arms, Knight) team colour is faint: its texture has little cloth to tint.

## Next: milestone 4 — brief section 22 "Expansion and conquest"
- New Settlement placement rules; full capture (eligible units, capture ring, flag-swap moment); building transfer/destroy rules on capture (data in `buildings.json` capture_*).
- Capital hold countdown and nation defeat, elimination leftovers, allied victory (M3 ends a player when no Settlement is left).
- Bazaar exchange market polish and trade carts (Capital-only routes, limits, auto-route; `trade_cart` uses the monk model already).
- Scholar Hall and Insight full role; Bronze and Crowns Monuments with uniqueness rules.
- Tests: capture and Capital scenarios, Monument race, market behaviour.
- Local Godot: download `Godot_v4.8-stable_linux.x86_64.zip` from GitHub releases into the scratchpad. Re-baking units needs the two Quaternius zips unpacked into `assets/thirdparty/_src/{rpg,farm}` (gitignored; remove `.gdignore` there while baking).

## Done in milestone 2
- Deterministic economy simulation at 10 Hz, pure data (`scripts/sim/`): GameState (buildings, workers, borders, placement, construction, auto-repair, demolish/cancel refunds, gathering with worker slots and per-age rate caps, population + Settlement limits, researches, age advance cost + 60 s), PlayerState, Market (Bazaar prices), EconomyBot (scripted economy player used by tests and by the AI-free opponents for now).
- Buildings: Settlement/Capital, Field, Sawpit, Mineshaft, Mill, Timber Yard, Forge, Archive, Bazaar, Scholar Hall. 9 researches Dawn–Crowns.
- 3D building models per type and age built from the Quaternius Medieval Village kit (`assets/models/kit`, 3.7 MB, 512 px textures), merged into one mesh each (`scripts/view/building_models.gd`). Dawn = timber + straw, Bronze = plaster + red tiles, Crowns = brick + slate, 2 floors. Preview: `tools/building_gallery.tscn`.
- Match view (`scripts/view/match_view.gd`): buildings rise out of the ground with scaffolding and % label, pop when done, dust on demolish; mill sails, forge smoke/glow; animated low-poly workers with tools (MultiMesh); glowing border lines per player; selection rings, rally flag, green/red placement ghost.
- HUD (`scripts/ui/match_hud.gd`, `minimap.gd`): resource chips with income/cap bars (orange when capped, tap for detail), population, age + advance bar, speed 1×/2×/3×, pause, idle-worker button, minimap (tap/drag to move camera), selection panel with command cards, build menu with rendered building thumbnails and costs/locks, Archive research/advance cards, Bazaar market popup, train queue (tap to cancel), demolish confirm, placement ✓/✗, toasts, age-up banner. Icons drawn by `tools/make_icons.py`.
- Controls (`scripts/world/world.gd`): tap select/order, double tap = all workers on screen, long-press drag = box select, drag ghost to place, Android back cancels.
- Tests: `tests/test_economy.gd` (rules + scripted run reaching Crowns). `tools/check.sh`: 40 tests / 1546 checks, headless scenes clean — PASSED.
- Debug flags for world scene: `--autoplay` (bot plays you), `--warp=<s>` (pre-simulate), `--select=<type>|workers`, `--buildmenu`, `--market` (screenshots via `tools/shoot.sh`, set `GODOT`).

### M2 notes
- Android workflow never run; no APK on a phone yet. Touch feel only tested with mouse/screenshots, not on a real device.
- Performance on a phone (MultiMesh workers, merged buildings, border lines) not measured.
- Pacing is slower than the brief target: scripted run Bronze 11.5 min, Crowns 18.9 min, all 9 researches 33.7 min (target ~6/13). Balance pass planned in M9.

## Milestone 1 (Foundation) — summary
- Godot 4.8 stable project (Mobile renderer, landscape, 2400×1080 base), autoloads DataDB / Settings / GameLog.
- All brief rules and numbers in `data/*.json` (ages, resources, balance, researches, buildings, units, nations, monuments, maps, ui, ai, monetization).
- Owner assets imported: `assets/brand`, `assets/art/*`, references in `docs/reference` (all 55 files verified).
- Fonts Cinzel + Oswald (OFL). UI theme `assets/ui/iron_theme.tres` (built by `tools/build_theme.gd`).
- Icons + splash by `tools/make_brand_assets.py`; forge sounds by `tools/make_sfx.py`.
- Map generator (Continent complete; other types generate), fair mirrored starts, shallow rivers, rich middle spots, procedural low-poly decorations, golden-hour lighting, Low/Medium/High quality.
- Fixed-angle camera and gesture recognizer (tap, double-tap, long-press box, drag, pinch).
- Launch flow: studio intro → forged wordmark reveal → first-launch welcome dialog → main menu (placeholder for M6) → test world. Re-shot: `docs/checks/boot_sequence.png`.
- Android export preset `export_presets.cfg` (Gradle, min SDK 26, target 36, arm64 + armv7, vibrate, auto-backup, no internet, adaptive/monochrome icons, keystore fields empty). Checked by `tests/test_export.gd`.
- `.github/workflows/android.yml` (manual: tests → APK + AAB, versionCode = run number, debug-key fallback). `.github/workflows/fetch-assets.yml` (manual: Kenney packs → review branch `assets/fetch-<run>`).
- `tools/fetch_assets.py` + `tools/asset_sources.json`: all free packs with licence check. Fetched now: Quaternius Stylized Nature MegaKit (CC0) → `assets/thirdparty/quaternius_stylized_nature` (glTF, no normal maps; excluded from export until used).
- Upload keystore generated in the session scratchpad and handed to the owner (NOT in repo). Secrets: IRON_KEYSTORE_BASE64, IRON_KEYSTORE_PASSWORD, IRON_KEY_ALIAS. If the owner lost it before adding the secrets, regenerate (see DECISIONS "Signing").
- `docs/privacy.md` (owner publishes it at assoum-studios.github.io/ironnations/privacy).
- Tests: `tools/check.sh` (cold + warm import, 29 tests / 1449 checks, headless boot/menu/world). Last run from a clean `.godot`: all pass, no errors or warnings.

## Known issues
- Nature still uses procedural low-poly meshes: the Quaternius nature models are textured and heavy (trees 250–800 KB each) and the decor material is vertex-colour based; swap selectively (loader picks up `assets/models/decor/<kind>.glb`) with a perf check on Low quality.
- Map generation on Large ≈ 0.5–0.7 s (GDScript); fine behind the briefing screen, optimise later.
- Headless runs skip sound playback (dummy audio driver leaks playbacks).

## Measurements
- Medium Continent, 3 players: generate ≈ 260 ms, build ≈ 170 ms, ~3.3k decorations.
