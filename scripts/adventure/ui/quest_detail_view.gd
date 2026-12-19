## 保留详情容器和主按钮；只有实际内容变化才更新本任务的说明和奖励。
extends Control

## 任务皮肤、文案和真实奖励绘图。
const Art = preload("res://scripts/adventure/ui/inventory_skin.gd")
const Rewards = preload("res://scripts/adventure/ui/quest_reward_view.gd")
const QuestText = preload("res://scripts/localization/quest_text.gd")
const Destination = preload("res://scripts/adventure/quests/quest_destination.gd")
## 按钮交由任务窗口处理；纯展示不持有档案事务。
signal action_requested(action: String)
## 当前真行引用与按钮。正文和动作条分离，状态变化保留焦点。
var row: Dictionary = {}
var claim_button: Button
var _content: Control
var _actions: HBoxContainer
var _rendered: Dictionary = {}

## 仅构造一次动作条和详情根，领奖反馈期间不替换按钮实例。
func _ready() -> void:
	size = Vector2(1000, 678)
	_content = Control.new()
	add_child(_content)
	_actions = HBoxContainer.new()
	_actions.position = Vector2(30, 603)
	_actions.size = Vector2(652, 59)
	_actions.add_theme_constant_override("separation", 10)
	add_child(_actions)
	claim_button = Art.action_button(self, "", "buttons/action_confirm", Vector2(697, 599), Vector2(267, 64),
		func(): action_requested.emit("claim"))
	if Global.mobile.enabled:
		_actions.position.y = 590
		_actions.size.y = 72
		claim_button.position.y = 588
		claim_button.size.y = 76
		claim_button.add_theme_font_size_override("font_size", Global.mobile.font_size(25, 28, 32))

## 用 [param state] 与 [param task] 投影详情，[param book_id] 仅用于预览；[param playing] 期间锁定领取。
func show_row(task: Dictionary, state: AdventureState, playing: bool, book_id: String = "") -> void:
	row = task
	visible = not row.is_empty()
	if row.is_empty():
		return
	var snapshot := row.duplicate(true) # 服务刷新时比较所有奖励字段和章节检查点。
	snapshot["tracked"] = state.quests.tracking_manual and state.quests.tracked_id == row.id
	snapshot["book_preview"] = book_id
	var dest := Destination.for_row(state, row) if row.status == "active" else {}
	snapshot["destination"] = dest
	if snapshot != _rendered:
		_rendered = snapshot
		_clear(_content)
		_clear(_actions)
		_body(dest, book_id)
		if row.status == "active" and not dest.is_empty():
			_action(dest.label, "go")
		if row.status != "claimed" or row.get("choice_pending", false):
			_action("恢复自动推荐" if snapshot.tracked else "追踪目标", "track" if not snapshot.tracked else "auto")
		if row.id == "first_expedition" and row.status == "complete":
			_action("只领取", "claim_only")
	var caption: String = Global.localization.text("quest.action.claim", "领取奖励")
	var choice_pending: bool = row.get("choice_pending", false) # 旧档可只剩一阶书未领。
	if row.status == "claimed":
		caption = "领取转职书" if choice_pending else Global.localization.text("quest.status.claimed", "已领取")
	elif row.id == "first_expedition" and row.status == "complete":
		caption = "领取并去合成"
	elif row.get("additional_equipment_only", false):
		caption = Global.localization.text("quest.action.claim_extra", "领取追加奖励")
	# 未选书是正常操作阶段，主按钮直接进入书架而非触发领奖错误。
	if choice_pending and book_id.is_empty():
		caption = Global.localization.revision_text("ui.adventure.ui.quest_detail_view.show_row", "选择转职书")
	claim_button.text = caption
	claim_button.disabled = playing or (row.status != "complete" and not choice_pending)

## 移除 [param parent] 下已失效的内容，避免等待释放时拦截点击。
func _clear(parent: Node) -> void:
	for child: Node in parent.get_children():
		parent.remove_child(child)
		child.queue_free()

## 显示 [param dest] 对应的阶段或准备缺口，并在奖励格预览 [param book_id]。
func _body(dest: Dictionary, book_id: String) -> void:
	var letter: bool = row.get("letter", false)
	Art.panel(_content, "panels/parchment_ninepatch.png", Vector2.ZERO, Vector2(1000, 359), 30)
	Art.label(_content, QuestText.group_caption(str(row.group)), Vector2(40, 15), Vector2(910, 37), Global.mobile.font_size(21, 22, 26))
	Art.label(_content, row.title, Vector2(40, 52), Vector2(920, 62), 43)
	var text := RichTextLabel.new() # 活动信和长说明均可滚动，关键操作另列。
	text.position = Vector2(42, 119)
	text.size = Vector2(918, 212 if letter else 134)
	text.bbcode_enabled = letter or row.get("rich_description", false)
	text.text = str(row.description).replace("\n\n", "\n") if Global.mobile.enabled and not letter else row.description
	text.add_theme_color_override("default_color", Color("51402a"))
	text.add_theme_font_size_override("normal_font_size", Global.mobile.font_size(24, 27, 36))
	if letter:
		text.meta_clicked.connect(func(meta: Variant):
			if str(meta) == AdventureQuestCatalog.AUTHOR_PROFILE_URL:
				OS.shell_open(AdventureQuestCatalog.AUTHOR_PROFILE_URL))
	_content.add_child(text)
	if Global.mobile.enabled:
		Global.mobile.reading.watch(text, func() -> void:
			Global.mobile.reading.show_text(text, str(row.title), text.get_parsed_text()))
	if not letter:
		Art.panel(_content, "controls/filter_field.png", Vector2(35, 263), Vector2(930, 70), 12)
		var objective: String = dest.get("hint", row.objective) # 直接显示任务服务解析的实际路线与阶段。
		var goal := Art.label(_content, objective, Vector2(54, 267), Vector2(760, 61), Global.mobile.font_size(22, 23, 26)) # 目标较长时在进度数字左侧换行。
		goal.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		Art.label(_content, row.progress, Vector2(834, 268), Vector2(122, 59), Global.mobile.font_size(23, 24, 28))
	Art.panel(_content, "panels/parchment_ninepatch.png", Vector2(0, 369), Vector2(1000, 309), 30)
	Art.label(_content, Global.localization.text("quest.window.rewards", "任务奖励"), Vector2(38, 379), Vector2(200, 48), 28)
	var amounts := PackedStringArray()
	if int(row.coins) > 0:
		amounts.append("%d 金币" % int(row.coins))
	if int(row.exp) > 0:
		amounts.append("EXP %d" % int(row.exp))
	Art.label(_content, "  ·  ".join(amounts), Vector2(229, 384), Vector2(725, 42), Global.mobile.font_size(24, 25, 32))
	Rewards.draw(_content, row, Rect2(35, 437, 930, 143 if Global.mobile.enabled else 152), book_id, func(): action_requested.emit("choice"))

## 原视觉按钮带键盘焦点和触摸输入，绑定 [param id] 后只发出操作意图。
func _action(caption: String, id: String) -> void:
	var button := Art.action_button(_actions, caption, "buttons/action_neutral", Vector2.ZERO, Vector2(152, 56),
		func(): action_requested.emit(id))
	button.custom_minimum_size = Vector2(155, 56)
	button.add_theme_font_size_override("font_size", Global.mobile.font_size(21, 25, 30))
	if Global.mobile.enabled:
		button.custom_minimum_size = Vector2(207, 72)
