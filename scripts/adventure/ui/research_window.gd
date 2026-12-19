## 研究所统一处理页签、确认和反馈。植物与角色操作交给各自的档案事务。
extends Control
class_name AdventureResearchWindow
signal closed

const Builder = preload("res://scripts/adventure/ui/research_panel_skin.gd")
const Meta = preload("res://scripts/adventure/ui/research_ui_meta.gd")
const View = preload("res://scripts/adventure/ui/research_panel_view.gd")
const Service = preload("res://scripts/adventure/research/research_service.gd")
## 合成和强化由同一存档会话持有隔离候选，窗口只接收最终结果。
const ActionDraft = preload("res://scripts/adventure/research/research_action_draft.gd")
## 在选中角色页时才创建布局节点。
const CharacterPage = preload("res://scripts/adventure/ui/research_character_skill_page.gd")
## 研究槽位的选择状态及候选查询。
const Picker = preload("res://scripts/adventure/ui/research_slot_picker.gd")
## 独立绘制操作结果，不把提示混在工作槽刷新逻辑中。
const Feedback = preload("res://scripts/adventure/ui/research_feedback.gd")
## 强化与转职共用书页外壳，点击入口时才绘制正文。
const RulesPanel = preload("res://scripts/adventure/ui/research_rules_panel.gd")
## 强化档案页只在玩家打开时创建。
const HistoryPanel = preload("res://scripts/adventure/ui/research_history_panel.gd")
## 与背包复用面板、按钮与模态交互。
const InventoryDialog = preload("res://scripts/adventure/ui/inventory_dialog.gd")
## 只读首屏依赖，复用既有卡牌与物品路径。
const ResourcePaths = preload("res://scripts/adventure/ui/ui_resource_paths.gd")
## 窗口范围内的可见格子装配，不为屏幕外候选建立卡面。
const VisualQueue = preload("res://scripts/adventure/ui/research_visual_scheduler.gd")
const ResearchPaths = preload("res://scripts/adventure/ui/research_visual_paths.gd")
const Face = preload("res://scripts/adventure/ui/research_card_face.gd")
## 与冒险选卡共用的植物悬停预览。
const PromotionDetails = preload("res://scripts/ui/card/card_slot/card_slot_norm/card_promotion_details.gd")
## 模式切换时只给一句当前说明；风险仍取真实报价。
const JourneyGuide = preload("res://scripts/adventure/tutorial/journey_research_guide.gd")
## 提示属于当前窗口，不跨档或跨窗口复用。
var _journey: JourneyGuide
## 当前窗口唯一的可见预览队列。
var visual_queue: VisualQueue

## 首屏可见候选完成后才结束入口反馈。
func is_content_ready() -> bool:
	return visual_queue != null and visual_queue.is_content_ready()

## 准备合成页首屏候选和当前工作槽，其他模式不参与首次打开。
static func get_initial_resource_paths() -> PackedStringArray:
	var paths: PackedStringArray = ResourcePaths.frame() # 研究室共有布局和状态贴图。
	paths.append_array(ResourcePaths.skin(PackedStringArray(["icons/category_recipes.png", "icons/category_plants.png",
		"overlays/star_filled.png", "slots/empty_plant_symbol.png", "slots/plant_slot_hover_frame.png",
		"slots/plant_slot_selected_frame.png", "slots/item_slot_hover_frame.png", "slots/item_slot_selected_frame.png"]),
		PackedStringArray(["tabs/tab", "slots/item_slot", "slots/plant_slot", "buttons/action_confirm", "buttons/action_danger"])))
	if Global.global_game_state == null or Global.adventure_inventory == null:
		return paths
	var service := Service.new(Global.global_game_state.adventure_state, Global.adventure_inventory,
		Global.global_game_state, Global.save_service.save_now) # 仅查询，不调用执行或保存。
	var picker := Picker.new("craft", Global.config_service.get_research_selection("craft")) # 恢复同一选择协议。
	var primary: Array[Dictionary] = service.options("craft") # 首屏只准备持有的配方。
	picker.refresh_selection("craft", service, primary)
	var preview: Dictionary = service.quote("craft", picker.operation_choice("craft")) # 真实当前工作槽。
	var rows: Array[Dictionary] = picker.candidates(service, primary, preview).slice(0, 24) # 六行四列首屏。
	rows.append({"plant_type": int(preview.get("plant_type", 0))})
	for slot: Dictionary in preview.get("slots", []):
		rows.append({"id": str(slot.get("id", ""))})
	ResearchPaths.rows(paths, rows)
	return paths
