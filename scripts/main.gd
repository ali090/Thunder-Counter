extends Node2D

const FLOOR_Y := 640.0
const GOAL_W := 150.0
const GOAL_H := 270.0
const PLAYER_HALF_H := 65.0
const WORLD_W := 2600.0
const ZOOM_MAX := 0.9
const CAM_MARGIN := 700.0

var W := WORLD_W
var H := 720.0

var cam: Camera2D
var ball: Ball
var p1: Player
var p2: Player
var controls: TouchControls
var score := [0, 0]
var score_label: Label
var msg_label: Label
var goal_lock := false
var _stuck_time := 0.0
var _hitstop := false


func _ready() -> void:
	_build_world()
	_build_actors()
	_build_hud()
	_build_camera()
	_reset_positions()
	_update_camera(1.0, true)


# --------------------------------------------------------------- camera

func _build_camera() -> void:
	cam = Camera2D.new()
	add_child(cam)
	cam.make_current()


func _process(delta: float) -> void:
	if cam != null:
		_update_camera(delta, false)


func _update_camera(delta: float, snap: bool) -> void:
	var vs := get_viewport_rect().size
	var left := minf(ball.global_position.x, minf(p1.global_position.x, p2.global_position.x))
	var right := maxf(ball.global_position.x, maxf(p1.global_position.x, p2.global_position.x))
	var zoom_min := vs.x / W
	var z := clampf(vs.x / (right - left + CAM_MARGIN), zoom_min, ZOOM_MAX)
	var zoom_target := Vector2(z, z)
	var k := 1.0 if snap else clampf(delta * 4.0, 0.0, 1.0)
	cam.zoom = cam.zoom.lerp(zoom_target, k)

	var cz := cam.zoom.x
	var vw := vs.x / cz
	var vh := vs.y / cz
	var tx := (left + right) * 0.5
	if vw >= W:
		tx = W * 0.5
	else:
		tx = clampf(tx, vw * 0.5, W - vw * 0.5)
	# Floor sits at about 88% of the screen height; follow the ball when it flies high
	var base_y := FLOOR_Y - 0.38 * vh
	var ty := minf(base_y, ball.global_position.y - 120.0 + vh * 0.5)
	cam.global_position = cam.global_position.lerp(Vector2(tx, ty), k)


# ---------------------------------------------------------------- world

func _box(parent: Node, center: Vector2, size: Vector2) -> void:
	var shape := RectangleShape2D.new()
	shape.size = size
	var cs := CollisionShape2D.new()
	cs.shape = shape
	cs.position = center
	parent.add_child(cs)


func _build_world() -> void:
	var world := StaticBody2D.new()
	world.collision_layer = 1
	world.collision_mask = 0
	add_child(world)
	_box(world, Vector2(W / 2.0, FLOOR_Y + 100.0), Vector2(W + 400.0, 200.0))      # floor
	_box(world, Vector2(-100.0, FLOOR_Y - 800.0), Vector2(200.0, 2000.0))          # left wall
	_box(world, Vector2(W + 100.0, FLOOR_Y - 800.0), Vector2(200.0, 2000.0))       # right wall
	_box(world, Vector2(W / 2.0, -500.0), Vector2(W + 400.0, 200.0))               # ceiling
	_box(world, Vector2(GOAL_W / 2.0, FLOOR_Y - GOAL_H), Vector2(GOAL_W, 14.0))    # left crossbar
	_box(world, Vector2(W - GOAL_W / 2.0, FLOOR_Y - GOAL_H), Vector2(GOAL_W, 14.0)) # right crossbar

	_make_goal_zone(Vector2(GOAL_W / 2.0, FLOOR_Y - GOAL_H / 2.0 + 5.0), 0)
	_make_goal_zone(Vector2(W - GOAL_W / 2.0, FLOOR_Y - GOAL_H / 2.0 + 5.0), 1)


func _make_goal_zone(center: Vector2, side: int) -> void:
	var area := Area2D.new()
	area.collision_layer = 0
	area.collision_mask = 2
	area.monitorable = false
	_box(area, center, Vector2(GOAL_W - 20.0, GOAL_H - 24.0))
	add_child(area)
	area.body_entered.connect(_on_goal.bind(side))


