## 根据三首实录的小节和分频幅度指挥剧场。全部位置由唱针求值，跳过或循环不补放上一段。
extends RefCounted

## 曲谱位置与音响系统使用同一个时钟。
const Conductor := preload("res://scripts/adventure/carnival/conductor.gd")
## 四鼓、交叉切分、长管独奏、留白、三连、渐强、尾奏分别有不同的步法。
enum Figure { STRUT, CROSS, REED, REST, ROLL, CLIMB, BOW }
## 三组大灯的指法。内侧向外扫，左右一起甩，合束对准人，交叉穿过对方。
enum Pan { FAN, UNISON, PIN, SCISSORS }
## 第一小节的首拍、舞步、灯架动作和色片。尾奏沿用同一行直到回到铜管。
## 休止期间只走台口追光，不向左右屏打泛光。长段子里每四到八小节换一次身体重心。
const SCORE := [
	[-72,Figure.REST,Pan.PIN,&"ember"],
	[-64,Figure.STRUT,Pan.FAN,&"carmine"],
	[-48,Figure.CROSS,Pan.UNISON,&"ember"],
	[-40,Figure.REST,Pan.PIN,&"moon"],
	[-32,Figure.REED,Pan.SCISSORS,&"carmine"],
	[-16,Figure.CLIMB,Pan.FAN,&"ruby"],
	[-8,Figure.ROLL,Pan.PIN,&"ember"],
	[0,Figure.STRUT,Pan.SCISSORS,&"carmine"],
	[16,Figure.CROSS,Pan.UNISON,&"jade"],
	[24,Figure.CLIMB,Pan.FAN,&"moon"],
	[32,Figure.CROSS,Pan.SCISSORS,&"ruby"],
	[48,Figure.STRUT,Pan.FAN,&"carmine"],
	[56,Figure.REST,Pan.PIN,&"ember"],
	[64,Figure.STRUT,Pan.UNISON,&"jade"],
	[80,Figure.CROSS,Pan.FAN,&"moon"],
	[88,Figure.CLIMB,Pan.SCISSORS,&"ember"],
	[96,Figure.REED,Pan.UNISON,&"carmine"],
	[112,Figure.REED,Pan.FAN,&"ruby"],
	[124,Figure.REST,Pan.PIN,&"moon"],
	[136,Figure.CROSS,Pan.UNISON,&"jade"],
	[144,Figure.ROLL,Pan.FAN,&"ruby"],
	[152,Figure.STRUT,Pan.SCISSORS,&"carmine"],
	[168,Figure.CROSS,Pan.UNISON,&"jade"],
	[180,Figure.BOW,Pan.PIN,&"ember"],
	[184,Figure.REST,Pan.PIN,&"moon"],
	[196,Figure.CLIMB,Pan.FAN,&"ruby"],
	[200,Figure.CROSS,Pan.SCISSORS,&"carmine"],
	[216,Figure.REED,Pan.UNISON,&"ruby"],
	[232,Figure.ROLL,Pan.PIN,&"ember"],
	[248,Figure.STRUT,Pan.FAN,&"jade"],
	[264,Figure.BOW,Pan.SCISSORS,&"carmine"],
	[276,Figure.ROLL,Pan.PIN,&"ruby"]
]
## 压轴从第一颗钢琴音走八十拍。尾段速度变快，半速铜管和切分留白单独走灯位。
const FINALE := [
	[-80,Figure.REST,Pan.PIN,&"moon"],
	[-76,Figure.CROSS,Pan.UNISON,&"ember"],
	[-68,Figure.BOW,Pan.SCISSORS,&"carmine"],
	[-64,Figure.STRUT,Pan.FAN,&"jade"],
	[-56,Figure.ROLL,Pan.PIN,&"ruby"],
	[-52,Figure.REED,Pan.UNISON,&"ember"],
	[-48,Figure.REED,Pan.SCISSORS,&"ruby"],
	[-36,Figure.BOW,Pan.PIN,&"carmine"],
	[-32,Figure.CROSS,Pan.UNISON,&"jade"],
	[-16,Figure.REST,Pan.PIN,&"moon"],
	[-8,Figure.CLIMB,Pan.FAN,&"ember"],
	[0,Figure.STRUT,Pan.SCISSORS,&"ruby"],
	[16,Figure.CROSS,Pan.FAN,&"jade"],
	[24,Figure.CLIMB,Pan.UNISON,&"moon"],
	[32,Figure.REED,Pan.SCISSORS,&"carmine"],
	[48,Figure.CROSS,Pan.UNISON,&"ember"],
	[56,Figure.REST,Pan.PIN,&"moon"],
	[64,Figure.STRUT,Pan.FAN,&"ruby"],
	[72,Figure.CROSS,Pan.SCISSORS,&"jade"],
	[80,Figure.STRUT,Pan.FAN,&"carmine"],
	[88,Figure.ROLL,Pan.PIN,&"ember"],
	[96,Figure.REED,Pan.UNISON,&"moon"],
	[112,Figure.CROSS,Pan.SCISSORS,&"jade"],
	[128,Figure.STRUT,Pan.FAN,&"ember"],
	[144,Figure.REST,Pan.PIN,&"moon"],
	[152,Figure.CLIMB,Pan.UNISON,&"ruby"],
	[160,Figure.REED,Pan.SCISSORS,&"carmine"],
	[176,Figure.BOW,Pan.FAN,&"ember"],
	[184,Figure.CLIMB,Pan.PIN,&"ruby"],
	[192,Figure.REST,Pan.UNISON,&"moon"],
	[200,Figure.ROLL,Pan.PIN,&"ember"],
	[208,Figure.STRUT,Pan.SCISSORS,&"carmine"],
	[224,Figure.CROSS,Pan.FAN,&"jade"],
	[236,Figure.ROLL,Pan.PIN,&"ruby"],
	[240,Figure.STRUT,Pan.UNISON,&"ember"],
	[256,Figure.REST,Pan.PIN,&"moon"],
	[264,Figure.CLIMB,Pan.FAN,&"ruby"],
	[272,Figure.CROSS,Pan.SCISSORS,&"jade"],
	[288,Figure.BOW,Pan.UNISON,&"moon"],
	[296,Figure.ROLL,Pan.FAN,&"ember"],
	[304,Figure.REST,Pan.PIN,&"moon"],
	[316,Figure.CLIMB,Pan.SCISSORS,&"carmine"]
]
## 四拍子回来的首拍。实际发生时，不在战斗上另压一个演出层。
const DOWN := [0,32,64,96,152,200,216,248]
## 压轴的整句强拍。最后一记尾音和循环的第一颗钢琴音咬在一起。
const FINALE_DOWN := [-64,-48,-32,0,32,64,80,96,160,208,240,272,304]
## 压轴时只让实时追拍上屏。灯架沿另一张乐谱走。
var finale := false
## 正在演奏的整句拍数，供滚奏和渐强的呼吸使用。
var _span := 8.0
## 预备拍。每次指挥走满八拍，避开第一记底鼓、前踢、指向和小鼓的收束。
const BANDSTAND := [-57,-33,7,35,67,99,135,171,219,251]

