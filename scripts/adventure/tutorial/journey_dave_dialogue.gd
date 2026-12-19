## 冒险剧情共用这一张既有戴夫覆盖层，继续委托原版顺序播放器。
extends Control

## 旧商店资源和原版对话入口。
const Conversation = preload("res://scripts/ui/native_dave_conversation.gd")
const StoryResources = preload("res://scripts/adventure/tutorial/story_dialogue_catalog.gd")
## 剧情资源按需装配，奇境三段使用独有镜头动作。
const STAGING := "res://scripts/adventure/tutorial/wonderland_dave_staging.gd"
## 家园礼包只在戴夫拿出花盆之后读取家园库存脚本。
const HOME_REPOSITORY := "res://scripts/home/persistence/home_repository.gd"
## 花盆台词在对白资源中的零基索引。
const HOME_GIFT_LINE := 3
## 使用同一档案事务保存所有已完成的对白节点。
const Progress = preload("res://scripts/adventure/tutorial/tutorial_progress.gd")
const Onboarding = preload("res://scripts/adventure/quests/quest_onboarding_service.gd")

## 原生离场后通知编排层交还地图输入。
signal closed
## 可选设施对白写盘失败时允许玩家明确稍后处理，不把失败写成成功。
signal postponed(step_id: String)
## 档案和流程身份，换档或切场后拒绝提交旧进度。
var state: AdventureState
var step := "shop_dave"
var _source: Node
## 在发起演出时冻结档案和资格；不以当前队列首项判断提交。
var _profile_name := ""
var _admitted := false
var _leaving := false
## 当前对话组件负责语音所有权、点击、气泡和离场。
var _conversation: Control
## 仅奇境段落有独立镜头动作，跟随原画布缩放。
var _staging: Control
## 显示礼包回执或写盘失败原因，原气泡继续播报台词。
var _feedback: Label
var _postpone_button: Button

## 用原资源、原点击面板与原生动画启动本次对白。
func _ready() -> void:
	_source = get_tree().current_scene
	_profile_name = Global.user_manager.curr_user_name
	_admitted = Onboarding.eligible(state, step)
	if not _admitted or not _can_save():
		_leave.call_deferred()
		return
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var dialogue: CrazyDaveDialogResource = StoryResources.resolve(state, step)
	var holds: Dictionary = {0: 0.5} # 继续使用原生对话的最短停顿。
	if step in ["shop_dave", Progress.LADDER_INVITATION, Progress.HOME_OPENING]:
		var shade := ColorRect.new() # 无独有镜头的原版对白共用遮幕。
		shade.color = Color(0.02, 0.06, 0.04, 0.4)
		shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(shade)
		shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	else:
		_staging = (load(STAGING) as Script).new()
		_staging.step = step
		add_child(_staging)
		holds = _staging.line_holds(dialogue)

	_conversation = Conversation.new()
	_conversation.suppress_bgm = true
	_conversation.auto_advance_final = step == Progress.TELEPORTER_ACCIDENT
	_conversation.configure(dialogue, _finish, holds)
	_conversation.finished.connect(_leave)
	if is_instance_valid(_staging):
		_conversation.line_started.connect(_staging.play_beat)
	elif step == Progress.HOME_OPENING:
		_conversation.line_started.connect(_on_home_opening_line)
	add_child(_conversation)
	if is_instance_valid(_staging):
		_staging.attach(_conversation.actor)
	_feedback = Label.new()
	_feedback.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_feedback.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_feedback.add_theme_font_size_override("font_size", 22)
	add_child(_feedback)
	if step in Onboarding.OPTIONAL:
		_postpone_button = Button.new()
		_postpone_button.text = Global.localization.text("story.save.postpone", "稍后再说")
		_postpone_button.add_theme_font_override("font", preload("res://assets/fonts/方正少儿_GBK.ttf"))
		_postpone_button.add_theme_font_size_override("font_size", 24)
		_postpone_button.pressed.connect(_postpone)
		add_child(_postpone_button)
		_postpone_button.hide()
	if Global.mobile.enabled:
		Global.mobile.layout_changed.connect(_fit)
	get_viewport().size_changed.connect(_fit)
	_fit()