func _draw() -> void:
	# Sky
	draw_polygon(
		PackedVector2Array([Vector2(0, -1400), Vector2(W, -1400), Vector2(W, FLOOR_Y), Vector2(0, FLOOR_Y)]),
		PackedColorArray([Color("1d2747"), Color("1d2747"), Color("f0a070"), Color("f0a070")]))
	draw_circle(Vector2(W * 0.72, 150.0), 90.0, Color(1.0, 0.93, 0.7, 0.9))
	# Skyline
	var x := 0.0
	var i := 0
	while x < W:
		var bw := 70.0 + float((i * 37) % 60)
		var bh := 120.0 + float((i * 53) % 170)
		draw_rect(Rect2(x, FLOOR_Y - bh, bw, bh), Color("1d2747"))
		x += bw + 6.0
		i += 1
	# Rooftop floor
	draw_rect(Rect2(0, FLOOR_Y, W, 1200.0), Color("4a5568"))
	draw_rect(Rect2(0, FLOOR_Y, W, 8.0), Color("e2e8f0"))
	draw_line(Vector2(W / 2.0, FLOOR_Y), Vector2(W / 2.0, FLOOR_Y + 80.0), Color(1, 1, 1, 0.6), 4.0)
	for mx in range(200, int(W), 200):
		draw_line(Vector2(mx, FLOOR_Y + 8.0), Vector2(mx, FLOOR_Y + 34.0), Color(1, 1, 1, 0.25), 3.0)
	# Fence
	for fx in range(0, int(W), 40):
		draw_line(Vector2(fx, FLOOR_Y - 90.0), Vector2(fx, FLOOR_Y), Color(0.1, 0.12, 0.2, 0.5), 2.0)
	draw_line(Vector2(0, FLOOR_Y - 90.0), Vector2(W, FLOOR_Y - 90.0), Color(0.1, 0.12, 0.2, 0.5), 3.0)
	# Goals
	_draw_goal(0.0, 1.0)
	_draw_goal(W, -1.0)


func _draw_goal(edge_x: float, dir: float) -> void:
	var top := FLOOR_Y - GOAL_H
	var net := Color(1, 1, 1, 0.3)
	for k in range(0, int(GOAL_H), 25):
		draw_line(Vector2(edge_x, top + k), Vector2(edge_x + dir * GOAL_W, top + k), net, 1.5)
	for k in range(0, int(GOAL_W), 25):
		draw_line(Vector2(edge_x + dir * k, top), Vector2(edge_x + dir * k, FLOOR_Y), net, 1.5)
	var post_x := edge_x + dir * GOAL_W
	draw_line(Vector2(edge_x, top), Vector2(post_x, top), Color.WHITE, 10.0)
	draw_line(Vector2(post_x, top), Vector2(post_x, FLOOR_Y), Color.WHITE, 10.0)


# --------------------------------------------------------------- actors

func _build_actors() -> void:
	ball = Ball.new()
	add_child(ball)

	p1 = Player.new()
	p1.facing = 1
	add_child(p1)
	p1.ball = ball
	p1.ball_kicked.connect(_on_ball_kicked)

	# Opponent: passive dummy for now (computer AI comes in phase 2)
	p2 = Player.new()
	p2.facing = -1
	p2.body_color = Color("1c7ed6")
	p2.accent_color = Color("74c0fc")
	p2.hair_color = Color("e8e8f0")
	add_child(p2)
	p2.ball = ball


func _build_hud() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 10
	add_child(layer)

	controls = TouchControls.new()
	controls.player = p1
	layer.add_child(controls)

	score_label = Label.new()
	score_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	score_label.add_theme_font_size_override("font_size", 64)
	score_label.add_theme_color_override("font_outline_color", Color.BLACK)
	score_label.add_theme_constant_override("outline_size", 8)
	layer.add_child(score_label)
	score_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	score_label.offset_top = 10.0
	_update_score()

	msg_label = Label.new()
	msg_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	msg_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	msg_label.add_theme_font_size_override("font_size", 120)
	msg_label.add_theme_color_override("font_color", Color("ffd23d"))
	msg_label.add_theme_color_override("font_outline_color", Color("1d2747"))
	msg_label.add_theme_constant_override("outline_size", 16)
	msg_label.visible = false
	layer.add_child(msg_label)
	msg_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var title := Label.new()
	title.text = "Thunder Counter - Phase 1"
	title.add_theme_font_size_override("font_size", 20)
	title.modulate = Color(1, 1, 1, 0.6)
	layer.add_child(title)
	title.position = Vector2(16.0, 10.0)


