## 溪流的移动种植点。整列连同真实底座、角色和拾取区域漂移，水域和敌人的攻防行固定在战场上。
extends RefCounted

## 只在溪面已进入画面且离下游尚有余量时允许新种植。
const CLEAR_WATER := Vector2(-51.,788.)
## 由本关独占的地块阻止来源，绝不清除角色或地形施加的阻止。
const EDGE := &"stream_edge"
## 每秒移动的战场像素数，约十七秒一列。
const SPEED := 5.45
## 真实战场索引。
var board: BoardRuntime
## 独占的一局规则网格。
var layout: BoardGridDefinition
## 初始拓扑，节点身份始终不变。
var rows: Array[Array]
## 横向相对原点的位移，限制在一列内。
var offset := 0.
## 这一局顺流累计的像素行程。即使格子换列或被手套搬动，单片睡莲的里程也不会跳变。
var distance := .0
## 首个物理列在原网格上的下标。
var first := 0
## 逐列的上一帧种植许可。
var enabled := PackedInt32Array()

## 使用 [param grid] 建立第一组实体邻接和保护带，内部仅修改本局私有的地块定义。
func install(grid: BoardRuntime) -> void:
	board = grid
	layout = grid.definition as BoardGridDefinition
	rows = grid.logical_rows()
	enabled.resize(layout.dimensions.y)
	enabled.fill(-1)
	_project()
	_connect_banks()

## 收到 [param delta] 秒战斗时间，仅首轮真实开战后推进。跨接缝时先结清已在画外的整列。
func advance(delta: float) -> void:
	if not board.allows_mutation():
		return
	distance += delta*SPEED
	offset += delta*SPEED
	var moved := false # 只在越界时改变邻接。
	while offset>=layout.pitch.x:
		offset -= layout.pitch.x
		first = posmod(first-1,layout.dimensions.y)
		for row: Array in rows: # 同一列共用横向进度，支持跨行技能同步读取。
			_release(row[first])
		moved = true
	_project()
	if moved:
		_connect_banks()
		board.plant_relocated.emit()
	board.notify_combat_geometry_changed()

## 当前 [param cell] 右侧已经完全离开取景框。按原有清场协议移除占用，避免生成遗言、复活记录和永久空洞。
func _release(cell: PlantCell) -> void:
	for plant: Plant000Base in cell.living_plants(true): # 跨两格植物由其唯一死亡信号归还完整占用。
		plant.is_can_death_language = false
	cell.clear_data_plant_cell()
	if is_instance_valid(cell.crater):
		cell.crater.queue_free()
		cell.crater = null
		cell.delete_crater_update_plant_cell_data()
	if is_instance_valid(cell.ladder):
		cell.ladder.ladder_death()
	if is_instance_valid(cell.tombstone):
		cell.tombstone.tombstone_death()

## 更新节点实际位置。按钮、地面投影、植物和检测器都沿用同一个变换。
func _project() -> void:
	for column: int in layout.dimensions.y: # 按当前屏幕顺序投影。
		var index := (first+column)%layout.dimensions.y # 本列物理托盘。
		var left := layout.grid_origin.x+layout.pitch.x*column+offset # 地块左缘。
		var center := left+layout.cell_size.x*.5 # 真实点击中心。
		var open := int(center>=CLEAR_WATER.x and center<CLEAR_WATER.y) # 只在进出安全带时重新计算种植许可。
		for row: Array in rows: # 同列一起移动，外观浮动交给原生睡莲自身。
			var cell: PlantCell = row[index] # 稳定的格子身份。
			cell.position.x = left
			cell.board_definition.position.x = left
			if enabled[index]!=open:
				cell.set_planting_block(EDGE,open==0)
		enabled[index] = open

## 滚动后重新建立开口网格，最右边不能跨越屏幕与最左边构成多格占用或光环。
func _connect_banks() -> void:
	var columns := layout.dimensions.y # 含左右缓冲区的整行长度。
	for r: int in rows.size(): # 原生行号保持稳定。
		for c: int in columns: # 从现在的上游到下游。
			var index := (c+first)%columns # 当前物理地块。
			var data: BoardCellDefinition = rows[r][index].board_definition # 运行时独占定义。
			data.explicit_neighbors = true
			data.neighbor_ids.clear()
			data.right_closed = c==columns-1
			data.right_neighbor_id = &"" if data.right_closed else rows[r][(index+1)%columns].cell_id
			for direction: Vector2i in BoardRuntime.ADJACENT: # 八方向邻接不穿越河道端点。
				var lane := r+direction.x # 当前相邻行。
				var neighbor := c+direction.y # 当前相邻物理列。
				if lane>=0 and lane<rows.size() and neighbor>=0 and neighbor<columns:
					data.neighbor_ids.append(rows[lane][(neighbor+first)%columns].cell_id)
