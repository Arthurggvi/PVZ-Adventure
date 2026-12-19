## 丑小狸的常驻舞段。前两小节用靴跟压拍，第三句假借递麦骗观众往前凑。
## 只认乐队的绝对拍，不让动作、特写、追光各自跑秒表。被打断的舞步不续跳。
extends RefCounted

## 现场圆台、追光与玻璃柜。
const Theatre := preload("res://scripts/adventure/carnival/theatre.gd")
## 靴跟、燕尾和银麦的近场拟音。
const Band := preload("res://scripts/adventure/carnival/orchestra.gd")
## 每拍八个曝光位置，相同原画多次曝光时，脚下的抛物线仍走满。前两拍也可独立跳成一个短句。
const HOP := [
	&"clutch1", &"clutch2", &"jibe1", &"jibe1", &"spring1", &"spring1", &"spring2", &"clutch3",
	&"spring3", &"jibe2", &"jibe2", &"spring4", &"spring4", &"heelbell1", &"heelbell2", &"heelbell3",
	&"heelbell3", &"heelbell3", &"heelbell2", &"heelbell4", &"caprice1", &"caprice1", &"jibe4", &"jibe4",
	&"jibe4", &"caprice2", &"caprice2", &"caprice3", &"caprice4", &"caprice4", &"crosswind1", &"clutch4",
]
## 交叉步、转一整圈、捂嘴偷笑，再往两边跺开。背面不翻片，右手、白袜和话筒始终在同侧。
const TURN := [
	&"clutch4", &"clutch4", &"crosswind1", &"crosswind1", &"crosswind2", &"crosswind2", &"crosswind3", &"crosswind4",
	&"whirl1", &"whirl2", &"whirl3", &"whirl4", &"returnspin1", &"returnspin2", &"returnspin3", &"returnspin4",
	&"returnspin4", &"snicker1", &"snicker1", &"fleer1", &"snicker2", &"snicker2", &"fleer2", &"fleer2",
	&"fleer3", &"snicker3", &"snicker3", &"snicker3", &"snicker3", &"snicker4", &"snicker4", &"fleer4",
]
## 两步讨掌，递出银麦，见观众要接又抢走。和真正能应答的手势分开。
const TEASE := [
	&"clutch2", &"strikes1", &"strikes1", &"strikes1", &"strikes1", &"strikes2", &"strikes2", &"blackstep1",
	&"blackstep2", &"blackstep2", &"blackstep3", &"blackstep3", &"blackstep4", &"parade4", &"strikes4", &"snatch1",
	&"snatch1", &"snatch2", &"snatch2", &"snatch2", &"snatch2", &"snatch3", &"snatch3", &"refusal1",
	&"snatch4", &"snatch4", &"snatch4", &"refusal2", &"refusal3", &"refusal3", &"refusal4", &"refusal4",
]
## 前四拍横跳到另一边，后四拍在同一只靴子上转身。短版只跳一侧，结尾回中线。
enum Phrase { SKIP, SPIN, FAKE, SINGLE }
## 有完整起拍和落点的小节。琴盖、指挥棒、真递麦和点灯各有自己的拍号。
## 最早的连跳跟在第一记大跳后面。过门的止拍另留给收屏和观众。
const CUES := {
	-64:Phrase.SKIP, -60:Phrase.SINGLE, -40:Phrase.FAKE, -20:Phrase.SPIN, -12:Phrase.SKIP,
	-8:Phrase.SPIN, 2:Phrase.SKIP, 20:Phrase.SKIP, 24:Phrase.SPIN, 28:Phrase.SINGLE,
	52:Phrase.FAKE, 60:Phrase.SPIN, 88:Phrase.SKIP, 92:Phrase.SINGLE,
	116:Phrase.SKIP, 120:Phrase.SPIN, 128:Phrase.FAKE, 144:Phrase.SKIP, 148:Phrase.SINGLE,
	154:Phrase.SPIN, 168:Phrase.SINGLE, 188:Phrase.FAKE, 192:Phrase.SKIP,
	202:Phrase.SPIN, 232:Phrase.FAKE, 244:Phrase.SINGLE, 276:Phrase.SPIN,
}
## 选卡时只做动作，不抢开幕的音效和灯光，中间空一小节听观众入座。
const REHEARSAL := {0:Phrase.SKIP, 4:Phrase.SPIN, 12:Phrase.FAKE}
## 未占用舞台时起点为负千。重新开幕不能把上场的转身接到半空。
var _start := -1000
## 上一帧已走到的小数拍，供脚步、衣摆和笑场做一次性触发。
var _last := -1.0
## 正在跳的短句。选卡与演出使用相同原画。
var _part := Phrase.SKIP
## 玩家已经凑近假话筒，记到本次收手后为止。不会占用任何点击。
var _bit := false

