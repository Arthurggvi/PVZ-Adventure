## 图书馆窗口编排：持有临时选择与展示状态，资产操作全部委托图书馆服务。
extends Control

## 通知统一模态宿主释放窗口引用。
signal closed
## 独立布局与已有书本美术。
const View = preload("res://scripts/adventure/ui/library_panel_view.gd")
## 图书馆事务服务。
const Service = preload("res://scripts/adventure/library/library_service.gd")
## 共享操作反馈，避免常驻冗余说明。
const Feedback = preload("res://scripts/adventure/ui/research_feedback.gd")
## 本窗口固定皮肤的动态路径集合。
const ResourcePaths = preload("res://scripts/adventure/ui/ui_resource_paths.gd")
## 各页首次实际打开时解释一句，详细规则保留在手册。
const JourneyGuide = preload("res://scripts/adventure/tutorial/journey_context_guide.gd")
## 当前窗口独立管理每个页签的短提示。
var _journey: JourneyGuide

## 首屏准备只含固定布局；随机货架生成并保存后再按实际书目准备预览。
static func get_initial_resource_paths() -> PackedStringArray:
	var paths: PackedStringArray = ResourcePaths.frame() # 不为了预热触发每日刷新或任何存档写入。
	paths.append_array(ResourcePaths.skin(PackedStringArray(["overlays/star_filled.png",
		"res://assets/adventure/ui/bottom_bar/icons/icon_deck.png"]),
		PackedStringArray(["buttons/action_neutral", "buttons/action_confirm", "slots/item_slot"])))
	return paths
## 当前展示画布，按窗口等比适配。
var _view: View
## 当前档案的图书馆服务，不跨档复用。
var _service: Service
## 开馆时的档案身份，切换后立即关闭。
var _opened_state: AdventureState
## 当前页签，只允许 today / convert / synthesize。
var _mode := "today"
## 阶级过滤，零表示全部。
var _tier := 0
## 预留的材料 ID，重复项代表多本同书，不提前扣库存。
var _selected: Array[String] = []
## 定向目标物种；零为普通转换，未选植物时使用规则中的占位值。
var _target_plant := 0
## 当前页最近成功取得的技能书 ID。
var _result := ""
## 非阻塞的结果提示条。
var _feedback: Feedback
## 输入防重入与退出标志。
var _busy := false
## 退出标志防止关闭动画期间继续交易。
var _closing := false
## 入场和退出共用补间，快速关闭时停止旧补间。
var _fade: Tween
## 已观察自然日；轮询仅在跨日或首次货架失败后触发保存。
var _observed_day := ""
## 移动端购书、换架和消耗材料复用背包已有的模态确认和返回行为。
const TradeDialog = preload("res://scripts/adventure/ui/inventory_dialog.gd")
## 当前待确认操作只属于打开的档案，不跨窗口保留。
var _confirmation: TradeDialog

## 每日货架成功持久化后，等待当前五本书的实际预览准备完成。
func is_content_ready() -> bool:
	return is_instance_valid(_view) and _view.is_content_ready()

## 创建窗口并绑定现有档案；只有成功保存后的每日货架才会显示。
func _ready() -> void:
	_journey = JourneyGuide.new()
	add_child(_journey)
	name = "LibraryWindow"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_opened_state = Global.global_game_state.adventure_state
	_service = Service.new(_opened_state, Global.adventure_inventory, Global.global_game_state, Global.save_service.save_now)
	var shade := ColorRect.new() # 全屏暗幕防止点击穿透背景建筑。
	shade.color = Color(0.025, 0.035, 0.025, 0.78)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	_view = View.new()
	add_child(_view)
	_view.action_requested.connect(_on_action)
	_feedback = Feedback.new()
	add_child(_feedback)
	Global.user_manager.signal_users_update.connect(_profile_changed)
	Global.global_game_state.coin_value_changed.connect(_coins_changed, CONNECT_DEFERRED)
	var timer := Timer.new() # 保持面板跨午夜时同步货架，不逐帧读系统日期。
	timer.wait_time = 1.0
	timer.timeout.connect(_check_day)
	add_child(timer)
	timer.start()
	_sync_day()
	_render()
	Global.mobile.bind_modal(self, _fit)
	resized.connect(_fit)
	_fit()
	modulate.a = 0.0
	_fade = create_tween()
	_fade.tween_property(self, "modulate:a", 1.0, 0.18)

## 手机在安全区内居中，桌面保留工具栏。
func _fit() -> void:
	if Global.mobile.enabled:
		Global.mobile.fit(_view, View.DESIGN, 10)
		return
	var factor: float = maxf(0.1, minf((size.x - 30) / View.DESIGN.x, (size.y - 80) / View.DESIGN.y)) # 全画布保持文字与格子比例。
	_view.scale = Vector2.ONE * factor
	_view.position = Vector2((size.x - View.DESIGN.x * factor) * 0.5, (size.y - 64 - View.DESIGN.y * factor) * 0.5)

