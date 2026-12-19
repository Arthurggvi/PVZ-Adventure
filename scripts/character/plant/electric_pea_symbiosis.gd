## 电磁共生仅维护本株的动态光环与局部可视连线。
extends Node2D
class_name ElectricPeaSymbiosis

## 本株共生独立于其他光环的稳定来源。
const AURA_SOURCE: StringName = &"electric_pea_symbiosis"
## 通过共用的雷电植物名册判断共生对象。
const Family = preload("res://scripts/adventure/research/electric_plant_family.gd")
## 共生和电球共用本物种的电青、紫白色表，不改变闪电芦苇的本体。
const PromotionArt = preload("res://scripts/adventure/plant_art/adventure_electric_peashooter_promotion_art.gd")
## 同一株的所有电磁细流与亮包共用一个有序的绘制批次。
const StrokeBatch = preload("res://scripts/fx/electric_pea_stroke_batch.gd")

## 光环接受者；节点随此株一起离场。
var plant: Plant000Base
## 本株出手的实际口部标记，连线跟随平台和身体。
var launch: Marker2D
## 每株邻居贡献的伤害比例。
var bonus_per_plant: float = 0.0
## 上次提交给本株的共生比例，避免逐帧重算无变化的伤害倍率。
var _bonus: float = 0.0
## 当前邻居的绘制端点，相对于本画布。
var _links := PackedVector2Array()
## 端点在物理步移动，等待画面更新统一提交最新位置。
var _redraw_pending: bool = false
## 冻结的出战外观等级，仅影响光环连线，不参与增伤计算。
var _appearance_rank: int = 0
## 共生细流的有效表现秒数，暂停时不推进。
var _visual_age: float = 0.0
## 静止时按每秒二十次重绘，端点移动会额外请求重绘。
var _visual_remainder: float = 0.0


## 一份可复用的纯数值折线。端点和七赫兹折线相位固定时，只有游动光点会移动。
class Strands:
	## 当前画布中的成对起止点。
	var links := PackedVector2Array()
	## 原有离散折线相位。
	var phase: int = -1
	## 固定的出手配色。
	var colors: Dictionary
	## 本批次的顶点、颜色和三角形。
	var strokes := StrokeBatch.new()
	## 两次展开之间只改变电流相位时，颜色和三角形顺序可以不变。
	var _same_layout: bool = false
	## 本批次使用的色表下标。
	var _rank: int = -1
	## 每条有效连线末尾的光点顶点，负值为退化端点。
	var _discs := PackedInt32Array()

	## [param ends]、[param tick] 和色表 [param rank] 都未变化时只需更新光点。
	func matches(ends: PackedVector2Array, tick: int, rank: int) -> bool:
		return phase == tick and _rank == rank and links == ends

	## [param ends] 冻结本地端点，[param tick] 决定折线，[param rank] 选择本株色表。
	func capture(ends: PackedVector2Array, tick: int, rank: int) -> void:
		_same_layout = links == ends and rank == _rank and not _discs.is_empty()
		links = ends
		phase = tick
		if rank != _rank or colors.is_empty():
			_rank = rank
			colors = PromotionArt.effect_colors(rank)

	## 保持每株邻居原来的笔画层次。光点预留在相同的位置，提交前填入实际显示时间的坐标。
	func build() -> void:
		if not _same_layout:
			strokes.clear()
			_discs.clear()
		for index: int in range(0, links.size(), 2): # 每对端点都对应一个固定的光点槽。
			var start: Vector2 = links[index] # 当前枪口。
			var finish: Vector2 = links[index + 1] # 对侧锚点。
			if start.distance_squared_to(finish) < 1.0:
				if not _same_layout:
					_discs.append(-1)
				continue
			var strand := ElectricPeaArcVisual.make_path(start, finish, index * 43 + phase, 1.8, 16.0, 16) # 原随机相位。
			if _same_layout:
				# 折线分段只取决于端点距离、间距和段数上限，改变噪声种子不会增删顶点。
				strokes.move_strand_before_disc(_discs[index >> 1], strand, 0.65)
				continue
			strokes.add_strand(strand, colors, 0.24, 0.65)
			_discs.append(strokes.add_disc(finish, 1.15, Color(colors.core, 0.50)))

	## 按 [param age] 实时提交给 [param host]。全部画布接口留在主线程。
	func draw(host: CanvasItem, age: float) -> void:
		for slot: int in _discs.size(): # 保持退化端点之后的序号。
			if _discs[slot] < 0:
				continue
			var index: int = slot * 2 # 未压缩的原始端点序号。
			var progress: float = fposmod(age * 0.65 + float(index) * 0.17, 1.0) # 光点连续相位。
			var center: Vector2 = links[index + 1].lerp(links[index], progress) # 从邻居流向枪口。
			strokes.move_disc(_discs[slot], center, 1.15)
		strokes.submit(host)


