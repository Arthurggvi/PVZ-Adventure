## 生成人物技能的只读展示与单场战斗定义。贴图只加载当前查看或装配的技能。
extends RefCounted
class_name CharacterSkillCatalog

## 技能文案仅在只读展示投影中解析；战斗定义保留原始数据。
const SkillText = preload("res://scripts/localization/skill_text.gd")

## 初始主动和有独立效果的可学习主动共用同一资源目录。
const DEFINITION_PATH := "res://resources/adventure/skills/%s.tres"
## 被动专属图按当前选中角色读取，无须加载战斗效果。
const PREVIEW_PATH := "res://assets/adventure/ui/player/skill_previews/%s.webp"
## 咖啡厅演出只在读取这件时装时解析，普通泡泡和借来的技能继续用原始资源。
const CAFE_ART := "res://scripts/adventure/skills/bubble_cafe/cafe_art.gd"
## 在本局确实穿着制服时才解析战场茶具、投光和动态材质。
const CAFE_VFX := "res://scripts/adventure/skills/bubble_cafe/cafe_vfx.gd"
## 都市人生的四组动作与分件图集同名。只为本局时装准备该角色的动作，不读取图册的横幅。
const CITY_ACTS := {
	EquipmentCatalog.KORO_PROGRAMMER: "koro",
	EquipmentCatalog.MOI_COURIER: "moi",
	EquipmentCatalog.EVE_TRAFFIC: "eve",
	EquipmentCatalog.MIRO_ARTIST: "miro",
}
## 动作分件和战场道具按职业分别预备。程序员使用实时像素画，不需要第二张图集。
const CITY_PROPS := {
	EquipmentCatalog.MOI_COURIER: "scooter",
	EquipmentCatalog.EVE_TRAFFIC: "patrol",
	EquipmentCatalog.MIRO_ARTIST: "gouache",
}
## 各岗位仅在本局装备时预备接触短音。
const CITY_SOUNDS := {
	EquipmentCatalog.KORO_PROGRAMMER: ["pause", "resume", "coin"],
	EquipmentCatalog.MOI_COURIER: ["scoot", "dispatch"],
	EquipmentCatalog.EVE_TRAFFIC: ["chirp", "crossing"],
	EquipmentCatalog.MIRO_ARTIST: ["bristle", "wash"],
}
## 切入动作和战场绘制分开取材，沿用同一路径规则。
const CITY_SHEET := "res://assets/adventure/environment_fx/city_life/%s.webp"
## 动作脚本沿用公共切入的暂停、重播、进退和声音。
const CITY_MOTION := "res://scripts/adventure/skills/city_life/%s.gd"
## 新主动用功能图标区分槽位，演出沿用角色已有立绘。
const TECHNIQUE_ICONS: Dictionary = {
	CharacterSkillRoster.Effect.SUN: "sun_nectar",
	CharacterSkillRoster.Effect.HEAL: "flower_pollen",
	CharacterSkillRoster.Effect.CARD_REFRESH: "charge_crystal",
	CharacterSkillRoster.Effect.FIELD_HIT: "explosive_seed",
	CharacterSkillRoster.Effect.FRONT_HIT: "thorn_spine",
	CharacterSkillRoster.Effect.SLOW: "frost_crystal",
}

## 两个效果脚本会连带加载大图和多个施放脚本，按真实依赖顺序拆分，重复项由批次去重。
const EFFECT_INPUTS: Dictionary = {
	"don_quixote_charge_effect.gd": [
		"res://assets/adventure/environment_fx/don_quixote_blood_horse.png",
		"res://scripts/adventure/skills/don_quixote_charge_visual.gd",
		"res://scripts/adventure/skills/don_quixote_charge.gd",
	],
	"don_blood_skill_effect.gd": [
		"res://assets/adventure/environment_fx/don_hardblood_father.webp",
		"res://assets/adventure/environment_fx/don_hardblood_sancho.webp",
		"res://scripts/adventure/skills/don_hardblood_art.gd",
		"res://scripts/adventure/skills/don_justice_visual.gd",
		"res://scripts/adventure/skills/don_justice_cast.gd",
		"res://scripts/adventure/skills/don_bloodlust_cast.gd",
	],
}
## 复用加载批次的 UID 解析，避免把移动前的资源加入倒计时。
const ResourceBatch = preload("res://scripts/ui/transitions/resource_load_batch.gd")
## 只拆分原生独立素材和已核对的脚本依赖，技能定义依然是唯一装配入口。
const LoadPolicy = preload("res://scripts/ui/transitions/resource_load_policy.gd")

