## 家具承托面几何。坐标以正式导出模型的底部中心为原点，单位米。
extends RefCounted

## 实物碰撞及底面接触尺寸。
const Geometry = preload("res://scripts/home/editing/home_decor_geometry.gd")
## 正式建模源核验后的稳定层板编号与接触平面。
const ModelSurfaces = preload("res://scripts/home/editing/home_decor_model_surfaces.gd")
## V10 的细化面，旧版数据原样用于迁移。
const Refined = preload("res://scripts/home/editing/home_decor_refined_profiles.gd")
## 软装及坐卧承托面：允许小型摆件和盆栽，不承托大型建筑或电器家具。
const SEATING := [&"lounge_sofa", &"bedroom_bed", &"window_bench", &"kitchen_bench", &"attic_stool", &"bed_end_storage_bench"]
## 各条目依次为承托矩形、相对底部的标高、上方可用高度（0 表示开放至房间顶面）。
## 桌面完整平面与分件实体碰撞相配合；料理台分成避开水槽和灶台的可用区域。
## 书架及挂架的层板分别编号，索引写入存档后不得重排。
const EXTRA := {
	&"lounge_coffee_table": [[Rect2(-.493, -.327, .986, .654), .430, 0.0]],
	&"kitchen_dining_table": [[Rect2(-.60, -.44, 1.20, .88), .752, 0.0]],
	&"attic_desk": [[Rect2(-.661, -.431, 1.322, .862), .694, 0.0]],
	&"starter_carton_sealed": [[Rect2(-.233, -.193, .466, .386), .350, 0.0]],
	&"kitchen_counter": [
		[Rect2(-.29, -.32, .59, .69), .900, 0.0],
		[Rect2(-.29, -1.30, .59, .37), .900, 0.0],
		[Rect2(-.29, 1.10, .59, .20), .900, 0.0],
	],
	&"kitchen_bench": [[Rect2(-.50, -.15, 1.0, .30), .505, 0.0]],
	&"bedroom_bed": [[Rect2(-.69, -.37, 1.38, 1.15), .647, 0.0]],
	&"lounge_sofa": [[Rect2(-.79, -.11, 1.61, .48), .521, 0.0]],
	&"attic_stool": [[Rect2(-.18, -.18, .36, .36), .415, 0.0]],
	&"solid_wood_bookcase": [
		[Rect2(-.47, -.19, .94, .38), 1.784, 0.0],
		[Rect2(.05, -.16, .38, .34), .179, .31],
		[Rect2(-.43, -.16, .46, .34), .540, .30],
		[Rect2(-.06, -.16, .49, .34), .898, .30],
		[Rect2(-.43, -.16, .26, .34), 1.261, .40],
	],
	&"glass_display_cabinet": [
		[Rect2(-.39, -.22, .78, .39), 1.618, 0.0],
		[Rect2(-.36, -.19, .31, .34), .165, .36],
		[Rect2(-.36, -.19, .26, .34), .974, .35],
		[Rect2(.09, -.19, .27, .34), .974, .35],
		[Rect2(-.36, -.19, .72, .34), 1.371, .18],
	],
	&"steel_locker": [[Rect2(-.33, -.24, .66, .43), 1.654, 0.0]],
	&"floating_shelf": [
		[Rect2(-.54, -.12, 1.03, .24), .109, .28],
		[Rect2(-.38, -.12, .91, .21), .480, 0.0],
	],
}

## [param asset] 的全部承托面；原有 top 字段保持索引零，兼容旧档。
static func of_asset(asset: StringName, legacy := false, revision := 10) -> Array:
	var data: Dictionary = HomeDecorCatalog.ASSETS.get(asset, {}) # 目录仍负责旧台面的配置。
	var result: Array = [] # 只有选择或解析承托家具时才构造。
	if data.has("top"):
		result.append([data.top, float(data.top_height), 0.0])
	result.append_array(EXTRA.get(asset, []))
	if not legacy:
		var updates: Dictionary = ModelSurfaces.SURFACES.get(asset, {}) # 已核验的层板覆盖原索引或追加。
		_apply_updates(result, updates)
		if revision >= 10:
			_apply_updates(result, Refined.SURFACES.get(asset, {}))
	return result

## 现有编号只覆盖或追加，不移动旧存档的索引。
static func _apply_updates(result: Array, updates: Dictionary) -> void:
	for index: int in updates:
		if index == result.size():
			result.append(updates[index])
		elif index < result.size():
			result[index] = updates[index]

