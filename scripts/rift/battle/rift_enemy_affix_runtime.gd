## 固定敌方词条执行域。唯一安全队列、原生登记和战斗时间线仍归 RiftCombatEffects。
extends RefCounted
class_name RiftEnemyAffixRuntime

## 当前宿主与统一时间线。
var _game: MainGameManager
var _program: RiftAffixProgram
## 树外准备规则，仅在成功登记后消费。
var _prepared: Dictionary[int,Dictionary]={}
## 实际词条宿主和原生敌军死亡观察；均不保存尸体强引用。
var _actors: Dictionary[int,RiftEnemyAffixActor]={}
var _tracked: Dictionary[int,WeakRef]={}
## 原试炼亡语独立于敌方词条，魅惑后仍按原阵营结算。
var _trial_blasts: Dictionary[int,int]={}
## 单场共享光环刷新间隔。
var _auras: RiftEnemyAuras
var _next_aura: float=0.0
## 不可执行的已预检配置中止关卡，不静默少生成。
var failed: bool=false

## [param game] 当前原生战场；[param program] 统一时间线。
func _init(game: MainGameManager,program: RiftAffixProgram) -> void:
	_game=game
	_program=program
	_auras=RiftEnemyAuras.new(game)
	game.zombie_manager.signal_zombie_created.connect(_on_created)

## [param zombie] 树外真实出生个体；[param plan] 预检确定的固定规则。
func bind(zombie: Zombie000Base,plan: Dictionary) -> void:
	_prepared[zombie.get_instance_id()]=plan.duplicate(true)

## [param zombie] 已经过原生等阶出生参数；[param trial_damage] 试炼额外爆破。
func prepare(zombie: Zombie000Base,trial_damage: int) -> bool:
	var id: int=zombie.get_instance_id() # 单个待出生身份。
	var plan: Dictionary=_prepared.get(id,{"rules":{},"names":PackedStringArray()})
	var rules: Dictionary=plan.rules # 合并同一几何的爆炸伤害。
	if trial_damage>0:
		plan["trial_damage"]=trial_damage
		rules["death_blast"]=int(rules.get("death_blast",0))+trial_damage
		plan.names.append("试炼爆破 +%d"%trial_damage)
	if rules.is_empty():
		_prepared.erase(id)
		return true
	if not zombie.get_node_or_null("HpComponent") is HpComponentZombie:
		_prepared.erase(id)
		return false
	if (rules.has("first_bite") or rules.has("death_bite") or rules.has("bite_leech")) and not zombie.get_node_or_null("AttackComponent") is AttackComponentZombieNorm:
		_prepared.erase(id)
		return false
	if (rules.has("entry_haste") or rules.has("death_move")) and not zombie.get_node_or_null("MoveComponent") is MoveComponent:
		_prepared.erase(id)
		return false
	_prepared[id]=plan
	return true

## [param zombie] 已完成原生登记的真实出生事件；技能生成同样参与死亡观察。
func _on_created(zombie: Zombie000Base) -> void:
	var id: int=zombie.get_instance_id() # 只观察原生敌军。
	var plan: Dictionary=_prepared.get(id,{})
	_prepared.erase(id)
	if not RiftEnemyArea.alive(zombie) or _tracked.has(id):
		return
	_tracked[id]=weakref(zombie)
	if _program.trials!=null and is_instance_valid(zombie.move_component):
		zombie.move_component.set_move_rate_source(get_instance_id(),_program.trials.theme_effects.factor("move_factor"))
	if int(plan.get("trial_damage",0))>0:
		_trial_blasts[id]=int(plan.trial_damage)
	zombie.signal_character_death.connect(_on_death.bind(id))
	zombie.signal_character_be_hypno.connect(_on_hypno.bind(id))
	zombie.tree_exiting.connect(_on_exit.bind(id))
	if not plan.is_empty() and not plan.rules.is_empty():
		var actor:=RiftEnemyAffixActor.new(zombie,plan) # 独立实例状态。
		_actors[id]=actor
		if not zombie.has_meta(RiftEnemyStandby.WAITING):
			actor.start(_program)
	_next_aura=0.0

## [param zombie] 已由导演解除一次性待命，登场词条从可执行的战斗时间零点启动。
func activate_staged(zombie: Zombie000Base) -> void:
	var actor: RiftEnemyAffixActor = _actors.get(zombie.get_instance_id()) # 无词条的根无额外行为。
	if actor != null:
		actor.start(_program)

## [param id] 真正死亡个体。退场、魅惑不算友军阵亡。
func _on_death(id: int) -> void:
	var zombie: Zombie000Base=_zombie(id) # 冻结真实死亡位置。
	if is_instance_valid(zombie) and not zombie.hp_component.death_effects_allowed():
		_drop(id) # 仍注销词条状态；不派生死亡爆炸、增援或队友死亡成长。
		return
	if is_instance_valid(zombie) and zombie.is_hypno and not zombie.retiring_from_battle and zombie.hp_component.is_death and RiftShotEmitter.is_battle_active(_game) and _trial_blasts.has(id):
		_program.submit({"enemy_event":"death","origin":zombie.global_position,"lane":zombie.lane,"source":id,"charmed":true,"rules":{"death_blast":_trial_blasts[id]}})
		_drop(id)
		return
	if is_instance_valid(zombie) and not zombie.is_hypno and not zombie.retiring_from_battle and zombie.hp_component.is_death and RiftShotEmitter.is_battle_active(_game):
		var actor: RiftEnemyAffixActor=_actors.get(id)
		if actor!=null:
			var rules: Dictionary=actor.rules # 仅将需要立即执行的亡语入队。
			if rules.has("death_blast") or rules.has("death_heal") or rules.has("death_spawn"):
				_program.submit({"enemy_event":"death","origin":zombie.global_position,"lane":zombie.lane,"source":id,"rules":rules.duplicate()})
		_drop(id)
		for other: RiftEnemyAffixActor in _actors.values(): # 只给此刻存活的其他持有者成长。
			other.ally_died()
	else:
		_drop(id)

