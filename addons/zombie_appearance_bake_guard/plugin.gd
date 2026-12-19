@tool
extends EditorPlugin

const Guard = preload("res://addons/zombie_appearance_bake_guard/export_guard.gd")
var _guard: EditorExportPlugin

func _enter_tree() -> void:
	_guard = Guard.new()
	add_export_plugin(_guard)

func _exit_tree() -> void:
	if _guard != null:
		remove_export_plugin(_guard)
		_guard = null
