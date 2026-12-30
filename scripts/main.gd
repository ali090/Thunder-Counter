extends Node2D

const FLOOR_Y := 640.0
const GOAL_W := 170.0
const GOAL_H := 330.0
const PLAYER_HALF_H := 112.0
const WORLD_W := 2800.0
const BG_FLOOR_PX := 520.0     # image row that lines up with the game floor
const ZOOM_MAX := 1.0
const CAM_MARGIN := 560.0
const MATCH_SECONDS := 90.0
const USE_3D := true          # false = the original flat 2D look

enum State { MENU, COUNTDOWN, PLAY, GOAL, ENDED }

var W := WORLD_W
var H := 720.0

var cam: Camera2D
var fx: Fx
var bg_top := 0.0
var bg_bottom := 0.0
var _punch := 0.0
var ball: Ball
var p1: Player
var p2: Player
var controls: TouchControls
var score := [0, 0]
var score_label: Label
var timer_label: Label
var msg_label: Label
var menu_root: Control
var end_root: Control
var end_title: Label
var end_sub: Label

var state := State.MENU
var level := "normal"
var time_left := MATCH_SECONDS
var golden := false
var view3d: View3D
var ai1: AIController      # only used by --autotest
var ai2: AIController
var autotest := false
var _log_t := 0.0
var _stuck_time := 0.0
var _hitstop := false


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--autotest"):
			autotest = true
			var parts := a.split("=")
			if parts.size() > 1:
				level = parts[1]
	_build_world()
	_build_actors()
	_build_hud()
	_build_camera()
	if "--shots" in OS.get_cmdline_user_args():
		_shots()
	if USE_3D:
		view3d = View3D.new()
		add_child(view3d)
		view3d.setup(self)
	_reset_positions()
	_update_camera(1.0, true)
	ball.freeze = true
	if autotest:
		_start_match(level)
	else:
		_show_menu()


# --------------------------------------------------------------- camera

func _build_camera() -> void:
	cam = Camera2D.new()
	add_child(cam)
	cam.make_current()


func _process(delta: float) -> void:
	if cam != null:
		_update_camera(delta, false)
	_process_hud()


func _update_camera(delta: float, snap: bool) -> void:
	var vs := get_viewport_rect().size
	var left := minf(ball.global_position.x, minf(p1.global_position.x, p2.global_position.x))
	var right := maxf(ball.global_position.x, maxf(p1.global_position.x, p2.global_position.x))
	var zoom_min := vs.x / W
	var z := clampf(vs.x / (right - left + CAM_MARGIN), zoom_min, ZOOM_MAX)
	var zoom_target := Vector2(z + _punch, z + _punch)
	_punch = move_toward(_punch, 0.0, delta * 0.35)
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
	if not USE_3D:
		_build_background()
	_build_collision()


func _build_background() -> void:
	var bg := Sprite2D.new()
	bg.texture = load("res://assets/bg_rooftop.jpeg")
	bg.centered = false
	var k := WORLD_W / float(bg.texture.get_width())
	bg.scale = Vector2(k, k)
	bg.position = Vector2(0.0, FLOOR_Y - BG_FLOOR_PX * k)
	bg.z_index = -10
	add_child(bg)
	bg_top = bg.position.y
	bg_bottom = bg.position.y + bg.texture.get_height() * k


func _build_collision() -> void:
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
	if USE_3D:
		return
	# Fill above and below the background picture
	draw_rect(Rect2(-200.0, -2400.0, W + 400.0, 2400.0 + bg_top), Color("946c7b"))
	draw_rect(Rect2(-200.0, bg_bottom - 2.0, W + 400.0, 1400.0), Color("756461"))
	# Centre line and distance marks on the floor
	draw_line(Vector2(W / 2.0, FLOOR_Y - 6.0), Vector2(W / 2.0, FLOOR_Y + 70.0), Color(1, 1, 1, 0.35), 4.0)
	for mx in range(200, int(W), 200):
		draw_line(Vector2(mx, FLOOR_Y + 4.0), Vector2(mx, FLOOR_Y + 24.0), Color(1, 1, 1, 0.18), 3.0)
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
	ball.floor_y = FLOOR_Y
	add_child(ball)
	fx = Fx.new()
	add_child(fx)

	p1 = Player.new()
	p1.facing = 1
	p1.floor_y = FLOOR_Y
	p1.fx = fx
	add_child(p1)
	p1.ball = ball
	p1.ball_kicked.connect(_on_ball_kicked)

	# Opponent (driven by AIController)
	p2 = Player.new()
	p2.facing = -1
	p2.hue_shift = 0.5
	p2.aura_color = Color(0.6, 0.85, 1.0)
	p2.floor_y = FLOOR_Y
	p2.fx = fx
	p2.ball_kicked.connect(_on_ball_kicked)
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

	timer_label = Label.new()
	timer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	timer_label.add_theme_font_size_override("font_size", 46)
	timer_label.add_theme_color_override("font_outline_color", Color.BLACK)
	timer_label.add_theme_constant_override("outline_size", 6)
	layer.add_child(timer_label)
	timer_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	timer_label.offset_top = 86.0

	_build_menu(layer)
	_build_end_screen(layer)


