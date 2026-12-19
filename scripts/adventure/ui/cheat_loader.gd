## Permanent, dependency-free bridge. Release users opt in by installing PVZ_Cheat.pck.
extends Node
const PLUGIN_SCRIPT := "res://addons/pvz_cheat/cheat_host.gd"
const RELEASE_PACK := "PVZ_Cheat.pck"
var implementation: CanvasLayer

func _ready() -> void:
	# 修改器使用桌面快捷键，安卓导出不加载其界面或插件包。
	if OS.has_feature("android"):
		return
	var allowed := OS.has_feature("debug")
	if not allowed:
		var path: String = OS.get_executable_path().get_base_dir().path_join(RELEASE_PACK)
		allowed = FileAccess.file_exists(path) and ProjectSettings.load_resource_pack(path)
	if not allowed:
		return
	if not ResourceLoader.exists(PLUGIN_SCRIPT):
		push_warning("Cheat pack enabled, but plugin script is missing.")
		return
	var script: Script = load(PLUGIN_SCRIPT) as Script
	if script == null:
		return
	implementation = script.new() as CanvasLayer
	if implementation == null:
		return
	implementation.enabled = true
	add_child(implementation)

func toggle() -> void:
	if is_instance_valid(implementation):
		implementation.toggle()

func set_enabled(value: bool) -> bool:
	if not is_instance_valid(implementation):
		return false
	implementation.set_enabled(value)
	return true

func is_open() -> bool:
	return is_instance_valid(implementation) and implementation.is_open()

## [param point] 是否位于可见的修改器面板内。插件不可用时照常交给游戏。
func covers_point(point: Vector2) -> bool:
	return is_open() and implementation.has_method("covers_point") and implementation.call("covers_point", point) == true
