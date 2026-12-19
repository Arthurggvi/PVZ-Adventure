## 白爵士离线外观清单；由原动画与外套源绑定编译，随Boss场景加载并共享，不在运行时修改。
extends Resource

## 外套原绑定数据；每项保存原始锚点、层级、尺寸及已导入纹理引用。
@export var coat_slots: Array[Dictionary] = []
## 一阶段固定身体分件；二阶段仅保存确有变化的分件，共用未变化原图。
@export var parts_one: Dictionary[StringName, Texture2D] = {}
@export var parts_two: Dictionary[StringName, Texture2D] = {}
## 以原动画纹理资源路径为键，保存原算法生成的两个阶段手势纹理。
@export var hands_one: Dictionary[String, Texture2D] = {}
@export var hands_two: Dictionary[String, Texture2D] = {}
@export var hat: Texture2D
@export var glasses_one: Texture2D
@export var glasses_two: Texture2D
## 开发期校验原图、导入设置、动画与外套几何是否需要重新编译；正式游戏不读取文件。
@export var source_hashes: Dictionary[String, String] = {}

## [param part] 为原生骨架节点名；空值表示不替换其原动画或场景纹理。
func part_texture(part: StringName, phase_two: bool) -> Texture2D:
	if phase_two and parts_two.has(part):
		return parts_two[part]
	return parts_one.get(part)

## [param path] 为原动画资源中真实纹理的路径；不根据文件名或实例ID猜测。
func hand_texture(path: String, phase_two: bool) -> Texture2D:
	return (hands_two if phase_two else hands_one).get(path)
