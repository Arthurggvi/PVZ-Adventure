## 光！在随机的敌方落点降下圣光，并给实际覆盖格中的双方单位施加状态。
extends CharacterSkillEffect

## 与光能转换共用演出生命周期和接触帧。
const Visual = preload("res://scripts/adventure/skills/sunflower_girl_field_visual.gd")

## 返回 [param rank] 的光束数量、范围与灼烧规则。
func rank_description(rank: int) -> String:
	return "随机锁定最多 %d 个有敌方僵尸的不同格子。圣光使各个 3×3 范围内可受状态的双方单位获得一层光能，并灼烧 %s 秒。开战时进入冷却。" % [
		_beam_count(rank), String.num(_burn_seconds(rank), 2).trim_suffix(".0")]

## 返回 [param rank] 的光束上限与灼烧游戏秒。
func rank_metrics(rank: int) -> Dictionary[String, String]:
	return {"光柱上限": "%d束" % _beam_count(rank),
		"灼烧": "%ss" % String.num(_burn_seconds(rank), 2).trim_suffix(".0")}

## [param context] 仍属可施放阶段时允许随机选取落点。
func can_execute(context: CharacterSkillContext) -> bool:
	return context != null and context.is_active()

## [param context] 负责提供正式敌方位置，[param resolve] 仅在圣光触地且发生有效状态时提交。
func begin(context: CharacterSkillContext, resolve: Callable) -> bool:
	var centers: Array[PlantCell] = _choose_cells(context) # 所有光柱共享接触时刻，各自使用真实落点。
	if centers.is_empty():
		return false
	return Visual.play_impact(context.state_source(), Visual.Motif.HOLY_LIGHT, centers,
		resolve.bind(_apply_light.bind(context, centers)), resolve.bind(Callable()))

## 从 [param context] 的合法敌方占格无放回抽取，多个僵尸挤在同格时只保留一个候选。
static func _choose_cells(context: CharacterSkillContext) -> Array[PlantCell]:
	var candidates: Array[PlantCell] = [] # 存放唯一的在场目标格。
	for target: Character000Base in context.hostile_targets(false): # 只以可受状态的普通敌方僵尸作为锁定锚点。
		if not target.can_receive_negative_effects():
			continue
		var cell: PlantCell = CharacterSkillTargetQuery.grid_target_cell(context.board, target) # 不向盘外、洞口或已掉落平台吸附。
		if cell != null and not candidates.has(cell):
			candidates.append(cell)
	var selected: Array[PlantCell] = [] # 满级最多三束，目标较少时落在实际可用格。
	var random := RandomNumberGenerator.new() # 只为这一轮技能抽取，不借用自然波次随机流。
	for _index: int in mini(_beam_count(context.rank), candidates.size()): # 固定小批次。
		var pick: int = random.randi_range(0, candidates.size() - 1) # 在未选过的格中等概率抽取。
		selected.append(candidates.pop_at(pick))
	return selected

## 在 [param context] 内以 [param centers] 的实际覆盖格结算，同一次施放的重叠光束不重复叠层。
static func _apply_light(context: CharacterSkillContext, centers: Array[PlantCell]) -> bool:
	var covered: Dictionary[PlantCell, bool] = {} # 同一个格在重叠落点下也只查询一次。
	var plants: Dictionary[int, Plant000Base] = {} # 多格植物仅保留真实实体一次。
	for center: PlantCell in centers: # 部分中心失效时只取仍可落地的区域。
		if not is_instance_valid(center):
			continue
		for cell: PlantCell in CharacterSkillTargetQuery.grid_footprint(context.board, center): # 每个中心提供实际 3×3 地块。
			if covered.has(cell):
				continue
			covered[cell] = true
			for plant: Plant000Base in cell.living_plants(): # 保护层、地基和伴生植物按自身免疫结算。
				plants[plant.get_instance_id()] = plant
	if covered.is_empty():
		return false
	var duration: float = _burn_seconds(context.rank) # 仅修改灼烧时长，沿用原生伤害和光能产值。
	var applied: bool = false # 判断本次实际发生的效果，避免空击耗冷却。
	for plant: Plant000Base in plants.values(): # 独立生命池可以同时受同一束光。
		if CharacterSkillTargetQuery.is_valid_unit(context, plant, false):
			applied = _infuse(plant, duration) or applied
	var targets: Array[Character000Base] = context.hostile_targets() # 普通敌人及可受状态的僵王。
	targets.append_array(CharacterSkillTargetQuery.allied_zombies(context))
	for target: Character000Base in targets: # 入场阵营只用于候选登记，状态落地允许双方。
		if CharacterSkillTargetQuery.is_valid_unit(context, target) \
				and covered.has(CharacterSkillTargetQuery.grid_target_cell(context.board, target)):
			applied = _infuse(target, duration) or applied
	return applied

## 让 [param target] 进入现有光能和 [param duration] 秒灼烧；免疫由各状态原生入口决定。
static func _infuse(target: Character000Base, duration: float) -> bool:
	var infused: bool = AdventureSunBeanEffect.apply_to(target, target.is_hypno, 1, 0, true) # 先登记受伤产光。
	var burned: bool = AdventureBurnEffect.apply_to(target, duration, Callable(), {}, true) # 遵循同一原版跳伤与状态寿命。
	return infused or burned

## 返回 [param rank] 的光束上限，4 级及 7 级各增加一束。
static func _beam_count(rank: int) -> int:
	return 1 + floori(float(clampi(rank, 1, CharacterSkillRoster.MAX_RANK) - 1) / 3.0)

## 返回 [param rank] 的灼烧游戏秒。
static func _burn_seconds(rank: int) -> float:
	return CharacterSkillRoster.rank_value(8.0, 12.0, rank)
