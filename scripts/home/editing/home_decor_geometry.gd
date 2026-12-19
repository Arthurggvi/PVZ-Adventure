## 装修实体几何。家具底部中心坐标与离线模型编译器一致，单位米。
## 有明确腿、台板与内置装饰的桌具采用分件包络；未细分的实物仍使用目录完整包络。
extends RefCounted

## 模型源生成的数据是当前版本权威定义；原手工轮廓仅保留未生成资产及 V8 迁移。
const ModelSolids = preload("res://scripts/home/editing/home_decor_model_solids.gd")
const ModelContacts = preload("res://scripts/home/editing/home_decor_model_contacts.gd")
## V10 明确可压缩织物装饰的实体轮廓；V9 表保持冻结。
const Refined = preload("res://scripts/home/editing/home_decor_refined_profiles.gd")
## 同一米制接触容差供承托、碰撞和初始搜索使用。
const TOLERANCE := .002

## 已发布 V8 的数据冻结于独立模块，不复制算法。
const Legacy = preload("res://scripts/home/editing/home_decor_legacy_geometry.gd")
## [param asset] 的底面接触矩形，未专门定义时保守采用完整家具宽深。
static func contact(asset: StringName, legacy := false) -> Rect2:
	var size := HomeDecorCatalog.size_of(asset) # 实际模型包络。
	return Legacy.CONTACTS.get(asset, ModelContacts.CONTACTS.get(asset, Rect2(-size * .5, size)) if not legacy else Rect2(-size * .5, size))

## [param asset] 是否具备可验证的分件碰撞。
static func detailed(asset: StringName, legacy := false) -> bool:
	return Legacy.SOLIDS.has(asset) or (not legacy and ModelSolids.SOLIDS.has(asset))

## [param asset] 的固定局部实体；[param legacy] 只在 V8 兼容解码使用。
static func _solids(asset: StringName, legacy: bool, revision: int) -> Array:
	if not legacy and revision >= 10 and Refined.SOLIDS.has(asset):
		return Refined.SOLIDS[asset]
	return ModelSolids.SOLIDS.get(asset, Legacy.SOLIDS.get(asset, [])) if not legacy else Legacy.SOLIDS.get(asset, [])

## [param asset] 的独立透明板；生成轮廓覆盖时同时替换旧透明数据。
static func _transparent(asset: StringName, legacy: bool) -> Array:
	if not legacy and ModelSolids.SOLIDS.has(asset):
		return ModelSolids.TRANSPARENT.get(asset, [])
	return Legacy.TRANSPARENT_SOLIDS.get(asset, [])

## 将 [param asset] 的实体几何按 [param center]、[param turns] 及 [param bottom] 放入房间。[param picking] 排除透明玻璃。
static func boxes(asset: StringName, center: Vector2, turns: int, bottom: float, picking := false, legacy := false, revision := 10) -> Array[AABB]:
	var result: Array[AABB] = [] # 一次候选计算或存档解析，不扫描任何模型顶点。
	var data: Dictionary = HomeDecorCatalog.ASSETS[asset] # 无分件配置时沿用正式目录尺寸。
	var local := _solids(asset, legacy, revision) # 各零件局部包络。
	if not picking and transparent(asset, legacy):
		local = local + _transparent(asset, legacy)
	if local.is_empty():
		var rect := HomeStarterLayout.placed_rect(center, data.size, turns) # 旋转后的完整投影。
		result.append(AABB(Vector3(rect.position.x, bottom, rect.position.y),
				Vector3(rect.size.x, float(data.height), rect.size.y)))
		return result
	for solid: AABB in local:
		var offset := Vector2(solid.get_center().x, solid.get_center().z).rotated(-float(turns) * PI * .5)
		var rect := HomeStarterLayout.placed_rect(center + offset, Vector2(solid.size.x, solid.size.z), turns)
		result.append(AABB(Vector3(rect.position.x, bottom + solid.position.y, rect.position.y),
				Vector3(rect.size.x, solid.size.y, rect.size.y)))
	return result

## [param asset] 的选取代理使用与碰撞同源的局部实体；普通家具沿用资源中的默认盒。
static func pick_boxes(asset: StringName) -> Array[AABB]:
	var result: Array[AABB] = [] # 空数组也保持资源导出属性所要求的元素类型。
	if detailed(asset):
		result = boxes(asset, Vector2.ZERO, 0, 0.0, true)
	return result

## [param asset] 中透明但具有实体的部件，游玩物理仍保留碰撞。
static func solid_only_boxes(asset: StringName) -> Array[AABB]:
	var result: Array[AABB] = [] # 只复制不可见于选取射线的碰撞轮廓。
	result.assign(_transparent(asset, false))
	return result

## [param asset] 是否有不同于实体碰撞的透明选取几何。
static func transparent(asset: StringName, legacy := false) -> bool:
	return not _transparent(asset, legacy).is_empty()

## 将 [param first] 沿 XZ 平移时，与固定 [param second] 发生实体重叠的中心位移开区间。
## [param tolerance] 与最终碰撞相同；没有竖直重叠时返回空矩形。
static func blocked_centers(first: AABB, second: AABB, tolerance: float) -> Rect2:
	if first.position.y >= second.end.y - tolerance or first.end.y <= second.position.y + tolerance:
		return Rect2()
	var low := Vector2(second.position.x - first.end.x, second.position.z - first.end.z) + Vector2.ONE * tolerance
	var high := Vector2(second.end.x - first.position.x, second.end.z - first.position.z) - Vector2.ONE * tolerance
	return Rect2(low, high - low) if high.x > low.x and high.y > low.y else Rect2()

## [param first] 与 [param second] 仅在实体正体积重叠时冲突；[param tolerance] 容纳导入舍入。
static func overlaps(first: Array[AABB], second: Array[AABB], tolerance: float) -> bool:
	for a: AABB in first:
		for b: AABB in second:
			if a.position.x < b.end.x - tolerance and a.end.x > b.position.x + tolerance \
					and a.position.y < b.end.y - tolerance and a.end.y > b.position.y + tolerance \
					and a.position.z < b.end.z - tolerance and a.end.z > b.position.z + tolerance:
				return true
	return false
