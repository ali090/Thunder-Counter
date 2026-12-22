extends RefCounted
class_name AIController

# Computer opponent. Produces the same four inputs a human gives
# (move, aim, jump, kick) so it plays by the same rules as the player.

const MODE_ATTACK := 0   # ball is in front of me: get behind it and kick
const MODE_RECOVER := 1  # ball is behind me: hop around it
const MODE_HANG := 2     # ball is far in the enemy half: wait in my half

var me: Player
var opp: Player
var ball: Ball
var world_w := 2600.0
var floor_y := 640.0
var dir := -1                # +1 attacks the right goal, -1 attacks the left goal
var enemy_goal_x := 0.0

# Level settings (see configure)
var level_name := "normal"
var speed_k := 0.88
var think_time := 0.16
var pos_err := 60.0
var charge_min := 0.1
var charge_max := 0.4
var aim_err := 0.22
var jump_skill := 0.75

# Outputs, read by main.gd every physics frame
var move_x := 0.0
var aim := Vector2.ZERO
var jump := false
var kick := false

var _think_t := 0.0
var _mode := MODE_ATTACK
var _target_x := 0.0
var _want_charge := 0.4
var _charging := false
var _jump_t := 0.0
var _jump_gap := 0.0
var _jump_ok := true
var _stuck_t := 0.0
var _gravity := 735.0
var _rng := RandomNumberGenerator.new()


func configure(level: String) -> void:
	level_name = level
	match level:
		"easy":
			speed_k = 0.6
			think_time = 0.32
			pos_err = 170.0
			charge_min = 0.0
			charge_max = 0.2
			aim_err = 0.55
			jump_skill = 0.35
		"hard":
			speed_k = 1.0
			think_time = 0.07
			pos_err = 18.0
			charge_min = 0.0
			charge_max = 0.3
			aim_err = 0.07
			jump_skill = 1.0
		_:
			speed_k = 0.88
			think_time = 0.16
			pos_err = 60.0
			charge_min = 0.1
			charge_max = 0.4
			aim_err = 0.22
			jump_skill = 0.75
	var g: float = ProjectSettings.get_setting("physics/2d/default_gravity", 980.0)
	_gravity = g * ball.gravity_scale
	_rng.randomize()
	_target_x = me.global_position.x


func reset() -> void:
	_think_t = 0.0
	_charging = false
	_jump_t = 0.0
	_jump_gap = 0.0
	_stuck_t = 0.0
	move_x = 0.0
	jump = false
	kick = false
	aim = Vector2(dir, -0.3)


func update(delta: float) -> void:
	_think_t -= delta
	if _think_t <= 0.0:
		_think_t = think_time
		_replan()
	_act(delta)


# Where will the ball be when it comes down to kicking height?
func _predict_x() -> float:
	var bp := ball.global_position
	var bv := ball.linear_velocity
	var ty := floor_y - 60.0
	var t := 0.12
	if bp.y < ty:
		var a := 0.5 * _gravity
		var disc := bv.y * bv.y + 4.0 * a * (ty - bp.y)
		t = (-bv.y + sqrt(disc)) / (2.0 * a)
	t = clampf(t, 0.05, 1.1)
	return clampf(bp.x + bv.x * t * 0.9, 40.0, world_w - 40.0)


func _replan() -> void:
	var mp := me.global_position
	var pred := _predict_x() + _rng.randf_range(-pos_err, pos_err)
	var ahead := (pred - mp.x) * dir
	if ahead > -30.0:
		_mode = MODE_ATTACK
		_target_x = pred - dir * 75.0
		if ahead > 1100.0:
			_mode = MODE_HANG
			_target_x = pred - dir * 520.0
	else:
		_mode = MODE_RECOVER
		_target_x = pred - dir * 130.0
	_target_x = clampf(_target_x, 70.0, world_w - 70.0)
	_jump_ok = _rng.randf() < jump_skill


func _kick_aim(bp: Vector2) -> Vector2:
	var tgt := Vector2(enemy_goal_x, floor_y - 120.0)
	var v := (tgt - bp).normalized()
	v.y = minf(v.y, -0.15)
	v = v.normalized().rotated(_rng.randf_range(-aim_err, aim_err))
	if v.x * dir < 0.3:
		v = Vector2(dir * 0.5, -0.8).normalized()
	return v


func _pulse_jump() -> void:
	_jump_t = 0.12
	_jump_gap = 0.55


func _act(delta: float) -> void:
	var mp := me.global_position
	var bp := ball.global_position
	var on_floor := me.is_on_floor()

	# Movement
	var dx := _target_x - mp.x
	move_x = clampf(dx / 70.0, -1.0, 1.0) * speed_k
	if absf(dx) < 12.0:
		move_x = 0.0
	aim = Vector2(dir, -0.3)

	# Jump pulses (short, so the glide never kicks in by accident)
	_jump_gap = maxf(0.0, _jump_gap - delta)
	_jump_t = maxf(0.0, _jump_t - delta)

	var rel := (bp.x - mp.x) * dir
	var near_x := absf(bp.x - mp.x)
	if _jump_gap <= 0.0 and _jump_ok:
		if on_floor:
			if _mode == MODE_RECOVER and near_x < 240.0 and bp.y > mp.y - 60.0:
				_pulse_jump()           # hop over a ball that sits behind me
			elif rel > -60.0 and near_x < 280.0 and bp.y < mp.y - 10.0:
				_pulse_jump()           # ball is high: go up to meet it
		elif me.jumps_left > 0 and me.velocity.y > 0.0 and near_x < 220.0 and bp.y < mp.y - 60.0:
			_pulse_jump()               # double jump for a high ball
	# Anti-stuck: want to move but not moving
	if on_floor and absf(dx) > 80.0 and absf(me.velocity.x) < 20.0:
		_stuck_t += delta
		if _stuck_t > 0.6:
			_stuck_t = 0.0
			_pulse_jump()
	else:
		_stuck_t = 0.0
	jump = _jump_t > 0.0

	# Kick: hold to charge while the ball approaches, release when it is at the foot
	var foot := mp + Vector2(dir * Player.FOOT_OFFSET.x, Player.FOOT_OFFSET.y)
	var dist := foot.distance_to(bp)
	var in_front := rel > -20.0 and rel < 520.0 and absf(bp.y - mp.y) < 420.0
	if in_front:
		if not _charging:
			_charging = true
			_want_charge = _rng.randf_range(charge_min, charge_max)
		kick = true
		if me.charge >= _want_charge and dist < Player.KICK_REACH * 1.1:
			kick = false                 # releasing the button = the kick
			aim = _kick_aim(bp)
			_charging = false
	else:
		kick = false
		_charging = false
