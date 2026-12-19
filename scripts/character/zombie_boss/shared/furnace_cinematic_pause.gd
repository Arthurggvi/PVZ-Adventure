## 战场级演出租约：冻结普通单位及飞行物，死亡导演与二阶段结算不受影响。
extends Node

const NODE_NAME: StringName = &"FurnaceCinematicPause"
const WAVE_SOURCE: StringName = &"furnace_cinematic_pause"
var _game: MainGameManager
var _owners: Dictionary[int, WeakRef] = {}
var _frozen: Dictionary = {}
var _waves_held: bool = false
var _scan_elapsed: float = 0.0
var _waiting: Dictionary[int, WeakRef] = {}
var _connections: Array[Dictionary] = []

## Exposes the existing pause lease to presentation-only budgets.
func is_active() -> bool:
	return not _owners.is_empty()

## 同伴死亡和存活者转阶段分别持有资格；最后一个持有者退出才恢复。
static func acquire(game: MainGameManager, owner: Node) -> void:
	if not is_instance_valid(game) or game.is_queued_for_deletion() or not game.has_node("FurnaceDirector"):
		return
	var lease: Node = game.get_node_or_null(NodePath(NODE_NAME))
	if lease == null:
		lease = load("res://scripts/character/zombie_boss/shared/furnace_cinematic_pause.gd").new()
		lease.name = NODE_NAME
		lease._game = game
		game.add_child(lease)
	lease._owners[owner.get_instance_id()] = weakref(owner)
	lease.set_physics_process(true)
	# A death can arrive during physics query flush or a synchronous area bomb.
	# Do not remove collision objects until the entire current hit scope finishes.
	lease._sync.call_deferred()

static func release(game: MainGameManager, owner: Node) -> void:
	if not is_instance_valid(game):
		return
	var lease: Node = game.get_node_or_null(NodePath(NODE_NAME))
	if is_instance_valid(lease):
		lease._owners.erase(owner.get_instance_id())
		lease._sync.call_deferred()

func _ready() -> void:
	process_physics_priority = -1000
	set_physics_process(false)

func _physics_process(delta: float) -> void:
	if _owners.is_empty():
		_restore()
		return
	_maintain()
	_scan_elapsed += delta
	# Arrivals are event-driven; infrequent scans only cover exceptional relocation.
	if _scan_elapsed >= .25:
		_sync()

func _watch_signal(source: Object, signal_name: StringName, callback: Callable) -> void:
	if not is_instance_valid(source): return
	source.connect(signal_name, callback)
	_connections.append({"source":weakref(source),"signal":signal_name,"callback":callback})

func _watch_arrivals(manager: ZombieManager) -> void:
	if not _connections.is_empty(): return
	_watch_signal(manager,&"signal_zombie_created",_zombie_arrived)
	for cell: PlantCell in _game.board.cells():
		_watch_signal(cell,&"signal_plant_create",_plant_arrived)
	ProjectileRuntime.watch_entries(_game.bullets, _projectile_arrived, false)
	_watch_signal(_game.get_node_or_null("Bombs"), &"child_entered_tree", _projectile_arrived)

func _zombie_arrived(zombie: Zombie000Base) -> void:
	_freeze_arrival.call_deferred(zombie,true)

func _plant_arrived(cell: PlantCell, _species: int) -> void:
	_freeze_cell.call_deferred(cell)

func _projectile_arrived(projectile: Node) -> void:
	_freeze_arrival.call_deferred(projectile,false)

func _freeze_cell(cell: PlantCell) -> void:
	if _owners.is_empty() or not is_instance_valid(cell): return
	for plant: Plant000Base in cell.living_plants(true):
		_freeze_arrival(plant,true)

func _freeze_arrival(node: Node, hitboxes: bool) -> void:
	if _owners.is_empty() or not is_instance_valid(node): return
	if node is Character000Base and node.is_death: return
	_freeze(node,hitboxes)

func _maintain() -> void:
	# A scripted summon may begin disabled, then land and restore its own mode.
	for id: int in _waiting.keys():
		var node: Node = _waiting[id].get_ref() as Node
		if not is_instance_valid(node) or node.is_queued_for_deletion() or node.is_death:
			_waiting.erase(id)
		elif node.process_mode != Node.PROCESS_MODE_DISABLED:
			_freeze(node,true)
	for id: int in _frozen.keys():
		var node: Node = _frozen[id].ref.get_ref() as Node
		if not is_instance_valid(node) or (node is Character000Base and node.is_death):
			_thaw(id)


