extends CharacterBody2D
class_name Player

signal ball_kicked(power_ratio: float)

const SPEED := 520.0
const ACCEL := 3400.0
const GRAVITY := 2100.0
const JUMP_VELOCITY := -940.0
const MAX_JUMPS := 2
const GLIDE_GRAVITY_SCALE := 0.28
const GLIDE_MAX_FALL := 260.0
const SLAM_SPEED := 1500.0
const KICK_MIN := 820.0
const KICK_MAX := 1550.0
const CHARGE_TIME := 0.8
const KICK_WINDOW := 0.2
const KICK_POSE_TIME := 0.34
const KICK_REACH := 140.0
const FOOT_OFFSET := Vector2(80.0, 30.0)   # kicking foot, relative to the body centre (x flips with facing)
const HALF_HEIGHT := 110.0

# Art: every frame shares one canvas. The anchor is the point between the feet
# (in texture pixels); FIGURE_PX is the standing figure height in texture pixels.
const POSES := ["idle", "run1", "run2", "run3", "run4", "run5", "land", "jump", "fall", "kick", "kick_windup", "special", "hurt", "win"]
const RUN_CYCLE := ["run1", "run4", "run3", "run2", "run5"]   # contact, passing, flight, contact, passing
const RUN_FPS := 14.0
const SPRITE_ANCHOR := Vector2(212.25, 525.0)
const FIGURE_PX := 514.0
const FIGURE_HEIGHT := 250.0
const SPRITE_SCALE := FIGURE_HEIGHT / FIGURE_PX

const HUE_SHADER := """
shader_type canvas_item;
uniform float hue_shift = 0.0;
uniform vec4 tint : source_color = vec4(1.0);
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
	COLOR = vec4(hsv2rgb(h), t.a) * tint;
}
"""

static var _shader: Shader

@export var facing := 1
@export var hue_shift := 0.0   # recolours the sprite (used for the opponent)
@export var aura_color := Color(1.0, 0.88, 0.25)

var ball: RigidBody2D
var fx: Fx                  # shared particle system (set by main.gd)
var floor_y := 640.0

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
var _xfade: Sprite2D
var _overlay: Node2D
var _cur_pose := ""
var _run_t := 0.0
var _run_idx := 0
var _land_t := 0.0
var _kick_pose_t := 0.0
var _special_shot := false
var _pose_override := ""
var _pose_time := 0.0
var _sq := 0.0              # squash (+) / stretch (-)
var _was_on_floor := true
var _fall_speed := 0.0
var _ghost_t := 0.0
var _xfade_t := 0.0
var _flash := 0.0
var visuals_3d := false      # true: the 3D view draws the character, hide the 2D sprites


func _ready() -> void:
	var shape := CapsuleShape2D.new()
	shape.radius = 34.0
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

	_xfade = _make_sprite()
	_set_tint(_xfade, Color(1, 1, 1, 0))
	_sprite = _make_sprite()

	_overlay = Node2D.new()
	_visual.add_child(_overlay)
	_overlay.draw.connect(_draw_overlay)


func _new_material() -> ShaderMaterial:
	if hue_shift == 0.0:
		return null
	if _shader == null:
		_shader = Shader.new()
		_shader.code = HUE_SHADER
	var mat := ShaderMaterial.new()
	mat.shader = _shader
	mat.set_shader_parameter("hue_shift", hue_shift)
	return mat


func _make_sprite() -> Sprite2D:
	var s := Sprite2D.new()
	s.centered = false
	s.offset = -SPRITE_ANCHOR
	s.texture = _tex["idle"]
	s.scale = Vector2(SPRITE_SCALE, SPRITE_SCALE)
	s.material = _new_material()
	_visual.add_child(s)
	return s


# Sprites that recolour with the hue shader ignore `modulate`, so tint goes through the shader
func _set_tint(s: Sprite2D, col: Color) -> void:
	if s.material != null:
		(s.material as ShaderMaterial).set_shader_parameter("tint", col)
	else:
		s.modulate = col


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
	_pose_time = 0.0


func show_pose(pose_name: String, seconds: float) -> void:
	_pose_override = pose_name
	_pose_time = seconds


func foot_position() -> Vector2:
	return global_position + Vector2(facing * FOOT_OFFSET.x, FOOT_OFFSET.y)


func feet_position() -> Vector2:
	return global_position + Vector2(0.0, HALF_HEIGHT)


func _physics_process(delta: float) -> void:
	var jump_pressed := jump_held and not _prev_jump
	var kick_released := _prev_kick and not kick_held
	_prev_jump = jump_held
	_prev_kick = kick_held
	if not is_on_floor():
		_fall_speed = velocity.y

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
		if fx != null:
			if is_on_floor():
				fx.dust(feet_position(), float(facing), 6, 1.2)
			else:
				fx.burst(feet_position() + Vector2(0.0, -10.0), Color(0.8, 0.95, 1.0), 0.35)
		velocity.y = JUMP_VELOCITY
		jumps_left -= 1
		slamming = false
		_sq = -0.16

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
	_kick_pose_t = KICK_POSE_TIME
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
	if foot_position().distance_to(ball.global_position) <= KICK_REACH:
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
	if _land_t > 0.0 and absf(velocity.x) < 260.0:
		return "land"
	if absf(velocity.x) > 40.0:
		return RUN_CYCLE[_run_idx % RUN_CYCLE.size()]
	return "idle"


