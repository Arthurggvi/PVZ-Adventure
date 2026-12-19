## 奇境大陆节点连线、状态与钥匙情报投影。只读唯一拓扑及档案，不接管地图输入。
extends Control

## 轻量进度身份图，与实际入场及掉落共同读取。
const Graph = preload("res://scripts/adventure/wonderland_topology.gd")
## 最近一次屏幕投影与节点状态，未发生变化时不重绘。
var _nodes: Dictionary = {}
## 当前浏览节点；仅显示其钥匙来源边。
var _selected := ""
## 仅镜头平移时沿用原绘制指令；缩放或布局变化才重建局部路线。
var _basis := Transform2D.IDENTITY
## 影响路线状态的权威档案快照；仅变化时复制，不在拖动中反复解析节点状态。
var _state: AdventureState
var _regions: Dictionary = {}
var _escape := false
var _cheat := false
var _initialized := false

## [param records] 和 [param buttons] 属于当前地图；[param state] 可为空（独立预览）。
## [param selected] 为地图局部地标ID。仅计算10个节点，不加载战场资源。
func refresh(records: Dictionary, buttons: Dictionary, state: AdventureState, selected: String, anchors: Dictionary, projection: Transform2D) -> void:
	# 路线几何只保存线性投影；相机平移由画布节点变换提交，不重新生成圆弧、虚线与箭头。
	var basis := Transform2D(projection.x,projection.y,Vector2.ZERO)
	if position != projection.origin:
		position = projection.origin
	var regions: Dictionary = state.regions if state != null else {}
	var escape: bool = bool(state.tutorial_steps.get("edgar_escape",false)) if state != null else false
	var cheat: bool = state.all_stages_unlocked_by_cheat if state != null else false
	var current: String = Graph.PREFIX + selected if Graph.has_node(Graph.PREFIX + selected) else ""
	if _initialized and basis == _basis and state == _state and regions == _regions and escape == _escape and cheat == _cheat:
		if current != _selected:
			_selected = current
			queue_redraw()
		return
	_initialized = true
	_basis = basis
	_state = state
	_regions = regions.duplicate(true)
	_escape = escape
	_cheat = cheat
	var nodes: Dictionary = {} # 当前局部几何与实际通关状态。
	for slug: String in buttons: # 保留地图已有锚点及按钮布局。
		var number: int = int(records[slug].get("stage_number", 0)) # 未开放地区为0。
		var id: String = str(AdventureStageRegistry.stage_id(number)) # 正式身份。
		if not Graph.has_node(id):
			continue
		var button: Control = buttons[slug] # 现有节点UI。
		var opened: bool = AdventureStageCatalog.is_unlocked(number, state) # 实际普通入口。
		var cleared: bool = AdventureStageCatalog.is_cleared(state, StringName(id), StagePhaseDefinition.Kind.NORMAL) # 普通路线和节点外圈的进度。
		var conquered: bool = AdventureStageCatalog.is_cleared(state, StringName(id), StagePhaseDefinition.Kind.NIGHTMARE) # 噩梦通关对应红色外圈。
		nodes[id] = {"point": basis*anchors[slug], "radius": minf(button.size.x, button.size.y) * button.scale.x * 0.46,
			"opened": opened, "cleared": cleared, "conquered": conquered}
		var tint: Color = Color.WHITE if opened else Color(0.48, 0.49, 0.5, 0.82) # 保留锁定名称供查前置。
		if button.modulate != tint:
			button.modulate = tint
	if nodes != _nodes or current != _selected:
		_nodes = nodes
		_selected = current
		queue_redraw()

## 用 [param node] 的通关与开放状态决定节点外圈颜色。
func _color(node: Dictionary) -> Color:
	if not node.opened:
		return Color("9b9b94")
	if node.conquered:
		return Color("e87769")
	if node.cleared:
		return Color("a0d89a")
	return Color("f4d378")

## 普通路径常驻；选中某个节点时以蓝色虚线突出实际钥匙来源。
func _draw() -> void:
	for id: String in _nodes: # 同一前置关系只画一次。
		var node: Dictionary = _nodes[id] # 目标节点投影。
		for parent: String in Graph.parents(id): # 唯一拓扑中的普通前置。
			if not _nodes.has(parent):
				continue
			var source: Dictionary = _nodes[parent] # 来源投影。
			var color: Color = Color("d4b16e") if source.cleared else Color(0.53, 0.50, 0.43, 0.55)
			_draw_edge(source, node, color, false)
	if _nodes.has(_selected):
		for entry: Dictionary in Graph.key_sources(_selected): # 仅强调当前目标的钥匙产地。
			if _nodes.has(entry.id):
				_draw_edge(_nodes[entry.id], _nodes[_selected], Color("82cee3"), true)
	for id: String in _nodes:
		var node: Dictionary = _nodes[id] # 节点外圈覆盖路径端点。
		draw_arc(node.point, float(node.radius) + 6.0, 0.0, TAU, 48, _color(node), 3.0, true)

## [param source] 到 [param target] 的连线裁切在节点外圈；[param dashed] 用于钥匙来源。
func _draw_edge(source: Dictionary, target: Dictionary, color: Color, dashed: bool) -> void:
	var delta: Vector2 = target.point - source.point # 节点中心间的向量。
	if delta.length() <= float(source.radius) + float(target.radius) + 20.0:
		return # 相邻按钮过近时不绘制穿过图标的线。
	var axis: Vector2 = delta.normalized() # 线段方向。
	var start: Vector2 = source.point + axis * (float(source.radius) + 8.0)
	var finish: Vector2 = target.point - axis * (float(target.radius) + 8.0)
	if dashed:
		draw_dashed_line(start, finish, color, 3.0, 12.0, true, true)
	else:
		draw_line(start, finish, color, 3.0, true)
	var side: Vector2 = axis.orthogonal() # 末端箭头的两翼。
	draw_polyline(PackedVector2Array([finish - axis * 12.0 + side * 6.0, finish, finish - axis * 12.0 - side * 6.0]), color, 3.0, true)

## 返回已通关关卡 [param number] 的噩梦进度、钥匙库存及产地，供完整情报使用。
## [param state] 为当前档案，缺失时视为没有通关记录与钥匙。
static func details(number: int, state: AdventureState) -> Dictionary:
	var id: String = str(AdventureStageRegistry.stage_id(number)) # 本节点正式身份。
	var conquered: bool = AdventureStageCatalog.is_cleared(state, StringName(id), StagePhaseDefinition.Kind.NIGHTMARE) # 噩梦通关记录优先显示。
	var key_count: int = int(state.items.get(Graph.key_id(id), 0)) if state != null else 0 # 可消费库存。
	var access: String = "已通关" if conquered else ("缺少钥匙" if key_count == 0 else "可续战") # 本关普通阶段已通关，续战取决于钥匙。
	var lines := PackedStringArray(["噩梦：%s · 钥匙 %d 把" % [access, key_count]]) # 普通进度和产出由标题及通关掉落展示。
	var sources: Array[Dictionary] = [] # 每条可点击的地图来源。
	for source: Dictionary in Graph.key_sources(id): # 查找实际掉落本关钥匙的阶段。
		var source_number: int = AdventureStageRegistry.number_for_id(source.id) # 只显示本版本中的来源关卡。
		if source_number > 0:
			sources.append({"id": source.id, "title": "%s · %s" % [AdventureStageRegistry.display_name(source_number), Graph.phase_name(source.phase)]})
	return {"lines": lines, "sources": sources}
