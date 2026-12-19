## 商店底画投到有前沿、布面起伏及真实承面的桌子上。两台相机共用实际几何和原画。
extends Node3D

## 桌面在房间布局相机前的俯角，纸脚和展示座沿用此平面。
const PITCH: float=.61
## 铜圈内检视托在原画上的真实落脚点，单位为设计像素。
const DISPLAY_FOOT:=Vector2(1042,526)
## 从原画分别沿后缘、前缘和前沿下沿取样；列间距 120 个设计像素。
const PROFILE: Array[Vector3]=[
	Vector3(253,692,810),Vector3(218,715,810),Vector3(197,735,810),Vector3(203,747,810),
	Vector3(192,755,810),Vector3(199,758,810),Vector3(204,758,810),Vector3(204,752,810),
	Vector3(203,741,810),Vector3(202,723,806),Vector3(203,697,785),Vector3(224,668,754),Vector3(225,638,720)
]
## 实际原图投影的桌面材质，窗口与灯位着色遵循现有柜台美术。
const FINISH:=preload("res://shaders/rift/rift_shop_table.gdshader")
## 原画同时给真实柜台和近景工作面供色。
const PAINT_PATH: String="res://assets/rift/ui/commerce/shop_room.webp"
## 只读取一次的布局机位，后续不随观看镜头变动。
var _camera: Camera3D
## 使用布局舞台现有的设计像素与渲染目标换算，近景相机改变时仍取同一张木桌。
var _stage: Control
## 背景图和固定布局机位共用的设计像素尺寸。
var _extent: Vector2
## 桌面的主平面；左侧少量几何起伏贴合布纹。
var _base: Transform3D
## 独立工作相机的桌面，只按近拍所需范围叠入。
var _close: ShaderMaterial
## 总览时停用的近景覆盖体；两次绘制只发生在真实推镜或检视时。
var _close_mesh: MeshInstance3D

## [param stage] 真实商业舞台。制作两组共用网格的桌面和前沿，不分配新贴图或视口。
func build(stage: Control) -> void:
	_stage=stage
	_camera=stage.camera
	_extent=stage.DESIGN
	_base=Transform3D(Basis(Vector3.RIGHT,PITCH),stage.point(DISPLAY_FOOT,.16))
	var mesh: ArrayMesh=_mesh() # 原画对应的曲面和前沿在同一个静态网格上。
	var wide:=ShaderMaterial.new() # 布面、熟木和包边按法线有细微光色变化。
	wide.shader=FINISH
	wide.set_shader_parameter(&"expanded_table",Global.mobile.enabled)
	wide.set_shader_parameter(&"paint",load(PAINT_PATH) as Texture2D)
	wide.set_shader_parameter(&"light_dir",RiftCommerceLighting.SHOP_KEY.normalized())
	wide.set_shader_parameter(&"layout_z",_camera.position.z)
	wide.render_priority=-12
	var base_mesh:=RiftPhysicalMesh.mount(self,mesh,Vector3.ZERO,[wide]) # 带货架的固定机位接收完整桌面。
	base_mesh.layers=stage.SHELF
	base_mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_close=wide.duplicate() as ShaderMaterial
	_close.set_shader_parameter(&"close_view",true)
	_close_mesh=RiftPhysicalMesh.mount(self,mesh,Vector3.ZERO,[_close])
	_close_mesh.layers=stage.WORK
	_close_mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_close_mesh.hide()

## [param pixel] 原画上实际落脚点的设计坐标。返回包含布面切线和法线的世界承面。
func surface_at(pixel: Vector2) -> Transform3D:
	var spot: Vector3=_surface_point(pixel) # 坐标只来自实际桌面，价格牌在原生界面仍与之对齐。
	var right: Vector3=(_surface_point(pixel+Vector2(8,0))-_surface_point(pixel-Vector2(8,0))).normalized() # 原画横边的局部切线。
	var front: Vector3=(_surface_point(pixel+Vector2(0,8))-_surface_point(pixel-Vector2(0,8))).normalized() # 沿实际台面向前。
	var normal: Vector3=front.cross(right).normalized() # 布面凸起处的承接角随波纹改变。
	return Transform3D(Basis(right,normal,right.cross(normal)),spot)

