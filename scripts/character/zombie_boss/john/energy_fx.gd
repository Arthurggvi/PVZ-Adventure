## 程序能量图元：持续事件有稳定随机种子，所有端点随形变锚点更新。
## 不分配粒子纹理或视口，统一使用原生 CanvasItem 图元。
extends Node2D

const Batch := preload("res://scripts/character/zombie_boss/john/aa_canvas_batch.gd")
var _batch:Batch=Batch.new()
const VIOLET := Color(.79,.20,1.0)
const WHITE := Color(1.0,.91,1.0)
const GOLD := Color(1.0,.61,.15)
var mode: StringName = &"idle" # 当前演出种类。
var clock := 0.0 # 一次性事件坐标；震波与释放仍用原时序。
var live_clock := 0.0 # 真实秒数驱动粒子寿命、放电与流动。
var power := 0.0 # 当前负荷。
var points := PackedVector2Array() # 本帧实际形变锚点。
var orb := Vector2.ZERO # 恒星中心，角色局部坐标。
var radius := 1.0 # 恒星当前半径。
var wake_length := 0.0 # 真实历史轨迹长度，供地面反光共用。
var altitude := 0.0 # 跃迁高度。
const Catalog=preload("res://scripts/character/zombie_boss/john/energy_event_catalog.gd")
var event_catalog:Catalog
var _rng := RandomNumberGenerator.new() # 稳定随机序列，不在全局播种。
var _ribbons: Array[PackedFloat32Array] = [] # 独立寿命的日珥活动。
var _events: Array[PackedFloat32Array] = [] # 非均匀出生的电场通道。
var _debris: Array[PackedFloat32Array] = [] # 持续的方向性碎屑。

## 一次性建立有限事件池，不随帧增长。
func _ready() -> void:
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	material = mat
	if event_catalog==null:event_catalog=Catalog.new()
	_ribbons=event_catalog.ribbons;_events=event_catalog.events;_debris=event_catalog.debris

## [param p] 为强度。发光分三层，保持清晰的锐利核心。
func _bolt(a: Vector2,b: Vector2,seed_value: int,p: float,amp: float = 24.0,branch: bool = true) -> void:
	if p<.045 or a.distance_squared_to(b)<9.0:
		return
	_rng.seed = seed_value
	var d := b-a
	var n := d.normalized().orthogonal()
	var vertices := PackedVector2Array([a])
	var count := _rng.randi_range(5,12)
	for i in range(1,count):
		var u := (float(i)+_rng.randf_range(-.28,.28))/count
		vertices.append(a+d*u+n*_rng.randf_range(-amp,amp)*pow(sin(PI*u),.65))
	vertices.append(b)
	# 广域辉光、紫色能量面与狭窄白色中心。
	_batch.polyline_layers(vertices,[Color(VIOLET,p*.14),Color(VIOLET,p*.72),Color(WHITE,p*.9)],[16.0*p+4.0,4.5*p+1.5,maxf(1.2,2.1*p)])
	if branch and p>.18:
		var k := _rng.randi_range(2,vertices.size()-2)
		var start := vertices[k]
		var tip := start+d*_rng.randf_range(.06,.26)+n*_rng.randf_range(-amp*1.8,amp*1.8)
		_bolt(start,tip,seed_value+143,p*.44,amp*.44,false)
## 多段路径采样；能量包始终沿真实机械部件移动。
func _path(path: Array, u: float) -> Vector2:
	var x := clampf(u,0.0,.9999)*(path.size()-1)
	var i := floori(x)
	return path[i].lerp(path[i+1],x-i)