func _spawn_ghost(col: Color) -> void:
	if visuals_3d:
		return
	var g := Sprite2D.new()
	g.top_level = true
	g.centered = false
	g.offset = -SPRITE_ANCHOR
	g.texture = _sprite.texture
	g.material = _new_material()
	g.global_transform = _sprite.global_transform
	g.z_index = -1
	get_parent().add_child(g)
	var tw := g.create_tween()
	tw.tween_method(func(a: float) -> void: _set_tint(g, Color(col.r, col.g, col.b, col.a * a)), 1.0, 0.0, 0.28)
	tw.tween_callback(g.queue_free)


func _process(delta: float) -> void:
	var speed_ratio := clampf(absf(velocity.x) / SPEED, 0.0, 1.0)
	var on_floor := is_on_floor()

	# Run cycle: the step index advances with speed; every step puffs a little dust
	if on_floor and speed_ratio > 0.08:
		var before := int(_run_t)
		_run_t += delta * speed_ratio * RUN_FPS
		if int(_run_t) != before:
			_run_idx += 1
			var step_pose: String = RUN_CYCLE[_run_idx % RUN_CYCLE.size()]
			if fx != null and speed_ratio > 0.5 and (step_pose == "run1" or step_pose == "run2"):
				fx.dust(feet_position(), float(facing), 2, 0.7)
	_pose_time = maxf(0.0, _pose_time - delta)
	_kick_pose_t = maxf(0.0, _kick_pose_t - delta)
	_land_t = maxf(0.0, _land_t - delta)

	# Pose change: keep the previous frame for a very short cross-fade
	var pose := _pick_pose()
	if pose != _cur_pose:
		_xfade.texture = _sprite.texture
		_xfade_t = 0.09
		_cur_pose = pose
		_sprite.texture = _tex[pose]
	_xfade_t = maxf(0.0, _xfade_t - delta)
	_set_tint(_xfade, Color(1, 1, 1, (_xfade_t / 0.09) * 0.55 if _xfade_t > 0.0 else 0.0))
	_sprite.visible = not visuals_3d
	_xfade.visible = not visuals_3d
	_sprite.scale = Vector2(SPRITE_SCALE * facing, SPRITE_SCALE)
	_xfade.scale = _sprite.scale

	# Landing squash + dust
	if on_floor and not _was_on_floor:
		var hard := clampf(_fall_speed / 900.0, 0.3, 1.4)
		_sq = 0.12 + 0.12 * hard
		_land_t = 0.10 + 0.06 * hard
		if fx != null:
			fx.dust(feet_position(), float(facing), int(4 + 5 * hard), 0.8 + hard * 0.6)
	_was_on_floor = on_floor
	_sq = move_toward(_sq, 0.0, delta * 1.4)

	# Body motion on top of the frames: run bob, lean, wind-up, kick lunge, breathing
	var bob := 0.0
	if on_floor and pose.begins_with("run"):
		bob = -absf(sin(_run_t * PI / 2.5)) * 12.0
	var lean := clampf(velocity.x / SPEED, -1.0, 1.0) * 0.12
	if pose == "kick_windup":
		lean -= float(facing) * 0.14 * (charge / CHARGE_TIME)
	var lunge := 0.0
	if _kick_pose_t > 0.0:
		var k := 1.0 - _kick_pose_t / KICK_POSE_TIME            # 0 -> 1 over the kick
		lunge = sin(clampf(k / 0.35, 0.0, 1.0) * PI * 0.5) * (1.0 - smoothstep(0.45, 1.0, k))
		lean += float(facing) * 0.16 * lunge
	_visual.position = Vector2(float(facing) * lunge * 30.0, HALF_HEIGHT + bob)
	_visual.rotation = lerp_angle(_visual.rotation, lean, clampf(delta * 14.0, 0.0, 1.0))
	var breath := 0.0
	if pose == "idle":
		breath = sin(Time.get_ticks_msec() * 0.004) * 0.014
	var stretch := 1.0 + (lunge * 0.05)
	_visual.scale = Vector2((1.0 + _sq - breath * 0.5) * stretch, 1.0 - _sq + breath)

	# Afterimages: fast running, special shots, slams
	_ghost_t -= delta
	var ghosting := (on_floor and speed_ratio > 0.92) or (_special_shot and _kick_pose_t > 0.0) or slamming
	if ghosting and _ghost_t <= 0.0:
		_ghost_t = 0.05
		_spawn_ghost(Color(aura_color.r, aura_color.g, aura_color.b, 0.45) if _special_shot or slamming
			else Color(0.7, 0.85, 1.0, 0.3))

	# Full charge: the whole body flashes
	_flash = 0.0
	if kick_held and charge >= CHARGE_TIME * 0.85:
		_flash = 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.03)
	_set_tint(_sprite, Color(1.0 + _flash * 0.6, 1.0 + _flash * 0.5, 1.0 + _flash * 0.1, 1.0))

	queue_redraw()
	_overlay.queue_redraw()


