## 战斗暂停菜单，提供继续、重开、退出及本局可访问的音量调节。
extends TextureRect
class_name BattlePauseMenu

## 当前战斗的提示弹窗，用于避免抢占暂停键。
@export var dialog: Dialog
## 本菜单独占的渲染预算组件，不修改原有暂停或输入合同。
const RenderBudget = preload("res://scripts/ui/ui_main_game_menu/battle_pause_render_budget.gd")

## 正式旅程提供的结束请求。返回 true 表示已保存终局。
var _retire_journey: Callable
## 当前战场的结束旅程确认，仅在有对应请求时创建。
var _retire_confirmation: ConfirmationDialog
## 区分先前未播放完的返回动画和系统刚刚接管的新暂停。
var _pause_serial := 0


## 按当前玩法设置退出文案，并接入原有按钮音效。
func _ready() -> void:
	# 仅英文启动时绑定场景自带的固定文案，原版场景与动态状态保持不变。
	if Global.localization.get_locale() != "zh_CN":
		if get_node_or_null("Audio/MusicLabel") != null and get_node("Audio/MusicLabel").text == "背景音乐":
			get_node("Audio/MusicLabel").text = Global.localization.revision_text("scene.ui.battle_pause_menu.Audio.MusicLabel.text", "背景音乐")
		if get_node_or_null("Audio/SoundLabel") != null and get_node("Audio/SoundLabel").text == "游戏音效":
			get_node("Audio/SoundLabel").text = Global.localization.revision_text("scene.ui.battle_pause_menu.Audio.SoundLabel.text", "游戏音效")
		if get_node_or_null("Actions/RestartButton/Label") != null and get_node("Actions/RestartButton/Label").text == "重新开始":
			get_node("Actions/RestartButton/Label").text = Global.localization.revision_text("scene.ui.battle_pause_menu.Actions.RestartButton.Label.text", "重新开始")
		if get_node_or_null("Actions/ExitButton/Label") != null and get_node("Actions/ExitButton/Label").text == "主菜单":
			get_node("Actions/ExitButton/Label").text = Global.localization.revision_text("scene.ui.battle_pause_menu.Actions.ExitButton.Label.text", "主菜单")
		if get_node_or_null("Return/Label") != null and get_node("Return/Label").text == "返回游戏":
			get_node("Return/Label").text = Global.localization.revision_text("scene.ui.battle_pause_menu.Return.Label.text", "返回游戏")
	var game: MainGameManager = Global.main_game # 暂停菜单所属战斗。
	if game.game_para.battle_policy != null:
		$Actions/ExitButton/Label.text = Global.localization.revision_text("ui.ui.ui_main_game_menu.battle_pause_menu._ready", "结束本次战斗")
		var restart: Node = get_node_or_null("Actions/RestartButton") # 独立模式暂不开放重开。
		if restart is Control:
			restart.hide()
	elif AdventureSession.owns_battle(game.game_para) or not game.preview_return_scene.is_empty():
		$Actions/ExitButton/Label.text = Global.localization.revision_text("ui.ui.ui_main_game_menu.battle_pause_menu._ready", "返回地图")
	if Global.mobile.enabled:
		preload("res://scripts/ui/mobile/mobile_battle.gd").add_shade(self)
		Global.mobile.input_interrupted.connect(_suspend_battle)
		Global.mobile.layout_changed.connect(_fit_mobile)
		$Actions/RestartButton.visibility_changed.connect(_fit_mobile)
		_fit_mobile()
	SoundManager.setup_ui_main_game_sound(self)
	var budget := RenderBudget.new() # 本菜单销毁时自动撤销预算。
	budget.name = "PauseRenderBudget"
	budget.configure(self, game)
	add_child(budget)


