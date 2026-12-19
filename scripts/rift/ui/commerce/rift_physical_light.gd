## 舞台的共享灯光与接触阴影。选择固定色温，物体的高光由实际旋转穿过这些灯位产生。
extends RefCounted
class_name RiftPhysicalLight

## 商店实物的目标承面，世界坐标；搬运离开该承面时回到原跟随软影。
const SHOP_SURFACE:=&"shop_contact_surface"
## 卡芯与书封实际下沿相对根节点的距离。
const PAPER_HALF_HEIGHT: float=1.68
## 各实体只实例化软影的位置，最后一间房释放后可回收这份纹理与网格。
static var _shadow_mesh: WeakRef
## 有明确桌灯的商店用更厚的半影；与原工坊和开局陈列分开缓存。
static var _shop_shadow: WeakRef

## [param world] 独立房间，[param kind] 手绘灯位，[param display_only] 小型静态陈列仅用窗光与静态天空。
static func studio(world:Node3D,kind:String="forge",display_only:bool=false)->RiftCommerceLighting:
	var lighting:=RiftCommerceLighting.new() # 两个视口共享同一组世界灯光。
	world.add_child(lighting)
	lighting.build(kind,display_only)
	return lighting

## [param world] 房间挂点，[param shop] 是否使用柜台暖灯下的深色半影。返回复用材质的阴影片。
static func shadow(world:Node3D,shop:bool=false)->MeshInstance3D:
	var patch:=RiftPhysicalMesh.mount(world,shadow_mesh(shop),Vector3.ZERO,[]) # 各件物体仍拥有自己的影子节点。
	patch.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return patch

## [param shop] 是否采用柜台半影。返回可与静态支座合批的共享平面。
static func shadow_mesh(shop:bool=false)->QuadMesh:
	var cached: WeakRef=_shop_shadow if shop else _shadow_mesh # 商店不同亮度仍只持有一份纹理。
	var plane: QuadMesh=cached.get_ref() if cached else null # 已有实物离房时随之回收。
	if plane==null:
		plane=_make_shadow_mesh(shop)
		if shop: _shop_shadow=weakref(plane)
		else: _shadow_mesh=weakref(plane)
	return plane

## [param shop] 是否为暖灯下的桌面。单个 96 像素渐变，世界变换由调用方逐件设置。
static func _make_shadow_mesh(shop:bool)->QuadMesh:
	var ramp:=Gradient.new() # 透明边缘消失于手绘柜台纹理。
	ramp.offsets=PackedFloat32Array([0,.26,.51,.78,1])
	var dark:=Color(.043,.028,.019) if shop else Color(.09,.055,.025) # 在暗部留住木色和布色。
	var tone:=PackedFloat32Array([.82,.73,.50,.19,0.0] if shop else [.42,.34,.17,.04,0.0]) # 拉开灯下的实影及暖半影。
	var colors:=PackedColorArray() # 每种房间只生成一次颜色带。
	for opacity: float in tone: # 从压住桌面的影心延展到透明边缘。
		colors.append(Color(dark,opacity))
	ramp.colors=colors
	var tex:=GradientTexture2D.new() # 径向软阴影，透视与实物共用相机。
	tex.gradient=ramp
	tex.width=96
	tex.height=96
	tex.fill=GradientTexture2D.FILL_RADIAL
	tex.fill_from=Vector2(.5,.5)
	tex.fill_to=Vector2(1,.5)
	var mat:=StandardMaterial3D.new() # 直接乘入底景，保留边缘软过渡。
	mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_texture=tex
	mat.render_priority=-8
	var plane:=QuadMesh.new() # 独立底面不会挡住卡或夹具。
	plane.size=Vector2(2.54,.32)
	plane.material=mat
	return plane

## [param patch] 阴影片，[param at] 屏幕投影的地面中心，[param scale_factor] 物体尺寸，[param lift] 离台高度。
static func shade(patch:MeshInstance3D,at:Vector3,scale_factor:float,lift:float)->void:
	if not patch.rotation.is_zero_approx(): patch.rotation=Vector3.ZERO
	patch.position=at+Vector3(.06+lift*.13,-1.79*scale_factor,-.71)
	patch.scale=Vector3.ONE*scale_factor*maxf(.39,1.0-maxf(0,lift)*.2)

## [param patch] 共用软影，[param floor_space] 货品目标承面，[param receiver] 当前桌面，[param body] 真实实体姿态，[param opening] 书封的实际开度。
## 投影在真实桌面上接住在途物件，贴近目的地时接回铜座局部切线。
static func shade_at_foot(patch: MeshInstance3D,floor_space: Transform3D,receiver: Transform3D,body: Transform3D,opening: float) -> void:
	var foot: Vector3=body.origin-body.basis.y*PAPER_HALF_HEIGHT # 与实体卡芯/书板的下沿统一。
	var inverse: Transform3D=floor_space.affine_inverse() # 卡顶、卡脚和入射光都在同一承面空间计算。
	var local: Vector3=inverse*foot # 从当前真实姿态找到落脚点。
	if receiver!=floor_space:
		var contact: float=1.0-smoothstep(.16,.58,Vector2(local.x,local.z).length()) # 有横向移动时才混合当前与目标承面。
		floor_space=receiver.interpolate_with(floor_space,contact)
		inverse=floor_space.affine_inverse()
		local=inverse*foot
	var light: Vector3=inverse.basis*RiftCommerceLighting.SHOP_KEY # 右侧灯光在桌布上投向左后。
	var incline:=Vector2(light.x,light.z)/maxf(light.y,.1) # 平行光按卡片两端的实际离台高度投射。
	var top: Vector3=inverse*(body.origin+body.basis.y*PAPER_HALF_HEIGHT) # 读本件倾角，软影随翻面和斜倚改变宽长。
	var heel:=Vector2(local.x,local.z)-incline*maxf(local.y,0.0) # 抬起时纸脚投影和实物连续分开。
	var end:=Vector2(top.x,top.z)-incline*maxf(top.y,0.0) # 原卡上缘受光落到桌面的终点。
	var line: Vector2=end-heel # 投影的主轴留出书页合拢和抬起的余量。
	var axis: Vector2=line.normalized() if line.length_squared()>.001 else Vector2(-1.0,0.0) # 竖直正对灯时仍留软接触点。
	var side: Vector3=inverse.basis*body.basis.x # 书页展宽及侧脸遮光量沿实际局部横轴量取。
	var span: Vector2=Vector2(side.x,side.z)-incline*side.y # 灯光方向和观察方向可以不同。
	var width: float=side.length()*(.88+.91*opening)+2.42*absf(span.cross(axis)) # 露出侧边时自然收窄。
	var center: Vector2=heel+line*.42-span*opening*.65 # 开书投影沿装订轴向外侧铺开。
	var basis:=Basis(Vector3(axis.x,0,axis.y)*((line.length()*1.55+width*.74)/2.54),
		Vector3(axis.y,0,-axis.x)*(width/.32),Vector3.UP) # 让同一张软影纹理沿真实光向伸长。
	patch.global_transform=floor_space*Transform3D(basis,Vector3(center.x,.009,center.y))
