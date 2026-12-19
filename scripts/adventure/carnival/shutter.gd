## 主观机位的片门。过场占用宽银幕，战斗只占据实体布景里的斜切一角。
## 原画、瞳心与口型标记都是局部的，镜头折射在它们合成以后进行。
extends ColorRect

## 非战斗场面可以全幅使用，战斗场面必须在战斗对象下方。
const Art := preload("res://scripts/adventure/carnival/scenery.gd")
## 舞台、转播和主观镜头共用音素编号。
const Cast := preload("res://scripts/adventure/carnival/performer.gd")
## 按镜头顺序存放的手绘底片。每一张都有不同的透视或下颌、衣褶和重心。
var _reel := {
	&"maskoff": load("res://assets/adventure/carnival/rush/maskoff.webp") as Texture2D,
	&"cheese": load("res://assets/adventure/carnival/rush/cheese.webp") as Texture2D,
	&"grimace": load("res://assets/adventure/carnival/rush/grimace.webp") as Texture2D,
	&"breakroom": load("res://assets/adventure/carnival/rush/breakroom.webp") as Texture2D,
	&"tantrum": load("res://assets/adventure/carnival/rush/tantrum.webp") as Texture2D,
	&"queasy": load("res://assets/adventure/carnival/rush/queasy.webp") as Texture2D,
	&"last_wink": load("res://assets/adventure/carnival/rush/last_wink.webp") as Texture2D,
	&"bleh": load("res://assets/adventure/carnival/rush/bleh.webp") as Texture2D,
	&"undertaker": load("res://assets/adventure/carnival/rush/undertaker.webp") as Texture2D,
	&"pulse": load("res://assets/adventure/carnival/rush/pulse.webp") as Texture2D,
	&"loophole": load("res://assets/adventure/carnival/rush/loophole.webp") as Texture2D,
	&"readout": load("res://assets/adventure/carnival/rush/readout.webp") as Texture2D,
	&"genuine": load("res://assets/adventure/carnival/rush/genuine.webp") as Texture2D,
	&"bride": load("res://assets/adventure/carnival/rush/fiancee.webp") as Texture2D,
	&"verdict": load("res://assets/adventure/carnival/rush/verdict.webp") as Texture2D,
	&"payday": load("res://assets/adventure/carnival/rush/payday.webp") as Texture2D,
	&"small": load("res://assets/adventure/carnival/rush/small.webp") as Texture2D,
	&"ma": load("res://assets/adventure/carnival/rush/ma.webp") as Texture2D,
	&"ohdear": load("res://assets/adventure/carnival/rush/ohdear.webp") as Texture2D,
	&"anchor": load("res://assets/adventure/carnival/rush/anchor.webp") as Texture2D,
	&"squall": load("res://assets/adventure/carnival/rush/squall.webp") as Texture2D,
	&"weeper": load("res://assets/adventure/carnival/rush/weeper.webp") as Texture2D,
	&"onion": load("res://assets/adventure/carnival/rush/onion.webp") as Texture2D,
	&"brim": load("res://assets/adventure/carnival/rush/brim.webp") as Texture2D,
	&"photo": load("res://assets/adventure/carnival/rush/toothpaste.webp") as Texture2D,
	&"loupe": load("res://assets/adventure/carnival/rush/loupe.webp") as Texture2D,
	&"howler": load("res://assets/adventure/carnival/rush/howler.webp") as Texture2D,
	&"seethe": load("res://assets/adventure/carnival/rush/seethe.webp") as Texture2D,
	&"check": load("res://assets/adventure/carnival/rush/check.webp") as Texture2D,
	&"quiet": load("res://assets/adventure/carnival/rush/quiet.webp") as Texture2D,
	&"gasp": load("res://assets/adventure/carnival/rush/gasp.webp") as Texture2D,
	&"vault": load("res://assets/adventure/carnival/rush/vault.webp") as Texture2D,
	&"fist": load("res://assets/adventure/carnival/rush/fist.webp") as Texture2D,
	&"impact": load("res://assets/adventure/carnival/rush/impact.webp") as Texture2D,
	&"sayit": load("res://assets/adventure/carnival/rush/sayit.webp") as Texture2D,
	&"yourturn": load("res://assets/adventure/carnival/rush/yourturn.webp") as Texture2D,
	&"deadmic": load("res://assets/adventure/carnival/rush/deadmic.webp") as Texture2D,
	&"peek": load("res://assets/adventure/carnival/rush/peekaboo.webp") as Texture2D,
	&"smile": load("res://assets/adventure/carnival/rush/dam.webp") as Texture2D,
	&"laugh": load("res://assets/adventure/carnival/rush/bites.webp") as Texture2D,
	&"pupil": load("res://assets/adventure/carnival/rush/ogler.webp") as Texture2D,
}
## 唇心、遮盖椭圆、角度、元音片尺寸与瞳心。椭圆次轴为负时用大幅矢量嘴，绝对值为受光组。
const REGISTER := {
	&"maskoff": [Vector4(775,764,106,-7),-1.0,364.0,Vector4(505,405,1032,405)],
	&"cheese": [Vector4.ZERO,0.0,0.0,Vector4(615,437,1077,437)],
	&"grimace": [Vector4.ZERO,0.0,0.0,Vector4(601,417,1072,417)],
	&"breakroom": [Vector4(835,523,47,-5),-9.6,210.0,Vector4(711,411,906,391)],
	&"tantrum": [Vector4(949,725,124,-7),-16.5,483.0,Vector4(700,557,1058,439)],
	&"undertaker": [Vector4(924,579,85,-6),-9.1,301.0,Vector4.ZERO],
	&"queasy": [Vector4(954,656,81,-8),-11.0,190.0,Vector4(743,472,1043,410)],
	&"bleh": [Vector4(880,638,137,-9),-6.2,496.0,Vector4(1078,409,1078,409)],
	&"pulse": [Vector4(1078,630,57,-5),-6.5,231.0,Vector4(871,411,1206,389)],
	&"loophole": [Vector4(857,769,124,-6),-0.2,356.0,Vector4(637,478,1104,478)],
	&"readout": [Vector4(838,582,50,-5),0.0,206.0,Vector4(690,387,997,387)],
	&"genuine": [Vector4(950,540,70,-6),-15.0,273.0,Vector4(723,382,1017,302)],
	&"bride": [Vector4(882,675,131,-6),-1.8,399.0,Vector4(640,441,1081,428)],
	&"verdict": [Vector4(872,668,127,-6),-3.6,405.0,Vector4(637,440,1074,423)],
	&"payday": [Vector4(946,703,145,-6),-16.0,429.0,Vector4(531,434,1102,419)],
	&"small": [Vector4(882,752,57,-5),0.0,251.0,Vector4(688,426,1076,457)],
	&"ma": [Vector4(800,732,93,-6),12.6,328.0,Vector4(612,432,1005,550)],
	&"ohdear": [Vector4(852,691,107,-6),4.1,371.0,Vector4(639,440,1007,478)],
	&"anchor": [Vector4(881,530,58,-5),1.5,215.0,Vector4(703,330,1041,365)],
	&"weeper": [Vector4(859,697,111,-5),0.0,392.0,Vector4(646,404,1115,454)],
	&"onion": [Vector4.ZERO,0.0,0.0,Vector4(579,401,928,445)],
	&"brim": [Vector4(892,655,108,-4),-8.9,486.0,Vector4(679,440,1035,408)],
	&"howler": [Vector4.ZERO,0.0,0.0,Vector4(671,426,1045,429)],
	&"check": [Vector4(887,695,49,20),-6.0,266.0,Vector4(685,455,1025,429)],
	&"quiet": [Vector4(870,633,78,22),-3.0,332.0,Vector4.ZERO],
	&"gasp": [Vector4(878,574,137,-3),-14.7,489.0,Vector4.ZERO],
	&"deadmic": [Vector4(1169,706,38,13),-3.0,203.0,Vector4.ZERO],
	&"sayit": [Vector4(1181,624,139,-2),-14.3,490.0,Vector4(953,454,1306,388)],
	&"peek": [Vector4(844,635,188,-1),-0.9,496.0,Vector4(646,449,1041,447)],
}
## 让当事人的倒影只在上层片门里出现。
const Film := preload("res://scripts/adventure/carnival/instant_replay.gd")
## 仅在换片时传底图和定位，连拍只改取景、表情、灯光。
var _cel: StringName
## 共用曲面投影着色器，实例不共享光学参数。
var _lens: ShaderMaterial
## 截取上舞台时，不能露出一整张胶片。
var _on_stage := false
## 切换原画时也能沿用连续的视线。
var look := Vector2.ZERO
## 镜头切给观众时沿用舞台用过的群演底片。
var _portraits := load("res://assets/adventure/carnival/house/bills.webp") as Texture2D

