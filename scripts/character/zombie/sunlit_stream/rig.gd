## 林溪水客的分件骨架。衣服跟随原生躯干，帽子随头转，工具和手在身体局部空间求解，断肢交还原生动画。
extends RefCounted

## 水客的稳定注册表编号。
const Species := CharacterRegistry.ZombieType
## 独立衣片和道具图集。
const Parts := preload("res://scripts/character/zombie/sunlit_stream/art.gd")
## 竹节和容器。
const Kit := preload("res://scripts/character/zombie/sunlit_stream/equipment.gd")
## 两段骨骼手臂。
const Arm := preload("res://scripts/character/zombie/sunlit_stream/arm.gd")
## 只有垂钓者会装配钓线。
const Angling := preload("res://scripts/character/zombie/sunlit_stream/angling.gd")
## 原生动画所有身体轨道的局部父节点。
var body: Node2D
## 角色的衬衫随这条原生轨道呼吸、摆动和前倾。
var chest: Sprite2D
## 未受损时的手部参考，消失表示原生手臂已经掉落。
var hand: Node2D
## 帽檐与原生头骨的局部关系。
var hat: Sprite2D
## 近侧前臂能被打掉。
var near_arm := Arm.new()
## 远侧手臂持握主道具。
var far_arm := Arm.new()
## 后景的竹篓、网和手。
var back := Node2D.new()
## 贴水的载具。
var seat := Node2D.new()
## 前景手持道具。
var front := Node2D.new()
## 从装束坐标取得落水位置。
var anchors: Dictionary[StringName,Node2D] = {}
## 漂流瓶、捕萤者和散筏的撑篙者沿用原生泳圈。
var duck: Node2D
## 钓具在破坏后不再求解。
var tackle: Angling
## 处于半空的篙、网杆或荷叶伞。
var staff: Node2D
## 荷叶伞上的奔流水珠。
var beads: Array[Sprite2D] = []
## 装束当前的玻璃器皿，可绑定局部溪面折射。
var glass: Sprite2D
## 罐内及网边的萤火。
var sparks: Array[Sprite2D] = []
## 罐子在第二次命中后出现裂纹。
var cracks: Sprite2D
## 携带信件的容器骨架。
var bundle: Node2D
## 垂钓者搅水的脚。
var foot: Sprite2D
## 筏上独立的竹节。
var poles: Array[Sprite2D] = []
## 前层遮住衣摆，背层露出一截内壁，两个图层绕同一转轴晃动。
var rear: Sprite2D
## 穿着的衣片不干预原生血量换装。
var garb: Sprite2D
## 撑篙时撑起的两腿，落水后收进泳圈。
var waders: Array[Sprite2D] = []
## 原版鸭圈的白沫只在确有泳圈时可见。
var foam: Array[CanvasItem] = []
## 筏子散开后短暂落水的纵向行程，单位为像素。
var freeboard := 0.
## 触底后保持在溪床的竹篙锚点，离水时释放。
var planted := Vector2.INF
## 各水上载具共用的乘坐高度，单位为本体局部像素。
var water := 85.
## 保留原生各层的显示方式，在水中死亡时恢复对应残肢。
var hidden: Array[CanvasItem] = []
## 角色自己的内外臂弯曲方向。
var palms_open := false