## [param piece] 的第 [param index] 个可用承托面，含房间局部矩形及真实标高。
static func resolve(piece: Dictionary, index: int, legacy := false, revision := 10) -> Dictionary:
	if piece.is_empty() or not piece.support.is_empty():
		return {}
	var surfaces: Array = piece.surfaces if piece.has("surfaces") else of_asset(piece.asset, legacy, revision) # 解析摆件缓存承托目录。
	if index < 0 or index >= surfaces.size():
		return {}
	var surface: Array = surfaces[index] # 局部矩形、标高、限高。
	var top: Rect2 = surface[0] # 使用实体中心，而不是墙挂物的逻辑格点。
	var center: Vector2 = piece.center + top.get_center().rotated(-float(piece.turns) * PI * .5)
	var detailed := Geometry.detailed(piece.asset, legacy) # 实物分件可直接排除内置装饰与遮挡。
	var full_top := float(surface[1]) >= float(HomeDecorCatalog.ASSETS[piece.asset].height) - Geometry.TOLERANCE
	return {"rect": HomeStarterLayout.placed_rect(center, top.size, piece.turns),
			"height": float(piece.height) + float(surface[1]), "clearance": float(surface[2]), "legacy": legacy, "host": piece.asset, "revision": revision,
			"allow_overhang": (detailed or (not legacy and full_top)) and not Geometry.transparent(piece.asset, legacy)}

## [param asset] 是否可以由真实承托面承担；最终以尺寸、稳定安装类别和净高为准。
static func accepts(asset: StringName) -> bool:
	var data: Dictionary = HomeDecorCatalog.ASSETS.get(asset, {}) # 地毯及固定建筑不是台面物品。
	return not data.is_empty() and data.get("mount", &"") == &"" and not data.get("rug", false)

## [param asset] 能否由 [param host] 的承托类型承担；刚性台面仍按实际尺寸自由摆放。
static func accepts_on(asset: StringName, host: StringName, revision := 10) -> bool:
	if not accepts(asset):
		return false
	if revision < 10 or host not in SEATING:
		return true
	var data: Dictionary = HomeDecorCatalog.ASSETS[asset]
	return asset == &"ceramic_flower_pot" or data.get("tabletop", false) or data.get("group", "") == "毛绒玩具"

## [param asset] 在 [param center]、[param turns] 的真实底面承托范围。
static func contact_rect(asset: StringName, center: Vector2, turns: int, legacy := false) -> Rect2:
	var contact := Geometry.contact(asset, legacy) # 模型局部底面。
	var offset := contact.get_center().rotated(-float(turns) * PI * .5) # 底面可能偏离模型中心。
	return HomeStarterLayout.placed_rect(center + offset, contact.size, turns)

## [param asset] 在 [param top] 上所需的占位。只有明确细分实体的承托者才允许底座外悬。
static func footprint(asset: StringName, center: Vector2, turns: int, top: Dictionary) -> Rect2:
	if top.get("allow_overhang", false):
		return contact_rect(asset, center, turns, top.get("legacy", false))
	return HomeStarterLayout.placed_rect(center, HomeDecorCatalog.size_of(asset), turns)

## [param asset]、[param turns] 能否放进 [param top] 的承托区域及限高。
static func fits(asset: StringName, turns: int, top: Dictionary) -> bool:
	if top.is_empty() or not accepts_on(asset, top.get("host", &""), 8 if top.get("legacy", false) else int(top.get("revision", 10))):
		return false
	var rect := footprint(asset, Vector2.ZERO, turns, top) # 只检验尺寸，落点另行校验。
	var area: Rect2 = top.rect.grow(Geometry.TOLERANCE) # 与正式承托校验共享接触容差。
	var height := float(HomeDecorCatalog.ASSETS[asset].height) # 实体高度。
	return rect.size.x <= area.size.x and rect.size.y <= area.size.y \
			and (top.clearance <= 0.0 or height <= float(top.clearance))

## [param asset]、[param turns] 在 [param top] 上的合法中心范围（已含接触容差）。
## 无法承托时返回空字典；边界相等表示只剩一条或一个合法中心。
static func center_bounds(asset: StringName, turns: int, top: Dictionary) -> Dictionary:
	if not fits(asset, turns, top):
		return {}
	var contact := footprint(asset, Vector2.ZERO, turns, top) # 以原点计算偏心底面。
	var area: Rect2 = top.rect.grow(Geometry.TOLERANCE) # 与最终校验完全一致。
	return {"low": area.position - contact.position, "high": area.end - contact.end}

## [param point] 在 [param top] 内最接近的可承托整数格点；无格点时返回无穷。
static func fit_center(asset: StringName, turns: int, point: Vector2, top: Dictionary) -> Vector2:
	var bounds := center_bounds(asset, turns, top) # 统一候选范围和正式判定。
	if bounds.is_empty():
		return Vector2.INF
	var grid := HomeStarterLayout.SURFACE_GRID # 台面持久坐标精度。
	var low := (Vector2(bounds.low) / grid - Vector2.ONE * .0001).ceil() * grid
	var high := (Vector2(bounds.high) / grid + Vector2.ONE * .0001).floor() * grid
	if low.x > high.x or low.y > high.y:
		return Vector2.INF
	return HomeStarterLayout.snap(point, true).clamp(low, high)
