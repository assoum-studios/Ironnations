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