## 复用独立模式空出的重开按钮。[param retire] 在确认后提交终局，返回是否已保存。
func enable_journey_retirement(retire: Callable) -> void:
	_retire_journey = retire
	$Actions/RestartButton/Label.text = Global.localization.revision_text("ui.ui.ui_main_game_menu.battle_pause_menu.enable_journey_retirement", "结束旅程")
	$Actions/RestartButton.show()
	$Actions/ExitButton/Label.text = Global.localization.revision_text("ui.ui.ui_main_game_menu.battle_pause_menu.enable_journey_retirement", "保存并返回")
	_retire_confirmation = ConfirmationDialog.new()
	_retire_confirmation.title = Global.localization.revision_text("ui.ui.ui_main_game_menu.battle_pause_menu.enable_journey_retirement", "结束旅程")
	_retire_confirmation.ok_button_text = Global.localization.revision_text("ui.ui.ui_main_game_menu.battle_pause_menu.enable_journey_retirement", "结束旅程")
	_retire_confirmation.cancel_button_text = Global.localization.revision_text("ui.ui.ui_main_game_menu.battle_pause_menu.enable_journey_retirement", "取消")
	_retire_confirmation.dialog_hide_on_ok = false
	add_child(_retire_confirmation)
	Global.mobile.style_dialog(_retire_confirmation, Vector2(650, 226), true)
	_retire_confirmation.confirmed.connect(_confirm_journey_retirement)


## 保存失败时保留当前战场和确认入口。已保存时关闭菜单，切场失败可重试进入结算。
func _confirm_journey_retirement() -> void:
	if not visible or not _retire_journey.is_valid():
		return
	if not bool(_retire_journey.call()):
		_retire_confirmation.dialog_text = Global.localization.revision_text("ui.ui.ui_main_game_menu.battle_pause_menu._confirm_journey_retirement", "结算尚未保存。按目前成绩结束旅程？")
		return
	_retire_confirmation.hide()
	_retire_journey = Callable()
	$Actions/RestartButton.hide()
	$Actions/ExitButton/Label.text = Global.localization.revision_text("ui.ui.ui_main_game_menu.battle_pause_menu._confirm_journey_retirement", "查看结算")
	_set_menu_open(false)


## [param event] 匹配玩家的暂停绑定时切换菜单，默认使用空格。
func _input(event: InputEvent) -> void:
	if event.is_action_pressed(ConfigService.PAUSE_ACTION, true, true):
		_toggle_from_shortcut(event)

## Android 的系统返回先交由界面与持有中的战斗工具，再以 [param event] 切换暂停菜单。
func _unhandled_key_input(event: InputEvent) -> void:
	if Global.mobile.enabled and event.is_action_pressed(&"ui_cancel"):
		_toggle_from_shortcut(event)

## [param event] 仅在当前战斗可切换菜单时消费，保留独立弹窗和演出的暂停状态。
func _toggle_from_shortcut(event: InputEvent) -> void:
	var game: MainGameManager = Global.main_game # 仅当前正式战斗接管暂停键。
	if not is_instance_valid(game) or get_tree().current_scene != game:
		return
	var choosing: bool = Global.mobile.enabled and game.main_game_progress == MainGameManager.E_MainGameProgress.CHOOSE_CARD \
		and game.card_manager.is_norm_appeared and not AdventureSession.is_confirming_selection() # 选卡完成前同样允许从菜单退出。
	if not (Global.mobile.enabled and visible) and not choosing and game.main_game_progress != MainGameManager.E_MainGameProgress.MAIN_GAME:
		return
	if (is_instance_valid(dialog) and dialog.visible) \
			or (is_instance_valid(_retire_confirmation) and _retire_confirmation.visible) or PVZCheat.is_open():
		return
	if not visible and get_tree().paused:
		return
	get_viewport().set_input_as_handled()
	if not event.is_echo():
		_set_menu_open(not visible)


## 选卡和实战共用同一张菜单。安全区和旅程可用操作改变时重新居中。
func _fit_mobile() -> void:
	preload("res://scripts/ui/mobile/mobile_battle.gd").fit_pause(self)

