## 三段示意共用天梯原生图标与真实商品贴图；只画表现，不接触资产。
extends Control
const Chrome = preload("res://scripts/ladder/ui/ladder_panel_skin.gd")
const CRYSTAL = preload("res://assets/adventure/ui/items/materials/character_crystals/deepseek_whale.png")
const POT = preload("res://assets/adventure/ui/items/consumables/seedling_pot.png")
const COIN = preload("res://assets/adventure/ui/player/icons/coin_badge.png")
const GOODS: Array[Texture2D] = [CRYSTAL, POT, COIN]
var beat: int = 0
var points: int = 100
var face: Font
var progress: float = 1.0:
	set(value):
		progress = value
		queue_redraw()

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func present(index: int, reward: int, digits: Font) -> void:
	beat = index
	points = reward
	face = digits
	queue_redraw()

func _draw() -> void:
	match beat:
		0: _attempts()
		1: _victory()
		2: _exchange()

## 三枚挑战标记依次点亮，最后共同稳定；不是修改实际剩余次数。
func _attempts() -> void:
	for i: int in range(LadderCheckpoint.DAILY_LIMIT):
		var t: float = smoothstep(0.05 + i * 0.13, 0.40 + i * 0.13, progress)
		var c := Vector2(106 + i * 74, 44 - 7 * sin(t * PI))
		var p := PackedVector2Array([c+Vector2(0,-23),c+Vector2(18,0),c+Vector2(0,23),c+Vector2(-18,0)])
		draw_circle(c, 34, Color(Chrome.MINT, 0.07 * t), true, -1, true)
		draw_colored_polygon(p, Color("243e3b").lerp(Chrome.MINT.darkened(0.25),t))
		p.append(p[0])
		draw_polyline(p, Color(Chrome.MINT, 0.38+0.62*t),1.8,true)
		draw_line(c+Vector2(0,-16), c+Vector2(-12,0), Color(Chrome.CREAM,0.4*t),1.4,true)
		if t > 0.0 and t < 1.0:
			_sparks(c,t,Chrome.MINT,4)
	# 极简时间刻度，三枚始终完整展示。
	draw_line(Vector2(106,77),Vector2(254,77),Color(Chrome.STEEL,0.70),1.0,true)
	for i: int in range(3):
		draw_circle(Vector2(106+74*i,77),2.0,Chrome.MINT,true,-1,true)

## 奖杯至积分的示意；数值读取当前真实通关报价，绝不伪造余额。
func _victory() -> void:
	var reveal: float = smoothstep(0.02,0.30,progress)
	var a := Vector2(76,45)
	var b := Vector2(215,45)
	Chrome.icon(self,&"cup",a-Vector2.ONE*28,56,Color(Chrome.GOLD,reveal))
	Chrome.icon(self,&"cleared",a+Vector2(18,8),22,Color(Chrome.MINT,reveal))
	_arrow(Vector2(128,45),Vector2(170,45),progress)
	var arrived: float = smoothstep(0.43,0.86,progress)
	for i: int in range(3):
		var t: float = smoothstep(0.14+i*0.09,0.60+i*0.09,progress)
		if t>0.0 and t<1.0:
			var p: Vector2 = a.lerp(b,t)+Vector2(0,-22*sin(PI*t))
			Chrome.icon(self,&"gem",p-Vector2.ONE*8,16,Color(Chrome.GOLD,sin(PI*t)))
	draw_circle(b,31,Color(Chrome.GOLD,0.09*arrived),true,-1,true)
	Chrome.icon(self,&"gem",b-Vector2.ONE*24,48,Color(Chrome.GOLD,0.32+0.68*arrived))
	if face!=null:
		draw_string(face,Vector2(246,55),"+%d"%roundi(points*arrived),HORIZONTAL_ALIGNMENT_LEFT,-1,29,Color(Chrome.CREAM,0.5+0.5*arrived))
	if arrived>0.0 and arrived<1.0:
		_sparks(b,arrived,Chrome.GOLD,5)

## 积分到三个原生商品的兑换关系；不展示或修改任何购买数。
func _exchange() -> void:
	var src := Vector2(59,44)
	draw_circle(src,34,Color(Chrome.GOLD,0.09),true,-1,true)
	Chrome.icon(self,&"gem",src-Vector2.ONE*27,54,Chrome.GOLD)
	_arrow(Vector2(102,44),Vector2(143,44),progress)
	for i: int in range(GOODS.size()):
		var t: float = smoothstep(0.22+i*0.1,0.58+i*0.1,progress)
		var c := Vector2(183+i*65,44-8*sin(PI*t))
		var s: float = lerpf(39,53,t)
		draw_circle(c,29,Color(Chrome.GOLD,0.07*t),true,-1,true)
		draw_texture_rect(GOODS[i],Rect2(c-Vector2.ONE*s/2.0,Vector2.ONE*s),false,Color(1,1,1,0.20+0.80*t))
		if t>0.0 and t<1.0:
			_sparks(c,t,Chrome.GOLD,3)

func _arrow(a: Vector2,b: Vector2,t: float) -> void:
	var v: float = smoothstep(0.10,0.38,t)
	var p: Vector2 = a.lerp(b,v)
	draw_line(a,p,Color(Chrome.GOLD,0.8*v),1.8,true)
	draw_polyline(PackedVector2Array([p+Vector2(-7,-6),p,p+Vector2(-7,6)]),Color(Chrome.GOLD,0.8*v),1.8,true)

## 稀疏、短命、确定性的折光线；不生成每帧对象或常驻粒子。
func _sparks(center: Vector2,t: float,ink: Color,count: int) -> void:
	for i: int in range(count):
		var ray: Vector2 = Vector2.RIGHT.rotated(-PI*0.8+float(i)*TAU/count)
		var at: Vector2 = center + ray*(27+18*t)
		draw_line(at,at+ray*5,Color(ink,0.65*sin(PI*t)),1.3,true)