## 主持人交还舞台，或者插播抢了机位。下一个动作必须重新踩上拍。
func reset() -> void:
	_start = -1000
	_last = -1.0
	_bit = false

## 只在第一拍接手。[param stage] 是本场实景，[param band] 提供节拍与声场，
## [param beat] 为选卡时的本地拍或唱片的绝对拍，[param window] 是距离下个节目的实秒。
## 漏过开头不补跳；返回真表示当前画面已经有完整姿势、焦点和落脚声。
func play(stage: Theatre, band: Band, beat: float, window: float) -> bool:
	var live := stage.music.live # 开幕前无声，不要让旧曲的拍号决定选卡动作。
	var t := beat-_start # 最多两秒内的一条动作线，直接跟随播放器的局部变速。
	if t<0.0 or t>=4.0 or (_part==Phrase.SINGLE and t>=2.0):
		reset()
		var down := floori(beat) # 乐曲的负拍也按下界判断。
		var score := CUES if live else REHEARSAL # 仅在入场时选取一次。
		t = beat-down
		if t>0.215 or not score.has(down):
			return false
		_part = score[down]
		if live:
			var needle := band.needle # 直接以两条小节线之间的实秒检查剩余时长。
			var available := window+needle.seconds # 实时插播或关卡将结束时，留足收靴时长。
			if available<needle.sheet.time_of(down+4) and _part!=Phrase.SINGLE:
				_part = Phrase.SINGLE
			if available<needle.sheet.time_of(down+2):
				return false
		_start = down
	var cell := mini(31,floori(t*8.0)) # 掉帧只看当下的画，绝不追播中间帧。
	stage.relay.dance_time = t
	match _part:
		Phrase.SPIN:
			_spin(stage,band,t,cell)
		Phrase.FAKE:
			_feint(stage,band,t,cell)
		_:
			_skip(stage,band,t,cell)
	_last = t
	return true

## [param t] 为当下拍，[param start] 和 [param end] 确定鞋底离开台板的时段，
## [param apex] 是最高处离台板的像素。双脚屈起的额外高度由原画自身提供。
static func _arc(t: float, start: float, end: float, apex: float) -> float:
	var u := clampf(inverse_lerp(start,end,t),0.0,1.0) # 起落点外鞋底贴台。
	return apex*4.0*u*(1.0-u)

## [param stage] 是当前台口，[param band] 是靴子和流苏的实景声。
## [param t] 控制重心与追光，[param cell] 指定曝光。先白靴吃重，黑靴落地后锚点换到两脚之间。
func _skip(stage: Theatre, band: Band, t: float, cell: int) -> void:
	var solo := _part==Phrase.SINGLE # 短过门只够一次蹬地。
	var a := clampf(inverse_lerp(0.713,1.625,t),0,1) # 白靴向左落地。
	var b := clampf(inverse_lerp(2.375,3.375,t),0,1) # 黑靴跨过台心。
	var shift := -16.0*a+47.0*b # 登记表中触地前用支撑靴，另一脚踩上台板后用双脚中心。
	stage.height = _arc(t,0.713,1.625,34.0)+_arc(t,2.375,3.375,39.0)
	if cell>=28:
		shift = 0.0
	stage.x += shift
	stage.cut(HOP[cell],5)
	if not stage.music.live:
		return
	stage.music.shot = &"hop"
	var point := 800.0+shift*3.0 # 小跳时灯挂在帽尖正上方。张手时朝两边打开。
	var open := 49.0+stage.height*2.9+smoothstep(3.51,3.96,t)*135.0 # 起跳时两道斜光分开。
	stage.music.aim = stage.music.aim.lerp(Vector2(point-open,point+open),0.83)
	if _last<0.75 and t>=0.75:
		band.fx(&"swish",-18.5,1.52)
	elif _last<1.625 and t>=1.625:
		band.fx(&"step",-13.8,1.137)
		stage.relay.jolt(0.23)
	elif not solo and _last<2.375 and t>=2.375:
		band.fx(&"swish",-17.6,1.28)
	elif _last<3.375 and t>=3.375:
		band.fx(&"boot",-15.0,1.06)
		stage.relay.jolt(0.36)

