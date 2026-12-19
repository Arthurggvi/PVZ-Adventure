## Death-specific gravity capture: actual open bridge gap, accelerated tangent
## approach and a C2 plunge through the native event horizon.
extends RefCounted
const Depth=preload("res://scripts/character/zombie_boss/john/phase_two/collapse/depth_projection.gd")
const ELLIPSE:=Vector2(1.,.64)
const END_AGE:float=4.84
const HORIZON_EDGE:float=151.
## 飞离身体阶段使用相同的阻力，位置、速度和加速度由同一个解析式取样。
const THROW_DRAG:float=1.42
## 抛体的竖直加速度，单位为桥面原图像素每平方秒。
const THROW_GRAVITY:float=164.
var start:Vector2
var impulse:Vector2
var mass:float
var part:int
var life:float
var join:float
var gate_time:float
var gate:Vector2
var _duration:float
var _radius:PackedFloat64Array
var _angle:PackedFloat64Array
var _x:PackedFloat64Array
var _y:PackedFloat64Array
var _plunge_x:PackedFloat64Array
var _plunge_y:PackedFloat64Array
var _polar:bool=true
var _view_amplitude:float
var _max_join_error:float=0.
var _gate_speed:float=0.
## 从黑洞边缘的栈道缝隙选取可见的下坠入口。[param p] 为碎片的世界坐标。
static func gate_for(p:Vector2)->Vector2:
	var side:float=1. if p.x>=Depth.HOLE.x else -1.
	var best:=Vector2.ZERO;var score:float=INF
	var a:float=((p-Depth.HOLE)/ELLIPSE).angle()
	for y:float in [332.125,449.125]: # 平台下移后的两处缝隙，单位为世界像素。
		var dy:float=y-Depth.HOLE.y
		var g:=Depth.HOLE+Vector2(side*sqrt(HORIZON_EDGE*HORIZON_EDGE-dy*dy),dy)
		var b:float=((g-Depth.HOLE)/ELLIPSE).angle()
		var delta:float=angle_difference(a,b)
		# Disc rotates in positive azimuth. Respect existing tangential motion
		# without making a full forced orbit just to reach the opening.
		var cost:float=absf(delta)*100.+p.distance_to(g)*.15+(18. if delta<0. else 0.)
		if cost<score:score=cost;best=g
	return best
static func quintic(p:float,v:float,a:float,q:float,w:float,b:float,length:float)->PackedFloat64Array:
	var c0:float=p;var c1:float=v*length;var c2:float=.5*a*length*length
	var A:float=q-c0-c1-c2;var B:float=w*length-c1-2.*c2;var C:float=b*length*length-2.*c2
	return PackedFloat64Array([c0,c1,c2,10.*A-4.*B+.5*C,-15.*A+7.*B-C,6.*A-3.*B+.5*C])
static func evaluate(c:PackedFloat64Array,u:float)->float:
	return c[0]+u*(c[1]+u*(c[2]+u*(c[3]+u*(c[4]+u*c[5]))))
static func slope(c:PackedFloat64Array,u:float,length:float)->float:
	return (c[1]+u*(2.*c[2]+u*(3.*c[3]+u*(4.*c[4]+u*5.*c[5]))))/length
static func curvature(c:PackedFloat64Array,u:float,length:float)->float:
	return (2.*c[2]+u*(6.*c[3]+u*(12.*c[4]+u*20.*c[5])))/(length*length)
static func smoother(lo:float,hi:float,x:float)->float:
	var u:float=clampf((x-lo)/(hi-lo),0.,1.)
	return u*u*u*(u*(u*6.-15.)+10.)
func _ballistic(t:float)->Vector2:
	return start+impulse*((1.-exp(-THROW_DRAG*t))/THROW_DRAG)+Vector2(0.,.5*THROW_GRAVITY*t*t)
