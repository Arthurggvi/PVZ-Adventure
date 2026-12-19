## 炽天使飞行谱。用同一条航迹驱动右翼收折、瞳心、翼影、风声与实际扫掠。
extends "res://scripts/adventure/clock_tower/eternity/seraph.gd"

## 一组动作只改变飞行目标，计时与技能释放归总谱管理。
enum Song { DAWN, REST, CHIME, FLIGHT, ZENITH, GLARE }
## 两个阶段的退位与授时轮共用空间基准。
const Armillary := preload("res://scripts/adventure/clock_tower/eternity/armillary.gd")
## 神座远在真实机台后方。主眼斜俯七行，右侧的七枚封印另作受击体。
const HINGE := Vector2(1119.,82.)
## 钟廊让出操作的秒点。此后仍有一拍供六翼承重、俯视与就位。
const HOME := 6.846
## 虹膜扩到最后一个画角的时刻。廊内与战场看的是从这里开始落向神座的同一个躯体。
const EGRESS := 6.714
## 躯干到达承重区的八分拍，翼根、井口与音场共用这一点。
const LOAD := 7.375
## 一次飞越在投影上的单侧行程，足以将最远羽尖带出画面。
const REACH := 1793.
## 第一次离台与最终回收耗时。
const DEPART := 1.26
## 两次高飞共用同一拍，机台于主翼压到最低处受力。
const TAKEOFF := .694
## 大块石料脱离拱顶后真身从画外转向。
const VAULT_RETURN := 4.55
## 返航时截住下落速度的时刻，单位秒。
const BRAKE := .986
## 一帧内的蓄力吸光、圣光常明、逆时内收强度。
var tension := Vector3.ZERO
## 六次飞掠中心，单位为甲板的投影像素。
var crosses := PackedVector2Array()
## 每次飞掠的纵轴，始终从上方入场。
var axes := PackedVector2Array()
## 六次归航共用的拍长，阶段变化不能截断当前行程。
var period := 1.25
## 当前刻的真实瞳心，供镜面与三束圣光共用。
var iris := Vector2.ZERO
## 第一阶段位于斜上方，失速后移动到坠落井的透视中心。
var home := HINGE
## 当前位置相对固定轴心的分离程度。
var away := .0
## 扫过甲板的下洗流，着色器从此处读取翼的方向、阴影。
var shadow := Vector4.ZERO
## 曝光时间内的屏幕位移。与过轴速度和实际时速对应，不能把整只眼睛抹成残像。
var shutter := Vector2.ZERO
## 离开战线的垂直距离令实体依次被近翼遮挡。
var proximity := .0
## 单次眨眼的自然间隔。
var blink := 6.37
## 睑板微动作不能抽取战斗随机数。按四秒到八秒的不等间隔闭合。
var moments := RandomNumberGenerator.new()
## 射击引发的滚动冲击，不让连发把瞳孔漂成白点。
var ricochet := .0
## 死亡瞬间的起始位置与姿态。
var terminal := {}
## 俯冲中途受致命伤时保留已行航程，直到远翼离开画面。
var pass_at := .0

## [param parent] 是平台的三维视口，和蜘蛛共享景深。
func _init(parent: Node3D) -> void:
	super(parent)
	moments.seed = 618033989
	depth = 76.5
	size = 2.27

## [param falling] 令回转从五分之一小节提速到整秒。每组三次覆盖不同通道。
func chart(falling: bool) -> void:
	plume.molt = -1
	crosses.clear()
	axes.clear()
	period = 1. if falling else 1.25
	var alternation := -1. if randf()<.5 else 1. # 第一掠的方向。
	for j: int in range(2): # 左中右逐组打乱，避免六掠全挤到一列。
		var columns := [438.,671.,910.] # 穿过甲板中线的三个区域。
		columns.shuffle()
		for x: float in columns: # 随机选取每个区内的实际过轴点。
			crosses.append(Vector2(x+randf_range(-69.,69.),randf_range(416.,505.)))
			axes.append(Vector2(randf_range(.771,1.334)*alternation,1.).normalized())
			alternation = -alternation