## [param stage] 上转身时袖口先收，头最后才转。灯光在背身时交错，正面时照到伸出的指尖。
## [param band] 给转身与落地配声，[param t] 与 [param cell] 分别为小数拍和离散曝光。
func _spin(stage: Theatre, band: Band, t: float, cell: int) -> void:
	stage.cut(TURN[cell],5)
	# 交叉步踩下去换轴。支撑腿在转身全程不平移。另一次双脚起跳才回到圆心。
	if cell in [4,5]:
		stage.x += 42.0
	elif cell==6:
		stage.x += 31.0
	elif cell>=7 and cell<20:
		stage.x += 11.0*(1.0-smoothstep(2.36,2.5,t))
	stage.height = _arc(t,2.345,3.0,27.0)
	if not stage.music.live:
		return
	stage.music.shot = &"pivot"
	var fan := cos(TAU*smoothstep(0.32,2.0,t))*183.0 # 一整周，两道光从身前交回身后。
	var apart := lerpf(fan,9.0,smoothstep(2.48,3.0,t)) # 亮相落地合光。
	stage.music.aim = stage.music.aim.lerp(Vector2(800.0+apart,800.0-apart),0.82)
	if _last<0.54 and t>=0.54:
		band.fx(&"twirl",-17.4,1.07)
	elif _last<1.875 and t>=1.875:
		band.fx(&"step",-16.0,1.31)
	elif _last<3.0 and t>=3.0:
		band.fx(&"boot",-12.8,0.92)
		stage.relay.jolt(0.54)

## [param point] 是实际经过的鼠标或指尖，坐标在舞台全景内。路过左屏或台前银麦即可，
## 不会把停在菜单下的指针当作接话，也不接收按键或占用触摸。
func tempt(point: Vector2) -> void:
	if _bit or _part!=Phrase.FAKE or _last<1.42 or _last>=2.5:
		return
	var glass := Theatre.Plan.monitor(-1,Vector2(0.252,0.32)) # 左屏近摄时的麦头中心，按内斜角作透视校正。
	_bit = point.distance_squared_to(Vector2(762,186))<2704.0 or point.distance_squared_to(glass)<9216.0

## [param stage] 台上和左屏各有一支银麦。观众凑过来就提前一格抽走，落地改成伸手指人。
## [param band] 只播放道具与观众声；[param t] 为拍内进度，[param cell] 是曝光编号。
func _feint(stage: Theatre, band: Band, t: float, cell: int) -> void:
	var pull := 2.5 if _bit else 2.625 # 挑衅成功时手比大鼓先走一格。
	var key: StringName = TEASE[cell] # 后跳共用同一落地时刻。
	if _bit:
		if cell==20:
			key = &"snatch3"
		elif cell>=27:
			key = [&"fleer2", &"fleer3", &"snicker3", &"snicker3", &"snicker4"][cell-27]
	stage.cut(key,5)
	stage.height = _arc(t,2.829,3.424,23.0)
	if not stage.music.live:
		return
	stage.music.shot = &"gotcha" if _bit else &"feint"
	var forward := smoothstep(1.33,1.987,t)-smoothstep(pull,2.96,t) # 递出时灯心打在画面左侧的银麦罩上。
	stage.music.aim = stage.music.aim.lerp(Vector2(754,757),forward*0.91)
	if _last<0.625 and t>=0.625:
		band.fx(&"step",-14.4,1.12)
	elif _last<1.84 and t>=1.84:
		band.fx(&"tap_mic",-14.7,1.28)
	elif _last<pull and t>=pull:
		band.fx(&"elastic",-14.3,1.39)
		stage.relay.jolt(0.52)
		if _bit:
			stage.react(&"laugh",1.02)
			band.fx(&"laugh",-13.0,1.13)
	elif _last<3.424 and t>=3.424:
		band.fx(&"step",-14.7,0.89)
