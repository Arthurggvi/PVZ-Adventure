## 沿桌面光线接合选关与柜台，原画片从近桌沿经过，两边实景共用一条双向运镜。
extends Control

## 牌桌复用相同的安全区、背景与说明字号规则。
const Phone := preload("res://scripts/rift/ui/production/rift_mobile_desk.gd")

## 直接续入房间时可能没有来源相纸，从中央落桌位置接回下一手牌。
const LANDING := {"x":960.0,"y":540.0,"z":0.0,"rx":0.0,"ry":0.0,"rz":-.026}
## 实景之间的单段连续镜头，单位秒。
const SECONDS: float=.79
## 只独立缩放一次的设计尺寸画布。
var _stage: Control
## 两张真实桌面共用的一个背景绘制命令。
var _table: TextureRect
## 唯一动态的光线交接材质，两张原图本来已在场。
var _light: ShaderMaterial
## 来自路线桌的原牌，或离店时用同一幅原印画的实体。
var _photo: RiftRouteCard
## 已锁定并完成首帧的路线桌。
var _route: RiftRouteCanvas
## 真正用于后续交易或待退场的房间。
var _host: RiftCommerceHost
## 归一化时间零处的相纸实际尺寸、摆角和中心。
var _rest: Dictionary
## 铁匠铺的布局相机在过桌时保留实体景深。
var _forge: bool

## [param route] 已落稳的选关桌，[param host] 已画完的真实店铺，[param photo] 选中的原牌，缺失时使用同一房型的印画，[param done] 交还房间输入。
func enter(route: RiftRouteCanvas,host: RiftCommerceHost,photo: RiftRouteCard,done: Callable) -> void:
	var card: RiftRouteCard=photo if photo!=null else _room_photo(host.kind) # 正常选关传入的是实际原牌。
	_mount(route,host,card)
	_rest=card.get_pose()
	_view(0.0)
	var move := create_tween().set_ignore_time_scale(true) # 镜头用真实时间，比赛倍速不会影响画片。
	move.tween_method(_view,0.0,1.0,SECONDS)
	move.tween_callback(_finish_enter.bind(done))

## [param route] 下一张已冻结的选关桌，[param host] 尚在前景的店铺，[param done] 接手画片姿态及原图发牌。
func depart(route: RiftRouteCanvas,host: RiftCommerceHost,done: Callable) -> void:
	var photo := _room_photo(host.kind) # 续档也能用这间房的对应相纸退出。
	_mount(route,host,photo)
	_rest=photo.get_pose()
	_view(1.0)
	var move := create_tween().set_ignore_time_scale(true) # 同一取景曲线逆放时仍保持两张桌面的层次。
	move.tween_method(_view,1.0,0.0,SECONDS)
	move.tween_callback(_finish_depart.bind(done))

## [param kind] 商业房型。返回与选关使用同一幅印画的相纸。
func _room_photo(kind: String) -> RiftRouteCard:
	var photo := RiftRouteCard.new() # 退场先在画面外定位，再沿原运镜回到桌面。
	photo.back_texture=RiftRouteConfig.texture("front_"+kind)
	photo.shadow_texture=RiftRouteConfig.texture("shadow")
	photo.set_pose(LANDING)
	return photo

