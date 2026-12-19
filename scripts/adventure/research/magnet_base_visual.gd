## 附着磁极基座。漆面跟随本株转数，银色磁极与原能量灯继续使用原版颜色。
extends Node2D

## 磁铁与附着基座共用同档漆面色标。
const PromotionArt = preload("res://scripts/adventure/plant_art/adventure_magnet_shroom_promotion_art.gd")
## 原生基座漆面的底边、主色和亮边。
const ORIGINAL_ENAMEL: Array[Color] = [Color("762d39"), Color("c34950"), Color("ff8b73")]
## 基座的转数。落点虚影复制到其他行时也保留该颜色。
@export_storage var promotion_rank: int = 0
var _plant:Plant000Base
var _component:Node
var _phase:float=0.0
var _pulse:float=0.0

func configure(plant:Plant000Base,component:Node)->void:
	_plant=plant
	_component=component
	var profile: PlantSpawnProfile = plant.plant_spawn_profile # 绑定时读取本株的冻结卡片。
	promotion_rank = profile.promotion_tier() if profile != null else 0
	set_process(true)

func _ready()->void:
	set_process(is_instance_valid(_plant))
	queue_redraw()

func _process(delta:float)->void:
	if not is_instance_valid(_plant) or not is_instance_valid(_component):
		set_process(false)
		return
	var pulse:float=move_toward(_pulse,1.0 if _component.is_attack_cd and not _plant.is_sleeping else 0.0,delta*5.0)
	if pulse>0.0 or pulse!=_pulse:
		_phase+=delta*4.0
		_pulse=pulse
		queue_redraw()

## 椭圆构造实际低矮透视座面，不替换上层植物。
func _oval(center:Vector2,radii:Vector2,color:Color)->void:
	var points:=PackedVector2Array()
	for i:int in range(36):
		points.append(center+Vector2.from_angle(TAU*float(i)/36.0)*radii)
	draw_colored_polygon(points,color)

func _ring(start:float,finish:float,outer:Vector2,inner:Vector2,offset:Vector2,color:Color)->void:
	var points:=PackedVector2Array()
	for i:int in range(19):
		var angle:float=lerpf(start,finish,float(i)/18.0)
		points.append(offset+Vector2.from_angle(angle)*outer)
	for i:int in range(18,-1,-1):
		var angle:float=lerpf(start,finish,float(i)/18.0)
		points.append(offset+Vector2.from_angle(angle)*inner)
	draw_colored_polygon(points,color)

func _draw()->void:
	# 左右磁极中，只有漆面侧跟随转数。
	var enamel: Array = PromotionArt.PALETTES[promotion_rank - 1] \
		if promotion_rank > 0 and promotion_rank <= PromotionArt.PALETTES.size() else ORIGINAL_ENAMEL
	var center:=Vector2(0,-3)
	_oval(Vector2(0,3),Vector2(35,12),Color(0.10,0.07,0.12,0.42))
	_oval(center+Vector2(0,7),Vector2(33,13),Color("#291f31"))
	_oval(center+Vector2(0,4),Vector2(32,12),Color("#504859"))
	_oval(center,Vector2(33,13),Color("#292232"))
	_oval(center,Vector2(29,10),Color("#756f84"))
	_oval(center+Vector2(0,-1),Vector2(23,7),Color("#43304f"))
	for side:int in range(2):
		var start:float=PI*float(side)-PI*0.5 # 两个磁极沿左右分区，南瓜不遮掉另一颜色。
		var dark: Color = enamel[0] if side == 0 else Color("#4c596d") # 漆面下沿及银色磁极的阴影。
		var metal: Color = enamel[1] if side == 0 else Color("#b0bac5") # 磁极主面漆色。
		var bright: Color = enamel[2] if side == 0 else Color("#eef3e3") # 两侧磁极迎光薄边。
		_ring(start+0.06,start+PI-0.06,Vector2(33,13),Vector2(23,7),center+Vector2(0,4),dark)
		_ring(start+0.06,start+PI-0.06,Vector2(33,13),Vector2(23,7),center,metal)
		_ring(start+0.16,start+PI-0.16,Vector2(32,12),Vector2(29,10),center,bright)
	for x:float in [-25.0,25.0]:
		_oval(center+Vector2(x,0),Vector2(3.7,2.6),Color("#282332"))
		_oval(center+Vector2(x,-0.6),Vector2(2.2,1.5),Color("#e0d6b2"))
	var glow:float=0.24+0.76*_pulse*(0.65+0.35*sin(_phase)) # 前缘呼吸灯与消化一致。
	for side:float in [-1.0,1.0]: # 两侧凸出的金属磁极，不在植物腹部绘制。
		var x:float=side*25.0
		var pole:=PackedVector2Array([center+Vector2(x-5,4),center+Vector2(x+5,4),
			center+Vector2(x+4,11),center+Vector2(x-4,11)])
		draw_colored_polygon(pole,Color("#22212e"))
		draw_line(center+Vector2(x-3,6),center+Vector2(x+3,6),Color(0.70,0.94,1.0,glow),2.0,true)
		draw_line(center+Vector2(x-3,9),center+Vector2(x+3,9),Color(0.28,0.65,0.89,glow*0.68),1.0,true)