## [param id] 魅惑只清除敌方词条；既有试炼亡语保留原阵营逻辑。
func _on_hypno(id: int) -> void:
	var zombie: Zombie000Base=_zombie(id)
	if is_instance_valid(zombie) and is_instance_valid(zombie.move_component):
		zombie.move_component.set_move_rate_source(get_instance_id(),1.0)
	if not _trial_blasts.has(id):
		_drop(id)
		return
	var actor: RiftEnemyAffixActor=_actors.get(id)
	_actors.erase(id)
	if actor!=null:
		actor.clear()
	_next_aura=0.0

## [param id] 原生离树通知；正常换行不是退场。
func _on_exit(id: int) -> void:
	var zombie: Zombie000Base=_zombie(id)
	if is_instance_valid(zombie) and zombie.is_changing_lane:
		return
	_drop(id)

## [param id] 查找被观察的弱引用目标。
func _zombie(id: int) -> Zombie000Base:
	var ref: WeakRef=_tracked.get(id)
	return ref.get_ref() as Zombie000Base if ref!=null else null

## [param id] 阵营离开或真正退场，释放所有独立来源及监听。
func _drop(id: int) -> void:
	var zombie: Zombie000Base=_zombie(id)
	var actor: RiftEnemyAffixActor=_actors.get(id)
	_actors.erase(id)
	_tracked.erase(id)
	_trial_blasts.erase(id)
	if actor!=null:
		actor.clear()
	if is_instance_valid(zombie):
		if zombie.signal_character_death.is_connected(_on_death.bind(id)):
			zombie.signal_character_death.disconnect(_on_death.bind(id))
		if zombie.signal_character_be_hypno.is_connected(_on_hypno.bind(id)):
			zombie.signal_character_be_hypno.disconnect(_on_hypno.bind(id))
		if zombie.tree_exiting.is_connected(_on_exit.bind(id)):
			zombie.tree_exiting.disconnect(_on_exit.bind(id))
	_next_aura=0.0

## [param delta] 统一物理秒；每0.2战斗秒扫描一次，出生死亡时提前刷新。
func advance(delta: float) -> void:
	_next_aura-=delta
	if _next_aura<=0.0:
		_next_aura=0.2
		_auras.refresh(_actors.values(),_program)

## [param event] 从统一安全队列消费的敌方事件。
func resolve(event: Dictionary) -> void:
	match str(event.enemy_event):
		"tick":
			var actor: RiftEnemyAffixActor=_actors.get(int(event.id)) # 死亡/魅惑后没有对应实例。
			if actor!=null:
				actor.tick(_program,str(event.kind))
		"freeze": RiftEnemyArea.freeze_at(_game,event.origin,int(event.lane),float(event.seconds))
		"death":
			var rules: Dictionary=event.rules # 死亡快照与活体解耦。
			var origin: Vector2=event.origin
			var lane: int=int(event.lane)
			if rules.has("death_blast"):
				CombatExplosion.detonate(_game,origin,lane,int(event.source),bool(event.get("charmed",false)),int(rules.death_blast),AdventureZombieTierExplosionGeometry.at_point(_game,origin,lane,1))
			if rules.has("death_heal"):
				for ally: Zombie000Base in RiftEnemyArea.allies(_game,origin,lane,2,int(event.source)):
					ally.hp_component.heal(roundi(ally.hp_component.max_hp*float(rules.death_heal)))
			if rules.has("death_spawn"):
				_spawn_children(origin,lane,int(rules.death_spawn))
		"split": _spawn_children(event.origin,int(event.lane),int(event.count))

## [param origin] 母体真实死亡脚点；[param lane] 实际攻防行；[param count] 尚未生成的子体。
func _spawn_children(origin: Vector2,lane: int,count: int) -> void:
	var manager: ZombieManager=_game.zombie_manager # 统一原生实体及存活数上限。
	if not manager.is_lane_open(lane):
		return # 已经坍塌的行不再合法生成。
	var amount: int=manager.available_zombie_slots(count) # 满额后下一安全步重试，不丢子体。
	for index: int in amount:
		if not is_instance_valid(manager.create_skill_zombie(CharacterRegistry.ZombieType.Z001Norm,lane,origin.x,&"base")):
			failed=true
			push_error("Rift enemy split spawn rejected")
			return
	if amount<count:
		_program.submit({"enemy_event":"split","origin":origin,"lane":lane,"count":count-amount})

## 清理所有观察及来源；不保留跨战场引用。
func clear() -> void:
	if is_instance_valid(_game) and is_instance_valid(_game.zombie_manager):
		if _game.zombie_manager.signal_zombie_created.is_connected(_on_created):
			_game.zombie_manager.signal_zombie_created.disconnect(_on_created)
	for id: int in _tracked.keys(): # 使用键快照。
		_drop(id)
	_prepared.clear()
	_auras.clear()
	_program=null