## 在原有 [param actor] 下装配，不另起整身序列；备战、图鉴与战场走相同图层。
func mount(actor: Zombie001Norm) -> void:
	body = actor.get_node(^"Body/BodyCorrect")
	chest = body.get_node(^"Zombie_body")
	hand = body.get_node(^"Zombie_outerarm_hand")
	duck = body.get_node(^"Zombie_duckytube")
	var head := body.get_node(^"Anim_head/Anim_head1") as Sprite2D # 嘴与头两条轨道保持各自的动画。
	var sleeve: StringName = &"linen" # 两只袖口跟随手臂独立旋转。
	var suit: StringName = &"shirt" # 胸口不与帽子、臂膀合并。
	body.get_node(^"Zombie_tie").modulate.a = .0
	for path: String in ["Anim_innerarm","Zombie_outerarm_upper","Zombie_outerarm_lower","Zombie_outerarm_hand"]: # 隐去原西装的各层，但保留其可见状态供掉落系统判断。
		var item := body.get_node(path) as CanvasItem # 原生绘制容器，不移除轨道目标。
		item.modulate.a = .0
		hidden.append(item)
	back.name = "Behind"
	body.add_child(back)
	body.move_child(back,1)
	body.add_child(seat)
	body.move_child(seat,duck.get_index()+1)
	body.add_child(front)
	front.name = "Equipment"
	seat.name = "Craft"
	duck.visible = false
	foam.assign(actor.swim_box_component.whitewater)
	for edge: CanvasItem in foam: # 筐、叶、筏不沿用鸭圈的白沫轮廓。
		edge.modulate.a = 1. if actor.zombie_type in [Species.Z070FireflyCatcher,Species.Z071BottleDrifter] else .0
	match actor.zombie_type:
		Species.Z067Angler:
			suit = &"flower_shirt"
			sleeve = &"hibiscus"
			hat = Parts.piece(head,&"sun_hat")
			hat.position = Vector2(26.,9.)
			rear = Parts.piece(back,&"tube")
			rear.scale *= .91
			var lip := Parts.piece(seat,&"tube_lip") # 外侧补丁遮住衣摆。
			lip.scale *= .91
			var knee := Parts.piece(seat,&"knee") # 卷起的牛仔裤向前折叠。
			knee.position = Vector2(-29.,-4.)
			knee.scale *= .8
			foot = Parts.piece(seat,&"foot")
			foot.scale *= .72
			tackle = Angling.new()
			tackle.mount(front)
			anchors[&"bobber"] = tackle.bob
		Species.Z068Punter:
			suit = &"straw_cape"
			sleeve = &"thatch"
			hat = Parts.piece(head,&"bamboo_hat")
			hat.position = Vector2(26.,8.)
			_raft()
		Species.Z069LotusImp:
			sleeve = &""
			suit = &"bare"
			_imp(actor,head)
		Species.Z070FireflyCatcher:
			duck.visible = true
			_lantern()
		Species.Z071BottleDrifter:
			suit = &"sailor"
			sleeve = &"navy"
			hat = Parts.piece(head,&"cap")
			hat.position = Vector2(24.,10.)
			duck.visible = true
			_post()
	if is_instance_valid(hat):
		anchors[&"hat"] = hat
		body.get_node(^"Anim_hair").hide()
	chest.self_modulate.a = .0
	garb = Parts.piece(chest,suit)
	far_arm.install(back,sleeve,false)
	near_arm.install(front,sleeve,true)
	if actor.zombie_type==Species.Z068Punter:
		far_arm.fist.reparent(front,false)
		front.move_child(far_arm.fist,near_arm.limb.get_index())
	if actor.character_init_type!=Character000Base.E_CharacterInitType.IsNorm:
		body.get_node(^"leg").hide()
		# 备战和图鉴没有入水过渡，直接使用坐在水上的姿态。
		body.position.y += 17.
	actor.get_node(^"Body/NodeDrop/Node2D_Hand_Drop/Hand_Drop/Zombie_outerarm_lower").self_modulate = Color("827b62")

## 四根承重竹和一根外侧短竹有独立的水面摆幅，松绑时由水线接管碎片。
func _raft() -> void:
	freeboard = 22.
	body.position.y -= freeboard
	for i: int in 5: # 筏头略向左低垂。
		poles.append(Kit.culm(seat,i))
	for side: float in [-1.,1.]: # 两条颜色相同、松紧不同的束绳。
		var band := Parts.piece(seat,&"lash") # 绳结。
		band.position.x = 37.*side
		band.rotation = side*.082
		var leg := Parts.piece(back,&"wader") # 单独的裤腿和泥鞋。
		leg.position = Vector2(51.+side*10.,67.)
		leg.rotation = -.14*side
		leg.scale *= .71
		waders.append(leg)
	staff = Node2D.new()
	front.add_child(staff)
	Kit.stem(staff,Vector2(0.,-120.),Vector2.ZERO,Color("aa7a39"),4.4)
	anchors[&"pole"] = staff
	var grip := Node2D.new() # 碎筏时手边的长篙从中段开始翻滚。
	staff.add_child(grip)
	grip.position.y = -52.
	anchors[&"shaft"] = grip