## 当前档案必须仍被真实存档服务加载，过期窗口不能提交。
func _is_current() -> bool:
	return not _closing and Global.global_game_state != null and Global.global_game_state.adventure_state == _opened_state \
		and Global.save_service != null and Global.save_service.is_current_profile_loaded() \
		and Global.adventure_inventory != null and Global.adventure_inventory.owns_state(_opened_state) \
		and AdventureQuestService.feature_unlocked(_opened_state, "library")

## 使用正常切页入口打开 [param mode]，返回真实页签供教学定位；不提交交易。
func guide_tab(mode: String) -> Control:
	if not _is_current() or _busy:
		return null
	if mode != _mode:
		_on_action("mode", mode)
	return _view.tab_control(mode)

## [param data] 只指定真实页签，不买书、不刷新货架、不自动投料；成功定位返回 true。
func focus_target(data: Dictionary) -> bool:
	var mode: String = str(data.get("mode", "today")) # 当前图书馆只有三个真实操作页。
	return mode in ["today", "convert", "synthesize"] and guide_tab(mode) != null

## 从实时库存及货架生成纯展示快照。
func _render() -> void:
	if not _is_current():
		return
	var shelf: Dictionary = _service.shelf() # 过期且未成功保存的新货架显示重试入口，不显示无法购买的旧货位。
	var today: String = AdventureQuestService.today() # 同次绘制共用日期，更新失败或时钟回拨时不允许付费换书。
	if str(shelf.day) < today:
		shelf.offers = []
	var plants: Array[int] = [] # 只在定向时投影可选物种。
	if _target_plant != 0:
		plants = _target_plants()
		if _target_plant > 0 and _target_plant not in plants:
			_target_plant = Service.Rules.UNSELECTED_TARGET
	_view.render({"mode": _mode, "tier": _tier, "coins": Global.global_game_state.coin_value,
		"shelf": shelf, "today": today, "selected": _selected.duplicate(), "result": _result,
		"target_plant": _target_plant, "target_plants": plants,
		"available": _service.available(_mode, _selected, _tier) if _mode != "today" else [],
		"quote": _service.quote(_mode, _selected, _target_plant) if _mode != "today" else {"ready": false}})
	var hints := {"today": "先看适用植物，再挑转职书。植物到5星可一转。",
		"convert": "同阶书可换新书。看清结果范围，再确认。",
		"synthesize": "同植物、同阶的三本书，可以合成下一阶。"} # 仅介绍当前页，不强制切页。
	_journey.present(self, "guide_library_" + _mode, hints[_mode])

## 投入首本后按实际等阶筛选定向植物，选书前允许从整个目录挑选。
func _target_plants() -> Array[int]:
	var first: Dictionary = Service.Rules.Books.definition(_selected[0]) if not _selected.is_empty() else {} # 等阶由材料决定。
	return Service.Rules.target_plants(int(first.get("tier", 0)))

## 处理纯表现层发送的 [param action] 与 [param data]；交易前再次验证档案和实时材料。
func _on_action(action: String, data: Variant) -> void:
	if _busy or _closing or is_instance_valid(_confirmation):
		return
	if action == "close":
		request_close()
		return
	if not _is_current():
		request_close()
		return
	SoundManager.play_other_SFX(&"tap")
	match action:
		"mode":
			if str(data) not in ["today", "convert", "synthesize"] or _mode == str(data):
				return
			_mode = str(data)
			_tier = 0
			_selected.clear()
			_target_plant = 0
			_result = ""
		"tier":
			_tier = clampi(int(data), 0, 4 if _mode == "convert" else 3)
		"directed":
			if _mode != "convert" or bool(data) == (_target_plant != 0):
				return
			_target_plant = Service.Rules.UNSELECTED_TARGET if bool(data) else 0
			var required: int = Service.Rules.required_books(_mode, _target_plant) # 关闭定向时只撤回额外的第三槽预留。
			if _selected.size() > required:
				_selected.resize(required)
			_result = ""
		"target_plant":
			if _mode != "convert" or _target_plant == 0 or int(data) not in _target_plants():
				return
			if _target_plant != int(data):
				_target_plant = int(data)
				_result = ""
		"select":
			if _mode == "today" or _selected.size() >= Service.Rules.required_books(_mode, _target_plant):
				return
			for entry: Dictionary in _service.available(_mode, _selected, _tier): # 只允许追加仍有余量的合法候选。
				if str(entry.id) == str(data):
					_selected.append(str(data))
					_result = ""
					break
		"remove":
			if int(data) >= 0 and int(data) < _selected.size():
				_selected.remove_at(int(data))
		"clear":
			_selected.clear()
		"retry":
			_sync_day()
		"refresh", "buy", "combine":
			if Global.mobile.enabled:
				_confirm_trade(action, data)
				return
			_trade(action, data)
			return
	_render()

