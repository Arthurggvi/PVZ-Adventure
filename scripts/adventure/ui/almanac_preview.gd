## 图鉴动态待机展示；静态缩略图与构图由公共轻量组件承担。
extends RefCounted

## 兼容图鉴详情所用身份门面。
const Source = preload("res://scripts/adventure/ui/character_preview_source.gd")
## 静态缩略图为所有入口共用的实现。
const StaticArt = preload("res://scripts/adventure/ui/character_static_preview.gd")
## 只有动态植物详情需要全体转职外观。
const PromotionCatalog = preload("res://scripts/adventure/plant_art/promotion_art_catalog.gd")

## [param parent]、[param kind]、[param type_id]、[param bounds]、[param tier] 兼容旧图鉴详情调用。
static func draw_thumbnail(parent: Control, kind: String, type_id: int, bounds: Rect2, tier: int = 1) -> bool:
	return StaticArt.draw_thumbnail(parent, kind, type_id, bounds, tier)

## 在 [param parent] 的 [param bounds] 中展示 [param kind]、[param type_id]、[param tier] 的角色待机。
## 复用原版展示初始化和冒险阶级美术；场景缺失或没有可用图像时回退为卡面。
static func draw_idle(parent: Control, kind: String, type_id: int, tier: int, bounds: Rect2) -> bool:
	var packed: PackedScene = Source.scene_for(kind, type_id) # 实战和图鉴共用注册场景。
	if packed == null:
		return StaticArt.draw_static(parent, kind, type_id, tier, bounds)
	var source: Node = packed.instantiate() # 每次切换创建独立实例。
	var character := source as Character000Base # 仅角色场景支持 IsShow 生命周期。
	if character == null:
		source.free()
		return StaticArt.draw_static(parent, kind, type_id, tier, bounds)
	character.character_init_type = Character000Base.E_CharacterInitType.IsShow
	character.is_show = true
	character.is_idle = true
	if character is Plant000Base:
		character.plant_type = type_id as CharacterRegistry.PlantType
		if tier > 1:
			# 二阶对应一转。图鉴用所选阶级创建外观，和战斗共用角色场景。
			var body := character.get_node_or_null(^"Body/BodyCorrect") as Node2D
			if not PromotionCatalog.apply_body(body, type_id, tier - 1):
				character.free()
				push_error("图鉴转职外观装配失败：%d/%d" % [type_id, tier - 1])
				return StaticArt.draw_static(parent, kind, type_id, tier, bounds)
	elif character is Zombie000Base:
		var id: StringName = Source.tier_id(tier) # 供预览读取阶级美术和色调。
		character.zombie_type = type_id as CharacterRegistry.ZombieType
		if type_id == CharacterRegistry.ZombieType.Z008Football:
			# 入树时由橄榄球僵尸按阶级显示背旗，复用实战的旗帜贴图和挂点。
			character.adventure_tier_id = id
		if not AdventureZombieTierArt.apply(character, id):
			character.modulate = AdventureZombieTierCatalog.get_tier(id).get("tint", Color.WHITE)
	parent.add_child(character)
	# 应用待机首帧的姿态，再按实际可见精灵计算边界。
	if character.anim_component is AnimComponentNorm:
		character.anim_component.animation_tree.advance(0.0)
	elif character.anim_component is AnimComponentPlayer:
		character.anim_component.animation_player.advance(0.0)
	var skip_branch := Callable() # 默认使用全部可见部件计算构图。
	if character is Zombie021Bungi:
		var cords: Node2D = character.bungee_cords # 绳索跟随待机动画，由详情画框裁剪上方的部分。
		skip_branch = func(node: Node) -> bool: return node == cords
	if not StaticArt.fit_visual(character, bounds, skip_branch):
		parent.remove_child(character)
		character.queue_free()
		return StaticArt.draw_static(parent, kind, type_id, tier, bounds)
	return true