## [param actor] 借用泳姿和水中死亡，头、下颌及掉落头部保留小鬼自己的原画。[param head] 是仍由动画控制的头部节点。
func _imp(actor: Zombie001Norm, head: Sprite2D) -> void:
	var jaw := body.get_node(^"Anim_head2/Anim_head2") as Sprite2D # 下巴独立啃咬。
	var skull := actor.get_node(^"Body/NodeDrop/Node2D_Head_Drop/Head_Drop/Anim_head1") as Sprite2D # 断头不能恢复成人面孔。
	var chin := actor.get_node(^"Body/NodeDrop/Node2D_Head_Drop/Head_Drop/Anim_head2") as Sprite2D # 掉落的嘴也匹配小鬼。
	head.texture = preload("res://assets/reanim/Zombie_imp_head.png")
	jaw.texture = preload("res://assets/reanim/Zombie_imp_jaw.png")
	skull.texture = head.texture
	chin.texture = jaw.texture
	# 成人泳姿的上下颌锚点相隔约四十像素，小鬼原画只有二十五；将后脑沿颈线下移，保留原来的咬合行程。
	head.offset = Vector2(5.,13.)
	jaw.offset = Vector2(1.,-2.)
	for bone: Node2D in [head.get_parent(),jaw.get_parent()]: # 缩放原生轨道的共同原点，保留张嘴动画。
		bone.scale = Vector2.ONE*1.26
		bone.position += Vector2(-2.,-10.)
	skull.offset = Vector2(-18.,-20.)
	chin.position = skull.position
	chin.offset = Vector2(-13.,5.)
	chin.get_parent().get_node(^"Anim_hair").hide()
	chin.get_parent().get_node(^"Anim_tongue").hide()
	body.get_node(^"Anim_tongue").hide()
	body.get_node(^"Anim_hair").hide()
	body.scale *= .82
	body.position += Vector2(56.,86.)*.18
	rear = Parts.piece(back,&"leaf")
	rear.scale *= 1.13
	var legs := Parts.piece(seat,&"trunks") # 蹲坐在叶片内侧。
	legs.position = Vector2(-4.,2.)
	legs.scale *= .91
	var lip := Parts.piece(seat,&"pad_lip") # 向上卷曲的叶缘。
	lip.scale *= 1.13
	var goggles := Parts.piece(head,&"goggles") # 戴在额头上，眼睛露在镜框下。
	goggles.position = Vector2(23.,23.)
	goggles.rotation = -.16
	goggles.scale *= .77
	staff = Node2D.new()
	front.add_child(staff)
	Kit.stem(staff,Vector2(0.,11.),Vector2(0.,-63.),Color("698933"),4.1)
	var canopy := Parts.piece(staff,&"parasol") # 叶柄顶端为伞盖的中心。
	canopy.position.y = -63.
	anchors[&"parasol"] = canopy
	for i: int in 4: # 水珠依次在伞顶聚成。
		var bead := Parts.piece(staff,&"bead") # 不随伞柄拉长。
		bead.position = Vector2(-26.+i*18.,-76.+sin(float(i)*2.1)*5.)
		beads.append(bead)

