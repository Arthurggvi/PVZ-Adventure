## 450 层稳定编号与原生主题排布。只解析元数据，不缓存战场资源。
extends RefCounted
class_name LadderFloorCatalog

## 一轮包含全部九种 Boss 遭遇。
const CYCLE_SIZE: int = 45
## 本版正式内容规模。
const MAX_FLOOR: int = 450
## 第一轮地图顺序。每五层末位为原生 Boss 所属地图。
const THEMES: Array[int] = [
	1, 2, 1, 2, 2,
	3, 5, 3, 4, 4,
	5, 6, 4, 6, 6,
	1, 2, 5, 6, 6,
	101, 101, 104, 101, 101,
	104, 102, 104, 102, 102,
	108, 103, 108, 103, 103,
	107, 105, 106, 105, 105,
	106, 108, 109, 109, 109,
]

## [param number] 为稳定楼层号；非法编号返回 null。不重排已登记楼层。
static func floor_at(number: int) -> LadderFloorDefinition:
	if number < 1 or number > MAX_FLOOR:
		return null
	var result := LadderFloorDefinition.new() # 本次轻量独立定义。
	result.number = number
	result.band = (number - 1) / CYCLE_SIZE
	var position: int = (number - 1) % CYCLE_SIZE # 当前轮中的 0 起始位置。
	var slot: int = position % 5 # 五层单元内位置。
	var chapter: int = position / 5 # 九种遭遇组编号。
	var source: int = position if slot == 4 else chapter * 5 + (slot + result.band) % 4 # 每轮轮换普通层。
	result.stage_number = THEMES[source]
	if slot == 4:
		result.bosses = _bosses(chapter)
		result.waves = 0
		result.limit_ms = 240000 if result.bosses.size() > 1 else 180000
		result.initial_sun = 1250 if result.bosses.size() > 1 else 1000
	else:
		result.waves = preload("res://scripts/ladder/content/ladder_calibrated_catalog.gd").wave_count(number)
		result.limit_ms = 180000
		result.initial_sun = 750
	result.base_points = 150 if result.is_boss() else 100 # 仅首通基础值；复通使用冻结报价。
	return result

## [param chapter] 为轮内五层单元编号；只使用 CharacterRegistry 的正式 Boss 枚举。
static func _bosses(chapter: int) -> Array[CharacterRegistry.ZombieBossType]:
	match chapter:
		0: return [CharacterRegistry.ZombieBossType.ZB002BlackGeneral]
		1: return [CharacterRegistry.ZombieBossType.ZB003WhiteDuke]
		2: return [CharacterRegistry.ZombieBossType.ZB002BlackGeneral, CharacterRegistry.ZombieBossType.ZB003WhiteDuke]
		3: return [CharacterRegistry.ZombieBossType.ZB001Doctor]
		4: return [CharacterRegistry.ZombieBossType.ZB004MingLantern]
		5: return [CharacterRegistry.ZombieBossType.ZB005Savior]
		6: return [CharacterRegistry.ZombieBossType.ZB006Cailleach]
		7: return [CharacterRegistry.ZombieBossType.ZB007SkyDuke]
		8: return [CharacterRegistry.ZombieBossType.ZB008John, CharacterRegistry.ZombieBossType.ZB009Joe]
	return []
