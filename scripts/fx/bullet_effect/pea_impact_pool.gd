## 复用原生豌豆命中素材和有界闲置池；每次真实命中仍独立播放原有十粒碎片。
## 学校集中弹沿用原游戏秒生命周期，原生密集弹保留原两段SceneTreeTimer的时间合同。
extends Node2D

const VISUAL: PackedScene = preload("res://scenes/fx/pea_impact_visual.tscn")
const IDLE_LIMIT: int = 64
const NATIVE_NAME: StringName = &"NativePeaImpacts"
const NATIVE_META: StringName = &"_native_pea_impacts"
const TERRAIN_BATCH_PATH: String = "res://scripts/fx/bullet_effect/pea_terrain_impact_batch.gd"
## 仅原生雪地密集撞地才惰性装配，不让学校集中弹或普通命中支付初始化开销。
var _terrain_batch: Node2D
var _warm_terrain: bool = false

class Entry:
	var visual: Node2D
	var splats: Sprite2D
	var particles: GPUParticles2D
	var age: float = 0.0
	var splat_pending: bool = true

var _active: Array[Entry] = []
var _idle: Array[Entry] = []
## 原生计时器在暂停期间仍推进，学校既有池保持可暂停。
var _native: bool = false

## 仅在确有正式密集命中时创建；首次等待挂载期间仍使用原始表现路径。
static func for_native(container: Node2D) -> Node2D:
	var pool: Node2D = _native_owner(container)
	return pool if is_instance_valid(pool) and pool.is_inside_tree() else null

## 雪地装配时复用同一惰性宿主，不另造全局缓存。
static func prepare_native_snow(container: Node2D) -> void:
	var pool: Node2D = _native_owner(container)
	if is_instance_valid(pool):
		pool._warm_terrain = true
		if pool.is_inside_tree():
			pool._prepare_terrain(true)

static func _native_owner(container: Node2D) -> Node2D:
	if not is_instance_valid(container) or container.is_queued_for_deletion():
		return null
	var existing: Node = container.get_node_or_null(NodePath(NATIVE_NAME))
	if is_instance_valid(existing) and not existing.is_queued_for_deletion():
		return existing
	var pending: WeakRef = container.get_meta(NATIVE_META) as WeakRef if container.has_meta(NATIVE_META) else null
	if pending != null and is_instance_valid(pending.get_ref()) and not pending.get_ref().is_queued_for_deletion():
		return pending.get_ref()
	var pool = new()
	pool.name = NATIVE_NAME
	pool._native = true
	container.set_meta(NATIVE_META, weakref(pool))
	pool._mount.call_deferred(weakref(container))
	return pool

func _mount(host: WeakRef) -> void:
	var parent: Node = host.get_ref()
	if not is_instance_valid(parent) or parent.is_queued_for_deletion():
		queue_free()
		return
	parent.add_child(self)

func _ready() -> void:
	if _native:
		process_mode = Node.PROCESS_MODE_ALWAYS
		process_priority = 100
	set_process(false)
	if _warm_terrain:
		_prepare_terrain(true)

## 学校集中执行者的原接口，位置和层次仍按实际命中点与行计算。
func present(point: Vector2, lane: int) -> void:
	var entry: Entry = _acquire()
	entry.visual.global_position = point
	entry.visual.z_as_relative = true
	entry.visual.z_index = lane * 50 + 45
	_activate(entry)

## 原生BulletEffect000Base脱离弹体后的实际变换和绝对/相对层次，原样交付。
func present_native(pose: Transform2D, depth: int, boss_hit: bool, terrain: bool = false) -> void:
	if terrain and _native and not boss_hit:
		_prepare_terrain(false)
		if is_instance_valid(_terrain_batch) and _terrain_batch.present(pose, depth):
			return
	var entry: Entry = _acquire()
	entry.visual.global_transform = pose
	entry.visual.z_as_relative = not boss_hit
	entry.visual.z_index = BulletEffect000Base.BOSS_HIT_EFFECT_Z_INDEX if boss_hit else depth
	_activate(entry)

## 只在雪地准备或实际环境接触时取得本场的共享表现资源。
func _prepare_terrain(warm: bool) -> void:
	if is_instance_valid(_terrain_batch):
		return
	var script: Script = load(TERRAIN_BATCH_PATH)
	_terrain_batch = script.new()
	_terrain_batch.name = &"TerrainPeaImpactBatches"
	add_child(_terrain_batch)
	_terrain_batch.configure(VISUAL)
	if warm:
		_terrain_batch.warm()

## 闲置时不播放任何粒子，原场景、素材及粒子配置不修改。
func _acquire() -> Entry:
	if not _idle.is_empty():
		return _idle.pop_back()
	var entry := Entry.new()
	entry.visual = VISUAL.instantiate() as Node2D
	entry.splats = entry.visual.get_node("Splats") as Sprite2D
	entry.particles = entry.visual.get_node("AllParticles2D/GPUParticles2D") as GPUParticles2D
	if _native:
		# 原计时器不随暂停停下；但粒子所属画布仍随原战斗树暂停。
		entry.visual.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(entry.visual)
	return entry

func _activate(entry: Entry) -> void:
	entry.age = 0.0
	entry.splat_pending = true
	entry.visual.show()
	entry.splats.show()
	entry.particles.restart()
	entry.particles.emitting = true
	_active.append(entry)
	set_process(true)

## 原生两段计时的第二段从首段结束的显示帧开始，不继承超出0.2秒的余量。
## 学校现有集中路径继续使用单一累计年龄，避免改变已验收行为。
func _process(delta: float) -> void:
	for i: int in range(_active.size() - 1, -1, -1):
		var entry: Entry = _active[i]
		entry.age += delta
		if entry.splat_pending and entry.age >= 0.2:
			entry.splats.hide()
			entry.splat_pending = false
			if _native:
				entry.age = 0.0
				continue
		if entry.splat_pending or entry.age < entry.particles.lifetime + (0.0 if _native else 0.2):
			continue
		_active.remove_at(i)
		entry.particles.emitting = false
		entry.visual.hide()
		if _idle.size() < IDLE_LIMIT:
			_idle.append(entry)
		else:
			entry.visual.queue_free()
	if _active.is_empty():
		set_process(false)
