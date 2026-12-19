## 按等级选择后场落点与其他区域落点，交给本局双圈散射演出。
extends CharacterSkillEffect

## 按棋盘逻辑列计数，最靠刷怪侧的四列构成后场。
const REAR_COLUMNS: int = 4
## [param rank] 级的独立爆点数。
static func burst_count(rank: int) -> int:
	return roundi(CharacterSkillRoster.rank_value(4.0, 7.0, rank))

## [param rank] 级单支穿透针的基础伤害。
static func needle_damage(rank: int) -> int:
	return roundi(CharacterSkillRoster.rank_value(40.0, 75.0, rank))

## [param rank] 与结算共用读数，避免研究所仍展示旧数值。
func rank_description(rank: int) -> String:
	return "依次在 %d 个不同格子射出两圈贯穿尖刺，每支造成 %d 点伤害。开战时进入冷却。" % [burst_count(rank), needle_damage(rank)]

## [param rank] 级的成长比较。
func rank_metrics(rank: int) -> Dictionary[String, String]:
	return {"爆点": str(burst_count(rank)), "单支伤害": str(needle_damage(rank))}
## 延时散射只在此时装成功绑定后加载。
const Barrage = preload("res://scripts/adventure/skills/spring_cattail_barrage.gd")

## [param context] 必须仍属于可施放的战斗，且能接纳散射节点。
func can_execute(context: CharacterSkillContext) -> bool:
	return context != null and context.is_active() and is_instance_valid(context.game.bullets) \
		and context.game.bullets.is_inside_tree() and not context.game.bullets.is_queued_for_deletion()

## 在 [param context] 所属棋盘抽取落点并提交技能。棋盘无法满足分区时保留可用状态。
func execute(context: CharacterSkillContext) -> bool:
	var source: RepeaterShotContext = context.state_source() # 离场、结算和续战按原有战局身份撤销。
	if source == null:
		return false
	var rear: Array[PlantCell] = [] # 后四逻辑列的有效地块。
	var front: Array[PlantCell] = [] # 四列以外的有效地块只用于末爆。
	var boundary: int = context.board.extent.y - REAR_COLUMNS # 不按屏幕像素或镜头位置猜测列号。
	for cell: PlantCell in context.board.cells(): # 地块可以空置、有植株或位于水面。
		if not is_instance_valid(cell) or cell.is_queued_for_deletion() or not cell.is_visible_in_tree():
			continue
		if cell.row_col.y >= boundary:
			rear.append(cell)
		else:
			front.append(cell)
	var count: int = burst_count(context.rank) # 1～7级在四至七格间成长。
	if rear.size() + front.size() < count:
		return false
	var random := RandomNumberGenerator.new() # 独立抽样，演出不消耗自然刷怪的随机流。
	var targets: Array[PlantCell] = [] # 保留原有后三加一的节奏，稀疏棋盘按实格补足。
	var rear_count: int = mini(rear.size(), roundi(float(count) * 0.75)) # 维持原版后场偏重的抽样比例。
	for _index: int in range(rear_count): # 每个实际格子只入选一次。
		targets.append(rear.pop_at(random.randi_range(0, rear.size() - 1)))
	while targets.size() < count and not front.is_empty():
		targets.append(front.pop_at(random.randi_range(0, front.size() - 1)))
	while targets.size() < count:
		targets.append(rear.pop_at(random.randi_range(0, rear.size() - 1)))
	var barrage := Barrage.new() # 整次施放共用一个命中节点和两批绘制。
	barrage.configure(source, targets, random, needle_damage(context.rank))
	ProjectileRuntime.attach(context.game.bullets, barrage)
	return true