## [param route] 路线桌，[param host] 真正的柜台，[param photo] 本次由图景过渡的实体画片。
func _mount(route: RiftRouteCanvas,host: RiftCommerceHost,photo: RiftRouteCard) -> void:
	_route=route
	_host=host
	_forge=host.kind=="blacksmith"
	_photo=photo
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_stage=Control.new()
	_stage.size=RiftRouteConfig.DESIGN
	_stage.clip_contents=not Global.mobile.enabled
	_stage.mouse_filter=Control.MOUSE_FILTER_IGNORE
	add_child(_stage)
	_table=TextureRect.new()
	_table.texture=host.backdrop_art
	_table.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	_table.size=RiftRouteConfig.DESIGN
	_table.pivot_offset=_table.size*.5
	_table.mouse_filter=Control.MOUSE_FILTER_IGNORE
	_light=ShaderMaterial.new()
	_light.shader=RiftRouteCanvas.TABLE_LIGHT
	_light.set_shader_parameter(&"before_light",route._table.texture)
	_light.set_shader_parameter(&"light_direction",Vector2(-.72,.28))
	_light.set_shader_parameter(&"light_feather",.55 if _forge else .42)
	_light.set_shader_parameter(&"forge_light",_forge)
	_table.material=_light
	_stage.add_child(_table)
	if Global.mobile.enabled:
		Phone.extend_table(_table,not _forge)
		Global.mobile.layout_changed.connect(_fit)
	_photo.z_index=4
	_stage.add_child(_photo)
	get_parent().move_child(self,mini(route.get_index(),host.get_index()))
	_route._table.hide()
	_host.backdrop.hide()
	resized.connect(_fit)
	_fit()

## [param amount] 零为选关桌，一为柜台。桌面光色从灯侧缓慢铺开，相纸沿近桌边依次让位。
func _view(amount: float) -> void:
	var travel: float=amount*amount*amount*(amount*(amount*6.0-15.0)+10.0) # 同时匹配端点的位置、速度和加速度。
	var dolly: float=.032*pow(sin(PI*travel),2.0) # 商店和共同桌面采用同一个轻微推镜。
	var lamp: float=smoothstep(0.0,1.0,amount) # 柜台和预先合成的接触阴影随暖灯逐渐显出。
	_light.set_shader_parameter(&"light_travel",lamp)
	_table.scale=Vector2.ONE*(1.0+dolly)
	_host.set_crossing_zoom(dolly)
	if _forge:
		# 只有工位进入可见光区才推进真实相机，前后层沿同一焦点形成视差。
		_host.physical.frame_crossing((dolly/.032)*smoothstep(.27,.59,lamp))
	_host.canvas.modulate.a=smoothstep(.26 if _forge else .31,.97,lamp)
	var pose: Dictionary=_rest.duplicate() # 保留原画片正反身份与实际宽高。
	pose.x=float(_rest.x)-340.0*travel
	pose.y=lerpf(float(_rest.y),1320.0,travel)
	pose.z=float(_rest.z)+82.0*sin(PI*travel)
	pose.rx=float(_rest.rx)-.13*travel
	pose.rz=float(_rest.rz)-.135*travel
	pose.alpha=1.0-smoothstep(.62,1.0,travel)
	_photo.set_pose(pose)
	_photo.modulate=Color.WHITE.lerp(Color("fff2d8"),travel*.76)

## [param done] 柜台取代画片后解开输入。
func _finish_enter(done: Callable) -> void:
	_host.backdrop.show()
	queue_free()
	done.call()

## [param done] 真实退镜终帧交给冻好的下一手牌。
func _finish_depart(done: Callable) -> void:
	var pose: Dictionary=_photo.get_pose() # 新生的中央牌使用相同插画与屏幕几何接帧。
	var art: Texture2D=_photo.back_texture # 把当前仍在屏幕上的原图直接交出去。
	_photo.hide()
	_route._table.show()
	queue_free()
	done.call(pose,art)

## 保持实物推进和两张桌面采用同一个等比可见区。
func _fit() -> void:
	if Global.mobile.enabled:
		if _stage.is_inside_tree():
			Phone.fit_table(_stage,RiftRouteConfig.DESIGN,_table)
		return
	var scale_factor: float=minf(size.x/RiftRouteConfig.DESIGN.x,size.y/RiftRouteConfig.DESIGN.y) # 横竖屏均不改变相纸形状。
	_stage.scale=Vector2.ONE*scale_factor
	_stage.position=(size-RiftRouteConfig.DESIGN*scale_factor)*.5