## 主线程当前展示的折线。
var _current := Strands.new()


## 为 [param owner_plant] 安装从 [param mouth] 显示的共生；未选择 [param bonus] 时返回空。
static func install(owner_plant: Plant000Base, mouth: Marker2D, bonus: float) -> ElectricPeaSymbiosis:
	if bonus <= 0.0:
		return null
	var aura := ElectricPeaSymbiosis.new() # 只有选共生的实际出战株持有此画布。
	aura.plant = owner_plant
	aura.launch = mouth
	aura.bonus_per_plant = bonus
	aura._appearance_rank = owner_plant.plant_spawn_profile.promotion_tier() if owner_plant.plant_spawn_profile != null else 0
	aura.z_index = 300
	owner_plant.add_child(aura)
	aura.set_process(false)
	owner_plant.signal_character_death.connect(aura.clear)
	return aura


## 在有效的 [param board] 内同步本株实际邻居与光环；无效时撤销贡献。
func refresh(board: BoardRuntime) -> void:
	var endpoints := PackedVector2Array() # 重新读取动态世界位置，比较后才重绘。
	if board != null and is_instance_valid(plant.plant_cell) and plant.plant_cell.board == board \
			and not plant.plant_cell.is_queued_for_deletion() and plant.plant_cell.is_visible_in_tree() \
			and plant.plant_cell.living_plants().has(plant):
		var origin: PlantCell = plant.plant_cell # 真实占用地块可随植物迁移变更。
		var seen: Dictionary[int, bool] = {} # 同株从多个地块层返回时只贡献一次。
		for cell: PlantCell in board.neighbors(origin, 1): # 权威3×3邻接含同格承托和伴生。
			if not is_instance_valid(cell) or cell.is_queued_for_deletion() or not cell.is_visible_in_tree() \
					or cell.board_definition.surface_id != origin.board_definition.surface_id:
				continue
			for neighbor: Plant000Base in cell.living_plants(): # 排除自身、退场对象与非雷电物种。
				if neighbor == plant or neighbor.plant_cell != cell or not Family.is_member(neighbor) \
						or not Global.main_game.is_ancestor_of(neighbor) or not neighbor.is_visible_in_tree() \
						or neighbor.is_activity_blocked() \
						or seen.has(neighbor.get_instance_id()):
					continue
				seen[neighbor.get_instance_id()] = true
				var anchor: Vector2 = neighbor.body.global_position if is_instance_valid(neighbor.body) else neighbor.global_position # 从邻居的实体处显示连接。
				endpoints.append(to_local(launch.global_position))
				endpoints.append(to_local(anchor))
	_set_links(endpoints)


## 撤销本株光环并清空所有共生表现。
func clear() -> void:
	_set_links(PackedVector2Array())


## 将 [param endpoints] 的每对端点计为一株不同邻居，只有贡献变化才写入本株伤害入口。
func _set_links(endpoints: PackedVector2Array) -> void:
	var bonus: float = endpoints.size() * 0.5 * bonus_per_plant # 每对端点贡献一次。
	if bonus != _bonus:
		_bonus = bonus
		if is_instance_valid(plant):
			plant.set_battle_aura_damage_source(AURA_SOURCE, bonus)
	if _links != endpoints:
		_links = endpoints
		set_process(not _links.is_empty())
		_redraw_pending = not _links.is_empty()
		if _links.is_empty():
			# 死亡、暂停或禁用也可能撤销光环，此时本节点可能已经停止处理。
			queue_redraw()


## [param delta] 只推进连接中的低亮度电流，空光环不占用逐帧处理。
func _process(delta: float) -> void:
	_visual_age += delta
	_visual_remainder += delta
	if _visual_remainder >= 0.05:
		_visual_remainder = fmod(_visual_remainder, 0.05)
		_redraw_pending = true
	if _redraw_pending:
		_redraw_pending = false
		queue_redraw()


## 离树时对称移除共生来源。
func _exit_tree() -> void:
	clear()


## 共生使用低亮度细流，与伤害矩阵的连续亮芯区分；端点始终跟随真实植物。
func _draw() -> void:
	if _links.is_empty():
		return
	var phase: int = floori(_visual_age * 7.0) # 恢复可见或同帧端点变化时必须以当前时刻为准。
	if not _current.matches(_links, phase, _appearance_rank):
		_current.capture(_links, phase, _appearance_rank)
		_current.build()
	_current.draw(self, _visual_age)
