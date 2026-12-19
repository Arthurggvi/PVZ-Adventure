## 人间大炮的车厢。齿轮、回弹、炸开的纸星都在本层绘制，落点由真实投送计划接管。
extends Node2D

## 车身、瘪嘴、轮子与纸星。
const INK_PATH := "res://assets/adventure/carnival/rush/fanfare.webp"
## 车头喇叭口相对车轴的位置。
const MOUTH := Vector2(-37,-24)
## 停下时炮车相对碰撞点的位置。
const REST := Vector2(-17,-48)
## 车身与轮子同一画速。
var _barrel: Sprite2D
## 前后轮星形轮毂。
var _wheels: Array[Sprite2D] = []
## 发射后先扁再圆的爆花。
var _puff: Sprite2D
## 轮子随累计推行距离回转。
var _turn := 0.0
## 炮手手里松开车把的时间，负数为车体仍在。
var _spill := -1.0
## 上回发射到现在的动作秒数。
var _recoil := 1.0

## 取 [param index] 对应的切片，尺寸 [param size] 包含轮廓外留边，单位像素。
static func part(index: int, size: float) -> Sprite2D:
	var plate := Sprite2D.new() # 磁力蘑菇可单独带走整个车壳。
	plate.texture = load(INK_PATH) as Texture2D
	plate.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	plate.hframes = 4
	plate.frame = index
	plate.scale = Vector2.ONE*size/256.0
	return plate

## 车壳上的金色星轮顺着推行方向转。
func _ready() -> void:
	position = REST
	_barrel = part(0,113)
	add_child(_barrel)
	for x: float in [-19.5,21.8]: # 轮心在压低的金色围板下。
		var wheel := part(2,33) # 故障时两只轮子滚向相反方向。
		add_child(wheel)
		_wheels.append(wheel)
		wheel.position = Vector2(x,32.3)
	_puff = part(3,96)
	add_child(_puff)
	_puff.hide()
	set_process(false)

## 车口所在的世界位置用于实际释放小鬼。
func mouth() -> Vector2:
	return to_global(MOUTH)

## [param travel] 是累计推行距离，[param charge] 控制临发射时车厢膨胀。
## [param damaged] 在车体低于半血时切到瘪嘴造型。[param dt] 是炮手的动作时间。
func roll(travel: float, charge: float, damaged: bool, dt: float) -> void:
	_turn = -travel/15.2
	_barrel.frame = int(damaged)
	_recoil = minf(1.0,_recoil+dt)
	var hit := sin(PI*sqrt(minf(_recoil/.28,1.0))) # 后坐很快，回位较慢。
	var strain := charge*charge # 鼓起腮帮子的时间主要留到最后一小拍。
	position = REST+Vector2(16*hit,3*hit-3*strain)
	_barrel.position.y = -2*strain
	_barrel.scale = Vector2(1-.16*hit+.051*strain,1+.11*hit+.093*strain)*(113.0/256.0)
	_barrel.rotation = .082*hit-.04*strain+.027*sin(charge*51)*strain
	for wheel: Sprite2D in _wheels: # 车轮始终压在脚点。
		wheel.rotation = _turn+.77*hit
	_flourish()

## 发射沿先弹开一格星花。
func shoot() -> void:
	_recoil = 0.0
	_flourish()

## [param whole] 为真时整车被摘走，避免重复画一次解体。
func spill(whole: bool) -> void:
	if whole:
		hide()
		return
	# 车体没跟上炮手，整组留在原行。真实退出对局时由同场管理器接管释放。
	z_as_relative = false
	z_index = 244
	reparent(Global.main_game.zombie_manager,true)
	_spill = 0.0
	_barrel.frame = 1
	set_process(true)

## 只在轮子飞走的短时间里使用 [param delta]，车身不会跟随蹿起的炮手。
func _process(delta: float) -> void:
	_spill += delta
	_recoil += delta
	var t := minf(1,_spill/.48) # 车壳塌下，轮子横滚。
	_barrel.position.y = 26*t*t
	_barrel.rotation = .51*t
	_barrel.scale.y = .44*(1-.57*t)
	for i: int in 2: # 车身两侧相反的切线。
		var sign_x := -1 if i==0 else 1 # 两道高低不同的弧。
		_wheels[i].position = Vector2(sign_x*(21+58*t),32-(178+88*i)*t*(1-t))
		_wheels[i].rotation = _turn+sign_x*7*t
	_flourish()
	modulate.a = 1.0-smoothstep(.65,1,t)
	if t>=1.0:
		queue_free()

## 烟花团中心留给飞出来的小鬼。
func _flourish() -> void:
	_puff.visible = _recoil<.39
	if _puff.visible:
		var u := _recoil/.39 # 第一格扁，第二格炸开，消散时再飘远一点。
		_puff.position = MOUTH+Vector2(-15-u*34,-8-28*u)
		_puff.rotation = -.36*u
		_puff.scale = Vector2(.28,.17).lerp(Vector2(.47,.43),sqrt(u))
		_puff.modulate.a = 1.0-smoothstep(.28,1,u)