## 主乐开着，且没有被恶作剧的停机切断。
var live := false
## 指挥起势后经过的拍数，负数表示台口没有对奏。
var jazz := -1.0
## 上次起势所在的拍号。节目中途退场要等到下一次起势才准再次开盖。
var _cue := -1000
## 左右柜的共同开度，零时仅保留正常的投影。
var lift := 0.0
## 保留上一格机盖位置。场外插话时合页也有收回的行程。
var raised := 0.0
## 两个八度的十二音强度，引用当前乐曲谱页，和音量设置无关。
var pressure := PackedByteArray()
## 当前采样在谱页中的首字节。
var head := 0
## 含小数的实际拍号，以第一记底鼓为零。
var beat := 0.0
## 当前拍的整数序号。
var step := 0
## 到下一拍的局部插值。
var phase := 0.0
## 这一句的第一拍。
var bar := -72
## 乐句已经走过的拍数。
var elapsed := 0.0
## 身体动作编号。
var figure := Figure.REST
## 日场与夜场使用不同的色片。
var filter: StringName
## 两侧落点，左镜打到前台右侧为正向交叉。
var aim := Vector2(731,869)
## 四路表头，依次为低音、镲片、键盘与管乐、瞬时起音。
var meters := Vector4.ZERO
## 实测鼓底与拍头短包络合成的落点。
var thump := 0.0
## 乐句控制的侧光开度，越接近一越张扬。
var breadth := 0.62
## 强奏第一拍与尾声每次断奏留下的曝光。
var bloom := 0.0
## 收束时压低其它灯位，保留一盏追光。
var hush := 0.0
## 键盘或小鼓独奏尾端，舞台上收招停住的空当。
var caesura := false
## 导播切到一整张脸时的构图标记。
var shot: StringName
## 变奏句前摇臂的偏航、俯仰与前后位移，零向量为正面全景。
var crane := Vector3.ZERO
## 侧屏绕内轴的转角。负数向内收拢，收束时保留实际机壳厚度。
var doors := 0.0
## 正在排演的重拍。负数表示没有接到完整收屏乐句。
var _accent := -1
## 已发出松开配重的声音，防止跨帧回放。
var _caught := false
## 双屏和舞步来自同一段休止。
var dancing := false
## 图像处理所需的四个值，打击、对位、高光和收光。
var flashers := Vector4.ZERO
## 统一的乐句亮度与色温。供滤片、反光及背景布景取用。
var washes := Vector4(0.62,0,0,0)