func _update_score() -> void:
	score_label.text = "%d  -  %d" % [score[0], score[1]]


# ----------------------------------------------------------------- loop

func _gather_input() -> Dictionary:
	var kx := 0.0
	var ky := 0.0
	if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT):
		kx -= 1.0
	if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT):
		kx += 1.0
	if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP):
		ky -= 1.0
	if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN):
		ky += 1.0

	var aim := controls.stick_vec
	if aim.length() < 0.01:
		aim = Vector2(kx, ky)
		if aim.length() > 1.0:
			aim = aim.normalized()

	var move := 0.0
	if absf(aim.x) > 0.25:
		move = clampf(aim.x * 1.3, -1.0, 1.0)

	var jump := controls.jump_down or Input.is_physical_key_pressed(KEY_SPACE) \
		or Input.is_physical_key_pressed(KEY_Z)
	var kick := controls.kick_down or Input.is_physical_key_pressed(KEY_X) \
		or Input.is_physical_key_pressed(KEY_J)
	return {"move": move, "aim": aim, "jump": jump, "kick": kick}


func _physics_process(delta: float) -> void:
	if goal_lock:
		p1.set_inputs(0.0, Vector2.ZERO, false, false)
	else:
		var inp := _gather_input()
		p1.set_inputs(inp["move"], inp["aim"], inp["jump"], inp["kick"])
	p2.set_inputs(0.0, Vector2.ZERO, false, false)
	_check_ball(delta)


func _check_ball(delta: float) -> void:
	var out := ball.global_position.y > FLOOR_Y + 600.0 or ball.global_position.x < -300.0 \
		or ball.global_position.x > W + 300.0
	# Ball resting on top of a crossbar for too long
	var stuck := ball.linear_velocity.length() < 8.0 and ball.global_position.y < FLOOR_Y - 80.0
	_stuck_time = _stuck_time + delta if stuck else 0.0
	if out or _stuck_time > 2.0:
		_reset_ball()


# ---------------------------------------------------------------- events

func _on_goal(body: Node2D, side: int) -> void:
	if goal_lock or body != ball:
		return
	goal_lock = true
	var scorer := 1 if side == 0 else 0
	score[scorer] += 1
	_update_score()
	msg_label.text = "GOAL!"
	msg_label.visible = true
	await get_tree().create_timer(1.6).timeout
	msg_label.visible = false
	_reset_positions()
	goal_lock = false


func _on_ball_kicked(ratio: float) -> void:
	_shake(3.0 + ratio * 7.0)
	if ratio > 0.5 and not _hitstop:
		_hit_stop(0.04 + ratio * 0.05)


func _hit_stop(duration: float) -> void:
	_hitstop = true
	Engine.time_scale = 0.12
	await get_tree().create_timer(duration, true, false, true).timeout
	Engine.time_scale = 1.0
	_hitstop = false


func _shake(strength: float) -> void:
	var tw := create_tween()
	for i in 4:
		tw.tween_property(cam, "offset",
			Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * strength * 2.0, 0.025)
	tw.tween_property(cam, "offset", Vector2.ZERO, 0.03)


# ---------------------------------------------------------------- resets

func _reset_ball() -> void:
	_stuck_time = 0.0
	var pos := Vector2(W / 2.0, 300.0)
	PhysicsServer2D.body_set_state(ball.get_rid(), PhysicsServer2D.BODY_STATE_TRANSFORM,
		Transform2D(0.0, pos))
	ball.linear_velocity = Vector2.ZERO
	ball.angular_velocity = 0.0


func _reset_positions() -> void:
	_reset_ball()
	p1.global_position = Vector2(W * 0.25, FLOOR_Y - PLAYER_HALF_H)
	p1.velocity = Vector2.ZERO
	p1.facing = 1
	p2.global_position = Vector2(W * 0.75, FLOOR_Y - PLAYER_HALF_H)
	p2.velocity = Vector2.ZERO
	p2.facing = -1
