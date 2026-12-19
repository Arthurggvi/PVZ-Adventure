## 七阶换位器。只移动存量种植点，原生的占格、配方、血量、叠层和生命周期随它们同行。
extends RefCounted

## 触地、接缝和拓扑共享一个整数坐标。
const Deck := preload("res://scripts/adventure/clock_tower/deck.gd")
## 解析机构。
const Motion := preload("res://scripts/adventure/clock_tower/kinematics.gd")
## 战斗摄影机的投影入口。
const Board := preload("res://scripts/adventure/clock_tower/board.gd")
## 当前战斗实际拥有的棋盘。
var grid: BoardRuntime
## 不可变的原始行优先托盘顺序。
var cells: Array[PlantCell] = []
## 每个物理座中的托盘原始编号。落座才交换整个排列。
var permutation := PackedInt32Array()
## 星仪交接时可能有三层以上互相遮挡。沿镜头法线记录每块板的距离和投影包围盒。
var depth := PackedFloat32Array()
## 当前投影内部用于排定可点击顺序的外框。
var bounds: Array[Rect2] = []
## 只对真正有交叠的托盘调整原生控件兄弟顺序。
var order: Array[int] = []
## 当前完成的错切次数，首帧需同步整盘邻接。
var seated := -1
## 每一轮只能压下一次，静止多帧不重复伤害。
var struck := -1
## 上一物理步是否有桥面在移动。
var moving := false
## 每块承台上一次已经交给地块的完整姿态。只作精确比较，微小位移仍按原精度投影。
var _projected: Array[Transform3D] = []
## 初次绑定和重新接盘不复用旧地块上的四角。
var _has_projection := false
## 记录本步越过上层的实际托盘，避免拾取排序和归行各解一遍齿位。
var _raised := PackedByteArray()

## 绑定 [param battlefield] 的真实地块，所有托盘始终是同一升降架下的兄弟节点。
func bind(battlefield: BoardRuntime) -> void:
	grid = battlefield
	cells = grid.cells()
	_has_projection = false
	_projected.resize(Deck.COUNT)
	_raised.resize(Deck.COUNT)
	permutation.resize(Deck.COUNT)
	depth.resize(Deck.COUNT)
	bounds.resize(Deck.COUNT)
	order.assign(range(Deck.COUNT))
	_dock(0)

## [param motion] 来自与台面共享的物理时钟。升降中继续攻击，双轴都落座才提交新排列。
func advance(motion: Motion) -> void:
	if grid==null or not grid.configured or not grid.allows_mutation():
		return
	var change := seated!=motion.docked # 换层后一次性更新全局占格映射。
	if motion.sliding or change or moving:
		_project(motion)
		if change:
			_dock(motion.docked,motion.notch())
		moving = motion.sliding
		grid.notify_combat_geometry_changed()
		if change:
			grid.plant_relocated.emit()
	if not motion.restoring and motion.beat>=Deck.STRIKE and struck!=motion.turn:
		struck = motion.turn
		_crush(motion.inverse)

## 把 [param motion] 的直接投影一次性提交给原生种植层。平移桥优先点上层，星仪换手期间按投影深度决定拾取顺序。
func _project(motion: Motion) -> void:
	var stack: Array[PlantCell] = [] # 平移桥的上层承台统一接管点击。
	var spatial := motion.meridian and motion.sliding # 星仪的交错台阶需要解析每一段的遮挡。
	var eye := Deck.camera().basis.z # 沿光轴的增量为正表示更靠近玩家。
	for i: int in range(cells.size()): # 先写四角与脚点。
		var cell := cells[i] # 稳定节点。
		var data := cell.board_definition # 本局独占的几何副本。
		var frame := motion.frames[i] # 当前世界姿态。
		# 两轴交接时有部分托盘不动，只有姿态或地块坐标被改写才重新投影。
		if not _has_projection or _projected[i] != frame or cell.position != data.position or cell.size != data.size:
			_projected[i] = frame
			Board.project_cell(data,frame)
			cell.position = data.position
			cell.size = data.size
			cell.update_ground_anchors()
		_raised[i] = int(frame.origin.y > .177 and motion.on_upper(i))
		if is_instance_valid(cell.tombstone):
			cell.tombstone.position = cell.get_ground_anchor_local_position()
		if motion.sliding:
			data.right_closed = true
			if spatial:
				depth[i] = eye.dot(frame.origin)
				bounds[i] = Rect2(data.position,data.size)
			elif _raised[i] != 0 and cell.z_index < 350:
				stack.append(cell)
	_has_projection = true
	if spatial:
		_overlap()
	for cell: PlantCell in stack: # 控件的可点击顺序与画面遮挡一致。
		cell.get_parent().move_child(cell,-1)
	for i: int in range(cells.size()): # 脚点全部写完才允许重新计算攻击行。
		var cell := cells[i] # 旧占用继续接收所在托盘的攻击行。
		var data := cell.board_definition # 以脚点而非碰撞盒顶缘归行。
		cell.update_combat_lane(grid.lane_at_foot_y(data.position.y+data.ground_anchor_y))
		cell.z_index = cell.combat_lane*50+10+350*_raised[i]

