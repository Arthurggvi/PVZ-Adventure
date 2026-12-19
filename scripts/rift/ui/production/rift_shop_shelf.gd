## 在同一柜台定位货架的实体支座和商品，热区、坐标和透视共用一套布局。
extends Node3D

## 各列绕不同竖轴转向，能同时读到书脊、衬页与卡芯。
const TURN := [-.31,.43,-.28]
## 每个货位的桌布承面，同一份真实坐标用于支座、货品与投影。
var _surfaces: Array[Transform3D]=[]
## 沿真实机位深度校正后的货品比例，对应每个冻结货格。
var _sizes: Array[float]=[]

## [param stage] 布局相机，[param count] 冻结货位数。木托、止条、贴布软影按材质合批。
func build(stage: RiftPhysicalStage,count: int) -> void:
	var roots: Array[Transform3D] = [] # 空位也保留实际支座的布面痕迹。
	for index: int in count: # 深层第三排沿用同一构造。
		var frame: Rect2 = bounds(index,count) # 价签在此框的前沿。
		var at: Vector2=Vector2(frame.get_center().x,frame.end.y-31.0) # 真正的卡脚与原生价签对齐。
		var floor_space: Transform3D=stage.shop_table.surface_at(at) # 沿承面取足底和布褶角度。
		floor_space.origin+=floor_space.basis.y*.022
		floor_space.basis*=Basis(Vector3.UP,float(TURN[index%3])*.27)
		var distance_scale: float=(stage.camera.position.z-floor_space.origin.z)/stage.camera.position.z # 远排角度不同仍可辨认印面。
		var height: float=_scale(index,count)*distance_scale # 近排厚度按同一设计比例计算。
		_surfaces.append(floor_space)
		_sizes.append(height)
		roots.append(Transform3D(floor_space.basis.scaled(Vector3.ONE*height),floor_space.origin))
	var shade: QuadMesh=RiftPhysicalLight.shadow_mesh(true) # 与货物共材质，沿暖灯反向压出一层更紧的缝隙影。
	_batch(roots,shade,shade.material,Vector3(-.35,.013,.12),Basis(Vector3.RIGHT,-PI*.5)*Basis.from_scale(Vector3(1.68,5.45,1.0)))
	var boards: ArrayMesh = RiftPhysicalMesh.slab(2.73,1.12,.112,.13,.021) # 布边上的低木托，顶面刚好托住纸脚。
	var walnut := StandardMaterial3D.new() # 货托取原图的一块干净木纹，沿用引擎材质。
	walnut.albedo_texture = load(RiftForgeWorksite.WOOD_PATH) as Texture2D
	walnut.albedo_color = Color("918673")
	walnut.uv1_scale = Vector3(.27,.143,1.0)
	walnut.uv1_offset = Vector3(.581,.278,0.0)
	walnut.roughness = .88
	_batch(roots,boards,walnut,Vector3(0,-.055,.078),Basis(Vector3.RIGHT,-PI*.5))
	var stop := BoxMesh.new() # 窄黄铜止条，压在实物前端与价签后方。
	stop.size = Vector3(2.40,.087,.096)
	_batch(roots,stop,RiftPhysicalInk.solid(Color("75613d"),.45,.63),Vector3(0,.071,.32),Basis.IDENTITY)
	stage.set_layer(self,stage.SHELF)

## [param index] 冻结货位，[param count] 六或九格。订购模式也使用此矩形。
static func bounds(index: int,count: int) -> Rect2:
	var row: int = floori(index/3.0) # 前排略向右移，留出台面透视。
	var col: float = _column(index) # 一列始终保有同一价签和按钮身份。
	var deep: bool = count==9 # 三排价格与物件之间仍保留可操作的间距。
	var crown: float = -9.0 if index%3==1 else 2.0 # 中间货托抬高，打散横平的模板对齐。
	return Rect2(78.0+col*196.0+row*10.0,(161.0 if deep else 207.0)+row*(161.0 if deep else 199.0)+crown,
		158.0,143.0 if deep else 175.0)

## [param index] 冻结货位，[param book] 是否露出厚书口。返回卡脚落在同一张布上的实际姿态。
func pose(index: int,book: bool) -> Transform3D:
	var row: float = floorf(index/3.0) # 前排贴近光源、使用更大的实体比例。
	var lean: float = -.28+row*.057 # 后排向后倚，前排略挺直。
	var yaw: float = float(TURN[index%3])+(-.08 if book else .027) # 书板和卡芯保有不同的反光方向。
	var basis: Basis = Basis.from_euler(Vector3(lean,yaw,(_column(index)-1.0)*.048)) # 在上画面中保持可读，不遮相邻货位。
	basis = basis.scaled(Vector3.ONE*_sizes[index])
	return Transform3D(basis,surface(index).origin+basis.y*RiftPhysicalLight.PAPER_HALF_HEIGHT)

## [param index] 货位的真实承面，同时约束看到的软影。
func surface(index: int) -> Transform3D:
	return _surfaces[index]

## [param index] 货位序号，返回零起始的列数。
static func _column(index: int) -> float:
	return float(index%3)

## [param index] 货位序号，[param count] 本层固定货位数。近排实体略大，三排货架留足高度。
static func _scale(index: int,count: int) -> float:
	return (.32+floori(index/3.0)*.008) if count==9 else (.423+floori(index/3.0)*.015)

## [param roots] 同批支座变换，[param shape] 共用网格，[param material] 同种基材，[param offset] 支座内位置，[param orient] 实体网格本地转轴。
func _batch(roots: Array[Transform3D],shape: Mesh,material: Material,offset: Vector3,orient: Basis) -> void:
	var instances := MultiMesh.new() # 固定承座仅在真实柜台建立时上传。
	instances.transform_format = MultiMesh.TRANSFORM_3D
	instances.mesh = shape
	instances.instance_count = roots.size()
	for index: int in roots.size(): # 带层间透视的局部支座。
		var occupied: Transform3D = roots[index] # 在该格同一基上安放木托和止条。
		occupied.origin += occupied.basis*offset
		occupied.basis *= orient
		instances.set_instance_transform(index,occupied)
	var rack := MultiMeshInstance3D.new() # 并入既有货架视口，近镜只渲染验货台。
	rack.multimesh = instances
	rack.material_override = material
	rack.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(rack)
