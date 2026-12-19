## 家园模型装配契约；可挂接导入的 GLB/glTF 场景或带行为锚点的 PackedScene。
extends Resource
class_name HomeAssetDefinition

## 永久内容身份，不使用文件名作为存档身份。
@export var asset_id: StringName
## 已导入的纯视觉模型；由家园场景持有，不允许 Autoload 引用。
@export var model: PackedScene
## 根节点缩放；模型统一以米为单位，Y 轴向上。
@export var model_scale: Vector3 = Vector3.ONE
## 轻量选取盒中心，相对于物体根。
@export var hit_center: Vector3 = Vector3(0, 0.5, 0)
## 选取盒尺寸；只用于射线命中，不参与刚体模拟。
@export var hit_size: Vector3 = Vector3.ONE
## 细长或镂空件可分段定义射线轮廓。为空时使用默认选取盒。
@export var pick_boxes: Array[AABB] = []
## 透明等不可选取的实物部件；仅游玩碰撞和家具落位使用。
@export var solid_only_boxes: Array[AABB] = []
## 镜头观察锚点，相对于物体根。
@export var focus_offset: Vector3 = Vector3(0, 0.7, 0)
## 角色动画语义到导入动画名称的映射；P2 行为不依赖原始骨骼名。
@export var animation_map: Dictionary[StringName, StringName] = {}

## 仅由资产定义私有持有的不可变选取形状，不进入存档和导出属性。
var _pick_box_shapes: Dictionary[Vector3, BoxShape3D] = {}
## 与射线和游玩物理同源的局部实体；资产定义初始化后不再修改。
var _spatial_solids: Array[AABB] = []

## 返回实际实体局部包络。居民使用同一几何，但可按身体尺寸合并障碍。
func spatial_solids() -> Array[AABB]:
	if _spatial_solids.is_empty():
		if pick_boxes.is_empty():
			_spatial_solids.append(AABB(hit_center - hit_size * .5, hit_size))
		else:
			_spatial_solids.assign(pick_boxes)
		_spatial_solids.append_array(solid_only_boxes)
	return _spatial_solids

## 复用形状资源；每个实例仍持有自己的 CollisionShape3D 与变换。
func pick_box_shape(size: Vector3) -> BoxShape3D:
	if not _pick_box_shapes.has(size):
		var shape := BoxShape3D.new()
		shape.size = size
		_pick_box_shapes[size] = shape
	return _pick_box_shapes[size]
