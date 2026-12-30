class_name View3D
extends Node
# 2.5D view: the game keeps running in 2D (physics, AI, camera); this node draws
# a 3D stadium and 3D characters into a SubViewport placed behind the 2D layer.
# One 2D pixel = 1/PX world units. The 3D camera is orthographic and mirrors Camera2D.

const PX := 100.0
const TILT_DEG := 12.0
const CHAR_HEIGHT := 2.5            # world units (= 250 px, same as the 2D sprites)
const NAGI_HEIGHT := 10.2           # model units, from the skeleton
const STADIUM := "res://models/stadium.glb"
const NAGI := "res://source/nagi_blue_lock_free_fire_2_styles.glb"
# Calibration of the stadium model against the 2D world (goal mouths -> x = 170 / 2630)
const STAD_SCALE := 38.5
const STAD_POS := Vector3(14.06, 3.373, -0.35)
const Y_K := 1.0 / 0.9781476   # stretch world height so the tilted camera keeps 1 px = 1 px vertically

var main: Node2D
var vp: SubViewport
var cam3: Camera3D
var chars: Array = []     # [{pivot, model, ap, player, anim, style}]


func setup(m: Node2D) -> void:
	main = m
	var layer := CanvasLayer.new()
	layer.layer = -5
	add_child(layer)
	var cont := SubViewportContainer.new()
	cont.stretch = true
	cont.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cont.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(cont)
	vp = SubViewport.new()
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_DISABLED
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.handle_input_locally = false
	cont.add_child(vp)

	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.25, 0.2, 0.35)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(1, 1, 1)
	e.ambient_light_energy = 0.75
	env.environment = e
	vp.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, -28, 0)
	sun.light_energy = 0.9
	sun.shadow_enabled = false
	vp.add_child(sun)

	var st: Node3D = (load(STADIUM) as PackedScene).instantiate()
	st.scale = Vector3(STAD_SCALE, STAD_SCALE * Y_K, STAD_SCALE)
	st.position = Vector3(STAD_POS.x, STAD_POS.y * Y_K, STAD_POS.z)
	vp.add_child(st)

	cam3 = Camera3D.new()
	cam3.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam3.near = 0.1
	cam3.far = 300.0
	vp.add_child(cam3)
	cam3.current = true

	chars.append(_make_char(main.p1, 1))   # white kit (index 1)
	chars.append(_make_char(main.p2, 0))   # black kit (index 0)


func _make_char(p: Player, style: int) -> Dictionary:
	p.visuals_3d = true
	var pivot := Node3D.new()
	vp.add_child(pivot)
	var model: Node3D = (load(NAGI) as PackedScene).instantiate()
	pivot.add_child(model)
	var sks := model.find_children("*", "Skeleton3D", true, false)
	for i in sks.size():
		if i != style:
			var s: Node = sks[i]
			s.get_parent().remove_child(s)
			s.queue_free()
	var sk: Skeleton3D = sks[style]
	var ap := AnimationPlayer.new()
	model.add_child(ap)
	ap.root_node = ap.get_path_to(model)
	Retarget.build(sk, ap, String(model.get_path_to(sk)))
	var ks := CHAR_HEIGHT / NAGI_HEIGHT
	pivot.scale = Vector3(ks, ks * Y_K, ks)
	var d := {"pivot": pivot, "ap": ap, "player": p, "anim": "", "yaw": 0.0}
	_play(d, "idle", 1.0)
	return d


func _play(d: Dictionary, anim: String, speed: float, seek := -1.0, hold := false) -> void:
	var ap: AnimationPlayer = d["ap"]
	if d["anim"] != anim:
		d["anim"] = anim
		ap.play(anim, 0.12)
		if seek >= 0.0:
			ap.seek(seek, true)
	ap.speed_scale = 0.0 if hold else speed


func _process(delta: float) -> void:
	if main == null or main.cam == null:
		return
	# --- camera mirrors Camera2D
	var c2: Camera2D = main.cam
	var vs: Vector2 = main.get_viewport_rect().size
	var t := Vector3(
		(c2.global_position.x + c2.offset.x) / PX,
		(main.FLOOR_Y - c2.global_position.y - c2.offset.y) / PX * Y_K, 0.0)
	var tilt := deg_to_rad(TILT_DEG)
	cam3.size = (vs.y / c2.zoom.y) / PX
	cam3.rotation = Vector3(-tilt, 0.0, 0.0)
	cam3.position = t + cam3.basis * Vector3(0.0, 0.0, 60.0)

	# --- characters follow their 2D bodies
	for d in chars:
		var p: Player = d["player"]
		var f := p.feet_position()
		var pivot: Node3D = d["pivot"]
		pivot.position = Vector3(f.x / PX, (main.FLOOR_Y - f.y) / PX * Y_K, 0.0)
		var target := deg_to_rad(82.0) * float(p.facing)
		d["yaw"] = lerp_angle(d["yaw"], target, clampf(delta * 14.0, 0.0, 1.0))
		pivot.rotation.y = d["yaw"]
		_pick_anim(d, p)


func _pick_anim(d: Dictionary, p: Player) -> void:
	var pose: String = p._cur_pose
	if pose.begins_with("run"):
		_play(d, "run", clampf(absf(p.velocity.x) / Player.SPEED, 0.5, 1.3) * 1.1)
		return
	match pose:
		"jump": _play(d, "jump", 1.6)
		"fall": _play(d, "jump", 1.0, 0.8, true)
		"kick": _play(d, "kick", 2.2)
		"special": _play(d, "special", 1.4)
		"kick_windup": _play(d, "kick", 1.0, 0.12, true)
		"hurt": _play(d, "hurt", 1.0)
		"win": _play(d, "win", 1.0)
		_: _play(d, "idle", 1.0)
