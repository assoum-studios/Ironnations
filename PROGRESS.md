# Iron Nations — Progress

## Status: Milestone 2 (Economy core) — COMPLETE (24 Dec 2026). Next: milestone 3.
Branch: `claude/wonderful-pascal-123kdo` (based on `claude/lucid-mccarthy-h7jtyf`). Still no CI run or APK build: owner must say "start".

## Done in milestone 2
- Deterministic economy simulation at 10 Hz, pure data (`scripts/sim/`): GameState (buildings, workers, borders, placement, construction, auto-repair, demolish/cancel refunds, gathering with worker slots and per-age rate caps, population + Settlement limits, researches, age advance cost + 60 s), PlayerState, Market (Bazaar prices), EconomyBot (scripted economy player used by tests and by the AI-free opponents for now).
- Buildings: Settlement/Capital, Field, Sawpit, Mineshaft, Mill, Timber Yard, Forge, Archive, Bazaar, Scholar Hall. 9 researches Dawn–Crowns.
- 3D building models per type and age built from the Quaternius Medieval Village kit (`assets/models/kit`, 3.7 MB, 512 px textures), merged into one mesh each (`scripts/view/building_models.gd`). Dawn = timber + straw, Bronze = plaster + red tiles, Crowns = brick + slate, 2 floors. Preview: `tools/building_gallery.tscn`.
- Match view (`scripts/view/match_view.gd`): buildings rise out of the ground with scaffolding and % label, pop when done, dust on demolish; mill sails, forge smoke/glow; animated low-poly workers with tools (MultiMesh); glowing border lines per player; selection rings, rally flag, green/red placement ghost.
- HUD (`scripts/ui/match_hud.gd`, `minimap.gd`): resource chips with income/cap bars (orange when capped, tap for detail), population, age + advance bar, speed 1×/2×/3×, pause, idle-worker button, minimap (tap/drag to move camera), selection panel with command cards, build menu with rendered building thumbnails and costs/locks, Archive research/advance cards, Bazaar market popup, train queue (tap to cancel), demolish confirm, placement ✓/✗, toasts, age-up banner. Icons drawn by `tools/make_icons.py`.
- Controls (`scripts/world/world.gd`): tap select/order, double tap = all workers on screen, long-press drag = box select, drag ghost to place, Android back cancels.
- Tests: `tests/test_economy.gd` (rules + scripted run reaching Crowns). `tools/check.sh`: 40 tests / 1546 checks, headless scenes clean — PASSED.
- Debug flags for world scene: `--autoplay` (bot plays you), `--warp=<s>` (pre-simulate), `--select=<type>|workers`, `--buildmenu`, `--market` (screenshots via `tools/shoot.sh`, set `GODOT`).

## Not yet verified (needs owner's "start")
- Android workflow never run; no APK on a phone yet. Touch feel only tested with mouse/screenshots, not on a real device.
- Performance on a phone (MultiMesh workers, merged buildings, border lines) not measured.
- Pacing is slower than the brief target: scripted run Bronze 11.5 min, Crowns 18.9 min, all 9 researches 33.7 min (target ~6/13). Balance pass planned in M9.

## Next: milestone 3 — see brief section 22
- Replace procedural workers with Quaternius animated characters (fetch with `tools/fetch_assets.py`; full village pack is gitignored, kit subset via `tools/make_kit.py`).
- Godot for local tests: download `Godot_v4.8-stable_linux.x86_64.zip` from GitHub releases into the scratchpad.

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