## 返回 [param i] 次俯冲在局部进度 [param u] 的透视投影。两端连接回旋，通过甲板时速度最大。
func path(i: int,u: float) -> Vector2:
	var v := 2.*clampf(u,.0,1.)-1. # 收放两端的尾迹滑出银幕。
	return crosses[i]+axes[i]*REACH*(1.218*v-.218*v*v*v)

## 总谱时刻 [param total] 下的姿态。[param movement] 已经过 [param t] 秒，[param delta] 为实际战斗步长。
## 视线稳定地追向 [param target]，[param abyss] 是失重后的秒数，[param reverse] 是回拨干扰包络。
func conduct(total: float,movement: Song,t: float,delta: float,target: Vector2,abyss: float,reverse: float) -> void:
	var fall := smoothstep(.0,1.93,abyss) # 半血时羽冠依次灼红。
	home = HINGE.lerp(Armillary.THRONE,smoothstep(.14,2.68,abyss))
	iris = home
	shadow = Vector4.ZERO
	shutter = Vector2.ZERO
	diving = false
	tension = Vector3.ZERO
	consecration = -1.
	beat_at = Vector2(9.,9.)
	load_ratio = Vector2.ZERO
	braking = .0
	proximity = .0
	solemn = .0
	mantle = .0
	processional = .0
	attention = .0
	away = .0
	shut = .0
	charge = .0
	thrust = .0
	# 相对于机台静止。翼下的近景阴影、井壁和机械在绕着它走。
	roll = .046-.179*fall
	bank = -.706+1.124*fall
	incline = .287+.032*fall
	spread = .826+.238*fall
	solemn = .317+.284*fall
	size = 2.273-.277*fall
	depth = 76.5
	winter = fall
	if total>blink+.264:
		blink += moments.randf_range(4.63,8.42)
	shut = smoothstep(.0,.069,total-blink)*(1.-smoothstep(.114,.251,total-blink))
	match movement:
		Song.DAWN:
			_arrive(t)
		Song.CHIME:
			_bells(t)
		Song.FLIGHT:
			_passes(t)
		Song.ZENITH:
			_ascend(t)
		Song.GLARE:
			_gaze(t,fall)
	# 不改变俯冲中的空间航迹，回拨只牵动环轮和开合角。
	if abyss>=.0 and movement!=Song.FLIGHT:
		attention = maxf(attention,smoothstep(.229,.456,abyss)*(1.-smoothstep(.816,1.169,abyss)))
		var plunge := smoothstep(.0,.521,abyss)*(1.-smoothstep(.752,2.63,abyss)) # 锁链断裂的一刻短暂闭目。
		# 索断后神座留在原地，翼根承接从下方涌过的气流。
		if abyss<1.06 and movement==Song.REST:
			beat_at = Vector2.ONE*(abyss-.247)
			load_ratio = Vector2.ONE*.796
		tension.x = maxf(tension.x,.911*smoothstep(.0,.174,abyss)*(1.-smoothstep(.207,.328,abyss)))
		bank += .151*plunge
		charge += .328*plunge
		shut = maxf(shut,.893*smoothstep(.017,.341,abyss)*(1.-smoothstep(.42,.647,abyss)))
	spin += delta*(.249*fall+.391*charge+1.09*thrust)
	tension.z = reverse
	shut = maxf(shut,reverse*.763)
	if movement==Song.GLARE:
		# 光束尚未退尽时，逆拨和断索只让眼睑轻压，避免圣光穿过闭合的眼皮。
		var emission := smoothstep(.943,1.029,t)*(1.-smoothstep(5.097,5.246,t)) # 包括光束消退的短尾。
		shut = minf(shut,1.-.851*emission)
	charge = minf(1.39,charge+reverse*.41)
	ricochet = maxf(.0,ricochet-5.43*delta)
	flash = maxf(.179*ricochet*ricochet,.469*reverse)
	eye = eye.lerp(((target-iris).rotated(roll)/Vector2(432.,281.)).limit_length(1.),1.-exp(-delta*8.17))
	stage(iris,total)

