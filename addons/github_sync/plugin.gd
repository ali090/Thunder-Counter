@tool
extends EditorPlugin

const Core := preload("res://addons/github_sync/sync_core.gd")

var _core: Node
var _button: Button
var _dialog: AcceptDialog
var _busy := false


func _enter_tree() -> void:
	_core = Core.new()
	add_child(_core)
	_core.progress.connect(_on_progress)

	_button = Button.new()
	_button.text = "Sync"
	_button.tooltip_text = "Update this project from GitHub"
	_button.pressed.connect(_on_sync)
	add_control_to_container(EditorPlugin.CONTAINER_TOOLBAR, _button)
	add_tool_menu_item("Sync from GitHub", _on_sync)

	_dialog = AcceptDialog.new()
	_dialog.title = "GitHub Sync"
	EditorInterface.get_base_control().add_child(_dialog)


func _exit_tree() -> void:
	remove_tool_menu_item("Sync from GitHub")
	if _button != null:
		remove_control_from_container(EditorPlugin.CONTAINER_TOOLBAR, _button)
		_button.queue_free()
	if _dialog != null:
		_dialog.queue_free()
	if _core != null:
		_core.queue_free()


func _on_progress(text: String) -> void:
	if _button != null:
		_button.text = text


func _on_sync() -> void:
	if _busy:
		return
	_busy = true
	_button.disabled = true
	var result: Dictionary = await _core.sync()
	_busy = false
	_button.disabled = false
	_button.text = "Sync"
	EditorInterface.get_resource_filesystem().scan()
	_dialog.dialog_text = str(result["message"])
	_dialog.popup_centered()
