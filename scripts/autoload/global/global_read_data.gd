extends Node
class_name GlobalReadData

var data_almanac: Dictionary = {}
const PATH_DATA_ALMANAC := "res://data/almanac_data.json"
@onready var character_registry: CharacterRegistry = %CharacterRegistry

## 僵尸行类型可以自然刷新的僵尸白名单
var whitelist_refresh_zombie_types_with_zombie_row_type: Dictionary[CharacterRegistry.ZombieRowType, Array] = {}

## 自然刷怪出现的僵尸黑名单类型
var blacklist_refresh_zombie_types: Array[CharacterRegistry.ZombieType] = [
	CharacterRegistry.ZombieType.Null,
	CharacterRegistry.ZombieType.Z002Flag,
	CharacterRegistry.ZombieType.Z011Duckytube,
	CharacterRegistry.ZombieType.Z010Dancer,
	CharacterRegistry.ZombieType.Z025Imp,
	CharacterRegistry.ZombieType.Z027Explorer, ## 冒险关卡通过专用波次配置生成。
	CharacterRegistry.ZombieType.Z028StoneStatue, ## 石像由明确的关卡配置或卡牌生成，不改变旧关随机池。
	CharacterRegistry.ZombieType.Z029LargeFusion, ## 融合体仅由明确配置或手动生成，不改变旧关随机池。
	CharacterRegistry.ZombieType.Z030Troglobite, ## 穴居僵尸只由雪山专属配置或手动生成。
	CharacterRegistry.ZombieType.Z031YetiImp, ## 雪人小鬼由穴居僵尸携带或明确生成，不扩展旧关随机池。
	CharacterRegistry.ZombieType.Z032Hunter, ## 猎人只由雪山专属配置或手动生成，不扩展旧关随机池。
	CharacterRegistry.ZombieType.Z033Ski, ## 滑雪僵尸只由雪山专属配置或手动生成，不扩展旧关随机池。
	CharacterRegistry.ZombieType.Z034Fighter, ## Fighter is explicitly spawned, not in legacy random pools.
	CharacterRegistry.ZombieType.Z038ArbiterX, ## Arbiter is only spawned by explicit waves or manual scenes.
	CharacterRegistry.ZombieType.Z039CannonTurret, ## 导弹炮塔由明确波次或手动召唤出场。
	CharacterRegistry.ZombieType.Z040TransportAirship, ## 运输舰按预排波次出场。
	CharacterRegistry.ZombieType.Z041RocketImp, ## 仅由显式冒险波次或技能生成。
	CharacterRegistry.ZombieType.Z042RocketZombie, ## 仅由显式冒险波次或技能生成。
	CharacterRegistry.ZombieType.Z043Mushroom, ## 仅由明确关卡生成。
	CharacterRegistry.ZombieType.Z044FungalBody, ## 只由死亡转换生成。
	CharacterRegistry.ZombieType.Z045TofuTurkey, # Summoned ally only.
	CharacterRegistry.ZombieType.Z046UrbanJackson,
	CharacterRegistry.ZombieType.Z047UrbanDancer,
	CharacterRegistry.ZombieType.Z048UrbanPole,
	CharacterRegistry.ZombieType.Z049UrbanPaper,
	CharacterRegistry.ZombieType.Z050UrbanBalloon,
	CharacterRegistry.ZombieType.Z051UrbanGargantuar,
	CharacterRegistry.ZombieType.Z052CarnivalParcel, # 仅由嘉年华波次或显式召唤入场。
	CharacterRegistry.ZombieType.Z053CarnivalUnicycle, # 仅由嘉年华波次或显式召唤入场。
	CharacterRegistry.ZombieType.Z054CarnivalTrapeze, # 仅由嘉年华波次或显式召唤入场。
	CharacterRegistry.ZombieType.Z055CarnivalBullseye, # 仅由嘉年华波次或显式召唤入场。
	CharacterRegistry.ZombieType.Z056CarnivalStrongman, # 仅由嘉年华波次或显式召唤入场。
	CharacterRegistry.ZombieType.Z057CarnivalCannon, # 仅由嘉年华波次或显式召唤入场。
	CharacterRegistry.ZombieType.Z058CarnivalPhotographer, # 仅由嘉年华波次或显式召唤入场。
	# 钟楼的工位与敌人共享战斗时钟。座钟只随修表匠落地。
	CharacterRegistry.ZombieType.Z059ClockBucket,
	CharacterRegistry.ZombieType.Z060ClockDoor,
	CharacterRegistry.ZombieType.Z061Mainspring,
	CharacterRegistry.ZombieType.Z062Pocketwatch,
	CharacterRegistry.ZombieType.Z063Restorer,
	CharacterRegistry.ZombieType.Z064Regulator,
	CharacterRegistry.ZombieType.Z065Loom,
	CharacterRegistry.ZombieType.Z066StandingClock,
	# 林溪水客不加入旧关、砸罐或混合地形的通用随机池。
	CharacterRegistry.ZombieType.Z067Angler,
	CharacterRegistry.ZombieType.Z068Punter,
	CharacterRegistry.ZombieType.Z069LotusImp,
	CharacterRegistry.ZombieType.Z070FireflyCatcher,
	CharacterRegistry.ZombieType.Z071BottleDrifter,
	CharacterRegistry.ZombieType.Z1001BobsledSingle,
]

