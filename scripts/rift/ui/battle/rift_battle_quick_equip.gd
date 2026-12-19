## 战场快装的环形托盘。直接复用真实弹槽、短轨和原生拖放。
extends Control
class_name RiftBattleQuickEquip

## 舞台的几何和材质均为现场绘制，不接管装配规则。
const Stage = preload("res://scripts/rift/ui/battle/rift_battle_quick_stage.gd")
## 与场上植物投放一致的分段空间反馈。
const CapacityGauge = preload("res://scripts/rift/ui/battle/rift_battle_capacity_gauge.gd")
## 词条按卡牌详情的实际口径展示。
const ReadoutData = preload("res://scripts/rift/ui/production/card_readout/rift_card_readout_data.gd")
## 常驻弹槽具有统一热区。
const SOCKET_EDGE := 41.0

## 真实构筑。
var _build: RiftBuildState
## 本体稳定身份。
var _uid: String = ""
## 当前手持弹药；切换本体保留。
var _ammo: String = ""
## 当前真实槽序。
var _slot: int = 0
## 统一拖放域。
var _scope: int = 0
var _touch_session: RiftBattleTokenTouch
## 紧凑本体索引。
var roster: RiftBattleRibbon
## 弹药物件列。
var ammunition: RiftBattleRibbon
## 稳定槽节点；切换本体只更新数据。
var slots: Array[RiftBattleSlot] = []
## 舞台与托盘下沿的快读槽。
var _stage: Stage
## 容量候选只在可能影响棋盘时出现。
var _capacity: CapacityGauge
## 鼠标或手持弹药正在预判的槽。
var _quoted: int = -1
## 卸下选中弹药的原生扣件。
var _unload: RiftBattleUnload
## 当前开合动画。
var _motion: Tween
## 正在收起时拒绝迟到的装配意图。
var _closing: bool = false
## 本场已永久结束装配；不允许迟到的选择重新装载纹理。
var _retired: bool = false
## 托盘已展开的程度，闭合时趋近零。
var _reveal: float = 0.0
## 根据 HUD 大小计算的落位。
var _home: Vector2
## 展开方向略向操作来源偏移。
var _approach: Vector2
## 只有狭小视口才缩小实际热区。
var _fit: float = 1.0
## [param base] 真实基座，[param index] 槽序，[param ammo] 弹药身份。空值意味着卸弹。
signal equip_intent(base: String, index: int, ammo: String)
## [param data] 按需详读，[param rect] 视口锚点。
signal inspected(data: Dictionary, rect: Rect2)
## 结束悬停或详读。
signal inspection_ended
## 当前托盘开始收起。
signal closed
## 返回路线走宿主原有入口。
signal leave_requested
## [param data] 原生拖放开始时的牌件。
signal drag_began(data: Dictionary)
## [param success] 视口报告的原生拖放结果。
signal drag_finished(success: bool)

## [param build] 真实构筑，[param scope] HUD 的拖放域。
func setup(build: RiftBuildState, scope: int,touch_session: RiftBattleTokenTouch=null) -> void:
	_build = build
	_scope = scope
	_touch_session = touch_session
	size = Stage.EXTENT
	mouse_filter = Control.MOUSE_FILTER_STOP
	_stage = Stage.new()
	add_child(_stage)
	_stage.setup()
	_action("back", Vector2(12, 6), "返回路线", func():
		if not _closing:
			leave_requested.emit())
	_action("close", Vector2(399, 6), "收起", dismiss)
	roster = _ribbon(Vector2(34, 34))
	roster.position = Vector2(60, 7)
	roster.activated.connect(func(data: Dictionary):
		if not _closing:
			select_base(str(data.uid)))
	_make_capacity()
	const RECESS := "res://assets/rift/ui/assembly_recess.webp" # 与背包共用浅凹槽纹理。
	var recess: Texture2D = load(RECESS) as Texture2D if ResourceLoader.exists(RECESS, "Texture2D") else null # 资源缺失仍保留铜环落点。
	for index: int in RiftBaseTraits.MAX_SLOTS: # 由权威物理上限创建稳定目标。
		var node: RiftBattleSlot = RiftBattleSlot.new() # 改变容器不重新创建拖放源。
		node.custom_minimum_size = Vector2.ONE * SOCKET_EDGE
		node.size = node.custom_minimum_size
		node.build = build
		node.touch_session = _touch_session
		node.recess = recess
		node.drag_scope = scope
		node.socket = index
		add_child(node)
		node.pressed.connect(_choose_slot.bind(index))
		node.equip_intent.connect(_commit)
		node.candidate.connect(_candidate)
		node.candidate_left.connect(_left_candidate)
		_wire(node)
		slots.append(node)
	ammunition = _ribbon(Vector2(40, 38))
	ammunition.activated.connect(_choose_ammo)
	_unload = RiftBattleUnload.new()
	_unload.touch_session = _touch_session
	_unload.drag_scope = scope
	add_child(_unload)
	_unload.setup("unload", func(): _commit(_uid, _slot, ""))
	_unload.custom_minimum_size = Vector2(36, 38)
	_unload.size = _unload.custom_minimum_size
	_unload.unload_intent.connect(_commit)
	_unload.set_hint("卸下弹药", "")
	_unload.inspected.connect(_show_action_hint)
	_unload.inspection_ended.connect(_hide_caption)
	hide()

