## 原先的提示牌藏进台口。整座剧场和她共用一副会打拍子、会咬人的假牙。
extends ColorRect

## 胶片、咬合与红漆的同一副遮罩。
var _foil := ShaderMaterial.new()
## 从灯带到完全咧开的位置。
var _travel := 0.0
## 笑场时抬起两侧，冷场时两角垮下。按秒滑行，字幕和说话速度不改变形变速度。
var _wilt := 0.0
## 张嘴经过的秒数。第一拍落下时敲出可听见的磕牙声。
var _age := 0.0
## 接下来这次闭口还没发过声。
var _armed := false
## 在同一演出帧送去音响台，跳过整场时不补发。
signal bite

## 在木纹与主舞台的交界处固定转轴，保证战斗层始终盖在牙齿前面。
func _init() -> void:
	position = Vector2(140,237)
	size = Vector2(1320,164)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_foil.shader = preload("res://scripts/adventure/carnival/bezel.gdshader")
	material = _foil
	hide()

## 跳过节目或切幕时直接收回。
func close() -> void:
	_wilt = 0.0
	_travel = 0.0
	_age = 0.0
	_armed = false
	hide()

## [param dt] 为演出步长，[param clock] 是灯控时钟。[param grin] 发起翻板，
## [param late] 取夜场冷光，[param vowel] 给两侧咬肌对应的张幅。
## [param collapse] 让机关与她的嘴角同步垮下。
func advance(dt: float, clock: float, grin: bool, late: bool, vowel: int, collapse: bool) -> void:
	if not grin and _travel<=0:
		return
	if grin and _age==0.0:
		_armed = true
	_wilt = move_toward(_wilt,float(collapse),dt*(5.8 if collapse else 4.2))
	_age = _age+dt if grin else 0.0
	_travel = move_toward(_travel,1.0 if grin else 0.0,dt*(6.8 if grin else 8.5))
	visible = _travel>0.0
	var frame := floori(_age*24) # 预备张大后在第六格咬住。
	var gap := 0.0 # 牙冠之间的缝。
	if frame<5:
		gap = 1.0
	elif frame>=9:
		gap = 0.48 if vowel in [1,4,6,7,12,14] else [0.04,0.11,0.31,0.07][(frame>>1)%4]
	if frame>=5 and _armed:
		_armed = false
		bite.emit()
	var shake := 0.0 if frame<5 or frame>=11 else sin(_age*103.0)*float(11-frame)*0.51 # 阻尼止挡。
	_foil.set_shader_parameter(&"glum",_wilt)
	_foil.set_shader_parameter(&"jaw",gap*(1.0-_wilt))
	_foil.set_shader_parameter(&"show",_travel)
	_foil.set_shader_parameter(&"shiver",shake)
	_foil.set_shader_parameter(&"night",float(late))
	_foil.set_shader_parameter(&"second",clock)