var mode := "craft"
var with_background := false
## 进出动画的共同根节点，由组合窗口在入树前设置。独立窗口默认使用自身。
var transition_root: CanvasItem
var ui: Dictionary = {}
## 每个页签各自维护工作槽和当前候选区的焦点。
var _pickers: Dictionary[String, Picker] = {}
## 当前页签的槽位选择，由玩家配置恢复。
var _picker: Picker
## 左侧选择区当前显示的过滤结果。
var _options: Array[Dictionary] = []
## 植物页共享一个只读库存投影；只有权威卡片修订变化才重建。
var _card_projection := preload("res://scripts/adventure/ui/research_inventory_projection.gd").new()
var _preview: Dictionary = {}
var _service: AdventureResearchService
## 角色学习和升级使用同一档案与库存，但独立于植物操作槽位。
var _character_service: CharacterSkillResearch
## 当前内容区的角色养成页，切换到植物页时释放。
var _character_page: CharacterPage
var _opened_state: AdventureState
var _opened_profile := ""
var _closing := false
## 从接受本次操作到收到最终结果期间，所有输入入口共用此状态，不积压点击请求。
var _busy := false
## 防止一次双击在反馈显示之前发起两笔已结算的强化。
const RESULT_HOLD_MS := 550
## 强化按钮恢复交互的单调毫秒，仅约束当前窗口输入。
var _upgrade_ready_at := 0
## 已拦截的原生强化双击按下须同时吞掉该鼠标的下一次释放；空值表示没有待配对事件。
var _blocked_mouse: Variant = null
## 写盘失败时保留当前点击的请求；玩家换选择会生成新意图，正常结算后清空。
var _pending_enhancement: Dictionary = {}
## 可复用的屏幕提示条，随研究室进出。
var _feedback: Feedback
## 当前窗口唯一的植物预览，位于滚动选择区之外。
var _promotion_details: PromotionDetails
## 当前打开的转职确认；关闭后解除对研究槽位的输入限制。
var _confirmation: InventoryDialog
## 正在阅读或退场的规则页，退场结束后才恢复槽位输入。
var _rules: RulesPanel
## 从打开到退场结束期间由历史页占用操作区。
var _history: HistoryPanel
## 当前进出动画，入场途中关闭时从当前透明度转为淡出。
var _fade: Tween

func _ready() -> void:
	_journey = JourneyGuide.new()
	add_child(_journey)
	visual_queue = VisualQueue.new()
	add_child(visual_queue)
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if transition_root == null:
		transition_root = self
	transition_root.modulate.a = 0.0
	if Global.global_game_state != null:
		_opened_state = Global.global_game_state.adventure_state
	_opened_profile = Global.user_manager.curr_user_name if Global.user_manager else ""
	if _is_current_profile():
		_service = Service.new(_opened_state, Global.adventure_inventory, Global.global_game_state,
			Global.save_service.save_now, Global.save_service.prepare_operation_context, Global.save_service.validate_operation_context)
		_character_service = CharacterSkillResearch.new(_opened_state, Global.adventure_inventory,
			_is_current_profile, Global.save_service.save_now)
	_select_mode(mode)
	ui = Builder.build(self, with_background)
	if Global.global_game_state != null:
		Global.global_game_state.coin_value_changed.connect(_on_coin_value_changed, CONNECT_DEFERRED)
	if Global.user_manager != null:
		Global.user_manager.signal_users_update.connect(_on_profile_changed, CONNECT_DEFERRED)
	Global.player_changed.connect(_on_character_inventory_changed, CONNECT_DEFERRED)
	_feedback = Feedback.new()
	add_child(_feedback)
	var content: Control = ui.content # 内容区保留，切换槽位时只替换它的子节点。
	_promotion_details = PromotionDetails.new()
	_promotion_details.hover_scope = content
	_promotion_details.record_packet_factory = Face.mount
	add_child(_promotion_details)
	content.visibility_changed.connect(_promotion_details.dismiss)
	_promotion_details.set_tracking_enabled(not Global.mobile.enabled)
	Global.mobile.bind_modal(self, _fit)
	resized.connect(_fit)
	_fit()
	_render()
	_fade_to(1.0, 0.18)

