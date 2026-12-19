## 整场威胁账单；按既定阵容评估，不读取玩家构筑、不生成角色、不修改战斗属性。
extends RefCounted
class_name RiftEnemyThreatReport

## 默认预测重叠窗口（战斗秒）；不是实际存活时间或回合。
const DEFAULT_WINDOW: float=20.0
## 逻辑邻接半径，与现有军团、治疗和指挥官范围一致。
const NEAR_RADIUS: float=2.0

## [param catalog] 权威评分，[param mechanics] 机制目录，[param entries] 遭遇记录，[param trials] 冻结试炼，[param window] 出场窗口秒。
## 返回单项账单、总分及分行/窗口压力；非法为空。
static func evaluate(catalog: RiftEnemyThreatCatalog,mechanics: RiftEnemyAffixCatalog,entries: Array[Dictionary],trials: RiftTrialProjection=null,window: float=DEFAULT_WINDOW) -> Dictionary:
	if catalog==null or mechanics==null or not is_finite(window) or window<=0.0:
		return {}
	var rows: Array[Dictionary]=[] # 与原遭遇数组一一对应。
	var previous: float=-1.0 # 同秒允许多只出场。
	for entry: Dictionary in entries: # 全部根实体先确定，再评估相互作用。
		var row: Dictionary=_prepare(catalog,mechanics,entry,trials)
		if row.is_empty() or float(row.time)<previous:
			return {}
		previous=float(row.time)
		rows.append(row)
	var total: int=0 # 全场仅加每个根账单一次。
	var per_lane: Dictionary={} # 单行预计压力，独立于全场总分。
	var open_ended: int=0 # 可能持续召唤的根记录。
	var unreserved: int=0 # 未完整声明额外召唤预算的根记录。
	var uncertain: int=0 # 原生特殊入场位置未确定。
	for index: int in rows.size(): # 每个宿主读取同一个完整阵容上下文。
		var row: Dictionary=rows[index]
		var context: Dictionary=_context(rows,index,window)
		context["split_child_score"]=row.split_child_score
		var affix: Dictionary=catalog.affix_cost(row.rules,context)
		if affix.is_empty():
			return {}
		row["affix"]=affix.affix
		row["affix_items"]=affix.items
		row["synergy"]=affix.synergy
		row["premiums"]=affix.premiums
		row["context"]=context
		row["total"]=int(row.host)+int(row.prepaid)+int(row.extra)+int(affix.total)
		total+=int(row.total)
		if total>PlantCardInstance.MAX_JSON_INTEGER:
			return {}
		open_ended+=int(row.open_ended)
		unreserved+=int(not row.reserves_complete)
		uncertain+=int(row.uncertain_position and not row.fixed_lane)
		# 多行载具在影响行分别计压，但不会增加全场总分。
		for lane: int in range(maxi(0,int(row.lane)-int(row.lane_radius)),int(row.lane)+int(row.lane_radius)+1):
			per_lane[lane]=int(per_lane.get(lane,0))+int(row.total)
	var peak: Dictionary=_peak(rows,window)
	return {"rows":rows,"total":total,"lane_totals":per_lane,"peak_window_score":peak.score,"peak_window_entries":peak.entries,"window":window,"open_ended_count":open_ended,"unreserved_count":unreserved,"uncertain_positions":uncertain}

