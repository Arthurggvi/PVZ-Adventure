## 六翼与群眼。飞羽分三对共六副翼骨，独立转腕，沿上缘生长的眼球共用一组解剖网格。
extends "res://scripts/adventure/clock_tower/eternity/rig.gd"

## 精确透视与甲板取同一个光心。
const Deck := preload("res://scripts/adventure/clock_tower/deck.gd")
## 弧面羽毛。长羽的弯曲发生在腕骨远端。
const QUILL := preload("res://shaders/adventure/clock_tower/quill.gdshader")
## 主眼与副眼使用相同的角膜、虹膜和双睑。
const RETINA := preload("res://shaders/adventure/clock_tower/vigil.gdshader")
## 肩背的两层实景照明。
const Daylight := preload("res://scripts/adventure/clock_tower/eternity/daybreak.gd")
## 入场后才生成的主光、背光和照射方向。
var sun: Daylight
## 从机台传来的尖拱窗光，图鉴中保持关闭。
var oculus := Vector2.ZERO
## 脱落的羽片保留自己的惯性。
const Plumage := preload("res://scripts/adventure/clock_tower/eternity/moult.gd")
## 只有需要战斗演出时才实例化。
var plume: Plumage
## 按同侧肩、肘、腕排序的眼窝。远离翼尖的另一侧不参与解算。
var recesses := [PackedVector4Array(),PackedVector4Array()]
## 三对翼向上、横向、下垂的实际开角。
const OPEN := [1.052,.062,-1.031]
## 掌骨上的眼眶中心和半径，由大到小非等距排列。
const ROWS := [
	[Vector2(.483,.352),Vector2(1.217,.314),Vector2(1.872,.274),Vector2(2.45,.231),Vector2(2.95,.196)],
	[Vector2(.963,.468),Vector2(1.959,.406),Vector2(2.806,.349),Vector2(3.533,.287),Vector2(4.138,.236),Vector2(4.642,.18),Vector2(5.036,.134)],
	[Vector2(.588,.314),Vector2(1.243,.279),Vector2(1.838,.226),Vector2(2.307,.176)]
]
## 正中角膜的瞳心，也是三道光的源头。
var heart: MeshInstance3D
## 穿过屈光面中央的视轴，蓄光和出束时都取角膜表面的三维位置。
var caustic := Vector3.ZERO
## 翼眼传光的相对时刻，负值代表平常。
var consecration := -1.
## 正面较大的眼球材质。
var master := ShaderMaterial.new()
## 所有小眼的表面和独立运动数据。
var witnesses := ShaderMaterial.new()
## 同一批次中每个实体可拥有不同凝视方向和睑角。
var colony := MultiMesh.new()
## 群眼间隔和眼窝局部半径。
var sockets: Array[PackedVector4Array] = []
## 三对翼各自有一套挥动参数。
var wind: Array[ShaderMaterial] = []
## 胸腔覆羽在主眼四周形成羽领。
var ruff: MeshInstance3D
## 羽领的近场光照。
var throat := ShaderMaterial.new()
## 六个关节各自的局部空间。
var wings: Array[MeshInstance3D] = []
## 胸腔之后随群眼转动的十三时齿盘。
var organ: MeshInstance3D
## 十三根晷针在覆盖层之后分度。
var rays: Array[MeshInstance3D] = []
## 六翼前缘的眼眶总数。
var court := 0
## 眼眶和羽领之间的三层倒羽。
var cowl: MeshInstance3D
## 六副肩胛共用同一片起伏的肋壳，中央接入主眼窝。
var breast: MeshInstance3D
## 入场时有一拍所有眼睛都看向屏幕正前。
var attention := .0
## 钟廊内合拢的三层翼扇。在第四拍之前保持收束，上眼睑抬起后再依次放松。
var mantle := .0
## 共轴礼姿所占的比例。出天井后从一渐减到零，翼根按承重顺序接回斜俯姿态。
var processional := .0
## 下掠时六翼分作三条后掠线。穿过平台后才顺次打开，过载后用腕部卸力。
var diving := false
## 三对翼的俯仰、后掠和翼面扭角。擦过塔壁时肩骨先折，上腕最后放开。
const CROSSWIND := [Vector3(1.289,.19,-.397),Vector3(-.137,.131,.079),Vector3(-1.02,.502,-.117)]
## 贴近台面时掌骨压下，远离玩家的一侧先收起。
const SWEEP := [Vector3(1.38,.342,-.115),Vector3(.052,.643,.443),Vector3(-.611,1.016,-.317)]
## 俯冲时视角愈低，后掠角愈大。
var tuck := .0
## 角膜的正极。光学投影与掠过机台时的命中都以这一点为准。
const POLE := Vector3.BACK*1.038
## 来流从腕下转向肩后时的承托力。
var braking := .0
## 飞行中的掌弓转角，按同侧肩、肘、腕排列。眼杯与飞羽读同一段圆弧。
var arcs := PackedFloat32Array([.0,.0,.0,.0,.0,.0])
## 降临的两秒内，三对翼暂时抱守同一个垂直面，所有副眼先于主眼张开。
var solemn := .0
## 观察者在躯体坐标下的位置，便于群眼在近距离瞄准同一处。
var lens := Vector3(.0,.0,30.)
## 独立仰拍时镜头在机台中的位置。清空后瞳孔仍从战斗镜头会聚。
var observer := Vector3.INF
## 进入与坠落时用来改变视距的真实焦平面距离。
var depth := 42.
## 相对瞳孔的凝视方向，延迟追踪，不影响技能准星。
var eye := Vector2.ZERO
## 实际翻滚弧度，正值从屏幕右侧歪向左。
var roll := .0
## 主轴相对视平面的俯角弧度，肩带和眼球随胸骨俯向甲板。
var incline := .0
## 瞳仁积蓄的光能。
var charge := .0
## 俯冲时的侧身幅度。
var bank := .0
## 从收拢到完全张开，可略微越过自然翼展。
var spread := 1.
## 失速额外下压。
var thrust := .0
## 左右肩各自距最大负载的秒数。负数先蓄力；极大值为静止。
var beat_at := Vector2(9.,9.)
## 同一侧三副羽的受力比例。短舷挥动时对侧仍然承重。
var load_ratio := Vector2.ZERO
## 睁眼时零，双睑全部闭合为一。
var shut := .0
## 进入另一时相的进度。
var winter := .0
## 器件解体进度。
var death := .0
## 最后一瞥先对准观众，随后从翼梢向内逐个合睑。
var farewell := .0
## 时空乱流中目镜的整体尺寸。
var size := 1.
## 受击短促亮边。
var flash := .0
## 入场时转轮超越了自己的齿数。
var spin := .0
## 外钟传来的逆行秒数。只经十三齿冠轮传动，不改六翼和瞳孔的真实姿态。
var borrowed := .0


