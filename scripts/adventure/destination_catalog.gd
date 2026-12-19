## 将航海图配置转换成展示目录；业务路由许可由代码注册，配置文字不执行。
extends RefCounted

## 首次打开航海图时唯一的展示资源根目录。
const ROOT := "res://assets/adventure/destination_picker/v1_2/"
## 航海图内天梯的稳定目的地 ID。
const LADDER := "ladder"
## 林溪是独立的正式关卡，沿用航图本身的开放条件。
const STREAM := "sunlit_stream"
## 阴霾的海图锚点。
const HAZE := "haze"
## 已实现地区的动作契约，选择器与导航层共用此许可。
const ROUTES := {
	"zombie_island": "reuse_existing_zombie_island_entry",
	"wonderland": "open_wonderland_map",
	"midnight_city": "enter_midnight_city",
	"carnival": "enter_carnival",
	"clock_tower": "enter_clock_tower",
	STREAM: "enter_sunlit_stream",
	HAZE: "enter_haze",
	"town": "return_to_main_menu",
	"rift": "open_rift",
	LADDER: "open_ladder",
}
## 最近一次布局错误，交给地图加载反馈。
var error_message := ""
## 本次验证通过的布局纹理路径；不加载资源，不跨界面缓存。
var resource_paths := PackedStringArray()

## 返回已验证的航海图、可见目的地和归一化坐标；损坏时返回空字典。
func load_layout() -> Dictionary:
	error_message = ""
	resource_paths.clear()
	var parser := JSON.new() # 错误交给原入口恢复流程。
	if parser.parse(FileAccess.get_file_as_string(ROOT + "layout.json")) != OK:
		return _invalid("航海图布局缺失或格式错误。")
	var data: Variant = parser.data # 图钉和航线只采用第 4 版归一化格式。
	if not data is Dictionary or data.get("schema_version") != 4 or not data.get("destinations") is Array:
		return _invalid("航海图布局版本无效。")
	var chart_path: String = _texture_path(data.get("chart")) # 所有可见目的地共享一张海图。
	if chart_path.is_empty():
		return _invalid("航海图底图缺失。")
	var paths := PackedStringArray([chart_path]) # 校验完成后才将路径交给后台批次。
	var visible: Array[Dictionary] = [] # 只展示通过入口许可的目的地。
	var seen := {} # 重复 ID 会产生歧义，即使其中一项当前不开放也无法接受。
	for entry: Variant in data.destinations: # 配置顺序同时供键盘焦点环使用。
		if not entry is Dictionary or not entry.get("id") is String or not ROUTES.has(entry.id) \
			or seen.has(entry.id) or not entry.get("name") is String or str(entry.name).is_empty() \
			or not entry.get("description") is String or not entry.get("enabled") is bool \
			or entry.get("selection_action") != ROUTES[entry.id] or not _normalised(entry.get("anchor"), 2):
			return _invalid("航海图目的地配置无效。")
		seen[entry.id] = true
		if not _available(entry.id):
			continue
		if entry.has("poster"):
			var poster_path: String = _texture_path(entry.poster) # 地区可提供独立的原画缩略图。
			if poster_path.is_empty():
				return _invalid("航海图目的地图像缺失：" + str(entry.id))
			if not paths.has(poster_path):
				paths.append(poster_path)
		elif not _normalised(entry.get("poster_crop"), 4):
			return _invalid("航海图目的地裁切无效：" + str(entry.id))
		else:
			var crop: Array = entry.poster_crop # 左上角与宽高不得超出海图。
			if crop[2] <= 0 or crop[3] <= 0 or crop[0] + crop[2] > 1.0001 or crop[1] + crop[3] > 1.0001:
				return _invalid("航海图目的地裁切超界：" + str(entry.id))
		var raw_course: Variant = entry.get("course", []) # 当前港口到目标点的手工航线，城镇自身为空。
		if not raw_course is Array:
			return _invalid("航海图航线格式无效：" + str(entry.id))
		for point: Variant in raw_course: # 每个过渡点都必须位于海图上。
			if not _normalised(point, 2):
				return _invalid("航海图航点超界：" + str(entry.id))
		visible.append(entry)
	if not seen.has("zombie_island") or not seen.has("town"):
		return _invalid("航海图基本目的地缺失。")
	resource_paths = paths
	data.destinations = visible
	return data

## [param destination] 必须同时通过配置开放与正式构建的路由许可。
static func can_enter(destination: Dictionary) -> bool:
	var id: String = str(destination.get("id", "")) # 路由键来自调用方或已验证目录。
	return _available(id) and destination.get("enabled", false) == true and ROUTES.has(id) \
		and ROUTES[id] == destination.get("selection_action")

## 返回已登记目的地的入口许可；独立模式仍检查当前档案资格。
static func _available(id: String) -> bool:
	match id:
		LADDER: return LadderEntry.is_available()
		"rift": return RiftModeAccess.available()
		"wonderland", "midnight_city", "carnival", "clock_tower":
			return Global.save_service != null and Global.save_service.is_current_profile_loaded() \
				and AdventureStageCatalog.wonderland_unlocked(Global.global_game_state.adventure_state)
		_: return ROUTES.has(id)

## 兼容原版独立卡片场景使用的 [param values] 四元矩形；新图钉使用归一化世界坐标。
static func rect(values: Array) -> Rect2:
	return Rect2(values[0], values[1], values[2], values[3])

## [param asset] 只能引用本包内的正式贴图；返回已经通过检查的资源路径。
func _texture_path(asset: Variant) -> String:
	if not asset is String or not asset.begins_with("art/") or ".." in asset \
		or not (asset.ends_with(".webp") or asset.ends_with(".png")):
		return ""
	var path: String = ROOT + asset # 和同批资源准备共用此路径。
	return path if ResourceLoader.exists(path, "Texture2D") else ""

## [param value] 必须包含 [param count] 个范围在 0–1 内的数值。
func _normalised(value: Variant, count: int) -> bool:
	if not value is Array or value.size() != count:
		return false
	for number: Variant in value: # Godot JSON 读取整数或浮点。
		if (not number is float and not number is int) or not is_finite(float(number)) or number < 0 or number > 1:
			return false
	return true

## 保存 [param message] 并返回空目录，由宿主继续提供可关闭错误反馈。
func _invalid(message: String) -> Dictionary:
	error_message = message
	return {}
