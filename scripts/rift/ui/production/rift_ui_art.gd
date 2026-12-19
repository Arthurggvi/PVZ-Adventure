## 正式美术资源门面。只有路径常量；纹理生命周期属于当前场景/页面。
extends RefCounted
class_name RiftUiArt

const ROOT: String="res://assets/rift/ui/"
## 稳定展示身份映射到现行印版/房间相片；禁止重新引入第一代界面图集。
const CURRENT: Dictionary={
	"background":"route/table.webp", "rift":"launch/card.webp",
	"card_back":"commerce/v3/handheld/cotton_back.webp",
	"socket":"assembly_recess.webp", "book":"commerce/v3/handheld/cotton_cover.webp",
	"combat":"route/front_combat.webp", "elite":"route/front_elite.webp",
	"shop":"route/front_shop.webp", "blacksmith":"route/front_blacksmith.webp",
	"event":"route/front_event.webp", "boss":"route/back_elite.webp",
	"victory":"route/front_combat.webp", "defeat":"route/back_combat.webp",
}

## [param key] 稳定视觉身份，只允许已登记的现行目录。
static func uri(key: String) -> String:
	if CURRENT.has(key): return ROOT+str(CURRENT[key])
	if key.begins_with("base_") or key.begins_with("ammo_"):
		return ROOT+"icons/"+key+".webp"
	return ""

## [param key] 放大阅读的物件；基座采用正式商店大立绘，弹药沿用当前实弹图。
static func portrait(key: String) -> Texture2D:
	if key.begins_with("base_"):
		var path: String=ROOT+"portraits/"+key+".webp"
		if ResourceLoader.exists(path,"Texture2D"): return load(path) as Texture2D
	return texture(key)

## 按需解析现有资源；不保留跨场景强引用或预加载目录。
static func texture(key: String) -> Texture2D:
	var path: String=uri(key)
	return load(path) as Texture2D if not path.is_empty() and ResourceLoader.exists(path,"Texture2D") else null

## [param build] 权威构筑目录，[param record] 实例或商品冻结记录。只返回身份，不加载。
static func card_key(build: RiftBuildState,record: Dictionary) -> String:
	match str(record.get("kind","")):
		"base":
			return "base_%d"%int(build.catalog.bases[record.definition].species)
		"projectile":
			return "ammo_"+str(record.definition)
	return ""

## [param parent] 视觉宿主，[param key] 已登记素材，[param extent] 布局范围。
static func picture(parent: Node,key: String,extent: Vector2) -> TextureRect:
	var art:=TextureRect.new()
	art.texture=texture(key)
	art.custom_minimum_size=extent
	art.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	art.mouse_filter=Control.MOUSE_FILTER_IGNORE
	parent.add_child(art)
	return art
