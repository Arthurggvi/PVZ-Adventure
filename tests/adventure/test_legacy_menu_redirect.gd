## Regression for editor/F6 reopening compatibility scene paths, not just the canonical boot.
extends Node

const DESTINATION := "res://scenes/main/01StartMenuCoastal.tscn"
const ENTRIES: Array[String] = [
	"res://scenes/main/01StartMenu.tscn",
	"res://scenes/main/01StartMenuV6.tscn",
	"res://scenes/main/01StartMenuV8.tscn",
]

func _ready() -> void:
	get_tree().current_scene = null
	_run.call_deferred()

func _run() -> void:
	assert(OS.get_user_data_dir().contains("legacy-menu-test"))
	Global.save_service.stop_autosave()
	for path: String in ENTRIES:
		if not _check(ResourceLoader.exists(path, "PackedScene"), "entry exists " + path):
			return
		if not _check(get_tree().change_scene_to_file(path) == OK, "entry opens " + path):
			return
		var deadline: int = Time.get_ticks_msec() + 15000
		var ready := false
		while Time.get_ticks_msec() < deadline:
			var scene: Node = get_tree().current_scene
			if is_instance_valid(scene) and scene.scene_file_path == DESTINATION and scene.is_visual_ready():
				ready = not scene.get_node("SceneTransition").busy
				if ready:
					break
			await get_tree().process_frame
		if not _check(ready, "redirect reached ready coastal menu " + path):
			return
		print("LEGACY_MENU_REDIRECT_PASS ", path)
	print("LEGACY_MENU_ALL_PASS")
	get_tree().quit(0)

func _check(ok: bool, label: String) -> bool:
	if not ok:
		push_error("LEGACY_MENU_FAIL " + label)
		get_tree().quit(1)
	return ok
