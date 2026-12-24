# Iron Nations — Progress

## Status: Milestone 1 (Foundation) — COMPLETE (24 Dec 2026), waiting for owner's "continue" to start milestone 2
Branch: `claude/lucid-mccarthy-h7jtyf` (based on `claude/admiring-wright-yutq9w`). No CI run or APK build yet: owner must say "start".

## Done in milestone 1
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

## Not yet verified (needs owner's "start")
- The Android workflow has never run: Godot CLI export, Gradle build, signing and the AAB step are untested. First run may need fixes.
- fetch-assets workflow never run (Kenney pages scraped by link pattern; may need pattern fixes).
- No APK installed on a phone yet.

## Next: milestone 2 (Economy core) — see brief section 22
- Start by running the Android workflow once (if owner says "start") and fix any CI issues.
- Use `assets/thirdparty/*` models; Quaternius medieval village / fantasy props packs: `python3 tools/fetch_assets.py --max-milestone 2 --source quaternius` (OpenGameArt works from the cloud; ~100 MB downloads, slow — resume with curl -C - if stalled). Remove `assets/thirdparty/*` from the preset exclude_filter once a pack is used.
- Godot for local tests: download `Godot_v4.8-stable_linux.x86_64.zip` from GitHub releases into the scratchpad.

## Known issues
- Nature still uses procedural low-poly meshes: the Quaternius nature models are textured and heavy (trees 250–800 KB each) and the decor material is vertex-colour based; swap selectively (loader picks up `assets/models/decor/<kind>.glb`) with a perf check on Low quality.
- Map generation on Large ≈ 0.5–0.7 s (GDScript); fine behind the briefing screen, optimise later.
- Headless runs skip sound playback (dummy audio driver leaks playbacks).

## Measurements
- Medium Continent, 3 players: generate ≈ 260 ms, build ≈ 170 ms, ~3.3k decorations.
