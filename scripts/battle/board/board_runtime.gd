## 战场空间唯一索引；植物占用仍由 PlantCell 持有，不复制为第二份状态。
extends RefCounted
class_name BoardRuntime

## [param identity]所属临时屏障真正吸收了普通弹体，[param point]为原生连续扫掠交点。
signal projectile_source_hit(identity: int, point: Vector2)

## 可撤销的来源几何独立于固定地形；没有技能屏障时不创建实例。
const ProjectileSources = preload("res://scripts/battle/board/board_projectile_sources.gd")
## 当前战场独占的临时轮廓，最后一个来源撤销后释放。
var _projectile_sources: ProjectileSources

## 布局稳定身份及兼容修订号。
var board_id: StringName = &"legacy"
## 不兼容拓扑修订号。
var revision: int = 1
## 全部装配完成后才为 true。
var configured: bool = false
## 逻辑地址范围，不表示每一个地址都存在格子。
var extent := Vector2i.ZERO
## 运行时独占的布局快照，旧场景适配时为空。
var definition: BoardDefinition
## 固定环境实体的世界轮廓，不随种植平台位移。
var _linear_obstacle_polygons: Array[PackedVector2Array] = []
## 按轮廓顺序存储的外包矩形，用于排除弹道未经过的实体。
var _linear_obstacle_bounds: Array[Rect2] = []
## 与固定世界轮廓共用索引。
var _linear_obstacle_masks: PackedInt32Array = PackedInt32Array()
## 同一物理帧内的障碍变化也必须使传播查询缓存失效。
var attack_obstacle_revision: int = 0
## 唯一地块身份索引。
var _by_id: Dictionary[StringName, PlantCell] = {}
## 稀疏逻辑地址索引。
var _by_address: Dictionary[Vector2i, PlantCell] = {}
## 分行枚举视图，只保存有效地块，不使用 null 填补缺格。
var _rows: Array[Array] = []
## 只有按逻辑行列递增注册的布局，按地址访问才保持与全盘遍历相同的先后次序。
var _row_major := true
## 一步内的八个候选地址偏移。中心格总是先返回，缺格和异平台在查询时排除。
const ADJACENT: Array[Vector2i] = [
	Vector2i(-1, -1), Vector2i(-1, 0), Vector2i(-1, 1),
	Vector2i(0, -1), Vector2i(0, 1),
	Vector2i(1, -1), Vector2i(1, 0), Vector2i(1, 1),
]
## 稳定顺序的地块列表。
var _cells: Array[PlantCell] = []
const FlatLaneIndex = preload("res://scripts/battle/board/board_flat_lane_index.gd")
var _flat_lane_index: FlatLaneIndex
## 火炬几何仍归棋盘所有；空场不分配额外索引。
const TorchwoodGeometry = preload("res://scripts/battle/board/board_torchwood_geometry.gd")
var torchwood_geometry: TorchwoodGeometry
## 可移动平台的节点实例。
var surfaces: Dictionary[StringName, BoardSurface] = {}
## 独占地形目录，供运行时切换及存档身份校验。
var terrains: Dictionary[StringName, BoardTerrainDefinition] = {}
## 固定攻击行定义；旧关由场景适配得到。
var lanes: Array[BoardLaneDefinition] = []
## 同步恢复事务的唯一所有者；阻止回调重入触发第二次空间变更。
var _restore_owner: RefCounted
## 种植地形变更通知；不承担卡槽费用结算。
signal terrain_changed(cell: PlantCell)
## 已有植株换位完成；邻接效果刷新，不触发新种植或死亡的收益。
signal plant_relocated
## 植物实际活动封锁状态改变；持续型邻接效果据此刷新，不产生种植收益。
signal plant_activity_changed(plant: Plant000Base)
## [param plant] 的实体与占格尚未释放，供环境在死亡前捕获姿态。
signal plant_dying(plant: Plant000Base)
## 实际行归属或横向范围变化，供存续型世界效果重建覆盖。
signal combat_geometry_changed

## 战斗行是否由平台脚点投影决定。旧式棋盘合法地没有布局资源。
func uses_projected_combat_lanes() -> bool:
	return definition != null and definition.project_surface_combat_lanes

