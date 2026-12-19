## 大蒜单株冻结词条：3秒扩散、实际损失奖励及啃食反应。
extends Node

## 计算阈值时防止浮点累计误差少掉一份奖励。
const EPSILON: float = 0.000001
## 统一负面效果门面，保证状态免疫和层数校验一致。
const Negative = preload("res://scripts/adventure/adventure_plant_negative_effects.gd")
## 扩散真实成功后才创建一次性毒气画布。
const Visual = preload("res://scripts/adventure/research/garlic_poison_visual.gd")

## 本次真实种植的拥有者。
var _plant: Plant000Base
## 仅保存本株实际选取的非静态词条。
var _rules: Dictionary = {}
## 自上次周期扩散累计的战斗秒。
var _elapsed: float = 0.0
## 未兑现的本体损失比例与全部实际承伤比例，独立记账。
var _sun_credit: float = 0.0
var _gold_credit: float = 0.0
## 实际损失事件累计点数，仅供原生即死入口检查是否已发过奖励。
var _body_reported: int = 0
var _total_reported: int = 0
## 防止同一死者重复产生亡语。
var _death_fired: bool = false

## [param plant] 为所属大蒜，[param rule] 为出生冻结的单条机制。
func configure(plant: Plant000Base,rule: Dictionary) -> void:
	_plant=plant
	_rules[str(rule.kind)]=rule.duplicate(true)

## 连接现有实伤信号，未装备周期词条时不开启物理帧轮询。
func _ready() -> void:
	var health:=_plant.get_node("HpComponent") as HpComponentPlant # 入树前配置已完成。
	if _rules.has("garlic_solar"):
		health.combat_hp_damaged.connect(_on_body_damage)
	if _rules.has("garlic_golden_leaf"):
		health.combat_health_lost.connect(_on_total_damage)
	set_physics_process(_rules.has("garlic_healthy"))

## [param delta] 为未暂停的战斗秒；周期扩散只在实际可活动的存活植物上推进。
func _physics_process(delta: float) -> void:
	if not is_instance_valid(_plant) or _plant.is_death or _plant.is_queued_for_deletion():
		set_physics_process(false)
		return
	var game:MainGameManager=Global.main_game # 空闲物理帧只检查轻量的真实战场身份。
	if not is_instance_valid(game) or not game.is_ancestor_of(_plant) or game.get_tree().current_scene!=game \
			or game.main_game_progress!=MainGameManager.E_MainGameProgress.MAIN_GAME \
			or TreePauseManager.curr_pause_factor.get(TreePauseManager.E_PauseFactor.GameOver,false) \
			or TreePauseManager.curr_pause_factor.get(TreePauseManager.E_PauseFactor.AdventureContinue,false) \
			or _plant.is_cold_frozen() or _plant.is_hypno:
		return
	var rule:Dictionary=_rules["garlic_healthy"] # 只在拥有这一词条时推进。
	_elapsed+=delta
	if _elapsed+EPSILON<float(rule.interval):
		return
	var shot:=RepeaterShotContext.from_plant(_plant) # 每3秒才捕获一次真实攻击归属，不在60Hz分配。
	if shot==null:
		return
	while _elapsed+EPSILON>=float(rule.interval) and shot.is_active():
		_elapsed-=float(rule.interval)
		_spread(shot,int(rule.stacks),false)

## [param attacker] 通过原版一次真实啃食动画传入，不按物理帧或伤害计时重复叠层。
func on_bite(attacker: Zombie000Base) -> void:
	if not _rules.has("garlic_gloom") or not is_instance_valid(attacker) or attacker.is_hypno:
		return
	var shot:=RepeaterShotContext.from_plant(_plant) # 排除展示、退场和伪造的咬合。
	if shot!=null:
		Negative.apply(attacker,Negative.Kind.BRITTLENESS,shot.source_id,float(_rules["garlic_gloom"].stacks))

## [param shot] 是死亡前取得的战局快照；死神与周期扩散共享同一个状态入口。
func on_death(shot: RepeaterShotContext) -> void:
	if _death_fired or not _rules.has("garlic_reaper") or shot==null or not shot.is_active():
		return
	_death_fired=true
	_spread(shot,int(_rules["garlic_reaper"].stacks),true)

