## 靶位和练习开关的暂停面板。只有确认才改动场上靶位，单改阳光或冷却不清零成绩。
extends Panel

## 请求关闭当前面板，不触发退出战斗。
signal closed
## 家园按键和配色。
const UI = preload("res://scripts/home/range/range_ui.gd")
## 靶位由原生棋盘给定。
const Targets = preload("res://scripts/home/range/range_targets.gd")
## 当前独立战场，用于读取卡栏和蘑菇状态。
var _game: MainGameManager
## 实际靶位的持有者。
var _targets: Targets
## 按行存储的互斥选项。
var _groups: Array = []
## 按行记录的草稿索引。
var _values: Array[int] = []
## 按需放置一个墓碑，供吞墓者等植物练习。
var _grave: Button

## [param game] 为本场战斗，[param targets] 为靶位管理器。
func setup(game: MainGameManager, targets: Targets) -> void:
	_game = game
	_targets = targets
	size = Vector2(610, 548)
	UI.center(self)
	add_theme_stylebox_override("panel", UI.PanelTheme.surface(UI.PINE, UI.LINE, 18))
	UI.Mark.place(self, Vector2(45, 40), 20)
	UI.caption(self, Rect2(80, 16, 205, 46), "靶场设置", 24)
	_grave = UI.button(self, Rect2(435, 17, 149, 43), "放墓碑", _place_grave, false, 18)
	_group("目标", ["木靶", "移动靶", "铁桶", "气球"])
	_group("敌方阶级", ["1", "2", "3", "4", "5"])
	_group("靶道", ["全", "1", "2", "3", "4", "5", "6"])
	_group("距离", ["近", "中", "远"])
	_group("每道", ["单靶", "三连靶"])
	_group("阳光", ["正常", "无限"])
	_group("用卡", ["正常冷却", "免冷却"])
	_group("蘑菇", ["清醒", "入睡"])
	UI.button(self, Rect2(26, 483, 167, 47), "取消", closed.emit, false, 19)
	UI.button(self, Rect2(205, 483, 379, 47), "确定", _apply, true, 19)

## [param title] 为一行短标签，[param options] 依序对应从零开始的取值。
func _group(title: String, options: Array) -> void:
	var row := _groups.size() # 操作区自上而下排列。
	var y := 75 + row * 50 # 固定高度便于触摸。
	var width := 450.0 / options.size() # 按按钮数平均分配宽度。
	var keys: Array[Button] = [] # 分组存储便于只刷新选中项。
	UI.caption(self, Rect2(27, y, 110, 42), title, 18, UI.PanelTheme.MINT)
	for index: int in range(options.size()): # 同一行只能选中一个选项。
		keys.append(UI.button(self, Rect2(141 + index * width, y, width - 7, 42), options[index],
				_select.bind(row, index), false, 18))
	_groups.append(keys)

## 重新打开时始终以场上已经生效的状态为准。
func refresh() -> void:
	var bar := _game.card_manager.card_slot_battle # 阳光和冷却按当前卡栏状态回填。
	_values.assign([_targets.kind, _targets.tier - 1, _targets.lane, _targets.distance, int(_targets.cluster),
		int(bar.cheat_infinite_sun_enabled), int(bar.cheat_no_cooldown_enabled), int(_game.game_para.is_day)])
	_grave.text = "放墓碑"
	for row: int in range(_groups.size()): # 每行显示唯一选中项。
		_select(row, _values[row])

## [param row] 为设置行，[param index] 为新值。木靶固定耐久，不显示可用的敌方强化。
func _select(row: int, index: int) -> void:
	_values[row] = index
	for i: int in range(_groups[row].size()): # 悬停时也保持选择描边。
		UI.select(_groups[row][i], i == index)
	for key: Button in _groups[1]: # 只有实际敌人支持原生阶级。
		key.disabled = _values[0] == 0

## 只在非水面空格放置墓碑，不挤占现有植物；点击即返回实战。
func _place_grave() -> void:
	if _game.plant_cell_manager.tomb_stone_manager.create_pvz2_tombstone(1) > 0:
		closed.emit()
	else:
		_grave.text = "没有空位"

## 原生设置在解除暂停前同步到所有卡片；切换睡眠时保留咖啡豆和光环的唤醒效果。
func _apply() -> void:
	var bar := _game.card_manager.card_slot_battle # 本局唯一出战栏。
	bar.set_cheat_infinite_sun(_values[5] == 1)
	bar.set_cheat_no_cooldown(_values[6] == 1)
	if _game.game_para.is_day != (_values[7] == 1):
		_game.game_para.is_day = _values[7] == 1
		for cell: PlantCell in _game.board.cells(): # 只在切换时检查场上存活的蘑菇。
			for plant: Plant000Base in cell.living_plants(true): # 不打断其他植物的攻击或生产。
				if is_instance_valid(plant.sleep_component):
					plant.sleep_component.judge_is_sleeping()
	if _targets.kind != _values[0] or _targets.tier != _values[1] + 1 or _targets.lane != _values[2] \
			or _targets.distance != _values[3] or _targets.cluster != (_values[4] == 1):
		_targets.kind = _values[0]
		_targets.tier = _values[1] + 1
		_targets.lane = _values[2]
		_targets.distance = _values[3]
		_targets.cluster = _values[4] == 1
		_targets.arrange()
	closed.emit()