## 在 [param duration] 秒内将共同根节点淡入或淡出至 [param alpha]，替换正在运行的动画。
func _fade_to(alpha: float, duration: float) -> void:
	if is_instance_valid(_fade):
		_fade.kill()
	_fade = create_tween()
	_fade.tween_property(transition_root, "modulate:a", alpha, duration)

func _fit() -> void:
	if ui.is_empty() or size.x <= 0 or size.y <= 0:
		return
	var canvas: Control = ui.canvas
	if Global.mobile.enabled:
		var ratio: float = Global.mobile.fit(canvas, Builder.FRAME.size, 10) # 只去掉设计稿外围的透明框。
		canvas.position -= Builder.FRAME.position * ratio
		_journey.set_footer(canvas.get_global_transform_with_canvas() * Vector2(783, 986))
		return
	var factor := minf(size.x / Builder.DESIGN.x,
		size.y / Builder.DESIGN.y) * 0.8
	canvas.scale = Vector2.ONE * factor
	canvas.position = (size - Builder.DESIGN * factor) * 0.5

func _is_current_profile() -> bool:
	return _opened_state != null and Global.save_service != null \
		and Global.save_service.is_current_profile_loaded() \
		and Global.user_manager.curr_user_name == _opened_profile \
		and Global.global_game_state.adventure_state == _opened_state \
		and Global.adventure_inventory != null

## 切换到 [param value] 页签，并恢复该页各槽位的选择。
func choose_mode(value: String) -> void:
	if _closing or _busy or is_instance_valid(_confirmation) or not Meta.MODES.has(value) or value == mode:
		return
	if is_instance_valid(_rules):
		_rules.dismiss(false)
	if is_instance_valid(_history):
		_history.dismiss(false)
	_select_mode(value)
	SoundManager.play_other_SFX(&"buttonclick")
	_render()

## 在当前强化或转职页开合规则说明，阅读期间保留正常页的所有槽位选择。
func toggle_rules() -> void:
	if _closing or _busy or is_instance_valid(_confirmation) or is_instance_valid(_history) \
			or mode not in ["upgrade", "promotion"]:
		return
	if is_instance_valid(_rules):
		_rules.dismiss()
		return
	ui.content.hide()
	ui.action.hide()
	_rules = RulesPanel.new()
	_rules.mode = mode
	_rules.closed.connect(_on_rules_closed)
	ui.canvas.add_child(_rules)
	_update_detail_buttons()
	SoundManager.play_other_SFX(&"buttonclick")

## 规则页退场后重新显示原工作区，并还原规则入口的可见状态与焦点。
func _on_rules_closed() -> void:
	_rules = null
	_update_detail_buttons()
	if _closing:
		return
	ui.content.show()
	ui.action.visible = mode != Meta.CHARACTER_MODE
	if ui.rules.visible:
		ui.rules.grab_focus()

## 在强化页打开当前档案的记录；重复点击入口会退回原工作区。
func toggle_history() -> void:
	if _closing or _busy or is_instance_valid(_confirmation) or is_instance_valid(_rules) \
			or mode != "upgrade" or not _is_current_profile():
		return
	if is_instance_valid(_history):
		_history.dismiss()
		return
	ui.content.hide()
	ui.action.hide()
	_history = HistoryPanel.new()
	_history.entries = _opened_state.enhancement_history
	_history.closed.connect(_on_history_closed)
	ui.canvas.add_child(_history)
	_update_detail_buttons()
	SoundManager.play_other_SFX(&"buttonclick")

## 日志退场后恢复原有槽位和操作，在强化页内将焦点还给入口。
func _on_history_closed() -> void:
	_history = null
	_update_detail_buttons()
	if _closing:
		return
	ui.content.show()
	ui.action.visible = mode != Meta.CHARACTER_MODE
	if ui.history.visible and not ui.history.disabled:
		ui.history.grab_focus()

