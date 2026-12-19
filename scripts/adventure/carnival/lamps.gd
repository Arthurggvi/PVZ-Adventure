## 舞监换滤色片时一起换顶灯、脚灯的倒影和包厢的面光。
## 关口没有战斗逻辑，暗场也不会把演员、飞行物或落点盖住。
extends RefCounted

## 指挥谱只依赖唱针，也可由各画层共享。
const Rhythm := preload("res://scripts/adventure/carnival/rhythm.gd")

## 读取节目时钟和当前频道。
const Feed := preload("res://scripts/adventure/carnival/telecast.gd")
## 左右换色片。四个推子依次控制四周收光、逆光扇、彩色侧灯强度和前场反射。
const DESK := {
	&"carmine": [Color("ff0641"),Color("f61d34"),Vector4(0.19,0.55,0.95,0.79)],
	&"ember": [Color("ff6633"),Color("ffac63"),Vector4(0.24,0.22,0.83,0.69)],
	&"ruby": [Color("fa0947"),Color("ff0f93"),Vector4(0.2,0.58,1.02,0.89)],
	&"jade": [Color("0de5d3"),Color("24aeef"),Vector4(0.19,0.42,0.99,0.83)],
	&"moon": [Color("79a8ff"),Color("cbcbff"),Vector4(0.26,0.24,0.94,0.72)],
	&"ultra": [Color("933bff"),Color("d805ff"),Vector4(0.26,0.56,1.06,0.84)],
	&"siren": [Color("ff0623"),Color("ff051b"),Vector4(0.31,0.63,1.13,0.96)],
	&"acid": [Color("29f593"),Color("c2ff2a"),Vector4(0.3,0.38,0.91,0.67)],
	&"house": [Color("00dfff"),Color("ff0755"),Vector4(0.07,0.43,0.82,1.0)],
	&"after": [Color("693eff"),Color("ff0026"),Vector4(0.17,0.64,1.03,1.03)],
	&"hunger": [Color("ff0a48"),Color("ee0044"),Vector4(0.26,0.83,0.81,0.97)],
	&"money": [Color("ff9820"),Color("ffe7a2"),Vector4(0.13,0.94,1.12,1.22)],
	&"sugar": [Color("f00065"),Color("ffc629"),Vector4(0.08,1.24,0.96,1.25)],
	&"fraud": [Color("14ffe4"),Color("f74eff"),Vector4(0.23,0.92,1.04,1.17)],
	&"foyer": [Color("2468ff"),Color("38ffbd"),Vector4(0.1,0.43,0.94,0.93)],
	&"winter": [Color("557bbd"),Color("b4e9ff"),Vector4(0.33,0.08,0.53,0.52)],
	&"dead": [Color("20466c"),Color("435fa3"),Vector4(0.66,0.0,0.21,0.4)],
	&"crime": [Color("ff0705"),Color("cc0023"),Vector4(0.57,0.56,1.05,0.81)],
	&"ghost": [Color("4972cf"),Color("c842ff"),Vector4(0.4,0.68,0.9,0.89)],
	&"day": [Color("fffaaf"),Color("ff8322"),Vector4(0.0,1.45,1.19,1.33)]
}
## 调度可在拍内覆盖节目常态，空名表示舞台自动挑选。
var cue: StringName
## 两台追光在台板上的临时横坐标，单位为像素。只消费一帧，切走不留偏移。
var retouch := Vector2.ZERO
## 全台共享的乐句和当拍分频。只读当前演出，不累加第二只节拍器。
var music: Rhythm
## 上次已装入的色片，分开记录避免每一帧都装同一张。
var _set: StringName
## 投影舞台的后方散光，取同一张色片的照度。
var tint := Color.WHITE
## 空间光锥。
var _air: ShaderMaterial
## 漆面和灯池。
var _floor: ShaderMaterial
## 观众在前景，另有独立的明暗。
var _people: Node2D

## [param spots] 与 [param pool] 是灯架和漆板，前景 [param patrons] 不经过漆板材质。
func patch(spots: ShaderMaterial, pool: ShaderMaterial, patrons: Node2D) -> void:
	_air = spots
	_floor = pool
	_people = patrons

## 对应大屏的 [param channel] 和 [param late] 时段自动插片。剧院张开两眼 [param watching] 时从深处切红。
func _default(channel: StringName, late: bool, watching: bool) -> StringName:
	if not cue.is_empty():
		return cue
	match channel:
		&"wreath",&"wake": return &"winter"
		&"knife": return &"crime"
		&"bars",&"blank",&"solo": return &"dead"
		&"award",&"win": return &"money"
		&"forecast",&"weather": return &"foyer"
		&"magic": return &"fraud"
		&"luck",&"slot": return &"sugar"
		&"summon",&"count": return &"ghost"
	if watching:
		return &"hunger"
	if not music.filter.is_empty():
		if late:
			match music.filter:
				&"carmine",&"ember": return &"siren"
				&"ruby",&"moon": return &"ultra"
				&"jade": return &"acid"
		return music.filter
	return &"after" if late else &"house"

## [param screen] 与 [param watching] 传来两眼和频道，[param drive] 依次为电平、重音、腾空、掌声。
## [param aim] 为两个实灯在台前的落点，和倒影共用一台伺服器。
func focus(screen: Feed, watching: bool, drive: Vector4, aim: Vector2) -> void:
	if retouch!=Vector2.ZERO:
		aim = retouch
		retouch = Vector2.ZERO
	var pick := _default(screen.channel,screen.late,watching) # 正常直播只在动作和节目交界处换灯。
	var row: Array = DESK[pick] # 暗场换色时不会对上一张色片累乘。
	if pick!=_set:
		_set = pick
		tint = row[1]
		for surface: ShaderMaterial in [_air,_floor]: # 入射灯与地板倒影共用色片。
			surface.set_shader_parameter(&"port",row[0])
			surface.set_shader_parameter(&"starboard",row[1])
			surface.set_shader_parameter(&"faders",row[2])
	for surface: ShaderMaterial in [_air,_floor]: # 能量在演员身后与落点之间守同一套变化。
		surface.set_shader_parameter(&"aim",aim)
		surface.set_shader_parameter(&"notes",music.flashers)
		surface.set_shader_parameter(&"wash",music.washes)
	_floor.set_shader_parameter(&"drive",drive)
	var stops: Vector4 = row[2] # 极端暗场也保留观众衣服的轮廓以及边框的金色。
	var lamp := clampf((0.89-0.28*stops.x+0.1*music.bloom+0.16*drive.w-0.18*music.hush)*maxf(0.63,drive.x),0.44,1.05) # 观众入光。
	_people.modulate = Color(lamp*1.06,lamp*1.025,lamp+0.05,1)
