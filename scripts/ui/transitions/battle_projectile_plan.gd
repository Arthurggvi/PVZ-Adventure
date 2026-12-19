## 原生弹体预热闭包；仅查询稳定物种与权威子弹路径，不拥有资源。
## 未核准的转职或物种保留全量预热，不能因为优化改变其首次发射行为。
extends RefCounted

## 已核对普通物种的原生弹种（CharacterRegistry.PlantType -> BulletRegistry.BulletType）。
## 空数组表示已确认无原生注册弹种；缺项表示尚未核准，必须保守回退。
## 玉米保留场景初始卷心菜属性及运行时玉米/黄油；火炬保留两种转换结果。
const BASE_PAYLOADS: Dictionary = {
	1:[1], 2:[], 3:[], 4:[], 5:[], 6:[2], 7:[], 8:[1],
	9:[3], 10:[], 11:[4], 12:[], 13:[], 14:[5], 15:[], 16:[],
	17:[], 18:[], 19:[1], 20:[], 21:[], 22:[], 23:[1,6], 24:[],
	25:[3], 26:[], 27:[7], 28:[], 29:[1], 30:[8], 31:[], 32:[],
	33:[9], 34:[], 35:[9,10,11], 36:[], 37:[], 38:[], 39:[],
	40:[12], 41:[1], 42:[], 43:[4], 44:[14], 45:[15], 46:[],
	47:[], 48:[16], 51:[17],
}

## 原生普通选卡中已核对的最高转职阶数。火炬四转含洛基随机弹池，未列物种和更高阶一律回退。
## 只缩减弹体预读，不推断植物生成或改变预览、种植及场景租约的释放条件。
const CLOSED_TIERS: Dictionary[int, int] = {
	1:4, 2:4, 11:4, 13:4, 14:4, 16:4, 19:4, 23:3, 24:4, 27:4, 28:4, 30:4, 38:4,
}
## 兼容豌豆过火、孢子分裂、雨伞反射以及莉莉子的固定射向弹池，仍按原注册表顺序读取。
const SHARED_PAYLOADS: Array[int] = [1, 2, 3, 5, 6, 7, 8]

## [param cards] 是库存或已确认的冻结配方；[param extra] 为模式权威目录的原生弹种。
## 仅 [param native_selection] 为真的普通选卡允许使用已核对的转职目录，裂隙等模式维持原有边界。
## 豌豆运行时会在阶段初始化读取基础攻值，篮球保护所有动态敌方援军。
static func paths(cards: Array, extra: Array = [], native_selection: bool = false) -> PackedStringArray:
	var ids: Dictionary = {1:true, 13:true} # 跨阶段公共准备与敌方弹体。
	for card: Dictionary in cards:
		var species: int = int(card.get("plant_type", 0)) # 使用原生稳定物种身份。
		if not BASE_PAYLOADS.has(species):
			return BulletRegistry.battle_paths()
		var tier := 0 # 冻结快照可能来自旧版本，缺项视作未转职。
		for field: String in PlantCardInstance.PROMOTION_FIELDS: # 所有选择都要是合法的目录标识。
			if not card.get(field, "") is String:
				return BulletRegistry.battle_paths()
			if not str(card.get(field, "")).is_empty():
				tier += 1
		if tier > 0:
			if not native_selection or tier > CLOSED_TIERS.get(species, 0) or not AdventurePromotionCatalog.is_valid_snapshot_chain(card):
				return BulletRegistry.battle_paths()
			for shared: int in SHARED_PAYLOADS: # 已核准的转职不会借用其他物种的独占弹种。
				ids[shared] = true
		for bullet: int in BASE_PAYLOADS[species]:
			ids[bullet] = true
	for bullet: int in extra: # 时空裂隙乱流、嫁接等可引用未持有的目录弹药。
		if not BulletRegistry.BULLET_PATHS.has(bullet):
			return BulletRegistry.battle_paths()
		ids[bullet] = true
	var result := PackedStringArray() # 顺序沿用注册表，不依赖字典输入顺序。
	for bullet: int in BulletRegistry.BULLET_PATHS:
		if ids.has(bullet):
			result.append(BulletRegistry.BULLET_PATHS[bullet])
	return result

## [param level] 的非普通选卡或额外预种植属于开放生成边界，不裁剪。
static func is_closed_native_selection(level: ResourceLevelData) -> bool:
	return level != null and level.game_round == 1 and level.card_mode == ConstLevelData.E_CardMode.Norm \
		and level.can_choosed_card and not level.is_pot_mode and not level.is_zombie_mode \
		and not level.is_seed_rain and level.prechosen_cards.is_empty() and level.all_pre_plant_data.is_empty()

## [param level] 为当前战场，[param cards] 为实际候选或确认配方。
static func native_paths(level: ResourceLevelData, cards: Array) -> PackedStringArray:
	return paths(cards, [], true) if is_closed_native_selection(level) else BulletRegistry.battle_paths()

## [param cards] 有随机生成或未核准转职时，植物场景租约不缩减。
static func has_open_plant_sources(cards: Array) -> bool:
	for card: Dictionary in cards:
		if not BASE_PAYLOADS.has(int(card.get("plant_type", 0))):
			return true
		for rank: int in range(1, 5):
			if not str(card.get("promotion_%d" % rank, "")).is_empty():
				return true
	return false
