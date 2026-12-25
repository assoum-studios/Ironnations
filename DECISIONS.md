# Decisions not fixed by the brief

- **Engine:** Godot 4.8 stable (latest at project start, 17 Dec 2026). Do not upgrade mid-project without reason.
- **Target SDK 36**, min SDK 26 (needs Godot Gradle build), build-tools 36.1.0, JDK 17.
- **Balance placeholders:** costs, HP, caps, research costs and generator parameters in `data/` are first guesses, to be tuned by AI-vs-AI simulations (brief 7.5, 21).
- **Standard start:** Harvest 100, Lumber 200, Coin 60 = 1 Field + 1 Sawpit + 2 Workers + Archive with slack.
- **Buildings count:** section 8 says "17 types" but its table lists 18 rows (incl. Monument); all 18 are in data.
- **Walls vs towers:** walls block movement and projectiles; Lookouts, Bastions and Settlement arrows are elevated and fire over walls (brief 8).
- **Adaptive icon:** safe zone is a circle (66 of 108 dp); shield bounding box set to 54% so its corners are never cropped.
- **Sounds:** forge clang, drum, sparks and UI click are synthesized originals (`tools/make_sfx.py`), no licence needed.
- **Free assets:** kenney.nl and Google Drive (Quaternius) are blocked from the cloud session; fetch via a GitHub Actions workflow; procedural low-poly meshes until then.
- **Fair starts:** player resources are generated once in a local frame and rotated to every start.
- **Rivers** run along bisectors between players so they never cross a start.
- **Simulation:** fixed 10 Hz game simulation planned (balance.json), physics 30 Hz.
- **Headless audio:** sounds are not played when running headless (tests/CI).
- **Welcome dialog "Yes"** stores `tutorial_requested`; the tutorial itself is milestone 7.
- **Signing:** one password for keystore and key (Godot uses a single release password); 3 secrets: IRON_KEYSTORE_BASE64, IRON_KEYSTORE_PASSWORD, IRON_KEY_ALIAS. Missing secrets → throwaway debug key, artifact name ends in `debug-key`.
- **CI is manual only** (`workflow_dispatch`), so pushes never start Actions. GitHub shows "Run workflow" only once the workflow file is on the default branch.
- **One export preset**: CI switches APK/AAB (`gradle_build/export_format`) and sets `version/code` = run number with sed on the CI checkout.
- **INTERNET permission off** in M1; the Play Billing plugin (milestone for monetization) merges its own.
- **Cold import:** a fresh clone logs bogus theme/font load errors on the very first import; `tools/check.sh` runs a warm-up import and checks the second.
- **Free packs:** OpenGameArt (Quaternius, CC0) is reachable from the cloud session; kenney.nl is not. `tools/fetch_assets.py` + `tools/asset_sources.json` fetch both (Kenney via the fetch-assets workflow). Only glTF/textures/licences are kept, in `assets/thirdparty/<pack>/`.

## Milestone 2
- **Bazaar brought forward** into M2 (economy needed a coin sink/source); prices drift 0.25 toward base.
- **One gathering building per resource node**; workers gather without carrying (brief no-carry).
- **Settlements** must sit inside own border edge band; buildings keep a gap so workers can walk around.
- **Scholar Hall** is minimal in M2 (trains Scholars for Insight); full role later.
- **Pacing** slower than the brief targets; left for the M9 balance pass rather than hacking costs now.
- **Building art:** Quaternius Medieval Village pieces (CC0) assembled per age and merged with SurfaceTool; only a 34-piece subset ships (`assets/models/kit`, 512 px textures); the full pack stays out of git.
- **Workers** are procedural low-poly until M3 brings animated Quaternius characters.
- **Demolish** asks for confirmation and refunds 50 %; cancelling an unfinished building refunds 100 %. The Capital cannot be demolished.
- **Opponents** run the scripted EconomyBot until the real AI milestone.

