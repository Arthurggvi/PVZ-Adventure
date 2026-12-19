## 沿河的树荫、云隙和蓝调时分。树影用固定岸距，云随天空掠过，镜头平移不会拖着光源走。
extends RefCounted

## 只在天色变化过程中通知镜框和托盘，稳定后停止对界面的逐帧写入。
signal tone_changed(tint: float)

## 河床和岸树的米制速度来自同一套取景参数。
const Optics := preload("res://scripts/adventure/sunlit_stream/optics.gd")
## 每段树冠的中心秒数、在溪流方向上的半宽米数、斜率和遮光率。
const GLADES: Array[Vector4] = [
	Vector4(24.6,1.87,.47,.92), Vector4(79.3,1.14,-.71,.65),
	Vector4(131.8,2.16,-.39,.95), Vector4(172.1,.77,.53,.46),
]
## 第一轮漂过三组不同的碎云，按进入、转阴、见光和消散四个时刻调度。
const CLOUDS: Array[Vector4] = [
	Vector4(33.7,39.1,43.6,50.2), Vector4(61.4,71.9,82.2,94.3),
	Vector4(136.8,146.7,151.4,161.1),
]
## 每组的透射损失，第一次只有一层薄云。
const OPACITY := Vector3(.31,.93,.61)
## 林下坐标转换使用河岸实际行进距离，中心位置随流向左退。
var arch := Vector4(22.,0.,0.,0.)
## 实时天空。厚云、蓝调时分、乐句反光与轻风。
var sky := Vector4.ZERO
## 听点头顶的局部遮阴，不代表整屏。
var shade := 0.
## 云的覆盖率，喘息与暂停不会引发突变。
var overcast := 0.
## 仅厚云下的穿林雨量，控制水面落点、飞虫和雨声。不会改变水流或战斗。
var rain := 0.
## 蓝调时分的目标和实际进度。
var blue := 0.
## 云顶乐句开始变亮的响应。
var sparkle := 0.
## 从日间切到晚间时先让日光退到水面另一端。
var evening := false
## 逐渐失去直射阳光，时长优先给四颗独奏音。
var crossing := 8.
## 不同航次的云团形状、厚度与林隙位置有轻微差异。
var variant := 0.
## 手动暂停时，乐曲和岸距能暂时分离。
var previous := 0.

## 为一条新溪流设置独立的风景变化，避免消费战斗随机序列。
func _init() -> void:
	var weather := RandomNumberGenerator.new() # 日照只影响外观。
	weather.randomize()
	variant = weather.randf_range(-PI,PI)

## 返回 [param a] 到 [param d] 之间的云隙强度，[param b] 到 [param c] 为稠密点，[param t] 是本轮的行进秒数。
func _bank(a: float, b: float, c: float, d: float, t: float) -> float:
	return smoothstep(a,b,t)*(1.-smoothstep(c,d,t))

## [param time] 是未缩放的观景秒数，[param step] 是本帧实际时长，[param music] 是正在听的乐句。
## [param night] 表示噩梦，[param gust] 为本次阵风剩余秒数，[param returning] 在收起观景时把天色对回战场。
func advance(time: float, step: float, music: float, night: bool, gust: float, returning: bool = false) -> void:
	if evening!=night:
		evening = night
		crossing = 0.
	crossing = 8. if returning else crossing+step
	blue = move_toward(blue,1. if evening else 0.,step/(1.12 if returning else 7.45))
	var dusk := smoothstep(.0,1.,blue) # 惯性光适应。
	var stretch := 192.24-1.125 # 第一首自然循环的有效长度，秒。
	var season := floorf(time/stretch) # 树影与天气在后续航次错开。
	var local := fposmod(time,stretch) # 按岸边的固定里程穿过树下。
	var seed := variant+season*2.394 # 每轮取不同的岸线和云量。
	var closest := 999. # 离当前可见河段最近的树冠。
	var second := 999. # 邻近树冠决定两个树隙相接处的羽化。
	for k: int in range(-1 if season>0. else 0,GLADES.size()+1): # 周期首尾也以同一段真实岸距过渡。
		var side := -1 if k<0 else (1 if k==GLADES.size() else 0) # 上一段末枝或下一段首枝。
		var i := posmod(k,GLADES.size()) # 该岸段内的树冠序号。
		var span := GLADES[i] # 溪边树冠几何参数。
		var grove := seed+side*2.394 # 按实际归属使用同一棵树的形状。
		var center := stretch*side+span.x+sin(grove*1.73+i*3.91)*(1.3 if season+side==0. else 5.2) # 第一轮留给音乐的停顿。
		var axis := (center-local)*Optics.BANK_SPEED # 冠层中轴离观景原点的距离。
		if absf(axis)<closest:
			second = closest
			closest = absf(axis)
			arch = Vector4(axis,span.y,span.z+.119*sin(grove+i),span.w*(.938+.061*cos(grove*1.54+i)))
		else:
			second = minf(second,absf(axis))
	arch.w *= (1.-smoothstep(4.57,5.23,closest))*smoothstep(.0,1.26,second-closest)
	shade = arch.w*(1.-smoothstep(arch.y-.67,arch.y+.88,absf(arch.x)))
	var bank := 0. # 从薄云开始，后续云带给水面更长的阴天。
	var throughfall := .0 # 只有最厚的云会落一点短雨，往后的云带也有干燥的间歇。
	for i: int in CLOUDS.size(): # 云隙在第二次经过时换了方向和厚度。
		var zone := CLOUDS[i] # 阴天的四个边界。
		var t := local+sin(seed+i*.93)*(1.5 if season==0. else 7.8) # 和树影保持不同的移动速度。
		bank += _bank(zone.x,zone.y,zone.z,zone.w,t)*OPACITY[i]*(.932+.066*sin(seed+i*3.52))
		if i==1 and (season==.0 or sin(seed*1.88)>-.21):
			var curtain := _bank(67.1,74.5,78.6,85.4,t) # 听得到树梢的雨后，水面才逐渐有很多落点。
			throughfall = curtain*(.827+.107*sin(time*1.42+seed)+.061*cos(time*.66))
	rain = lerpf(rain,throughfall,1.-exp(-step*1.65))
	if crossing<7.6:
		bank += .44*_bank(.0,1.33,3.4,7.6,crossing)
	overcast = lerpf(overcast,minf(1.,bank),1.-exp(-1.64*step))
	# 只用钢琴实际的播放位置做短暂的天光响应，时钟不连贯时保留前帧再衰减。
	var peak := 0. # 只有和声起伏处才抬高少量碎光。
	if absf(music-previous)<.85:
		if night:
			peak = _bank(.93,1.62,1.95,4.47,music)+.86*_bank(59.,65.,74.,86.,music)+.7*_bank(102.,108.,113.,123.,music)+.62*_bank(139.,144.,147.,158.,music)
		else:
			peak = _bank(.99,1.57,1.78,3.09,music)+.88*_bank(43.,48.,52.,61.,music)+.67*_bank(93.,99.,106.,118.,music)+.58*_bank(154.,162.,168.,174.,music)
	previous = music
	sparkle = lerpf(sparkle,peak,1.-exp(-3.7*step))
	var breeze := smoothstep(.0,2.58,gust)*(1.-smoothstep(3.19,3.9,gust)) # 叶尖和录音共享同一次风。
	var changed := not is_equal_approx(dusk,sky.y) # 只需同步实际变化的暮色。
	sky = Vector4(overcast,dusk,sparkle,breeze)
	if changed:
		tone_changed.emit(dusk)
