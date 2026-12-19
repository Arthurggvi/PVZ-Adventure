## 全场共用短效画布；不创建单弹粒子节点。分支主色与低阶副色均来自实际技能。
extends Node2D

## 由本层拥有的物理重绘合并节点；不改变原事件和寿命时钟。
const RedrawRequest = preload("res://scripts/adventure/research/transient_visual_redraw.gd")
## 仅为本画布合并请求，场景退出时随父节点释放。
var _redraw_request: RedrawRequest

const NODE_NAME: StringName = &"TorchwoodPassVisual"
const LIFE: float = 0.42
const MAX_BURSTS: int = 48
const MIN_INTERVAL: int = 2
const FLAME_SHADER = preload("res://shaders/adventure/torchwood_flame_palette.gdshader")
## 每种主色复用唯一材质；树桩与火豆保留原动画。
static var _flame_materials: Dictionary[Color, ShaderMaterial] = {}

static func palette(tint: Color) -> ShaderMaterial:
	if not _flame_materials.has(tint):
		var material := ShaderMaterial.new()
		material.shader = FLAME_SHADER
		material.set_shader_parameter("flame_tint", tint)
		# Shared immutable palette: optional stage surface channels must use a local variant.
		material.set_meta(&"shared_static_surface", true)
		_flame_materials[tint] = material
	return _flame_materials[tint]

class Burst:
	var point: Vector2
	var heading: Vector2
	var tint: Color
	var accent: Color
	var energy: float
	var elapsed: float = 0.0
	var seed: float
	var morph: bool

var _bursts: Array[Burst] = []
var _last_frame: Dictionary[int, int] = {}
var _prune_tick: int = 0

## 同株同帧仅合并视觉，不影响真实伤害和弹数。
static func emit(game: MainGameManager, world_point: Vector2, heading: Vector2,
		source_id: int, tint: Color, accent: Color, morph: bool, factor: float) -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(game) or not is_instance_valid(game.bullets):
		return
	var canvas: Node2D = game.bullets.get_node_or_null(NodePath(NODE_NAME)) as Node2D
	if canvas == null:
		var script: Script = load("res://scripts/adventure/research/torchwood_pass_visual.gd")
		canvas = script.new()
		canvas.name = NODE_NAME
		canvas.z_as_relative = false
		canvas.z_index = 360
		game.bullets.add_child(canvas)
	canvas._emit(world_point, heading, source_id, tint, accent, morph, factor)

func _ready() -> void:
	if _redraw_request == null:
		_redraw_request = RedrawRequest.new()
		_redraw_request.name = &"VisualRedrawRequest"
		add_child(_redraw_request)
	set_process(false)

func _emit(world_point: Vector2, heading: Vector2, source_id: int, tint: Color, accent: Color, morph: bool, factor: float) -> void:
	var frame: int = Engine.get_physics_frames()
	if frame - int(_last_frame.get(source_id, -100)) < MIN_INTERVAL:
		return
	_last_frame[source_id] = frame
	_prune_tick += 1
	if _prune_tick >= 128:
		_prune_tick = 0
		for id: int in _last_frame.keys():
			if frame - _last_frame[id] > 120:
				_last_frame.erase(id)
	if _bursts.size() >= MAX_BURSTS:
		_bursts.pop_front()
	var burst := Burst.new()
	burst.point = to_local(world_point)
	burst.heading = heading.normalized() if heading.length_squared() > 0.001 else Vector2.RIGHT
	burst.tint = tint
	burst.accent = accent
	burst.energy = clampf((factor - 1.0) / 1.6, 0.0, 1.0)
	burst.morph = morph
	burst.seed = float(posmod(frame + source_id, 97)) * 0.618
	_bursts.append(burst)
	set_process(true)
	if _redraw_request == null:
		queue_redraw() # 保留入树前调用的原生请求行为。
	else:
		_redraw_request.request_redraw()

