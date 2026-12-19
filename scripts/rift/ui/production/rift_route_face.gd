## 仅负责路线牌的印面、压字和烫边。画面使用真实透视，只需要一个有纹理的四边形。
extends Node2D

## 对应原牌背的针织色、金属压印和高光。边饰类型供印面着色器区分工艺。
const MATERIALS := {
	"combat": [Color("26392f"),Color("a9bcb1"),Color("def2e3"),Color("dbe3d1"),0],
	"elite": [Color("3b292f"),Color("c9acac"),Color("f5d4ce"),Color("eee0df"),1],
	"event": [Color("2c283d"),Color("ae96cb"),Color("d9bcff"),Color("e3d6f1"),2],
	"blacksmith": [Color("422d25"),Color("ca9469"),Color("ffd5a4"),Color("edcfb0"),3],
	"shop": [Color("1c3837"),Color("b8a373"),Color("f4dd9e"),Color("efdfb5"),4]
}
## 工艺只绘制在实际牌面，无屏幕后处理。
const FOIL := preload("res://shaders/rift/rift_route_foil.gdshader")
const Quad := preload("res://scripts/rift/ui/production/rift_route_quad.gd")
## 牌名印在徽环下方，由透视基向量贴在织纹上。
const TITLE_ANCHOR := Vector2(.5,.758)
## 按选关设计像素绘制的字号。
const TYPE_SIZE: int = 29

## 原牌背纹理，对于大厅翻来的封面照可以准确识别哪一面需要压印。
var _back: Texture2D
## 当前真实可见面的原图。
var _surface: Texture2D
## 只把着色器装在印面节点，纸边、字体和桌上的阴影走各自原本的绘制。
var _paper: Node2D
## 压字单独使用仿射基向量，随牌翻动而退入纸边。
var _stamp: Node2D
## 由本实体保存的色组及悬停参数。
var _foil: ShaderMaterial
## 卡牌在共同设计坐标中的四个已投影的角。
var _corners: PackedVector2Array
## 上次通行照或插图的角度明暗与整体透明度。
var _tint: Color
## 实体创建时确定的牌背短名。
var _title: String
## 与路线页其他文字共用的字形。
var _font: Font
## 创建时量好的牌名字宽，用于投影前的居中。
var _type_width: float
## 移动端随牌面宽度约束的房间名印刷字号。
var _type_points := TYPE_SIZE
## 与当前房型金属色配套的静态印字颜色。
var _ink: Color
## 允许可选渲染时才扫一次金属边。离开即停止，静止没有更新循环。
var _sweep: Tween
## 原设置是否允许动态反光与触桌亮边。
var _effects: bool = true

## [param kind] 房型，[param title] 真实短名，[param back] 原有徽记及草木压纹。
func setup(kind: String,title: String,back: Texture2D) -> void:
	_back=back
	_title=title
	_font=RiftRouteConfig.font()
	_type_points=Global.mobile.font_size(TYPE_SIZE,38,46)
	_type_width=_font.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,_type_points).x
	if Global.mobile.enabled and _type_width > 302.0:
		_type_points=maxi(TYPE_SIZE,floori(_type_points*302.0/_type_width))
		_type_width=_font.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,_type_points).x
	var finish: Array=MATERIALS.get(kind,MATERIALS.combat) # 选关房型的染料与金属色按同一目录分配。
	_ink=finish[3]
	_foil=ShaderMaterial.new()
	_foil.shader=FOIL
	_foil.set_shader_parameter(&"cloth",finish[0])
	_foil.set_shader_parameter(&"metal",finish[1])
	_foil.set_shader_parameter(&"light_ink",finish[2])
	_foil.set_shader_parameter(&"trim",finish[4])
	_paper=Node2D.new()
	_paper.material=_foil
	_paper.draw.connect(_draw_face)
	add_child(_paper)
	_stamp=Node2D.new()
	_stamp.draw.connect(_draw_title)
	add_child(_stamp)

