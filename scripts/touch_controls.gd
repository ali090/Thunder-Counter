extends Control
class_name TouchControls

# Outputs read by main.gd
var stick_vec := Vector2.ZERO
var jump_down := false
var kick_down := false
var player: Player

# When false the controls are hidden and ignore touches (menus, countdown, end screen)
var enabled := true:
	set(v):
		enabled = v
		visible = v
		if not v:
			_release_all()

const STICK_RADIUS := 120.0
const JUMP_R := 74.0
const KICK_R := 92.0

var _stick_home := Vector2.ZERO
var _stick_center := Vector2.ZERO
var _stick_knob := Vector2.ZERO
var _jump_center := Vector2.ZERO
var _kick_center := Vector2.ZERO
var _stick_touch := -1
var _jump_touch := -1
var _kick_touch := -1


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layout()
	get_viewport().size_changed.connect(_layout)


func _layout() -> void:
	var vs := get_viewport_rect().size
	_stick_home = Vector2(210.0, vs.y - 170.0)
	if _stick_touch == -1:
		_stick_center = _stick_home
	_kick_center = Vector2(vs.x - 300.0, vs.y - 130.0)
	_jump_center = Vector2(vs.x - 130.0, vs.y - 250.0)


func _release_all() -> void:
	_stick_touch = -1
	_jump_touch = -1
	_kick_touch = -1
	stick_vec = Vector2.ZERO
	_stick_knob = Vector2.ZERO
	_stick_center = _stick_home
	jump_down = false
	kick_down = false


func _input(event: InputEvent) -> void:
	if not enabled:
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			_on_down(event.index, event.position)
		else:
			_on_up(event.index)
	elif event is InputEventScreenDrag:
		if event.index == _stick_touch:
			_update_stick(event.position)


func _on_down(idx: int, pos: Vector2) -> void:
	var vs := get_viewport_rect().size
	if _stick_touch == -1 and pos.x < vs.x * 0.4:
		_stick_touch = idx
		_stick_center = Vector2(
			clampf(pos.x, STICK_RADIUS, vs.x * 0.4),
			clampf(pos.y, vs.y * 0.35, vs.y - 40.0))
		_update_stick(pos)
	elif _jump_touch == -1 and pos.distance_to(_jump_center) <= JUMP_R * 1.35:
		_jump_touch = idx
		jump_down = true
	elif _kick_touch == -1 and pos.distance_to(_kick_center) <= KICK_R * 1.35:
		_kick_touch = idx
		kick_down = true


func _on_up(idx: int) -> void:
	if idx == _stick_touch:
		_stick_touch = -1
		stick_vec = Vector2.ZERO
		_stick_knob = Vector2.ZERO
		_stick_center = _stick_home
	elif idx == _jump_touch:
		_jump_touch = -1
		jump_down = false
	elif idx == _kick_touch:
		_kick_touch = -1
		kick_down = false


func _update_stick(pos: Vector2) -> void:
	var v := pos - _stick_center
	if v.length() > STICK_RADIUS:
		v = v.normalized() * STICK_RADIUS
	_stick_knob = v
	stick_vec = v / STICK_RADIUS


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	var active := _stick_touch != -1
	var base_a := 0.35 if active else 0.18
	draw_circle(_stick_center, STICK_RADIUS, Color(1, 1, 1, base_a * 0.5))
	draw_arc(_stick_center, STICK_RADIUS, 0.0, TAU, 48, Color(1, 1, 1, base_a + 0.15), 4.0)
	draw_circle(_stick_center + _stick_knob, 46.0, Color(1, 1, 1, 0.55 if active else 0.3))

	var font := ThemeDB.fallback_font
	_draw_button(_jump_center, JUMP_R, "JUMP", jump_down, Color(0.4, 0.8, 1.0), font)
	_draw_button(_kick_center, KICK_R, "KICK", kick_down, Color(1.0, 0.5, 0.2), font)

	if player != null and player.charge > 0.0:
		var ratio := player.charge / Player.CHARGE_TIME
		draw_arc(_kick_center, KICK_R + 12.0, -PI / 2.0, -PI / 2.0 + TAU * ratio, 48,
			Color(1.0, 0.9, 0.2), 9.0)


func _draw_button(c: Vector2, r: float, label: String, down: bool, col: Color, font: Font) -> void:
	draw_circle(c, r, Color(col.r, col.g, col.b, 0.55 if down else 0.28))
	draw_arc(c, r, 0.0, TAU, 48, Color(col.r, col.g, col.b, 0.9), 4.0)
	draw_string(font, c + Vector2(-r, 10.0), label, HORIZONTAL_ALIGNMENT_CENTER, r * 2.0, 28,
		Color(1, 1, 1, 0.95))