## [param key] 原生工具图案，[param at] 面内位置，[param hint] 工具名称，[param run] 实际行动。
func _action(key: String, at: Vector2, hint: String, run: Callable) -> void:
	var button: RiftBattleAction = RiftBattleAction.new() # 关闭与返回沿用相同键鼠／触屏逻辑。
	button.touch_session = _touch_session
	add_child(button)
	button.setup(key, run)
	button.custom_minimum_size = Vector2(36, 34)
	button.position = at
	button.size = button.custom_minimum_size
	button.set_hint(hint, "")
	button.inspected.connect(_show_action_hint)
	button.inspection_ended.connect(_hide_caption)

## 小刻尺沿用原工具栏右端，远离槽位及活的植物。
func _make_capacity() -> void:
	_capacity = CapacityGauge.new()
	_capacity.position = Vector2(264,7)
	add_child(_capacity)

## [param extent] 牌件实际尺寸。两条短轨均沿用既有的排序、翻页和拖放。
func _ribbon(extent: Vector2) -> RiftBattleRibbon:
	var ribbon: RiftBattleRibbon = RiftBattleRibbon.new() # 源卡由原生短轨按 UID 补位。
	ribbon.item_size = extent
	ribbon.gap = 5.0
	add_child(ribbon)
	ribbon.setup(_scope,_touch_session)
	_wire(ribbon)
	return ribbon

## [param source] 原生槽或短轨；共享手势和紧凑快读区。
func _wire(source: Control) -> void:
	source.connect("inspected", _inspect_item)
	source.connect("inspection_ended", _hide_caption)
	source.connect("drag_began", _drag_started)
	source.connect("drag_finished", _drag_ended)

## [param area] HUD 可用画布；左侧区域打开，四边始终留出棋盘。
func layout_for(area: Vector2) -> void:
	if Global.mobile.enabled:
		# 使用与拖放相同的父画布坐标，完整让出顶部卡条和底部开战按钮。
		var usable: Rect2 = get_parent_control().get_global_transform_with_canvas().affine_inverse() * Global.mobile.safe_rect(10) # 快捷盘从上方弹出。
		usable = usable.intersection(Rect2(0, 88, area.x, maxf(1.0, area.y-178)))
		_fit = maxf(.1, minf(1.47 * Global.mobile.ui_scale, minf(usable.size.x/size.x, usable.size.y/size.y)))
		_home = usable.get_center() - size * .5
		_present(_reveal)
		return
	_fit = maxf(0.1, minf(1.0, minf((area.x - 24.0) / size.x, (area.y - 104.0) / size.y)))
	var extent: Vector2 = size * _fit # 按比例适配完整热区。
	_home = Vector2(clampf(area.x * 0.43 - extent.x * 0.5, 12, maxf(12, area.x - extent.x - 12)),
		clampf(92, 12, maxf(12, area.y - extent.y - 12)))
	_present(_reveal)

## [param uid] 永久本体；切换本体时让装配槽与物件继续沿用同一套拖放。
func select_base(uid: String) -> void:
	if _retired or not _build.inventory.has_card(uid, "base"):
		return
	if uid == _uid and visible and not _closing:
		return
	var opening: bool = not visible or _closing # 只在真的打开时展开托盘。
	_uid = uid
	_slot = clampi(_slot, 0, maxi(0, _build.sockets(uid).size() - 1))
	_closing = false
	_hide_caption()
	show()
	refresh()
	if opening:
		var parent: Control = get_parent() as Control # 与真实点击坐标使用相同的 HUD 画布。
		_approach = (parent.get_local_mouse_position() - _home - size * (_fit * 0.5)).limit_length(16)
		_animate(1.0, 0.23)

