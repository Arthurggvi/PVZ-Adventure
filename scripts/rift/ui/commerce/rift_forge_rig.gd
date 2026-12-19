## 后梁换装滑车、可倾卡床与夹爪。工具头挂在导轨上，选中后才移往砧边。
extends Node3D
class_name RiftForgeRig

## 后梁六只接口的屏幕横坐标。
const PARK_X: Array[int]=[278,412,546,680,814,948]
## 卡床前沿铰链的设计像素。
const HINGE:=Vector2(661,486)
## 展览倾角与工作倾角，绕卡床的下缘轴旋转。
const REST: float=-.20
## 平放角度；床架上端向后退，保留俯视可辨的操作面。
const FLAT: float=-1.20
## 轨道先松扣再滑入定位，锁点后的短行程只负责收震。
const RAIL_TRAVEL: float = .43
## 滑车到达限位的归一化时刻。
const RAIL_LOCK: float = .75
## 新头等旧头先抬离工口的时长，单位为秒。
const RAIL_DELAY: float = .058
## 铁匠房里的局部金属拟音。
const Foley := preload("res://scripts/rift/ui/production/rift_commerce_sound.gd")
## 舞台把所有机构、公用卡与材料投到同一相机。
var stage: RiftPhysicalStage
## 固定世界锚点、近景受影台及料口。
var site:=RiftForgeWorksite.new()
## 局部网格与材质。
var m:=RiftForgeMetal.new()
## 卡片下沿随床架旋转的轴。
var hinge: Node3D
## 床架原点到工件中心的世界长度。
var half: float
## 有轨头部、滑车、导柱与活动爪。
var heads: Array[RiftForgeHeads]=[]
## 导轨上的独立滑块。
var trucks: Array[Node3D]=[]
## 各工作头的真实伸缩杆。
var shafts: Array[Node3D]=[]
## 每组三件共用一副坐标架，换相机时按同一投影转交。
var _carriages: Array[Node3D] = []
## 各头最后一次物理采样的位置，单位为世界长度。
var _poses: Array[Vector3] = []
## 各停靠位实际的悬停光比例。
var _glints: Array[float] = []
## 同一时刻唯一被鼠标或键盘指向的机头。
var _previewed: int = -1
## 只在瞄准改变时创建，旧轨会被替换。
var _preview_track: Tween
## 承载本室预热的短拟音和复用声部。
var foley := Node.new()
## 左右衬皮夹爪。
var jaws: Array[Node3D]=[]
## 书脊夹具与后封托垫，在卡片加工时整体退开。
var book_fixture: Node3D
## 只夹住装订脊的一侧压脚。
var spine_grip: Node3D
## 当前工件中心相对床架的支承高度。
var surface_z: float=.075
## 书的缩放，用于让夹脚对准书脊侧边而非封面画心。
var book_scale: float=1.0
## 当前装上的工具序号。
var selected: int=-1
## 换装过程与加工行程互斥。
var switching: Tween
## 已停靠或正在收回的工具位置。
var parks: Array[Vector3]=[]
## 固定收纳盘，随材料选择切换开合。
var cabinet:=RiftForgeCabinet.new()
## 工作轴的静置基准；机械回弹以它为零位。
var axle: Vector3

## [param world_stage] 房间三维空间，[param stagger] 翻牌期间将床架、滑车与收纳盘分到不同帧。
func build(world_stage: RiftPhysicalStage,stagger: bool=false) -> void:
	stage=world_stage
	stage.world.add_child(self)
	half=(stage.point(Vector2(0,0))-stage.point(Vector2(0,130))).length()
	var base:=stage.point(HINGE,.0) # 台盘上的前铰链。
	hinge=m.joint(self,base)
	axle=base
	hinge.rotation.x=REST
	hinge.scale.x=260.0/276.0
	_bed(base)
	_binding()
	var tree: SceneTree=get_tree() # 离开页面时不再完成下一批装配。
	if stagger:
		await stage.prime_viewport(stage.viewport)
		if not is_inside_tree(): return
		await tree.process_frame
		if not is_inside_tree(): return
	var dock_start:=get_child_count() # 后续新件均属固定停靠梁。
	await _rack(stagger)
	if not is_inside_tree(): return
	for i:int in range(dock_start,get_child_count()): stage.set_layer(get_child(i),stage.DOCK) # 近景只保留工作头。
	cabinet.build(self,stage,m)
	stage.set_layer(cabinet.root,stage.SHELF)
	if stagger:
		await tree.process_frame
		if not is_inside_tree(): return
	stage.world.add_child(site)
	site.build(stage,axle,1.0)
	foley.name = "ForgeFoley"
	add_child(foley)
	Foley.prepare_forge(foley)