## 只为 [param loadout] 中必读的角色定义与已学主动列出路径，不运行技能或实例化效果。
static func preparation_paths(loadout: CharacterSkillLoadout) -> PackedStringArray:
	var paths := PackedStringArray() # 按装配顺序准备，时间不足时优先保住第一槽。
	if loadout == null:
		return paths
	var character_id := loadout.character_id() # 与正式绑定共用本局身份。
	var character: Dictionary = CharacterSkillRoster.CHARACTERS.get(character_id, {}) # 未装备时不发起请求。
	if character.is_empty():
		return paths
	if loadout.outfit_id() == EquipmentCatalog.BUBBLE_CAFE:
		paths.append_array(PackedStringArray([
			"res://assets/adventure/ui/player/portraits/bubble_cafe_waiter.png",
			"res://assets/adventure/ui/player/skill_previews/bubble_cafe.webp",
			"res://assets/adventure/environment_fx/bubble_cafe/salon.webp",
			"res://assets/adventure/environment_fx/bubble_cafe/pour.webp",
			"res://assets/adventure/environment_fx/bubble_cafe/waiter.webp",
			"res://assets/adventure/environment_fx/bubble_cafe/service.webp",
			"res://assets/adventure/environment_fx/bubble_cafe/tea.webp",
			"res://assets/adventure/environment_fx/bubble_cafe/pour.wav",
			"res://assets/adventure/environment_fx/bubble_cafe/clink.wav",
		]))
	elif CITY_ACTS.has(loadout.outfit_id()):
		var outfit := loadout.outfit_id() # 仅本次战斗冻结的角色外观。
		paths.append(CITY_SHEET % CITY_ACTS[outfit])
		if CITY_PROPS.has(outfit):
			paths.append(CITY_SHEET % CITY_PROPS[outfit])
		for clip: String in CITY_SOUNDS[outfit]: # 城市音色由对应动作按时播放。
			paths.append("res://assets/adventure/audio/skills/city_life/%s.ogg" % clip)
	_append_definition(paths, character.starter)
	var skills := CharacterSkillRoster.skills_for(character_id) # 被动不会额外读取技能定义。
	for slot: int in CharacterSkillRoster.active_count(character_id): # 已学主动与正式装配取相同子集。
		var spec: Dictionary = skills[slot] # 初始技能已经包含在上方。
		if spec.id == character.starter or loadout.rank_for(spec.id) <= 0:
			continue
		if spec.get("resource", false):
			_append_definition(paths, spec.id)
		else:
			var icon := _technique_icon(spec) # 通用技能只使用道具图标。
			if not icon.is_empty():
				paths.append(icon)
	return paths

## 为 [param skill_id] 先追加直接素材，再将定义写入 [param paths]；缺件沿用正式装配的错误处理。
static func _append_definition(paths: PackedStringArray, skill_id: StringName) -> void:
	var path := DEFINITION_PATH % skill_id # 定义在其他界面已读取时只需复用。
	if not ResourceLoader.exists(path):
		return
	if not ResourceLoader.has_cached(path):
		for source: String in ResourceLoader.get_dependencies(path): # 导出时依赖可能带有 UID 和类型前缀。
			var asset := ResourceBatch.dependency_path(source) # 使用原定义实际引用的路径。
			if asset.begins_with("res://") and LoadPolicy.is_native_asset(asset) and ResourceLoader.exists(asset):
				paths.append(asset)
			elif asset.begins_with("res://scripts/adventure/skills/") and not ResourceLoader.has_cached(asset):
				for input: String in EFFECT_INPUTS.get(asset.get_file(), []): # 未登记的脚本由原定义直接读取。
					if ResourceLoader.exists(input):
						paths.append(input)
	paths.append(path)

## 返回 [param skill] 的通用机制图标路径；没有对应图标的机制不能生成主动技能。
static func _technique_icon(skill: Dictionary) -> String:
	var icon: String = TECHNIQUE_ICONS.get(skill.effect, "") # 使用与机制对应的透明道具图标。
	return "" if icon.is_empty() else "res://assets/adventure/ui/items/materials/%s.png" % icon

