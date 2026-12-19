## 由真实 Card 场景生成研究室专用图集及只读成长属性索引，不把价格、星章烘焙进去。
extends Node

const CELL := Vector2i(100, 140)
const COLS := 8
const PAD := 2

func _ready() -> void:
	call_deferred("_bake")

func _bake() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1 or DisplayServer.get_name() == "headless":
		push_error("需要图形后端和输出目录。")
		get_tree().quit(1)
		return
	var output: String = args[0]
	if DirAccess.make_dir_recursive_absolute(output) != OK:
		get_tree().quit(1)
		return
	var catalog := get_tree().root.get_node("AllCards")
	var refs: Array[ResourceCardReference] = []
	for ref: ResourceCardReference in catalog.get_references(ResourceCardReference.CardType.Plant):
		if PlantCardInstance.is_plant_type(ref.content_id):
			refs.append(ref)
	refs.sort_custom(func(a: ResourceCardReference, b: ResourceCardReference) -> bool: return a.content_id < b.content_id)
	var ids: Array[int] = []
	var traits: Dictionary = {}
	for ref: ResourceCardReference in refs:
		ids.append(ref.content_id)
		traits[str(ref.content_id)] = _traits(ref.content_id)
	var pitch := CELL + Vector2i.ONE * PAD * 2
	var dimensions := Vector2i(COLS * pitch.x, ceili(float(refs.size()) / COLS) * pitch.y)
	for rank: int in range(5):
		var views: Array[SubViewport] = []
		for i: int in refs.size():
			# 每格独立渲染：较大的转职饰物不得覆盖相邻卡面。
			var viewport := SubViewport.new()
			viewport.transparent_bg = true
			viewport.disable_3d = true
			viewport.size = CELL
			viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
			add_child(viewport)
			views.append(viewport)
			var card: Card = catalog.create_card(refs[i], Card.CardContext.Catalog)
			if card == null:
				push_error("缺少卡面 %d" % ids[i])
				get_tree().quit(1)
				return
			viewport.add_child(card)
			card.show()
			card.set_process(false)
			card.size = Vector2(50, 70)
			card.scale = Vector2(2, 2)
			card.position = Vector2.ZERO
			card.cost.hide()
			if rank > 0 and not Card.apply_promotion_appearance(card.character_static, ids[i], rank):
				push_error("无法绘制 %d 第%d转" % [ids[i], rank])
				get_tree().quit(1)
				return
		for frame: int in 3:
			await RenderingServer.frame_post_draw
		var atlas := Image.create_empty(dimensions.x, dimensions.y, false, Image.FORMAT_RGBA8)
		for i: int in views.size():
			var image: Image = views[i].get_texture().get_image()
			image.convert(Image.FORMAT_RGBA8)
			if image.is_empty() or not image.get_used_rect().has_area():
				push_error("空卡面 %d 第%d转" % [ids[i], rank])
				get_tree().quit(1)
				return
			_straight_alpha(image)
			atlas.blit_rect(image, Rect2i(Vector2i.ZERO, CELL), Vector2i(i % COLS, i / COLS) * pitch + Vector2i.ONE * PAD)
		if atlas.save_png(output.path_join("rank_%d.png" % rank)) != OK:
			get_tree().quit(1)
			return
		for viewport: SubViewport in views:
			remove_child(viewport)
			viewport.free()
		print("RESEARCH_BAKE rank=", rank, " count=", ids.size())
	var manifest := FileAccess.open(output.path_join("manifest.json"), FileAccess.WRITE)
	if manifest == null:
		get_tree().quit(1)
		return
	manifest.store_string(JSON.stringify({"ids": ids, "columns": COLS, "width": CELL.x, "height": CELL.y, "padding": PAD, "traits": traits}))
	manifest.close()
	print("RESEARCH_BAKE_PASS")
	get_tree().quit(0)

## 透明视口的 RGB 是预乘结果；恢复普通 UI 纹理的直通 alpha。
func _straight_alpha(image: Image) -> void:
	for y: int in image.get_height():
		for x: int in image.get_width():
			var pixel := image.get_pixel(x, y)
			if pixel.a > 0.001 and pixel.a < 0.999:
				image.set_pixel(x, y, Color(clampf(pixel.r / pixel.a, 0, 1), clampf(pixel.g / pixel.a, 0, 1), clampf(pixel.b / pixel.a, 0, 1), pixel.a))
	image.fix_alpha_edges()

## 原强化信息区的 SceneState 检查移到构建阶段；索引不复制战斗倍率。
func _traits(species: int) -> Dictionary:
	var path: String = CharacterRegistry.PlantInfo[species][CharacterRegistry.PlantInfoAttribute.PlantScenes]
	var scene: PackedScene = load(path) as PackedScene
	assert(scene != null, "植物场景缺失")
	var state: SceneState = scene.get_state()
	var traits := {"attack": false, "sun": false}
	while state != null:
		for index: int in state.get_node_count():
			match state.get_node_name(index):
				&"AttackComponent": traits.attack = true
				&"CreateSunComponent": traits.sun = true
		state = state.get_base_scene_state()
	return traits