## 更新金币旁的入口，并保证历史和规则只有一页能占用工作区。
func _update_detail_buttons() -> void:
	var rules_open: bool = is_instance_valid(_rules) # 动效结束前仍保持互斥。
	var history_open: bool = is_instance_valid(_history) # 历史入口在该页开启时仍可用于关闭。
	var button: Button = ui.rules # 两种规则复用同一个问号入口。
	button.visible = mode in ["upgrade", "promotion"]
	button.disabled = history_open
	button.set_pressed_no_signal(rules_open and _rules.mode == mode)
	if button.visible:
		button.accessibility_name = Meta.title(mode) + Global.localization.revision_text("ui.adventure.ui.research_window._update_detail_buttons", "规则")
		button.tooltip_text = button.accessibility_name
	ui.history.visible = mode == "upgrade"
	ui.history.disabled = rules_open or not _is_current_profile()
	ui.history.set_pressed_no_signal(history_open)
	_journey.pause(rules_open or history_open or is_instance_valid(_confirmation) or _closing)

## 切档后立即清掉旧档的记录页，延迟信号保证读到已提交的档案身份。
func _on_profile_changed() -> void:
	if _closing or _is_current_profile():
		return
	if is_instance_valid(_history):
		_history.hide()
		_history.closed.disconnect(_on_history_closed)
		_history.queue_free()
		_on_history_closed()
	_render()

## 角色背包变化后刷新真实候选，失效的选择与报价立即撤下。
func _on_character_inventory_changed() -> void:
	if not _closing and not _busy:
		_card_projection.invalidate()
		if mode == Meta.CHARACTER_MODE:
			_render_character_page()
		else:
			_render()

## 激活 [param value] 对应的选择状态，首次进入该页时从当前档案加载。
func _select_mode(value: String) -> void:
	mode = value
	if mode == Meta.CHARACTER_MODE:
		_picker = null
		return
	if not _pickers.has(mode):
		var saved: Dictionary = Global.config_service.get_research_selection(mode) if _is_current_profile() else {} # 只读取当前有效玩家的选择。
		_pickers[mode] = Picker.new(mode, saved)
	_picker = _pickers[mode]

## 记住当前页实际填入的槽位，供同一玩家下次打开研究室使用。
func _remember_selection() -> void:
	if _is_current_profile():
		Global.config_service.remember_research_selection(mode, _picker.saved_selection(mode))

## 延迟输入带有真实 UID/ID 与槽位上下文，换页或自动聚焦后旧输入不能选中另一张卡。
func choose_entry_key(key: String, source_mode: String, source_slot: int, source_index: int) -> void:
	if not _can_select() or _picker == null or mode != source_mode or _picker.active_slot != source_slot or _picker.active_index != source_index:
		return
	for index: int in _options.size():
		var row: Dictionary = _options[index]
		if str(row.get("uid", row.get("id", ""))) == key:
			choose_entry(index)
			return

## 把选择区 [param index] 对应的候选填入当前工作槽。
func choose_entry(index: int) -> void:
	if not _can_select() or index < 0 or index >= _options.size():
		return
	var entry: Dictionary = _options[index] # 当前点击的候选行。
	var issue := "" # 使用当前库存验证植物卡，候选列表不隐藏星级或路线不符的卡。
	match _picker.active_slot:
		Picker.Slot.MAIN_CARD:
			issue = _service.main_card_issue(mode, str(entry.uid))
		Picker.Slot.MATERIAL_CARD:
			var material_uids: Array[String] = _picker.operation_choice("upgrade")["materials"] # 当前耗材选择的独立副本。
			var replaced_uid: String = _picker.key_for(Picker.Slot.MATERIAL_CARD, _picker.active_index) # 当前槽原卡被换下后不计为耗材。
			material_uids.erase(replaced_uid)
			material_uids.append(str(entry.uid))
			issue = AdventureEnhancementRules.validate(_service.state,
				_picker.key_for(Picker.Slot.MAIN_CARD), material_uids, false, "")
	if not issue.is_empty():
		_show_result(mode, issue, false)
		return
	if mode == "upgrade" and _picker.active_slot == Picker.Slot.POT:
		var quote: Dictionary = _service.quote(mode, _picker.operation_choice(mode)) # 点击时检查当前主卡的需求与真实库存。
		var required: int = int(quote.get("pot_required", 0)) # 当前目标星级所需花盆数。
		var owned: int = int(quote.get("pot_owned", 0)) # 报价中的实时持有量。
		if required <= 0:
			_render()
			return
		if owned < required:
			_show_result(mode, "育苗花盆不足，本次需要 %d 个，现有 %d 个。" % [required, owned], false)
			_render()
			return
	_picker.pick(mode, entry)
	SoundManager.play_other_SFX(&"seedlift")
	_render()
	_remember_selection()

