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

	var tex: Texture2D = load("res://assets/ball.png")
	var sprite := Sprite2D.new()
	sprite.texture = tex
	var s := (R * 2.0 * 1.08) / float(tex.get_width())
	sprite.scale = Vector2(s, s)
	add_child(sprite)


func _physics_process(_delta: float) -> void:
	if linear_velocity.length() > MAX_SPEED:
		linear_velocity = linear_velocity.normalized() * MAX_SPEED


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	# Glow behind the ball when it is moving fast
	if linear_velocity.length() > 1000.0:
		draw_circle(Vector2.ZERO, R + 8.0, Color(1.0, 0.9, 0.3, 0.35))