## 在 [param parent] 下构建本体，预览和实战共享同一份模型。
func _init(parent: Node3D) -> void:
	super(parent)
	recesses[0].resize(16)
	recesses[1].resize(16)
	root.name = "XIII"
	var mask := Image.create_from_data(1536,224,true,Image.FORMAT_R8,BANK.get_meta(&"letters")) # 在模具里已经生成刻槽与各级缩小图。
	var seal := ImageTexture.create_from_image(mask) # 眶缘、胸甲和飞羽各自按曲面展开。
	master.shader = RETINA
	master.set_shader_parameter("letters",seal)
	witnesses.shader = RETINA
	witnesses.set_shader_parameter("letters",seal)
	witnesses.set_shader_parameter("colony",true)
	heart = put(root,"living_eye")
	heart.material_override = master
	ruff = put(root,"ruff")
	throat.shader = QUILL
	throat.set_shader_parameter("letters",seal)
	throat.set_shader_parameter("ruff",true)
	ruff.material_override = throat
	cowl = put(root,"cowl")
	cowl.material_override = throat
	breast = put(root,"pectoral")
	breast.material_override = master
	for i: int in range(6): # 两侧按相反方向沿翼展排列。
		var j := i%3 # 三对翼各有独立的长羽轮廓。
		var part := put(root,["canticle","mantle","mourning"][j]) # 肩骨随身体位移和变速。
		var material := ShaderMaterial.new() # 仅保留腕部相位差。
		material.shader = QUILL
		material.set_shader_parameter("letters",seal)
		material.set_shader_parameter("plumage",float(i)+1.)
		part.material_override = material
		part.extra_cull_margin = 4.
		wings.append(part)
		wind.append(material)
		var row := PackedVector4Array() # 眼睛沿着与几何肩骨相同的曲线安放。
		for point: Vector2 in ROWS[j]: # 只在组装时测量竖向起伏。
			var t := point.x/4.85 # 归一化的弧线参数。
			var y := .112+float([.782,1.026,.569][j])*sin(t*PI*.873)-float([.226,.473,.372][j])*t*t # 高于最外侧覆羽。
			var z := .187-.37*t*t+.088*sin(4.5*t) # 骨架向远端轻微后仰。
			var arch := .116*point.x*sin(.684*point.x-1.285) # 拱面在眶上的弯曲。
			row.append(Vector4(point.x,y+.071,z+.428+point.y*.619+arch,point.y))
			court += 1
		sockets.append(row)
		var shadows := row.duplicate() # 羽面着色使用眼眶半径，眼睛之下保留一圈接触阴影。
		shadows.resize(7)
		material.set_shader_parameter("sockets",shadows)
	organ = put(root,"thirteen")
	for i: int in range(13): # 拨针与失速后睁开的眼睛错半个刻度。
		rays.append(put(root,"gnomon"))
	var assembly := MultiMeshInstance3D.new() # 群眼共享一次提交，保留球面深度。
	assembly.multimesh = colony
	assembly.material_override = witnesses
	assembly.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	colony.mesh = BANK.get_item_mesh(BANK.find_item_by_name("witness"))
	colony.transform_format = MultiMesh.TRANSFORM_3D
	colony.use_custom_data = true
	colony.instance_count = court
	colony.custom_aabb = AABB(Vector3(-10.,-10.,-10.),Vector3.ONE*20.)
	root.add_child(assembly)
	sun = Daylight.new(parent)
	for part: GeometryInstance3D in root.find_children("*","GeometryInstance3D",true,false): # 两面都能成为投影面，反向翼不会漏光。
		part.layers = Daylight.MASK
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
	plume = Plumage.new(BANK.get_item_mesh(BANK.find_item_by_name("remex")),throat,Daylight.MASK)
	root.add_child(plume)
	root.tree_exiting.connect(sun.clear,CONNECT_ONE_SHOT)