## 一手提罐一手抄网，背篓位于真实头部和躯干之后。
func _lantern() -> void:
	var strap := PackedVector2Array([Vector2(51.,34.),Vector2(69.,31.),Vector2(77.,43.),Vector2(61.,62.)]) # 篓口两头都压在背带上。
	Kit.line(back,6.,Color("322719")).points = strap
	Kit.line(back,3.,Color("b29c59")).points = strap
	var creel := Parts.piece(back,&"basket") # 竹编小篓。
	creel.position = Vector2(71.,42.)
	creel.scale *= .91
	creel.rotation = .16
	staff = Node2D.new()
	back.add_child(staff)
	Kit.stem(staff,Vector2(0.,13.),Vector2(0.,-66.),Color("c19243"),3.4)
	var net := Parts.piece(staff,&"net") # 网口独立偏转。
	net.position = Vector2(1.,-64.)
	net.scale *= .81
	bundle = Node2D.new()
	front.add_child(bundle)
	Kit.line(bundle,1.6,Color("493523")).points = PackedVector2Array([Vector2(-9.,10.),Vector2.ZERO,Vector2(9.,10.)])
	glass = Kit.vessel(bundle,&"jar",null)
	glass.position = Vector2(0.,24.)
	glass.scale *= .92
	anchors[&"jar"] = glass
	cracks = Parts.piece(bundle,&"cracks")
	cracks.position = Vector2(0.,28.)
	cracks.hide()
	var lantern := Kit.light(bundle,76.,Color(1.,.87,.28,.42)) # 放在罐边的暖色散光。
	lantern.position = Vector2(0.,25.)
	for i: int in 7: # 六只在罐中，一只靠近网口。
		sparks.append(Kit.light(bundle if i<6 else staff,14. if i<6 else 28.,Color("ffdf4b")))

## 信封与卷纸夹在瓶子的反光边线之间，摇摆时按瓶中液体的惯性稍迟转动。
func _post() -> void:
	bundle = Node2D.new()
	front.add_child(bundle)
	glass = Kit.vessel(bundle,&"bottle",null)
	anchors[&"bottle"] = bundle
	var cork := Parts.piece(bundle,&"cork") # 塞子和信纸均可在落水后独立分离。
	cork.position.x = -47.
	var note := Parts.piece(bundle,&"letter") # 正面露出私信封口。
	note.position = Vector2(10.,4.)
	note.rotation = .12
	var page := Parts.piece(bundle,&"rolled") # 小卷纸从信封旁边露出。
	page.position = Vector2(7.,-7.)
	page.rotation = -.12
	anchors[&"page"] = page
	var stripe := Parts.piece(bundle,&"shine") # 瓶壁最前方的亮纹。
	stripe.position = Vector2(10.,2.)
	stripe.modulate.a = .83
	bundle.scale = Vector2.ONE*.80

## 水线在正式生成后交付已有的 [param background]，额外的图鉴或备战模型不申请任何视口。
func illuminate(background: Texture2D) -> void:
	Kit.reflect(glass,background)

## 返回 [param key] 对应的实时世界落点。尚未展开的工具退回本体，不使用上一局的位置。
func point(key: StringName) -> Vector2:
	var pin := anchors.get(key) as Node2D # 工作中的工具或衣饰。
	return pin.global_position if is_instance_valid(pin) else body.global_position