## 旧式布局与显式布局使用同一运行时索引，但保留不同的原始几何约定。
func is_legacy_layout() -> bool:
	return definition == null

## 入场加速是棋盘能力，而不是战斗消费者自行解包的资源字段。
func accelerates_entry() -> bool:
	return definition != null and definition.accelerate_entry_from_last_column

## 固定轮廓在装配及阶段提交时重建；临时技能屏障不受影响。
func configure_linear_projectile_obstacles(battle_transform: Transform2D) -> void:
	attack_obstacle_revision += 1
	_linear_obstacle_polygons.clear()
	_linear_obstacle_bounds.clear()
	_linear_obstacle_masks.clear()
	if is_legacy_layout():
		return
	for outline: PackedVector2Array in definition.linear_projectile_obstacles: # 已预检的战场局部轮廓。
		var world := PackedVector2Array() # 世界轮廓只在装配时转换一次。
		var bounds := Rect2(battle_transform * outline[0], Vector2.ZERO) # 从首点建立外包矩形。
		for point: Vector2 in outline: # 当前局部顶点。
			var vertex: Vector2 = battle_transform * point # 当前世界顶点。
			world.append(vertex)
			bounds = bounds.expand(vertex)
		_linear_obstacle_polygons.append(world)
		_linear_obstacle_bounds.append(bounds)
		var index: int = _linear_obstacle_masks.size()
		_linear_obstacle_masks.append(AttackInteraction.PROJECTILE if definition.linear_obstacle_blocking.is_empty() else definition.linear_obstacle_blocking[index])

## [param identity] 是来源实例ID，[param outline] 是闭合世界轮廓；不改写固定障碍。
func set_projectile_obstacle_source(identity: int, outline: PackedVector2Array, blocking: int = AttackInteraction.PROJECTILE) -> bool:
	if _projectile_sources == null: _projectile_sources = ProjectileSources.new()
	if not _projectile_sources.set_source(identity, outline, blocking):
		if not _projectile_sources.has_sources(): _projectile_sources = null
		return false
	attack_obstacle_revision += 1
	return true

## [param identity] 的到期/死亡/离场仅移除自身来源，保留其他屏障和地形。
func clear_projectile_obstacle_source(identity: int) -> void:
	if _projectile_sources == null: return
	_projectile_sources.clear_source(identity)
	attack_obstacle_revision += 1
	if not _projectile_sources.has_sources(): _projectile_sources = null

## 临时屏障存在性供棋盘查询早退使用；固定和临时轮廓均按攻击语义裁切。
func has_projectile_obstacle_sources() -> bool:
	return _projectile_sources != null and _projectile_sources.has_sources()

## [param start] 到 [param finish] 的临时屏障首个世界交点，未命中返回Vector2.INF。
func first_projectile_obstacle_source(start: Vector2, finish: Vector2, attack_mask: int = AttackInteraction.ALL) -> Vector2:
	return _projectile_sources.first_contact(start, finish, attack_mask) if _projectile_sources != null else Vector2.INF

## [param point]为已确认的最终环境接触；仅通知表现，不产生角色伤害或第二次退场。
func notify_projectile_obstacle_contact(point: Vector2, attack_mask: int = AttackInteraction.ALL) -> void:
	if _projectile_sources == null: return
	var identity: int = _projectile_sources.source_at(point, attack_mask) # 原实际几何确认所属屏障。
	if identity != 0: projectile_source_hit.emit(identity, point)

## 存在固定障碍或临时屏障时才需要将普通线性弹道转换到世界坐标。
func has_linear_projectile_obstacles() -> bool:
	return not _linear_obstacle_polygons.is_empty() or has_projectile_obstacle_sources()