## 点击 [param slot]、[param index] 后刷新左侧候选，当前填入内容保留到玩家选中替代项。
func focus_slot(slot: Picker.Slot, index: int) -> void:
	if not _can_select() or _picker == null or not _picker.focus(mode, slot, index):
		return
	SoundManager.play_other_SFX(&"tap")
	_render()

## 右键清空 [param slot]、[param index] 的选择，并保存其他槽位的内容。
func clear_slot(slot: Picker.Slot, index: int) -> void:
	if not _can_select() or _picker == null or not _picker.focus(mode, slot, index):
		return
	_picker.clear_active()
	SoundManager.play_other_SFX(&"tap2")
	_render()
	_remember_selection()

## 仅当前有效档案能交互，详情页、确认弹窗和退出动效期间锁定槽位。
func _can_select() -> bool:
	return not _closing and not _busy and not is_instance_valid(_confirmation) \
		and not is_instance_valid(_rules) and not is_instance_valid(_history) \
		and _service != null and _is_current_profile()

## 依据实时库存重绘当前页，并保留仍可用的工作槽选择。
func _render() -> void:
	if ui.is_empty():
		return
	for key: String in ui.tabs: # 所有页签复用同一套选中反馈。
		var tab: TextureButton = ui.tabs[key] # 选中页替换正常态纹理。
		tab.texture_normal = Builder.Art.texture(
			"tabs/tab_selected.png" if key == mode else "tabs/tab_normal.png")
	_update_detail_buttons()
	var coin_balance: int = Global.global_game_state.coin_value if Global.global_game_state != null else 0 # 页首沿用当前有效余额。
	ui.coin.text = "$%d" % coin_balance
	ui.coin.visible = mode != Meta.CHARACTER_MODE
	ui.action.visible = mode != Meta.CHARACTER_MODE and not is_instance_valid(_rules) and not is_instance_valid(_history)
	if mode == Meta.CHARACTER_MODE:
		_render_character_page()
		return
	_character_page = null # 植物页重绘会清除已离开的角色页。
	var service: AdventureResearchService = _service if _is_current_profile() else null # 切档后不继续读取旧库存。
	var primary: Array[Dictionary] = [] # 当前页的主卡或配方候选。
	if service != null:
		primary = _card_projection.primary(service, mode)
		_picker.refresh_selection(mode, service, primary)
		if mode == "craft" and _picker.key_for(Picker.Slot.RECIPE).is_empty():
			_remember_selection() # 合成耗尽或读到旧选择时，移除配置里的配方记录。
	_preview = service.quote(mode, _picker.operation_choice(mode)) if service != null \
		else {"ready": false, "message": "请先加载有效玩家档案。"}
	_options = _picker.candidates(service, primary, _preview)
	ui.action_text.text = Meta.title(mode)
	# 有效档案可点击操作按钮查看不足原因，真正执行前仍重新报价。
	ui.action.disabled = _busy or _closing or service == null or (mode == "upgrade" and Time.get_ticks_msec() < _upgrade_ready_at)
	ui.action.tooltip_text = str(_preview.get("message", "")) if mode == "craft" and not _preview.get("ready", false) else ""
	View.render(self, ui.content, mode, _options, _preview, _picker,
		service.inventory if service != null else null, coin_balance)
	if service != null:
		_journey.refresh(self, mode, _preview)

## 首次切入角色页时释放植物槽预览，再由独立页面读取当前档案的技能和晶石。
func _render_character_page() -> void:
	_options = []
	_preview = {}
	if not is_instance_valid(_character_page):
		visual_queue.cancel_subtree(ui.content)
		View.clear(ui.content)
		_character_page = CharacterPage.new()
		_character_page.name = "CharacterGrowthPage"
		_character_page.purchase_requested.connect(perform_action)
		ui.content.add_child(_character_page)
	_character_page.render(_character_service if _is_current_profile() else null)
	if _is_current_profile():
		_journey.refresh(self, "character", {})