## [param actor] 保持原始口型、躯干曲线、头部和伤害组件。[param delta] 是本体本帧经过的行动秒。
func pose(actor: Variant, delta: float) -> void:
	var t: float = actor.age # 当前动作时钟。
	var bob := sin(t*2.84)*1.32+.52*sin(t*4.19) # 不与大浪完全同相。
	var shoulder := chest.position+chest.transform.basis_xform(Vector2(28.,16.)) # 靠近屏幕一侧。
	var far_shoulder := chest.position+chest.transform.basis_xform(Vector2(2.,17.)) # 内侧握点随进食前倾。
	var near_grip := shoulder+Vector2(-18.,24.+bob) # 缺省划水动作。
	var far_grip := far_shoulder+Vector2(-22.,18.+bob) # 主要物件用远臂持握。
	var near_angle := .0 # 近手旋转弧度。
	var far_angle := .0 # 远手旋转弧度。
	var broken: bool = actor.broken # 断开的物件由战场接手。
	var lost := not hand.visible # 原生外臂的掉落节点状态。
	var open_far := false # 手部张开时恢复划水。
	palms_open = false
	if is_instance_valid(hat):
		hat.rotation = -.079+.045*sin(t*1.7)+.025*sin(t*4.)
	seat.position = Vector2(51.,water-8.+bob)
	seat.rotation = .034*sin(t*2.3)
	match actor.zombie_type:
		Species.Z067Angler:
			seat.position.y -= 6.
			seat.position.x += 2.
			foot.position = Vector2(-30.,-4.+2.7*sin(t*2.2))
			foot.rotation = .21+.34*cos(t*2.2)
			tackle.animate(actor,water,far_grip+Vector2(0.,-6.))
			far_grip = tackle.hold
			near_grip = tackle.reel.position+Vector2(7.,1.)
			far_angle = -.43
			near_angle = .38
			if actor.cast==actor.Cast.REST and not lost and hat.is_visible_in_tree() and actor.cast_time<1.49:
				var reach := smoothstep(.09,.72,actor.cast_time)-smoothstep(.88,1.45,actor.cast_time) # 慢抬手，压一压被风掀起的帽檐。
				near_grip = near_grip.lerp(body.to_local(hat.global_position)+Vector2(23.,9.),reach)
				hat.rotation += reach*.091
				near_angle = lerpf(.38,1.38,reach)
		Species.Z068Punter:
			duck.visible = broken
			staff.visible = not broken
			for leg: Sprite2D in waders: # 破筏后不隐藏另一只划水的手。
				leg.visible = not broken
			hat.visible = not broken
			seat.visible = not broken
			if not broken:
				var press: float = smoothstep(.54,1.63,actor.stroke) # 入水后沿水底向后推。
				var lift: float = smoothstep(1.63,3.55,actor.stroke) # 抽篙。
				var turn := press-lift # 向后扫动的比例。
				var tipped := Vector2(9.+51.*turn,water+26.-32.*sin(lift*PI)-7.*(1.-smoothstep(.05,.54,actor.stroke))) # 抽篙时让篙尖离水。
				if actor.stroke>=.54 and actor.stroke<1.63 and not actor.is_attack:
					if not planted.is_finite():
						planted = body.to_global(tipped)
					tipped = body.to_local(planted)
				else:
					planted = Vector2.INF
				staff.position = tipped
				# 篙尾掠过斗笠前缘。实际位移改变时，先定撑点，再从篙上取两只手的握点。
				var brim := body.to_local(hat.global_position).x-51.+3.*sin(t*2.) # 帽檐外的空隙。
				staff.rotation = asin(clampf((brim-tipped.x)/120.,-.83,.17))
				far_grip = staff.transform*Vector2(0.,-61.+8.*sin(lift*PI))
				near_grip = staff.transform*Vector2(0.,-40.+9.*sin(lift*PI))
				near_angle = staff.rotation
				far_angle = near_angle
				seat.position.y += 20.
				seat.rotation += -.045*press*(1.-lift)
				var strain := 1.-float(actor.health.curr_hp_armor1)/maxf(1.,actor.health.max_hp_armor1) # 剩余绑缚力。
				for i: int in poles.size(): # 越接近散架，竹节晃动越大。
					poles[i].rotation = .021*sin(t*2.12+i*.38)+strain*.061*sin(t*4.21+i*2.)
			else:
				if freeboard>0.:
					var drop := minf(freeboard,delta*135.) # 落水的位移只在衣片根部，碰撞和血条保持原位置。
					body.position.y += drop
					freeboard -= drop
					for edge: CanvasItem in foam: # 等扎入水面再露出白沫。
						edge.modulate.a = 1.-freeboard/22.
					garb.self_modulate = Color("99abae")
				palms_open = true
				open_far = true
		Species.Z069LotusImp:
			staff.visible = not broken
			seat.rotation += .054*sin(t*3.8)
			if not broken:
				near_grip = shoulder+Vector2(6.,10.+bob)
				near_grip.x -= actor.shield*25.
				staff.position = near_grip if not lost else far_shoulder+Vector2(9.-actor.shield*25.,4.+bob)
				staff.rotation = .29+.063*sin(t*2.5)-actor.shield*1.75
				near_angle = staff.rotation
				if lost:
					far_grip = staff.position
					far_angle = staff.rotation
				for i: int in beads.size(): # 聚水时伞边会略微下垂。
					var fraction := clampf(float(actor.fill)*1.37-i*.117,0.,1.) # 小珠错开长大。
					beads[i].scale = Vector2.ONE*(.087+.324*fraction)
					beads[i].visible = fraction>.0
			else:
				palms_open = true
			open_far = not lost or broken
		Species.Z070FireflyCatcher:
			var chase := smoothstep(.0,.53,t-actor.chase_at)-smoothstep(.55,1.04,t-actor.chase_at) # 网口慢收快放。
			far_grip.y -= 6.
			staff.position = far_grip
			staff.rotation = -.37+.18*sin(t*1.86)-.77*chase
			staff.visible = not broken
			far_angle = staff.rotation
			bundle.visible = not broken
			if not broken:
				near_grip = shoulder+Vector2(-24.,-4.+bob)
				bundle.position = near_grip
				bundle.rotation = .126*sin(t*1.84)
				cracks.visible = actor.strikes>=2
				for i: int in sparks.size(): # 罐内每只萤火有单独周期和高低。
					var f := t*(1.5+i*.11)+i*2.3 # 发光相位。
					sparks[i].position = Vector2(8.*cos(f),26.+9.*sin(f*1.7)) if i<6 else Vector2(-15.+18.*sin(t),-96.+14.*cos(t*2.2))
					sparks[i].self_modulate.a = .54+.46*sin(f)
			else:
				open_far = true
				palms_open = true
		Species.Z071BottleDrifter:
			bundle.position = Vector2(32.,water-19.+bob)
			bundle.rotation = .16+.095*sin(t*2.3)
			anchors[&"page"].rotation = -.14+.052*sin(t*2.3-.29)
			far_grip = bundle.transform*Vector2(-28.,4.)
			near_grip = bundle.transform*Vector2(25.,11.)
			far_angle = -.53
			near_angle = .46
	if is_instance_valid(rear):
		rear.position = seat.position
		rear.rotation = seat.rotation
	if palms_open:
		near_grip += Vector2(9.*cos(5.7*t),6.*sin(5.7*t))
	if open_far:
		far_grip -= Vector2(9.*cos(5.7*t),6.*sin(5.7*t))
	near_arm.bend(shoulder,near_grip,near_angle,lost,palms_open)
	far_arm.bend(far_shoulder,far_grip,far_angle,false,open_far)
	if is_instance_valid(glass) and bundle.visible and delta>.0:
		(glass.material as ShaderMaterial).set_shader_parameter(&"turn",bundle.rotation)

## 分件离手后还原主体动画。手臂和头部已隐藏时绝不复原它们的可见标记。
func release() -> void:
	body.position.y += freeboard
	freeboard = .0
	for edge: CanvasItem in foam: # 水中死亡动画自身会管理白沫时长。
		edge.modulate.a = 1.
	# 回到水中死亡轨道时把原来的衣袖交还骨骼，避免从短衫突然切回西装、领带。
	near_arm.release(body.get_node(^"Zombie_outerarm_upper/Zombie_outerarm_upper"),body.get_node(^"Zombie_outerarm_lower/Zombie_outerarm_lower"))
	far_arm.release(body.get_node(^"Anim_innerarm/Anim_innerarm1"),body.get_node(^"Anim_innerarm/Anim_innerarm2"))
	front.hide()
	back.hide()
	seat.hide()
	if is_instance_valid(hat):
		hat.hide()
	for branch: CanvasItem in hidden: # 仅复位自己的透明度。
		branch.modulate.a = 1.