## [param base] 铰链位置。床板背衬与前挡边共用铰链，底座固定于原画台面。
func _bed(base: Vector3) -> void:
	m.block(self,base+Vector3(0,-.14,-.50),Vector3(2.69,.25,1.57),m.IRON)
	m.block(self,base+Vector3(0,-.19,.22),Vector3(2.62,.12,.18),m.BRASS)
	for sx: int in [-1,1]: # 卡床轴承、脚垫与锁紧螺丝。
		m.block(self,base+Vector3(sx*1.22,-.13,.03),Vector3(.31,.34,.48),m.STEEL)
		m.bolt(self,base+Vector3(sx*1.22,-.12,.28),.089)
	m.rod(self,base+Vector3(-1.35,0,0),base+Vector3(1.35,0,0),.104,m.BRASS)
	m.block(hinge,Vector3(0,half,-.19),Vector3(2.18,half*2+.12,.20),m.IRON)
	m.block(hinge,Vector3(0,half,-.078),Vector3(2.08,half*2+.045,.045),m.BRASS)
	m.block(hinge,Vector3(0,half,-.048),Vector3(1.99,half*2-.05,.035),m.LEATHER)
	m.block(hinge,Vector3(0,.035,.04),Vector3(2.21,.12,.22),m.BRASS)
	for sx: int in [-1,1]: # 夹爪从边缘受力，中央插画不参与挤压。
		var jaw:=m.joint(hinge,Vector3(sx*1.16,.72,0)) # 独立沿 X 夹进。
		m.block(jaw,Vector3(0,0,-.05),Vector3(.22,.50,.23),m.STEEL)
		m.block(jaw,Vector3(-sx*.065,0,.065),Vector3(.19,.29,.095),m.BRASS)
		m.bolt(jaw,Vector3(.01,.14,.08),.045)
		jaws.append(jaw)

## 书后封由两道覆皮软垫托起；单侧装订夹避开右边活动的书扣。
func _binding() -> void:
	book_fixture=m.joint(hinge,Vector3.ZERO)
	for y: float in [.38,half*1.71]: # 后封两端的担梁，软垫顶面在局部 Z=.075。
		m.block(book_fixture,Vector3(0,y,.005),Vector3(1.94,.23,.09),m.BRASS)
		m.block(book_fixture,Vector3(0,y,.06),Vector3(1.85,.195,.03),m.LEATHER)
	spine_grip=m.joint(book_fixture,Vector3.ZERO)
	m.block(spine_grip,Vector3(-.05,0,-.22),Vector3(.13,.67,.41),m.IRON)
	m.block(spine_grip,Vector3(.025,0,.024),Vector3(.22,.49,.062),m.BRASS)
	m.block(spine_grip,Vector3(.064,0,-.018),Vector3(.13,.40,.024),m.LEATHER)
	m.bolt(spine_grip,Vector3(-.040,0,.061),.048)
	book_fixture.hide()

## [param enabled] 书本用单侧书脊夹，卡片用双边爪；[param scale_factor] 工件真实比例。
func use_book(enabled: bool,scale_factor: float) -> void:
	book_fixture.visible=enabled
	book_scale=scale_factor
	# 后封板中心距原点 .216，半厚 .056；将实际后封外表面托在软垫上。
	surface_z=.075+(.216+.056)*book_scale if enabled else .075
	for jaw: Node3D in jaws: jaw.visible=not enabled # 卡上的两只薄边爪不碰书脊或活动封板。

## [param stagger] 初次进房每帧装配两组滑车，完成前仍留在选关翻牌之后。
func _rack(stagger: bool) -> void:
	var tree: SceneTree=get_tree() # 仅在翻牌期跨帧，读档直接装配。
	var left:=stage.point(Vector2(226,97),-.58) # 阴影里实装的后梁左端。
	var right:=stage.point(Vector2(1003,97),-.58) # 后梁右端。
	m.block(self,(left+right)*.5,Vector3(right.x-left.x+.22,.26,.31),m.IRON)
	m.rod(self,left+Vector3(0,.10,.20),right+Vector3(0,.10,.20),.055,m.BRASS)
	m.rod(self,left+Vector3(0,-.10,.20),right+Vector3(0,-.10,.20),.046,m.STEEL)
	for sx: int in [0,1]: # 端座将后梁的下压力传到墙面铸铁座。
		var pos: Vector3=left if sx==0 else right # 实际受力端。
		var inward: float=1.0 if sx==0 else -1.0 # 斜撑朝框架内侧。
		m.block(self,pos+Vector3(0,-.16,-.06),Vector3(.31,.60,.30),m.IRON)
		m.block(self,pos+Vector3(0,-.39,.065),Vector3(.29,.13,.23),m.COPPER)
		m.rod(self,pos+Vector3(0,-.34,.08),pos+Vector3(inward*.33,-.055,.08),.051,m.BRASS,10)
		m.bolt(self,pos+Vector3(0,.01,.166),.071)
		m.bolt(self,pos+Vector3(0,-.40,.18),.043)
	for i: int in 6: # 初始均在各自泊位，选中一件进入机座。
		var park:=stage.point(Vector2(PARK_X[i],168),-.26) # 工作端原点。
		parks.append(park)
		var carriage := m.joint(self, Vector3.ZERO) # 换视口时滑块、导柱和工具能一起维持同一投影。
		_carriages.append(carriage)
		_poses.append(park)
		_glints.append(0.0)
		var truck:=m.joint(carriage,Vector3(park.x,left.y,park.z)) # 滑车前后夹紧上下导轨。
		m.block(truck,Vector3.ZERO,Vector3(.35,.25,.30),m.STEEL)
		m.bolt(truck,Vector3(0,0,.17),.065)
		trucks.append(truck)
		shafts.append(m.rod(carriage,Vector3.ZERO,Vector3.UP,.060,m.BRASS))
		var kit:=RiftForgeHeads.new() # 每一工位的头部和活动轴。
		kit.m=m
		kit.build(carriage,i)
		kit.prepare_glint(carriage)
		kit.root.rotation.y=-.22 if i%2==0 else .18
		heads.append(kit)
		at(i,park)
		if stagger and i in [1,3]:
			await tree.process_frame
			if not is_inside_tree(): return

