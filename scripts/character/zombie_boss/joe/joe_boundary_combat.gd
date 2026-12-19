## 绝对边界的正式墙源与区域减伤；只维护本次来源，不接管弹道或伤害结算。
extends RefCounted

## 主线熔炉数值表；非主线保持原生技能。
const MainlineBalance = preload("res://scripts/character/zombie_boss/shared/furnace_mainline_balance.gd")

## 本次战场，停止后不再访问已退出的格子和角色。
var _game: MainGameManager
var _host:WeakRef
## 与真实边界特效共用的世界锚点，不另建屏幕坐标。
var _context: RefCounted
## 此次适配器独有身份，多名乔不会互相撤墙或擦除减伤。
var _source_id: int = 0
## 是否处于1.5至16.5秒的真实十五秒保护窗口。
var _active: bool = false
## 各攻防行最后三列的世界X区间；悬空姿态不改变角色所属列。
var _regions: Dictionary[int, Vector2] = {}
## 当前持有本来源的角色弱引用；只在进出区域时修改原生来源表。
var _protected: Dictionary[int, WeakRef] = {}
## 验收只读数值，实际防弹与减伤仍由Board和HpComponent完成。
var metrics: Dictionary = {"projectiles_absorbed": 0, "wall_registered": false, "entries": 0, "peak_protected": 0, "active": false}

## [param game]为本场权威管理器；[param context]与本体和特效保持同一对象。
func configure(game: MainGameManager, context: RefCounted, boss:ZB000Base=null) -> void:
	_host=weakref(boss) if is_instance_valid(boss) else null
	_game = game
	_context = context
	_source_id = get_instance_id()
	if game.board != null and not game.board.projectile_source_hit.is_connected(_on_projectile_hit):
		game.board.projectile_source_hit.connect(_on_projectile_hit)

## 只在boundary_raise调用；真实墙源注册失败时明确返回false，不伪装为已经防弹。
func begin() -> bool:
	stop()
	metrics = {"projectiles_absorbed": 0, "wall_registered": false, "entries": 0, "peak_protected": 0, "active": false}
	metrics.source_id = _source_id # 保留真实ObjectID，便于定位原生高位身份被错误拒绝的问题。
	if not is_instance_valid(_game) or _game.board == null or _context == null:
		return false
	var board: BoardRuntime = _game.board # 所有行、列与碰撞源共用正式棋盘。
	var first_column: int = maxi(0, board.extent.y - 3) # 最后三个逻辑列，不按屏幕等分猜测。
	for cell: PlantCell in board.cells(): # 稀疏棋盘仅汇总实际存在的末三列格子。
		if not is_instance_valid(cell) or cell.row_col.y < first_column:
			continue
		var rect: Rect2 = cell.get_global_rect() # pivot、父变换后的真实世界格子边缘。
		var lane: int = cell.combat_lane # 移动平台采用当前攻防行。
		var span: Vector2 = _regions.get(lane, Vector2(INF, -INF)) # 每行独立，不把缺行补成假地块。
		_regions[lane] = Vector2(minf(span.x, rect.position.x), maxf(span.y, rect.end.x))
	if _regions.is_empty():
		return false
	var data: Dictionary = _context.get("data") # 视觉墙面使用同一个真实第三列左边界。
	var bounds: Rect2 = data.get("bounds", Rect2()) # 延展到屏幕外，普通抛射不会从可视域边缘穿过去。
	var front: float = float(data.get("barrier_x", INF)) # 精确前沿，不扩大减伤区域。
	if not is_finite(front) or not bounds.has_area():
		return false
	var outline: PackedVector2Array = data.get("barrier_outline", PackedVector2Array()) # 可见壁面与真实扫掠共用同一透视轮廓。
	if outline.size() < 3: return false
	data.boundary_hits = []
	if not board.set_projectile_obstacle_source(_source_id, outline):
		return false
	_active = true
	metrics.wall_registered = true
	metrics.active = true
	update()
	return true