func _process(delta: float) -> void:
	for i: int in range(_bursts.size() - 1, -1, -1):
		_bursts[i].elapsed += delta
		if _bursts[i].elapsed >= LIFE:
			_bursts.remove_at(i)
	queue_redraw()
	set_process(not _bursts.is_empty())

## 压缩亮核沿实际弹道喷出双色火舌，强化越高则火焰冲量越大。
## 使用共享画布，不增加单弹计时器或粒子发射器。
func _draw() -> void:
	for burst: Burst in _bursts:
		var t: float = clampf(burst.elapsed / LIFE, 0.0, 1.0)
		var fade: float = pow(1.0 - t, 1.55)
		var launch: float = 1.0 - pow(1.0 - t, 3.0)
		var width: float = (5.0 + burst.energy * 6.0) * (0.65 + 0.55 * sin(t * PI))
		var h: Vector2 = burst.heading
		var n := Vector2(-h.y, h.x)
		var root: Vector2 = burst.point
		var tip: Vector2 = root + h * (8.0 + (32.0 + 15.0 * burst.energy) * launch)
		var bend: float = sin(burst.seed + t * 6.5) * width * 0.7
		# 主火舌以实际通过点为根；亮核向弹道推进，尾焰变细消散。
		var outer := PackedVector2Array([root - h * 9.0, root + n * width * 0.6,
			root.lerp(tip, 0.38) + n * (width + bend),
			root.lerp(tip, 0.72) + n * width * 0.43,
			tip, root.lerp(tip, 0.61) - n * width * 0.74,
			root - n * width * 0.45])
		var colors := PackedColorArray([Color(burst.tint, 0.10 * fade), Color(burst.tint, 0.55 * fade),
			Color(burst.tint, 0.8 * fade), Color(burst.accent, 0.82 * fade),
			Color(burst.accent, 0.0), Color(burst.tint, 0.65 * fade), Color(burst.tint, 0.20 * fade)])
		draw_polygon(outer, colors)
		var core: Vector2 = root.lerp(tip, 0.57)
		draw_line(root - h * 2.0, core, Color(1.0, 0.96, 0.82, fade * 0.94), 1.0 + 3.0 * fade, true)
		# 树桩实际通过点释放短促向上反冲，避免在空处产生整屏光环。
		var rise: Vector2 = root - Vector2(0.0, (9.0 + 15.0 * burst.energy) * launch)
		var side: Vector2 = n * width * 0.6
		# 三点单色填充直接提交固定基元，保留原始位置与透明绘制次序。
		draw_primitive(PackedVector2Array([root - side, root + side,
			rise + h * 2.0]), PackedColorArray([Color(burst.tint, fade * 0.40)]), PackedVector2Array())
		for i: int in range(8 if burst.morph else 6):
			var angle: float = burst.seed + float(i) * 2.39996
			var spread: float = sin(angle)
			var velocity: float = 20.0 + 25.0 * absf(cos(angle)) + burst.energy * 10.0
			var mote: Vector2 = root + h * (6.0 + velocity * t) + n * (spread * (4.0 + 24.0 * launch)) - Vector2(0.0, 15.0 * t * t)
			var tail: Vector2 = mote - h * (3.0 + 7.0 * fade) - n * spread * 3.0
			var spark: Color = burst.accent if i % 2 == 0 else burst.tint.lightened(0.35)
			draw_line(tail, mote, Color(spark, fade), 0.9 + fade, true)
		# 洛基的碎片先内收再释放，方向跟随变形弹，而非固定圆圈。
		if burst.morph:
			for j: int in range(4):
				var a: float = burst.seed + j * TAU / 4.0 + 1.6 * t
				var offset: Vector2 = Vector2.from_angle(a) * (7.0 + 15.0 * launch)
				var at: Vector2 = core + offset
				draw_line(at - h * (6.0 + 4.0 * t), at + h * 2.0, Color(burst.accent, fade * 0.8), 1.6, true)
