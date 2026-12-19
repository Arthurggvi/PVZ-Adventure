## 单个物种及内生子体的威胁拆分/难度投影。预算估计不反写战斗属性。
extends RefCounted
class_name RiftEnemyThreatValue

## [param catalog] 权威评分目录，[param id] 物种，[param tier] 等阶，[param form] 出生形态，
## [param trials] 实际冻结生命及试炼投影。返回本体、预付子体总分及子体数量；非法为空。
static func project(catalog: RiftEnemyThreatCatalog,id: int,tier: String,form: String,trials: RiftTrialProjection) -> Dictionary:
	return _project(catalog,id,tier,form,trials,{}) if catalog!=null else {}

## [param catalog] 权威目录，[param id] 物种，[param tier] 等阶，[param form] 形态，
## [param trials] 当前投影，[param ancestry] 递归路径；同物种跨低阶召唤允许，同身份环拒绝。
static func _project(catalog: RiftEnemyThreatCatalog,id: int,tier: String,form: String,trials: RiftTrialProjection,ancestry: Dictionary) -> Dictionary:
	var key: String="%d:%s:%s"%[id,tier,form] # 有限配方递归身份。
	var total: int=catalog.reference_score(id,tier,form)
	if total<0 or ancestry.has(key):
		return {}
	var path: Dictionary=ancestry.duplicate() # 兄弟子体不共享路径。
	path[key]=true
	var entry: Dictionary=catalog.variant_for(catalog.definition(id),form)
	var index: int=RiftEnemyThreatCatalog.TIERS.find(tier)
	var body_factor: float=trials.body_factor if trials!=null else 1.0
	var armor_factor: float=trials.armor_factor if trials!=null else 1.0
	if not is_finite(body_factor) or not is_finite(armor_factor) or body_factor<=0.0 or armor_factor<=0.0:
		return {}
	var prepaid_reference: int=0 # 从上一轮批准总分中分离已计价子体。
	var prepaid: int=0 # 难度投影后的真实预算估计。
	var descendants: int=0 # 包含全部已预付嵌套子体，用于数量与阵亡机会估计。
	var repeat_options: Dictionary={} # 自身和所有已预付子代的额外召唤类型。
	if _repeatable(entry,index):
		var recipe: Dictionary=entry.repeat # 本物种可持续生成的子代。
		var repeat_tier: String=tier if recipe.tier=="same" else recipe.tier
		var repeat_form: String=recipe.get("form","")
		repeat_options[_identity(int(recipe.species),repeat_tier,repeat_form)]={"species":int(recipe.species),"tier":repeat_tier,"form":repeat_form}
	var deaths: int=0 if bool(entry.get("replaces_self",false)) else 1 # 石像/雪橇换体不是额外阵亡。
	var predeath: int=0 # 宿主存活时已可能生成的友军死亡机会。
	for recipe: Dictionary in entry.get("children",[]): # 原生首批预付配方。
		var child_tier: String=tier if recipe.tier=="same" else recipe.tier
		var child_form: String=recipe.get("form","")
		var child_id: int=int(recipe.species)
		var nominal: int=int(recipe.counts[index])
		var actual: int=nominal
		if recipe.has("loss_step"):
			# 融合体每700点实际本体损血派生；参考满血不含治疗反复损血。
			var health: int=AdventureZombieTierCatalog.scaled(int(entry.body_basis),float(AdventureZombieTierCatalog.get_tier(StringName(tier)).hp))
			nominal+=floori(float(health)/int(recipe.loss_step))
			if float(health)*body_factor>PlantCardInstance.MAX_JSON_INTEGER:
				return {}
			actual+=floori(float(AdventureZombieTierCatalog.scaled(health,body_factor))/int(recipe.loss_step))
		if nominal==0 and actual==0:
			continue
		var reference: int=catalog.reference_score(child_id,child_tier,child_form)
		var projected: Dictionary=_project(catalog,child_id,child_tier,child_form,trials,path)
		if reference<0 or projected.is_empty():
			return {}
		if float(nominal)*reference>PlantCardInstance.MAX_JSON_INTEGER-prepaid_reference:
			return {}
		prepaid_reference+=nominal*reference
		var child_cost: int=with_trial(catalog,projected,child_id,child_form,trials) # 子体亦受同一试炼影响。
		if child_cost<0 or float(actual)*child_cost>PlantCardInstance.MAX_JSON_INTEGER-prepaid:
			return {}
		prepaid+=actual*child_cost
		descendants+=actual*(1+int(projected.descendants))
		deaths+=actual*int(projected.death_opportunities)
		if not bool(recipe.get("after_exit",false)):
			predeath+=actual*int(projected.death_opportunities) # 死后分裂/换体不反哺已经离场的母体。
		if actual>0:
			repeat_options.merge(projected.repeat_options,true)
	var own: int=total-prepaid_reference # 宿主必须保有正分，不重复计入已付子体。
	if own<=0:
		return {}
	# 生命难度按基础本体/装备血池占比投影，固定石壳独立；这是威胁估计而非DPS测算。
	var factor: float=1.0 if bool(entry.get("fixed_host",false)) else (float(entry.body_basis)*body_factor+float(entry.armor_basis)*armor_factor)/float(int(entry.body_basis)+int(entry.armor_basis))
	var offense: float=1.0 # 全局机动/普通啃咬的边际威胁估计，不是血量。
	if trials!=null:
		offense+=0.5*(trials.theme_effects.factor("move_factor")-1.0)
		if id in RiftEnemySpawnTraits.BITE_SPECIES:
			offense+=0.4*(trials.theme_effects.factor("bite_factor")-1.0)
	var value: float=own*factor*offense
	if not is_finite(value) or value>float(PlantCardInstance.MAX_JSON_INTEGER) or prepaid<0 or prepaid>PlantCardInstance.MAX_JSON_INTEGER:
		return {}
	var host: int=maxi(1,roundi(value))
	return {"host":host,"prepaid":prepaid,"reference":total,"descendants":descendants,"death_opportunities":deaths,"predeath_opportunities":predeath,"open_ended":not repeat_options.is_empty(),"repeat_options":repeat_options}