## 用 [param pixel] 给定光心投影位置，[param seconds] 为从入场起算的战斗时间。图鉴可直接调用 [method pose]。
func stage(pixel: Vector2,seconds: float) -> void:
	var camera := Deck.camera() # 以与真实舞台相同的焦距反投影光心。
	var ray := Vector3(pixel.x-Deck.VIEW.x*.5,Deck.VIEW.y*.5-pixel.y,-Deck.FOCAL) # 观察平面内方向。
	root.transform = Transform3D(camera.basis*Basis(Vector3.BACK,roll)*Basis(Vector3.UP,bank)*Basis(Vector3.RIGHT,incline+(.048-.216*thrust+.077*charge)*(1.-solemn)),camera*(ray*depth/Deck.FOCAL))
	root.scale = Vector3.ONE*maxf(.001,size)
	if diving:
		root.translate_object_local(-(_socket()*POLE))
	lens = root.transform.affine_inverse()*(observer if observer.is_finite() else camera.origin)
	pose(seconds)

## 正中眼窝向外探出时，让光源仍留在角膜表面。
func _socket() -> Transform3D:
	var stern := 1.726+.047*charge-.428*death # 眼球受力后先向前探。
	var frame := Basis(Vector3.UP,-bank*.34)*Basis(Vector3.RIGHT,.027*charge) # 眼眶抵消身躯的大部分侧滚。
	return Transform3D(frame*Basis.from_scale(Vector3(1.776,1.359,1.329)),Vector3(.0,.052,stern))

