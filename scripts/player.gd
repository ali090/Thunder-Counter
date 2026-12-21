extends CharacterBody2D
class_name Player

signal ball_kicked(power_ratio: float)

const SPEED := 430.0
const ACCEL := 3200.0
const GRAVITY := 2100.0
const JUMP_VELOCITY := -860.0
const MAX_JUMPS := 2
const GLIDE_GRAVITY_SCALE := 0.28
const GLIDE_MAX_FALL := 260.0
const SLAM_SPEED := 1500.0
const KICK_MIN := 820.0
const KICK_MAX := 1550.0
const CHARGE_TIME := 0.8
const KICK_WINDOW := 0.2
const KICK_REACH := 95.0

@export var body_color := Color("e8590c")
@export var accent_color := Color("ffd23d")
@export var hair_color := Color("2b2118")
@export var facing := 1

var ball: RigidBody2D

# Inputs, set every physics frame by main.gd
var move_x := 0.0
var aim := Vector2.ZERO
var jump_held := false
var kick_held := false

var jumps_left := MAX_JUMPS
var charge := 0.0
var kick_timer := 0.0
var kick_power := 0.0
var kick_dir := Vector2.RIGHT
var ball_hit_this_kick := false
var slamming := false

var _prev_jump := false
var _prev_kick := false
var _anim := 0.0


func _ready() -> void:
	var shape := CapsuleShape2D.new()
	shape.radius = 28.0
	shape.height = 130.0
	var cs := CollisionShape2D.new()
	cs.shape = shape
	add_child(cs)
	collision_layer = 4          # players
	collision_mask = 1 | 2       # world + ball


func set_inputs(m: float, a: Vector2, j: bool, k: bool) -> void:
	move_x = m
	aim = a
	jump_held = j
	kick_held = k


func _physics_process(delta: float) -> void:
	var jump_pressed := jump_held and not _prev_jump
	var kick_released := _prev_kick and not kick_held
	_prev_jump = jump_held
	_prev_kick = kick_held

	# Horizontal movement
	velocity.x = move_toward(velocity.x, move_x * SPEED, ACCEL * delta)
	if absf(move_x) > 0.2:
		facing = 1 if move_x > 0.0 else -1

	# Gravity (with light glide while jump is held on the way down)
	if is_on_floor():
		jumps_left = MAX_JUMPS
		slamming = false
	else:
		var g := GRAVITY
		var gliding := jump_held and velocity.y > 0.0 and not slamming
		if gliding:
			g *= GLIDE_GRAVITY_SCALE
		velocity.y += g * delta
		if gliding and velocity.y > GLIDE_MAX_FALL:
			velocity.y = GLIDE_MAX_FALL

	# Jump / double jump
	if jump_pressed and jumps_left > 0:
		velocity.y = JUMP_VELOCITY
		jumps_left -= 1
		slamming = false

	# Kick: hold to charge, release to kick
	if kick_held:
		charge = minf(charge + delta, CHARGE_TIME)
	if kick_released:
		_do_kick()
		charge = 0.0
	if kick_timer > 0.0:
		kick_timer -= delta
		_try_hit_ball()

	move_and_slide()
	_push_ball()


func _do_kick() -> void:
	var a := aim
	if a.length() < 0.35:
		a = Vector2(facing, -0.35)
	kick_dir = a.normalized()
	kick_power = lerpf(KICK_MIN, KICK_MAX, charge / CHARGE_TIME)
	kick_timer = KICK_WINDOW
	ball_hit_this_kick = false
	if absf(kick_dir.x) > 0.25:
		facing = 1 if kick_dir.x > 0.0 else -1
	# Ground slam: in the air, stick down + kick
	if not is_on_floor() and aim.y > 0.6 and absf(aim.x) < 0.6:
		slamming = true
		velocity.y = SLAM_SPEED


