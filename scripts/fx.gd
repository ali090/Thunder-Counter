extends Node2D
class_name Fx

# Small particle system drawn in world space: dust puffs, impact bursts, sparks.

const KIND_DUST := 0
const KIND_BURST := 1
const KIND_SPARK := 2
const KIND_RING := 3

var _p: Array = []


func _init() -> void:
	z_index = 20


func dust(pos: Vector2, dir_x: float, count: int = 4, power: float = 1.0) -> void:
	for i in count:
		_p.append({
			"kind": KIND_DUST,
			"pos": pos + Vector2(randf_range(-14.0, 14.0), randf_range(-6.0, 2.0)),
			"vel": Vector2(-dir_x * randf_range(40.0, 150.0) * power + randf_range(-40.0, 40.0),
				randf_range(-90.0, -20.0) * power),
			"t": 0.0, "life": randf_range(0.3, 0.55),
			"size": randf_range(9.0, 17.0) * power,
			"color": Color(0.92, 0.86, 0.78, 0.55),
		})


func burst(pos: Vector2, color: Color, power: float = 1.0) -> void:
	_p.append({"kind": KIND_BURST, "pos": pos, "vel": Vector2.ZERO, "t": 0.0, "life": 0.3,
		"size": 85.0 * power, "color": color})
	_p.append({"kind": KIND_RING, "pos": pos, "vel": Vector2.ZERO, "t": 0.0, "life": 0.4,
		"size": 150.0 * power, "color": color})
	for i in int(8.0 + 8.0 * power):
		var a := randf() * TAU
		var sp := randf_range(380.0, 900.0) * power
		_p.append({"kind": KIND_SPARK, "pos": pos, "vel": Vector2.from_angle(a) * sp,
			"t": 0.0, "life": randf_range(0.18, 0.42), "size": randf_range(14.0, 34.0) * power,
			"color": color})


func _process(delta: float) -> void:
	if _p.is_empty():
		return
	var alive: Array = []
	for q in _p:
		q["t"] += delta
		if q["t"] < q["life"]:
			q["pos"] += q["vel"] * delta
			if q["kind"] == KIND_DUST:
				q["vel"] *= 0.93
			elif q["kind"] == KIND_SPARK:
				q["vel"] *= 0.9
			alive.append(q)
	_p = alive
	queue_redraw()


func _draw() -> void:
	for q in _p:
		var r: float = q["t"] / q["life"]
		var col: Color = q["color"]
		var pos: Vector2 = q["pos"]
		var size: float = q["size"]
		match q["kind"]:
			KIND_DUST:
				draw_circle(pos, size * (0.55 + r * 0.9), Color(col.r, col.g, col.b, col.a * (1.0 - r)))
			KIND_BURST:
				var s := size * (0.35 + 0.65 * sqrt(r))
				var a := 1.0 - r
				draw_circle(pos, s * 0.55, Color(1, 1, 1, a))
				for k in 8:
					var ang := TAU * k / 8.0 + 0.2
					var tip := pos + Vector2.from_angle(ang) * s
					var base := pos + Vector2.from_angle(ang) * s * 0.25
					draw_line(base, tip, Color(col.r, col.g, col.b, a), maxf(2.0, 12.0 * (1.0 - r)))
			KIND_RING:
				var rr := size * sqrt(r)
				draw_arc(pos, rr, 0.0, TAU, 40, Color(col.r, col.g, col.b, (1.0 - r) * 0.8),
					maxf(2.0, 10.0 * (1.0 - r)))
			KIND_SPARK:
				var v: Vector2 = q["vel"]
				if v.length() > 1.0:
					draw_line(pos, pos - v.normalized() * size * (1.0 - r),
						Color(col.r, col.g, col.b, 1.0 - r), 4.0)
