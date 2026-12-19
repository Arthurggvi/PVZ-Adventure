## 基座配方到现有植物组件的离树适配。只接受明确可用的原生能力，不编造模拟命中。
extends RefCounted
class_name RiftBaseAdapter

## [param plant] 原生离树实体；[param base] 冻结配方；[param program] 本场功能域；[param uid] 真实身份。
static func configure(plant: Plant000Base,base: Dictionary,program: RiftAffixProgram,uid: String) -> bool:
	plant.is_sleep_in_day=false # 乱流不引入白天休眠造成的无效卡牌。
	if plant is Plant051Bloomerang:
		var weapon: AttackComponentBulletClip=AttackComponentBulletClip.install(plant,plant.get_node_or_null("AnimationPlayer") as AnimationPlayer,plant.get_node_or_null("DetectComponent") as DetectComponent,plant.get_node_or_null("Body/BodyCorrect/Launch") as Marker2D,&"attack",&"idle",BloomerangAttackCycle.RELEASE_TIME)
		if weapon==null:
			return false
		plant.external_weapon=true
	if plant is Plant007Chomper:
		plant.eat_attack=int(base.native_damage)
		plant.eat_CD=float(base.native_interval)
		plant.numeric_bite=true
	if plant is Plant047SpikeRock:
		plant.attack_value=int(base.native_damage)
		plant.external_attack_clock=true
		plant.attack_mode=BulletRegistry.AttackMode.Penetration
	if plant is Plant018Squash:
		plant.attack_value=int(base.native_damage)
	if plant is Plant016DoomShroom:
		plant.permanent_crater=bool(base.get("permanent_crater",false))
	if base.has("blast_radius"):
		var bomb: BombComponentNorm=plant.find_child("BombComponent",true,false) as BombComponentNorm
		if bomb==null:
			return false
		bomb.bomb_value=int(base.native_damage)
		bomb.damage_resolver=RiftBaseBlast.resolve.bind(bomb,int(base.blast_radius))
	if base.has("freeze_seconds"):
		var ice: BombComponentIce=plant.find_child("BombComponent",true,false) as BombComponentIce
		if ice==null or not ice.configure_fixed_freeze(float(base.freeze_seconds)):
			return false
	if base.has("utility"):
		return _configure_utility(plant,base.utility,program,uid)
	return true

## [param plant] 真实功能植物；[param rule] 固有规则；[param program] 本场权威；[param uid] 战斗身份。
static func _configure_utility(plant: Plant000Base,rule: Dictionary,program: RiftAffixProgram,uid: String) -> bool:
	match str(rule.kind):
		"sun":
			var producer: CreateSunComponent=plant.get_node_or_null("CreateSunComponent") as CreateSunComponent
			if producer==null:
				return false
			producer.create_time_range_first=Vector2.ONE*float(rule.interval)
			producer.create_time_range_other=producer.create_time_range_first
			producer.sun_value=int(rule.value)
			producer.num_create_sun=1
			producer.production_sink=program.support.credit_sun.bind(uid,int(rule.cap))
			if plant is Plant010SunShroom:
				plant.time_grow=float(rule.maturity)
				plant.mini_sun_value=int(rule.value)
				plant.norm_sun_value=int(rule.mature_value)
		"torch":
			if not plant is Plant023TorchWood:
				return false
			plant.payload_modifier=program.support.torch_pass.bind(uid,float(rule.fraction))
		"heal","area_guard":
			if not plant.get_node_or_null("HpComponent") is HpComponentPlant:
				return false
	return true

## [param snapshot] 当前卡；[param original] 原生条件。紫卡作为独立基座，不要求额外前身。
static func placement(snapshot: Dictionary,original: ResourcePlantCondition) -> ResourcePlantCondition:
	if original==null:
		return null
	var condition: ResourcePlantCondition=original.duplicate() as ResourcePlantCondition
	condition.is_purple_card=false
	if int(snapshot.species)==44:
		condition.plant_condition=30 # 香蒲可独立占草地、承托地或水面，不需要另一个未注册基座。
	return condition

## [param build] 战前永久账本；经济基座收益上限与实际战斗收入使用相同目录。
static func income_bound(build: RiftBuildState) -> int:
	var total: int=0
	for uid: String in build.base_ids():
		var rule: Dictionary=build.snapshot(uid).get("utility",{})
		if rule.get("kind","")=="sun":
			total+=int(rule.cap)
	return total