func _try_hit_ball() -> void:
	if ball == null or ball_hit_this_kick:
		return
	var foot := global_position + Vector2(facing * 40.0, 40.0)
	if foot.distance_to(ball.global_position) <= KICK_REACH:
		ball.linear_velocity = kick_dir * kick_power + Vector2(velocity.x * 0.3, 0.0)
		ball.angular_velocity = kick_dir.x * 8.0
		ball_hit_this_kick = true
		ball_kicked.emit((kick_power - KICK_MIN) / (KICK_MAX - KICK_MIN))


func _push_ball() -> void:
	for i in get_slide_collision_count():
		var c := get_slide_collision(i)
		var col := c.get_collider()
		if col is RigidBody2D:
			col.apply_central_impulse(-c.get_normal() * 120.0 + Vector2(velocity.x * 0.25, 0.0))


func _process(delta: float) -> void:
	_anim += delta * (absf(velocity.x) / SPEED) * 12.0
	queue_redraw()


func _draw() -> void:
	var f := float(facing)
	var skin := Color("ffd9b8")
	var dark := Color("1d2747")
	var on_floor := is_on_floor()
	var t := Time.get_ticks_msec() * 0.012

	# Scarf (trails behind movement)
	var trail := clampf(-velocity.x * 0.04, -30.0, 30.0)
	var sway := sin(t) * 6.0
	draw_polyline(PackedVector2Array([
		Vector2(-f * 12.0, -24.0),
		Vector2(-f * 38.0 + trail, -20.0 + sway),
		Vector2(-f * 62.0 + trail * 1.6, -12.0 - sway),
	]), accent_color, 7.0)

	# Legs
	var swing := sin(_anim) * 16.0 if on_floor else 8.0
	var lift := 0.0 if on_floor else 8.0
	var foot_back := Vector2(-10.0 * f - swing, 62.0 - lift)
	var foot_front := Vector2(10.0 * f + swing, 62.0 - lift * 0.5)
	if kick_timer > 0.0:
		var k := 1.0 - kick_timer / KICK_WINDOW
		foot_front = Vector2(f * (30.0 + 40.0 * k), 40.0 - 14.0 * k)
	draw_line(Vector2(-4.0 * f, 20.0), foot_back, dark, 12.0)
	draw_line(Vector2(4.0 * f, 20.0), foot_front, dark, 12.0)
	draw_circle(foot_back, 8.0, accent_color)
	draw_circle(foot_front, 8.0, accent_color)

	# Torso
	draw_colored_polygon(PackedVector2Array([
		Vector2(-19.0, -24.0), Vector2(19.0, -24.0),
		Vector2(14.0, 24.0), Vector2(-14.0, 24.0),
	]), body_color)
	draw_line(Vector2(-15.0, 14.0), Vector2(15.0, 14.0), accent_color, 5.0)

	# Arms
	var arm_swing := sin(_anim) * 8.0
	draw_line(Vector2(0.0, -16.0), Vector2(-f * 20.0, 4.0 - arm_swing), skin, 9.0)
	draw_line(Vector2(0.0, -16.0), Vector2(f * 22.0, 6.0 + arm_swing), skin, 9.0)

	# Head
	draw_circle(Vector2(0.0, -44.0), 20.0, skin)
	var hair := PackedVector2Array([
		Vector2(-22.0, -46.0), Vector2(-18.0, -70.0), Vector2(-6.0, -56.0),
		Vector2(2.0, -80.0), Vector2(10.0, -58.0), Vector2(22.0, -72.0),
		Vector2(24.0, -44.0),
	])
	for i in hair.size():
		hair[i] = Vector2(hair[i].x * f, hair[i].y)
	draw_colored_polygon(hair, hair_color)
	draw_line(Vector2(-19.0, -52.0), Vector2(19.0, -52.0), accent_color, 5.0)

	# Face (anime-style eye, determined brow)
	draw_circle(Vector2(f * 9.0, -41.0), 5.5, Color.WHITE)
	draw_circle(Vector2(f * 11.0, -41.0), 3.0, dark)
	draw_line(Vector2(f * 3.0, -48.0), Vector2(f * 15.0, -45.0), dark, 3.0)