## [param position] 移动物体的世界坐标。返回它下方的桌面切线，保证搬运时投影留在台面。
func shadow_plane(position: Vector3) -> Transform3D:
	var foot: Vector3=position-_base.basis.y*_base.basis.y.dot(position-_base.origin) # 先向整块木桌正投影，再取得这处起伏。
	return surface_at(_stage.screen(foot))

## [param amount] 实际近景机位的接管程度。远景与近景在同投影处交接。
func reveal(amount: float) -> void:
	_close_mesh.visible=amount>.001
	_close.set_shader_parameter(&"focus",amount)

## [param pixel] 设计像素。沿布局射线取桌面，雕刻起伏时仍穿过原画同一像素。
func _surface_point(pixel: Vector2) -> Vector3:
	var ray: Vector3=_stage.point(pixel)-_camera.position # 用投影到零深度平面的点确定视线，缩放在求交时抵消。
	var offset: Vector3=_camera.position-_base.origin # 从平面到相机的实际距离。
	var denominator: float=_base.basis.y.dot(ray) # 同一像素移动时阴影不离开台面。
	var left: float=1.0-smoothstep(591.0,696.0,pixel.x) # 只在原画的布面部分做起伏。
	var cloth: float=left*smoothstep(186.0,235.0,pixel.y)*(1.0-smoothstep(608.0,713.0,pixel.y)) # 布边和木面保持连续。
	var bend: float=(.072+.053*sin(pixel.x*.021+pixel.y*.014)+.021*cos(pixel.x*.009-pixel.y*.033))*cloth # 微起伏表现织物厚度。
	return _camera.position+ray*((bend-_base.basis.y.dot(offset))/denominator)

## 在投影后的场景里包上可见厚前沿；几何仅在实际进店时建立。
func _mesh() -> ArrayMesh:
	var tool:=SurfaceTool.new() # 一次上传，不在运镜期间重建。
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var last: int=PROFILE.size()-1 # 每相邻两列构成一段弧面。
	for col: int in last: # 左侧有布，靠右露出连续的整块木桌。
		for row: int in 8: # 台面段共用采样点，小量折光足以带出波纹。
			var depth:=Vector2(row/8.0,(row+1)/8.0) # 两行距后缘的比例供近镜匹配原画。
			_face(tool,_point(col,depth.x),_point(col+1,depth.x),_point(col+1,depth.y),_point(col,depth.y),depth,false)
		_face(tool,_point(col,1.0),_point(col+1,1.0),Vector2((col+1)*120,PROFILE[col+1].z),Vector2(col*120,PROFILE[col].z),Vector2.ONE,true)
	tool.generate_normals()
	return tool.commit()

## [param column] 原图列，[param amount] 从后缘到前缘，返回对应原图坐标。
func _point(column: int,amount: float) -> Vector2:
	return Vector2(column*120,lerpf(PROFILE[column].x,PROFILE[column].y,amount))

## [param tool] 接收网格，[param a]、[param b]、[param c]、[param d] 顺序角点，[param depth] 两排距后缘的比例，[param lip] 是否为厚前沿。
func _face(tool: SurfaceTool,a: Vector2,b: Vector2,c: Vector2,d: Vector2,depth: Vector2,lip: bool) -> void:
	if lip:
		tool.set_smooth_group(-1)
	for pixel: Vector2 in [a,b,c,a,c,d]: # 原画色和几何使用同一采样网格。
		var front: bool=pixel==c or pixel==d # 每块四边形的第二排顶点。
		var at: Vector3=_surface_point(pixel) # 上缘同时连接木面与立边。
		if lip and front:
			var lip_depth: float=_surface_point(b if pixel==c else a).z+.035 # 前板向朝相机的方向略出挑。
			at=_stage.point(pixel,lip_depth)
		tool.set_uv(pixel/_extent)
		tool.set_color(Color(1,depth.y if front else depth.x,1,0 if lip else 1))
		tool.add_vertex(at)
	if lip:
		tool.set_smooth_group(0)