## 返回沿 [param start] 到 [param finish] 的第一个世界交点，无阻挡时返回 [constant Vector2.INF]。
## [param attack_mask] 是实际攻击的物理交互属性，不依赖弹种。
## 从实体内部出发时返回起点，防止出生在轮廓内的派生弹穿出。
func first_attack_obstacle(start: Vector2, finish: Vector2, attack_mask: int = AttackInteraction.ALL) -> Vector2:
	if not has_linear_projectile_obstacles():
		return Vector2.INF
	var nearest: Vector2 = first_projectile_obstacle_source(start, finish, attack_mask)
	var trace := Rect2(start, finish - start).abs() # 双向弹道使用同一外包矩形。
	var distance: float = start.distance_squared_to(nearest) if nearest.is_finite() else INF # 已有临时交点也是比较基准。
	for index: int in _linear_obstacle_polygons.size(): # 先剔除不经过弹道的轮廓。
		if not AttackInteraction.blocks(_linear_obstacle_masks[index], attack_mask):
			continue
		if not _linear_obstacle_bounds[index].intersects(trace, true):
			continue
		var outline: PackedVector2Array = _linear_obstacle_polygons[index] # 当前实体的世界轮廓。
		if Geometry2D.is_point_in_polygon(start, outline):
			return start
		for edge: int in outline.size(): # 首尾相连，双向都可撞击。
			var contact: Variant = Geometry2D.segment_intersects_segment(
				start, finish, outline[edge], outline[(edge + 1) % outline.size()]) # 当前边的交点。
			if contact is Vector2:
				var offset: float = start.distance_squared_to(contact) # 与各轮廓的交点比较。
				if offset < distance:
					nearest = contact
					distance = offset
	return nearest

## 初始化行容器，[param lane_definitions] 的数组顺序就是战斗行号。
func configure_lanes(lane_definitions: Array[BoardLaneDefinition]) -> void:
	lanes = lane_definitions
	extent.x = lanes.size()
	for lane: int in range(lanes.size()): # 空行也保留其攻击行身份。
		_rows.append([])

## 装配期注册 [param cell]；[param data] 的身份和地址不随平台移动变化。
func register_cell(cell: PlantCell, data: BoardCellDefinition) -> void:
	invalidate_flat_lane_geometry()
	assert(not configured and not _by_id.has(data.cell_id) and not _by_address.has(data.address))
	cell.board = self
	cell.board_definition = data
	cell.row_col = data.address
	cell.board_terrain = terrains[data.terrain_id]
	cell.plant_cell_type = cell.board_terrain.presentation_kind as PlantCell.PlantCellType
	_by_id[data.cell_id] = cell
	_by_address[data.address] = cell
	_rows[data.address.x].append(cell)
	# 删除末行或收缩阶段布局只会删格，剩余格子的注册顺序不变。
	if _row_major and not _cells.is_empty():
		_row_major = _cells.back().row_col < data.address
	_cells.append(cell)
	extent.y = maxi(extent.y, data.address.y + 1)

## 返回有效地块的枚举副本；消费者不能增删权威索引。
func cells() -> Array[PlantCell]:
	return _cells.duplicate()

## 为无坡面、无脚点投影的棋盘查找距世界点 [param point] 最近的行，无可见格时返回 [param fallback]。
## 旧式和显式布局共用格心快照，平台移动、可见性变化和切换布局仍由棋盘使其失效。
func nearest_flat_lane(point: Vector2, fallback: int) -> int:
	if _flat_lane_index == null:
		_flat_lane_index = FlatLaneIndex.new()
	return _flat_lane_index.nearest(_cells,point,fallback)

func invalidate_flat_lane_geometry() -> void:
	if _flat_lane_index != null:
		_flat_lane_index.invalidate()

## 在空间变更完整提交后发出；不为每帧普通纵向移动重建覆盖。
func notify_combat_geometry_changed() -> void:
	invalidate_flat_lane_geometry()
	combat_geometry_changed.emit()

## 植株入树时按需获得本棋盘唯一的火焰几何索引。
func ensure_torchwood_geometry() -> TorchwoodGeometry:
	if torchwood_geometry == null:
		torchwood_geometry = TorchwoodGeometry.new()
		plant_relocated.connect(torchwood_geometry.invalidate)
		combat_geometry_changed.connect(torchwood_geometry.invalidate)
	return torchwood_geometry

## 平台纵向位移不一定跨行；仅火焰宽相失效，不触发其他覆盖系统的重建。
func invalidate_torchwood_geometry() -> void:
	if torchwood_geometry != null:
		torchwood_geometry.invalidate()

## 返回按稳定逻辑地址分组的副本，只供布局、存档及全量枚举，不用于攻击行查询。
func logical_rows() -> Array[Array]:
	var result: Array[Array] = [] # 独立枚举容器，不复制节点。
	for row: Array in _rows: # 行内部同样禁止外部排序污染索引。
		result.append(row.duplicate())
	return result

