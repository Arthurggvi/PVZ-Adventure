## 商店与铁匠按页取用现有立绘和独立工具；不向自动加载对象增加纹理缓存。
extends RefCounted
class_name RiftCommerceArt

## 此次专用美术的稳定资源根。
const ROOT: String="res://assets/rift/ui/commerce/"

## [param state] 权威构筑，[param record] 实例或冻结货品，[param is_book] 书本身份。返回适合放大的原有立绘。
static func item_texture(state: RiftRunState,record: Dictionary,is_book: bool=false) -> Texture2D:
	if record.is_empty(): return null
	if is_book: return RiftUiArt.texture("book")
	var key: String=RiftUiArt.card_key(state.build,record) # 唯一注册的品种美术键。
	return RiftUiArt.portrait(key)

## [param key] 工具或导航身份。所有路径均由白名单解析。
static func icon(key: String) -> Texture2D:
	var mapped: String={"back":"back","leave":"back","inventory":"bag","save":"pause","contracts":"trial"}.get(key,"") # 复用已批准的线性导航图标。
	if not mapped.is_empty(): return load("res://assets/rift/ui/route/icon_"+mapped+".svg") as Texture2D
	return RiftUiArt.texture(key)

## [param kind] 正式房间身份。线程预取与实景布局使用同一张底景。
static func backdrop_path(kind: String) -> String:
	return ROOT+("shop_room" if kind=="shop" else "forge_room")+".webp"

## [param parent] 美术宿主，[param kind] 商店或铁匠。返回不会拦截输入的房间底景。
static func backdrop(parent: Control,kind: String) -> TextureRect:
	var picture:=TextureRect.new() # 每个房间只引用一张 1440×810 底景。
	picture.texture=load(backdrop_path(kind)) as Texture2D
	picture.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode=TextureRect.STRETCH_SCALE
	picture.mouse_filter=Control.MOUSE_FILTER_IGNORE
	parent.add_child(picture)
	picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return picture
