## 漂移轮迹、贴地阴影与颗粒反馈。固定数组预算，全部程序绘制，不创建粒子节点/纹理/离屏视口。
extends Node2D

const MAX_DUST: int = 40
const MAX_SPARKS: int = 36
const MAX_TRACK: int = 36
const MAX_IMPACTS: int = 6
var _dust: Array[Dictionary] = []
var _sparks: Array[Dictionary] = []
var _track: Array[Dictionary] = []
var _impacts: Array[Dictionary] = []
var _rng: RandomNumberGenerator
var _ground: Vector2
var _height: float
var _visible_chair: bool = true
var _lift: float = 0.0
var _roll: float = 0.0
var _distance: float = 0.0
var _last: Vector2
var _clock: float = 0.0
var _speed: float=0.0

func _init(height: float, random: RandomNumberGenerator, start: Vector2) -> void:
	_height = height
	_rng = random
	_ground = start
	_last = start

## [param now] 是同一真实战斗时钟；轮迹固定留在世界空间，而非贴着人物一起平移。
func advance(now: float, at: Vector2, speed: float, lift: float, roll: float, visible_chair: bool, drift: bool) -> void:
	_clock = now
	_speed=speed
	_ground = at
	_lift = lift
	_roll = roll
	_visible_chair = visible_chair
	var travel: float = at.distance_to(_last)
	_distance += minf(travel, 60.0)
	_last = at
	if visible_chair and drift and _distance >= 12.0:
		_distance = fmod(_distance, 12.0)
		_emit_wheels(at, speed)
	_prune(_dust)
	_prune(_sparks)
	_prune(_track)
	_prune(_impacts)
	queue_redraw()

func _prune(items: Array[Dictionary]) -> void:
	for i: int in range(items.size()-1,-1,-1):
		if _clock-float(items[i].born) >= float(items[i].life):
			items.remove_at(i)

func _append(items: Array[Dictionary], entry: Dictionary, budget: int) -> void:
	if items.size() >= budget: items.pop_front()
	items.append(entry)

func _emit_wheels(at: Vector2, speed: float) -> void:
	var rate: float = clampf(absf(speed)/450.0,0.15,1.25)
	var wheel: Vector2 = at+Vector2(-_height*0.15, -1.0)
	_append(_track, {"p": wheel, "born": _clock, "life": 1.05}, MAX_TRACK)
	var radius: float = _rng.randf_range(7.0,13.5)*rate
	_append(_dust, {"p": wheel+Vector2(_rng.randf_range(-5,5),_rng.randf_range(-3,4)),
		"v": Vector2(_rng.randf_range(-115,-40)*rate,_rng.randf_range(-56,-19)),
		"r":radius, "born":_clock,"life":_rng.randf_range(0.45,0.8), "tint":_rng.randf()},MAX_DUST)
	if rate>0.35 and _rng.randf()<0.65:
		_emit_spark(wheel,Vector2(_rng.randf_range(-200,-65),_rng.randf_range(-90,-25)),0.31,false)

## [param at] 为真实接触点，爆散的星火、碰撞线与反冲共用同一次事件。
func impact(at: Vector2, now: float) -> void:
	_clock = now
	_append(_impacts, {"p":at,"born":now,"life":0.36},MAX_IMPACTS)
	for _i: int in range(10):
		_emit_spark(at,Vector2(_rng.randf_range(70,310),_rng.randf_range(-205,130)),_rng.randf_range(0.24,0.44),true)
	for _i: int in range(3):
		_append(_dust, {"p":at+Vector2(0,23), "v":Vector2(_rng.randf_range(25,90),_rng.randf_range(-50,-15)),
			"r":_rng.randf_range(7,13),"born":now,"life":0.50,"tint":_rng.randf()},MAX_DUST)
	queue_redraw()

## 起步的一次性轮胎碎屑与烟团；复用同一固定数组。
func launch_burst(at: Vector2, now: float) -> void:
	_clock = now
	for _i: int in range(10):
		var wheel: Vector2 = at+Vector2(_rng.randf_range(-22,6),_rng.randf_range(-3,6))
		_append(_dust,{"p":wheel,"v":Vector2(_rng.randf_range(-140,-34),_rng.randf_range(-60,-14)),
			"r":_rng.randf_range(8,15),"born":now,"life":_rng.randf_range(0.42,0.82),"tint":_rng.randf()},MAX_DUST)
		_emit_spark(wheel,Vector2(_rng.randf_range(-220,-95),_rng.randf_range(-88,-22)),0.32,false)

func _emit_spark(at: Vector2, speed: Vector2, life: float, hit: bool) -> void:
	_append(_sparks,{"p":at,"v":speed,"born":_clock,"life":life,"hit":hit},MAX_SPARKS)

func _draw() -> void:
	_draw_tracks()
	if _visible_chair:
		_draw_shadow()
		_draw_wake()
	_draw_dust()
	_draw_sparks()
	_draw_impacts()