## 按实际攻防行 [param lane] 枚举种植点；无效行返回空数组。
func row_cells(lane: int) -> Array[PlantCell]:
	var result: Array[PlantCell] = [] # 类型明确的空行/结果。
	if lane < 0 or lane >= _rows.size():
		return result
	if uses_projected_combat_lanes():
		for cell: PlantCell in _cells: # 当前攻防行可能不同于存档中的初始种植行。
			if is_instance_valid(cell) and not cell.is_queued_for_deletion() and cell.combat_lane == lane:
				result.append(cell)
		result.sort_custom(func(left: PlantCell, right: PlantCell): return left.row_col.y < right.row_col.y)
	else:
		result.assign(_rows[lane])
	return result

## 将战场局部脚点 [param foot_y] 投影到固定进攻线；无行返回 -1，等距时取上行。
func lane_at_foot_y(foot_y: float) -> int:
	var nearest: int = -1 # 当前最近的进攻线。
	var distance: float = INF # 当前最短的纵向像素差。
	for index: int in lanes.size(): # 与正式出怪标记共享同一条基线。
		var offset: float = absf(lanes[index].spawn_position.y - foot_y) # 只按高度匹配进攻方向。
		if offset < distance:
			nearest = index
			distance = offset
	return nearest

## 稳定 ID 查询；不存在的 [param id] 返回 null，不回退数组下标。
func cell_by_id(id: StringName) -> PlantCell:
	var cell: Variant = _by_id.get(id) # 节点生命周期独立于 RefCounted 索引。
	return cell if is_instance_valid(cell) and not cell.is_queued_for_deletion() else null

## 稀疏地址查询；缺格返回 null。
func cell_at(address: Vector2i) -> PlantCell:
	var cell: Variant = _by_address.get(address) # 缺格或已离场节点均不可被重新种植。
	return cell if is_instance_valid(cell) and not cell.is_queued_for_deletion() else null

## 延迟攻击和查询必须确认格子仍属于当前空间索引，不接受脱离棋盘的旧引用。
func contains_cell(cell: PlantCell) -> bool:
	return is_instance_valid(cell) and not cell.is_queued_for_deletion() \
		and cell.board == self and cell.board_definition != null and cell_by_id(cell.cell_id) == cell

## 返回 [param origin] 周围 [param radius] 步的拓扑邻格，默认包含自身。
func neighbors(origin: PlantCell, radius: int = 1) -> Array[PlantCell]:
	# 群落、共生等每株都要查九宫格。规则棋盘只走现有稀疏地址索引，不缓存占用和活动状态。
	if radius != 1 or not _row_major or not contains_cell(origin) or origin.board_definition.explicit_neighbors:
		return BoardQueries.neighbors(self, origin, radius)
	var center := origin.row_col # 移动平台按拓扑地址查询，不随投影攻击行变化。
	var surface := origin.board_definition.surface_id # 同一逻辑地址周围仍可能有其他平台。
	var result: Array[PlantCell] = [origin] # 每次独立返回，允许调用方修改结果。
	for offset: Vector2i in ADJACENT: # 保留与注册遍历完全相同的顺序。
		var target := cell_at(center + offset) # 缺格、已释放及等待释放的地块返回空。
		if target != null and target.board_definition.surface_id == surface:
			result.append(target)
	return result

## 多格占用的向右邻格；不能跨平台。
func right_of(origin: PlantCell) -> PlantCell:
	if not contains_cell(origin):
		return null
	var data: BoardCellDefinition = origin.board_definition # 显式拓扑优先。
	if data.right_closed:
		return null
	var result: PlantCell = cell_by_id(data.right_neighbor_id) if data.right_neighbor_id != &"" \
		else cell_at(origin.row_col + Vector2i(0, 1))
	return result if result != null and result.board_definition.surface_id == data.surface_id else null

## 返回当前世界坐标 [param point] 下实际交互地块；重叠时与 GUI 的场景树顺序一致。
func pick_cell(point: Vector2) -> PlantCell:
	return BoardQueries.pick_cell_from(point, _cells)


## 在可选 [param lane] 内寻找离 [param point] 最近的种植点，-1 表示所有行。
func nearest_cell(point: Vector2, lane: int = -1) -> PlantCell:
	return BoardQueries.nearest(self, point, lane)

