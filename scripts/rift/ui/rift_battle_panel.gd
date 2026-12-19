## 开发验证面板；只发送操作请求，构筑及战斗状态由运行时持有。
extends RiftBattleView
class_name RiftBattlePanel

## 基座选择控件。
var _bases: OptionButton
## 槽位选择控件。
var _slots: OptionButton
## 弹药选择控件。
var _ammo: OptionButton
## 战场容量及状态文本。
var _status: Label
## 真实战斗暂存收益，只显示待结算金额。
var _pending_sun: int=0
var _status_message: String=""
## 正式开战入口。
var _start: Button
## 备战敌军详情入口。
var _enemy_info: Button
## 已完成预检的敌军说明。
var _enemy_preview_ready: bool=false
## 当前基座选择。
var _uid: String
## 构筑只读查询。
var _build: RiftBuildState

## [param build] 提供显示数据；[param battle_controls] 是否显示战斗专用操作。
## [param initial_uid]、[param initial_slot] 用于开发工作台重绘后保留装配选择。
func setup(build: RiftBuildState, battle_controls: bool = true, initial_uid: String = "", initial_slot: int = 0) -> void:
	_build = build
	process_mode = Node.PROCESS_MODE_ALWAYS
	if battle_controls:
		position = Vector2(12.0, 8.0)
	theme = preload("res://scripts/adventure/island_ui.gd").make_theme()
	theme.default_font_size = 17
	var vertical := VBoxContainer.new() # 两行紧凑开发操作区。
	add_child(vertical)
	_status = Label.new()
	vertical.add_child(_status)
	var row := HBoxContainer.new() # 基座、槽位与弹药相互独立。
	vertical.add_child(row)
	_bases = OptionButton.new()
	row.add_child(_bases)
	_slots = OptionButton.new()
	row.add_child(_slots)
	_ammo = OptionButton.new()
	row.add_child(_ammo)
	if battle_controls:
		_start = Button.new()
		_start.text = "开始战斗"
		row.add_child(_start)
		_enemy_info=Button.new()
		_enemy_info.text="敌军"
		_enemy_info.disabled=true
		row.add_child(_enemy_info)
		var exit := Button.new() # 回到来源开发场景，不直接处理结果。
		exit.text = "返回"
		row.add_child(exit)
		_start.pressed.connect(func(): start_requested.emit())
		exit.pressed.connect(func(): exit_requested.emit())
	for uid: String in build.base_ids(): # 初始独立基座清单。
		var base: Dictionary = build.snapshot(uid) # 展示实例策略而不是从物种推断。
		var strategy: String = " · %d槽 · %s" % [int(base.slots), RiftFireStrategy.label(base.fire_strategy)] if int(base.slots) > 0 else "" # 零弹槽不展示无用途策略。
		_bases.add_item("%s · %s%s%s" % [uid, base.name, strategy, _affix_suffix(uid)])
		_bases.set_item_metadata(_bases.item_count - 1, uid)
	_bases.item_selected.connect(_select_base)
	_slots.item_selected.connect(func(_index: int): _refresh_ammo())
	_ammo.item_selected.connect(_equip)
	var index: int = maxi(0, build.base_ids().find(initial_uid)) # 工作台重绘保留已选择卡。
	if _bases.item_count > 0:
		_bases.select(index)
		_select_base(index)
		if initial_slot >= 0 and initial_slot < _slots.item_count:
			_slots.select(initial_slot)
			_refresh_ammo()
	else:
		_slots.disabled = true
		_ammo.disabled = true

## [param index] 是基座下拉项，更新槽位而不直接变更构筑。
func _select_base(index: int) -> void:
	_uid = str(_bases.get_item_metadata(index))
	_slots.clear()
	for slot: int in _build.sockets(_uid).size(): # 根据基座槽数生成槽位选项。
		_slots.add_item("槽 %d" % (slot + 1))
	_slots.disabled = _slots.item_count == 0
	if _slots.item_count > 0:
		_slots.select(0)
	_refresh_ammo()
	base_selected.emit(_uid)