func _make_overlay(layer: CanvasLayer) -> Control:
	var root := Control.new()
	layer.add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shade := ColorRect.new()
	shade.color = Color(0.05, 0.07, 0.15, 0.75)
	root.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return root


func _make_button(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(320.0, 84.0)
	b.add_theme_font_size_override("font_size", 40)
	b.pressed.connect(cb)
	return b


func _make_label(text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color("1d2747"))
	l.add_theme_constant_override("outline_size", 10)
	return l


func _build_menu(layer: CanvasLayer) -> void:
	menu_root = _make_overlay(layer)
	var center := CenterContainer.new()
	menu_root.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 14)
	center.add_child(vb)
	vb.add_child(_make_label("THUNDER COUNTER", 84, Color("ffd23d")))
	vb.add_child(_make_label("Choose difficulty", 36, Color.WHITE))
	for lv in ["easy", "normal", "hard"]:
		vb.add_child(_make_button(lv.to_upper(), _start_match.bind(lv)))
	menu_root.visible = false


func _build_end_screen(layer: CanvasLayer) -> void:
	end_root = _make_overlay(layer)
	var center := CenterContainer.new()
	end_root.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 14)
	center.add_child(vb)
	end_title = _make_label("", 110, Color("ffd23d"))
	end_sub = _make_label("", 48, Color.WHITE)
	vb.add_child(end_title)
	vb.add_child(end_sub)
	vb.add_child(_make_button("REMATCH", func(): _start_match(level)))
	vb.add_child(_make_button("MENU", _show_menu))
	end_root.visible = false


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
	if state == State.PLAY:
		if autotest:
			ai1.update(delta)
			p1.set_inputs(ai1.move_x, ai1.aim, ai1.jump, ai1.kick)
		else:
			var inp := _gather_input()
			p1.set_inputs(inp["move"], inp["aim"], inp["jump"], inp["kick"])
		ai2.update(delta)
		p2.set_inputs(ai2.move_x, ai2.aim, ai2.jump, ai2.kick)
		_check_ball(delta)
		_tick_clock(delta)
	else:
		p1.set_inputs(0.0, Vector2.ZERO, false, false)
		p2.set_inputs(0.0, Vector2.ZERO, false, false)
		if state == State.GOAL:
			_check_ball(delta)
	if autotest:
		_autotest_log(delta)


func _tick_clock(delta: float) -> void:
	if golden:
		return
	time_left = maxf(0.0, time_left - delta)
	if time_left <= 0.0:
		if score[0] == score[1]:
			golden = true
			_flash_message("GOLDEN GOAL!", 1.6)
		else:
			_end_match()


func _process_hud() -> void:
	if golden:
		timer_label.text = "GOLDEN GOAL"
		timer_label.add_theme_color_override("font_color", Color("ffd23d"))
	else:
		timer_label.text = str(ceili(time_left))
		var low := time_left <= 10.0 and state != State.MENU
		timer_label.add_theme_color_override("font_color", Color("ff5a4d") if low else Color.WHITE)
	timer_label.visible = state == State.PLAY or state == State.GOAL or state == State.COUNTDOWN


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
	if state != State.PLAY or body != ball:
		return
	state = State.GOAL
	var scorer := 1 if side == 0 else 0
	score[scorer] += 1
	_update_score()
	msg_label.text = "GOAL!"
	msg_label.visible = true
	var winner: Player = p1 if scorer == 0 else p2
	var loser: Player = p2 if scorer == 0 else p1
	winner.show_pose("win", 1.5)
	loser.show_pose("hurt", 1.5)
	fx.burst(ball.global_position, Color(1.0, 0.9, 0.35), 1.6)
	_punch = 0.12
	_slowmo(0.3, 0.55)
	if autotest:
		print("GOAL for player %d at t=%.1f  score %s" % [scorer + 1, MATCH_SECONDS - time_left, str(score)])
	await get_tree().create_timer(1.6).timeout
	msg_label.visible = false
	if state != State.GOAL:
		return
	if golden:
		_end_match()
	else:
		_reset_positions()
		state = State.PLAY


