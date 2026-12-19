## 首次冒险引导只处理资源、停顿和幂等赠卡；对话表现完全交给原版戴夫封装。
extends Control

## 引导已完成并持久化，由地图决定后续显示。
signal completed
## 原版对话的可复用封装，不包含冒险存档逻辑。
const Conversation = preload("res://scripts/ui/native_dave_conversation.gd")
## 十一句定稿原文使用原生CrazyDaveDialogResource格式，应激句使用原版is_crazy。
const INTRO = preload("res://resources/adventure/dave_intro.tres")
## 展示与收取效果独立封装，业务发卡仍由本引导处理。
const CardReward = preload("res://scripts/ui/starter_card_reward.gd")
## “拿着这个”及其下一句在原生资源中的零基索引。
const GIFT_LINE := 6
## 辅助状态文字与官方跳过按钮。
const UI = preload("res://scripts/adventure/island_ui.gd")
## 本次原生对话组件。
var conversation: Control
## 赠卡结果或写入错误；不替代原版对话气泡。
var gift_label: Label
## 两张初始卡及原生拾取星屑，不接管进度。
var card_reward: Control
## 与本次入场相同的档案与地图才有赠卡和完成资格。
var _source: Node
var _state: AdventureState
var _profile_name := ""

## 只构建背景遮罩和辅助控件，不再创建另一套对话框或继续按钮。
func _ready() -> void:
	_source = get_tree().current_scene
	_state = Global.global_game_state.adventure_state
	_profile_name = Global.user_manager.curr_user_name
	size = Vector2(1920, 1080)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var shade := ColorRect.new() # 阻断地图误触，同时保留背景可见。
	shade.color = Color(0.02, 0.06, 0.04, 0.35)
	shade.size = size
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	conversation = Conversation.new()
	conversation.suppress_bgm = true
	conversation.configure(INTRO, _complete_progress, {3: 0.85, GIFT_LINE: 0.55})
	conversation.scale = size / Conversation.NATIVE_SIZE
	conversation.line_started.connect(_on_line_started)
	conversation.finished.connect(_on_finished)
	add_child(conversation)
	card_reward = CardReward.new()
	card_reward.position = Vector2(990, 420)
	add_child(card_reward)
	gift_label = UI.label(self, "", Rect2(570, 940, 1080, 80), 28)
	if Global.mobile.enabled:
		const Art := preload("res://scripts/adventure/ui/inventory_skin.gd") # 与海滨确认键一致的材质。
		var skip: Button = Art.action_button(self, Global.localization.text("mobile.intro.skip", "跳过对话"),
				"buttons/action_neutral", Vector2.ZERO, Vector2(291, 99), _finish) # 手动跳过仍经过赠卡和进度提交。
		skip.add_theme_font_size_override("font_size", Global.mobile.font_size(27, 34, 43))
		skip.add_theme_font_override("font", preload("res://assets/fonts/方正少儿_GBK.ttf"))
		gift_label.add_theme_font_size_override("font_size", Global.mobile.font_size(28, 34, 43))
		Global.mobile.layout_changed.connect(_fit_mobile.bind(shade, skip))
		_fit_mobile(shade, skip)
	else:
		UI.official_button(self, "跳过对话", Rect2(1560, 40, 270, 66), _finish)

## [param index] 为原版资源中的句索引；赠卡句展示，下一句收起并播放原生拾取效果。
func _on_line_started(index: int) -> void:
	if not _bound():
		queue_free()
		return
	if index == GIFT_LINE:
		if AdventureSession.grant_starter_cards():
			gift_label.text = ""
			card_reward.reveal()
		else:
			gift_label.text = AdventureSession.error_message
	elif index == GIFT_LINE + 1:
		card_reward.collect()

## 原版最后一句和跳过共享持久化校验；返回false时保持气泡，点击可重试。
func _complete_progress() -> bool:
	if not _bound():
		queue_free()
		return false
	if not AdventureSession.complete_intro():
		gift_label.text = AdventureSession.error_message
		return false
	return true

func _bound() -> bool:
	return is_instance_valid(_source) and _source == get_tree().current_scene \
		and Global.global_game_state.adventure_state == _state and Global.user_manager.curr_user_name == _profile_name \
		and Global.save_service.is_current_profile_loaded()

## 官方跳过按钮只请求封装层结束，不绕过赠卡或保存校验。
func _finish() -> void:
	conversation.skip()

## 自然对话结束等待原版离场，跳过则立即释放；本节点不保留异步计时回调。
func _on_finished() -> void:
	completed.emit()
	queue_free()

## [param shade] 覆盖整个岛屿画面；[param skip] 位于手指可触达的安全角，不随挖孔移出窗口。
func _fit_mobile(shade: ColorRect, skip: Button) -> void:
	if not is_inside_tree() or not is_instance_valid(shade) or not is_instance_valid(skip):
		return
	var to_map := get_global_transform_with_canvas().affine_inverse() # 岛屿与画布外的海面使用同一套变换。
	var bounds := to_map * get_viewport_rect() # 包括平板的上下延展。
	shade.position = bounds.position
	shade.size = bounds.size
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	var area: Rect2 = to_map * Global.mobile.safe_rect(18) # 触摸区域扣掉系统栏和挖孔。
	skip.position = Vector2(area.end.x - skip.size.x, area.position.y)