## [param live] 在台口的演出不接管 HUD，裁口以外全部透出正常的舞台和演员。
func _init(live := false) -> void:
	_on_stage = live
	var port := Rect2(0,52,1600,322) if live else Rect2(-2,-2,1604,904) # 片门离台口下沿还有一道灯带。
	_lens = Art.gel(self,preload("res://scripts/adventure/carnival/negative.gdshader"),port)
	_lens.set_shader_parameter(&"vowel_atlas",Cast.LIPS)
	_lens.set_shader_parameter(&"blade",1.0 if live else 0.0)
	_lens.set_shader_parameter(&"seam",0.71)
	hide()

## 把当前侧片的状态退回空机。保留上一张底片在材质上，减少重复上传。
func clear() -> void:
	if visible:
		hide()
	look = Vector2.ZERO

## 对焦到 [param key] 对应的原画上。[param center] 取归一化像点，[param glass] 为倍率、旋角和畸变。
## [param vowel] 编号为零或没有口型登记时保留原稿。[param frame] 是镜头当前的曝光格。
func expose(key: StringName, center: Vector2, glass: Vector3, vowel: int, frame: int) -> void:
	if key!=_cel:
		_cel = key
		var cel: Texture2D = _reel[key] # 当前镜头独立原画。
		_lens.set_shader_parameter(&"raw_cel",cel)
		_lens.set_shader_parameter(&"pinch",key==&"small")
		if key==&"small":
			_lens.set_shader_parameter(&"portraits",_portraits)
		_lens.set_shader_parameter(&"dizzy",float(key==&"squall"))
		_lens.set_shader_parameter(&"gate",Vector2(size.y/size.x,1.0/cel.get_size().aspect()))
		_lens.set_shader_parameter(&"irises",REGISTER[key][3] if REGISTER.has(key) else Vector4.ZERO)
	var mouth := Vector4.ZERO # 未配唇线的冲击帧不叠片。
	if key in [&"howler",&"cheese",&"grimace"]:
		vowel = 0
	if key==&"gasp":
		vowel = 7 if vowel==0 or vowel==6 else (0 if vowel==1 else vowel)
	if vowel>0 and REGISTER.has(key):
		var entry: Array = REGISTER[key] # 原画自身的嘴和下颏。
		var angle := deg_to_rad(entry[1]) # 脸的斜角在摄影机反打前应用。
		mouth = Vector4(cos(angle),sin(angle),entry[2],float(vowel))
		_lens.set_shader_parameter(&"lip",entry[0])
	_lens.set_shader_parameter(&"articulation",mouth)
	_lens.set_shader_parameter(&"looking",look)
	_lens.set_shader_parameter(&"origin",center)
	_lens.set_shader_parameter(&"optics",glass)
	_lens.set_shader_parameter(&"tick",float(frame))
	_lens.set_shader_parameter(&"slats",1.0)
	_lens.set_shader_parameter(&"sparkle",0.0)
	_lens.set_shader_parameter(&"streak",0.0)
	_lens.set_shader_parameter(&"ink",0.0)
	_lens.set_shader_parameter(&"rush",0.0)
	_lens.set_shader_parameter(&"lens_center",Vector3.ZERO)
	_lens.set_shader_parameter(&"broadcast",Vector2.ZERO)
	show()