## 按 [param lane] 和当前世界脚点 [param point] 精确找格；空洞或盘外返回 null。
## 允许格子底边脚点，保留自定义命中多边形；不把击杀位置吸附到最近远格。
func cell_at_ground_point(point: Vector2, lane: int) -> PlantCell:
	return BoardQueries.cell_at_ground_point(self, point, lane)

## 从地形目录切换 [param cell_id]；[param keep_occupants] 必须显式允许保留不兼容植物。
## 默认有植物/障碍则拒绝，失败不改动现有状态，不自动铲除或退款。
func set_cell_terrain(cell_id: StringName, terrain_id: StringName, keep_occupants: bool = false) -> bool:
	var cell: PlantCell = cell_by_id(cell_id) # 目标地块。
	if not allows_mutation() or cell == null or not terrains.has(terrain_id):
		return false
	if not keep_occupants and (cell.get_curr_plant_num() > 0 or cell.curr_special_state_plant.values().any(func(active): return active)):
		return false
	if not cell.apply_board_terrain(terrains[terrain_id]):
		return false
	terrain_changed.emit(cell)
	return true

## 将 [param surface_id] 移至主战场局部 [param target]；秒数为零时立即定位。
func move_surface_to(surface_id: StringName, target: Vector2, seconds: float = 0.0) -> bool:
	if not allows_mutation() or not surfaces.has(surface_id) or not target.is_finite() or not is_finite(seconds) or seconds < 0.0:
		return false
	surfaces[surface_id].move_to(target, seconds)
	return true

## 保存身份、地形与平台运动阶段；植物仍由现有事务保存。
func capture_state() -> Dictionary:
	return BoardStateSnapshot.capture(self)

## 先验证全部 [param state] 再恢复；失败不得部分改写战场。
func restore_state(state: Dictionary) -> bool:
	return BoardStateSnapshot.restore(self, state)


## 同攻击行内的拓扑邻格，排除自身；[param reach] 为逻辑格数，不是像素距离。
func horizontal_neighbors(origin: PlantCell, reach: int = 1) -> Array[PlantCell]:
	var result: Array[PlantCell] = [] # 规则和显式拓扑复用同一个邻接定义。
	for cell: PlantCell in neighbors(origin, reach): # 跨攻击行候选不属于前后邻格。
		if cell != origin and cell.row_col.x == origin.row_col.x:
			result.append(cell)
	return result

## [param point] 附近真实地块的宽度；空行返回 0，消费者自行决定无目标行为。
func cell_width_at(point: Vector2, lane: int) -> float:
	var cell: PlantCell = nearest_cell(point, lane) # 不以本行首格代表所有位置。
	return cell.size.x if cell != null else 0.0

## 当前 [param origin] 附近列间距/行间距，供像素范围技能使用，不改变逻辑邻接。
func local_pitch(origin: PlantCell) -> Vector2:
	return BoardQueries.local_pitch(self, origin)


## 完成索引构建；枚举行按逻辑列排序，不依赖资源声明顺序。
func finish_configuration() -> void:
	assert(not configured)
	for row: Array in _rows: # 排序的是私有索引，外部只取得副本。
		row.sort_custom(func(left: PlantCell, right: PlantCell): return left.row_col.y < right.row_col.y)
	configured = true


## 仅恢复事务自身可在提交期变更占用；普通操作不携带 [param transaction]。
func allows_mutation(transaction: RefCounted = null) -> bool:
	return _restore_owner == null or _restore_owner == transaction

## 同步提交开始前取得唯一令牌；已有事务时拒绝重入。
func begin_restore(transaction: RefCounted) -> bool:
	if transaction == null or _restore_owner != null:
		return false
	_restore_owner = transaction
	return true

## 由相同 [param transaction] 释放令牌，不能结束其他事务。
func end_restore(transaction: RefCounted) -> void:
	assert(_restore_owner == transaction)
	_restore_owner = null