## [param identity]和[param point]由原普通弹体退场通知；波纹只从真正命中点产生。
func _on_projectile_hit(identity: int, point: Vector2) -> void:
	if not _active or identity != _source_id or _context == null: return
	var data: Dictionary = _context.get("data") # 同一表现时钟，不给命中另起计时器。
	var hits: Array = data.get("boundary_hits", []) # 仅保留着色器四槽需要的最近事件。
	hits.append(Vector4(point.x, point.y, float(data.get("action_time", 0.0)), 1.0))
	if hits.size() > 4: hits.pop_front()
	data.boundary_hits = hits
	metrics.projectiles_absorbed = int(metrics.projectiles_absorbed) + 1

## 物理帧更新真实区域成员；无需每帧重复提交相同伤害来源，也不触碰防具专属减伤。
func update() -> void:
	if not _active:
		return
	if not is_instance_valid(_game) or not is_instance_valid(_game.zombie_manager):
		stop()
		return
	var current: Dictionary[int, bool] = {} # 本帧仍在区域内的真实实例身份。
	for zombie: Zombie000Base in _game.zombie_manager.all_zombies_1d: # 用户指定所有僵尸，阵营转换不制造第二份角色。
		_consider(zombie, current)
	for boss: ZB000Base in _game.zombie_manager.get_living_bosses(): # Boss独立登记，不能遗漏施法者或另一名Boss。
		_consider(boss, current)
	for identity: int in _protected.keys(): # 离区、死亡与离场仅移除本盾来源。
		if not current.has(identity):
			_remove(identity)
	metrics.peak_protected = maxi(int(metrics.peak_protected), _protected.size())

## [param target]为原生角色；[param current]只记录实际处于末三列范围的成员。
func _consider(target: Character000Base, current: Dictionary[int, bool]) -> void:
	if not is_instance_valid(target) or not target.is_inside_tree() or target.is_death or target.is_queued_for_deletion() \
			or target.is_show or target.character_init_type != Character000Base.E_CharacterInitType.IsNorm:
		return
	var lane: int = -1 # 逻辑攻防行不会随着天空姿势跳到上一条道路。
	if target is Zombie000Base:
		lane = (target as Zombie000Base).lane
	elif target is ZB000Base:
		lane = (target as ZB000Base).lane
	if not _regions.has(lane) or not is_instance_valid(target.hp_component):
		return
	var span: Vector2 = _regions[lane] # 最后三列真实世界边界，右侧出生区不会无条件受保护。
	var x: float = target.global_position.x # 原生角色根横坐标即所属列位置。
	if x < span.x or x > span.y:
		return
	var identity: int = target.get_instance_id() # Boss与普通数组重合时也只应用一次。
	current[identity] = true
	if not _protected.has(identity):
		_protected[identity] = weakref(target)
		var host:ZB000Base=_host.get_ref() as ZB000Base if _host!=null else null
		var multiplier:float=(MainlineBalance.SHIELD_PHASE_TWO_MULTIPLIER if MainlineBalance.active(_game) else .2) if is_instance_valid(host) and bool(host.get("phase_two_authority")) else .5
		target.hp_component.damage_reduction.set_final_multiplier_source(_source_id,multiplier)
		metrics.multiplier=multiplier
		metrics.entries = int(metrics.entries) + 1

## 撤销 [param identity] 的本盾来源；保留普通减伤、侵蚀、其他盾及原生防具规则。
func _remove(identity: int) -> void:
	var target: Character000Base = _protected[identity].get_ref() as Character000Base # 已离场目标可直接丢弃弱引用。
	if is_instance_valid(target) and is_instance_valid(target.hp_component):
		target.hp_component.damage_reduction.set_final_multiplier_source(_source_id, 1.0)
	_protected.erase(identity)

## 16.5秒到期即停防弹和减伤；后续碎片与持续举手仍由原表现完整播完。
func stop() -> void:
	if is_instance_valid(_game) and _game.board != null:
		_game.board.clear_projectile_obstacle_source(_source_id)
	for identity: int in _protected.keys(): # 只撤本实例自己的来源。
		_remove(identity)
	_regions.clear()
	_active = false
	metrics.active = false
