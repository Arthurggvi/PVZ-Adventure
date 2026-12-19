## 飞刀穿过布景后的钉痕。效果随机落在刀上，格子已空也给下一株看得见的警告。
extends RefCounted

## 镁光失焦和摄影师共享同一个攻击封锁来源，叠加时延长，结束不影响产出。
const Glare := preload("res://scripts/character/zombie/carnival/dazzle.gd")
## 与飞刀节目同一把红心道具。
const Art := preload("res://scripts/adventure/carnival/scenery.gd")
## 蔚蓝六瓣冰花、薄荷色双折线、琥珀色快门。
const INK := [Color("84daff"),Color("67efd3"),Color("ffbe45")]

## 一把已经打过伤害的飞刀。单株在同一把刀上只登记一次。
class Pin:
	## 棋盘真实地址。
	var address: Vector2i
	## 飞刀立住的脚点。
	var foot: Vector2
	## 出手时翻出的花色。
	var suit: int
	## 落地后经过的战斗秒。
	var age := 0.0
	## 可影响补种的余留时长。战斗秒。
	var life: float
	## 每把刀单独记载接触过的植物。
	var touched: Dictionary[int,bool] = {}

## 暂时留在实战格子上面的图案。
var live: Array[Pin] = []
## 使用本场道具，绘制时不再查找纹理或向脚本常量挂图。
var _scenery := Art.new()

## 落点 [param cell] 上的幸存者和补种都认这张花色 [param suit]；[param red] 延长格上留存，不改控制免疫。
func nail(cell: PlantCell, suit: int, red: bool) -> void:
	var pin := Pin.new() # 落刀的伤害已结算，不把后种的植物再杀一次。
	pin.address = cell.row_col
	pin.foot = cell.get_spawn_global_position()-Vector2(9,7)
	pin.suit = suit
	pin.life = 4.2 if red else 3.0
	live.append(pin)
	_apply(pin,cell)

## [param delta] 按战斗秒，已退场的地块不再触发。只有还留着钉子的地址才访问 [param game]。
func advance(game: MainGameManager, delta: float) -> void:
	for i: int in range(live.size()-1,-1,-1): # 正在拔去的刀可原位回收。
		var pin := live[i] # 本把刀的剩余有效期独立。
		var cell := game.board.cell_at(pin.address) # 占位可能已经更换。
		pin.age += delta
		if pin.age>=pin.life or cell==null:
			live.remove_at(i)
		else:
			_apply(pin,cell)

## [param cell] 每层使用独立控制资格，记录在 [param pin]；免控的植物不在之后被同一把刀补罚。
func _apply(pin: Pin, cell: PlantCell) -> void:
	for plant: Plant000Base in cell.living_plants(true): # 只影响实际存活者。
		if not plant.combat_target_active() or pin.touched.has(plant.get_instance_id()):
			continue
		pin.touched[plant.get_instance_id()] = true
		if not plant.can_receive_control_effects():
			continue
		match pin.suit:
			0: plant.apply_ice_freeze_control(1.9,0.78)
			1: plant.be_ice_decelerate(5.0)
			2: Glare.expose(plant,3.5)

## 在 [param canvas] 画小号钉痕。临近失效时缩小，保留主角和植物头部。
func paint(canvas: Node2D) -> void:
	for pin: Pin in live: # 色标与形标并存，换场红光下也能分辨。
		var u := smoothstep(0.0,0.31,pin.life-pin.age) # 拔刀时收掉光影。
		var at := pin.foot # 触点与刀尖对齐。
		var jump := 0.12*exp(-pin.age*14.0)*cos(pin.age*92.0) # 首次碰地时的小幅颤动。
		var color: Color = INK[pin.suit] # 对应花色的光。
		Art.oval(canvas,at,Vector2(20*u,5*u),Art.INK)
		_scenery.prop(canvas,3,at+Vector2(9,-18)*u,42*u,0.48+jump)
		var center := at+Vector2(19,-32)*u # 不挡住受击者的表情。
		canvas.draw_circle(center,11.8*u,Art.INK,true,-1.0,true)
		canvas.draw_arc(center,10.3*u,0,TAU,20,color,1.35*u,true)
		match pin.suit:
			0:
				for j: int in 3: # 雪花。
					var ray := Vector2.UP.rotated(PI*j/3.0)*7*u # 每条都是对穿的线。
					canvas.draw_line(center-ray,center+ray,color,2*u,true)
			1:
				for h: int in [-2,2]: # 两道向下的减速折线。
					canvas.draw_polyline(PackedVector2Array([center+Vector2(-5,h-2)*u,center+Vector2(0,h+2)*u,
						center+Vector2(5,h-2)*u]),color,2*u,true)
			2:
				Art.gleam(canvas,center,8.9*u,color)