# Shadow on the floor (drawn under the sprites)
func _draw() -> void:
	var gy := floor_y - global_position.y + 6.0
	var height := maxf(0.0, floor_y - (global_position.y + HALF_HEIGHT))
	var k := clampf(1.0 - height / 520.0, 0.25, 1.0)
	_ellipse(Vector2(0.0, gy), Vector2(62.0 * k, 12.0 * k), Color(0.0, 0.0, 0.0, 0.32 * k))


func _ellipse(c: Vector2, r: Vector2, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in 24:
		var a := TAU * i / 24.0
		pts.append(c + Vector2(cos(a) * r.x, sin(a) * r.y))
	draw_colored_polygon(pts, col)


func _bolt(from: Vector2, to: Vector2, jitter: float, col: Color, width: float, rng: RandomNumberGenerator) -> void:
	var pts := PackedVector2Array([from])
	var steps := 5
	var d := to - from
	var n := d.orthogonal().normalized()
	for i in range(1, steps):
		pts.append(from + d * (float(i) / steps) + n * rng.randf_range(-jitter, jitter))
	pts.append(to)
	_overlay.draw_polyline(pts, Color(col.r, col.g, col.b, col.a * 0.5), width * 2.2)
	_overlay.draw_polyline(pts, col, width)


# Effects attached to the body (drawn above the sprites, in feet space)
func _draw_overlay() -> void:
	var f := float(facing)
	var t_ms := Time.get_ticks_msec()
	var rng := RandomNumberGenerator.new()
	rng.seed = int(t_ms / 45)

	# Speed lines while sprinting
	var speed_ratio := clampf(absf(velocity.x) / SPEED, 0.0, 1.0)
	if speed_ratio > 0.8 and is_on_floor():
		for i in 3:
			var y := -60.0 - i * 55.0 + rng.randf_range(-8.0, 8.0)
			var x := -f * (90.0 + i * 24.0 + rng.randf_range(0.0, 30.0))
			_overlay.draw_line(Vector2(x, y), Vector2(x - f * 60.0, y), Color(1, 1, 1, 0.35), 3.0)

	# Charge aura: glow, lightning, and a pulsing ring when full
	if kick_held and charge > 0.06:
		var r := charge / CHARGE_TIME
		var glow := Color(aura_color.r, aura_color.g, aura_color.b, 0.10 + 0.16 * r)
		for i in 3:
			_overlay.draw_circle(Vector2(0.0, -50.0 - i * 60.0), (46.0 + 26.0 * r) * (1.0 - i * 0.12), glow)
		var bolts := 1 + int(r * 4.0)
		for i in bolts:
			var a0 := Vector2(rng.randf_range(-30.0, 30.0), -rng.randf_range(10.0, 60.0))
			var a1 := a0 + Vector2(rng.randf_range(-70.0, 70.0), -rng.randf_range(50.0, 130.0))
			_bolt(a0, a1, 14.0, Color(1.0, 0.95, 0.5, 0.9), 2.5, rng)
		if r >= 0.85:
			var ph := fmod(t_ms * 0.003, 1.0)
			_overlay.draw_arc(Vector2(0.0, -6.0), 50.0 + ph * 70.0, 0.0, TAU, 40,
				Color(1.0, 0.95, 0.5, 1.0 - ph), 5.0)

	# Kick swoosh: a crescent that sweeps along the kicking leg
	if _kick_pose_t > KICK_POSE_TIME * 0.4:
		var k := 1.0 - _kick_pose_t / KICK_POSE_TIME            # 0 .. 0.6
		var life := 1.0 - clampf(k / 0.6, 0.0, 1.0)
		var col := Color(0.75, 0.95, 1.0, life) if _special_shot else Color(1.0, 1.0, 1.0, life * 0.9)
		var centre := Vector2(f * 10.0, -95.0)
		var sweep := clampf(k / 0.25, 0.0, 1.0)
		var a_start := -1.95
		var a_end := a_start + 2.35 * sweep
		for w in 3:
			var radius := 125.0 + w * 14.0
			var pts := PackedVector2Array()
			var seg := 14
			for s in range(seg + 1):
				var a := lerpf(a_start, a_end, float(s) / seg)
				var p := Vector2(cos(a) * radius, sin(a) * radius * 0.9)
				pts.append(centre + Vector2(p.x * f, p.y))
			if pts.size() > 1:
				_overlay.draw_polyline(pts, Color(col.r, col.g, col.b, col.a * (1.0 - w * 0.3)),
					lerpf(14.0, 4.0, w / 2.0))
		if _special_shot:
			for i in 3:
				_bolt(Vector2(f * 60.0, -60.0), Vector2(f * (120.0 + i * 30.0), -30.0 - rng.randf_range(0.0, 90.0)),
					16.0, Color(0.8, 0.95, 1.0, life), 3.0, rng)