## 进入系统界面时只暂停当前可操作的战斗。回来后由玩家主动继续，不覆盖教学、演出或结算。
func _suspend_battle() -> void:
	_pause_serial += 1
	var game: MainGameManager = Global.main_game # 场景切换时旧菜单不可操作新游戏。
	if not is_instance_valid(game) or not is_inside_tree() or get_tree().current_scene != game \
			or not game.is_node_ready() or game.main_game_progress != MainGameManager.E_MainGameProgress.MAIN_GAME:
		return
	if visible or get_tree().paused or not TreePauseManager.can_pause_from_menu() \
			or (is_instance_valid(dialog) and dialog.visible) or PVZCheat.is_open():
		return
	_set_menu_open(true)

## 可打开菜单时按实际时间等待按钮动画，续战暂停期间忽略打开请求。
func appear_menu() -> void:
	if AdventureSession.is_confirming_selection() or TreePauseManager.is_paused_for(TreePauseManager.E_PauseFactor.AdventureContinue):
		return
	await get_tree().create_timer(0.1, true, false, true).timeout
	_set_menu_open(true)

## 按实际时间等待按钮动画，再返回游戏。
func return_button_pressed() -> void:
	var serial := _pause_serial # 手指刚松开就切后台时，拒绝在新暂停中继续上一次恢复。
	await get_tree().create_timer(0.1, true, false, true).timeout
	if serial == _pause_serial:
		_set_menu_open(false)

## [param is_open] 同步菜单显示与暂停因素，已有按钮延迟也要复查演出和教学的控制锁。
func _set_menu_open(is_open: bool) -> void:
	if is_open and (AdventureSession.is_confirming_selection() \
			or TreePauseManager.is_paused_for(TreePauseManager.E_PauseFactor.AdventureContinue) \
			or TreePauseManager.is_paused_for(TreePauseManager.E_PauseFactor.SaviorCinematic) \
			or TreePauseManager.is_paused_for(TreePauseManager.E_PauseFactor.CharacterSkillTutorial)):
		return
	if visible == is_open:
		return
	_pause_serial += 1
	visible = is_open
	SoundManager.play_other_SFX("pause")
	if is_open:
		TreePauseManager.start_tree_pause(TreePauseManager.E_PauseFactor.Menu)
	else:
		TreePauseManager.end_tree_pause(TreePauseManager.E_PauseFactor.Menu)

## 正式旅程确认是否结算。冒险和预览重开当前战斗，原版重置轮间存档。
func restart_battle() -> void:
	var game: MainGameManager = Global.main_game # 当前暂停菜单所属的战斗。
	if game.game_para.battle_policy != null:
		if _retire_journey.is_valid():
			_retire_confirmation.dialog_text = Global.localization.revision_text("ui.ui.ui_main_game_menu.battle_pause_menu.restart_battle", "按目前成绩结算，本局将不可继续。")
			_retire_confirmation.popup_centered()
		return
	if not game.preview_return_scene.is_empty():
		game.leave_battle_preview(true)
		return
	if AdventureSession.owns_battle(game.game_para):
		if not AdventureSession.restart_battle(game.game_para):
			push_error(AdventureSession.error_message)
		return

	EventBus.push_event("change_is_mouse_visibel_on_hammer", true)
	game.re_main_game()
	TreePauseManager.end_tree_pause_clear_all_pause_factors()
	Global.time_scale = 1.0
	Engine.time_scale = Global.time_scale
	get_tree().reload_current_scene()


## 冒险和预览返回来源地图，原版返回主菜单。
func return_main_menu() -> void:
	var game: MainGameManager = Global.main_game # 返回目标由当前战斗决定。
	if game.game_para.battle_policy != null:
		game.game_para.battle_policy.request_exit(game)
		return
	if not game.preview_return_scene.is_empty():
		game.leave_battle_preview()
		return
	# 冒险内的退出返回世界地图，不触发胜利或原版保存。
	if AdventureSession.owns_battle(game.game_para):
		AdventureSession.abandon_battle()
		return
	EventBus.push_event("change_is_mouse_visibel_on_hammer", true)
	TreePauseManager.end_tree_pause_clear_all_pause_factors()
	Global.time_scale = 1.0
	Engine.time_scale = Global.time_scale
	get_tree().change_scene_to_file(Global.main_scene_registry.MainScenesMap[MainSceneRegistry.MainScenes.StartMenu])