## Only store original modes of nodes this lease actually freezes. An actor
## still owned by the summon preparation is left alone until its native landing.
func _freeze(node: Node, preserve_hitboxes: bool = false) -> void:
	if not is_instance_valid(node) or node.is_queued_for_deletion():
		return
	var id: int = node.get_instance_id()
	if _frozen.has(id): return
	if node.process_mode == Node.PROCESS_MODE_DISABLED:
		if node is Zombie000Base and not node.is_death: _waiting[id] = weakref(node)
		return
	_waiting.erase(id)
	var collisions: Array[Dictionary] = []
	if preserve_hitboxes:
		for part: CollisionObject2D in node.find_children("*", "CollisionObject2D", true, false):
			# Do not re-enable a hurtbox or sensor already disabled by its own logic.
			var cursor: Node = part
			while cursor != null and cursor.process_mode == Node.PROCESS_MODE_INHERIT:
				cursor = cursor.get_parent()
			if cursor != null and cursor.process_mode == Node.PROCESS_MODE_DISABLED:
				continue
			collisions.append({"ref": weakref(part), "mode": part.disable_mode})
			part.disable_mode = CollisionObject2D.DISABLE_MODE_KEEP_ACTIVE
	_frozen[id] = {"ref": weakref(node), "mode": node.process_mode, "collisions": collisions}
	node.process_mode = Node.PROCESS_MODE_DISABLED

func _thaw(id: int) -> void:
	if not _frozen.has(id):
		return
	var record: Dictionary = _frozen[id]
	_frozen.erase(id)
	var node: Node = record.ref.get_ref() as Node
	if is_instance_valid(node):
		if node.process_mode == Node.PROCESS_MODE_DISABLED:
			node.process_mode = record.mode
		for c: Dictionary in record.collisions:
			var part: CollisionObject2D = c.ref.get_ref() as CollisionObject2D
			if is_instance_valid(part) and part.disable_mode == CollisionObject2D.DISABLE_MODE_KEEP_ACTIVE:
				part.disable_mode = c.mode

func _sync() -> void:
	if not is_instance_valid(_game) or _game.is_queued_for_deletion():
		return
	for id: int in _owners.keys():
		if not is_instance_valid(_owners[id].get_ref()):
			_owners.erase(id)
	if _owners.is_empty():
		_restore()
		return
	var manager: ZombieManager = _game.zombie_manager
	if not is_instance_valid(manager) or not is_instance_valid(_game.board):
		return
	_scan_elapsed = 0.0
	_watch_arrivals(manager)
	if not _waves_held and manager.is_game_running():
		manager.zombie_wave_manager.suspend_advancement(WAVE_SOURCE)
		_waves_held = true
		print("FURNACE_CINEMATIC_PAUSE_BEGIN")
	# Existing ordinary units and arrivals, never the Boss root or camera.
	for zombie: Zombie000Base in manager.all_zombies_1d:
		if is_instance_valid(zombie) and not zombie.is_death:
			_freeze(zombie, true)
	for cell: PlantCell in _game.board.cells():
		for plant: Plant000Base in cell.living_plants(true):
			_freeze(plant, true)
	# Existing shots and bombs must not continue the ordinary fight during the scene.
	for projectile: Node in ProjectileRuntime.layer_members(_game.bullets):
		_freeze(projectile)
	var bombs: Node = _game.get_node_or_null("Bombs") # 炸弹层有自己的实际演出节点。
	if is_instance_valid(bombs):
		for bomb: Node in bombs.get_children():
			_freeze(bomb)
	# The shared reinforcement timer is independent of the natural wave timer.
	_freeze(manager.get_node_or_null("FurnaceBossReinforcements"))
	var policy: BattleModePolicy = _game.game_para.battle_policy # 试炼只计可交战时间，长演出中也暂停补给。
	if policy != null:
		_freeze(policy.native_combat_clock())
	_maintain()

func _restore() -> void:
	set_physics_process(false)
	if is_instance_valid(_game):
		ProjectileRuntime.unwatch_entries(_game.bullets, _projectile_arrived)
	for rec: Dictionary in _connections:
		var source: Object = rec.source.get_ref()
		if is_instance_valid(source) and source.is_connected(rec.signal,rec.callback):
			source.disconnect(rec.signal,rec.callback)
	_connections.clear()
	_waiting.clear()
	for id: int in _frozen.keys():
		_thaw(id)
	if _waves_held and is_instance_valid(_game) and not _game.is_queued_for_deletion():
		var manager: ZombieManager = _game.zombie_manager
		if is_instance_valid(manager) and is_instance_valid(manager.zombie_wave_manager):
			manager.zombie_wave_manager.resume_advancement(WAVE_SOURCE)
		print("FURNACE_CINEMATIC_PAUSE_END")
	_waves_held = false

func _exit_tree() -> void:
	_restore()
	_owners.clear()
