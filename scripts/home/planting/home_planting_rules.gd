## 家园种植的经济与自然阶段。规则读写纯数据，不持有场景节点或计时器。
extends RefCounted
class_name HomePlantingRules

## 可播种家具的稳定目录身份。
const POT_ASSET := &"ceramic_flower_pot"
## 戴夫发放的种子使用单发豌豆射手的正式物种身份。
const OPENING_PLANT := CharacterRegistry.PlantType.P001PeaShooterSingle
## 戴夫发放的种子是品质序列中的第一档「普通」。
const OPENING_QUALITY := 1
## 成熟后持续产金币、可回收为种子的植物身份。
const MARIGOLD := CharacterRegistry.PlantType.P039MariGold
## 从品质 1 到品质 5 的显示名，索引为品质减一。
const QUALITY_NAMES := ["普通", "稀有", "超凡", "史诗", "传说"]
## 战场种袋、胜利回执和家园使用同一套品质色，索引与品质名一致。
const QUALITY_COLORS: Array[Color] = [
	Color("#e7dfc6"), Color("#acd78a"), Color("#9ecbef"), Color("#cbb2ee"), Color("#ffc773"),
]
## 金盏花每次采收的金币，与品质顺序一致。
const MARIGOLD_COINS := [500, 800, 1200, 1800, 2500]
## 统一自然日的秒数，调整成长时长时也保持这个日界。
const DAY_SECONDS := 24 * 60 * 60
## 其他植物的成长时长，单位为秒。
const CARD_GROWTH_SECONDS := DAY_SECONDS
## 金盏花的成长时长，单位为秒。
const MARIGOLD_GROWTH_SECONDS := 2 * DAY_SECONDS
## 播种或上次成功浇水之后到下一次缺水的秒数。
const DROUGHT_INTERVAL_SECONDS := 2 * 60 * 60
## 每次成功浇水最多省下的成长秒数。
const WATERING_SAVED_SECONDS := 60 * 60

## 按成长顺序编号；空盆无种植记录。
enum Stage { EMPTY, SOWN, SPROUT, LEAVES, MATURE }

## [param plant] 为冒险库存接受的植物。返回成熟所需秒数，未知物种返回 -1。
static func duration_for(plant: int) -> int:
	if not PlantCardInstance.is_plant_type(plant):
		return -1
	return MARIGOLD_GROWTH_SECONDS if plant == MARIGOLD else CARD_GROWTH_SECONDS

## 返回 [param quality] 的金盏花采收金币，非法品质返回 0。
static func coins_for(quality: int) -> int:
	return MARIGOLD_COINS[quality - 1] if valid_quality(quality) else 0

## [param quality] 接受存档中的整数浮点表示，取值为 1 至 5。
static func valid_quality(quality: Variant) -> bool:
	return PlantCardInstance.is_positive_integer(quality) and int(quality) <= QUALITY_NAMES.size()

## 为已校验的 [param plant] 与 [param quality] 生成独立种子库存键。
static func seed_key(plant: int, quality: int) -> String:
	return "%d:%d" % [plant, quality]

## 解析 [param key] 的规范存档身份，返回物种和品质。非法身份返回零向量。
static func seed_identity(key: Variant) -> Vector2i:
	if not key is String:
		return Vector2i.ZERO
	var parts: PackedStringArray = key.split(":", true, 2) # 一种种子只包含两个十进制分量。
	if parts.size() != 2 or not parts[0].is_valid_int() or not parts[1].is_valid_int():
		return Vector2i.ZERO
	var plant := parts[0].to_int() # 植物采用冒险资料的稳定编号。
	var quality := parts[1].to_int() # 先校验原整数，再转换为种子身份。
	if not PlantCardInstance.is_plant_type(plant) or not valid_quality(quality) or key != seed_key(plant, quality):
		return Vector2i.ZERO
	return Vector2i(plant, quality)

## 将 [param stock] 的有效库存转换为独立的物种、品质、数量列表，按物种和品质升序排列。
static func seed_rows(stock: Dictionary) -> Array[Dictionary]:
	var rows: Array[Dictionary] = [] # 面板可持有该视图，条目不共享存档字典。
	for key: Variant in stock: # 每个存档键对应一个物种与品质的组合。
		var identity := seed_identity(key) # x 为物种，y 为品质。
		var count: Variant = stock[key] # 忽略空库存，不生成可选择的种子行。
		if identity != Vector2i.ZERO and PlantCardInstance.is_positive_integer(count):
			rows.append({"plant": identity.x, "quality": identity.y, "count": int(count)})
	rows.sort_custom(func(left: Dictionary, right: Dictionary) -> bool: # 比较面板中相邻的两种种子。
		return left.quality < right.quality if left.plant == right.plant else left.plant < right.plant)
	return rows

