## 仅开发验证工作台。正式界面、美术、叙事及交互须独立确认，不从此模板派生设计。
extends PanelContainer
class_name RiftRunProbeView

## 向控制器发出操作请求；不写任何账本。
signal requested(command: String, id: String, args: Dictionary)

## 当前滚动内容。
var _content: VBoxContainer
## 当前只读 Run。
var _state: RiftRunState
## 复用原 P2 装配面板；只在非战斗页面隐藏其开战按钮。
var _equipment: RiftBattlePanel

## 创建仅供开发的原生控件布局。
func setup() -> void:
	theme = preload("res://scripts/adventure/island_ui.gd").make_theme()
	theme.default_font_size = 19
	var scroll := ScrollContainer.new() # 小屏也能滚动完整验证控件。
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	_content = VBoxContainer.new()
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.add_theme_constant_override("separation", 8)
	scroll.add_child(_content)

## [param state] 已提交快照；[param message] 当前反馈；[param has_checkpoint] 是否存在未知或旧快照。
func render(state: RiftRunState, message: String, has_checkpoint: bool) -> void:
	var prior_uid: String = _equipment.selected_base() if is_instance_valid(_equipment) else "" # 保留装配操作目标。
	var prior_slot: int = _equipment.selected_slot() if is_instance_valid(_equipment) else 0 # 保留槽位。
	_equipment = null
	_state = state
	for child: Node in _content.get_children(): # 清除上次显示，不保留陈旧按钮回调。
		_content.remove_child(child)
		child.queue_free()
	_label("时空乱流 · P4 开发工作台（非正式玩法）")
	_label(message)
	_button("历史对局","history")
	if state == null:
		_button("新建测试局", "create", "", has_checkpoint)
		if has_checkpoint:
			_label("已有快照无法读取；保留原存档，不自动覆盖。")
		_button("单场 P2 机制验证", "single")
		_button("返回奇境地图", "exit")
		return
	var data: Dictionary = state.data # 显示真实已提交值。
	_label("第 %d 层 / 第 %d 房间   阳光 %d   经验 %d   等级 %d   容错 %d/3" % [int(data.floor), int(data.room), int(data.sun), int(data.xp), int(data.level), int(data.lives)])
	var threshold: int=state.rules.level_threshold(int(data.level)+1) # 下一等级累计经验，由成长领域提供。
	if threshold>0:
		_label("下一等级：累计经验 %d · 还需 %d"%[threshold,maxi(0,threshold-int(data.xp))])
	_label("容量 %d   基座 %d   弹药 %d   附魔书 %d   已通关 %d" % [state.build.capacity_limit, state.build.base_ids().size(), state.build.projectile_ids().size(), data.books.size(), int(data.cleared)] + RiftEventContracts.status(state))
	if state.rules.settlement!=null and data.phase!=RiftRunState.FINISHED:
		_label("已保存耗时 "+RiftSettlementPanel.duration(int(data.statistics.elapsed_ms)))
	if state.rules.cycle != null:
		_label("主题：%s · 累计试炼 %d · Boss 胜场 %d" % [str(state.rules.cycle.themes[data.theme].label), data.trials.size(), int(data.boss_wins)])
	if not state.is_starter_draft() and data.phase != RiftRunState.FINISHED and not RiftCommerceFlow.pending(state) and not RiftEventFlow.active(state):
		_equipment = RiftBattlePanel.new()
		_content.add_child(_equipment)
		_equipment.setup(state.build, false, prior_uid, prior_slot)
		_equipment.refresh("局内构筑", false)
		_equipment.equip_requested.connect(func(uid: String, slot: int, projectile: String): requested.emit("equip", uid, {"slot": slot, "projectile": projectile}))
	match str(data.phase):
		RiftRunState.START_BASE, RiftRunState.START_PROJECTILE:
			_label("选择初始基座" if data.phase == RiftRunState.START_BASE else "选择初始子弹")
			for offer: Dictionary in data.starter_offers: # 直接读取已保存的候选，不重新抽取。
				var card_name: String = RiftCardText.display_name_for(state.build, offer) # 对应目录名称。
				_button("%s · %s" % [card_name, RiftRarity.label(int(offer.score))], "starter", RiftStartProfile.offer_id(offer))
		RiftRunState.ROUTE:
			_label("从已冻结的三个路线中选择")
			for id: String in data.route: # 房间定义显示，不让 UI 自行随机。
				_button(str(state.rules.rooms[id].label), "select", id)
		RiftRunState.ROOM:
			_render_room()
		RiftRunState.LEVEL:
			_label("等级奖励三选一" if state.rules.level_curve==null else "等级奖励三选一 · 保底容量 +%d"%state.rules.level_curve.capacity_gain(int(data.level)+1))
			for id: String in data.level_offers: # 已冻结等级候选。
				_button(str(state.rules.level_rewards[id].label), "level", id)
		RiftRunState.FLOOR:
			_render_trials()
		RiftRunState.BOSS:
			_label("强制第十一房：" + str(state.room_definition().label) + " · 失败直接结束")
			_button("进入 Boss 测试战斗", "battle")
		RiftRunState.THEME:
			_label("选择下一轮主题（测试模板）")
			for id: String in data.theme_offers: # 已冻结主题候选。
				_button(RiftThemeHistory.label(state,id), "theme", id)
		RiftRunState.FINISHED:
			_render_payout()
	_button("返回奇境地图（保留检查点）", "exit")
	if state.rules.settlement!=null:
		if data.phase==RiftRunState.FINISHED:
			_button("开始下一局","restart")
		elif RiftRunFlow.can_retire(state):
			_button("结束本局并结算","retire")
	else:
		_button("清除本测试局","discard")
