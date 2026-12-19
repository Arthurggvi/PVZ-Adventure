## 地刺词条的原生关键帧表现。单株一张轻量画布，无粒子节点、贴图及常驻轮询。
extends Node2D

const PULSE_TIME: float = 0.34
const CRUSH_TIME: float = 0.42
var _rules: Dictionary
var _hp: HpComponentPlant
var _pulse_age: float = PULSE_TIME
var _crush_age: float = CRUSH_TIME
var _count: int = 0
var _will: Timer
var _points: PackedVector2Array = []

func configure(rules: Dictionary, hp: HpComponentPlant) -> void:
	_rules = rules
	_hp = hp
	z_index = 3
	process_mode = Node.PROCESS_MODE_PAUSABLE

func _ready() -> void:
	set_process(false)
	if _rules.has("spike_crown"):
		_hp.signal_hp_loss.connect(_on_hp_loss)

func _on_hp_loss(_hp_now: int, _drop: bool) -> void:
	queue_redraw()

## 一次真实范围命中只写入有限数量的接触点。
func pulse(count: int, points: PackedVector2Array) -> void:
	_count = mini(5,count)
	_points.clear()
	for point: Vector2 in points:
		if _points.size() >= 4:
			break
		_points.append(to_local(point))
	_pulse_age = 0.0
	set_process(true)
	queue_redraw()

func crush() -> void:
	if not _rules.has("spike_crown"):
		return
	_crush_age = 0.0
	set_process(true)
	queue_redraw()

func will(timer: Timer) -> void:
	_will = timer
	set_process(true)
	queue_redraw()

func _process(delta: float) -> void:
	_pulse_age = minf(PULSE_TIME,_pulse_age+delta)
	_crush_age = minf(CRUSH_TIME,_crush_age+delta)
	queue_redraw()
	if _pulse_age >= PULSE_TIME and _crush_age >= CRUSH_TIME and not is_instance_valid(_will):
		set_process(false)

func _draw() -> void:
	if not is_instance_valid(_hp) or _hp.is_death:
		return
	if _rules.has("spike_crown"):
		_draw_crown()
	if _pulse_age < PULSE_TIME:
		_draw_pulse()
	if is_instance_valid(_will):
		_draw_will()

## 冕的三个金属棘角跟随实际剩余血量；碰撞时沿地面向外反冲。
func _draw_crown() -> void:
	var retained: int = clampi(ceili(float(_hp.curr_hp)*2.5/maxi(1,_hp.max_hp)),1,3)
	var recoil: float = 1.0-_crush_age/CRUSH_TIME
	for i: int in range(3):
		var x: float = float(i-1)*19.0
		var root := Vector2(x,6.0)
		var tip := root+Vector2(x*0.12,-7.0-recoil*8.0)
		var active: bool = i<retained
		var color := Color("e7c36b") if active else Color(0.36,0.30,0.21,0.72)
		_blade(root,tip,4.0,Color("523b24"),color,1.0)
	if recoil>0.0:
		for side: float in [-1.0,1.0]:
			for i: int in range(3):
				var point := Vector2(side*(26.0+13.0*i+22.0*(1.0-recoil)),5.0-4.0*i)
				draw_line(point-Vector2(side*12.0,0),point,Color(1.0,0.78,0.40,recoil*0.75),2.0,true)

## 保留原始地刺动作，实体棘刺从植株边缘快速长出、回缩并留下细小碎屑。
func _draw_pulse() -> void:
	var t: float = _pulse_age/PULSE_TIME
	var rise: float = minf(1.0,t*6.0)*pow(1.0-t,0.60)
	var fade: float = pow(1.0-t,1.4)
	var icy: bool = _rules.has("spike_frost")
	var earth: bool = _rules.has("spike_earth")
	var thorn: bool = _rules.has("spike_thorn")
	var edge: Color = Color("a9e07b")
	var dark: Color = Color("284b2b")
	if icy:
		edge = Color("c6f3ff")
		dark = Color("357e9e")
	elif earth:
		edge = Color("dfbd78")
		dark = Color("65462b")
	elif _rules.has("spike_voltage"):
		edge = Color("b5d9ff")
		dark = Color("3e508e")
	var height: float = 16.0+(_count*4.0 if earth else 0.0)+(5.0 if thorn else 0.0)
	for i: int in range(5):
		var x: float = float(i-2)*15.0
		var root := Vector2(x,1.0+absf(x)*0.08)
		var tip := root+Vector2(x*0.17,-height*rise*(0.65+0.35*cos(i*1.7)))
		_blade(root,tip,5.0*rise+0.5,dark,edge,fade*0.94)
		if earth:
			var branch := Vector2(x*1.37,root.y+7.0)
			draw_line(root,branch,Color(dark,fade*0.8),2.0,true)
		if icy:
			var chip := tip+Vector2(sin(i*2.1)*18.0*t,-7.0*t)
			_blade(chip,chip+Vector2(4.0,-6.0),2.4,dark,edge,fade)
	for i: int in range(_points.size()):
		var contact: Vector2 = _points[i]
		if _rules.has("spike_long_road"):
			for line: int in range(2):
				var at := contact+Vector2(9.0+26.0*t,-5.0-line*6.0)
				draw_line(at-Vector2(18.0*fade,0),at,Color(0.88,0.93,0.66,fade*0.75),1.7,true)
		if _rules.has("spike_execution"):
			var at := contact+Vector2(4.0,-12.0)
			_blade(at+Vector2(-8.0,5.0),at+Vector2(10.0,-12.0),3.0*fade,Color("622642"),Color("efb0c8"),fade)

## 锁血使用真实倒计时，短促金白脉动与逐段熄灭的四边棘芒，不覆盖血条。
func _draw_will() -> void:
	var remaining: float = clampf(_will.time_left/maxf(0.01,_will.wait_time),0.0,1.0)
	var beat: float = 0.55+0.45*sin((1.0-remaining)*TAU*7.0)
	for side: float in [-1.0,1.0]:
		for i: int in range(3):
			var root := Vector2(side*(32.0+5.0*i),4.0-i*2.0)
			var tip := root+Vector2(side*(7.0+i*3.0),-9.0-i*4.0)
			_blade(root,tip,3.8,Color("775028"),Color("fff0ad"),0.55+beat*0.4)
	# 小型线形剩余时间标记；不生成HUD或文字节点。
	for i: int in range(10):
		var alpha: float = 0.95 if float(i)<remaining*10.0 else 0.20
		var at := Vector2(-25.0+float(i)*5.4,13.0)
		draw_line(at,at+Vector2(3.5,0),Color(1.0,0.83,0.45,alpha),2.2,true)

func _blade(root: Vector2,tip: Vector2,width: float,dark: Color,edge: Color,alpha: float) -> void:
	var axis: Vector2 = tip-root
	if axis.length_squared()<0.01:
		return
	var side: Vector2 = axis.normalized().orthogonal()*width
	draw_colored_polygon(PackedVector2Array([root-side,tip,root+side,root+axis*0.24]),Color(dark,alpha))
	draw_colored_polygon(PackedVector2Array([root,tip,root+side*0.68]),Color(edge,alpha*0.72))
	draw_line(root-side*0.55,tip,Color(edge,alpha),1.2,true)