## 随机罐子刷新的植物白名单
var whitelist_plant_types_with_pot: Array[CharacterRegistry.PlantType] = []
## 罐子模式无冷却植物卡牌类型
var zero_cd_plnat_card_type_on_pot_mode: Array = [
	CharacterRegistry.PlantType.P017LilyPad,
	CharacterRegistry.PlantType.P034FlowerPot,
	CharacterRegistry.PlantType.P036CoffeeBean,
]

## 随机罐子刷新的植物黑名单类型(null等)
var blacklist_plant_types_with_pot: Array[CharacterRegistry.PlantType] = [
	CharacterRegistry.PlantType.Null,
	CharacterRegistry.PlantType.P036CoffeeBean,
	CharacterRegistry.PlantType.P999Imitater,
]
## 随机罐子刷新的僵尸黑名单,白名单使用自然刷怪白名单
var blacklist_zombie_types_with_pot: Array[CharacterRegistry.ZombieType] = [
	CharacterRegistry.ZombieType.Null,
	CharacterRegistry.ZombieType.Z011Duckytube,
]

func _ready() -> void:
	update_whitelist_refresh_zombie_types_with_zombie_row_type()
	update_whitelist_plant_types_with_pot()

func ensure_almanac_loaded() -> void:
	if not data_almanac.is_empty():
		return
	data_almanac = _load_json(PATH_DATA_ALMANAC)

func update_whitelist_refresh_zombie_types_with_zombie_row_type() -> void:
	whitelist_refresh_zombie_types_with_zombie_row_type.clear()
	for curr_zombie_row_type in CharacterRegistry.ZombieRowType.values():
		whitelist_refresh_zombie_types_with_zombie_row_type[curr_zombie_row_type] = get_whitelist_refresh_zombie_types_on_zombie_row_type(curr_zombie_row_type)

func get_whitelist_refresh_zombie_types_on_zombie_row_type(curr_zombie_row_type: CharacterRegistry.ZombieRowType) -> Array[CharacterRegistry.ZombieType]:
	var curr_whitelist_refresh_zombie_types: Array[CharacterRegistry.ZombieType] = []
	for zombie_type in CharacterRegistry.ZombieType.values():
		if blacklist_refresh_zombie_types.has(zombie_type):
			continue

		if curr_zombie_row_type == CharacterRegistry.ZombieRowType.Both:
			curr_whitelist_refresh_zombie_types.append(zombie_type)
		else:
			var zombie_row_type: CharacterRegistry.ZombieRowType = character_registry.get_zombie_info(zombie_type, CharacterRegistry.ZombieInfoAttribute.ZombieRowType)
			if zombie_row_type == CharacterRegistry.ZombieRowType.Both:
				curr_whitelist_refresh_zombie_types.append(zombie_type)
			elif zombie_row_type == curr_zombie_row_type:
				curr_whitelist_refresh_zombie_types.append(zombie_type)

	return curr_whitelist_refresh_zombie_types

func update_whitelist_plant_types_with_pot() -> void:
	whitelist_plant_types_with_pot.clear()
	for plant_type in CharacterRegistry.PlantType.values():
		if blacklist_plant_types_with_pot.has(plant_type):
			continue
		whitelist_plant_types_with_pot.append(plant_type)

func _load_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var json_text := file.get_as_text()
	file.close()
	var result: Dictionary = JSON.parse_string(json_text) as Dictionary
	if result == null:
		return {}
	return result