## 按 [param now] 的 UTC 秒读取 [param plot] 的阶段；无可用时间的作物返回播种阶段。
static func stage(plot: Dictionary, now: int) -> Stage:
	if plot.is_empty():
		return Stage.EMPTY
	if now >= int(plot.ready_at):
		return Stage.MATURE
	if now >= _stage_boundary(plot, 2):
		return Stage.LEAVES
	if now >= _stage_boundary(plot, 1):
		return Stage.SPROUT
	return Stage.SOWN

## 返回 [param plot] 在 [param now] 之后最近的阶段边界，单位为 UTC 秒。
## 无下一阶段或时钟不可用时返回 -1。
static func next_stage_at(plot: Dictionary, now: int) -> int:
	if now <= 0:
		return -1
	match stage(plot, now):
		Stage.SOWN:
			return _stage_boundary(plot, 1)
		Stage.SPROUT:
			return _stage_boundary(plot, 2)
		Stage.LEAVES:
			return int(plot.ready_at)
	return -1

## 返回 [param plot] 本轮缺水的起点（UTC 秒），已经开始缺水时仍返回原起点。
## 空盆或下一次缺水不早于成熟时返回 -1。离线经过的多轮时间只产生一次缺水。
static func drought_at(plot: Dictionary) -> int:
	if plot.is_empty():
		return -1
	var planted_at := int(plot.planted_at) # 从未浇水的作物从播种时开始计时。
	var last_watered_at := int(plot.get("last_watered_at", 0)) # 浇水后从实际成功的秒数重新计算。
	var onset := maxi(planted_at, last_watered_at) + DROUGHT_INTERVAL_SECONDS # 本轮唯一缺水起点。
	return onset if onset < int(plot.ready_at) else -1

## [param plot] 是否为家园教程使用的普通豌豆射手。
static func is_opening_crop(plot: Dictionary) -> bool:
	return plot.get("plant") == OPENING_PLANT and plot.get("quality") == OPENING_QUALITY

## [param now] 为当前逻辑 UTC 秒；[param plot] 已缺水且未成熟才可浇水。
## [param opening] 为当前档案尚未使用的新手浇水机会，允许普通豌豆射手播种后立即第一次浇水。
static func can_water(plot: Dictionary, now: int, opening := false) -> bool:
	if opening and is_opening_crop(plot) and int(plot.get("last_watered_at", 0)) == 0:
		return now >= int(plot.planted_at) and now < int(plot.ready_at)
	var onset := drought_at(plot) # 缺水会持续到成功浇水或自然成熟。
	return onset > 0 and now >= onset and now < int(plot.ready_at)

## [param plot] 须成熟才可采收。金盏花还要求 [param now] 所对应的 UTC+8 日晚于已采收日。
static func can_harvest(plot: Dictionary, now: int) -> bool:
	if now <= 0 or stage(plot, now) != Stage.MATURE:
		return false
	return int(plot.plant) != MARIGOLD or GameTimeService.date_at(now) > String(plot.last_harvest_day)

## 返回 [param plot] 上次采收之后的经济日界（UTC 秒）；从未采收时返回 -1。
static func next_daily_harvest_at(plot: Dictionary) -> int:
	var day := String(plot.get("last_harvest_day", "")) # 以持久化的采收高水位决定何时再次放行。
	if day.is_empty():
		return -1
	var midnight := Time.get_unix_time_from_datetime_string(day + "T00:00:00") # 将日历标签转回经济时区的午夜。
	return midnight + DAY_SECONDS - GameTimeService.DAY_OFFSET_SECONDS

## 将 [param plot] 的当前成长区间分为三段；[param third] 取 1 或 2，返回阶段开始的 UTC 秒。
@warning_ignore("integer_division")
static func _stage_boundary(plot: Dictionary, third: int) -> int:
	var planted_at := int(plot.planted_at) # 使用保存的成熟期限计算，成功浇水会提前尚未到达的阶段。
	return planted_at + (int(plot.ready_at) - planted_at) * third / 3