## 高速才出现贴地透视拖痕，随实际行进方向变化，转弯/停车时自动消隐。
func _draw_wake() -> void:
	var power: float=clampf((absf(_speed)-240.0)/480.0,0.0,1.0)
	if power<=0.0: return
	var sign_x: float=signf(_speed)
	for i: int in range(5):
		var at: Vector2=_ground+Vector2(-sign_x*(31+float(i%3)*12),-18-float(i)*8)
		var length: float=(27+float(i%4)*16)*power
		var tip: Vector2=at-Vector2(sign_x*length,0)
		draw_colored_polygon(PackedVector2Array([at+Vector2(0,-1.5),at+Vector2(0,1.5),tip]),Color(0.98,0.95,0.83,0.45*power))

func _draw_tracks() -> void:
	for i: int in range(1,_track.size()):
		var a: Dictionary = _track[i-1]
		var b: Dictionary = _track[i]
		var alpha: float = 0.48*(1.0-clampf((_clock-float(a.born))/float(a.life),0.0,1.0))
		if a.p.distance_to(b.p)>72.0 or float(b.born)-float(a.born)>0.19: continue
		for offset: Vector2 in [Vector2(-7,3),Vector2(7,-3)]:
			draw_line(a.p+offset,b.p+offset,Color(0.13,0.12,0.12,alpha),3.6,true)
			draw_line(a.p+offset+Vector2(0,2),b.p+offset+Vector2(0,2),Color(0.80,0.75,0.64,alpha*0.35),1.0,true)

func _draw_shadow() -> void:
	var width: float = _height*0.29
	var fade: float = 1.0-clampf(_lift/55.0,0.0,0.65)
	draw_set_transform(_ground+Vector2(3,2),_roll*0.12,Vector2(1,0.23))
	for i: int in range(4):
		draw_circle(Vector2.ZERO,width*(1.15-float(i)*0.16),Color(0.035,0.055,0.043,0.085*fade),true,-1.0,true)
	draw_set_transform(Vector2.ZERO)

func _draw_dust() -> void:
	for item: Dictionary in _dust:
		var age: float = maxf(0.0,_clock-float(item.born))
		var u: float = clampf(age/float(item.life),0.0,1.0)
		var p: Vector2 = item.p+item.v*age+Vector2(0,18*age*age)
		var r: float = float(item.r)*(0.7+u*1.65)
		var opacity: float = (1.0-u)*(1.0-u)*0.54
		var color: Color = Color(0.73,0.65,0.52,opacity).lerp(Color(0.84,0.85,0.77,opacity),float(item.tint))
		draw_circle(p+Vector2(-r*0.27,r*0.12),r*0.83,color,true,-1.0,true)
		draw_circle(p+Vector2(r*0.28,-r*0.10),r*0.65,Color(color.r*1.07,color.g*1.05,color.b*1.04,opacity*0.82),true,-1.0,true)
		draw_circle(p-Vector2(r*0.1,r*0.28),r*0.62,Color(color.r,color.g,color.b,opacity*0.50),true,-1.0,true)

func _draw_sparks() -> void:
	for item: Dictionary in _sparks:
		var age: float = maxf(0.0,_clock-float(item.born))
		var u: float = clampf(age/float(item.life),0.0,1.0)
		var p: Vector2 = item.p+item.v*age+Vector2(0,220*age*age)
		var velocity: Vector2 = item.v+Vector2(0,440*age)
		var trail: Vector2 = velocity.normalized()*lerpf(13.0,2.0,u)
		var alpha: float = (1.0-u)*(1.0-u)
		var color: Color = Color(1.0,0.74,0.38,alpha) if item.hit else Color(0.93,0.85,0.65,alpha*0.8)
		draw_line(p-trail,p,color,2.0*(1.0-u)+0.5,true)
		draw_line(p-trail*0.46,p,Color(1,0.98,0.84,alpha),1.0,true)

func _draw_impacts() -> void:
	for item: Dictionary in _impacts:
		var age: float = maxf(0.0,_clock-float(item.born))
		var u: float = clampf(age/float(item.life),0.0,1.0)
		var alpha: float = (1.0-u)*(1.0-u)
		var center: Vector2 = item.p+Vector2(8*u,0)
		for i: int in range(6):
			var angle: float = -1.0+float(i)*0.42
			var direction := Vector2.RIGHT.rotated(angle)
			var normal := direction.orthogonal()
			var distance: float = 8.0+42.0*u
			var root: Vector2 = center+direction*distance
			var length: float = (23.0+float(i%3)*10.0)*(1.0-u)+9.0
			var vertices := PackedVector2Array([root-normal*3.0,root+direction*length,root+normal*3.0])
			draw_colored_polygon(vertices,Color(1.0,0.89,0.61,alpha))
		if u<0.34:
			var r: float = 6.0+12.0*u
			draw_circle(center,r,Color(1.0,0.97,0.83,alpha*0.62),true,-1.0,true)