## 恒星及身体的有向能量场。
func _stellar() -> void:
	var t := live_clock
	var q := power
	if q<.008:
		return
	var travel := clock>=7.2
	if not travel and points.size()>=10:
		var e1 := orb+(points[8]-orb).normalized()*radius*.90
		var e2 := orb+(points[9]-orb).normalized()*radius*.90
		var paths: Array = [[points[2],points[4],points[1]],[points[3],points[5],points[1]],[points[1],points[4],points[6],points[8]],[points[1],points[5],points[7],points[9]],[points[6],points[8],e1],[points[7],points[9],e2]]
		for i:int in event_catalog.candidates(event_catalog.event_bins,t):
			var e := _events[i]
			var u := (t-e[0])/e[1]
			if u<=0 or u>=1 or e[3]>.47+q*.98:
				continue
			var path:Array=paths[mini(5,int(e[2]*6))]
			_bolt(_path(path,maxf(0.,u-.64)),_path(path,minf(.999,u+.28)),i*951+73,sqrt(sin(PI*u))*q*e[3],(7.0+q*25.0),true)
		for i in range(75):
			var path:Array=paths[i%6]
			var u := fposmod(i*.618+t*(.65+q*1.6)*(.55+fposmod(i*.371,1.0)),1.0)
			var v := pow(sin(PI*u),.6)*q
			_batch.line(_path(path,maxf(0,u-.09-q*.06)),_path(path,u),Color(GOLD if i%9==0 else WHITE,v*.86),2.2+q*2.0)
	# Independent ribbons: different widths, lifetimes, curvature and uneven tips.
	for i:int in event_catalog.candidates(event_catalog.ribbon_bins,t):
		var r := _ribbons[i]
		var u := (t-r[0])/r[1]
		if u<=0 or u>=1 or r[6]>.62+q*.78:
			continue
		var fade := pow(sin(PI*u),.65)
		var front := .94+r[3]*(.12+.4+q*1.10)*(.20+.8*u)
		var upper := PackedVector2Array()
		var lower := PackedVector2Array()
		var spine := PackedVector2Array()
		for j in range(12):
			var f := float(j)/11.0
			var a := r[2]+r[5]*(f-.25)*(.17+.28*u)+.15*sin(f*PI*1.3+i%7)*f
			var pos := orb+Vector2.from_angle(a)*radius*(.88+(.2+.8*f)*(front-.88))
			if travel:
				pos.x += radius*r[3]*f*.62
			var width := r[4]*radius*(.6+1.65*q)*pow(maxf(0.,sin(PI*(.08+.90*f))),.75)*event_catalog.ribbon_width_random[i*12+j]*fade
			var norm := Vector2.from_angle(a+PI*.5)
			upper.append(pos+norm*width)
			lower.append(pos-norm*width*.57)
			spine.append(pos)
		_batch.strip(upper,lower,Color(VIOLET,fade*r[6]*.54))
		_batch.polyline(spine,Color(WHITE,fade*.90),maxf(1.0,r[4]*radius*.16))
	# Surface arcs are not synchronized, and after launch their endpoints follow the sphere.
	for i:int in event_catalog.candidates(event_catalog.surface_bins,t):
		var e := _events[i]
		var birth := e[0]*1.24
		var u := (t-birth)/(e[1]*1.65)
		if u<=0 or u>=1 or e[3]>.35+q*.8:
			continue
		var a := e[4]+.4*u
		var start := orb+Vector2.from_angle(a)*radius*.87
		var end := orb+Vector2.from_angle(a+sin(float(i)*.73)*.65)*radius*(1.0+e[2]*(.25+q))
		_bolt(start,end,7133+i*719,pow(sin(PI*u),.45)*(.3+.7*q)*.9,5.0+radius*.10,true)
	# Directional sparks travel with the field; their trails are independently tapered.
	for i in range(int(24+100*q)):
		var u := fposmod(i*.618+t*(.22+q*.67)*(.5+fposmod(i*.73,1.0)),1.0)
		var a := i*2.399+.5*u
		var dir := Vector2.from_angle(a)
		var pos := orb+dir*radius*(1.01+(1.0-u)*(.2+fposmod(i*.371,1.0)))
		if travel: pos.x += 220.0*u
		var length := (8.0+radius*.24*q)*(1.0-u+.2)
		_batch.streak(pos,pos+(Vector2.RIGHT if travel else dir)*length,Color(WHITE,pow(sin(PI*u),.65)*q*.65),1.8)
