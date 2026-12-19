## 从权威评分与主题物种先验编译合法敌人；不加载角色或改写实际技能。
extends RefCounted
class_name RiftEnemyCandidatePool

## [param curve] 基础生成规则，[param catalog] 评分目录，[param floor_index] 层，[param band] 本房规则，[param nominal] 不含历史试炼的基础投影。
static func compile(curve: RiftEncounterCurve,catalog: RiftEnemyThreatCatalog,floor_index: int,band: Dictionary,nominal: RiftTrialProjection) -> Array[Dictionary]:
	var result: Array[Dictionary]=[] # 物种、等阶及实际出生形态的合法组合。
	var theme: Dictionary=band.get("theme",{})
	var ids: Array=RiftThemeRoster.ids(curve,theme,floor_index)
	for key: String in ids:
		var id: int=int(key)
		if not RiftThemeRoster.eligible(id,curve,theme,floor_index):
			continue
		if bool(catalog.definition(id).get("uncertain_position",false)) and (theme.is_empty() or not id in RiftEnemySpawnTraits.FIXED_LANE_SPECIAL):
			continue
		for tier_index: int in 5:
			if int(band.tiers[tier_index])<=0:
				continue
			var tier: String=RiftEnemyThreatCatalog.TIERS[tier_index]
			var forms: Array=[""] if id!=42 or theme.is_empty() else RiftEnemySpawnTraits.ROCKET_FORMS
			for form: String in forms: # 火箭僵尸先确定防具再参与预算。
				var option: Dictionary=_option(catalog,id,tier,tier_index,form,nominal)
				if not option.is_empty():
					option["global_open"]=RiftThemeRoster.global_open(curve,id,floor_index)
					option["featured_open"]=RiftThemeRoster.featured_open(theme,id,floor_index)
					result.append(option)
	return result

## [param catalog] 统一评分，[param id] 原生物种，[param tier] 等阶，[param tier_index] 等阶索引，[param form] 出生形态，[param nominal] 基础难度。
static func _option(catalog: RiftEnemyThreatCatalog,id: int,tier: String,tier_index: int,form: String,nominal: RiftTrialProjection) -> Dictionary:
	var parts: Dictionary=RiftEnemyThreatValue.project(catalog,id,tier,form,nominal)
	if parts.is_empty():
		return {}
	var reserves: Array[Dictionary]=[] # 原生持续召唤预估，不是实际数量硬上限。
	for option: Dictionary in parts.repeat_options.values():
		var record: Dictionary=option.duplicate(true)
		record["count"]=2
		reserves.append(record)
	var extra: Dictionary=RiftEnemyThreatValue.extra_reserve(catalog,parts,reserves,nominal)
	if extra.is_empty() or not bool(extra.complete):
		return {}
	return {"species":id,"tier":tier,"tier_index":tier_index,"cost":int(parts.host)+int(parts.prepaid)+int(extra.score),"reinforcements":reserves,"armor_form":form}

## [param choices] 可负担组合，[param target] 期望单体成本，[param weights] 等阶先验，[param rng] 本房随机，[param theme] 特色物种先验。
static func choose(choices: Array[Dictionary],target: float,weights: Array,rng: RandomNumberGenerator,theme: Dictionary={}) -> Dictionary:
	if choices.is_empty():
		return {}
	var featured: bool=not theme.is_empty() and rng.randi_range(1,100)<=int(theme.featured_percent)
	if not theme.is_empty():
		var local: Array[Dictionary]=[] # 两个来源各自保留独立解锁资格。
		var common: Array[Dictionary]=[]
		for choice: Dictionary in choices:
			if bool(choice.featured_open):
				local.append(choice)
			if bool(choice.global_open):
				common.append(choice)
		if featured and local.is_empty():
			featured=false
		elif not featured and common.is_empty():
			featured=true
		choices=local if featured else common
		if choices.is_empty():
			return {}
	var buckets: Array=[[],[],[],[],[]] # 先抽等阶，避免某阶候选数量改变先验。
	for option: Dictionary in choices:
		buckets[int(option.tier_index)].append(option)
	var tiers: Array[int]=[]
	for index: int in buckets.size():
		tiers.append(int(weights[index]) if not buckets[index].is_empty() else 0)
	var index: int=RiftRandom.weighted_index(tiers,rng)
	if index<0:
		return {}
	var candidates: Array=buckets[index]
	if theme.is_empty(): # 保持旧开发内容随机路径。
		var prices: Array[int]=[]
		for option: Dictionary in candidates:
			prices.append(maxi(1,roundi(100.0*_fit(option,target))))
		return candidates[RiftRandom.weighted_index(prices,rng)]
	var groups: Dictionary={} # 每个物种只占一次身份权重，不因防具形态增加权重。
	for option: Dictionary in candidates:
		if not groups.has(option.species):
			groups[option.species]=[]
		groups[option.species].append(option)
	var ids: Array=groups.keys()
	var prices: Array[int]=[]
	for id: int in ids:
		var forms: Array=groups[id]
		var mean_fit: float=0.0
		for form: Dictionary in forms:
			mean_fit+=_fit(form,target)/forms.size()
		var weight: float=float(theme.weights.get(str(id),1)) if featured else 1.0
		prices.append(maxi(1,roundi(100.0*weight*mean_fit)))
	var forms: Array=groups[ids[RiftRandom.weighted_index(prices,rng)]]
	return forms[0] if forms.size()==1 else forms[rng.randi_range(0,forms.size()-1)]

## [param option] 已计价的真实组合，[param target] 余下平均预算。
static func _fit(option: Dictionary,target: float) -> float:
	return 1.0/(1.0+absf(float(option.cost)-target)/maxf(1.0,target)*4.0)