## [param film] 只传入当局画面。[param point] 的前两位为原画眼珠中心，第三位为反射半径，均用原画像素。
func mirror(film: Film, point: Vector3) -> void:
	if not _on_stage or not film.ready_to_air():
		return
	film.project(0,_lens)
	_lens.set_shader_parameter(&"lens_center",point)
	_lens.set_shader_parameter(&"tape",film.stock.get_texture())

## [param aperture] 从零到一表示木缝的打开程度。[param angle] 是两侧高度差，[param shine] 是眼神光。
func lid(aperture: float, angle: float, shine: float) -> void:
	_lens.set_shader_parameter(&"slats",aperture)
	_lens.set_shader_parameter(&"slip",angle)
	_lens.set_shader_parameter(&"sparkle",shine)

## [param drive] 沿向心线带动印刷射线，[param drag] 控制拖尾，[param print_hold] 用于抽走光影只留朱墨的冲击格。
func burst(drive: float, drag: float, print_hold := 0.0) -> void:
	_lens.set_shader_parameter(&"rush",drive)
	_lens.set_shader_parameter(&"streak",drag)
	_lens.set_shader_parameter(&"ink",print_hold)

## [param side] 给出台口开槽方向，[param extent] 是槽宽占舞台总宽的比例。过场不接受局部裁口。
func panel(side: float, extent: float) -> void:
	if _on_stage:
		_lens.set_shader_parameter(&"blade",side)
		_lens.set_shader_parameter(&"seam",extent*0.5)

## [param strength] 控制后台偷播的色散和线条。[param collapse] 关机时让电子束缩成一条细线。
func broadcast(strength: float, collapse := 0.0) -> void:
	_lens.set_shader_parameter(&"broadcast",Vector2(strength,collapse))
