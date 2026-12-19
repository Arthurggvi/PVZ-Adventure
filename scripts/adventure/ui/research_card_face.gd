## 研究室专用静态卡面。图集由原始卡牌场景离线烘焙，价格和星级来自真实快照。
extends Control

const ROOT := "res://assets/adventure/ui/research_cards/"
const StarArt = preload("res://scripts/adventure/ui/star_badge_art.gd")
const StarBadge = preload("res://scripts/adventure/ui/star_badge_view.gd")
const SIZE := Vector2(50, 70)
static var _manifest: Dictionary = {}
static var _species_indexes: Dictionary[int, int] = {}
static var _font: SystemFont

## 仅固定美术元数据跨窗口共享；纹理由展示层和有限资源队列持有。
static func _layout() -> Dictionary:
	if _manifest.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(ROOT + "manifest.json"))
		if parsed is Dictionary:
			_manifest = parsed
			var ids: Array = _manifest.get("ids", [])
			for index: int in ids.size():
				_species_indexes[int(ids[index])] = index
	return _manifest

static func tier(record: Dictionary) -> int:
	for rank: int in range(4, 0, -1):
		if not str(record.get("promotion_%d" % rank, "")).is_empty():
			return rank
	return 0

static func atlas_path(rank: int) -> String:
	return ROOT + "rank_%d.png" % clampi(rank, 0, 4)

static func has_species(species: int) -> bool:
	_layout()
	return _species_indexes.has(species)

## 只读属性索引由卡面构建工具从原场景继承链生成。
static func traits(species: int) -> Dictionary:
	return _layout().get("traits", {}).get(str(species), {})

static func paths(record: Dictionary) -> PackedStringArray:
	var result := PackedStringArray()
	if not has_species(int(record.get("plant_type", 0))):
		return result
	result.append(atlas_path(tier(record)))
	var animate: bool = not (is_instance_valid(Global.config_service) and Global.config_service.optional_rendering_disabled)
	result.append_array(StarArt.resource_paths(int(record.get("stars", 0)), animate))
	return result

## 使用原卡牌的费用计算接口，不另设一张战斗数值表。
static func _sun_cost(record: Dictionary) -> int:
	var species: int = int(record.plant_type)
	var base: int = Global.character_registry.get_plant_info(species as CharacterRegistry.PlantType, CharacterRegistry.PlantInfoAttribute.SunCost)
	if not record.has("uid"):
		return base
	var profile: PlantSpawnProfile = AdventureBattleAdapter.profile_for(record)
	if profile == null:
		return base
	var cooldown: float = Global.character_registry.get_plant_info(species as CharacterRegistry.PlantType, CharacterRegistry.PlantInfoAttribute.CoolTime)
	return int(profile.card_stats(base, cooldown).get("sun_cost", base))

static func _cost_font() -> SystemFont:
	if _font == null:
		_font = SystemFont.new()
		_font.font_names = PackedStringArray(["Sans-Serif"])
		_font.font_weight = 500
		_font.hinting = TextServer.HINTING_NORMAL
		_font.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED
	return _font

## 以与旧 Card 一致的 50×70 坐标绘制，避免缩略图比例或星章位置改变。
func configure(record: Dictionary) -> void:
	size = SIZE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var layout: Dictionary = _layout()
	var index: int = _species_indexes.get(int(record.get("plant_type", 0)), -1)
	if index < 0:
		push_error("研究室卡面图集缺少物种：" + str(record.get("plant_type", 0)))
		return
	var page: Texture2D = load(atlas_path(tier(record))) as Texture2D
	if page == null:
		return
	var columns: int = int(layout.columns)
	var width: int = int(layout.width)
	var height: int = int(layout.height)
	var pad: int = int(layout.padding)
	var region := AtlasTexture.new()
	region.atlas = page
	region.region = Rect2(index % columns * (width + pad * 2) + pad,
		floori(float(index) / columns) * (height + pad * 2) + pad, width, height)
	region.filter_clip = true
	var art := TextureRect.new()
	art.texture = region
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_SCALE
	art.size = SIZE
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(art)
	var cost := Label.new()
	cost.position = Vector2(2.5, 54.6)
	cost.size = Vector2(30, 11.9)
	cost.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	cost.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	cost.add_theme_font_override("font", _cost_font())
	cost.add_theme_font_size_override("font_size", 10)
	cost.add_theme_color_override("font_color", Color.BLACK)
	cost.add_theme_color_override("font_shadow_color", Color.TRANSPARENT)
	cost.add_theme_color_override("font_outline_color", Color.TRANSPARENT)
	cost.text = str(_sun_cost(record))
	cost.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(cost)
	var stars: int = int(record.get("stars", 0))
	if stars > 0:
		var badge := StarBadge.new()
		add_child(badge)
		badge.configure(stars)

## [param bounds] 指定父控件中的实际目标区域，所有卡面等比适配。
static func mount(parent: Control, record: Dictionary, bounds: Rect2) -> Control:
	var face: Control = new()
	parent.add_child(face)
	face.configure(record)
	var factor: float = minf(bounds.size.x / SIZE.x, bounds.size.y / SIZE.y)
	face.scale = Vector2.ONE * factor
	face.position = bounds.get_center() - SIZE * factor * 0.5
	return face
