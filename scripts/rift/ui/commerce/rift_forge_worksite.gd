## 不依赖镜头的台面与七个机械锚点。透视近景能看到木桌背盖、承托支脚和接影面。
extends Node3D
class_name RiftForgeWorksite

## 工件、进出料、废料、回收、书夹与候命位；键永不随镜头切换。
var anchors:Dictionary={}
## 局部工作台网格，隐藏总览台面时仍保留所有锚点。
var _surfaces:=Node3D.new()
## 台面各材质共享同一个入场进度。
var _materials:Array[ShaderMaterial]=[]
## 商店使用与原画铜圈同桌的小底座，总览与近景共享。
var _shop_tray: bool=false
## 原画木纹只在局部近台的材质中采样。
const WOOD_PATH: String="res://assets/rift/ui/commerce/shop_room.webp"
## 桌板材料着色器，实际接收灯影。
const COAT:=preload("rift_worksite_surface.gdshader")
## 商店铜座使用与投影桌面相同的俯角。
const ShopTable:=preload("res://scripts/rift/ui/commerce/rift_shop_table.gd")
## 卡脚插入前后铜舌之间时和木面接触的高度。
const SHOP_TOP: float = .024

## [param stage] 共享舞台，[param hinge_world] 固定铰轴，[param factor] 台面世界单位比例。
func build(stage:RiftPhysicalStage,hinge_world:Vector3,factor:float=1.0)->void:
	name="CloseWorksite"
	global_position=hinge_world
	scale=Vector3.ONE*factor
	add_child(_surfaces)
	_shop_tray=stage.room_kind=="shop"
	var positions:Dictionary={"work":Vector3(0,.54,-.78),"input":Vector3(-2.10,.12,-.75),"output":Vector3(1.42,.17,-1.12),"waste":Vector3(-2.51,-.05,.38),"return":Vector3(1.87,-.22,.39),"book":Vector3(-1.57,.09,-.94),"ready":stage.point(Vector2(450,348),.2)-hinge_world} # 只在建房时读布局相机。
	for role:String in positions: # 各部件后续直接读取这些固定节点。
		var pin:=Marker3D.new() # 真实世界挂点可用于力、音和回收轨迹。
		pin.name=role
		add_child(pin)
		pin.position=positions[role]
		anchors[role]=pin
	if _shop_tray: _build_shop_tray()
	else: _build_table()
	stage.set_layer(_surfaces,stage.WORK)
	stage.closeup.register_site(self)

## [param role] 世界挂点名。未知角色回退到台面基准，不依赖观看相机。
func anchor(role:String)->Vector3:
	var pin:Marker3D=anchors.get(role) # 从当前机座变换取得工作位置。
	return pin.global_position if pin else global_position

## [param amount] 从匹配的总览到真实桌面；停在零时彻底隐藏近台。
func reveal(amount:float)->void:
	if _shop_tray:
		return
	_surfaces.visible=amount>0.0
	for material:ShaderMaterial in _materials: # 只更新同房间的几块共享表面。
		material.set_shader_parameter("reveal",amount)

## 工坊真正加工时露出的实木工作面和两侧回收盘。
func _build_table()->void:
	var oak:=_coat("66564a",.02,.82,.72) # 有纹理的承重木料。
	var endgrain:=_coat("493e36",.035,.79,.68) # 端面与底部封盖颜色较深。
	var iron:=_coat("4c4941",.55,.60) # 磨砂铁壁。
	var brass:=_coat("9e7e4f",.70,.41) # 受磨损的包边与铆钉。
	var felt:=_coat("453e35",.05,.88) # 低光泽落件衬皮。
	var width:float=5.62 # 可见工作区宽度。
	var depth:float=3.10 # 木板留有背盖，斜视不见缺面。
	var mid:=Vector3(-.03,-.46,-.69) # 桌面不盖住既有铰链底座。
	for i:int in 5: # 五道实木板并排，缝隙内有厚背盖。
		var plank:=mid+Vector3(0,0,(i-2)*depth/5.0) # 顺纹方向沿 X。
		_block(plank,Vector3(width,.30,depth/5.0-.012),oak)
	_block(mid+Vector3(0,-.20,0),Vector3(width-.07,.16,depth-.08),endgrain)
	for sx:int in [-1,1]: # 角柱、端板与可见的前挡边均为封闭体。
		_block(mid+Vector3(sx*(width*.5-.035),.005,0),Vector3(.07,.29,depth),endgrain)
		for sz:int in [-1,1]: # 背面支撑亦补齐，让近景横转保留体积。
			var support:=mid+Vector3(sx*(width*.5-.32),-.54,sz*(depth*.5-.31)) # 四只承重脚短露一段。
			_block(support,Vector3(.32,.89,.32),iron)
			_block(support+Vector3(0,.32,0),Vector3(.39,.15,.39),brass)
	_block(mid+Vector3(0,-.11,depth*.5),Vector3(width,.17,.085),endgrain)
	_block(mid+Vector3(0,-.14,depth*.5+.046),Vector3(width-.13,.028,.018),brass)
	_disk(Vector3(-.08,-.27,-.75),1.82,.11,iron,Vector3(1,1,.77))
	_disk(Vector3(-.08,-.202,-.75),1.74,.035,brass,Vector3(1,1,.77))
	_disk(Vector3(-.08,-.180,-.75),1.69,.024,iron,Vector3(1,1,.77))
	_tray(Vector3(1.87,-.276,.39),Vector2(1.38,.99),brass,felt)
	_tray(Vector3(-2.24,-.274,-.65),Vector2(1.13,1.37),iron,felt)
	_block(Vector3(-2.50,-.28,.38),Vector3(.72,.07,.52),endgrain)
	for i:int in 6: # 木柜前唇的钉头呈椭圆截面，拾取区域不延伸至此。
		_disk(mid+Vector3((float(i)/5.0-.5)*(width-.31),-.055,depth*.5+.045),.035,.019,brass,Vector3.ONE).rotation.x=PI*.5