## [param entry] 当前物种定义，[param index] 0起始等阶；原生持续召唤是否已经开启。
static func _repeatable(entry: Dictionary,index: int) -> bool:
	return entry.has("repeat") and index+1>=int(entry.repeat.from_tier)

## [param catalog] 目录，[param parts] 已计算宿主，[param id] 子体物种，[param form] 子体形态，[param trials] 当前试炼。
## 子体总分加上自身试炼爆破一次；不重新计入其已经投影的后代。
static func with_trial(catalog: RiftEnemyThreatCatalog,parts: Dictionary,id: int,form: String,trials: RiftTrialProjection) -> int:
	var damage: int=trial_damage(catalog,id,form,trials)
	var score: int=int(parts.host)+int(parts.prepaid)
	if damage>0:
		var result: Dictionary=catalog.affix_cost({"death_blast":damage},{"host":parts.host})
		if result.is_empty():
			return -1
		score+=int(result.total)
	return score

## [param catalog] 目录，[param id] 物种，[param form] 形态，[param trials] 当前试炼；低威胁条件按一阶固有分判断。
static func trial_damage(catalog: RiftEnemyThreatCatalog,id: int,form: String,trials: RiftTrialProjection) -> int:
	return trials.death_damage(catalog.reference_score(id,"base",form)) if trials!=null else 0

## [param id] 子体物种，[param tier] 等阶，[param form] 形态；稳定的预算类型身份。
static func _identity(id: int,tier: String,form: String) -> String:
	return "%d:%s:%s"%[id,tier,form]

## [param catalog] 目录，[param parts] 已拆分的本体/预付子代账单，[param raw] 额外预估子代声明，
## [param trials] 当前投影。只接受原生可追加的子代类型；可明确预留0，不生成实际角色。
static func extra_reserve(catalog: RiftEnemyThreatCatalog,parts: Dictionary,raw: Variant,trials: RiftTrialProjection) -> Dictionary:
	if not raw is Array:
		return {}
	var options: Dictionary=parts.repeat_options # 母体及其内生后代所有可重复生成类型。
	var seen: Dictionary={} # 每种额外子代只声明一次。
	var total: int=0 # 附加威胁成本。
	var count_total: int=0 # 额外预估子代及其内生后代。
	var deaths: int=0 # 额外预估真实死亡机会。
	var open_ended: bool=false # 额外生成的子代是否还有持续召唤。
	for spec: Variant in raw: # 每项明确数量和形态。
		if not spec is Dictionary or not PlantCardInstance.is_positive_integer(spec.get("species")) or not spec.get("tier") is String or not spec.get("form","") is String or not PlantCardInstance.is_nonnegative_integer(spec.get("count")) or int(spec.count)>10000:
			return {}
		var id: int=int(spec.species) # 子体注册身份。
		var tier: String=spec.tier # 实际可生等阶。
		var form: String=spec.get("form","") # 实际可生形态。
		var key: String=_identity(id,tier,form) # 同一类型不可重复预留。
		if not options.has(key) or seen.has(key):
			return {}
		seen[key]=true
		var amount: int=int(spec.count) # 作者声明的预计额外次数。
		if amount==0:
			continue
		var child: Dictionary=project(catalog,id,tier,form,trials) # 复用统一子体评分。
		if child.is_empty():
			return {}
		var score: int=with_trial(catalog,child,id,form,trials)
		if score<0 or float(amount)*score>PlantCardInstance.MAX_JSON_INTEGER-total:
			return {}
		total+=amount*score
		count_total+=amount*(1+int(child.descendants))
		deaths+=amount*int(child.death_opportunities)
		open_ended=open_ended or bool(child.open_ended)
	return {"score":total,"count":count_total,"deaths":deaths,"complete":seen.size()==options.size() and not open_ended,"open_ended":open_ended}