## 践踏的锚定过载、坠落光痕和触地破碎光面。
func _stomp() -> void:
	var t := clock
	var q := power
	if q>.02 and points.size()>=5:
		var count := int(4+q*q*21)
		for i in range(count):
			var period := .075+fposmod(i*.063,.16)*(1.0-q*.65)
			var u := fposmod(live_clock+i*.073,period)/period
			if u>.74: continue
			var a := i*2.399+live_clock*.18
			var p := points[i%5]
			var start := Vector2(cos(a)*(180.0+fposmod(i*.3,1.)*285.),sin(a)*90.) if i%3!=0 else p+Vector2.from_angle(a)*350.
			_bolt(start,p,i*827+int(live_clock/period)*13,q*pow(1.0-u,.6),40.+q*80.,true)
		for i in range(int(14+95*q)):
			var u := fposmod(live_clock*(.32+q)*(.5+fposmod(i*.29,1.0))+i*.618,1.0)
			var dir := Vector2.from_angle(i*2.399+u*2.0)
			var p := points[4]+dir*(30.0+420.0*pow(1-u,1.6))
			_batch.line(p+dir*(15.+q*50.)*(1-u),p,Color(VIOLET,q*sin(PI*u)*.85),2.0)
	if t>=4.70 and t<5.10:
		var u := clampf((t-4.70)/.40,0,1)
		for i in range(64):
			var f := fposmod(t*(1.9+fposmod(i*.41,1.0))+i*.618,1.0)
			var p := Vector2(sin(i*2.399)*220.,-altitude-f*(110.+u*560.))
			_batch.line(p,p-Vector2(sin(i*2.9)*14.,(35.+u*410.)*f),Color(VIOLET,u*(1-f)*.78),2.5)
	var age := t-5.10
	if age<0. or age>=3.65:return
	# Unequal pressure tongues fly across the screen in opposite directions.
	for i in range(19):
		_rng.seed = 148322+i*1177
		var sign_x := -1.0 if i<11 else 1.0
		var d := age-_rng.randf_range(0,.125)
		if d<0 or d>.52:continue
		var speed := _rng.randf_range(3900,8500)
		var tip := 65.+speed*d
		var length := _rng.randf_range(350,950)*(1.+d*.55)
		var tail := maxf(0.,tip-length)
		var width := _rng.randf_range(15,85) if i%7 else 135.
		var slope := _rng.randf_range(-.64,.18)
		var upper := PackedVector2Array()
		var lower := PackedVector2Array()
		for j in range(17):
			var u := float(j)/16.
			var x := lerpf(tail,tip,u)
			var y := x*slope+sin(PI*u)*_rng.randf_range(-28,28)
			var w := width*pow(maxf(0,sin(PI*(u*.89+.1))),.72)*_rng.randf_range(.48,1.5)
			if j==16:w=0
			upper.append(Vector2(sign_x*x,y-w))
			lower.append(Vector2(sign_x*x,y+w*.64))
		var fade := exp(-maxf(0,d-.04)*5.7)
		_batch.strip(upper,lower,Color(VIOLET,fade*.85))
		for j in range(upper.size()):
			upper[j].y*=.58;lower[j].y*=.58
		_batch.strip(upper,lower,Color(WHITE,fade*.8))
	for i in range(_debris.size()):
		var r := _debris[i];var a := age-r[0]
		if a<=0 or a>r[4]:continue
		var z := r[3]*a-660.0*a*a
		if z<0:continue
		var v := Vector2(r[1]*r[2],sin(i*2.399)*130.)
		var p := v*a-Vector2(0,z)
		draw_line(p-(v-Vector2(0,r[3]-1320*a))*.019,p,Color(GOLD if i%5==0 else VIOLET,exp(-a*1.4)*.85),r[5],true)
func _draw() -> void:
	var started:int=Time.get_ticks_usec() if _fx_profile_enabled else 0
	_batch.begin(self)
	if mode==&"stellar":_stellar()
	elif mode==&"stomp":_stomp()
	_batch.end()
	if _fx_profile_enabled:_record_fx_time(started)

## Optional scene-owned probe, active only in explicit benchmark runs.
var _fx_profile_enabled:bool="--profile-furnace-fx" in OS.get_cmdline_user_args()
func _record_fx_time(started:int)->void:
	var elapsed:int=Time.get_ticks_usec()-started
	var game:MainGameManager=Global.main_game
	if not is_instance_valid(game):return
	var director:Node=game.get_node_or_null("FurnaceDirector")
	if not is_instance_valid(director):return
	var profile:Node=director.get("_cpu_profile")
	if is_instance_valid(profile):profile.record(&"john_energy_draw",elapsed)
