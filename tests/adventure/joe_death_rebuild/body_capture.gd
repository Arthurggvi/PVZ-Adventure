## 整躯体捕获与约翰散落零件的弹道不同。路径在屏幕投影中始终向黑洞收拢，
## 以真实两道桥间空隙为穿入门，保持位置、速度和加速度连续。
extends RefCounted
const Q=preload("res://scripts/character/zombie_boss/john/death/capture_motion.gd")
const D=preload("res://scripts/character/zombie_boss/john/phase_two/collapse/depth_projection.gd")
const HOLE:=Vector2(890.88,330.24)
var life:float=2.65
var gate_time:float=1.43
var origin:Vector2
var gate:Vector2
var ax:PackedFloat64Array
var ay:PackedFloat64Array
var bx:PackedFloat64Array
var by:PackedFloat64Array
func setup(p:Vector2,_v:Vector2,_mass:float,_delay:float,_id:int)->void:
	origin=p
	var y:float=254. if absf(p.y-254.)<absf(p.y-371.) else 371.
	gate=Vector2(lerpf(p.x,HOLE.x,.54),y)
	# 通过桥缝时的切向以水平方向为主，不能先被吸到相反方向再突然折返。
	var speed:float=minf(absf(gate.x-p.x)*1.4/gate_time,absf(HOLE.x-gate.x)*1.5/(life-gate_time))
	var vx:float=signf(HOLE.x-p.x)*speed
	ax=Q.quintic(p.x,0.,0.,gate.x,vx,0.,gate_time)
	ay=Q.quintic(p.y,0.,0.,gate.y,0.,0.,gate_time)
	bx=Q.quintic(gate.x,vx,0.,HOLE.x,signf(HOLE.x-p.x)*speed*.65,0.,life-gate_time)
	by=Q.quintic(gate.y,0.,0.,HOLE.y,0.,0.,life-gate_time)
	print("JOE_REBUILD_BODY_ROUTE origin=",p," gate=",gate," endpoint=",HOLE," continuous=true")
func position(t:float)->Vector2:
	var x:float=clampf(t,0.,life)
	if x<=gate_time:
		var u:float=x/gate_time
		return Vector2(Q.evaluate(ax,u),Q.evaluate(ay,u))
	var u:float=(x-gate_time)/(life-gate_time)
	return Vector2(Q.evaluate(bx,u),Q.evaluate(by,u))
func velocity(t:float)->Vector2:
	var lo:float=maxf(0.,t-.006);var hi:float=minf(life,t+.006)
	return (position(hi)-position(lo))/maxf(.001,hi-lo)
func sample(t:float)->Dictionary:
	var a:float=clampf(t,0.,life)
	var sink:float=Q.smoother(gate_time-.18,life,a)
	var depth:float=.08*Q.smoother(0.,gate_time,a)+4.1*sink
	return {"pos":position(a),"depth":depth,"scale":D.perspective(depth),
		"tide":.26*Q.smoother(.25,gate_time,a)+.64*sink,
		"alpha":1.-Q.smoother(gate_time+.26,life,a)}
