extends RigidBody2D
class_name Ball

const R := 28.0
const MAX_SPEED := 1900.0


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


func _physics_process(_delta: float) -> void:
	if linear_velocity.length() > MAX_SPEED:
		linear_velocity = linear_velocity.normalized() * MAX_SPEED


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	var dark := Color(0.12, 0.12, 0.16)
	if linear_velocity.length() > 1000.0:
		draw_circle(Vector2.ZERO, R + 7.0, Color(1.0, 0.9, 0.3, 0.35))
	draw_circle(Vector2.ZERO, R, Color.WHITE)
	var pent := PackedVector2Array()
	for i in 5:
		pent.append(Vector2.from_angle(TAU * i / 5.0 - PI / 2.0) * 11.0)
	draw_colored_polygon(pent, dark)
	for i in 5:
		var a := TAU * i / 5.0 - PI / 2.0
		draw_line(Vector2.from_angle(a) * 11.0, Vector2.from_angle(a) * 24.0, dark, 2.5)
	draw_arc(Vector2.ZERO, R, 0.0, TAU, 40, dark, 3.0)
