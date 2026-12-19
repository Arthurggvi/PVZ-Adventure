## 层循环内容契约。仅承载作者确认后的内容；当前由显式开发模板注入。
extends Resource
class_name RiftCycleRules

## 已明确的三层一轮、每次五个试炼候选。
const FLOORS_PER_CYCLE: int = 3
const TRIAL_CHOICES: int = 5
## 首个主题、主题 ID -> stage/label/room_ids/native_boss/fallback_bosses。
@export var initial_theme: String = ""
@export var themes: Dictionary = {}
## Boss ID -> 独立 BossEncounterDefinition 路径、固定援军遭遇及经验。
@export var bosses: Dictionary = {}
## 试炼 ID -> 标签及已实现的出生修正机制。
@export var trials: Dictionary = {}
## 必须明确三层边界顺序、跨层重复和主题选项数量。
@export var boss_floor_trial_order: String = ""
@export var trial_repeat_policy: String = ""
@export var theme_choice_count: int = 0
## 可选正式主题政策；旧开发内容沿用原候选。
@export var theme_catalog: RiftThemeCatalog
## 仅供结算候选验证；开发模板绝不向玩家档案发正式奖励。
@export var payout_bands: Array[Dictionary] = []

## [param rooms] 为已有房间目录。只校验元数据，不加载全部主题或 Boss 场景。
func is_valid(rooms: Dictionary,generated_bosses: bool=false,generated_rooms: bool=false) -> bool:
	if not themes.has(initial_theme) or trials.size() < TRIAL_CHOICES or theme_choice_count < 1 or theme_choice_count >= themes.size():
		return false
	if boss_floor_trial_order not in ["after_boss_only", "before_and_after"] or not trial_repeat_policy in ["repeat_across_floors","unique_per_cycle"]:
		return false
	if trial_repeat_policy=="unique_per_cycle" and (trials.size()<8 or boss_floor_trial_order!="after_boss_only"):
		return false
	for id: String in bosses: # 每个 Boss 必须是已有遭遇资源，而非自建战斗实现。
		var entry: Dictionary = bosses[id] # Boss 内容声明。
		if not entry.get("config") is String or not ResourceLoader.exists(entry.config,"Resource") or not PlantCardInstance.is_nonnegative_integer(entry.get("xp")):
			return false
		if generated_bosses:
			if entry.has("encounter"):
				return false
		elif not entry.get("encounter") is String or not ResourceLoader.exists(entry.encounter,"Resource"):
			return false
	for id: String in themes: # 主题必须显式提供本地或兼容替换 Boss。
		var theme: Dictionary = themes[id] # 只含路径与稳定身份。
		if not PlantCardInstance.is_positive_integer(theme.get("stage")) or not AdventureStageRegistry.STAGES.has(int(theme.stage)):
			return false
		if generated_rooms:
			var lanes: Variant=theme.get("generation_lanes") # 只启用已知连续陆地攻防行。
			if not lanes is Array or lanes.size()<3:
				return false
			var used: Dictionary={}
			for lane: Variant in lanes:
				if not PlantCardInstance.is_nonnegative_integer(lane) or int(lane)>=6 or used.has(int(lane)):
					return false
				used[int(lane)]=true
		var native: String = str(theme.get("native_boss", "")) # 有本地 Boss 时不抽替换池。
		var fallback: Variant = theme.get("fallback_bosses", []) # 无本地 Boss 的兼容池。
		if not fallback is Array or (native.is_empty() and fallback.is_empty()) or (not native.is_empty() and not bosses.has(native)):
			return false
		for boss: Variant in fallback: # 不假设任意 Boss 都能在任意棋盘运行。
			if not boss is String or not bosses.has(boss):
				return false
		var count: int = 0 # 偶数节点至少三个不同战斗房间。
		var seen: Dictionary = {} # 禁止重复房间引用。
		if theme.has("room_ids") and not theme.room_ids is Array:
			return false
		for room_id: Variant in room_ids(id, rooms): # 主题可引用公共或专属房间定义。
			if not room_id is String or not rooms.has(room_id) or seen.has(room_id):
				return false
			seen[room_id] = true
			if (str(rooms[room_id].kind)=="combat" if generated_rooms else RiftRunRules.is_combat(str(rooms[room_id].kind))):
				count += 1 # 生成模式首层禁用精英，普通战斗自身必须够三选。
		if count < RiftRunRules.CHOICES:
			return false
	for id: String in trials: # 只接纳已实现的机制字段。
		if not RiftTrialProjection.valid_definition(trials[id]) or (trials[id].has("theme") and not themes.has(trials[id].theme)):
			return false
	return RiftPayoutPlan.valid_bands(payout_bands)

