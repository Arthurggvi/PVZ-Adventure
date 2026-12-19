## 战场唯一双发尾迹画布宿主；纯视觉，不拥有战斗节点或受击逻辑。
extends Node2D

const Record = preload("res://scripts/fx/repeater/repeater_trail_record.gd")
const Layer = preload("res://scripts/fx/repeater/repeater_trail_layer.gd")
const Instancer = preload("res://scripts/fx/repeater/repeater_trail_instancer.gd")
const NODE_NAME: StringName = &"RepeaterSharedTrails"
var _game: MainGameManager
var _records: Array[Record] = []
var _layers: Dictionary[Vector2i,Layer] = {}
var _glow: ShaderMaterial
var _instancer: Instancer
var _clock: float = 0.0
var _dirty: bool = false
var _last_quality: int = -1

static func for_game(game: MainGameManager) -> Node2D:
	if not is_instance_valid(game) or not is_instance_valid(game.bullets):
		return null
	var previous: Node = game.bullets.get_node_or_null(NodePath(NODE_NAME))
	if is_instance_valid(previous):
		return previous as Node2D
	# 原生弹体ready时父容器可能正忙。立即缓存唯一实例，延迟安全挂载。
	var existing: Variant = game.bullets.get_meta(&"_shared_repeater_trails",null) if game.bullets.has_meta(&"_shared_repeater_trails") else null
	if existing is WeakRef and is_instance_valid(existing.get_ref()):
		return existing.get_ref()
	var runtime = new()
	runtime.name = NODE_NAME
	runtime._game = game
	game.bullets.set_meta(&"_shared_repeater_trails",weakref(runtime))
	runtime._mount.call_deferred(weakref(game.bullets))
	return runtime

func _mount(host: WeakRef) -> void:
	var parent: Node = host.get_ref() as Node
	if not is_instance_valid(parent) or parent.is_queued_for_deletion():
		clear()
		queue_free()
		return
	parent.add_child(self)

func _ready() -> void:
	top_level = true
	global_transform = Transform2D.IDENTITY
	_glow = RepeaterVisualPalette.glow_material()
	_instancer=Instancer.new()
	_instancer.name=&"StraightTrailInstances"
	add_child(_instancer)
	if is_instance_valid(_game.battle_phase_policy):
		_game.battle_phase_policy.battle_lease.invalidated.connect(clear)
	set_process(not _records.is_empty())

func add_native(bullet: Node2D, kind: StringName, generation: int, color_index: int) -> void:
	var body: Node2D = bullet.get_node_or_null("Body") as Node2D
	if body == null:
		body = bullet
	var ink: ShaderMaterial = RepeaterVisualPalette.make_material(kind,color_index,float(bullet.get_instance_id()%97))
	_paint(body,ink)
	if kind in [&"ember",&"hell"]:
		var impact: Node = bullet.get_node_or_null("BulletEffect")
		if impact is BulletEffect006PeaFire:
			impact.ensure_visual()
		if impact != null:
			_paint(impact,ink)
	var record := Record.new()
	record.configure(kind,generation,color_index,bullet.get_instance_id(),body.global_position,bullet.z_index)
	record.bind_native(bullet,body,ink)
	_add(record)

func add_data(kind: StringName, generation: int, color_index: int, identity: int, point: Vector2, depth: int) -> Record:
	var record := Record.new()
	record.configure(kind,generation,color_index,identity,point,depth)
	record.bind_data()
	_add(record)
	return record

func _add(record: Record) -> void:
	_records.append(record)
	_dirty = true
	set_process(true)

static func _paint(root: Node, ink: ShaderMaterial) -> void:
	for child: Node in root.get_children():
		if child is Sprite2D or child is AnimatedSprite2D:
			child.material = ink
		_paint(child,ink)

func _process(delta: float) -> void:
	# 黑白只保持冻结的原画布，不创建静止重复尾迹。退场淡出同样服从执行时钟。
	if not BattlePhasePolicy.execution_open(_game):
		if _dirty:
			_publish()
		return
	var write: int = 0
	for record: Record in _records:
		if record.advance(delta):
			_records[write] = record
			write+=1
		else:
			record.dispose()
	_records.resize(write)
	_clock+=delta
	var quality: int = RepeaterVisualBudget.quality()
	if _dirty or _clock >= RepeaterVisualBudget.interval() or quality != _last_quality or _records.is_empty():
		_last_quality=quality
		_clock=0
		_publish()
	if _records.is_empty():
		set_process(false)

func _layer(depth: int, additive: bool) -> Layer:
	var key := Vector2i(depth,int(additive))
	if not _layers.has(key):
		var layer := Layer.new()
		layer.z_index=depth
		layer.additive=additive
		if additive:
			layer.material=_glow
		add_child(layer)
		_layers[key]=layer
	return _layers[key]

func _publish() -> void:
	_dirty=false
	for layer: Layer in _layers.values():
		layer.records.clear()
	# 屏幕之外的纯视觉几何无需生成；保留实际飞行记录与退场时钟。
	var view: Rect2 = (get_canvas_transform().affine_inverse() * get_viewport_rect()).grow(240.0)
	_instancer.begin()
	for record: Record in _records:
		if not view.has_point(record.position) and (record._points.is_empty() or not view.has_point(record._points[0])):
			continue
		if _instancer.add(record):
			continue
		_layer(record.depth,false).records.append(record)
		if record._kind != &"hades":
			_layer(record.depth+(2 if record._ornate else 0),true).records.append(record)
	_instancer.publish(RepeaterVisualBudget.quality())
	for layer: Layer in _layers.values():
		layer.queue_redraw()

func clear() -> void:
	for record: Record in _records:
		record.dispose()
	_records.clear()
	if is_inside_tree():
		_publish()
	set_process(false)

func _exit_tree() -> void:
	for record: Record in _records:
		record.dispose()
	_records.clear()