## [param seconds] 驱动眼睑开度、下拍的惯性和仪圈差速。气动弯曲由材质在每一枚羽片上计算。
func pose(seconds: float) -> void:
	sun.expose(root.global_position,seconds,winter,charge,death)
	if diving:
		sun.eclipse.light_energy *= .68+.173*braking
		sun.window.light_energy *= .89
	var wave := seconds*.674 # 只供余风、尾羽与分度盘取样，绝不作为六翼的周期驱动。
	heart.transform = _socket()
	var frame := heart.basis.orthonormalized() # 羽冠与主眼使用同一个眼窝朝向。
	cowl.transform = Transform3D(frame.scaled(Vector3(1.,1.014,.96)),heart.position-Vector3.BACK*.184)
	breast.transform = Transform3D(Basis(Vector3.UP,-bank*.143)*Basis(Vector3.RIGHT,.018*thrust),Vector3(.0,.0,.497))
	ruff.transform = Transform3D(Basis(Vector3.UP,-bank*.227).scaled(Vector3(.996,.844,1.06)),Vector3(.0,.0,-.283))
	throat.set_shader_parameter("wind",Vector4(wave,.0,.0,.0))
	var drift := _saccade(seconds) # 眼球快速凝视之后会维持同一观察点。
	var focus := Vector2(eye.x*.164-.081,-eye.y*.112-.053)+drift*.242+_sight(heart.transform)*.091 # 屏幕向下的 y 映射到解剖向上的 y。
	focus = focus.lerp(_sight(heart.transform),attention)
	# 平视时睑缘刚好压在虹膜上，视线向下时上眼皮也跟着落下。完全张开的瞬间留给直视和锁定。
	# 与 vigil 中的角膜隆起量一致，保留薄薄的表面间隙。
	caustic = heart.global_transform*(Vector3(focus.x,focus.y,1.).normalized()*1.066)
	var repose := .126+.14*smoothstep(-.112,.151,-focus.y)+.028*sin(wave-1.143) # 松弛睑板在角膜上的行程比例。
	var unveil := smoothstep(4.693,5.883,seconds) if processional>.0 else 1. # 强光后的第二次散瞳逐渐平息。
	var margin := lerpf(repose,.089*unveil,attention) # 注视镜头时，两眼角仍贴住巩膜。
	var opening := lerpf(margin,1.,clampf(shut,.0,1.)) # 实际睑缘，眨眼时双睑会合。
	var point := heart.position+frame*(Vector3(focus.x,focus.y,1.)*28.) # 主眼投出的焦点，供不同翼面反解自身眼窝内的注视方向。
	master.set_shader_parameter("fixation",Vector4(focus.x,focus.y,opening,.217))
	for material: ShaderMaterial in [master,witnesses]: # 两层眼组织共同响应环境。
		material.set_shader_parameter("clerestory",sun.window.global_basis.z)
		material.set_shader_parameter("breath",seconds)
		material.set_shader_parameter("oculus",oculus)
		material.set_shader_parameter("eclipse",winter)
		material.set_shader_parameter("tension",charge)
		material.set_shader_parameter("consecration",consecration)
		material.set_shader_parameter("overflight",braking if diving else -1.)
		material.set_shader_parameter("injury",flash)
		material.set_shader_parameter("decay",death)
	_molt(throat)
	var index := 0 # 多重网格的连续下标。
	for i: int in range(6): # 前缘外翻，翼梢稍后才受风。
		var gust := _shoulder(i,wave) # 关节旋转外传的幅度。
		var bone := wings[i].transform # 附属眼始终留在骨架上。
		for p: Vector4 in sockets[i]: # 逐眼施加轻微不同的转向和眨动时间。
			var t := maxf(.0,p.x-3.14) # 同顶点着色器卷曲末节。
			var theta := gust.y*smoothstep(.0,2.862,t) # 腕骨的转角。
			var place := Vector3(p.x+t*(cos(theta)-1.),p.y+gust.z*t*t,p.z+t*sin(theta)) # 翼上眼眶。
			var angle := (1. if i<3 else -1.)*(float(OPEN[i%3])*.482+.159-.071*p.x+.069*sin(index*1.86)) # 眼眶随肩部逐渐转动。
			var out := bone.basis.orthonormalized().z.rotated(bone.basis.y.normalized(),-theta*signf(bone.basis.determinant())) # 眼球沿骨面转向。
			if arcs[i]>.001 and place.x>3.14:
				# 腕节以弧长参数化，远端沿切线伸出。与 quill.gdshader 用同一轴线。
				var d := place.x-3.14 # 腕后长度。
				var span := minf(2.68,d) # 只在掌骨转向，超过掌骨的部分保持直线。
				var rad := 2.68/arcs[i] # 掌弓曲率半径。
				var bend := span/rad # 弧上位置。
				var lateral := Vector2(d-span,place.y-.213-rad).rotated(bend) # 相对于圆心的连杆。
				place.x = 3.14+lateral.x
				place.y = .213+rad+lateral.y
				out = out.rotated(bone.basis.z.normalized(),bend*signf(bone.basis.determinant()))
			var up := out.lerp(Vector3.BACK,.361).normalized() # 保留远翼眼角的侧向缩短。
			var swivel := face(up)*Basis(Vector3.BACK,angle) # 周边的眼睛不能永远平行于屏幕。
			var scale := p.w*(1.+.058*winter)*stretch_ratio(i) # 跌落时眼框进一步张大。
			var body := Transform3D(swivel*Basis.from_scale(Vector3(1.111,.957+.049*sin(index*3.839),.976)*scale),bone*place) # 维持球体，不受负缩放翻转。
			_watch(index,body,point,seconds,p.x*.034)
			recesses[i/3][index%(court/2)] = Vector4(body.origin.x,body.origin.y,body.origin.z,scale)
			index += 1
	_latitude(seconds)
	for i: int in range(6): # 睁眼、翻腕时把接触面一起变换到胸腔坐标。
		wind[i].set_shader_parameter("housing",wings[i].transform)
		wind[i].set_shader_parameter("shelter",recesses[i/3])
		wind[i].set_shader_parameter("sternum",heart.position)
	plume.drift(seconds,wings,thrust+.286*solemn,winter,death)
	surface.set_shader_parameter("seconds",seconds)
	surface.set_shader_parameter("pressure",charge)
	surface.set_shader_parameter("plunge",winter)
	surface.set_shader_parameter("night",.817)
	surface.set_shader_parameter("strike",flash*.717)
	surface.set_shader_parameter("dying",death)