## [param shot] 限制实际战局，[param stacks] 是本次每个有效目标的新增层数。
func _spread(shot: RepeaterShotContext,stacks: int,reaper:bool) -> void:
	var cells:Array[PlantCell]=CharacterSkillTargetQuery.grid_footprint(shot.board,_plant.plant_cell,1) # 中心及八个邻格。
	var lanes:Dictionary[int,bool]={} # 同一逻辑行只读一次僵尸名单，移动平台使用投影战斗行。
	for cell:PlantCell in cells:
		lanes[cell.combat_lane]=true
	var rows:Array=shot.game.zombie_manager.all_zombies_2d # 原生分行登记。
	var seen:Dictionary[int,bool]={} # 同步换行或死亡回调不能让同一脉冲重复叠层。
	var points:PackedVector2Array=[] # 仅保存少量成功叠层的实际受击点。
	for lane:int in lanes:
		if lane<0 or lane>=rows.size():
			continue
		for candidate:Variant in rows[lane].duplicate():
			if not shot.is_active():
				return
			var zombie:=candidate as Zombie000Base if is_instance_valid(candidate) else null # 只接受真实敌方僵尸。
			if zombie==null or zombie.is_death or zombie.is_queued_for_deletion() or zombie.is_hypno or zombie.retiring_from_battle:
				continue
			var identity:int=zombie.get_instance_id() # 每次扩散的去重身份。
			if seen.has(identity) or not cells.has(CharacterSkillTargetQuery.grid_target_cell(shot.board,zombie)):
				continue
			seen[identity]=true
			if Negative.apply(zombie,Negative.Kind.GARLIC_POISON,shot.source_id,float(stacks),0.0,{"on_kill":shot.on_kill}) and points.size()<Visual.MAX_TRAILS:
				points.append(zombie.hurt_box_component.global_position)
	Visual.emit_pulse(shot,_plant.global_position,points,reaper)

## [param amount] 为扣除全部保护后的真实本体损失。
func _on_body_damage(amount: int) -> void:
	if amount<=0:
		return
	_body_reported+=amount
	_credit(RepeaterShotContext.from_plant(_plant),amount,0)

## [param amount] 为实际消耗的全部生命池，包含护甲但不包括过量伤害。
func _on_total_damage(amount: int) -> void:
	if amount<=0:
		return
	_total_reported+=amount
	_credit(RepeaterShotContext.from_plant(_plant),0,amount)

## 原生强制战斗必杀可能绕过实伤信号；[param before] 是进入必杀前真实血池与事件累计值。
## 只补上确实未报告的致死损失，不让普通伤害重复兑现。
func capture_loss() -> Vector4i:
	var health:=_plant.hp_component as HpComponentPlant # 本体、全部血池及两个已报告计数。
	return Vector4i(health.curr_hp,health.get_all_hp(),_body_reported,_total_reported)

## [param shot] 是攻击前的战局，[param before] 是捕获的原始血池快照。
func credit_instant_death(shot: RepeaterShotContext,before: Vector4i) -> void:
	if shot==null or not _plant.is_death:
		return
	var health:=_plant.hp_component as HpComponentPlant # 已经完成原生必杀。
	var body:int=maxi(0,before.x-health.curr_hp-maxi(0,_body_reported-before.z))
	var total:int=maxi(0,before.y-health.get_all_hp()-maxi(0,_total_reported-before.w))
	_credit(shot,body,total)

## [param body] 只为阳光累计，[param total] 为黄金叶累计；分母使用受击时当前最大生命。
## 所有奖励从原生掉落入口生成，不直接写入卡槽或金币余额。
func _credit(shot: RepeaterShotContext,body: int,total: int) -> void:
	if shot==null or not shot.is_same_battle() or _plant.is_hypno or _plant.is_zombie_mode:
		return
	var maximum:float=float(_plant.hp_component.max_hp) # 按本次真实最大生命归一。
	if maximum<=0.0:
		return
	if body>0 and _rules.has("garlic_solar"):
		var solar:Dictionary=_rules["garlic_solar"] # 单次越过多个阈值完整掉落。
		_sun_credit+=float(body)/maximum
		var count:int=floori((_sun_credit+EPSILON)/float(solar.fraction))
		if count>0:
			var value:int=int(solar.sun)
			var created:int=BattleSunDrop.spawn(shot.game,_plant.global_position,count*value,value)
			_sun_credit=maxf(0.0,_sun_credit-float(created)/float(value)*float(solar.fraction))
	if total>0 and _rules.has("garlic_golden_leaf"):
		var golden:Dictionary=_rules["garlic_golden_leaf"] # 黄金叶不与阳光阈值混用。
		_gold_credit+=float(total)/maximum
		var count:int=floori((_gold_credit+EPSILON)/float(golden.fraction))
		if count>0:
			_gold_credit=maxf(0.0,_gold_credit-float(count)*float(golden.fraction))
			for index:int in range(count): # 使用原生金币而非银币或随机面额。
				EventBus.push_event("create_coin",[[0.0,1.0,0.0],_plant.global_position,Vector2(randf_range(-35,35),randf_range(10,38))])
