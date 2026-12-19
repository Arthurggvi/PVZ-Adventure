## 独立敌军曲线。参考预算不含已选试炼；固定开局与后续档位均由资源提供。
extends Resource
class_name RiftEncounterCurve

## 每层基准预算、单位数量、等阶先验、词条概率与单体上限。
@export var floors: Array[Dictionary]=[]
## 首层十个确定物种序列；路线只变化出场位置与时间。
@export var opening: Array[Dictionary]=[]
## 13层起保留独立延伸模板。
@export var tail: Dictionary={}
@export var tail_per_floor: float=1.10
@export var tail_per_cycle: float=1.12
## 物种解锁层；特殊位置及不适用主题的物种不自动进入生成池。
@export var species_first_floor: Dictionary={}
## 允许初期使用的低复杂度固定词条。
@export var early_affixes: Array[String]=[]
## 生成收敛标准；不足目标的明确容差。
@export var min_fill: float=0.80
## 单路预算比例；第一层固定教学阵容不受此限制。
@export var lane_fraction: float=0.65

## [param catalog] 权威评分及实际机制目录；只检查数据。
func is_valid(catalog: RiftBuildCatalog) -> bool:
	if floors.size()!=12 or opening.size()!=10 or not _valid_band(tail) or not is_finite(tail_per_floor) or not is_finite(tail_per_cycle) or tail_per_floor<1.0 or tail_per_cycle<1.0 or min_fill<=0.0 or min_fill>1.0 or lane_fraction<0.5 or lane_fraction>1.0:
		return false
	for band: Dictionary in floors:
		if not _valid_band(band):
			return false
	for item: Dictionary in opening:
		if not PlantCardInstance.is_positive_integer(item.get("budget")) or not item.get("species") is Array or item.species.is_empty() or item.species.size()>4 or not PlantCardInstance.is_positive_integer(item.get("lanes")):
			return false
		var total: int=0 # 开局阵容预算必须与权威物种分完全一致。
		for id: Variant in item.species:
			if not PlantCardInstance.is_positive_integer(id) or catalog.enemy_threat.reference_score(int(id),"base")<0:
				return false
			total+=catalog.enemy_threat.reference_score(int(id),"base")
		if total!=int(item.budget) or int(item.lanes)>item.species.size():
			return false
	for id: Variant in species_first_floor:
		if not id is String or not id.is_valid_int() or catalog.enemy_threat.definition(int(id)).is_empty() or not PlantCardInstance.is_positive_integer(species_first_floor[id]):
			return false
	for id: String in early_affixes:
		if not catalog.enemy_affixes.definitions.has(id):
			return false
	return species_first_floor.has("1") and not early_affixes.is_empty()

## [param band] 单层规则；合法参数才可进入生成。
func _valid_band(band: Dictionary) -> bool:
	for key: String in ["start","end","min","max","lanes"]:
		if not PlantCardInstance.is_positive_integer(band.get(key)):
			return false
	return int(band.start)<=int(band.end) and int(band.min)<=int(band.max) and int(band.max)<=32 and int(band.lanes)<=6 and RiftRandom.valid_weights(band.get("tiers",[]),5) and PlantCardInstance.is_nonnegative_integer(band.get("affix_percent")) and int(band.affix_percent)<=100 and PlantCardInstance.is_nonnegative_integer(band.get("max_affixes")) and int(band.max_affixes)<=3 and float(band.get("elite_factor",0))>=1.0

## [param floor_index] 真实楼层。13层以后采用同一预算与基础生命的独立延伸；上限沿现有投影接口。
func scale_for(floor_index: int) -> float:
	var steps: int=maxi(0,floor_index-13) # 13层为首个延伸基点。
	return minf(1000.0,pow(tail_per_floor,steps)*pow(tail_per_cycle,steps/3))

## [param floor_index]、[param room]、[param elite] 当前遭遇进度。
func spec(floor_index: int,room: int,elite: bool) -> Dictionary:
	var band: Dictionary=(floors[floor_index-1] if floor_index<=floors.size() else tail).duplicate(true)
	var scale: float=scale_for(floor_index) # 只在延伸段作用。
	band["scale"]=scale
	band["window_entries"]=mini(int(band.max),maxi(4,ceili(float(band.max)*0.75))) # 20秒计划出场密度上限。
	band["budget"]=int(opening[room-1].budget) if floor_index==1 else roundi(lerpf(float(band.start),float(band.end),clampf(float(room-1)/9.0,0.0,1.0))*scale*(float(band.elite_factor) if elite else 1.0))
	return band

## [param band] 已计算当前房间预算，[param lane_budget_bonus] 紧凑候选的额外单行预算比例。
## 返回试炼前生成上限。单行威胁至多占整场预算，整场与出场密度上限由房间规格决定。
func budget_limits(band: Dictionary, lane_budget_bonus: float = 0.0) -> RiftDifficultyProfile:
	var result := RiftDifficultyProfile.new() # 复用权威威胁账单的约束配置。
	var lane_share: float = minf(1.0, lane_fraction + lane_budget_bonus) # 当前候选允许单行占用的总预算比例。
	result.max_encounter_threat = int(band.budget)
	result.max_lane_threat = floori(float(band.budget) * lane_share)
	result.max_window_entries = int(band.window_entries)
	return result