## [param shown] 材料匣是否展开，[param quality] 淬质时四格为上方的两种物料夹留位。
func drawer(shown: bool,quality: bool) -> void:
	stage.request_layout_update()
	cabinet.root.visible=shown
	cabinet.tray.position.y=-.315 if quality else 0.0

## [param i] 工具序号，[param pos] 工作端；驱动机头、同轨滑块以及随长度变化的圆导柱。
func at(i: int,pos: Vector3) -> void:
	_poses[i] = pos
	var parked: float = 1.0 - smoothstep(0.0, .29, pos.distance_to(parks[i])) # 滑出泊位时小抬升自然并入脱扣行程。
	heads[i].root.position = pos + Vector3.UP * (.094 * _glints[i] * parked)
	var truck: Node3D=trucks[i] # 滑车仅沿轨道横移。
	truck.position.x=pos.x
	var a: Vector3=truck.position # 导柱固定端。
	var b: Vector3=heads[i].root.transform * Vector3(0,.57,-.06) # 与滑车处于同一坐标架，换镜时不离轴。
	var length: float=maxf(.01,a.distance_to(b)) # 与导柱真实长度匹配。
	shafts[i].position=(a+b)*.5
	shafts[i].quaternion=Quaternion(Vector3.UP,(b-a).normalized())
	shafts[i].scale.y=length

## [param lit] 瞄准或退出，[param i] 原生工具热区序号。只唤醒实际改变的视口。
func preview_tool(lit: bool, i: int) -> void:
	if not lit and _previewed != i: return
	var next: int = i if lit else -1 # 快扫过几个工具时只响应最新指针。
	if next == _previewed: return
	_previewed = next
	if _preview_track != null and _preview_track.is_valid(): _preview_track.kill()
	_preview_track = create_tween().set_parallel(true).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	for n: int in heads.size(): # 已静止的机头没有动画、绘制或材质写入。
		var target: float = 1.0 if n == next else 0.0 # 选中的机头靠刻印表示状态，悬停本身仍可退回。
		if is_equal_approx(_glints[n], target): continue
		_preview_track.tween_method(_tool_glint.bind(n), _glints[n], target, .135 if n == next else .18)
		if n == selected: stage.wake(.21)
		else: stage.request_layout_update(.21)

## [param amount] 预览比例，[param i] 实物机头。位置与换装共用同一实际基线。
func _tool_glint(amount: float, i: int) -> void:
	_glints[i] = amount
	heads[i].show_glint(amount)
	if _poses[i].distance_squared_to(parks[i]) < .29 * .29: at(i, _poses[i])