## 成功回执或换株时，从唯一构筑重新投影槽位和弹药归属。
func refresh() -> void:
	if _retired or _uid.is_empty() or _closing:
		return
	var available: Array[Dictionary] = RiftBattleCards.roster(_build) # 本体索引仍含所有真实实例。
	var rounds: Array[Dictionary] = RiftBattleCards.ammunition(_build) # 未装弹药在前，已装在后。
	roster.set_items(available)
	roster.set_selected(_uid)
	ammunition.set_items(rounds)
	ammunition.set_selected(_ammo)
	var base: Dictionary = _build.inventory.card(_uid) # 中心只显示真实所选植物。
	_stage.feature(RiftUiArt.texture(RiftUiArt.card_key(_build, base)), RiftBattleSkin.tier(int(base.score)), RiftRarity.tier(int(base.score)))
	var equipped: Array[String] = _build.sockets(_uid) # 实际弹槽与逻辑顺序。
	for index: int in slots.size(): # 只有真正可用的圆槽能接收拖放。
		var node: RiftBattleSlot = slots[index] # 保留原生按钮和手势身份。
		node.visible = index < equipped.size()
		if not node.visible:
			node.configure({}, _scope) # 不让上一个植物的多余弹槽继续持有弹药图标。
			continue
		var changed_base: bool = node.base_uid != _uid # 换株时从弧心向两端柔和显影。
		node.base_uid = _uid
		var item: Dictionary = RiftBattleCards.item(_build, equipped[index], "slot") if not equipped[index].is_empty() else {
			"uid": "empty_" + str(index), "kind": "slot", "title": "空弹槽", "body": "拖入弹药"} # 可见文案只给下一步。
		item.merge({"owner": _uid, "slot": index, "selected": index == _slot, "draggable": not equipped[index].is_empty()}, true)
		node.configure(item, _scope)
		node.position = _stage.slot_center(index, equipped.size()) - node.size * 0.5
		if changed_base:
			RiftUiFeedback.reveal(node, 0.13 + 0.022 * absf(index - (equipped.size() - 1) * 0.5))
	_layout_tray(available.size(), rounds.size(), equipped.size())
	_unload.disabled = equipped.is_empty() or equipped[_slot].is_empty()
	_restore_capacity()

## [param bases] 可选本体数，[param rounds] 弹药库存数，[param count] 当前可见的真实槽数。
func _layout_tray(bases: int, rounds: int, count: int) -> void:
	roster.size = Vector2(minf(193.0, float(bases * 39 - 5)), 34)
	var span: float = clampf(float(rounds * 45 - 5), 40.0, 346.0) # 短库存居中，长库存继续用原生翻页耳。
	var left: float = (size.x - span - 42.0) * 0.5 # 弹药和卸弹扣作为一个整体。
	ammunition.size = Vector2(span, 38)
	ammunition.position = Vector2(left, Stage.TRAY_TOP)
	_unload.position = ammunition.position + Vector2(span + 6, 0)
	_unload.visible = rounds > 0
	_stage.fit(count, Rect2(left - 5, Stage.TRAY_TOP - 4, span + 52, 46) if rounds > 0 else Rect2())

## [param data] 只拿起实际弹药；再点同一件会放回。
func _choose_ammo(data: Dictionary) -> void:
	if _closing:
		return
	_ammo = "" if _ammo == str(data.uid) else str(data.uid)
	ammunition.set_selected(_ammo)
	_restore_capacity()

## [param index] 当前点击的真实槽；若已手持弹药则尝试装入。
func _choose_slot(index: int) -> void:
	if _closing:
		return
	_slot = index
	if _ammo.is_empty():
		refresh()
	else:
		_commit(_uid, index, _ammo)

## [param ammo] 弹药，[param index] 槽，[param quote] 用正式规则计算的只读候选。
func _candidate(ammo: String, index: int, quote: Dictionary) -> void:
	if _closing or ammo.is_empty() or quote.is_empty():
		return
	if _quoted != index:
		_clear_ring()
	_quoted = index
	var allowed: bool = bool(quote.allowed) # 同时驱动水位和槽口的反馈。
	if int(quote.used_before)!=int(quote.used_after) or not allowed:
		_capacity.present(int(quote.used_before),int(quote.used_after),int(quote.limit),allowed)
	else:
		_capacity.hide()
	slots[index].mark_candidate(1 if allowed else -1)

## [param index] 离开的投放预览；只清理仍由此槽持有的读数。
func _left_candidate(index: int) -> void:
	if _quoted == index:
		_restore_capacity()

## 回到真实容量。点击选中的弹药仍保留对当前槽的预判。
func _restore_capacity() -> void:
	_clear_ring()
	if not _closing and not _ammo.is_empty():
		_candidate(_ammo, _slot, _build.preview_equip(_uid, _slot, _ammo))

## 清掉上一个候选环，避免移出后残留绿边。
func _clear_ring() -> void:
	_capacity.hide()
	if _quoted >= 0:
		slots[_quoted].mark_candidate(0)
	_quoted = -1

