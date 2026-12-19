## 当前装修几何的候选与已摆物件共享同一空间轮廓。
extends RefCounted

const Geometry = preload("res://scripts/home/editing/home_decor_geometry.gd")
const Mount = preload("res://scripts/home/editing/home_decor_mount.gd")
const Crop = preload("res://scripts/home/planting/home_crop_space.gd")

## [param room]、[param point] 与 [param turns] 对应正式安装姿态。
## [param bottom] 已解析承托高度，[param plot] 为成熟占位保留整个生长期。
static func pose(room: StringName, point: Vector2, asset: StringName, turns: int,
		bottom: float, legacy := false, revision := 10) -> Transform3D:
	var root := Mount.local_point(room, point, asset, turns, legacy, revision)
	root.y = bottom
	return Transform3D(Mount.local_basis(room, point, asset, turns, revision), root)

## 目录外包络及作物空间；仅作宽相位，不以整个包络代替分件碰撞。
static func outline(asset: StringName, transform: Transform3D, plot: Dictionary = {}) -> AABB:
	var data: Dictionary = HomeDecorCatalog.ASSETS[asset] # 正式目录的米制模型大小。
	var base := AABB(Vector3(-data.size.x * .5, 0, -data.size.y * .5),
			Vector3(data.size.x, data.height, data.size.y))
	var result := transform * base
	if not plot.is_empty():
		result = result.merge(transform * Crop.bounds(plot))
	return result

## [param transform] 与预览、实物装配一致；[param picking] 不把未来植株当作可选实体。
static func boxes(asset: StringName, transform: Transform3D, plot: Dictionary = {},
		picking := false, legacy := false) -> Array[AABB]:
	var result: Array[AABB] = [] # 只在必要时转换已离线计算的局部实体。
	for box: AABB in Geometry.boxes(asset, Vector2.ZERO, 0, 0., picking, legacy):
		result.append(transform * box)
	if not plot.is_empty() and not picking:
		result.append(transform * Crop.bounds(plot))
	return result

## 将 [param box] 投影到房间 XZ；统一毫米级宽相位余量。
static func rect(box: AABB) -> Rect2:
	return Rect2(Vector2(box.position.x, box.position.z), Vector2(box.size.x, box.size.z)).grow(Geometry.TOLERANCE)

## 搬动件可能来自另一房间；只按稳定身份找到真实作物占位。
static func moving_plot(occupied: Dictionary, moving: String) -> Dictionary:
	if moving.is_empty():
		return {}
	for room: Dictionary in occupied.values():
		if room.has(moving):
			return room[moving].get("plot", {})
	return {}