## [param space] 整牌共用的局部变换，[param facing] 牌心朝向观察点的余弦。
## [param surface] 当前可见的原图，[param alpha] 整张实体牌的透明度。
func place(space: Transform3D,facing: float,surface: Texture2D,alpha: float) -> void:
	_surface=surface
	var front: bool=facing<0.0 # 只有真正越过纸厚才改变可见侧。
	var depth: float=-1.1 if front else 1.1 # 与原路线牌纸厚使用同一个物理平面。
	var weights:=Vector4.ZERO # GPU 使用倒深度校正纹理，浅角和完全翻面仍能贴住边缘。
	_corners.resize(4)
	for index: int in 4: # 按与纹理相同的顺时针顺序送交相机。
		var world: Vector3=RiftRouteProjection.world(space,RiftRouteProjection.UV_CORNERS[index],depth) # 同一真实三维角点。
		_corners[index]=RiftRouteProjection.project(world)
		weights[index]=RiftRouteProjection.FOCAL_LENGTH/maxf(80.0,RiftRouteProjection.FOCAL_LENGTH-world.z)
	var back_ink: bool=surface==_back and surface!=null # 大厅照片及事件插画保留本来色泽。
	var tilt: float=absf(facing) # 从侧面看时让实体压字自然隐没。
	var shade: float=1.0-(1.0-absf(space.basis.z.z))*.24 # 前后两面共用轻微的斜光。
	_tint=Color(shade,shade,shade,alpha)
	_foil.set_shader_parameter(&"weights",weights)
	_foil.set_shader_parameter(&"flip_texture",front)
	_foil.set_shader_parameter(&"back_ink",back_ink)
	_paper.queue_redraw()
	_stamp.visible=back_ink and tilt>.18 and _tint.a>0.0
	if _stamp.visible:
		var anchor_world: Vector3=RiftRouteProjection.world(space,TITLE_ANCHOR,depth) # 文字基线实际落在卡上。
		var anchor: Vector2=RiftRouteProjection.project(anchor_world) # 当前画面基线中心。
		var along: Vector3=space.basis.x.normalized()*(-1.0 if front else 1.0) # 卡翻面时字形也面向镜头。
		var down: Vector3=space.basis.y.normalized() # 共享旋转后的单位纵向像素。
		_stamp.transform=Transform2D(RiftRouteProjection.project(anchor_world+along)-anchor,
			RiftRouteProjection.project(anchor_world+down)-anchor,anchor)
		_stamp.modulate.a=_tint.a*smoothstep(.18,.52,tilt)

## [param at] 牌内的指向位置，移动时只给着色器传常量。
func light_at(at: Vector2) -> void:
	if _effects:
		_foil.set_shader_parameter(&"light_point",at.clamp(Vector2.ZERO,Vector2.ONE))

## [param strength] 当前真实悬停强度，退出时随原纸牌降落渐弱。
func focus_amount(strength: float) -> void:
	_foil.set_shader_parameter(&"focus",strength)

## [param active] 当前正被检视。只走一圈，避免静止时持续驱动动画。
func sweep(active: bool) -> void:
	if _sweep!=null and _sweep.is_valid():
		_sweep.kill()
	if not active or not _effects:
		return
	_phase(0.0)
	_sweep=create_tween().set_ignore_time_scale(true)
	_sweep.tween_method(_phase,0.0,1.0,1.12)

## [param travel] 烫边亮点行进的一圈进度。
func _phase(travel: float) -> void:
	_foil.set_shader_parameter(&"travel",travel)

## [param strength] 真实触桌后的短促边缘亮度。
func contact_amount(strength: float) -> void:
	_foil.set_shader_parameter(&"contact",strength)

## [param active] 沿用现有可选渲染开关。关闭时保留牌的材质与静态印字。
func enable_effects(active: bool) -> void:
	_effects=active
	_foil.set_shader_parameter(&"effects",active)
	if not active:
		sweep(false)
		_phase(1.0)

## 只是实体牌的长方形印面。侧面缩成一条线时由父层负责纸厚。
func _draw_face() -> void:
	if _surface==null or _tint.a<=0.0:
		return
	Quad.draw(_paper.get_canvas_item(),_corners,_tint,PackedVector2Array(RiftRouteProjection.UV_CORNERS),_surface.get_rid())

## 牌名像实际套印在纸上，薄墨影只跟随字形。
func _draw_title() -> void:
	var at: Vector2=Vector2(-_type_width*.5,0.0) # 印字随卡心居中，字数变化不影响布局。
	_stamp.draw_string(_font,at+Vector2(0.0,1.8),_title,HORIZONTAL_ALIGNMENT_LEFT,-1.0,_type_points,Color(.06,.05,.038,.78))
	_stamp.draw_string(_font,at,_title,HORIZONTAL_ALIGNMENT_LEFT,-1.0,_type_points,_ink)