## 第 [param i] 对翼上的眶径按掌骨缩放。
func stretch_ratio(i: int) -> float:
	return wings[i].basis.x.length()*.786

## 眼球在 [param seconds] 仅短促地跳视；其余时间始终凝视同一方向。
func _saccade(seconds: float) -> Vector2:
	var duration := fposmod(seconds+1.037,4.) # 非连续的视线停驻和迅速扫视。
	var glance := smoothstep(.0,.084,duration)*(1.-smoothstep(.741,.799,duration)) # 每四拍一次。
	var turn := floorf((seconds+1.037)*.25) # 每次换一个观察点。
	return Vector2.from_angle(turn*2.417)*(.128*glance*(1.-minf(1.,charge)))

## [param age] 是距发力点的秒数。先回收再长行程推开，过阻尼段只有一次很小的反向回程。
static func _drive(age: float) -> float:
	if age<=-.588 or age>=.687:
		return .0
	var pull := smoothstep(-.588,-.184,age)*(1.-smoothstep(-.154,.013,age)) # 抬肩，折翼。
	var push := smoothstep(-.133,.106,age)*(1.-smoothstep(.156,.538,age)) # 迎风面发力并停住。
	var stop := smoothstep(.314,.497,age)*(1.-smoothstep(.499,.687,age)) # 梢端回弹牵住肩。
	return push-.646*pull-.133*stop