## [param t] 为两次敲响所用的动作秒数。每次下压后留一小段静止。
func _bells(t: float) -> void:
	var lift := smoothstep(.0,.916,t)*(1.-smoothstep(2.196,3.474,t)) # 两次敲击共用抬肩。
	var left := _drive(t-1.) # 左肩先击，承重传到后舷才回正。
	var right := _drive(t-2.) # 第二击幅度更深。
	var press := .831*left+right # 同一胸骨分担两声钟。
	var lean := right-left # 两边施力的水平差。
	beat_at = Vector2(t-1.,t-2.)
	load_ratio = Vector2(.937,1.063)
	charge = .67*lift-.158*press
	thrust = maxf(.0,.167*lift+.596*press)
	iris += Vector2(-61.,12.)*lift+Vector2(31.*lean,31.*press)
	roll -= .093*lean
	bank += .227*lift+.074*lean
	incline += .083*press
	attention = .497*lift
	spread += .156*lift-.071*press
	size += .06*press
	tension.x = clampf(-1.38*press,.0,1.)

## [param t] 控制合翼、张翼、持光与回收，[param fall] 控制坠落后更居中的构图。
func _gaze(t: float,fall: float) -> void:
	var poise := smoothstep(.0,.921,t)*(1.-smoothstep(5.096,5.963,t)) # 转脸瞄准甲板。
	var open := smoothstep(.817,1.117,t)*(1.-smoothstep(4.961,5.787,t)) # 六翼先锁住四秒。
	var strike := _drive(t-.991) # 顶住突然降下的三束光。
	var spent := _drive(t-5.043) # 断光后才卸掉副翼上的压力。
	var close := smoothstep(.396,.862,t)*(1.-smoothstep(.919,1.073,t)) # 合眼留出发光反差。
	beat_at = Vector2.ONE*(t-.991)
	load_ratio = Vector2.ONE*.934
	iris += Vector2(-193.,-4.)*poise*(1.-.87*fall)-Vector2(6.,22.)*strike+Vector2(.0,26.)*spent
	charge = .836*poise
	thrust = .733*open+.161*strike
	roll -= (.102-.135*fall)*poise
	bank -= bank*.874*poise
	incline += .081*poise-.093*strike+.069*spent
	attention = maxf(open,.797*poise)
	consecration = t
	# 持光时不允许闲置眨眼把光路锁在眼皮后面。
	shut = maxf(shut*(1.-poise),.888*close)
	spread += -.281*poise+.417*open-.053*spent
	size += .098*poise-.073*strike
	away = .728*poise
	tension.x = .983*close
	tension.y = open

## [param t] 是穿过钟廊的秒数。前六拍共轴仰望，钟盘盖过角膜后从天井高处降入侧视镜头。
func _arrive(t: float) -> void:
	shut = 1.-smoothstep(3.916,4.401,t)
	charge = .051*smoothstep(1.43,3.716,t)*(1.-smoothstep(4.257,5.741,t))
	mantle = 1.-smoothstep(3.697,5.486,t)
	# 穿廊相机起初就对准神座上方的躯体，下翼先掠入战斗机位。
	var age := maxf(.0,t-EGRESS) # 天井揭开后的观者秒。交还控制时仍处在降程中。
	var left := 1.-clampf(age/.948,.0,1.) # 垂直分量匀减速，落到支承点时速度为零。
	var travel := left*left # 剩余降程。
	var carry := smoothstep(.446,.874,age)*(1.-smoothstep(.937,1.279,age)) # 机台承住气浪，肩线缓慢回正。
	processional = 1.-clampf(age/1.124,.0,1.)
	attention = 1.-smoothstep(.459,1.187,age)
	away = 1.-smoothstep(.088,.968,age)
	var side := left*(2.-left) # 先竖直下沉，后随肩轴偏转。主眼沿界面上方的缺口掠入。
	iris += Vector2(247.*side*side,-666.*travel)+Vector2(-7.,13.)*carry
	depth += 15.2*travel
	solemn = lerpf(solemn,1.,away)
	incline *= 1.-away
	bank *= 1.-away
	roll = roll*(1.-away)+.086*sin(PI*away)-.025*carry
	spread += .087*carry
	thrust = .216*carry
	charge += .123*carry
	beat_at = Vector2(t-LOAD+.137,t-LOAD+.102)
	load_ratio = Vector2.ONE*.482*(1.-smoothstep(7.774,7.996,t))

