## 主题敌军先验与原生地形资格；只读取注册元数据，不加载角色场景。
extends RefCounted
class_name RiftThemeRoster

## [param curve] 全局解锁，[param theme] 主题投影，[param floor_index] 当前层。
static func ids(curve: RiftEncounterCurve,theme: Dictionary,floor_index: int) -> Array:
	var result: Array=curve.species_first_floor.keys()
	for key: String in theme.get("weights",{}):
		if not key in result:
			result.append(key)
	result.sort()
	return result

## [param id] 物种，[param curve] 全局曲线，[param theme] 主题，[param floor_index] 当前层。
static func eligible(id: int,curve: RiftEncounterCurve,theme: Dictionary,floor_index: int) -> bool:
	if theme.is_empty():
		return floor_index>=int(curve.species_first_floor.get(str(id),2147483647))
	if not global_open(curve,id,floor_index) and not featured_open(theme,id,floor_index):
		return false
	if id in RiftEnemySpawnTraits.AIR and not bool(theme.get("airship",false)):
		return false
	if not Global.character_registry.ZombieInfo.has(id):
		return false
	var terrain: int=int(Global.character_registry.get_zombie_info(id,CharacterRegistry.ZombieInfoAttribute.ZombieRowType))
	var row: int=int(CharacterRegistry.ZombieRowType.Pool if bool(theme.get("water",false)) else CharacterRegistry.ZombieRowType.Land)
	return ZombieRow.supports_spawn(terrain,row)

## [param band] 独立当前房规格，[param theme] 主题压力；复访增加根实体容许量但不无限堆怪。
static func adjust(band: Dictionary,theme: Dictionary) -> Dictionary:
	if theme.is_empty():
		return band
	band.budget=roundi(float(band.budget)*float(theme.budget_factor))
	var repeat_density: float=pow(1.12,int(theme.visits))
	band.max=mini(32,maxi(int(band.max),ceili(int(band.max)*repeat_density)))
	band.window_entries=mini(int(band.max),maxi(4,ceili(float(band.max)*0.75)))
	band["theme"]=theme
	return band

## [param entry] 当前根实体，[param theme] 稳定出生几何；浮台不强行在缺格闪现。
static func allows_shift(entry: Dictionary,theme: Dictionary) -> bool:
	return not bool(theme.get("airship",false)) and RiftEnemySpawnTraits.compatible(int(entry.species),{"entry_shift":2})

## [param curve] 通用曲线，[param id] 原生物种，[param floor_index] 当前层；全局来源独立解锁。
static func global_open(curve: RiftEncounterCurve,id: int,floor_index: int) -> bool:
	return floor_index>=int(curve.species_first_floor.get(str(id),2147483647))

## [param theme] 本主题，[param id] 物种，[param floor_index] 当前层；仅特色来源使用该解锁。
static func featured_open(theme: Dictionary,id: int,floor_index: int) -> bool:
	return not theme.is_empty() and theme.weights.has(str(id)) and floor_index>=int(theme.get("unlock",{}).get(str(id),1))
