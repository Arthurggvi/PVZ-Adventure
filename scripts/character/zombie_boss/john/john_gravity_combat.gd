## 撕裂重力使用原瞬移空帧搬移根节点；高空姿态和下落仍由原始网格动作驱动。
extends RefCounted

## 同一动作冻结的正式战局门禁。
const Context = preload("res://scripts/character/zombie_boss/john/john_combat_context.gd")
## 首次瞬移隐藏开始，单位真实动作秒。
const Resolver=preload("res://scripts/character/zombie_boss/john/john_gravity_resolver.gd")
const FieldBurn=preload("res://scripts/character/zombie_boss/john/john_field_burn.gd")
const TELEPORT_AT: float = 8.8
## 原收势瞬移隐藏开始，单位真实动作秒。
const RETURN_AT: float = 13.35
## 当前动作的世界身份。
var _context: Context
## 锁定的真实中心格，平台位移后仍使用该格当前位置。
var _cell: PlantCell
var echo_cells:Array[PlantCell]=[]
## 已进入落点，避免重复瞬移或对同一动作重复结算。
var _teleported: bool = false
## 已执行原落地冲击。
var _impacted: bool = false
## 本次动作仍需在结束或取消时归位。
var _armed: bool = false
## 已在收势空帧回位。
var _returned: bool = false

## [param context] 已通过正式战局检查；选点延后到真实瞬移时刻。
func begin(context: Context) -> void:
	_context = context
	_cell = null;echo_cells.clear()
	_teleported = false
	_impacted = false
	_returned = false
	_armed = true

## [param time] 为动作真实秒数；在身体采样前只处理两次隐藏阶段的根定位。
func sample(time: float) -> void:
	if not _armed or not _context.is_active():
		return
	if not _teleported and time >= TELEPORT_AT:
		_teleported = true
		_choose_cell()
	if is_instance_valid(_cell) and time < RETURN_AT:
		_context.boss.global_position = _cell.get_spawn_global_position()
		_context.boss.lane = _cell.combat_lane
		_context.boss.set_boss_depth(_cell.combat_lane)
	if not _returned and time >= RETURN_AT:
		_returned = true
		_return_home()

## 主线本体优先砸击密集区，两道残影仍独立选点。场上无植物时优先前三列。
func _choose_cell() -> void:
	var used: Dictionary = {} # 已分配给本体或残影的中心格。
	var plants: Dictionary = {} # 防止多格植物被重复选为不同落点。
	_cell = Resolver.choose(_context, used, plants, true)
	Resolver.reserve(_cell,used,plants)
	if bool(_context.boss.get("phase_two_overloaded")):
		for i:int in range(2):
			var cell:PlantCell=Resolver.choose(_context,used,plants)
			if is_instance_valid(cell):
				echo_cells.append(cell);Resolver.reserve(cell,used,plants)
		print("JOHN_PHASE2_GRAVITY_TARGETS main=",_cell.row_col if _cell!=null else Vector2i(-1,-1)," echoes=",echo_cells.map(func(c:PlantCell):return c.row_col))
	if is_instance_valid(_cell):
		_context.boss.boss_target_lane = -1
		_context.boss.signal_status_update.emit()

## 原 stomp_impact 的 9.7 秒落脚事件；中心即死，其余 3×3 各 按当前遭遇配置造成碾压，5×5 眩晕一秒。
func impact() -> void:
	var context: Context = _context # 反伤可同步取消技能，本栈不再读取被清空的成员引用。
	if _impacted or context == null or not context.is_active() or not is_instance_valid(_cell):
		return
	_impacted = true
	var targets:Array[PlantCell]=[_cell]
	targets.append_array(echo_cells)
	for cell:PlantCell in targets:
		if not context.is_active():return
		Resolver.impact(context,cell)
		if bool(context.boss.get("phase_two_overloaded")):
			FieldBurn.apply(context,1.0)
			print("JOHN_PHASE2_GRAVITY_IMPACT cell=",cell.row_col," burn=1")
	
func _return_home() -> void:
	if _context == null or not is_instance_valid(_context.boss) or not is_instance_valid(_context.game):
		return
	var boss: ZB000Base = _context.boss # 允许死亡淡出前回位，但不触碰已退出的节点。
	var manager: ZombieManager = _context.game.zombie_manager # 原管理器提供当前攻击行和行末位置。
	if not boss.is_inside_tree() or not is_instance_valid(manager) or not is_instance_valid(manager.zombie_boss_root):
		return
	if boss.is_queued_for_deletion() or _context.game.is_queued_for_deletion():
		return
	if _context.game != Global.main_game:
		return
	var destination_lane: int = 2 if bool(boss.get("phase_two_overloaded")) else boss.lane # 一阶段原行收势；二阶段固定第三行归位的设计保持不变。
	if destination_lane < 0 or destination_lane >= manager.all_zombie_rows.size():
		return
	var local_destination: Vector2 = boss.get_default_boss_spawn_position(manager, destination_lane) # 无可用落点时不写入无效坐标。
	if not local_destination.is_finite():
		return
	var destination: Vector2 = manager.zombie_boss_root.to_global(local_destination) # 新所在行的真实脚点高度。
	if is_finite(boss.boss_home_x):
		destination.x = boss.boss_home_x
	boss.global_position = destination
	boss.lane = destination_lane
	boss.boss_home_x = boss.global_position.x
	boss.boss_target_lane = -1
	boss.set_boss_depth(boss.lane)
	boss.signal_status_update.emit()

## 完整动作、取消和离场都可重复调用；只清本招定位记录，不改抽招时钟。
func stop() -> void:
	if _armed:
		_armed = false
		_return_home()
	_cell = null;echo_cells.clear()
	_context = null