## 按 [param character_id] 读取角色或皮肤的初始技能，换装只改独立演出副本。
static func original_for(character_id: StringName) -> CharacterSkillDefinition:
	var character: Dictionary = CharacterSkillRoster.CHARACTERS.get(EquipmentCatalog.role_for(character_id), {}) # 只接受权威目录里的角色。
	if character.is_empty():
		return null
	return _load_definition(character.starter, character_id)

## 读取 [param skill] 对应的独立资源；[param source] 可复用同一技能的已有定义。
## 没有独立定义的通用机制仍由目录按等级生成，不查找磁盘上的同名文件。
static func authored_for(skill: Dictionary, source: CharacterSkillDefinition) -> CharacterSkillDefinition:
	if source != null and source.id == skill.id:
		return source
	return _load_definition(skill.id, skill.get("outfit", &"")) if skill.get("resource", false) else null

## 按 [param skill_id] 加载目录登记的定义，校验通过后再套用 [param outfit] 的演出。
static func _load_definition(skill_id: StringName, outfit: StringName) -> CharacterSkillDefinition:
	var source := load(DEFINITION_PATH % skill_id) as CharacterSkillDefinition # 引擎原生资源缓存。
	if source == null or source.id != skill_id or not source.is_valid():
		return null
	if outfit == EquipmentCatalog.BUBBLE_CAFE:
		return load(CAFE_ART).dress(source)
	if CITY_ACTS.has(outfit):
		var act: String = CITY_ACTS[outfit] # 装扮只接管动作，保留技能各自的幕布和题字。
		var dressed := source.duplicate() as CharacterSkillDefinition # 独立副本，避免原角色和借用者一起换装。
		dressed.cut_in_animation = load(CITY_MOTION % act)
		dressed.cut_in_portrait = load(CITY_SHEET % act)
		return dressed
	return source

## 返回 [param skill] 的专属预览；主动复用 [param definition] 的战斗图标。
static func preview_icon(skill: Dictionary, definition: CharacterSkillDefinition) -> Texture2D:
	if definition != null:
		return definition.icon
	if skill.get("outfit") == EquipmentCatalog.BUBBLE_CAFE:
		return load(CAFE_ART).icon_for(skill.id)
	var preview: String = skill.get("preview", "") # 无专属图的通用机制继续显示图章。
	return load(PREVIEW_PATH % preview) as Texture2D if not preview.is_empty() else null

## 以 [param skill]、[param rank] 生成研究所详情和具名读数，未学时显示 1 级预览。
## [param source] 是该技能的独立资源，或可复用的初始技能。
static func presentation(skill: Dictionary, rank: int, source: CharacterSkillDefinition) -> Dictionary:
	var preview_rank: int = CharacterSkillRoster.effective_rank(skill, maxi(rank, 1)) # 尚未学习的技能展示初学效果。
	var authored: CharacterSkillDefinition = authored_for(skill, source) # 独立资源拥有完整演出和升级规则。
	if authored != null:
		var detail: String = authored.effect.rank_description(preview_rank) # 老资源仍使用固定说明。
		return {"name": SkillText.display_name(str(skill.id), authored.display_name),
			"description": SkillText.description(str(skill.id), authored.description if detail.is_empty() else detail),
			"cooldown": authored.cooldown_at_rank(preview_rank), "metrics": authored.effect.rank_metrics(preview_rank)}
	if skill.effect == CharacterSkillRoster.Effect.ORIGINAL or skill.get("resource", false):
		return {}
	var description: String = _effect_text(skill, preview_rank) # 以与实际结算相同的数值计算说明。
	return {"name": SkillText.display_name(str(skill.id), str(skill.name)),
		"description": SkillText.description(str(skill.id), description), "metrics": _effect_metrics(skill, preview_rank), "cooldown":
		CharacterSkillRoster.cooldown(skill.cooldown, preview_rank) if skill.trigger == CharacterSkillRoster.Trigger.ACTIVE else 0.0}