## 戴夫保持原始画布比例，错误说明停留在底部。
func _fit() -> void:
	var safe: Rect2 = Global.mobile.safe_rect() # 演员和对白以安全区中心为原点。
	var dimensions: Vector2 = safe.size # CanvasLayer 直接使用逻辑视口坐标。
	var factor: float = minf(dimensions.x / Conversation.NATIVE_SIZE.x, dimensions.y / Conversation.NATIVE_SIZE.y) # 原生画布等比缩放。
	_conversation.scale = Vector2.ONE * factor
	_conversation.position = safe.position + (dimensions - Conversation.NATIVE_SIZE * factor) * 0.5
	if is_instance_valid(_staging):
		_staging.fit(_conversation.position, factor)
	_feedback.position = safe.position + Vector2(20, dimensions.y - 60)
	_feedback.size = Vector2(dimensions.x - 40, 42)
	if is_instance_valid(_postpone_button):
		_postpone_button.size = Vector2(156, 48)
		_postpone_button.position = safe.position + Vector2(dimensions.x - 176, 20)
		if Global.mobile.enabled:
			_postpone_button.size = Vector2(183, 62)
			_postpone_button.position.x = safe.end.x - _postpone_button.size.x - 18

## 原生最后一句先写盘；失败时用同一点击面板重试。
func _finish() -> bool:
	if not _can_save() or not _admitted:
		_leave.call_deferred()
		return false
	# 家园交付失败不阻止对白完成；待交付资格在草坪通关后一直有效。
	if not Progress.complete_story(state, Global.global_game_state, Global.save_service.save_now, step):
		_feedback.text = Global.localization.revision_text("ui.guide.journey_dave_dialogue._finish", "保存失败，再点一次重试。")
		if is_instance_valid(_postpone_button):
			_postpone_button.show()
		return false
	Global.refresh_quests()
	Global.quests_changed.emit() # 即使没有新增任务记录，剧情开放的入口也必须同步刷新。
	return true

## 只接受与启动对白时相同的场景和正式档案。
func _can_save() -> bool:
	return is_instance_valid(_source) and _source == get_tree().current_scene \
		and Global.global_game_state.adventure_state == state and Global.user_manager.curr_user_name == _profile_name \
		and Global.save_service.is_current_profile_loaded()

## [param index] 是原生对白的零基句索引；尝试一次交付，失败则由家园入口处理。
func _on_home_opening_line(index: int) -> void:
	if index == HOME_GIFT_LINE and _can_save():
		_give_home_gift()

## 只有入账成功才显示收据；失败保留持久业务资格，不阻断对白。
func _give_home_gift() -> bool:
	if Progress.home_gift_granted(state):
		return true
	var repository: Script = load(HOME_REPOSITORY) # 避免地图与战斗教学静态依赖家具和种植目录。
	var home: RefCounted = repository.current_profile() # 礼包随当前正式档案入账。
	if home == null or not home.grant_opening_gift():
		_feedback.text = Global.localization.revision_text("ui.guide.journey_dave_dialogue._give_home_gift", "礼包暂未到账，下次进入家园时自动补领。")
		return false
	_feedback.text = Global.localization.revision_text("ui.guide.journey_dave_dialogue._give_home_gift", "获得花盆 ×3、普通豌豆射手种子 ×1")
	Global.quests_changed.emit()
	return true

## 只在真实保存失败后出现的可选离场操作；不完成对白，不授予设施。
func _postpone() -> void:
	if not _leaving and is_instance_valid(_postpone_button) and _postpone_button.visible:
		postponed.emit(step)
		_leave()

## 释放本次演出的音频接管和点击遮幕。
func _leave() -> void:
	if _leaving:
		return
	_leaving = true
	closed.emit()
	queue_free()
