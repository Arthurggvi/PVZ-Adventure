## 推进界面的统一视觉参数与按页资源入口；不创建全局纹理缓存。
extends RefCounted
class_name RiftRouteConfig

## 与独立动画相同的设计画布，实际视口只进行一次等比缩放。
const DESIGN: Vector2 = Vector2(1920,1080)
## 当前页面独占的素材目录，不加入 Bootstrap 静态依赖。
const ART: String = "res://assets/rift/ui/route/"
## 三张实体牌的固定中心与微倾角，单位为设计像素与弧度。
const POSES: Array[Dictionary] = [{"x":515.0,"y":568.0,"rz":-0.052},{"x":960.0,"y":554.0,"rz":0.006},{"x":1405.0,"y":570.0,"rz":0.052}]
## 主文字与辅助文字保持低饱和中性灰绿。
const INK: Color = Color("d2d7ca")
## 不承担主操作的文字和图标颜色。
const MUTED: Color = Color("a5b09f")
## 相邻房间共享衬线字和已栅格化字形；最后一个使用者释放时，字体也可回收。
static var _active_font: WeakRef

## [param key] 当前页素材名；仅页面创建时调用，返回可释放纹理引用。
static func texture(key: String) -> Texture2D:
	return load(texture_path(key)) as Texture2D

## [param choices] 当前冻结路线。正面插画在选牌时加载，不属于入场。
static func arrival_resources(choices: Array[Dictionary]) -> PackedStringArray:
	var paths := PackedStringArray([texture_path("table"), texture_path("shadow"), ART + "RiftSerif.otf"]) # 与静止桌面使用同一套资源。
	for index: int in range(mini(3, choices.size())): # 仅收集可见的前至多三张牌。
		paths.append(texture_path("back_" + str(choices[index].kind)))
	return paths

## [param key] 无扩展名的桌面纹理键，后台准备与正式绘制共用路径。
static func texture_path(key: String) -> String:
	return ART + key + ".webp"

## [param key] 工具图标名称，返回独立无底 SVG 图标。
static func icon(key: String) -> Texture2D:
	return load(ART+"icon_"+key+".svg") as Texture2D

## 当前页面的衬线字；稀有动态字回退到系统中文字体。
static func font() -> Font:
	var active: Font = _active_font.get_ref() if _active_font!=null else null # 书页与路线交接时无需重建同一回退和字形。
	if active!=null:
		return active
	var face: FontFile = load(ART+"RiftSerif.otf") as FontFile # 只含本页常用字的轻量字体。
	var fallback := SystemFont.new() # 动态主题名与错误信息的系统字体回退。
	fallback.font_names = PackedStringArray(["Noto Serif CJK SC","SimSun","Microsoft YaHei"])
	active = fallback
	if face!=null:
		var local_face: FontFile = face.duplicate() as FontFile # 不修改资源缓存中的共享字体。
		local_face.fallbacks = [fallback]
		active = local_face
	_active_font = weakref(active)
	return active

## [param parent] 标签宿主，[param value] 文字，[param position] 左上角，[param extent] 文字区域，[param font_size] 设计字号。
static func caption(parent: Node,value: String,position: Vector2,extent: Vector2,font_size: int=26) -> Label:
	var label := Label.new() # 无框文字，只在有上下文时显示。
	label.text = value
	label.position = position
	label.size = extent
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font",font())
	label.add_theme_font_size_override("font_size",font_size)
	label.add_theme_color_override("font_color",INK)
	parent.add_child(label)
	return label
