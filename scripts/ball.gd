extends RigidBody2D
class_name Ball

const R := 34.0
const MAX_SPEED := 1900.0
const TRAIL_LEN := 12

var floor_y := 640.0
var _trail: Array = []       # recent world positions
var _sprite: Sprite2D


func _ready() -> void:
	var shape := CircleShape2D.new()
	shape.radius = R
	var cs := CollisionShape2D.new()
	cs.shape = shape
	add_child(cs)

	var mat := PhysicsMaterial.new()
	mat.bounce = 0.72
	mat.friction = 0.5
	physics_material_override = mat

	mass = 0.5
	gravity_scale = 0.75
	linear_damp = 0.15
	angular_damp = 0.6
	can_sleep = false
	continuous_cd = RigidBody2D.CCD_MODE_CAST_RAY

	collision_layer = 2          # ball
	collision_mask = 1 | 4       # world + players

	var tex: Texture2D = load("res://assets/ball.png")
	_sprite = Sprite2D.new()
	_sprite.texture = tex
	var s := (R * 2.0 * 1.08) / float(tex.get_width())
	_sprite.scale = Vector2(s, s)
	add_child(_sprite)


func _physics_process(_delta: float) -> void:
	if linear_velocity.length() > MAX_SPEED:
		linear_velocity = linear_velocity.normalized() * MAX_SPEED
	_trail.push_front(global_position)
	if _trail.size() > TRAIL_LEN:
		_trail.pop_back()


func clear_trail() -> void:
	_trail.clear()


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	# The sprite spins with the body, the shadow and trail must not
	draw_set_transform(Vector2.ZERO, -rotation, Vector2.ONE)
	var gy := floor_y - global_position.y
	var height := maxf(0.0, gy - R)
	var k := clampf(1.0 - height / 600.0, 0.2, 1.0)
	var pts := PackedVector2Array()
	for i in 20:
		var a := TAU * i / 20.0
		pts.append(Vector2(cos(a) * R * 1.3 * k, gy + 4.0 + sin(a) * 9.0 * k))
	draw_colored_polygon(pts, Color(0, 0, 0, 0.3 * k))

	var speed := linear_velocity.length()
	if speed > 700.0:
		var power := clampf((speed - 700.0) / 800.0, 0.0, 1.0)
		var hot := Color(1.0, 0.85, 0.25) if power < 0.7 else Color(0.7, 0.92, 1.0)
		for i in range(_trail.size() - 1):
			var p0: Vector2 = to_local(_trail[i]).rotated(rotation)
			var p1: Vector2 = to_local(_trail[i + 1]).rotated(rotation)
			var a := (1.0 - float(i) / _trail.size()) * 0.65 * power
			draw_line(p0, p1, Color(hot.r, hot.g, hot.b, a), R * 1.5 * (1.0 - float(i) / _trail.size()))
		draw_circle(Vector2.ZERO, R + 9.0, Color(hot.r, hot.g, hot.b, 0.25 * power + 0.1))