## 当前五选试炼批次；同一批已选择项禁止重复。
func _render_trials() -> void:
	if _state.rules.cycle == null:
		_label("P3 旧模板层末边界。")
		return
	var data: Dictionary = _state.data # 当前冻结选择批次。
	var remaining: int = (2 if data.trial_context == "after_boss" else 1) - data.trial_picks.size() # 仍需选择项数。
	_label("强制试炼：还需选择 %d 项（测试效果）" % remaining)
	for id: String in data.trial_offers: # 不由 UI 抽取。
		_button(str(_state.rules.cycle.trial_definition(id,int(data.floor)).label), "trial", id, id in data.trial_picks)
## 开发奖励预览：候选库存计算及收据持久化，明确不发实际奖励。
func _render_payout() -> void:
	if _state.rules.settlement!=null:
		var panel:=RiftSettlementPanel.new() # 仅渲染冻结回执。
		_content.add_child(panel)
		panel.setup(_state.data.payout_receipt,_state)
		return
	_label("测试 Run 结束：" + str(_state.data.result) + "。不发正式局外奖励。")
	if _state.rules.cycle == null:
		return
	var plan: Dictionary = RiftPayoutPlan.quote(_state) # 纯配置确定奖励，不写档案。
	_label("测试结算：金币 %d · 道具 %s" % [int(plan.get("coins", 0)), str(plan.get("items", {}))])
	_button("验证结算并保存预览收据（不发奖）", "payout_preview", "", not _state.data.payout_receipt.is_empty())

## 当前房间对应的开发控件。
func _render_room() -> void:
	var room: Dictionary = _state.room_definition() # 已选择的具体房间。
	_label(str(room.label))
	if RiftRunRules.is_combat(str(room.kind)):
		if _state.rules.encounter_curve!=null:
			var band: Dictionary=RiftThemeRoster.adjust(_state.rules.encounter_curve.spec(int(_state.data.floor),int(_state.data.room),room.kind=="elite"),RiftThemeHistory.current(_state))
			_label("参考威胁预算 %d（试炼前）；实际阵容在备战显示。"%int(band.budget))
		_button("进入战斗", "battle")
		return
	if RiftEventFlow.active(_state):
		var event_panel:=RiftEventPanel.new() # 只展示已提交阶段。
		_content.add_child(event_panel)
		event_panel.requested.connect(func(id: String,args: Dictionary): requested.emit("action",id,args))
		event_panel.setup(_state)
		return
	if RiftCommerceFlow.active(_state):
		var panel: RiftCommercePanel=RiftShopPanel.new() if room.kind=="shop" else RiftForgePanel.new()
		_content.add_child(panel)
		panel.requested.connect(func(id: String,args: Dictionary): requested.emit("action",id,args))
		panel.setup(_state)
		_button("结束本房间","leave","",RiftCommerceFlow.pending(_state))
		return
	var legacy:=RiftLegacyRoomPanel.new() # 旧固定操作与新房间分开。
	_content.add_child(legacy)
	legacy.requested.connect(func(id: String,args: Dictionary): requested.emit("action",id,args))
	legacy.setup(_state)
	if str(room.kind) in ["shop","blacksmith"]:
		_button("结束本房间","leave")

## [param text] 开发状态说明。
func _label(text: String) -> void:
	var label := Label.new() # 原生换行。
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_content.add_child(label)

## [param label]、[param command]、[param id] 请求身份；[param disabled] 禁用已用库存。
func _button(label: String, command: String, id: String = "", disabled: bool = false) -> Button:
	var button := Button.new() # 原生控件仅转发请求。
	button.text = label
	button.disabled = disabled
	button.pressed.connect(func(): requested.emit(command,id,{}))
	_content.add_child(button)
	return button