## 当前基座 UID；初始化时信号可能早于运行时连接。
func selected_base() -> String:
	return _uid

## 当前选择的槽位；无槽时返回 -1。
func selected_slot() -> int:
	return _slots.selected

## 刷新弹药选项并保持当前槽位的真实装备。
func _refresh_ammo() -> void:
	_ammo.clear()
	_ammo.add_item("空槽")
	_ammo.set_item_metadata(0, "")
	var equipped: Array[String] = _build.sockets(_uid) # 由唯一装配账本读取。
	_ammo.disabled = equipped.is_empty()
	if equipped.is_empty():
		return
	for uid: String in _build.projectile_ids(): # 全部可装配的独立弹药。
		_ammo.add_item("%s · %s%s" % [uid, _build.projectile_definition(uid).name, _affix_suffix(uid)])
		_ammo.set_item_metadata(_ammo.item_count - 1, uid)
	var current: String = equipped[_slots.selected] # 当前槽位的真实 UID。
	for index: int in _ammo.item_count: # 按 UID 恢复下拉选中项。
		if _ammo.get_item_metadata(index) == current:
			_ammo.select(index)
			break

## [param uid] 的开发验证附魔用量及现有词条；正式卡面和铁匠交互另行设计。
func _affix_suffix(uid: String) -> String:
	var names: PackedStringArray = [] # 只显示实例已有词条，不提供战斗附魔入口。
	# 只读遍历该卡的词条显示快照。
	for record: Dictionary in _build.affixes(uid):
		names.append(str(record.name))
	var card: Dictionary = _build.inventory.card(uid) # 直接读取已保存实例上限，不另存 UI 数值。
	var usage: String = " · 附%d/%d" % [names.size(), int(card.affix_limit)] # 包括 0/0 无法附魔的卡。
	return " · " + RiftRarity.label(int(card.score)) + usage + (" · " + " / ".join(names) if not names.is_empty() else "")

## [param index] 用户选择弹药，交给运行时执行原子事务。
func _equip(index: int) -> void:
	if _slots.selected >= 0:
		equip_requested.emit(_uid, _slots.selected, str(_ammo.get_item_metadata(index)))

## [param message] 来自运行时的操作反馈；[param fighting] 战斗已开启，仍保留装配。
func refresh(message: String, fighting: bool, finished: bool = false) -> void:
	_status_message = message
	_update_status()
	if is_instance_valid(_start):
		_start.disabled = fighting or finished
		_enemy_info.disabled = fighting or finished or not _enemy_preview_ready
	_bases.disabled = finished
	_refresh_ammo()
	if finished:
		_slots.disabled = true
		_ammo.disabled = true

## [param amount] 真实死亡收益；胜利才写房间账本。
func set_pending_sun(amount: int) -> void:
	_pending_sun=amount
	_update_status()

## 只在实际收益或状态变动时更新现有标签。
func _update_status() -> void:
	var reward: String=" | 待结算阳光 +%d" % _pending_sun if _pending_sun>0 else ""
	_status.text="时空乱流 · 开发验证 | 容量 %d/%d | %s%s" % [_build.used_capacity(),_build.effective_capacity(),_status_message,reward]

## [param detail] 已预检敌军落点、时刻与目录说明。
func set_enemy_preview(detail: String) -> void:
	if not is_instance_valid(_enemy_info):
		return
	_enemy_preview_ready=true
	_enemy_info.disabled=false
	var dialog:=AcceptDialog.new() # 只读详情，不接管战斗状态。
	dialog.title="敌军出场与词条"
	add_child(dialog)
	var scroll:=ScrollContainer.new()
	scroll.custom_minimum_size=Vector2(540.0,360.0)
	dialog.add_child(scroll)
	var label:=Label.new()
	label.text=detail
	label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size.x=500.0
	label.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	scroll.add_child(label)
	_enemy_info.pressed.connect(func(): dialog.popup_centered())