## [param needle] 提供绝对的当拍位置。[param silent] 在播出事故中关闭所有节奏闪烁。
func listen(needle: Conductor, silent: bool) -> void:
	raised = lift if not silent else 0.0
	if not dancing or silent:
		_cue = -1000
		_accent = -1
	crane = Vector3.ZERO
	doors = 0.0
	dancing = false
	lift = 0.0
	jazz = -1.0
	live = needle.sheet!=null and not silent
	finale = needle.sheet==Conductor.PRIMA
	if not live:
		filter = &""
		shot = &""
		aim = Vector2(758,842)
		breadth = 0.075 if silent else 0.46
		hush = 0.67 if silent else 0.0
		meters = Vector4.ZERO
		thump = 0.0
		bloom = 0.0
		caesura = false
		flashers = Vector4.ZERO
		washes = Vector4(breadth,0,hush,0)
		return
	beat = needle.beat
	step = needle.step
	phase = needle.phase
	meters = needle.levels
	var score := FINALE if finale else SCORE # 按实际唱片选谱。
	var i := score.size()-1 # 单句起音决定切灯点，反向定位以适应回环。
	while i>0 and score[i][0]>step:
		i -= 1
	var line: Array = score[i] # 当下整句。
	bar = line[0]
	_span = float((score[i+1][0] if i+1<score.size() else needle.sheet.reprise)-bar)
	figure = line[1]
	filter = line[3]
	elapsed = beat-bar
	_dynamics()
	_swing(line[2])
	if finale:
		shot = &""
		pressure = needle.sheet.register
		head = needle.sheet.key_index(needle.seconds)
	else:
		_shoot()

## 轮到即兴闲谈时让翻盖、收屏的动作落稳，紧急战况仍然抢播。
func free_to_chat() -> bool:
	return raised<=0.0 and _accent<0

## [param window] 是离下个节目的实秒。空出一小节收屏，低鼓那一帧甩开。半路才回到待机时等下一次。
## 机位、铰链用同一个乐谱位置，返回本帧第一次经过的机关声名。被导播打断后当帧还回原机位。
func swing_doors(window: float) -> StringName:
	if not live or not dancing or finale:
		return &""
	var cue: StringName = &"" # 只在收屏开始和甩开前各响一次。
	if _accent<0 and window>2.44:
		for drop: int in [32,64,96,152,200,248]: # 避开片头、换场和连续两句强音。
			if beat>=drop-3.59 and beat<drop-3.12:
				_accent = drop
				_caught = false
				cue = &"hinge"
				break
	if _accent<0:
		return &""
	var t := beat-float(_accent) # 零点为双翼完全展开的第一帧。
	if t< -3.61 or t>=1.47:
		_accent = -1
		return &""
	if not _caught and t>=-0.45:
		_caught = true
		cue = &"turn"
	var pull := smoothstep(-3.57,-1.24,t) # 吊绳缓收，近乎只见金边时停约半拍。
	var rise := pull*(1.0-smoothstep(-0.42,0.018,t)) # 回弹只用五至六个电影帧。
	var hit := smoothstep(-0.15,0.0,t)*(1.0-smoothstep(0.008,1.47,t)) # 从重音留到下一拍的缓冲行程。
	var recoil := hit*cos(6.4*maxf(t,0.0))*exp(-3.84*maxf(t,0.0)) # 合页的阻尼。
	var shoulder := -1.0 if _accent in [32,96,200] else 1.0 # 由左右两侧交替绕向丑小狸。
	var yaw := shoulder*(sin(pull*PI)*0.15+0.069*hit) # 靴底轴不离开上层圆台。
	crane = Vector3(yaw,0.044*rise-0.033*hit,0.18*rise-0.131*hit)
	doors = -0.986*rise+0.147*recoil
	if rise>0.25:
		aim = aim.lerp(Vector2(800,800),rise)
	return cue

## [param needle] 为本场唱针。空场且赶得上抬手才揭开琴盖，有乐手时收束到主唱跟前，返回是否接手舞步。
func duet(needle: Conductor) -> bool:
	if not live or finale or needle.sheet==null or needle.sheet.register.is_empty():
		return false
	for start: int in BANDSTAND: # 预备拍到第八拍的完整动作。
		var t := beat-start # 从收肘算起的实际时间，单位为拍。
		if t<0.0 or t>=8.0:
			continue
		if t>0.58 and _cue!=start:
			return false
		_cue = start
		jazz = t
		lift = smoothstep(0.41,1.124,t)*(1.0-smoothstep(7.13,7.94,t))
		pressure = needle.sheet.register
		head = needle.sheet.key_index(needle.seconds)
		shot = &"aside" if t<1.0 else &"watch"
		var cut := sin(PI*(t-1.0)*0.5)*168.0 # 左右臂交替点名，光心偏向被点到的一侧。
		aim = aim.lerp(Vector2(808+cut,792+cut),0.77*lift)
		return true
	return false

