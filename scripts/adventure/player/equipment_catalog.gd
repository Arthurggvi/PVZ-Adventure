## 装备权威注册表：只保存资源路径，按实际使用的 ID 惰性加载定义与贴图。
extends RefCounted
class_name EquipmentCatalog

## 槽位顺序与 EquipmentDefinition.Slot 的枚举值一致。
const SLOT_NAMES: PackedStringArray = ["时装", "经验卡", "掉落卡", "徽章", "阳光收集器", "掉落收集器"]
## 泡泡的咖啡厅制服只随兑换码发放，不进入普通装备池。
const BUBBLE_CAFE := &"bubble_cafe_waiter"
## 柯洛的游戏开发装扮。
const KORO_PROGRAMMER := &"koro_game_programmer"
## 莫伊的哔哔外卖制服。
const MOI_COURIER := &"moi_bibi_courier"
## 伊芙的执勤制服。
const EVE_TRAFFIC := &"eve_traffic_officer"
## 米露的美院画室装扮。
const MIRO_ARTIST := &"miro_art_student"
## 都市人生图册只按此顺序展示，翻页不创建装备实例。
const CITY_LIFE := [BUBBLE_CAFE, KORO_PROGRAMMER, MOI_COURIER, EVE_TRAFFIC, MIRO_ARTIST]
## 同角色的不同外观共享培养身份，不为换装新增角色、晶石或借用候选。
const OUTFIT_ROLES := {
	BUBBLE_CAFE: &"glass_sea_diver_bubble",
	KORO_PROGRAMMER: &"midnight_clockmaker_koro",
	MOI_COURIER: &"unemployed_reaper_moi",
	EVE_TRAFFIC: &"snow_train_conductor_eve",
	MIRO_ARTIST: &"rainy_postman_miro",
}
## 目录可解析已有实例，但公开列表和普通授予入口均跳过这些时装。
const UNLISTED := [&"lilizi", BUBBLE_CAFE]
## 唯一内容注册表：顺序决定定义枚举顺序；注册并不代表商店上架或自动发放。
const DEFINITION_PATHS: Dictionary = {
	&"lilizi": "res://resources/adventure/equipment/lilizi.tres",
	&"deepseek_whale": "res://resources/adventure/equipment/deepseek_whale.tres",
	&"sunflower_girl": "res://resources/adventure/equipment/sunflower_girl.tres",
	&"spring_cattail": "res://resources/adventure/equipment/spring_cattail.tres",
	&"rainy_postman_miro": "res://resources/adventure/equipment/rainy_postman_miro.tres",
	&"midnight_clockmaker_koro": "res://resources/adventure/equipment/midnight_clockmaker_koro.tres",
	&"unemployed_reaper_moi": "res://resources/adventure/equipment/unemployed_reaper_moi.tres",
	&"glass_sea_diver_bubble": "res://resources/adventure/equipment/glass_sea_diver_bubble.tres",
	BUBBLE_CAFE: "res://resources/adventure/equipment/bubble_cafe_waiter.tres",
	KORO_PROGRAMMER: "res://resources/adventure/equipment/koro_game_programmer.tres",
	MOI_COURIER: "res://resources/adventure/equipment/moi_bibi_courier.tres",
	EVE_TRAFFIC: "res://resources/adventure/equipment/eve_traffic_officer.tres",
	MIRO_ARTIST: "res://resources/adventure/equipment/miro_art_student.tres",
	&"snow_train_conductor_eve": "res://resources/adventure/equipment/snow_train_conductor_eve.tres",
	&"don_quixote_lancer": "res://resources/adventure/equipment/don_quixote_lancer.tres",
	&"tiramisu_flower_crown": "res://resources/adventure/equipment/tiramisu_flower_crown.tres",
	&"double_experience": "res://resources/adventure/equipment/double_experience.tres",
	&"double_loot": "res://resources/adventure/equipment/double_loot.tres",
	&"adventurer_badge": "res://resources/adventure/equipment/adventurer_badge.tres",
	&"lucky_badge": "res://resources/adventure/equipment/lucky_badge.tres",
	&"coin_badge": "res://resources/adventure/equipment/coin_badge.tres",
	&"valhalla_temple_light": "res://resources/adventure/equipment/valhalla_temple_light.tres",
	&"beloved_badge": "res://resources/adventure/equipment/beloved_badge.tres",
	&"sun_collector": "res://resources/adventure/equipment/sun_collector.tres",
	&"drop_collector": "res://resources/adventure/equipment/drop_collector.tres",
}

## 返回 [param outfit] 归属的角色 ID，原版时装及初始园丁保留自己的身份。
static func role_for(outfit: StringName) -> StringName:
	return OUTFIT_ROLES.get(outfit, outfit)

## 按 [param id] 惰性获取并复制有效装备；未知 ID 不加载文件，返回 null。
static func definition(id: StringName) -> EquipmentDefinition:
	if not DEFINITION_PATHS.has(id):
		return null
	var path: String = DEFINITION_PATHS[id] # 只从注册表取路径，不接受玩家存档注入任意资源路径。
	var entry: EquipmentDefinition = load(path) as EquipmentDefinition # 由 Godot 的资源缓存复用已经加载的配置。
	if entry == null or entry.id != id or not entry.is_valid():
		return null
	var copy: EquipmentDefinition = entry.duplicate() as EquipmentDefinition # 图标等资源继续使用 Godot 缓存。
	if not entry.edition_inscriptions.is_empty():
		copy.edition_inscriptions = entry.edition_inscriptions.duplicate()
	return copy

## 遍历全部有效装备内容副本；此操作显式请求完整目录，可能加载全部时装贴图。
static func definitions() -> Array[EquipmentDefinition]:
	var result: Array[EquipmentDefinition] = [] # 遵循注册表的稳定显示顺序。
	for id: StringName in DEFINITION_PATHS: # 定义顺序与原资源列表一致。
		if id in UNLISTED: # 隐藏时装不出现在公开发放目录；已有持有实例仍可直接解析。
			continue
		var item: EquipmentDefinition = definition(id) # 单独返回副本，不暴露共享资源。
		if item != null:
			result.append(item)
	return result

## 返回 [param slot] 的稳定存档键；非法槽位返回空字符串。
static func slot_key(slot: int) -> String:
	return ["outfit", "experience", "loot", "badge", "sun_collector", "drop_collector"][slot] \
		if slot >= 0 and slot < SLOT_NAMES.size() else ""
