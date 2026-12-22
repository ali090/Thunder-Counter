extends CharacterBody2D
class_name Player

signal ball_kicked(power_ratio: float)

const SPEED := 480.0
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
const KICK_REACH := 120.0
const HALF_HEIGHT := 90.0

# Art: every frame shares one canvas. The anchor is the point between the feet
# (in texture pixels); FIGURE_PX is the standing figure height in texture pixels.
const POSES := ["idle", "run1", "run2", "jump", "fall", "kick", "kick_windup", "special", "hurt", "win"]
const SPRITE_ANCHOR := Vector2(212.25, 525.0)
const FIGURE_PX := 514.0
const FIGURE_HEIGHT := 195.0
const SPRITE_SCALE := FIGURE_HEIGHT / FIGURE_PX

const HUE_SHADER := """
shader_type canvas_item;
uniform float hue_shift = 0.0;
vec3 rgb2hsv(vec3 c) {
	vec4 K = vec4(0.0, -1.0 / 3.0, 2.0 / 3.0, -1.0);
	vec4 p = mix(vec4(c.bg, K.wz), vec4(c.gb, K.xy), step(c.b, c.g));
	vec4 q = mix(vec4(p.xyw, c.r), vec4(c.r, p.yzx), step(p.x, c.r));
	float d = q.x - min(q.w, q.y);
	float e = 1.0e-10;
	return vec3(abs(q.z + (q.w - q.y) / (6.0 * d + e)), d / (q.x + e), q.x);
}
vec3 hsv2rgb(vec3 c) {
	vec4 K = vec4(1.0, 2.0 / 3.0, 1.0 / 3.0, 3.0);
	vec3 p = abs(fract(c.xxx + K.xyz) * 6.0 - K.www);
	return c.z * mix(K.xxx, clamp(p - K.xxx, 0.0, 1.0), c.y);
}
void fragment() {
	vec4 t = texture(TEXTURE, UV);
	vec3 h = rgb2hsv(t.rgb);
	// only strongly saturated pixels (jersey, socks, boots) change colour; skin and hair stay
	float m = smoothstep(0.55, 0.75, h.y) * step(0.25, h.z);
	h.x = fract(h.x + hue_shift * m);
	COLOR = vec4(hsv2rgb(h), t.a);
}
"""

@export var facing := 1
@export var hue_shift := 0.0   # recolours the sprite (used for the opponent)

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

# Visuals
var _tex := {}
var _visual: Node2D
var _sprite: Sprite2D
var _cur_pose := ""
var _run_t := 0.0
var _kick_pose_t := 0.0
var _special_shot := false
var _pose_override := ""
var _pose_time := 0.0
var _sq := 0.0              # squash (+) / stretch (-)
var _was_on_floor := true


func _ready() -> void:
	var shape := CapsuleShape2D.new()
	shape.radius = 30.0
	shape.height = HALF_HEIGHT * 2.0
	var cs := CollisionShape2D.new()
	cs.shape = shape
	add_child(cs)
	collision_layer = 4          # players
	collision_mask = 1 | 2       # world + ball

	for p in POSES:
		_tex[p] = load("res://assets/raad/%s.png" % p)
	_visual = Node2D.new()
	_visual.position = Vector2(0.0, HALF_HEIGHT)   # origin = feet
	add_child(_visual)
	_sprite = Sprite2D.new()
	_sprite.centered = false
	_sprite.offset = -SPRITE_ANCHOR
	_sprite.texture = _tex["idle"]
	_sprite.scale = Vector2(SPRITE_SCALE, SPRITE_SCALE)
	_visual.add_child(_sprite)
	if hue_shift != 0.0:
		var sh := Shader.new()
		sh.code = HUE_SHADER
		var mat := ShaderMaterial.new()
		mat.shader = sh
		mat.set_shader_parameter("hue_shift", hue_shift)
		_sprite.material = mat


func set_inputs(m: float, a: Vector2, j: bool, k: bool) -> void:
	move_x = m
	aim = a
	jump_held = j
	kick_held = k


func reset_state() -> void:
	velocity = Vector2.ZERO
	charge = 0.0
	kick_timer = 0.0
	_kick_pose_t = 0.0
	_prev_kick = false
	_prev_jump = false
	jumps_left = MAX_JUMPS
	slamming = false
	_sq = 0.0


func show_pose(pose_name: String, seconds: float) -> void:
	_pose_override = pose_name
	_pose_time = seconds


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
		_sq = -0.14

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
	_kick_pose_t = 0.32
	_special_shot = charge / CHARGE_TIME >= 0.85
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
	var foot := global_position + Vector2(facing * 60.0, 40.0)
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


# ------------------------------------------------------------- animation

func _pick_pose() -> String:
	if _pose_time > 0.0 and _pose_override != "":
		return _pose_override
	if _kick_pose_t > 0.0:
		return "special" if _special_shot else "kick"
	if kick_held and charge > 0.12:
		return "kick_windup"
	if not is_on_floor():
		return "jump" if velocity.y < 0.0 else "fall"
	if absf(velocity.x) > 40.0:
		return "run1" if int(_run_t) % 2 == 0 else "run2"
	return "idle"


func _process(delta: float) -> void:
	_run_t += delta * (absf(velocity.x) / SPEED) * 9.0
	_pose_time = maxf(0.0, _pose_time - delta)
	_kick_pose_t = maxf(0.0, _kick_pose_t - delta)

	var pose := _pick_pose()
	if pose != _cur_pose:
		_cur_pose = pose
		_sprite.texture = _tex[pose]
	_sprite.scale = Vector2(SPRITE_SCALE * facing, SPRITE_SCALE)

	# Landing squash
	var on_floor := is_on_floor()
	if on_floor and not _was_on_floor:
		_sq = 0.16
	_was_on_floor = on_floor
	_sq = move_toward(_sq, 0.0, delta * 1.2)

	# Lean into the run, light breathing while idle
	var lean := clampf(velocity.x / SPEED, -1.0, 1.0) * 0.10
	_visual.rotation = lerp_angle(_visual.rotation, lean, clampf(delta * 12.0, 0.0, 1.0))
	var breath := 0.0
	if pose == "idle":
		breath = sin(Time.get_ticks_msec() * 0.004) * 0.012
	_visual.scale = Vector2(1.0 + _sq - breath * 0.5, 1.0 - _sq + breath)
