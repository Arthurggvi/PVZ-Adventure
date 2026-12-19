## 狸狸子整个战斗阶段唯一的故障宿主。重编译追加配方，刷新世界租约，原生实体/素材保持独立。
extends Node

const Entities = preload("res://scripts/adventure/skills/lilizi_corruption_entities.gd")
const Rules = preload("res://scripts/adventure/skills/lilizi_corruption_rules.gd")
const World = preload("res://scripts/adventure/skills/lilizi_corruption_world.gd")
const Payload = preload("res://scripts/adventure/skills/lilizi_corruption_payload.gd")
const Visual = preload("res://scripts/adventure/skills/lilizi_corruption_visual.gd")
const Audio = preload("res://scripts/adventure/skills/lilizi_corruption_audio.gd")
const Anomalies = preload("res://scripts/adventure/skills/lilizi_corruption_anomalies.gd")
const Cards = preload("res://scripts/adventure/skills/lilizi_corruption_cards.gd")
var _context: CharacterSkillContext # 阶段身份。
var _rng := RandomNumberGenerator.new() # 不使用自然波次的全局随机源。
var _visual: Node
var _audio: Node
var _rules: Node
var _world: Node
var _anomalies: Node
var _mutations: Dictionary[int, Dictionary] = {}
var _projectiles: Dictionary[ProjectileRuntime.Handle, bool] = {} # 当前弹道感染监听，退场时解绑。
var _active: bool = true
var _scan_clock: float = 0.0
var _trajectory_until: float = 0.0
var converted_plants: int = 0
var converted_zombies: int = 0

func _init(game: MainGameManager) -> void:
	_context = CharacterSkillContext.new(game, &"lilizi_undefined", false)

## 同场重复施放继续累计有界故障，重编译规则前先归还旧世界参数。
func compile_world() -> bool:
	if not _context.is_active():
		return false
	var first: bool = not is_instance_valid(_rules)
	if first:
		_rng.randomize()
		_visual = Visual.new(_context, _rng)
		add_child(_visual)
		_audio = Audio.new(_context, _rng)
		add_child(_audio)
		_rules = Rules.new(_context, _rng, infect_actor)
		add_child(_rules)
		_anomalies = Anomalies.new(_context, _rng, self)
		add_child(_anomalies)
	else:
		_world.shutdown()
		_world.queue_free()
	_visual.collect(_roots()) # 先保留原场素材，即使后续物种变了也能抽到旧分件。
	converted_plants += Entities.rewrite_plants(_context, _rng)
	converted_zombies += Entities.rewrite_zombies(_context, _rng)
	if not _context.is_active():
		return false
	_scan(true, not first)
	Cards.deliver(_context, _rng)
	_world = World.new(_context, _rng)
	add_child(_world)
	_world.compile_rules()
	_anomalies.compile()
	return true

## 当前阶段的真实演员集合；友军僵尸也参与视觉与故障，不改 Boss 状态机。
func _actors() -> Array[Character000Base]:
	var result: Array[Character000Base] = []
	result.assign(CharacterSkillTargetQuery.friendly_plants(_context))
	result.append_array(_context.hostile_targets(false, false, false))
	for zombie: Zombie000Base in _context.game.zombie_manager.all_zombies_be_hypno:
		if CharacterSkillTargetQuery.is_valid_unit(_context, zombie, false): result.append(zombie)
	return result

## 仅真实身体、卡面、弹丸/阳光和墓碑进入素材池，不包含 HUD 按钮、碰撞节点或原始资源。
func _roots() -> Array[Node]:
	var result: Array[Node] = []
	for actor: Character000Base in _actors():
		if is_instance_valid(actor.body): result.append(actor.body)
	for boss: ZB000Base in _context.game.zombie_manager.get_living_bosses():
		if is_instance_valid(boss.body): result.append(boss.body)
	for cell: PlantCell in _context.board.cells():
		if is_instance_valid(cell.tombstone): result.append(cell.tombstone)
	if is_instance_valid(_context.game.card_slot_root):
		for card: Card in _context.game.card_slot_root.curr_cards:
			if is_instance_valid(card) and is_instance_valid(card.character_static): result.append(card.character_static)
	for card: Card in _context.game.card_manager.curr_temp_cards:
		if is_instance_valid(card) and is_instance_valid(card.character_static): result.append(card.character_static)
	for child: Node in _context.game.suns.get_children():
		if child is Sun: result.append(child)
	for child: Bullet000Base in ProjectileRuntime.select_native(_context.game.bullets, Bullet000Base):
		if is_instance_valid(child.body): result.append(child.body)
	return result

## [param actor] 是真实现存的目标，传播不会重复应用同一属性来源。
func infect_actor(actor: Character000Base, extra: bool = false) -> void:
	if not _active or not CharacterSkillTargetQuery.is_valid_unit(_context, actor, false): return
	var id: int = actor.get_instance_id()
	if not _mutations.has(id):
		var rate: float = _rng.randf_range(0.30, 3.0)
		if rate < 1.0: actor.set_action_slowdown(get_instance_id(), rate)
		else: actor.set_action_speedup(get_instance_id(), rate)
		var entry: Dictionary = {"actor": weakref(actor)}
		if actor is Plant000Base:
			actor.apply_character_skill_attack_bonus(get_instance_id(), _rng.randf_range(0.0, 2.0))
			actor.set_battle_aura_damage_source(&"lilizi_corruption", _rng.randf_range(0.0, 2.5))
			var weapon: AttackComponentBulletBase = actor.get_node_or_null("AttackComponent") as AttackComponentBulletBase
			if is_instance_valid(weapon):
				var callback: Callable = _on_bullet
				weapon.signal_bullet_instantiated.connect(callback)
				entry.weapon = weakref(weapon)
				entry.callback = callback
		_mutations[id] = entry
	_rules.install(actor, extra)
	if is_instance_valid(actor.body):
		_visual.collect([actor.body])
		_visual.infect(actor.body, extra)