## [param catalog] 评分目录，[param mechanics] 机制目录，[param entry] 记录，[param trials] 本场试炼。冻结价格、预计子体和空间元数据。
static func _prepare(catalog: RiftEnemyThreatCatalog,mechanics: RiftEnemyAffixCatalog,entry: Dictionary,trials: RiftTrialProjection) -> Dictionary:
	if not PlantCardInstance.is_positive_integer(entry.get("species")) or not PlantCardInstance.is_nonnegative_integer(entry.get("lane")) or not entry.get("tier","base") is String or not entry.get("armor_form","") is String:
		return {}
	var id: int=int(entry.species) # 原生注册物种。
	var tier: String=entry.get("tier","base") # 原生等阶。
	var form: String=entry.get("armor_form","") # 空火箭形态保守按最高分；实际入场前冻结。
	if (id!=int(CharacterRegistry.ZombieType.Z042RocketZombie) and not form.is_empty()) or (not form.is_empty() and not RiftEnemySpawnTraits.ROCKET_FORMS.has(form)):
		return {}
	var time: Variant=entry.get("time") # 相对开战的秒数。
	var offset: Variant=entry.get("offset") # 相对最后列的逻辑位置。
	if not (time is int or time is float) or not is_finite(time) or float(time)<0.0 or not (offset is int or offset is float) or not is_finite(offset) or float(offset)!=floorf(float(offset)) or int(offset)<-2 or int(offset)>2:
		return {}
	var parts: Dictionary=RiftEnemyThreatValue.project(catalog,id,tier,form,trials)
	var rules: Variant=mechanics.resolve(entry.get("affixes",[]))
	if parts.is_empty() or rules==null or not RiftThemeTrialEffects.merge(entry,rules) or not RiftEnemySpawnTraits.compatible(id,rules):
		return {}
	var reserve: Dictionary=RiftEnemyThreatValue.extra_reserve(catalog,parts,entry.get("reinforcements",[]),trials)
	if reserve.is_empty():
		return {}
	var trial_damage: int=RiftEnemyThreatValue.trial_damage(catalog,id,form,trials) # 与实际出生条件同源。
	if trial_damage>0:
		rules["death_blast"]=int(rules.get("death_blast",0))+trial_damage
	var split_count: int=int(rules.get("death_spawn",0))
	var split_child_score: int=0 # 分裂分包含子体，不再重复列入预付/额外。
	if split_count>0:
		var child: Dictionary=RiftEnemyThreatValue.project(catalog,1,"base","",trials)
		if child.is_empty():
			return {}
		split_child_score=RiftEnemyThreatValue.with_trial(catalog,child,1,"",trials)
		if split_child_score<0:
			return {}
	var definition: Dictionary=catalog.definition(id)
	return {"species":id,"tier":tier,"armor_form":form,"time":float(time),"lane":int(entry.lane),"offset":int(offset)-int(rules.get("entry_shift",0)),"host":parts.host,"prepaid":parts.prepaid,"reference":parts.reference,"extra":reserve.score,"rules":rules,"trial_damage":trial_damage,"split_child_score":split_child_score,"death_opportunities":int(parts.death_opportunities)+int(reserve.deaths)+split_count,"own_predeath":int(parts.predeath_opportunities)+int(reserve.deaths),"open_ended":parts.open_ended or reserve.open_ended,"reserves_complete":reserve.complete,"fixed_lane":bool(entry.get("fixed_lane",false)) and id in RiftEnemySpawnTraits.FIXED_LANE_SPECIAL,"uncertain_position":bool(definition.get("uncertain_position",false)),"lane_radius":int(definition.get("lane_radius",0))}

## [param rows] 完整阵容，[param index] 当前宿主，[param window] 预测重叠秒。
## 阵亡机会计此前一个窗口及后续所有其他记录（含子代）；不计自己死后生成的单位。
## 光环仅计时间重叠、逻辑两格内根实体本体分；未知位置保守按可能相邻。
static func _context(rows: Array[Dictionary],index: int,window: float) -> Dictionary:
	var own: Dictionary=rows[index]
	var deaths: int=int(own.own_predeath) # 自身生前召唤的潜在友军死亡；不含自身死后子体。
	var nearby: int=0 # 预计邻居数。
	var nearby_score: int=0 # 邻居本体分之和。
	for other_index: int in rows.size():
		if other_index==index:
			continue
		var other: Dictionary=rows[other_index]
		if float(other.time)>=float(own.time)-window:
			deaths+=int(other.death_opportunities)
		if absf(float(other.time)-float(own.time))>window:
			continue
		var dy: float=float(other.lane)-float(own.lane)
		var dx: float=float(other.offset)-float(own.offset)
		if bool(own.uncertain_position) or bool(other.uncertain_position) or dx*dx+dy*dy<=NEAR_RADIUS*NEAR_RADIUS:
			nearby+=1
			nearby_score+=int(other.host)
	return {"host":own.host,"deaths":deaths,"nearby_count":nearby,"nearby_score":nearby_score}

## [param rows] 已按时间排序的根记录，[param window] 战斗秒；只统计计划出场密度，不推定实际存活。
static func _peak(rows: Array[Dictionary],window: float) -> Dictionary:
	var left: int=0 # 滑动窗口左端。
	var sum_score: int=0 # 窗口内总分。
	var peak_score: int=0 # 最大计划出场分。
	var peak_entries: int=0 # 最大计划出场记录数。
	for right: int in rows.size():
		sum_score+=int(rows[right].total)
		while float(rows[right].time)-float(rows[left].time)>window:
			sum_score-=int(rows[left].total)
			left+=1
		peak_score=maxi(peak_score,sum_score)
		peak_entries=maxi(peak_entries,right-left+1)
	return {"score":peak_score,"entries":peak_entries}