## Milestone 3
- **Pacing:** fixed now rather than in M9 (owner asked): worker rates harvest 36 / lumber 18 / ore 16 per min, Capital tax 42, Settlement tax 16, cheaper Bronze/Crowns advance. Bronze 6.4 min, Crowns 12.6 min in the scripted run.
- **Animation tech:** bone-matrix textures (one row per frame, 3 texels per bone) + GPU skinning in a MultiMesh shader, instead of per-vertex VAT: far smaller textures for the same clips and one draw call per model. INSTANCE_CUSTOM carries frame A/B, blend, team and death sink.
- **Unit models:** Worker/Scholar/Trade cart = Monk; Spear and Light cavalry = Rogue; Line infantry and Heavy cavalry = Warrior; Ranged = Ranger; General = Cleric on a horse. Riders use the run pose with legs bent forward (no riding clip in the pack). Siege is a procedural ram with a team roof. Same models in every age; age look changes in a later art pass.
- **Team colour** comes from a hue/whiteness mask baked into the atlas alpha; the Warrior's mask is weak (accepted for now).
- **Capture is basic:** an eligible unit standing on an undefended enemy building flips or destroys it per `capture_*` rules; the Capital hold countdown and flag-swap moment are M4.
- **Defeat:** a player with no Settlement left is out; last player standing wins. Allied victory comes with diplomacy (M5).
- **Diplomacy:** everyone is at war with everyone until M5; Early Peace timer only delays AI attacks.
- **Walls:** a line is split into 3 m segments; the middle segment of a 4+ segment line becomes a Gate (owner passes). Projectiles are not blocked by walls yet (data flag kept).
- **AI difficulty** is read from `ai.json` (`normal` default); MatchConfig has no difficulty choice until the setup screen (M6).
- **Shots/arrows** are visual only: damage is applied at fire time in the sim (deterministic), the projectile just flies to the target.
- **Asset sources:** the two Quaternius zips were downloaded by hand (fetch URLs 404); they stay out of git in `assets/thirdparty/_src/` (with `.gdignore`), only baked outputs are committed (4.5 MB).

## Look sample (battle beside a town)
- **Purpose:** owner found the M3 art and UI cheap and asked for a real in-game sample with no AI-generated art. Rules, AI and economy are unchanged. Approved by the owner on 26 Dec 2026 ("I love it"): the whole game is built in this look from M4 on.
- **Everything in the look kit is made by our own code** (`tools/look/`), so there is no third-party licence to track. Free packs could not be downloaded from the build machine.
- **Camera now rotates** (two-finger twist, 7 degree dead zone; compass button turns back north). This replaces the fixed-angle rule of the brief at the owner's request.
- **Who is who:** each player has a strong body colour, a coloured ground ring and coloured roofs/flags; own workers wear straw hats and carry a tool badge; the attack alert names the colour and nation and has a Show button.
- **Selecting:** All soldiers button, box-select button, army groups 1-3, Retreat; every bottom menu has an X.
- **Buildings:** from Age of Crowns up they use the look kit. Dawn and Bronze buildings still use the old kit. Later ages reuse the Crowns set until they get their own.
- **Unit models:** one set for all ages and nations for now; national details are later art work.
- **Units:** same technique as M3 (bone-matrix textures, one MultiMesh per model), but no colour textures and a lighter far model.
- **Props around the town** (tents, stalls, houses, braziers) are dressing: they block nobody and are only placed by the sample.
- **The sample scene is staged:** town, armies and wounds are set up at the start and the rival bots are off. Movement, fighting, damage, alerts and HUD are the game's own.

## Milestone 4 (Dec 2026)
- Dawn and Bronze buildings reuse the Crowns look-kit models; the world shader swaps texture layers by `age_style` (Dawn: stone->planks, tiles->straw, cobbles->earth; Bronze: stone->plaster, terracotta tiles). One model set, no extra draw calls or downloads.
- Look kit python needs `bpy` + `mathutils.bvhtree` (Blender) only for baked occlusion. The Monument model was made without Blender using a stand-in that only occludes against the ground.
- Trade cart income is a deterministic rate (Coin/min per cart on a valid route, ∝ distance), paid inside the Coin cap; carts can be killed.
- `SimBuilding.capital_of` keeps who founded a Capital; `is_capital` means "current owner's Capital". Teams (`PlayerState.team`) exist for allied victory before diplomacy (M5).
- Units of a defeated nation stay on the map idle and cannot capture.
- Test tools (cheat, Sandbox, FPS label) sit behind `TestTools.ENABLED` in `scripts/core/test_tools.gd`.