## 移去最后一行的全部格子和占用，保留其余地址及原实例。
func retire_last_lane() -> bool:
	if lanes.size() <= 1:
		return false
	var transaction := RefCounted.new() # 清理植物期间禁止死亡回调重入种植。
	if not begin_restore(transaction):
		return false
	for cell: PlantCell in _rows.back().duplicate(): # 收缩永久拓扑，按逻辑末行清理占用。
		if is_instance_valid(cell.tombstone):
			cell.tombstone.tombstone_death()
		if is_instance_valid(cell.ladder):
			cell.ladder.ladder_death()
		_remove_for_layout(cell)
	_rows.pop_back()
	lanes.pop_back()
	extent.x = lanes.size()
	end_restore(transaction)
	notify_combat_geometry_changed()
	return true

## 将 [param cell] 及其实体从当前布局移去，沿用原植物清场的死亡语义。
func _remove_for_layout(cell: PlantCell) -> void:
	invalidate_flat_lane_geometry()
	for plant: Plant000Base in cell.living_plants(): # 占用多格的同一实例仍只死亡一次。
		plant.is_can_death_language = false
	cell.clear_data_plant_cell()
	_by_id.erase(cell.cell_id)
	_by_address.erase(cell.row_col)
	_rows[cell.row_col.x].erase(cell)
	_cells.erase(cell)
	cell.hide()
	cell.queue_free()

## 安装已预检的 [param layout] 和 [param layers]；[param transaction] 独占本次索引变更。
## 移除的格子按原死亡协议清理，保留格子及所有植株继续使用原实例。
func commit_phase_layout(layout: BoardDefinition, layers: Dictionary, transaction: RefCounted) -> void:
	invalidate_flat_lane_geometry()
	var accepted: bool = begin_restore(transaction) # 发行构建也必须执行互斥获取，不能藏在 assert 中。
	assert(accepted)
	if not accepted:
		return
	var game: MainGameManager = surfaces.values()[0].game # 本棋盘所属战斗。
	for cell: PlantCell in cells(): # 先清理退出布局的完整占用，再更新索引。
		if layers.has(cell.cell_id):
			continue
		_remove_for_layout(cell)
	definition = layout
	configure_linear_projectile_obstacles(game.get_global_transform())
	board_id = layout.board_id
	revision = layout.revision
	lanes = layout.lane_definitions()
	extent = Vector2i(lanes.size(), 0)
	terrains.clear()
	for terrain: BoardTerrainDefinition in layout.terrains: # 丢弃旧水路能力目录。
		terrains[terrain.terrain_id] = terrain
	for data: BoardCellDefinition in layout.cell_definitions(): # 原 Control 的锚点更新其所有植物容器。
		var cell: PlantCell = cell_by_id(data.cell_id) # 预检保证存在且身份不变。
		cell.board_definition = data
		cell.position = data.position
		cell.size = data.size
		cell.update_ground_anchors()
		cell.install_prepared_terrain(layers[data.cell_id])
		extent.y = maxi(extent.y, data.address.y + 1)
	for data: BoardSurfaceDefinition in layout.surfaces: # 水体区域不留在已成为陆地的战场。
		var surface: BoardSurface = surfaces[data.surface_id] # 保留所有种植节点的父平台。
		for child: Node in surface.get_children(): # 移除原平台的连续水域接触节点。
			if child is WaterBodyArea:
				surface.remove_child(child)
				child.queue_free()
		surface.configure(data, game)
		for region: Rect2 in data.water_regions: # 当前噩梦配置为空，协议仍按资源执行。
			surface.add_child(WaterBodyArea.from_region(region))
	for index: int in range(lanes.size()): # 同步正式出怪标记和水陆资格。
		var row: ZombieRow = game.zombie_manager.all_zombie_rows[index] # 保留原攻击行节点。
		row.zombie_row_type = lanes[index].spawn_type
		row.zombie_create_position.global_position = game.to_global(lanes[index].spawn_position)
	# 选行器缓存地形资格；布局交接后必须刷新，避免陆地阶段仍沿用水路权重。
	game.zombie_manager.zombie_wave_manager.zombie_wave_create_manager.zombie_choose_row_system.init_zombie_choose_row_system(game.zombie_manager.all_zombie_rows)
	game.game_para.board_definition = definition
	game.plant_cell_manager.rebuild_plant_counts()
	end_restore(transaction)
	notify_combat_geometry_changed()
	plant_relocated.emit()
	EventBus.push_event("update_card_purple_sun_cost")