## 第 [param i] 副关节在 [param wave] 弧度时的前挥、俯仰和屈伸，返回供眼窝跟随的腕部参数。
func _shoulder(i: int,wave: float) -> Vector4:
	var side := -1. if i>=3 else 1. # 右侧镜像到左侧。
	var j := i%3 # 肩、主翼、尾翼的起拍不同。
	var phase := wave-.174*j # 仅用于羽梢风场。三对翼骨只接受姿态、蓄力和失重指令。
	var press := thrust*float([.693,1.,.797][j]) # 力由横展的一对主翼传递。
	var pitch := lerpf([.597,.072,-.511][j],OPEN[j],spread) # 折转肩轴。
	pitch += .117*press-.066*charge+float([-.046,.084,.083][j])*winter
	# 下翼包在胸腔前，肩翼向镜头侧兜弯；上翼逆风拉向远端。两翼不共面。
	var cover := smoothstep(.0,.957,spread) # 长羽从最初包住瞳孔的闭合姿态折回。
	var near := -bank*side # 和躯干侧滚反向偏移的双臂。
	var origin := float([.443,.211,-.239][j])+near*float([-.396,1.003,.863][j]) # 受风面相对肩胛的前后差。
	var angle := lerpf(-1.527,origin,cover) # 收拢时主羽朝前。
	angle += -.243*press-.109*charge+.046*side*(1.-solemn)
	# 肩关节有生理极限，剩余折角交给腕骨。六根前缘始终从自己的肋骨向外生长。
	var forward := maxf(.0,-angle-.491) # 避免第一枚副眼随根部向内卷过主眼。
	if angle<-.267:
		angle = -.267-.361*tanh((-angle-.267)/.361)
	if angle>.834:
		angle = .834+.246*tanh((angle-.834)/.246)
	pitch += float([.124,.112,-.169][j])*(1.-.39*press)+float([-.037,.146,.057][j])*side+.093*bank
	var twist := .142*press-.078*charge+float([-.237,.114,-.093][j]) # 攻角在刹停时改变。
	pitch = lerpf(pitch,float([1.062,.088,-1.189][j])+.026*side,solemn)
	angle = lerpf(angle,float([.316,-.096,-.185][j])+.018*side,solemn)
	twist = lerpf(twist,float([-.273,.117,-.164][j])-.043*side,solemn)
	var joint := 0 if side<.0 else 1 # 从领主左、右肩分别下令。
	var t := beat_at[joint]-float([.053,.0,.091][j]) # 主翼、羽冠、腹翼分担同一次负载。
	var power := load_ratio[joint]*float([.697,1.,.767][j]) # 不在三组翼根重复叠加同一幅度。
	var cuff := _drive(t)*power # 承重动作令连在上面的每枚眼窝同时移动。
	var inertia := (_drive(t-.106)-_drive(t))*power # 羽轴要迟六帧左右才跟上腕骨。
	pitch += float([.131,-.208,-.165][j])*cuff
	angle -= .219*cuff
	twist -= .164*cuff
	var backlight := winter*solemn # 失速以后将迎光的肩冠抬起，远端的翼臂向深处掠去。
	pitch += float([.06,.27,-.167][j])*backlight*side
	angle += float([.273,.283,.161][j])*backlight
	twist += float([-.171,.266,.214][j])*backlight
	var opening := minf(1.,mantle*(1.+.133*float(j))) # 腕骨落在同一行程内，外翼的重量稍晚到达肩部。
	var vestment := .0 # 每对翅膀保留礼姿的权重。主翼先顺着天井卷开，腹翼最后回到胸前。
	if processional>.0:
		var lag := float([.068,.0,.139][j])+.041*(1.+side) # 迎光面先转向，背光面晚一步放下。
		vestment = 1.-smoothstep(lag,.766+lag,1.-processional)
		var crest := float([1.188,-.088,-.923][j])+float([.023,.014,.026][j])*side # 三道前缘在纵深上分开。
		var rake := float([-.141,-.236,-.276][j])+float([.088,-.052,.038][j])*side # 前掠到胸骨之前的弧度。
		var fold := float([-.264,.389,-.401][j])+float([-.034,.034,.048][j])*side # 随前缘拓开的内旋。
		pitch = lerpf(pitch,crest+float([.119,-.059,-.226][j])*opening,vestment)
		angle = lerpf(angle,rake+float([.094,-.131,-.039][j])*opening,vestment)
		twist = lerpf(twist,fold+float([-.141,.179,.19][j])*opening,vestment)
	if farewell>.0:
		# 受力回到同一胸骨，先展开披肩，最后一同遮护已合上的眼。保持完整的肩胛，不甩脱肢体。
		var fold := smoothstep(.0,.791,death) # 远端在惯性下略晚于近端。
		var action := smoothstep(.0,.477,farewell) # 末次上举时不改变羽根的衔接点。
		pitch = lerpf(pitch,float([1.047,.028,-1.189][j])+float([.192,-.257,-.389][j])*fold,action)
		angle = lerpf(angle,float([.196,-.252,-.318][j])-float([.571,.871,.927][j])*fold,action)
		twist = lerpf(twist,float([-.316,.286,.327][j])+float([-.07,.212,.487][j])*fold,action)
	arcs[i] = .0
	if diving:
		var load_side := clampf(braking*(1.+.351*side*bank),.0,1.) # 迎风侧在转弯时提前撑开。
		var glide: Vector3 = CROSSWIND[j].lerp(SWEEP[j],tuck) # 来流在收翼时向中央靠拢。
		pitch = glide.x+float([-.167,.167,-.112][j])*load_side
		angle = glide.y+float([-.124,-.332,-.247][j])*load_side+.367*side*bank
		twist = glide.z-.246*load_side-.29*side*bank
		arcs[i] = float([.176,1.208,.694][j])*(1.-.867*load_side)*(.997+.123*tuck)
	wind[i].set_shader_parameter("wrist",arcs[i])
	var frame := Basis.from_scale(Vector3(side,1.,1.))*Basis(Vector3.BACK,pitch)*Basis(Vector3.UP,angle)*Basis(Vector3.RIGHT,twist) # 先外展再侧翻。
	var at := Vector3(side*float([1.401,1.946,1.427][j]),[1.588,.087,-1.419][j],[-.482,.224,.347][j]) # 展翼时主翼应遮住背后的羽领。
	var stretch := float([1.187,1.167,1.083][j])*(1.+.044*winter) # 让最高一对越过塔冠。
	if vestment>.0:
		stretch = lerpf(stretch,float([1.273,1.321,1.181][j]),vestment)
	# 翼根贴着胸骨沿切面滑动。最近两枚眼窝对主眼的椭球外壳求分离距离。
	var socket_frame := heart.basis.orthonormalized() # 从主眼坐标回到同侧胸骨。
	for j_eye: int in range(2): # 外侧第三枚眼窝已在肋骨外。
		var p: Vector4 = sockets[i][j_eye] # 接缝的空间坐标与半径。
		var link := frame*Vector3(p.x,p.y,p.z)*stretch # 从肩胛到上睑中点。
		var place := socket_frame.transposed()*(at+link-heart.position) # 在主眼朝向内评估间隙。
		var hull := Vector3(2.453,1.713,1.424)+Vector3(1.527,1.317,1.17)*p.w*stretch*.806 # 共中心的两层壳。
		var chart := place/hull # 归一化为单位球，可精确求出沿径向退出的位移。
		var width := maxf(.001,chart.length()) # 防止近轴处的数值溢出。
		if width<1.083:
			var space := .5*(1.-width+sqrt((1.-width)*(1.-width)+.0013)) # 末端平滑缓冲。
			at += socket_frame*(place*(space/width))
	wings[i].transform = Transform3D(frame.scaled(Vector3.ONE*stretch),at)
	var gust := Vector4(phase,float([.327,.179,.146][j])+.294*press+.243*(1.-spread)+.374*forward,float([.013,-.017,.007][j])-.023*charge,.031*sin(phase-.918)+.274*press) # 羽梢滞后。
	gust.y += .298*inertia
	gust.z -= .026*inertia
	gust.w += .183*inertia
	if diving:
		gust.y = -.137-.319*braking
		gust.z += .026*(1.-braking)
		gust.w = -.061+.327*braking
	wind[i].set_shader_parameter("wind",gust)
	_molt(wind[i])
	return gust

