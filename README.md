# Thunder Counter | رد الصاعقة

2D anime-style soccer game for mobile, built with Godot 4.8 (Mobile renderer).

## Phase 2 (current): match against the computer

- Start screen: pick EASY / NORMAL / HARD, then a 3-2-1-GO countdown
- 90 second match, score shown at the top, timer turns red in the last 10 seconds
- Tied at time up = GOLDEN GOAL (first goal wins)
- End screen with REMATCH and MENU

Controls:
- Left side of the screen: floating stick (move + aim the kick)
- JUMP: tap = jump, tap again in the air = double jump, hold while falling = light glide
- KICK: hold to charge, release to kick in the stick direction (full charge = special pose)
- In the air: stick down + KICK = ground slam

Animation: pose frames + cross-fade, run bob and lean, squash and stretch, kick lunge and swoosh, charge aura and lightning, afterimages, dust, impact bursts, ball trail, floor shadows, goal celebration poses with slow motion.

Desktop testing: arrows/WASD to move and aim, Space/Z = jump, X/J = kick.

The computer player lives in `scripts/ai_controller.gd`. It gives the same four inputs a human gives.
Headless self-test (AI vs AI): `godot --headless --fixed-fps 60 --quit-after 14000 -- --autotest=normal`

## Updating the project from GitHub (inside Godot)

The `GitHub Sync` plugin (addons/github_sync) is enabled in this project. In the editor press the **Sync** button
in the top bar (or Project > Tools > Sync from GitHub). It checks the latest commit on `main`, downloads the
repository and adds, updates and removes files in the project. Press it after every update from Claude.
It does not touch the plugin itself, so updating the plugin needs a manual ZIP once.
If `project.godot` changed, close and reopen the project.

## Run

Open the folder in Godot 4.8 and press Play. The game is landscape only.

## Roadmap

1. Movement, ball feel, character art (done)
2. Computer opponent, 90-second timer, score, golden goal (done)
3. Special shot and counter
4. Wind stadium
5. Anime art and effects

## 2.5D view (experimental)
`USE_3D := true` in `scripts/main.gd` switches on the 3D view (`scripts/view3d.gd`): a 3D stadium
(`models/stadium.glb`) and 3D characters (Nagi test model + Mixamo clips from `anim/`, retargeted by
`scripts/retarget.gd`). Physics, AI and controls stay 2D; an orthographic camera mirrors the 2D camera.
Set it to `false` for the original flat look. Meshy exports use `KHR_mesh_quantization`, which Godot
cannot import: convert them with `python3 tools/dequant.py in.glb out.glb` (converted copies are in `models/`).