## 装配 [param skill] 的 [param rank] 级主动。[param source] 为该角色初始技及共享立绘；
## [param recharge] 是已学被动总冷却减免比例。无效配置返回 null。
static func active_definition(skill: Dictionary, rank: int, source: CharacterSkillDefinition,
		recharge: float) -> CharacterSkillDefinition:
	if rank <= 0 or source == null:
		return null
	rank = CharacterSkillRoster.effective_rank(skill, rank)
	var result: CharacterSkillDefinition # 本场可写副本，原始资源始终保持 1 级。
	var authored: CharacterSkillDefinition = authored_for(skill, source) # 未学主动已在入口跳过。
	if authored != null:
		result = authored.duplicate() as CharacterSkillDefinition
		var detail: String = authored.effect.rank_description(rank) # HUD 展示本场冻结的等级。
		if not detail.is_empty():
			result.description = detail
	else:
		var icon_path := _technique_icon(skill) # 使用与机制对应的透明道具图标。
		if icon_path.is_empty():
			return null
		var effect := CharacterSkillTechnique.new() # 本场仅持有该等级的效果参数。
		effect.mechanic = skill.effect
		effect.amount = CharacterSkillRoster.potency(skill, rank)
		result = CharacterSkillDefinition.new()
		result.id = skill.id
		result.display_name = skill.name
		result.description = _effect_text(skill, rank)
		result.effect = effect
		result.icon = load(icon_path) as Texture2D
		result.cut_in_portrait = source.cut_in_portrait
		result.cut_in_accent = source.cut_in_accent
		result.cooldown_seconds = skill.cooldown
	result.rank = rank
	if not result.is_valid():
		return null
	result.cooldown_seconds = result.cooldown_at_rank(rank) * (1.0 - recharge)
	return result

## 用 [param skill] 的 [param rank] 级目录值生成独立指标，周期也沿用战斗取值。
static func _effect_metrics(skill: Dictionary, rank: int) -> Dictionary[String, String]:
	var amount: float = CharacterSkillRoster.potency(skill, rank) # 战斗与详情共用的效果值。
	var metrics: Dictionary[String, String] = {} # 按效果名称记录，与下一档逐项比较。
	match skill.effect:
		CharacterSkillRoster.Effect.SUN:
			metrics["阳光"] = "+%d" % roundi(amount)
		CharacterSkillRoster.Effect.HEAL:
			metrics["生命恢复"] = "+%d" % roundi(amount)
		CharacterSkillRoster.Effect.CARD_REFRESH:
			metrics["卡牌冷却"] = "−%d%%" % roundi(amount)
		CharacterSkillRoster.Effect.RECHARGE:
			metrics["主动冷却"] = "−%d%%" % roundi(amount)
		CharacterSkillRoster.Effect.FIELD_HIT, CharacterSkillRoster.Effect.FRONT_HIT, CharacterSkillRoster.Effect.VERTICAL_CLEAVE:
			metrics["伤害"] = str(roundi(amount))
		CharacterSkillRoster.Effect.SLOW:
			metrics["减速"] = "%ss" % String.num(amount, 1).trim_suffix(".0")
		CharacterSkillRoster.Effect.COLD_VULNERABILITY:
			metrics["寒冷增伤"] = "+%s%%" % String.num(amount, 2).trim_suffix(".0")
		CharacterSkillRoster.Effect.COLD_DURATION:
			metrics["寒冷时长"] = "+%ss" % String.num(amount, 2).trim_suffix(".0")
		CharacterSkillRoster.Effect.SOLAR_PRODUCTION:
			metrics["产光间隔"] = "−%s%%" % String.num(amount, 2).trim_suffix(".0")
		CharacterSkillRoster.Effect.ASH_DAMAGE:
			metrics["灰烬伤害"] = "+%s%%" % String.num(amount, 2).trim_suffix(".0")
		CharacterSkillRoster.Effect.COIN_DROP_BONUS:
			metrics["掉落金币价值"] = "+%s%%" % String.num(amount, 2).trim_suffix(".0")
		CharacterSkillRoster.Effect.ARMOR_VULNERABILITY:
			metrics["护甲类敌人承伤"] = "+%s%%" % String.num(amount, 2).trim_suffix(".0")
		CharacterSkillRoster.Effect.CARD_RECOVERY_SPEED:
			metrics["卡牌冷却恢复速度"] = "+%s%%" % String.num(amount, 2).trim_suffix(".0")
		CharacterSkillRoster.Effect.ITEM_DROP_CHANCE:
			metrics["道具掉落概率"] = "+%s%%" % String.num(amount, 2).trim_suffix(".0")
		CharacterSkillRoster.Effect.BOSS_VULNERABILITY:
			metrics["Boss承伤"] = "+%s%%" % String.num(amount, 2).trim_suffix(".0")
		CharacterSkillRoster.Effect.COLD_PROJECTILE_DAMAGE:
			metrics["寒冰弹伤害"] = "+%s%%" % String.num(amount, 2).trim_suffix(".0")
		CharacterSkillRoster.Effect.PLANT_ATTACK_SPEED:
			metrics["植物攻速"] = "+%s%%" % String.num(amount, 2).trim_suffix(".0")
		CharacterSkillRoster.Effect.PLANTING_SKILL_RECHARGE:
			metrics["每株减少技能冷却"] = "%ss" % String.num(amount, 2).trim_suffix(".0")
		CharacterSkillRoster.Effect.FRIENDLY_DAMAGE_REDUCTION:
			metrics["友方承伤"] = "−%s%%" % String.num(amount, 2).trim_suffix(".0")
		CharacterSkillRoster.Effect.PLANT_REGENERATION:
			metrics["每秒生命恢复"] = "%s%%" % String.num(amount, 2).trim_suffix(".0")
		CharacterSkillRoster.Effect.EVE_CHARM:
			metrics["独立魅惑概率"] = "%s%%" % String.num(amount, 2).trim_suffix(".0")
		CharacterSkillRoster.Effect.EVE_TWIN_STAR:
			metrics["主星伤害"] = str(roundi(amount))
			metrics["每颗小星伤害"] = str(roundi(amount * 0.1))
		CharacterSkillRoster.Effect.DON_BLOODFEAST:
			metrics["每10点本体损血治疗"] = str(roundi(amount))
		CharacterSkillRoster.Effect.DON_MANAGER:
			metrics["每次升级所需胜场"] = "6"
	if skill.trigger == CharacterSkillRoster.Trigger.PERIODIC:
		metrics["触发间隔"] = "%ss" % String.num(CharacterSkillRoster.periodic_interval(skill, rank), 2).trim_suffix(".0")
	return metrics