## 钱包余额变化后刷新页首与价格颜色；[param _balance] 的最新值由渲染统一读取。
func _on_coin_value_changed(_balance: int) -> void:
	# 旧扣款/回滚信号只是通知，始终比较正式当前余额，而非历史参数。
	if not _closing and not _busy and not ui.is_empty() and ui.coin.text != "$%d" % Global.global_game_state.coin_value:
		_render()

func perform_action() -> void:
	if _busy or _closing or is_instance_valid(_confirmation) or is_instance_valid(_rules) or is_instance_valid(_history):
		return
	if mode == Meta.CHARACTER_MODE:
		_perform_character_action()
		return
	if _service == null or not _is_current_profile():
		_show_result(mode, "请先加载有效玩家档案。", false)
		_render()
		return
	var chosen: Dictionary = _picker.operation_choice(mode) # 在确认与执行间保留独立的操作快照。
	if mode == "upgrade":
		_execute_action(mode, chosen) # 回放收据优先于实时材料检查，首次请求由服务同步冻结报价。
		return
	var preview: Dictionary = _service.quote(mode, chosen) # 点击时用实时库存和余额重新校验。
	if not preview.get("ready", false):
		_show_result(mode, str(preview.get("message", "操作条件不满足。")), false)
		# 配方耗尽后连续点击只需解释缺项，报价未变时保留已装配的网格和工作槽。
		if mode != "craft" or preview != _preview:
			_render()
		return
	if mode == "promotion":
		_confirm_promotion(chosen)
		return
	_execute_action(mode, chosen)

## 对当前选择执行一次角色技能购买，成功后立即更新等级和晶石余额。
func _perform_character_action() -> void:
	if _character_service == null or not _is_current_profile() or not is_instance_valid(_character_page):
		return
	var choice: Dictionary = _character_page.selection() # 使用点击前已展示的等级版本。
	if not choice.get("ready", false):
		return
	_busy = true
	var page: CharacterPage = _character_page # 购买反馈必须回到发起操作的页面。
	page.set_busy(true)
	var result: Dictionary = _character_service.purchase(choice.character_id, choice.skill_id, choice.rank) # 服务复核且同步保存。
	_busy = false
	if is_instance_valid(page):
		page.set_busy(_closing)
	_render()
	if result.get("ok", false):
		Global.mobile.confirm()
		Global.quests_changed.emit() # 技能和任务已在同一事务保存，立即刷新目标卡和红点。
		if is_instance_valid(page) and page == _character_page and not _closing:
			page.show_purchase(choice)
			SoundManager.play_other_SFX(&"prize")
	else:
		_show_result(Meta.CHARACTER_MODE, str(result.get("message", "")), false)

## 用素材弹窗确认 [param chosen]；确认时由研究服务重新校验并执行。
func _confirm_promotion(chosen: Dictionary) -> void:
	var dialog: InventoryDialog = InventoryDialog.new() # 只收集确认，不直接修改资产。
	dialog.setup_confirmation("确认转职", JourneyGuide.promotion_confirmation(_service.quote("promotion", chosen)), "转职", "再想想", Color("a32824"))
	_confirmation = dialog
	_journey.pause(true)
	_promotion_details.set_tracking_enabled(false)
	dialog.closed.connect(func():
		_confirmation = null
		_journey.pause(_closing)
		_promotion_details.set_tracking_enabled(not _closing and not Global.mobile.enabled))
	dialog.confirmed.connect(func(_quantity: int): _execute_action("promotion", chosen))
	dialog.canceled.connect(SoundManager.play_other_SFX.bind(&"tap"))
	add_child(dialog)
	dialog.z_index = _feedback.z_index + 1 # 模态遮罩覆盖仍在淡出的结果提示。
	SoundManager.play_other_SFX(&"buttonclick")

## 执行 [param operation_mode] 的 [param chosen] 快照，结算后按新库存刷新并保存槽位。
func _execute_action(operation_mode: String, chosen: Dictionary) -> void:
	if _busy or _closing or is_queued_for_deletion() or not is_inside_tree() \
			or (operation_mode == "upgrade" and Time.get_ticks_msec() < _upgrade_ready_at):
		return
	if _service == null or not _is_current_profile():
		_show_result(operation_mode, "玩家档案已变更，请重新打开研究室。", false)
		return
	_busy = true
	ui.action.disabled = true
	if operation_mode in ["craft", "upgrade"]:
		ui.action_text.text = Global.localization.revision_text("ui.adventure.ui.research_window._execute_action", "提交中")
		_submit_action(operation_mode, chosen)
		return
	_complete_action(_service.execute(operation_mode, chosen), operation_mode, chosen)