## [param dt] 为本帧真实秒数。被临时解说或观众打断时在约 0.15 秒内合盖，返回起落声的触发点。
func interrupt(dt: float) -> bool:
	if raised<=0.0 or not live or dancing:
		return false
	lift = move_toward(raised,0.0,dt*6.7)
	return _cue!=-1000 and raised>0.4

## 键琴与华彩间留出真正的暗场。所有短促闪光限于台口灯和地面倒影。
func _dynamics() -> void:
	var floor_hit := 1.0-smoothstep(0.019,0.49,phase) # 鼓锤离开鼓皮以后的余振。
	var repeat := fposmod(elapsed,4.0) # 小节内的位置。
	var score_hit := bar in FINALE_DOWN if finale else (bar in DOWN or bar==-64) # 回环强拍也要有明确的收放。
	thump = clampf((0.36+0.53*meters.x)*floor_hit+0.47*meters.x,0.0,1.0)
	bloom = 0.0
	hush = 0.0
	breadth = 0.78+0.14*meters.z
	caesura = false
	if score_hit and elapsed<1.58:
		bloom = 1.0-smoothstep(0.06,1.58,elapsed)
	match figure:
		Figure.CLIMB:
			var rise := elapsed/_span # 细分跟着镲片，不做整场连续明灭。
			breadth = 0.23+rise*0.62+meters.y*0.16
			hush = smoothstep(0.86,0.974,rise)
			caesura = rise>0.88
		Figure.ROLL:
			var width := _span # 四拍小鼓、八拍木琴和十六拍邦戈各到句尾停住。
			breadth = 0.1+0.23*meters.w+0.35*elapsed/width
			hush = 0.21+0.67*smoothstep(width-1.27,width-0.35,elapsed)
			caesura = elapsed>width-0.93
		Figure.BOW:
			var chord := 1.0-smoothstep(0.14,1.82,repeat) # 每句只有一个厚重长音，尾音后让乐池消失。
			bloom = chord
			breadth = 0.08+chord
			hush = 0.72*(1.0-chord)
			caesura = repeat>2.34
		Figure.REST:
			breadth = 0.08+0.24*meters.z
			hush = 0.35+0.19*(1.0-meters.z)
			thump *= 0.27+0.61*meters.x
		Figure.REED:
			breadth = 0.52+meters.z*0.47
	breadth *= 1.0-0.85*hush
	flashers = Vector4(thump,meters.y,meters.z,meters.w)
	washes = Vector4(breadth,bloom,hush,fposmod(beat,8.0))

## [param pan] 选择两枚镜头的机械联动方式。急停跟拍按缓急而变速，拍中保留扫过烟雾的连续光锥。
func _swing(pan: Pan) -> void:
	var sweep := cos(beat*PI*0.5) # 一小节一次往返。
	var side := sin(beat*PI*0.25) # 两小节侧摆。
	var center := 800.0 # 两个镜头中轴，舞者仍站在中心。
	var gap := 0.0 # 正时交叉，负时向外。
	match pan:
		Pan.FAN:
			gap = -45.0+(193.0+35.0*meters.z)*sweep
			center += 59.0*side
		Pan.UNISON:
			center += 212.0*sweep+66.0*side
			gap = -54.0+53.0*side
		Pan.PIN:
			center += 92.0*side
			gap = -39.0-61.0*meters.w
		Pan.SCISSORS:
			gap = 43.0+219.0*side
			center += 66.0*sweep
	if figure==Figure.CLIMB:
		gap *= 1.09-smoothstep(0.42,1.0,elapsed/_span)
	aim = Vector2(center+gap,center-gap).lerp(Vector2(800,800),0.79*bloom)

## 双翼都是一次构图的一部分。一次整句只有一处双眼切入，主节目随时可以接管。
func _shoot() -> void:
	shot = &""
	var c := step-bar # 寻找双屏齐变和闭嘴的那一拍。
	if (bar in DOWN and c<2) or (figure==Figure.BOW and c%4<2):
		shot = &"hunt"
	elif figure==Figure.BOW:
		shot = &"aside"
	elif figure==Figure.REST:
		shot = &"aside" if c%8<4 else &"watch"
	elif figure==Figure.CLIMB and c>=4:
		shot = &"watch"
	elif figure==Figure.ROLL:
		shot = &"steps" if c%8<5 else &"wide"
	elif figure==Figure.REED and c%8>=4:
		shot = &"wide"
	elif c%16>=8 and c%16<12:
		shot = &"steps"
	elif c%16>=13:
		shot = &"watch"
