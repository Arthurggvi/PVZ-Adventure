## 隔离玩家配置，验证设置开关及统一 Cut-in 表现入口。
extends Control

const Settings = preload("res://scripts/ui/game_settings_window.gd")
const CutIn = preload("res://scripts/adventure/skills/character_skill_cut_in.gd")

func _ready() -> void:
	_run.call_deferred()

func _run() -> void:
	if not _check(OS.get_user_data_dir().to_lower().contains("skill-cut-in-test"), "isolated data"):
		return
	if not _check(Global.start_profile_services(), "isolated writer"):
		return
	var config: ConfigService = Global.config_service
	var profile := "cut-in-" + str(Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute("user://" + profile)
	config.user_manager.curr_user_name = profile
	config.load_and_apply_config()
	var window := Settings.new()
	add_child(window)
	var toggle := window.get_node("Panel/General/DisableSkillCutIn") as CheckBox
	if not _check(not toggle.button_pressed and not config.skill_cut_in_disabled, "default enabled"):
		return
	var skill := CharacterSkillDefinition.new()
	skill.display_name = "Test"
	var presentation := CutIn.new()
	add_child(presentation)
	presentation.play(skill)
	if not _check(presentation.visible, "normal cut-in plays"):
		return
	toggle.button_pressed = true
	if not _check(config.skill_cut_in_disabled and not presentation.visible and presentation.get("_timeline") == null, "disable interrupts cut-in"):
		return
	config.load_and_apply_config()
	if not _check(config.skill_cut_in_disabled, "persist disabled"):
		return
	var game := MainGameManager.new()
	game._show_character_skill_cut_in(skill)
	var no_overlay := game.get_child_count() == 0 and game.get("_character_skill_cut_in") == null
	game.free()
	if not _check(no_overlay, "disabled bypasses overlay allocation"):
		return
	toggle.button_pressed = false
	config.load_and_apply_config()
	if not _check(not config.skill_cut_in_disabled, "persist enabled"):
		return
	presentation.play(skill)
	if not _check(presentation.visible, "re-enabled presentation plays"):
		return
	presentation.stop()
	print("SKILL_CUT_IN_SETTING_PASS")
	get_tree().quit(0)

func _check(ok: bool, label: String) -> bool:
	if not ok:
		push_error("SKILL_CUT_IN_SETTING_FAIL: " + label)
		get_tree().quit(1)
	else:
		print("PASS: ", label)
	return ok
