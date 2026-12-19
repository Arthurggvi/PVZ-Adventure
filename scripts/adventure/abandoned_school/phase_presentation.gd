## School-only presentation subscriber. It never changes attack, collision, or phase duration.
extends Node

const MaterialLibrary = preload("res://scripts/adventure/abandoned_school/phase_material_pool.gd")
const Surface = preload("res://scripts/adventure/abandoned_school/phase_actor_surface.gd")
const History = preload("res://scripts/adventure/abandoned_school/phase_exposure_history.gd")
## 肩臂雾卷由全场共用的背后画布合批。
const LimbMist = preload("res://scripts/adventure/abandoned_school/phase_limb_mist.gd")
const SAMPLE: float = 1.0 / 30.0
var pool: RefCounted
var history: History
## 随相位渐变更新挂点的雾卷实例。
var _limb_mist: LimbMist
var _runtime: BattlePhasePolicy
var _surfaces: Dictionary[int, Surface] = {}
var _refresh_cursor: int = 0
var _refresh_cycles: int = 0
const SURFACE_REFRESH_BUDGET: int = 6
var _dirty: Dictionary[int, bool] = {}
var _accumulator: float = 0.0
var _clock: float = 0.0

func configure(runtime: BattlePhasePolicy, buffer: Node) -> void:
	_runtime = runtime
	pool = MaterialLibrary.new()
	_limb_mist = LimbMist.new()
	_limb_mist.name = &"PhaseLimbMist"
	add_child(_limb_mist)
	_limb_mist.configure(pool.noise)
	history = History.new()
	history.name = &"PhaseExposureHistory"
	add_child(history)
	history.configure(pool)
	runtime.actor_registered.connect(register_actor)
	runtime.projectile_registered.connect(history.register)
	runtime.permissions_changed.connect(_synchronize)
	get_tree().node_added.connect(_on_node_added)
	buffer.set_exposure_material(pool.exposure)
	# 集中晨星和原生残影共用显影材质。
	runtime.set_repeater_exposure_material(pool.exposure)
	_synchronize()

func register_actor(actor: Character000Base) -> void:
	var id: int = actor.get_instance_id()
	var channel: int = _runtime.mist_surface_channel(actor)
	if channel < 0 or _surfaces.has(id) or not is_instance_valid(actor.body):
		return
	var entry := Surface.new()
	entry.configure(actor, pool, channel)
	_surfaces[id] = entry
	actor.body.render_surface_changed.connect(_refresh_actor.bind(id))

func _refresh_actor(id: int) -> void:
	var entry: Surface = _surfaces.get(id)
	if entry != null:
		entry.refresh()

## Dynamic body parts enter through the same surface registration path.
func _on_node_added(node: Node) -> void:
	if not (node is Sprite2D or node is AnimatedSprite2D):
		return
	var parent: Node = node.get_parent()
	while parent != null:
		if parent is BodyCharacter:
			var actor := parent.get_parent() as Character000Base
			if is_instance_valid(actor) and _surfaces.has(actor.get_instance_id()):
				_dirty[actor.get_instance_id()] = true
			return
		if parent is Character000Base:
			return
		parent = parent.get_parent()

func _synchronize() -> void:
	# Both group uniforms change once at the existing phase commit, even if a group is currently empty.
	var targets: Vector2 = _runtime.mist_surface_targets()
	pool.set_mist(0, targets.x > 0.5)
	pool.set_mist(1, targets.y > 0.5)
	history.set_frozen(not _runtime.allows_attack_execution())

func _process(delta: float) -> void:
	if not is_instance_valid(_runtime):
		return
	_accumulator += minf(delta, 0.10)
	if _accumulator < SAMPLE:
		return
	var dt: float = _accumulator
	_accumulator = 0.0
	_clock += dt
	pool.advance(_clock)
	for id: int in _surfaces.keys():
		var entry: Surface = _surfaces[id]
		var actor := entry.actor.get_ref() as Character000Base
		if not is_instance_valid(actor) or actor.is_queued_for_deletion():
			_surfaces.erase(id)
	# Coalesce newly added parts, then reconcile a bounded number of actor surfaces each tick.
	var budget: int = SURFACE_REFRESH_BUDGET
	for id: int in _dirty.keys():
		if budget <= 0:
			break
		_dirty.erase(id)
		_refresh_actor(id)
		budget -= 1
	var ids: Array = _surfaces.keys()
	for i: int in range(mini(budget, ids.size())):
		_refresh_cursor = posmod(_refresh_cursor + 1, ids.size())
		if _refresh_cursor == 0:
			_refresh_cycles += 1
		var entry: Surface = _surfaces[ids[_refresh_cursor]]
		if entry.amount(_clock) > 0.01:
			# 保留低频全量校验，覆盖未发出信号的原生结构变化。
			if _refresh_cycles % 4 == 0:
				entry.refresh()
	_limb_mist.update_curls(_surfaces.values(), _clock)
	history.advance(dt)

func _exit_tree() -> void:
	if pool != null:
		pool.release()