## 给 [param i] 与 [param j] 两个机位按镜头深度排序。同面以稳定的托盘号打破平局。
func _farther(i: int, j: int) -> bool:
	return depth[i]<depth[j] if depth[i]!=depth[j] else i<j

## 从后排到前排逐层纠正重叠处的拾取顺序。只动原生 GUI 要求排在后面的控件，保留占格、攻击行和图集下标。
func _overlap() -> void:
	order.sort_custom(_farther)
	for j: int in range(1,order.size()): # 前面的每一块板都与已经排好的远侧板比较。
		var id := order[j] # 本次需接收点击的托盘。
		var cell := cells[id] # 与原生按键共用的格子节点。
		var target := cell.get_index() # 当前同级显示顺序。
		var rect := bounds[id] # 已投影的四边形包围盒。
		for k: int in range(j): # 分离的四边形没有顺序要求。
			var behind := order[k] # 光轴上比该格更远的另一块板。
			if rect.intersects(bounds[behind]):
				target = maxi(target,cells[behind].get_index())
		if target>cell.get_index():
			cell.get_parent().move_child(cell,target)

## 将 [param turns] 次置换叠加 [param notch] 齿的月轮偏移，转成物理行列上的逆查表。八邻接绕过两侧接缝，跨格新种植只允许实体右邻。
func _dock(turns: int, notch: int = 0) -> void:
	seated = turns
	for i: int in range(Deck.COUNT): # A 在模七下的行列式为一，所有位置均有唯一原像。
		permutation[Deck.index(Deck.shift(Deck.at(i,turns),notch))] = i
	for i: int in range(Deck.COUNT): # 原始地址不动，显式拓扑随排列更新。
		var point := Deck.at(i) # 物理格点。
		var data := cells[permutation[i]].board_definition # 此刻实际位于该处的地块定义。
		data.explicit_neighbors = true
		data.neighbor_ids.clear()
		for offset: Vector2i in BoardRuntime.ADJACENT: # 屏幕上下边和左右边分别相接。
			var nearby := Vector2i(Deck.residue(point.x+offset.x),Deck.residue(point.y+offset.y)) # 环面上的邻格。
			data.neighbor_ids.append(cells[permutation[Deck.index(nearby)]].cell_id)
		data.right_closed = point.x==3
		data.right_neighbor_id = &"" if data.right_closed else cells[permutation[i+1]].cell_id

## [param inverse] 指定先前已点红的对角。去重后使用原生碾压，允许护盾、抗性和亡语正常结算。
func _crush(inverse: bool) -> void:
	var victims: Array[Plant000Base] = [] # 一株多格植物即使占中两枚压座也只接触一次。
	for side: int in [-1,1]: # 两束止逆齿。
		var target := cells[permutation[Deck.index(Deck.anvil(side,inverse))]] # 压在实际进入该位置的托盘上。
		for plant: Plant000Base in target.living_plants(true): # 包含承托和附着层。
			if not victims.has(plant):
				victims.append(plant)
	for plant: Plant000Base in victims: # 前一株的亡语可能移除其它被压植物。
		if is_instance_valid(plant) and not plant.is_death and not plant.is_queued_for_deletion():
			plant.be_flattened()