## 以 [param action] 和 [param data] 记录玩家所见的书架版本与槽位。取消不会消耗货币或书籍。
func _confirm_trade(action: String, data: Variant) -> void:
	var heading := "换一批" # 付费刷新会替换未购买的书，需要同时告知次数限制。
	var message := "花费 %s 金币更换今日书籍？\n每天只能更换一次。" % View.money(Service.Rules.REFRESH_COST) # 价格沿用交易规则。
	if action == "buy":
		var shelf := _service.shelf() # 快照变化时重画货架，不把现价交给旧槽位。
		if shelf.revision != data.revision or int(data.slot) < 0 or int(data.slot) >= shelf.offers.size():
			_render()
			return
		var id := str(shelf.offers[data.slot].id) # 同一本书的名称、阶级和定价一起展示。
		var book: Dictionary = View.PromotionText.definition(id) # 对应当前语言的书名。
		heading = "购买技能书"
		message = "%s · %s\n花费 %s 金币购买「%s」？" % [View.Names.plant_name(int(book.plant_type)),
			View.tier_name(int(book.tier)), View.money(Service.Rules.PRICES[int(book.tier) - 1]), book.title]
	elif action == "combine":
		heading = "转换书籍" if _mode == "convert" else "合成书籍"
		var names := PackedStringArray() # 列出本次将消耗的材料，允许重复。
		for id: String in _selected: # 顺序与工作台槽位一致。
			names.append(View.PromotionText.definition(id).title)
		message = "将消耗 %d 本技能书\n%s" % [names.size(), "、".join(names)]
	_confirmation = TradeDialog.new()
	_confirmation.scroll_message = true
	_confirmation.setup_confirmation(heading, message, "确认", "取消")
	_journey.pause(true)
	_confirmation.closed.connect(func() -> void:
		_confirmation = null
		_journey.pause(_closing))
	_confirmation.confirmed.connect(func(_quantity: int) -> void: _trade(action, data))
	add_child(_confirmation)

## 提交 [param action] 和 [param data]，版本、余额与材料校验均由原交易服务完成。
func _trade(action: String, data: Variant) -> void:
	if _busy or _closing or not _is_current():
		return
	_busy = true
	var outcome: Dictionary = {} # 所有资产结果都来自事务服务，不提前展示成功。
	if action == "refresh":
		outcome = _service.refresh(int(data))
	elif action == "buy":
		outcome = _service.buy(int(data.revision), int(data.slot))
	else:
		outcome = _service.combine(_mode, _selected, _target_plant)
	_busy = false
	if outcome.ok:
		Global.mobile.confirm()
		var gained: String = str(outcome.get("book", "")) # 已保存结果才进入提示及预览。
		if action == "combine":
			_selected.clear()
			_result = gained
		_feedback.present("书架已更新" if gained.is_empty() else "已获得技能书",
			"" if gained.is_empty() else "%s · %s" % [View.Names.plant_name(int(Service.Rules.Books.definition(gained).plant_type)), View.PromotionText.definition(gained).title], true)
	else:
		_feedback.present("操作未完成", str(outcome.message), false)
		# 午夜前按钮提交时先拒绝收费，再独立刷新免费货架。
		if AdventureQuestService.today() != _observed_day:
			_sync_day()
	_render()

## 同步日期；失败记住本次观察日期，避免每秒重复存档与提示，可手动重试。
func _sync_day() -> void:
	if not _is_current():
		return
	_observed_day = AdventureQuestService.today()
	_busy = true
	var outcome: Dictionary = _service.ensure_today() # 首次免费货架也必须先落盘。
	_busy = false
	if not outcome.ok:
		_feedback.present("书架未更新", str(outcome.message), false)

## 定时确认日期与档案身份；自然日变化后重绘整批货架。
func _check_day() -> void:
	if _closing or _busy:
		return
	if not _is_current():
		request_close()
	elif AdventureQuestService.today() != _observed_day:
		_sync_day()
		_render()

## [param _amount] 是新余额通知；延迟连接避免在事务提交中重绘临时状态。
func _coins_changed(_amount: int) -> void:
	if not _busy:
		_render()

## 档案切换关闭旧窗口，同档重命名继续使用当前货架。
func _profile_changed() -> void:
	if not _is_current():
		request_close()

## [param event] 的取消键优先收起植物目录，再关闭图书馆。
func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		if not _view.dismiss_plant_picker():
			request_close()

## 播放关闭动效，结束后释放宿主引用；退出期间不允许再次交易。
func request_close() -> void:
	if _closing or _busy:
		return
	_closing = true
	if is_instance_valid(_fade):
		_fade.kill()
	_fade = create_tween()
	_fade.tween_property(self, "modulate:a", 0.0, 0.14)
	_fade.tween_callback(_finish_close)

## 关闭信号只发出一次，统一模态管理器负责恢复主菜单交互。
func _finish_close() -> void:
	closed.emit()
	queue_free()
