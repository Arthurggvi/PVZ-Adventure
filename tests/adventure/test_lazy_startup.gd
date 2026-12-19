## 启动及单卡装配契约；身份查询不应实体化卡面模板。
extends Node

func _ready() -> void:
	get_tree().create_timer(12.0).timeout.connect(func(): get_tree().quit(1))
	_run.call_deferred()

func _run() -> void:
	if not _expect(not AllCards.is_catalog_materialized(), "AllCards was eagerly materialized"):
		return
	var plant_type := CharacterRegistry.PlantType.P001PeaShooterSingle
	var info: Dictionary = CharacterRegistry.PlantInfo[plant_type]
	if not _expect(info[CharacterRegistry.PlantInfoAttribute.PlantScenes] is String, "plant scene not a path"):
		return
	if not _expect(info[CharacterRegistry.PlantInfoAttribute.PlantConditionResource] is String,
			"plant condition not a path"):
		return
	if not _expect(Global.character_registry.get_plant_scene(plant_type) is PackedScene, "plant scene unresolved"):
		return
	if not _expect(Global.character_registry.get_plant_info(plant_type,
			CharacterRegistry.PlantInfoAttribute.PlantConditionResource) is ResourcePlantCondition,
			"planting condition unresolved"):
		return
	if not _expect(Global.character_registry.get_zombie_info(
			CharacterRegistry.ZombieType.Z001Norm, CharacterRegistry.ZombieInfoAttribute.ZombieScenes) is PackedScene,
			"zombie scene unresolved"):
		return
	if not _expect(Global.character_registry.get_zombie_boss_info(
			CharacterRegistry.ZombieBossType.ZB001Doctor,
			CharacterRegistry.ZombieBossInfoAttribute.BossScenes) is PackedScene, "boss scene unresolved"):
		return
	if not _expect(SceneRegistry.SUN is PackedScene, "legacy scene registry API broken"):
		return
	if not _expect(not AllCards.is_catalog_materialized(), "static registries loaded cards"):
		return
	var references: Array[ResourceCardReference] = AllCards.get_references(
		ResourceCardReference.CardType.Plant)
	if not _expect(not references.is_empty(), "lazy catalogue references empty"):
		return
	if not _expect(not AllCards.is_catalog_materialized(), "metadata query materialized card templates"):
		return
	if not _expect(AllCards.get_template(references[0]) != null, "catalogue template absent"):
		return
	if not _expect(AllCards.is_catalog_materialized(), "requested card template not materialized"):
		return
	var card: Card = AllCards.create_card(references[0])
	if not _expect(card != null, "card copy failed"):
		return
	card.free()
	if not _normal_card_background():
		return
	print("PASS: lazy startup resources, legacy registry API and card templates")
	get_tree().quit(0)

## 检查普通卡的场景默认值、进树后重选和旧资源路径都保留原画整幅纹理。
func _normal_card_background() -> bool:
	var source := load("res://assets/image/ui/ui_card/SeedPacket_Larger.png") as CompressedTexture2D # 引擎由原图选择目标平台的导入结果。
	var legacy := load("res://resources/card_bg/01Norm.tres") as AtlasTexture # 旧工程和保存的资源引用沿用此路径和 UID。
	if not _expect(source != null and legacy != null and legacy.atlas == source and legacy.get_size() == source.get_size()
			and load("uid://bnlu4gj7hi2m2") == legacy, "legacy packet resolves the complete imported texture"):
		return false
	var scene := load("res://scenes/ui/all_cards/card_base.tscn") as PackedScene # 从真实基础卡场景验证默认布局。
	var card := scene.instantiate() as CardBase # 就绪时按这张普通植物卡的身份重新选背景。
	var background := card.get_node(^"CardBg") as TextureRect # 入树前尚未执行卡牌的 @onready。
	var default_matches: bool = background.texture == source # 同时检查场景和字典两条依赖。
	background.texture = CardBase.CARD_BG_MAP[CardBase.E_CardBg.CB03Gray]
	card.card_reference = ResourceCardReference.create(ResourceCardReference.CardType.Plant, CharacterRegistry.PlantType.P001PeaShooterSingle)
	add_child(card)
	var ready_matches: bool = card.card_bg.texture == source # 正常选卡必须恢复同一实物纹理。
	card.free()
	return _expect(default_matches and ready_matches, "default and selected normal card share the source packet")


func _expect(condition: bool, description: String) -> bool:
	if not condition:
		push_error("FAIL startup architecture: " + description)
		get_tree().quit(1)
	return condition