## [param base] 本体，[param index] 槽，[param ammo] 空值为卸弹；由运行时提交。
func _commit(base: String, index: int, ammo: String) -> void:
	if _closing or index < 0 or index >= _build.sockets(base).size():
		return
	if not _build.can_equip(base, index, ammo):
		if base == _uid:
			_candidate(ammo, index, _build.preview_equip(base, index, ammo))
		RiftUiFeedback.cue(self, "error")
		return
	equip_intent.emit(base, index, ammo)
	if _build.sockets(base)[index] != ammo:
		RiftUiFeedback.cue(self, "error")
		return
	_ammo = ""
	if base == _uid:
		_slot = index
	refresh()
	if base == _uid:
		RiftUiFeedback.pulse(slots[index])

## [param data] 正在悬停或长按的实物，[param rect] 详读锚点。
func _inspect_item(data: Dictionary, rect: Rect2) -> void:
	if _closing:
		return
	var model: Dictionary = data.get("detail", {}) # 装配状态在卡面和圆槽上表达。
	if model.is_empty():
		_stage.caption(str(data.get("body", "")))
		return
	var cost: int = int(model.capacity.total) if model.kind == "base" else int(model.cost) # 基座为整组容量。
	_stage.caption(str(model.name), model.color, cost, int(model.get("damage", -1)))
	if not bool(data.get("held_inspection", false)):
		return
	var readout: Dictionary = ReadoutData.assembly(model) # 长按只展开实际存在的效果。
	var lines: PackedStringArray = [] # 不重复下沿的名称与数值。
	for effect: Dictionary in readout.effects: # 固有效果与可见限制。
		var amount: String = str(effect.get("value", "")) # 无数值的能力只列名称。
		lines.append(str(effect.title) + (" " + amount if not amount.is_empty() else ""))
	for affix: Dictionary in model.affixes: # 仅展示实际装入的词条。
		lines.append(str(affix.name) + " · " + ReadoutData.effect(affix))
	if model.kind == "base" and not str(model.strategy).is_empty():
		lines.append(RiftAssemblyPopover.strategy(str(model.strategy)))
	if not lines.is_empty():
		inspected.emit({"title": str(model.name), "body": "\n".join(lines)}, rect)

## [param data] 工具的可读名称，[param _rect] 与卡片共用接口。
func _show_action_hint(data: Dictionary, _rect: Rect2) -> void:
	if not _closing:
		_stage.caption(str(data.title))

## 托盘和原有长签统一放弃本次查看。
func _hide_caption() -> void:
	_stage.caption("")
	inspection_ended.emit()

## [param data] 当前拖拽源；下沿不保留鼠标前一个对象的内容。
func _drag_started(data: Dictionary) -> void:
	_hide_caption()
	_clear_ring()
	drag_began.emit(data)

## [param success] 由视口报告；清理候选，后续交互仍走原来的输入门禁。
func _drag_ended(success: bool) -> void:
	_restore_capacity()
	drag_finished.emit(success)

## 以当前进度收回托盘，连续开合不闪回。
func dismiss() -> void:
	if not visible or _closing:
		return
	_closing = true
	_ammo = ""
	_clear_ring()
	_hide_caption()
	closed.emit()
	_animate(0.0, 0.16)
	_motion.tween_callback(_finish_dismiss)

## 开战或结算永久结束装配。保留原收起演出，结束后归还其独占美术。
func retire() -> void:
	if _retired: return
	_retired = true
	if not visible:
		_release_content()
	else:
		dismiss()

## 收起与永久退场共用同一个动画完成点。
func _finish_dismiss() -> void:
	hide()
	if _retired: _release_content()

## 只清理已失去交互资格的展示数据，不改构筑和真实装备。
func _release_content() -> void:
	_closing = true # 永久退场后拒绝延后的装配与查看回调。
	roster.release_contents()
	ammunition.release_contents()
	for node: RiftBattleSlot in slots: # 隐藏弹槽也需要解除纹理引用。
		node.configure({}, _scope)
		node.recess = null
		node.hide()
	_stage.release_art()

## [param target] 展开程度，[param seconds] 同步变化的用时，单位秒。
func _animate(target: float, seconds: float) -> void:
	if _motion != null and _motion.is_valid():
		_motion.kill()
	_motion = create_tween().set_ignore_time_scale(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT if target > _reveal else Tween.EASE_IN)
	_motion.tween_method(_present, _reveal, target, seconds)

## [param weight] 当前展开程度。整体轻移和缩放，子控件跟随渲染坐标。
func _present(weight: float) -> void:
	_reveal = weight
	pivot_offset = size * 0.5
	position = _home + _approach * (1.0 - weight)
	scale = Vector2.ONE * _fit * lerpf(0.958, 1.0, weight)
	modulate.a = weight