## 原画铜圈和木纹直接承接灯光；实物下沿落入小型铜座的缺口，桌上留有封边阴影。
func _build_shop_tray() -> void:
	var bed:=Node3D.new() # 铜座及接触影使用与画中木面接近的承面角。
	bed.rotation.x=ShopTable.PITCH
	_surfaces.add_child(bed)
	var patch:=RiftPhysicalLight.shadow(bed,true) # 铜座脚边压暗，向光线反侧露出木纹上的半影。
	patch.position=Vector3(-.32,.008,.035)
	patch.rotation.x=-PI*.5
	patch.scale=Vector3(1.47,4.4,1.0)
	var wood:=RiftPhysicalInk.solid(Color("998574"),.06,.80) # 从物件下同一张桌子取熟木颜色。
	wood.albedo_texture=load(WOOD_PATH) as Texture2D
	wood.uv1_scale=Vector3(.19,.058,1.0)
	wood.uv1_offset=Vector3(.67,.34,0)
	var brass:=RiftPhysicalInk.solid(Color("9e7b50"),.45,.48) # 小倒角保有灯下磨亮的细线。
	var plinth:=RiftPhysicalMesh.slab(2.46,.59,.084,.095,.022) # 圆起的前沿在照亮铜边时显出木底的深度。
	RiftPhysicalMesh.mount(bed,plinth,Vector3(0,-.018,0),[wood,wood,wood]).rotation.x=-PI*.5
	var rail:=RiftPhysicalMesh.slab(2.30,.072,.083,.026,.009) # 压在牌脚前的薄铜舌和背后的木挡。
	RiftPhysicalMesh.mount(bed,rail,Vector3(0,.042,.161),[brass,brass,brass])
	RiftPhysicalMesh.mount(bed,rail,Vector3(0,.042,-.198),[wood,wood,wood])

## 返回商店小底座的支承面；纸脚和接触投影共用这份实际空间坐标。
func shop_surface() -> Transform3D:
	var basis := Basis(Vector3.RIGHT,ShopTable.PITCH) # 与真实木桌、铜座及下层影子朝向一致。
	return global_transform*Transform3D(basis,basis.y*SHOP_TOP)

## [param center] 托盘底，[param size_xz] 外廓，[param rim] 包边，[param liner] 承接返还品的衬皮。
func _tray(center:Vector3,size_xz:Vector2,rim:Material,liner:Material)->void:
	_block(center,Vector3(size_xz.x,.053,size_xz.y),rim)
	_block(center+Vector3.UP*.031,Vector3(size_xz.x-.08,.018,size_xz.y-.08),liner)
	for side:int in [-1,1]: # 四边向上出唇，保留可读的凹槽深度。
		_block(center+Vector3(0,.048,side*(size_xz.y-.042)*.5),Vector3(size_xz.x,.069,.042),rim)
		_block(center+Vector3(side*(size_xz.x-.042)*.5,.048,0),Vector3(.042,.069,size_xz.y),rim)

## [param tint] 色板，[param metal] 金属性，[param finish] 粗糙度，[param wood] 木纹占比。
func _coat(tint:String,metal:float,finish:float,wood:float=0.0)->ShaderMaterial:
	var material:=ShaderMaterial.new() # 多个同料零件共用一份状态。
	material.shader=COAT
	material.set_shader_parameter("wood_print",load(WOOD_PATH) as Texture2D)
	material.set_shader_parameter("dye",Color(tint))
	material.set_shader_parameter("metal",metal)
	material.set_shader_parameter("finish",finish)
	material.set_shader_parameter("grain",wood)
	_materials.append(material)
	return material

## [param at] 构件中心，[param extent] 三轴尺寸，[param mat] 工艺材料。
func _block(at:Vector3,extent:Vector3,mat:Material)->void:
	var receiver := RiftPhysicalMesh.block(_surfaces,at,extent,mat) # 工作台接收工件阴影，桌板之间不重复出影。
	receiver.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

## [param at] 圆盘位置，[param radius] 半径，[param height] 厚度，[param mat] 表面，[param aspect] 椭圆比例。
func _disk(at:Vector3,radius:float,height:float,mat:Material,aspect:Vector3)->MeshInstance3D:
	var mesh:=CylinderMesh.new() # 封闭顶底面可接影，圆边在掠射镜头下仍连续。
	mesh.top_radius=radius
	mesh.bottom_radius=radius
	mesh.height=height
	mesh.radial_segments=48
	mesh.rings=1
	var disk:=RiftPhysicalMesh.mount(_surfaces,mesh,at,[mat]) # 椭圆与铆钉共用生成函数。
	disk.scale=aspect
	disk.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return disk