func _scan(recompile: bool = false, extra: bool = false) -> void:
	var roots: Array[Node] = _roots()
	_visual.collect(roots)
	for actor: Character000Base in _actors():
		infect_actor(actor, extra)
	for root: Node in roots:
		_visual.infect(root, recompile)
	for child: Bullet000NormBase in ProjectileRuntime.select_native(_context.game.bullets, Bullet000NormBase):
		var handle := ProjectileRuntime.track(_context.game.bullets, child) # 换形继承已接入的订阅和逻辑身份。
		if not _projectiles.has(handle) and not child.has_meta(&"lilizi_infected"):
			child.set_meta(&"lilizi_infected", true)
			if Payload.mutate(child, _rng, false):
				handle.modulation_target = Bullet000NormBase # 正常弹种换形保留同一发的染色；炮弹自行着色。
			if not child.impact_resolved.is_connected(_on_impact):
				child.impact_resolved.connect(_on_impact)
			_projectiles[handle] = true
			if _trajectory_until > 0.0: _bend(child)
	for child: Node in _context.game.suns.get_children():
		if child is Sun and not child.collected and not child.has_meta(&"lilizi_infected"):
			child.set_meta(&"lilizi_infected", true)
			child.sun_value = clampi(child.sun_value * _rng.randi_range(0, 5), 1, 250)
	for id: int in _mutations.keys():
		if not is_instance_valid(_mutations[id].actor.get_ref()): _mutations.erase(id)
	for handle: ProjectileRuntime.Handle in _projectiles.keys():
		if not is_instance_valid(handle.current()): _projectiles.erase(handle)
	_visual.prune()

func _on_bullet(bullet: Bullet000Base) -> void:
	if _active and _context.is_active() and _rng.randf() < 0.85 and Payload.mutate(bullet, _rng, true):
		ProjectileRuntime.track(_context.game.bullets, bullet).modulation_target = Bullet000NormBase

func _on_impact(target: Character000Base, _point: Vector2) -> void:
	if _active and _context.is_active() and is_instance_valid(target) and not target.is_death:
		_deferred_infection.call_deferred(weakref(target), _rng.randf() < 0.35) # 目标可能在物理帧末释放。

func _deferred_infection(reference: WeakRef, extra: bool) -> void:
	var actor: Character000Base = reference.get_ref() as Character000Base
	if is_instance_valid(actor): infect_actor(actor, extra)

func reroll_visuals(mode: int) -> Array[Node]:
	return _visual.reroll(_roots(),mode)

## 原生固定弹方向才可改动，不伪造抛物、追踪、反射或 Boss 专属弹协议。
func _bend(shot: Bullet000NormBase) -> bool:
	if shot is BulletLinear000Base and Payload.TYPES.has(int(shot.bullet_type)) and shot.flight_binding == null and not shot.umbrella_reflected and not shot.is_queued_for_deletion():
		shot.direction = Vector2.RIGHT.rotated(_rng.randf_range(-PI, PI))
		return true
	return false

func randomize_trajectories() -> Array[Dictionary]:
	_trajectory_until = 12.0
	var changed: Array[Dictionary]=[]
	for child: Bullet000NormBase in ProjectileRuntime.select_native(_context.game.bullets, Bullet000NormBase):
		if _bend(child) and changed.size()<24:
			changed.append({"p":child.global_position,"to":child.global_position+child.direction.normalized()*55.0})
	return changed

func _process(delta: float) -> void:
	if not _active: return
	if not _context.is_active():
		shutdown()
		queue_free()
		return
	_trajectory_until = maxf(0.0, _trajectory_until - delta)
	_scan_clock += delta
	if _scan_clock >= 0.5:
		_scan_clock = fmod(_scan_clock, 0.5)
		_scan()

func shutdown() -> void:
	if not _active: return
	_active = false
	for component: Node in [_world, _anomalies, _rules, _audio, _visual]:
		if is_instance_valid(component): component.shutdown()
	for entry: Dictionary in _mutations.values():
		var actor: Character000Base = entry.actor.get_ref() as Character000Base
		if is_instance_valid(actor):
			actor.set_action_speedup(get_instance_id(), 1.0)
			actor.set_action_slowdown(get_instance_id(), 1.0)
			if actor is Plant000Base:
				actor.apply_character_skill_attack_bonus(get_instance_id(), 0.0)
				actor.set_battle_aura_damage_source(&"lilizi_corruption", 0.0)
		if entry.has("weapon"):
			var weapon: AttackComponentBulletBase = entry.weapon.get_ref() as AttackComponentBulletBase
			if is_instance_valid(weapon) and weapon.signal_bullet_instantiated.is_connected(entry.callback):
				weapon.signal_bullet_instantiated.disconnect(entry.callback)
	for handle: ProjectileRuntime.Handle in _projectiles:
		var shot := handle.current() as Bullet000NormBase
		if is_instance_valid(shot) and shot.impact_resolved.is_connected(_on_impact):
			shot.impact_resolved.disconnect(_on_impact)
	_projectiles.clear()
	_mutations.clear()
	set_process(false)

func _exit_tree() -> void:
	shutdown()