## [param t] 前压、离轴、隐入塔冠的同一组翼根驱动，返回出画比例。
func _departure(t: float) -> float:
	beat_at = Vector2.ONE*(t-TAKEOFF)
	load_ratio = Vector2.ONE*1.045
	var coil := smoothstep(.0,.527,t)*(1.-smoothstep(.606,.879,t)) # 翅根折拢，冠冕低垂。
	tension.x = .863*coil*(1.-smoothstep(.636,.759,t))
	var takeoff := smoothstep(.557,.791,t)*(1.-smoothstep(1.035,1.259,t)) # 整片主羽排开空气。
	var up := clampf((t-.637)/(DEPART-.637),.0,1.) # 推力阶段是加速运动。
	iris += Vector2(16.,63.)*coil-Vector2(173.,1392.)*up*up
	bank -= .196*coil
	roll -= .216*up
	spread += -.535*coil+.162*takeoff
	thrust = takeoff
	charge = coil
	incline += .098*coil-.127*takeoff
	attention = .317*coil
	size += .067*coil-.062*up
	away = smoothstep(.573,.963,t)
	return up

## [param t] 从塔侧大弧回落，翅根先侧转，再扇动悬停，使用惯性延伸半拍。
func _dock(t: float) -> void:
	beat_at = Vector2.ONE*(t-BRAKE)
	load_ratio = Vector2.ONE*.951
	var u := 1.-clampf(t/(BRAKE+.095),.0,1.) # 最后一次制动仍有一小段跌落。
	var r := u*u*(2.276-1.276*u) # 视锥外先加速，刹停时竖向速度连续降至零。
	var brace := smoothstep(.613,1.047,t)*(1.-smoothstep(1.117,1.726,t)) # 主翼先张开兜风。
	var weight := _drive(t-BRAKE) # 胸骨下降到末端，长翼仍在追。
	iris += Vector2(782.,-1446.)*r+Vector2(-25.,21.)*brace+Vector2(-17.,32.)*weight
	bank += r*.536+.096*weight
	roll += .328*r-.113*brace
	incline += .094*weight
	size += .064*brace
	spread += .118*brace-.397*r
	thrust = brace
	away = r

## [param t] 分为起飞、俯冲、回收。俯冲的回旋段全部在视锥之外。
func _passes(t: float) -> void:
	if t<DEPART:
		_departure(t)
		return
	var leg := (t-DEPART)/period # 整数为次数，小数为一次的进度。
	if leg>=6.:
		_dock((leg-6.)*period)
		return
	pass_at = leg
	var i := floori(leg) # 当前俯冲。
	var u := fposmod(leg,1.) # 回转期在画面外完成。
	var approach := smoothstep(.183,.693,u) # 由塔壁离开，越过近桥后收住下降速度。
	var direction := axes[i] # 瞳心在最前，三副翼依次收向身后。
	var turn := signf(direction.x) # 左右来向交换迎风肩。
	var descent := float(i/2) # 每对眼位各走两遍。最后一对更低，收翼时间最长。
	diving = true
	braking = smoothstep(.374+.038*descent,.733+.027*descent,u)
	tension.x = (.47+.096*descent)*smoothstep(.138,.342,u)*(1.-smoothstep(.386,.514,u))
	iris = path(i,u)
	away = 1.
	depth = lerpf(43.27,34.731,approach)-descent*.731+4.75*braking*braking
	size = .839
	tuck = (.146+.427*descent)*(1.-.964*braking)
	solemn = .0
	spread = .64+.36*braking
	thrust = .137+.64*braking
	charge = .131+.281*sin(u*PI)
	incline = .636+.264*tuck-.188*braking
	bank = turn*(.131-.873*approach+.446*braking+.317*descent)
	# 侧倾使胸骨在镜头里偏航。把投影后的前轴校回航向，瞳孔领着翅膀，不能横着滑过。
	var pitch := incline+.048-.216*thrust+.077*charge # 和舞台变换同一个俯角。
	roll = atan2(direction.x,direction.y)-.629*atan2(sin(bank)*cos(pitch),sin(pitch))
	shut = .0
	var downwash := path(i,u+.164) # 斜投的影子先穿过甲板约五分之一拍，细亮的缘光指明方向。
	proximity = smoothstep(.061,.139,u)*(1.-smoothstep(.868,.956,u))
	shadow = Vector4(downwash.x,downwash.y,direction.angle(),smoothstep(.0,.156,u)*(1.-smoothstep(.593,.716,u)))
	var exposure := clampf(Engine.time_scale,.25,1.88)/128. # 快门只算真实走过的那一小段路。
	shutter = iris-path(i,u-exposure/period)