func _slowmo(scale: float, seconds: float) -> void:
	if _hitstop:
		return
	_hitstop = true
	Engine.time_scale = scale
	await get_tree().create_timer(seconds, true, false, true).timeout
	Engine.time_scale = 1.0
	_hitstop = false


func _flash_message(text: String, seconds: float) -> void:
	msg_label.text = text
	msg_label.visible = true
	await get_tree().create_timer(seconds).timeout
	if state == State.PLAY or state == State.GOAL:
		msg_label.visible = false


# ------------------------------------------------------------ match flow

func _show_menu() -> void:
	state = State.MENU
	end_root.visible = false
	menu_root.visible = true
	controls.enabled = false
	msg_label.visible = false
	score = [0, 0]
	_update_score()
	golden = false
	time_left = MATCH_SECONDS
	_reset_positions()
	ball.freeze = true


func _start_match(lv: String) -> void:
	level = lv
	menu_root.visible = false
	end_root.visible = false
	score = [0, 0]
	_update_score()
	golden = false
	time_left = MATCH_SECONDS
	Engine.time_scale = 1.0
	_hitstop = false

	ai2 = AIController.new()
	ai2.me = p2
	ai2.opp = p1
	ai2.ball = ball
	ai2.dir = -1
	ai2.world_w = W
	ai2.floor_y = FLOOR_Y
	ai2.enemy_goal_x = GOAL_W * 0.5
	ai2.configure(lv)
	if autotest:
		ai1 = AIController.new()
		ai1.me = p1
		ai1.opp = p2
		ai1.ball = ball
		ai1.dir = 1
		ai1.world_w = W
		ai1.floor_y = FLOOR_Y
		ai1.enemy_goal_x = W - GOAL_W * 0.5
		ai1.configure("normal")
	_countdown()


func _countdown() -> void:
	state = State.COUNTDOWN
	controls.enabled = true
	_reset_positions()
	ball.freeze = true
	for t in ["3", "2", "1", "GO!"]:
		msg_label.text = t
		msg_label.visible = true
		await get_tree().create_timer(0.35 if autotest else 0.7).timeout
		if state != State.COUNTDOWN:
			return
	msg_label.visible = false
	ball.freeze = false
	ai2.reset()
	if ai1 != null:
		ai1.reset()
	state = State.PLAY


func _end_match() -> void:
	state = State.ENDED
	controls.enabled = false
	msg_label.visible = false
	var won: bool = score[0] > score[1]
	end_title.text = "YOU WIN!" if won else "YOU LOSE"
	end_title.add_theme_color_override("font_color", Color("ffd23d") if won else Color("ff6b5d"))
	end_sub.text = "%d - %d   (%s)" % [score[0], score[1], level.to_upper()]
	end_root.visible = true
	if autotest:
		print("MATCH END score %s golden=%s" % [str(score), str(golden)])
		get_tree().quit()


func _autotest_log(delta: float) -> void:
	_log_t += delta
	if _log_t >= 5.0:
		_log_t = 0.0
		print("state=%d t=%.0f ball=(%.0f,%.0f) p1=(%.0f,%.0f) p2=(%.0f,%.0f) score=%s" % [
			state, time_left, ball.global_position.x, ball.global_position.y,
			p1.global_position.x, p1.global_position.y,
			p2.global_position.x, p2.global_position.y, str(score)])


func _on_ball_kicked(ratio: float) -> void:
	_shake(3.0 + ratio * 8.0)
	var special := ratio >= 0.85
	var col := Color(0.75, 0.95, 1.0) if special else Color(1.0, 0.9, 0.35)
	fx.burst(ball.global_position, col, 0.5 + ratio * (1.1 if special else 0.7))
	_punch = 0.02 + ratio * 0.05
	if ratio > 0.4 and not _hitstop:
		_hit_stop(0.04 + ratio * 0.07)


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
	ball.global_position = pos
	ball.clear_trail()
	PhysicsServer2D.body_set_state(ball.get_rid(), PhysicsServer2D.BODY_STATE_TRANSFORM,
		Transform2D(0.0, pos))
	ball.linear_velocity = Vector2.ZERO
	ball.angular_velocity = 0.0


func _reset_positions() -> void:
	_reset_ball()
	p1.global_position = Vector2(W * 0.33, FLOOR_Y - PLAYER_HALF_H)
	p1.reset_state()
	p1.facing = 1
	p2.global_position = Vector2(W * 0.67, FLOOR_Y - PLAYER_HALF_H)
	p2.reset_state()
	p2.facing = -1