## [param theme_id] 当前主题；[param rooms] 公共目录；未显式限制时复用公共池。
func room_ids(theme_id: String, rooms: Dictionary) -> Array:
	return themes.get(theme_id, {}).get("room_ids", rooms.keys())

## [param theme_id] 当前主题；[param id] 选中的普通房间；[param rooms] 公共目录。
func room_for(theme_id: String, id: String, rooms: Dictionary) -> Dictionary:
	if not themes.has(theme_id) or not id in room_ids(theme_id, rooms):
		return {}
	var result: Dictionary = rooms[id].duplicate(true) # 战场主题与遭遇内容分离。
	if RiftRunRules.is_combat(str(result.kind)):
		result.stage = int(themes[theme_id].stage)
	return result

## [param theme_id] 当前主题；[param boss_id] 已冻结的 Boss 选择。
func boss_room(theme_id: String, boss_id: String) -> Dictionary:
	if not themes.has(theme_id) or not bosses.has(boss_id):
		return {}
	var result: Dictionary = bosses[boss_id].duplicate(true) # 固定 Boss 与援军。
	result["kind"] = "boss"
	result["stage"] = int(themes[theme_id].stage)
	return result

## [param seed_value]、[param floor_index] 决定无本地 Boss 主题的独立抽取。
func boss_for(theme_id: String, seed_value: int, floor_index: int) -> String:
	var theme: Dictionary = themes.get(theme_id, {}) # 当前兼容池。
	var native: String = str(theme.get("native_boss", "")) # 本地优先。
	if not native.is_empty():
		return native
	var pool: Array = theme.get("fallback_bosses", []).duplicate() # 不改资源。
	pool.sort()
	if pool.is_empty():
		return ""
	var rng: RandomNumberGenerator = RiftRandom.stream(seed_value, "boss:%d:%s" % [floor_index, theme_id]) # Boss 独立随机流。
	return str(pool[rng.randi_range(0, pool.size() - 1)])

## [param seed_value]、[param floor_index]、[param context] 固定一次五选试炼。
func trial_offers(seed_value: int,floor_index: int,context: String,history: Array=[],theme: String="") -> Array[String]:
	var pool: Array=trials.keys() # 同批已选不改变原候选；此前本周期已选身份剔除。
	if trial_repeat_policy=="unique_per_cycle":
		var first: int=floor_index-(floor_index-1)%FLOORS_PER_CYCLE
		for record: Dictionary in history:
			if int(record.floor)>=first and int(record.floor)<floor_index:
				pool.erase(record.id)
	if theme_catalog!=null:
		return RiftThemeTrialOffers.draw(self,seed_value,floor_index,context,pool,history,theme)
	return RiftOfferGenerator.unique_ids(seed_value,"trial:%d:%s"%[floor_index,context],pool,TRIAL_CHOICES)

## [param id] 稳定试炼身份，[param floor_index] 取得层。每次历史选择按取得时刻冻结数值。
func trial_definition(id: String,floor_index: int) -> Dictionary:
	var result: Dictionary=trials[id].duplicate(true) # 不修改权威资源。
	if result.has("death_damage_by_cycle"):
		var values: Array=result.death_damage_by_cycle
		var index: int=mini(values.size()-1,maxi(0,(floor_index-1)/FLOORS_PER_CYCLE))
		result["death_damage"]=int(values[index])
		result["label"]=str(result.label)+" · 死亡爆破%d伤害"%int(result.death_damage)
		result.erase("death_damage_by_cycle")
	if result.has("grant") and result.grant.has("by_cycle"):
		var values: Array=result.grant.by_cycle
		result.grant.value=int(values[mini(values.size()-1,maxi(0,(floor_index-1)/3))])
		result.grant.erase("by_cycle")
		result.label=str(result.label)+" · 爆破%d伤害"%int(result.grant.value)
	return result

## [param theme_id] 排除当前主题；[param seed_value] 与 [param floor_index] 固定下轮主题候选。
func theme_offers(theme_id: String,seed_value: int,floor_index: int,history: Array=[]) -> Array[String]:
	if theme_catalog!=null:
		return theme_catalog.offers(theme_id,seed_value,floor_index,history,theme_choice_count)
	var pool: Array = themes.keys() # 新主题必须不同于当前主题。
	pool.erase(theme_id)
	return RiftOfferGenerator.unique_ids(seed_value, "theme:%d" % floor_index, pool, theme_choice_count)
