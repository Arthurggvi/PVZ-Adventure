## 共用短效画布：叶脉亮芯、定向反弹扇形与气流碎屑，不分配逐弹粒子节点。
extends Node2D

## 由本层拥有的物理重绘合并节点；不改变原事件和寿命时钟。
const RedrawRequest = preload("res://scripts/adventure/research/transient_visual_redraw.gd")
## 仅为本画布合并请求，场景退出时随父节点释放。
var _redraw_request: RedrawRequest
const LIFE: float = 0.42
const LIMIT: int = 40
const NAME: StringName = &"UmbrellaPromotionVisual"
var _bursts: Array[Dictionary] = []
var _last: Dictionary = {}

static func emit_at(guard: Plant038UmbrellaLeaf, point: Vector2, kind: StringName) -> void:
	if DisplayServer.get_name()=="headless" or not is_instance_valid(Global.main_game):
		return
	var host: Node2D = Global.main_game.bullets
	if not is_instance_valid(host):
		return
	var canvas: Node2D = host.get_node_or_null(NodePath(NAME))
	if canvas==null:
		canvas=load("res://scripts/adventure/research/umbrella_promotion_visual.gd").new()
		canvas.name=NAME
		canvas.z_as_relative=false
		canvas.z_index=350
		host.add_child(canvas)
	canvas._push(point,kind,guard.get_instance_id())

func _ready() -> void:
	if _redraw_request == null:
		_redraw_request = RedrawRequest.new()
		_redraw_request.name = &"VisualRedrawRequest"
		add_child(_redraw_request)
	set_process(false)

func _push(point: Vector2, kind: StringName, source: int) -> void:
	var key: String = "%d:%s" % [source,kind]
	var frame: int = Engine.get_physics_frames()
	if frame-int(_last.get(key,-100))<3:
		return
	if _last.size()>128:
		_last.clear()
	_last[key]=frame
	if _bursts.size()>=LIMIT:
		_bursts.pop_front()
	_bursts.append({"point":to_local(point),"kind":kind,"age":0.0})
	set_process(true)
	if _redraw_request == null:
		queue_redraw() # 保留入树前调用的原生请求行为。
	else:
		_redraw_request.request_redraw()

func _process(delta: float) -> void:
	for i: int in range(_bursts.size()-1,-1,-1):
		_bursts[i].age+=delta
		if _bursts[i].age>=LIFE:
			_bursts.remove_at(i)
	queue_redraw()
	set_process(not _bursts.is_empty())

func _draw() -> void:
	for burst: Dictionary in _bursts:
		var t: float = clampf(float(burst.age)/LIFE,0.0,1.0)
		var alpha: float = pow(1.0-t,1.5)
		var root: Vector2 = burst.point
		if burst.kind==&"aura":
			for i: int in range(3):
				var leaf: Vector2 = root+Vector2((i-1)*19.0,-14.0-32.0*t-7.0*sin(float(i)*2.0))
				# 固定凸四边形只做平移；单色填充使用原生四点基元，不改变外轮廓。
				draw_primitive(PackedVector2Array([leaf+Vector2(-4,2),leaf+Vector2(2,-8),leaf+Vector2(5,0),leaf+Vector2(0,5)]),PackedColorArray([Color(0.63,1.0,0.53,alpha)]),PackedVector2Array())
			continue
		var tint := Color("b9f684") if burst.kind==&"reflect" else Color("f7e4a0")
		var width: float = 24.0 if burst.kind==&"reflect" else 45.0
		for i: int in range(5):
			var slope: float = (i-2)*0.28
			var start: Vector2 = root + Vector2(8.0+t*width, slope*(16.0+t*width))
			var tip: Vector2 = start+Vector2((1.0-t)*width+8.0,slope*14.0)
			var side: Vector2 = Vector2(0.0,2.2+sin(t*PI)*1.6)
			# 每片定向碎屑仍为一个单色三角形；原有弧线和命令顺序保持。
			draw_primitive(PackedVector2Array([start-side,tip,start+side]),PackedColorArray([Color(tint,alpha*0.85)]),PackedVector2Array())
		draw_arc(root+Vector2(6,0),10.0+width*t, -1.1,1.1,20,Color(tint,alpha*0.75),3.0,true)