func _velocity(t:float)->Vector2:return impulse*exp(-THROW_DRAG*t)+Vector2(0.,THROW_GRAVITY*t)
func _acceleration(t:float)->Vector2:return -THROW_DRAG*impulse*exp(-THROW_DRAG*t)+Vector2(0.,THROW_GRAVITY)
func setup(p:Vector2,v:Vector2,m:float,delay:float,id:int)->void:
	start=p;impulse=v;mass=m;part=id
	# 任何一片都先完成至少 0.95 秒的独立外抛，近肩和上方炉壳更晚被场地引力抓住。
	join=.84+.24*mass+(.28 if part==3 else (.16 if part==1 else 0.))
	_view_amplitude=184. if part==3 else (92. if part==1 else 19.)
	var at:Vector2=_ballistic(join);var vel:Vector2=_velocity(join);var acc:Vector2=_acceleration(join)
	gate=gate_for(at)
	# Distinct arrival times, heavier shells keep their inertia longer.
	gate_time=clampf(2.10+at.distance_to(gate)/390.+.23*mass+.07*float(part%3)+(.32 if part==3 else 0.),2.60,3.98)
	life=minf(END_AGE-delay,gate_time+.56)
	gate_time=minf(gate_time,life-.48)
	_duration=gate_time-join
	var q:Vector2=(at-Depth.HOLE)/ELLIPSE
	var w:Vector2=vel/ELLIPSE;var a:Vector2=acc/ELLIPSE
	var endq:Vector2=(gate-Depth.HOLE)/ELLIPSE
	var r:float=q.length();var goal:float=endq.length()
	var dir:Vector2=(Depth.HOLE-gate).normalized()
	var end_velocity:Vector2=dir*clampf(at.distance_to(gate)*1.85/_duration,210.,550.)
	var end_acc:Vector2=dir*150.
	if r>goal+65.:
		var rd:float=q.dot(w)/r
		var rdd:float=(w.dot(w)+q.dot(a)-rd*rd)/r
		var td:float=q.cross(w)/(r*r)
		var tdd:float=q.cross(a)/(r*r)-2.*rd*td/r
		var th:float=q.angle();var arc:float=angle_difference(th,endq.angle())
		var hand:float=signf(arc) if absf(arc)>.055 else (signf(td) if absf(td)>.1 else 1.)
		var end_radial:float=-clampf((r-goal)*2.0/_duration,220.,570.)
		var end_angular:float=hand*clampf(absf(arc)*1.25/_duration,.40,.95)
		_radius=quintic(r,rd,rdd,goal,end_radial,-125.,_duration)
		_angle=quintic(th,td,tdd,th+arc,end_angular,hand*.35,_duration)
		for i:int in range(1,64):
			var u:float=float(i)/64.
			var rr:float=evaluate(_radius,u)
			if rr<goal-4. or rr>maxf(r*1.8,r+215.) or absf(slope(_angle,u,_duration))>4.:
				_polar=false;break
		if _polar:
			var radial:Vector2=endq.normalized();var tangent:=Vector2(-radial.y,radial.x)
			end_velocity=(radial*end_radial+tangent*goal*end_angular)*ELLIPSE
			end_acc=(radial*(-125.-goal*end_angular*end_angular)+tangent*(2.*end_radial*end_angular+goal*hand*.35))*ELLIPSE
	else:_polar=false
	if not _polar:
		_x=quintic(at.x,vel.x,acc.x,gate.x,end_velocity.x,end_acc.x,_duration)
		_y=quintic(at.y,vel.y,acc.y,gate.y,end_velocity.y,end_acc.y,_duration)
	_gate_speed=end_velocity.length()
	# Once past the exposed portal edge, accelerate into its shadow. The
	# short hidden portion is C2 as well. No arbitrary pre-horizon dissolve.
	var len:float=life-gate_time
	var last:Vector2=dir*maxf(120.,_gate_speed*.70)
	_plunge_x=quintic(gate.x,end_velocity.x,end_acc.x,Depth.HOLE.x,last.x,0.,len)
	_plunge_y=quintic(gate.y,end_velocity.y,end_acc.y,Depth.HOLE.y,last.y,0.,len)
	# Measured at both transition seams using the actual death position.
	for seam:float in [join,gate_time]:
		var eps:float=.001
		var middle:Vector2=position(seam)
		var left:Vector2=(middle-position(seam-eps))/eps
		var right:Vector2=(position(seam+eps)-middle)/eps
		_max_join_error=maxf(_max_join_error,(left-right).length())
	var brake_speed:float=_velocity(join).length()
	print("JOHN_DEATH_CAPTURE_PATH part=",part," C2=true polar=",_polar," join=",join,
		" velocity_delta_2ms=",_max_join_error," peak_speed=",_gate_speed," endpoint_error=",position(life).distance_to(Depth.HOLE))
	print("JOHN_DEATH_VISIBLE_GATE part=",part," gate=",gate," gate_time=",gate_time,
		" brake_speed=",brake_speed," entry_speed=",_gate_speed," gain=",_gate_speed/maxf(brake_speed,1.))
func position(t:float)->Vector2:
	var time:float=clampf(t,0.,life)
	if time<=join:return _ballistic(time)
	if time>=gate_time:
		var u:float=clampf((time-gate_time)/(life-gate_time),0.,1.)
		return Vector2(evaluate(_plunge_x,u),evaluate(_plunge_y,u))
	var u:float=clampf((time-join)/_duration,0.,1.)
	if not _polar:return Vector2(evaluate(_x,u),evaluate(_y,u))
	var r:float=maxf(0.,evaluate(_radius,u));var theta:float=evaluate(_angle,u)
	return Depth.HOLE+Vector2.from_angle(theta)*r*ELLIPSE
func velocity(t:float)->Vector2:
	var lo:float=maxf(0.,t-.006);var hi:float=minf(life,t+.006)
	return (position(hi)-position(lo))/maxf(.001,hi-lo)
func sample(t:float)->Dictionary:
	var time:float=clampf(t,0.,life);var u:float=time/life
	var p:Vector2=position(time)
	# Stay on the camera-side of the physical deck until the open gap.
	# Then descend behind the genuine platform and cross the real horizon.
	var sink:float=smoother(gate_time-.16,life,time)
	var depth:float=.045*smoother(0.,join,time)+.10*smoother(join,gate_time,time)+4.25*sink
	var scale:float=Depth.perspective(depth)
	var pull:float=smoother(join+.08,gate_time,time)
	var tide:float=.42*pull+.58*sink
	var alpha:float=1.-smoother(gate_time+.24,life,time)
	var kick:float=smoother(0.,.55,time)*(1.-smoother(.62,join+.48,time)) # 近肩加速冲向镜头，再随曲线飞远，时间与帧率无关。
	var view_z:float=-_view_amplitude*kick # 朝镜头为负，保留横向速度和真实甲片厚度。
	var axis:Vector2=(Depth.HOLE-p).normalized()
	if axis.length_squared()<.001:axis=(Depth.HOLE-start).normalized()
	return {"pos":p,"depth":depth,"scale":scale,"tide":tide,"alpha":alpha,"view_z":view_z,"axis":axis,"u":u,"pull":pull,"sink":sink}
func wake(t:float)->PackedVector2Array:
	var points:=PackedVector2Array()
	var time:float=clampf(t,0.,life)
	for i:int in range(12):
		points.append(position(maxf(0.,time-float(i)*.048)))
	return points