## [param i] 工位号，[param instant] 初次入场直接就位。再次选择会接续未走完的收回轨迹。
func choose(i: int,instant: bool=false) -> void:
	if i==selected: return
	if switching!=null and switching.is_valid(): switching.kill()
	var previous: int=selected # 已在泊位层的其它工具无需再次遍历全部零件。
	selected=i
	var ready: Vector3 = ready_point() # 工件左边外侧的机头正位。
	if instant:
		stage.set_layer(_carriages[i], stage.WORK)
		at(i, ready)
		return
	if previous >= 0: _match_camera(previous, stage.DOCK)
	_match_camera(i, stage.WORK)
	switching = create_tween().set_parallel(true)
	for n: int in heads.size(): # 尚未归泊的旧头从当前显示姿态续走。
		var goal: Vector3 = ready if n == i else parks[n] # 唯一进入工作位的机头。
		var mount: Node3D = _carriages[n] # 三连件的投影保持变换随滑车释放。
		if _poses[n].is_equal_approx(goal) and mount.transform.is_equal_approx(Transform3D.IDENTITY): continue
		var span: float = RAIL_TRAVEL if n == i else .36 # 退回较快，前往工作台的头有实际制动尾段。
		switching.tween_method(_slide_to.bind(n, _poses[n], goal, mount.transform), 0.0, 1.0, span).set_delay(RAIL_DELAY if n == i else 0.0)
	switching.tween_callback(Foley.contact.bind(foley, "rail_release", .76)).set_delay(.02)
	switching.tween_callback(Foley.contact.bind(foley, "rail_slide", .92)).set_delay(.125)
	if previous >= 0:
		switching.tween_callback(Foley.contact.bind(foley, "rail_dock", .57)).set_delay(.36 * RAIL_LOCK)
	switching.tween_callback(_engage).set_delay(RAIL_DELAY + RAIL_TRAVEL * RAIL_LOCK)
	stage.request_layout_update(RAIL_DELAY + RAIL_TRAVEL + .04)
	stage.wake(RAIL_DELAY + RAIL_TRAVEL + .04)

## [param i] 真实换层工具，[param layer] 新视口所见层。两个相机同焦距，换过去的当帧逐顶点仍处在原屏幕坐标。
func _match_camera(i: int, layer: int) -> void:
	var mount: Node3D = _carriages[i] # 上一轮未收完的转换仍是可见的正确起点。
	if stage.director.is_close:
		var near: Camera3D = stage.closeup.camera # 近景可能仍在缓入或带着上一击的微反冲。
		var far: Camera3D = stage.camera # 固定泊位相机使用同一视角。
		var source: Camera3D = far if layer == stage.WORK else near # 当前仍正在显示机件的相机。
		var target: Camera3D = near if layer == stage.WORK else far # 方向取决于实际换层。
		mount.global_transform = target.get_camera_transform() * source.get_camera_transform().affine_inverse() * mount.global_transform
	stage.set_layer(mount, layer)

## [param t] 换装进度，[param i] 机头，[param a] 起点，[param b] 终点，[param transfer] 交接时的坐标架。
func _slide_to(t: float, i: int, a: Vector3, b: Vector3, transfer: Transform3D) -> void:
	var lift: float = smoothstep(0.0, .24, t) * (1.0 - smoothstep(.55, RAIL_LOCK, t)) # 脱扣后才高速横移，压向挡块前缩回。
	var slide: float = clampf((t - .13) / (RAIL_LOCK - .13), 0.0, 1.0) # 终点仍带速度撞上限位。
	var settle: float = clampf((t - RAIL_LOCK) / (1.0 - RAIL_LOCK), 0.0, 1.0) # 一次回弹，随后摩擦归零。
	var recoil: float = sin(settle * TAU) * pow(1.0 - settle, 2.0) # 位置连续，限位产生可见停顿。
	var pos: Vector3 = a.lerp(b, slide * slide * (2.22 - 1.22 * slide)) # 从拉紧的起点加速。
	pos.y += .26 * lift + .15 * recoil
	pos.z += (.17 if i == selected else -.19) * lift
	pos.x += signf(b.x - a.x) * (.115 * recoil - .082 * sin(PI * smoothstep(0.0, .22, t)))
	_carriages[i].transform = transfer.interpolate_with(Transform3D.IDENTITY, smoothstep(0.0, RAIL_LOCK, t))
	at(i, pos)

## 新头抵住工位限位的同一帧，清脆锁扣前沿压过低频机座。
func _engage() -> void:
	Foley.contact(foley, "rail_lock", 1.03)
	Foley.contact(foley, "rail_body", .62)
	stage.director.impact(Vector2(.017, -.022))

## [param tilt] 绕底部轴的加工倾角，[param clamp] 夹持比例，[param strain] 工具局部力造成的短程位移，返回真实卡心。
func bed(tilt: float,clamp: float,strain: Vector3=Vector3.ZERO) -> Vector3:
	hinge.position=axle+strain
	hinge.rotation.x=tilt
	for i: int in 2: jaws[i].position.x=(-1.0 if i==0 else 1.0)*(1.16-.15*clamp) # 夹尖仅触及包边。
	if book_fixture.visible:
		# 书脊外侧距中心 1.247，压脚随床宽换算；卸力时向书左和上方退开。
		spine_grip.position=Vector3(-1.247*book_scale/hinge.scale.x-.085-.14*(1-clamp),half,surface_z+.255*book_scale+.032+.115*(1-clamp))
	return hinge.to_global(Vector3(0,half,surface_z))

## 返回唯一正在工具台候命的位置。
func ready_point() -> Vector3:
	return site.anchor("ready")
