## 卷心菜同一投掷规划和发射实现；普通攻击与延迟兑现共享概率、伤害和落点。
extends RefCounted
const Landing=preload("res://scripts/adventure/research/cabbage_landing.gd")
const Lob=preload("res://scripts/battle/plant_lob_target_query.gd")
const Deferred=preload("res://scripts/battle/phase_deferred_call.gd")
enum Power { GOLD=1,TRIPLE=2,HELL=4,SPLIT=8,HOMERUN=16,AGAIN=32,BLACK=64,BOOST=128 }
const TRIPLE_INTERVAL: float=0.145
const AGAIN_DELAY: float=0.067
const SPLIT_INTERVAL: float=0.038

## 单次预定投掷，保留目标失效后的落点。
class Toss:
	var target: Character000Base
	var aim: Vector2
	var foot: Vector2
	var row: int
	var at: float

## [param omit] 主目标不再次占用裂叶附加名额。
static func nearby(targets: Array[Character000Base],limit: int,omit: Character000Base) -> Array[Zombie000Base]:
	var results: Array[Zombie000Base]=[]
	for reference: Character000Base in targets:
		if not reference is Zombie000Base or reference==omit:
			continue
		var index: int=results.size()
		while index>0 and reference.global_position.x<results[index-1].global_position.x:
			index-=1
		if index>=limit:
			continue
		if results.size()==limit:
			results.pop_back()
		results.insert(index,reference)
	return results

## [param powers] 为冻结卡片规则。原生概率及错峰时间保持不变。
static func build(shot: RepeaterShotContext,powers: int,primary: Character000Base,aim: Vector2,row: int,
		extras: Array[Zombie000Base]) -> Array[Toss]:
	var pending: Array[Toss]=[]
	var count: int=3 if (powers & Power.TRIPLE)!=0 and randf()<0.5 else 1
	for i: int in count:
		_add(pending,shot,powers,primary,aim,row,i*TRIPLE_INTERVAL)
	if (powers & Power.SPLIT)!=0 and not extras.is_empty():
		var total: int=randi_range(1,extras.size())
		for i: int in total:
			var other: Zombie000Base=extras[i]
			_add(pending,shot,powers,other,other.hurt_box_component.global_position,other.lane,(i+1)*SPLIT_INTERVAL)
	pending.sort_custom(func(a: Toss,b: Toss)->bool:return a.at<b.at)
	return pending

static func _add(pending: Array[Toss],shot: RepeaterShotContext,powers: int,target: Character000Base,aim: Vector2,row: int,at: float) -> void:
	var toss:=Toss.new()
	toss.target=target
	toss.aim=aim
	toss.row=row
	toss.foot=Landing.foot_at(shot,target,aim.x,row)
	toss.at=at
	pending.append(toss)
	if (powers & Power.AGAIN)!=0 and randf()<0.5:
		var follow:=Toss.new()
		follow.target=toss.target
		follow.aim=toss.aim
		follow.row=toss.row
		follow.foot=toss.foot
		follow.at=at+AGAIN_DELAY
		pending.append(follow)

## 每次真实投掷独立抽取特殊效果。
static func roll_payload(powers: int) -> int:
	var flags: int=0
	if (powers & Power.GOLD)!=0 and randf()<0.3:
		flags|=Landing.Payload.GOLD
	if (powers & Power.HELL)!=0 and randf()<0.3:
		flags|=Landing.Payload.HELL
	if (powers & Power.HOMERUN)!=0 and randf()<0.3:
		flags|=Landing.Payload.HOMERUN
	if (powers & Power.BLACK)!=0 and randf()<0.3:
		flags|=Landing.Payload.BLACK
	return flags

## [param observer] 普通攻击保留原生逐弹观察者；延迟载荷不读取源株。
static func fire(shot: RepeaterShotContext,powers: int,states: int,toss: Toss,origin: Vector2,runtime: Node2D,observer: Callable=Callable()) -> void:
	if not shot.is_active():
		return
	var flags: int=roll_payload(powers)
	var bullet: Bullet000ParabolaBase=Global.bullet_registry.get_bullet_scenes(BulletRegistry.BulletType.Bullet009Cabbage).instantiate()
	var target: Character000Base=toss.target if is_instance_valid(toss.target) and Landing.can_hit(toss.target,states) else null
	var row: int=Lob.target_row(target,toss.row)
	var point: Vector2=target.hurt_box_component.global_position if target!=null else toss.aim
	bullet.call("configure",runtime,shot,flags,(powers & Power.BOOST)!=0,toss.foot)
	if observer.is_valid():
		observer.call(bullet)
	bullet.init_bullet({
		Bullet000NormBase.E_InitParasAttr.IsActivateLane:true,
		Bullet000NormBase.E_InitParasAttr.BulletLane:row,
		Bullet000NormBase.E_InitParasAttr.Position:shot.game.bullets.to_local(origin),
		Bullet000NormBase.E_InitParasAttr.Direction:Vector2.RIGHT,
		Bullet000NormBase.E_InitParasAttr.CanAttackZombieState:states,
		Bullet000NormBase.E_InitParasAttr.Enemy:target,
		Bullet000NormBase.E_InitParasAttr.EnemyGloPos:point,
		Bullet000NormBase.E_InitParasAttr.DamageMultiplier:shot.damage_multiplier,
		Bullet000NormBase.E_InitParasAttr.AttackContext:shot.attack_context,
		Bullet000NormBase.E_InitParasAttr.AttackValidity:shot.is_active
	})
	ProjectileRuntime.attach(shot.game.bullets, bullet)

## 胶片首次允许锁敌时，按真实范围生成同一投掷计划，后续弹共享执行队列。
static func execute_deferred(shot: RepeaterShotContext,powers: int,states: int,source_x: float,origin: Vector2,sfx: StringName) -> void:
	if not shot.is_active() or not BattlePhasePolicy.execution_open(shot.game):
		return
	var scope: int=DetectComponent.ActiveQuery.Scope.NEIGHBOR_FORWARD if (powers & Power.SPLIT)!=0 else DetectComponent.ActiveQuery.Scope.LANE_FORWARD
	var targets: Array[Character000Base]=Lob.candidates(shot.game,shot.lane,source_x,states,scope)
	var primary: Character000Base=Lob.choose(shot.game,targets,shot.lane,source_x,states)
	var row: int=Lob.target_row(primary,shot.lane)
	var aim: Vector2=primary.hurt_box_component.global_position if primary!=null else Lob.fallback(shot.game,row,origin)
	var runtime: Node2D=Landing.for_battle(shot.game)
	var extras: Array[Zombie000Base]=[] # 未选裂叶时保留类型明确的空候选。
	if (powers & Power.SPLIT)!=0:
		extras=nearby(targets,5,primary)
	for toss: Toss in build(shot,powers,primary,aim,row,extras):
		if toss.at<=0.0:
			_fire_deferred(shot,powers,states,toss,origin,runtime,sfx)
		else:
			shot.game.battle_phase_policy.schedule_committed_followup(Deferred.capture(_fire_deferred.bind(shot,powers,states,toss,origin,runtime,sfx)),toss.at)

static func _fire_deferred(shot: RepeaterShotContext,powers: int,states: int,toss: Toss,origin: Vector2,runtime: Node2D,sfx: StringName) -> void:
	if shot.is_active() and BattlePhasePolicy.execution_open(shot.game):
		fire(shot,powers,states,toss,origin,runtime)
		SoundManager.play_character_SFX(sfx,shot.game,origin)