## 预约 [param operation_mode] 的 [param chosen]。提交期间保持忙态，后续点击不排队、不重复扣款。
func _submit_action(operation_mode: String, chosen: Dictionary) -> void:
	var draft := ActionDraft.new(_service, operation_mode, chosen, _pending_enhancement) # 只交付独立选择，不让工作线程读取窗口。
	var complete := _complete_action.bind(operation_mode, chosen) # 接纳失败也从同一出口恢复输入。
	if not Global.save_service.begin_exclusive_commit(draft, complete):
		complete.call({"ok": false, "message": "当前档案无法接受研究提交。"})

## 依据 [param result] 刷新 [param operation_mode] 的库存和 [param chosen] 反馈。窗口离树不影响已受理的提交。
func _complete_action(result: Dictionary, operation_mode: String, chosen: Dictionary) -> void:
	if _closing or not is_inside_tree() or is_queued_for_deletion():
		return
	if operation_mode == "upgrade":
		_pending_enhancement = result.get("request", _pending_enhancement) if result.get("retryable", false) else {}
	if result.get("reload_required", false):
		_busy = false
		_render()
		_feedback.present("操作已保存", str(result.message), false)
		return
	var committed: bool = result.get("ok", false) # 事务完成不等于强化成功，强化可能正常结算失败。
	var succeeded: bool = committed # 动效对应玩家看到的实际结果。
	var detail: String = str(result.get("message", "操作失败。")) # 失败时展示服务给出的具体原因。
	if committed:
		Global.mobile.confirm()
		if not result.get("published_async", false):
			Global.quests_changed.emit()
		if operation_mode == "craft":
			detail = "新卡已放入背包，下次备战记得选上。"
			if _service.inventory.get_item_count(str(chosen.recipe_id)) == 0:
				detail += "配方已用完。"
		elif operation_mode == "promotion":
			detail = "星级保持不变。"
		elif operation_mode == "upgrade":
			succeeded = result.get("success", false)
			var stars: int = int(result.get("stars", 0)) # 主卡结算后的实际星级。
			detail = "主卡仍为 %d 星，耗材卡已保留。" % stars if result.get("protected_failure", false) \
				else "主卡当前为 %d 星。" % stars
	if operation_mode == "upgrade":
		# 成功、业务拒绝和可重试保存错误均只接受一次完整点击意图。
		_upgrade_ready_at = Time.get_ticks_msec() + RESULT_HOLD_MS
		get_tree().create_timer(RESULT_HOLD_MS / 1000.0, true, false, true).timeout.connect(_release_upgrade_feedback.bind(_upgrade_ready_at))
	_busy = false
	_render()
	if committed:
		_remember_selection()
	_show_result(operation_mode, detail, succeeded, committed)

## 仅为 [param deadline] 对应的反馈恢复输入；关闭、换档或更新的反馈均不被旧回调重绘。
func _release_upgrade_feedback(deadline: int) -> void:
	if deadline != _upgrade_ready_at or not is_inside_tree() or is_queued_for_deletion() or _closing or not _is_current_profile():
		return
	var remaining: int = deadline - Time.get_ticks_msec() # 首次定时器可能在渲染帧边界略早到期。
	if remaining > 0:
		get_tree().create_timer(remaining / 1000.0, true, false, true).timeout.connect(_release_upgrade_feedback.bind(deadline))
		return
	# 反馈结束只恢复输入资格，不再查询或重建库存。
	if mode == "upgrade" and not ui.is_empty():
		ui.action.disabled = _busy or _closing or _service == null or not _is_current_profile()