## 将 [param coat] 染成当前光照与损伤颜色。
func _molt(coat: ShaderMaterial) -> void:
	coat.set_shader_parameter("solemn",solemn)
	coat.set_shader_parameter("oculus",oculus)
	coat.set_shader_parameter("eclipse",winter)
	coat.set_shader_parameter("tension",charge)
	coat.set_shader_parameter("injury",flash)
	coat.set_shader_parameter("decay",death)

## 第 [param i] 只小眼随 [param body] 移动，眼球朝向 [param target]；[param seconds] 与 [param lag] 让眨动沿翼骨传递。
func _watch(i: int,body: Transform3D,target: Vector3,seconds: float,lag: float) -> void:
	var seed := fposmod(.61803399*i+.227,1.) # 相邻瞳孔的相位交错。
	var lock := smoothstep(.062,.68,charge) # 共同锁住视线时独立扫视停止。
	var glance := seconds*.637+seed # 副眼错开注视，换向时用大约九十毫秒转动。
	var offset := floorf(glance)+smoothstep(.938,1.,fposmod(glance,1.)) # 保持一整次凝视，不跨帧跳位。
	var shift := Vector2.from_angle(TAU*seed+offset*1.138) # 警觉时每个局部眼窝有自己的视轴摆角。
	var line := body.affine_inverse()*target.lerp(lens,attention) # 按肩胛和眼窝各自的转角求到焦点的方向。
	var axis := Vector2(line.x,line.y)/maxf(.05,line.z) # 压扁侧翼的离轴观察，免得瞳孔滚进眼角。
	var v := axis.limit_length(.254+.124*attention)+(.061-.054*lock)*shift*(1.-attention) # 收束前的余量。
	var age := fposmod(seconds+seed*4.373-lag,4.373) # 群眼依次闭合，只有主眼释放时共同睁开。
	var close := smoothstep(.0,.071,age)*(1.-smoothstep(.116,.277,age)) # 单次眨眼时长。
	var wake := smoothstep(2.117,2.563,seconds-3.18*lag-.066*seed)*solemn # 翼尖经过肩根开始睁眼，最后轮到主眼。
	close = maxf(shut*shut*(1.-wake),close*(1.-lock)*(1.-attention))
	var side := 0 if i>=court/2 else 1 # 半数眼窝归左肩，半数归右肩。
	var veil := beat_at[side]-lag*.731 # 外缘比舷根晚睁眼。
	var brace := smoothstep(-.206,-.046,veil)*(1.-smoothstep(-.021,.144,veil)) # 击发前瞬膜闭拢。
	close = maxf(close,.941*load_ratio[side]*brace)
	if farewell>.0:
		close = maxf(close,smoothstep(.516,.659,farewell+.962*lag+.044*seed))
	var relaxed := (.066+.135*seed+.061*smoothstep(-.138,.219,-v.y))*(1.-.626*attention) # 比主眼早到达松弛态。
	close = lerpf(relaxed,1.,close)
	colony.set_instance_transform(i,body)
	colony.set_instance_custom_data(i,Color(v.x,v.y,close,seed))