## [param t] 撞击塔冠，碎块先落，右翼最后回转。
func _ascend(t: float) -> void:
	if t<DEPART:
		_departure(t)
	elif t<VAULT_RETURN:
		away = 1.
		iris = Vector2(1117.,-1372.)
	else:
		_dock(t-VAULT_RETURN)

## 用 [param elapsed] 过完最后一掠的剩余路程，再从上方返回。全程仅有姿态，没有额外命中。
func _last_pass(elapsed: float) -> bool:
	var leg := float(terminal.flight) # 致命一击时的完整飞行进度。
	if leg<.0:
		return false
	var remaining := (floorf(leg)+1.-leg)*period # 到银幕外的必要时长。
	if elapsed<remaining:
		_passes(DEPART+leg*period+elapsed)
		return true
	diving = false
	proximity = .0
	shadow = Vector4.ZERO
	shutter = Vector2.ZERO
	return false

## [param total] 仍随音乐前进，[param elapsed] 从致命一击开始。[param axis] 是背后日轮在机台中的真实投影。
func dissolve(total: float,elapsed: float,axis: Vector2) -> void:
	consecration = -1.
	if terminal.is_empty():
		terminal = {"at":iris,"size":size,"slope":roll,"bank":bank,"span":spread,"depth":depth,"spin":spin,
			"pitch":incline,"fix":attention,"load":charge,"shut":shut,"thrust":thrust,"solemn":solemn,"flight":-1.,"wings":load_ratio}
		if diving:
			terminal.flight = pass_at
			terminal.at = home-Vector2(.0,1191.)
			terminal.size = 2.03
			terminal.depth = 79.
			terminal.slope = .0
			terminal.bank = .0
	load_ratio = (terminal.wings as Vector2)*(1.-smoothstep(.0,.346,elapsed))
	if _last_pass(elapsed):
		stage(iris,total)
		return
	var entry := (.999-fposmod(terminal.flight,1.))*period if terminal.flight>=.0 else .0 # 从镜头外回来所需的时长。
	var rest := smoothstep(entry,1.524,elapsed) # 最后一次将两肩抬至同一高度。
	var release := smoothstep(1.887,4.523,elapsed) # 主眼合上以后退回原来的光源。
	farewell = smoothstep(.0,2.073,elapsed)
	death = smoothstep(1.896,4.248,elapsed)
	attention = lerpf(terminal.fix,1.,smoothstep(.0,1.362,elapsed))
	var herald := axis.lerp(Armillary.THRONE,.299) # 先在光心上方停留一拍，平台投影保留在下面。
	iris = (terminal.at as Vector2).lerp(herald.lerp(axis,release),rest)
	size = lerpf(terminal.size,2.154,rest)
	# 低速离席，随后落入深井。对远于台面视锥的部分作等比投影，避免机芯和眼杯撞上远裁剪面。
	var transit := maxf(.0,elapsed-1.946) # 合眼后才离开平台。
	var range_m := lerpf(terminal.depth,78.8,rest)+42.78*transit*transit+68.41*pow(transit,5.) # 井内纵深。
	depth = minf(242.,range_m)
	size *= depth/range_m
	roll = lerpf(terminal.slope,.0,rest)
	bank = lerpf(terminal.bank,.0,rest)
	incline = lerpf(terminal.pitch,.073,rest)-.091*release
	spread = lerpf(terminal.span,1.21,rest)
	solemn = lerpf(terminal.solemn,1.,rest)
	thrust = lerpf(terminal.thrust,.0,rest)
	shut = maxf(terminal.shut*(1.-smoothstep(.0,.439,elapsed)),smoothstep(1.468,1.969,elapsed))
	charge = lerpf(terminal.load,.244,rest)*(1.-smoothstep(1.462,1.947,elapsed))
	flash = .165*exp(-7.91*elapsed)
	spin = float(terminal.spin)+.221*rest-maxf(.0,elapsed-1.972)*TAU/52.
	away = .0
	stage(iris,total)
	root.visible = elapsed<4.618