## [param data] 只定位真实模式、配方或主卡，成功返回 true；从不预填耗材或执行研究。
func focus_target(data: Dictionary) -> bool:
	if not _can_select():
		return false
	var target_mode: String = str(data.get("mode", "craft")) # 仅接受研究所已登记的模式。
	if not Meta.MODES.has(target_mode):
		return false
	choose_mode(target_mode)
	if target_mode == Meta.CHARACTER_MODE:
		var role: StringName = StringName(data.get("character_id", "")) # 无角色身份时保留当前合法选择。
		return role == &"" or _character_page.focus_character(role)
	var recipe: String = str(data.get("recipe_id", "")) # 缺配方时不伪造选中。
	if target_mode == "craft" and not recipe.is_empty():
		return guide_recipe(recipe) != null
	var uid: String = str(data.get("card_uid", "")) # 路由只能使用本档实际独立卡实例。
	if not uid.is_empty():
		if target_mode not in ["upgrade", "promotion"] or not _service.main_card_issue(target_mode, uid).is_empty():
			return false
		_picker = Picker.new(target_mode, {}) # 导航从空耗材槽开始，不能恢复到一张昂贵的旧耗材上。
		_pickers[target_mode] = _picker
		_picker.focus(target_mode, Picker.Slot.MAIN_CARD)
		_picker.pick(target_mode, {"uid": uid})
		_render()
	return true

## 教学预选 [param recipe_id]，仍由玩家点击真实按钮并通过原合成事务消耗材料。
func guide_recipe(recipe_id: String) -> Control:
	if not _can_select():
		return null
	if _service.inventory.get_item_count(recipe_id) < 1:
		return null
	if mode != "craft" or _picker.key_for(Picker.Slot.RECIPE) != recipe_id:
		_select_mode("craft")
		_picker.pick(mode, {"id": recipe_id})
		_render()
	return ui.action

## 按 [param operation_mode]、[param detail] 与 [param succeeded] 展示反馈。强化只有 [param committed] 才公布抽样结果。
func _show_result(operation_mode: String, detail: String, succeeded: bool, committed: bool = false) -> void:
	var heading: String = Meta.title(operation_mode) + ("成功" if succeeded else "失败") # 模式名和结算结果组成标题。
	if operation_mode == "upgrade" and not committed:
		heading = "强化未提交"
	_feedback.present(heading, detail, succeeded)
	SoundManager.play_other_SFX(&"prize" if succeeded else &"buzzer")

## 在按钮收到 GUI 输入前处理 [param event]；系统认可的第二次点击即使跨过固定反馈窗口也不会再次扣费。
func _filter_upgrade_double_click(event: InputEventMouseButton) -> bool:
	if event.button_index != MOUSE_BUTTON_LEFT:
		return false
	if not event.pressed:
		if _blocked_mouse != event.device:
			return false
		_blocked_mouse = null
		return true
	if _blocked_mouse == event.device:
		_blocked_mouse = null # 失焦可能丢失释放；下一次独立按下开始新的配对。
	if not event.double_click or mode != "upgrade" or not _can_select() or ui.is_empty():
		return false
	var action: Control = ui.action # 在窗口坐标进入控件 GUI 处理前转换到按钮局部。
	var local_event := action.make_input_local(event) as InputEventMouseButton # 按钮可能处于缩放画布中。
	if not action.is_visible_in_tree() or not Rect2(Vector2.ZERO, action.size).has_point(local_event.position):
		return false
	var hovered: Control = get_viewport().gui_get_hovered_control() # 位于按钮上的其他模态控件仍应收到自己的双击。
	if hovered != null and hovered != action and not action.is_ancestor_of(hovered):
		return false
	_blocked_mouse = event.device
	return true

func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton and _filter_upgrade_double_click(event):
		get_viewport().set_input_as_handled()
		return
	if _closing or not is_visible_in_tree() or is_instance_valid(_confirmation):
		return
	if event.is_action_pressed(&"ui_cancel"):
		if is_instance_valid(_rules):
			_rules.dismiss()
		elif is_instance_valid(_history):
			_history.dismiss()
		elif not is_instance_valid(_character_page) or not _character_page.close_skill_details():
			request_close()
		get_viewport().set_input_as_handled()

## 开始关闭动效；外部入口已播放按键音时将 [param play_sound] 设为 false。
func request_close(play_sound: bool = true) -> void:
	if _closing or _busy:
		return
	_closing = true
	if _is_current_profile():
		Global.config_service.flush_research_selection()
	if is_instance_valid(_character_page):
		_character_page.set_busy(true)
	_promotion_details.set_tracking_enabled(false)
	if play_sound:
		SoundManager.play_other_SFX(&"buttonclick")
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade_to(0.0, 0.15)
	_fade.finished.connect(func():
		closed.emit()
		queue_free())