## [param socket] 内的视线朝相机中心收敛，斜向俯冲时保持眼肌的最大偏角。
func _sight(socket: Transform3D) -> Vector2:
	var to_observer := socket.affine_inverse()*lens # 近距离时每只眼的会聚角不同。
	return (Vector2(to_observer.x,to_observer.y)/maxf(.05,to_observer.z)).limit_length(.491)

## [param seconds] 决定六翼后方两层时标的相对转角。外侧十三眼大轮单独固定在井心。
func _latitude(seconds: float) -> void:
	var spiral := seconds*TAU/52.+spin-borrowed*TAU/13. # 引起分度的主传动轮。
	organ.transform = Transform3D((Basis(Vector3.RIGHT,.263+.059*charge)*Basis(Vector3.BACK,spiral)).scaled(Vector3.ONE*1.165),Vector3(.0,.0,-2.111))
	for i: int in range(13): # 失重后另一个表盘从胸前生出。
		var a := PI*.5+TAU*i/13.-spiral*.238 # 刻度角。
		var bearing := Basis(Vector3.BACK,a) # 指向外缘。
		var at := bearing.x*(2.48+.384*charge+.82*death)+Vector3(.0,.0,-1.985) # 只有针尖露在翼外。
		rays[i].transform = Transform3D(bearing.scaled(Vector3.ONE*(.786+.23*cos(PI*i*.5)+.271*winter)),at)
