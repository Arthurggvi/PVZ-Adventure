## 读取图鉴开放身份和首阅记录，供目录与工具栏共用，不加载角色、头像或演示资源。
extends RefCounted

## 与已经写入的首阅领取键保持一致。
const CLAIM_PREFIX := "almanac_read:"
## 都市之心与白爵士共用战斗物种，图鉴单独编号以区分首阅记录和译文。
const CITY_HEART: int = 1003
## 静态开放的 Boss 目录，顺序同时用于正式资料页。
const BOSS_TYPES: Array[int] = [
	CharacterRegistry.ZombieBossType.ZB002BlackGeneral,
	CharacterRegistry.ZombieBossType.ZB003WhiteDuke,
	CITY_HEART,
	CharacterRegistry.ZombieBossType.ZB004MingLantern,
	CharacterRegistry.ZombieBossType.ZB005Savior,
	CharacterRegistry.ZombieBossType.ZB006Cailleach,
	CharacterRegistry.ZombieBossType.ZB007SkyDuke,
	CharacterRegistry.ZombieBossType.ZB008John,
	CharacterRegistry.ZombieBossType.ZB009Joe,
	CharacterRegistry.ZombieBossType.ZB010ChouXiaoli,
	CharacterRegistry.ZombieBossType.ZB011TimeLord,
]
## 只在需要判断状态条目时读取纯文本目录。
const BUFF_DIRECTORY := "res://scripts/adventure/ui/buff_almanac_data.gd"

## 仅保留状态的稳定身份，后续提醒更新无需重复解析文本。
static var _buff_ids: PackedStringArray

## 用分类 [param kind] 和稳定 [param identity] 构成存档中的首阅领取键。
static func reward_key(kind: String, identity: String) -> String:
	return CLAIM_PREFIX + kind + ":" + identity

## 返回 [param state] 是否还有开放且未读的条目。旧档中的无效物种编号不点亮入口。
static func has_unread(state: AdventureState) -> bool:
	for discovery: String in state.almanac_discoveries: # 植物与常规僵尸必须已经收录。
		if not state.almanac_discoveries[discovery] or state.claimed_rewards.get(CLAIM_PREFIX + discovery, false):
			continue
		var kind: String = discovery.get_slice(":", 0) # 领取键直接沿用类别与物种身份。
		var type_id: int = int(discovery.get_slice(":", 1)) # 旧档可能包含已下架的物种。
		if (kind == "plant" and CharacterRegistry.PlantInfo.has(type_id)) \
				or (kind == "zombie" and CharacterRegistry.ZombieInfo.has(type_id)):
			return true
	for type_id: int in BOSS_TYPES: # 正式图鉴中的 Boss 资料直接开放。
		if not state.claimed_rewards.get(reward_key("boss", str(type_id)), false):
			return true
	if _buff_ids.is_empty():
		var catalog: Script = load(BUFF_DIRECTORY) # 只取状态 ID，不准备正文或演示视口。
		_buff_ids = catalog.ids()
	for buff_id: String in _buff_ids: # 状态用语义 ID，目录重排不改变提醒。
		if not state.claimed_rewards.get(reward_key("buff", buff_id), false):
			return true
	return false