## 用 [param skill] 的 [param rank] 级参数描述其触发时机、作用范围和效果。
static func _effect_text(skill: Dictionary, rank: int) -> String:
	var amount: float = CharacterSkillRoster.potency(skill, rank) # 部分机制使用百分数或可带小数的游戏秒。
	var prefix: String = "" # 主动技能没有额外的触发前缀。
	match skill.trigger:
		CharacterSkillRoster.Trigger.START:
			prefix = "本场冒险开战时，"
		CharacterSkillRoster.Trigger.CAST:
			prefix = "成功施放主动技能时，"
		CharacterSkillRoster.Trigger.PERIODIC:
			prefix = "每 %s 战斗秒，" % String.num(CharacterSkillRoster.periodic_interval(skill, rank), 2).trim_suffix(".0")
	match skill.effect:
		CharacterSkillRoster.Effect.SUN:
			return prefix + "获得 %d 点阳光。" % roundi(amount)
		CharacterSkillRoster.Effect.HEAL:
			return prefix + "为全场存活的友方植物恢复 %d 点生命。" % roundi(amount)
		CharacterSkillRoster.Effect.CARD_REFRESH:
			return prefix + "缩短出战卡槽中卡牌的剩余冷却 %d%%。" % roundi(amount)
		CharacterSkillRoster.Effect.FIELD_HIT:
			return prefix + "对棋盘内的普通敌人各造成 %d 点基础伤害。" % roundi(amount)
		CharacterSkillRoster.Effect.FRONT_HIT:
			return prefix + "对每行最靠近屋子的普通敌人造成 %d 点基础伤害。" % roundi(amount)
		CharacterSkillRoster.Effect.SLOW:
			return prefix + "使棋盘内可受寒冷的普通敌人减速 %s 游戏秒。" % String.num(amount, 1)
		CharacterSkillRoster.Effect.RECHARGE:
			return "所有主动技能的冷却缩短 %d%%。" % roundi(amount)
		CharacterSkillRoster.Effect.COLD_VULNERABILITY:
			return "带有寒冷效果的敌方僵尸会多受到 %s%% 的伤害。减速、特殊减速、冻结、特殊冻结、深寒和冻结值均可触发。" % String.num(amount, 2).trim_suffix(".0")
		CharacterSkillRoster.Effect.COLD_DURATION:
			return "施加于敌方僵尸的限时寒冷效果延长 %s 秒。冻结和解冻后的减速各延长一次。" % String.num(amount, 2).trim_suffix(".0")
		CharacterSkillRoster.Effect.SOLAR_PRODUCTION:
			return "全场友方阳光生产单位的生产间隔缩短 %s%%。" % String.num(amount, 2).trim_suffix(".0")
		CharacterSkillRoster.Effect.VERTICAL_CLEAVE:
			return prefix + "锁定棋盘内最靠近屋子的可受击敌人，竖斩其所在列的三格，造成 %d 点基础伤害。空场跳过本次斩击。" % roundi(amount)
		CharacterSkillRoster.Effect.ASH_DAMAGE:
			return "友方灰烬类植物造成的伤害提高 %s%%。" % String.num(amount, 2).trim_suffix(".0")
		CharacterSkillRoster.Effect.COIN_DROP_BONUS:
			return "本场掉落金币的金钱价值提高 %s%%，不改变掉落概率。" % String.num(amount, 2).trim_suffix(".0")
		CharacterSkillRoster.Effect.ARMOR_VULNERABILITY:
			return "具有原生装备护甲的敌方僵尸受到的伤害提高 %s%%，卸甲后仍生效。" % String.num(amount, 2).trim_suffix(".0")
		CharacterSkillRoster.Effect.CARD_RECOVERY_SPEED:
			return "所有出战卡牌的冷却恢复速度提高 %s%%。" % String.num(amount, 2).trim_suffix(".0")
		CharacterSkillRoster.Effect.ITEM_DROP_CHANCE:
			return "随机材料与消耗品掉落概率提高 %s%%，不影响固定奖励、掉落数量或金币。" % String.num(amount, 2).trim_suffix(".0")
		CharacterSkillRoster.Effect.BOSS_VULNERABILITY:
			return "本场对敌方Boss造成的伤害提高 %s%%。" % String.num(amount, 2).trim_suffix(".0")
		CharacterSkillRoster.Effect.COLD_PROJECTILE_DAMAGE:
			return "友方寒冰类弹丸造成的伤害提高 %s%%。" % String.num(amount, 2).trim_suffix(".0")
		CharacterSkillRoster.Effect.PLANT_ATTACK_SPEED:
			return "友方植物的攻击速度提高 %s%%。" % String.num(amount, 2).trim_suffix(".0")
		CharacterSkillRoster.Effect.PLANTING_SKILL_RECHARGE:
			return "每成功种下一株植物，所有角色主动技能剩余冷却减少 %s 秒。" % String.num(amount, 2).trim_suffix(".0")
		CharacterSkillRoster.Effect.FRIENDLY_DAMAGE_REDUCTION:
			return "友方植物、友方屏障及魅惑友军受到的常规战斗伤害降低%s%%。" % String.num(amount, 2).trim_suffix(".0")
		CharacterSkillRoster.Effect.PLANT_REGENERATION:
			return "全场存活植物每秒恢复自身最大生命的%s%%，不足1点的治疗量保留余数。" % String.num(amount, 2).trim_suffix(".0")
		CharacterSkillRoster.Effect.EVE_CHARM:
			return "伊芙的技能每次实际造成伤害后，对存活敌方普通僵尸独立追加%s%%魅惑判定。" % String.num(amount, 2).trim_suffix(".0")
		CharacterSkillRoster.Effect.EVE_TWIN_STAR:
			return "每%s秒随机召唤一颗流星，命中造成%d点伤害并向附近敌人分裂四颗小星，每颗%d点伤害。" % [String.num(CharacterSkillRoster.periodic_interval(skill, rank), 2).trim_suffix(".0"), roundi(amount), roundi(amount * 0.1)]
		CharacterSkillRoster.Effect.DON_BLOODFEAST:
			return "自身技能每累计使敌人实际损失10点本体生命，场上每株存活友方植物恢复%d点生命。" % roundi(amount)
		CharacterSkillRoster.Effect.DON_MANAGER:
			return "携带该角色且已学习本被动，每累计6场正式战斗胜利，随机将一个已学习且未满级的自身技能提升一级。各等级效果相同。"
	return ""
