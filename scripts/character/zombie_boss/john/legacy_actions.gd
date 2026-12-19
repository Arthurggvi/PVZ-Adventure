## 保留原有瞬移践踏与恒星坍缩的既有动作行为，与新增技能独立维护。
extends RefCounted
## 旧动作物理时长、蓄能曲线与恒星姿态交接。
const StellarPose := preload("res://scripts/character/zombie_boss/john/stellar_pose_driver.gd")
## 恒星光球与尾迹的解析材质。
const STELLAR := preload("res://shaders/character/john/stellar.gdshader")
## 瞬移践踏冲击的解析材质。
const STOMP := preload("res://shaders/character/john/stomp.gdshader")
## 标准站姿反应炉、肩部与核心的原画锚点。
const STAND_POINTS := [Vector2(120,89),Vector2(365,80),Vector2(73,256),Vector2(409,279),Vector2(220,249)]
## 空中姿态反应炉、肩部与核心的原画锚点。
const AIR_POINTS := [Vector2(123,79),Vector2(364,78),Vector2(79,250),Vector2(403,252),Vector2(233,252)]
## 落地姿态反应炉、肩部与核心的原画锚点。
const LAND_POINTS := [Vector2(110,86),Vector2(358,82),Vector2(76,274),Vector2(410,282),Vector2(224,277)]
## 前推姿态的眼睛、反应炉、腕部与发射手掌锚点。
const CHARGE_POINTS := [Vector2(244,179),Vector2(286,280),Vector2(239,113),Vector2(419,107),Vector2(180,192),Vector2(379,207),Vector2(105,239),Vector2(225,249),Vector2(43,228),Vector2(124,230)]

## [param p]为既有控制器，[param time]为动作秒数；推进蓄力、跃迁、陨落与复位。
## [param entrance] 复用同一段空中与踩地采样，为出生点保留适合镜头的高度和原地收势。
func stomp(p:Node2D,time:float,entrance:bool=false)->void:
	if p._stomp==null:p._stomp=p._material(STOMP)
	p._field.show()
	var live:=time-.4;var t:=StellarPose.event_time(live,StellarPose.STOMP_CHARGE,4.2) # live为去除起手的物理秒数；t仅用于原版瞬发与后摇事件定位。
	var q:=0.;var altitude:=0.;var points:=PackedVector2Array();var flash:=0. # q为蓄能强度，altitude为离地像素，points为当前姿态锚点，flash为瞬时曝光。
	p._mesh.show();p._mesh.position=Vector2.ZERO
	if t<4.2:
		p._mesh.select_clip("stomp_stand","stand");p._mesh.sample(maxf(0,live));q=pow(clampf(live/StellarPose.STOMP_CHARGE,0.,1.),1.15);points=p._anchors(STAND_POINTS,500.)
	elif t<4.33:p._mesh.hide()
	elif t<5.1:
		var u:=clampf((t-4.70)/.40,0.,1.) # 陨落段0至1进度，保留原始加速度。
		var a:=t-4.33 # 显形后经过的秒数，控制空中悬停与下落。
		altitude=(217.-29.*exp(-a*8.)*sin(a*22.)-9.*smoothstep(0.,.36,a))*550./320. if t<4.70 else 208.*(1.-.08*u-.92*u*u)*550./320.
		altitude *= 0.64 if entrance else 1.8 # 入场沿用原下落曲线，降低高度以便前排也能看见空中显形。
		p._mesh.position.y=-altitude;p._mesh.select_clip("stomp_air","air");p._mesh.sample(t-4.33);points=p._anchors(AIR_POINTS,500.)
	elif t<8.75:
		p._mesh.select_clip("stomp_land","land");p._mesh.sample(t-5.1);q=smoothstep(8.02,8.75,t);points=p._anchors(LAND_POINTS,500.)
	elif t<9.35 and not entrance:p._mesh.hide()
	else:
		p._mesh.select_clip("idle","stand");p._mesh.sample(0.);points=p._anchors(STAND_POINTS,500.)
	for event:float in [4.2,4.33,5.10,8.75,9.35]:flash=maxf(flash,exp(-pow((t-event)/.043,2))) # 当前需要曝光脉冲的原版关键时点。
	p._body_values(live,q,flash,0.)
	p._stomp.set_shader_parameter("clock",t);p._stomp.set_shader_parameter("motion_clock",live);p._stomp.set_shader_parameter("charge",q);p._stomp.set_shader_parameter("height",altitude)
	p._stomp.set_shader_parameter("core",points[4] if points.size()>4 else Vector2(0.,-275.-altitude))
	p._fx.clock=t;p._fx.live_clock=live;p._fx.power=q;p._fx.points=points;p._fx.altitude=altitude;p._fx.queue_redraw()
	var landed: bool = p._cross(t,5.1)
	p._previous=t
	if landed:
		p._shake(Vector2(32.,40.),1.0)
		# The visual cue is emitted even on the reused entrance clip; the combat adapter
		# decides whether this is a stationary landing or a targeted gravity skill.
		p.action_cue.emit(&"entrance_impact" if entrance else &"stomp_impact")

## [param p]为既有控制器，[param time]为动作秒数；球体与身体始终分开绘制。
func stellar(p:Node2D,time:float)->void:
	var live:=time-1.5;var t:=StellarPose.event_time(live,StellarPose.STELLAR_CHARGE,7.2) # live为真实蓄力时钟；t为原版释放和收势事件坐标。
	if live<0.:
		p._fx.hide();p._field.hide();p._stellar_pose.entry(time);return
	if p._stellar==null:p._stellar=p._material(STELLAR)
	if t<8.3:p._stellar_pose.charge(live)
	elif t<11.:p._stellar_pose.recover(t)
	else:p._stellar_pose.finish()
	var a:=t-7.2;var q:=StellarPose.profile(live)/2.;var r:=maxf(5.,q*550.) # a为脱手后的秒数，q为归一蓄能，r为光球局部半径。
	var pts:PackedVector2Array=p._anchors(CHARGE_POINTS,600.) if t<8.3 else PackedVector2Array() # 当前前推姿态的真实锚点，收势阶段不再依赖手掌。
	var hand:Vector2=pts[8] if pts.size()>8 and a<0. else p._release_hand # 脱手前跟随手掌，脱手后锁定释放锚点。
	var orb:Vector2=hand-Vector2(sqrt(r*r-pow(r*.38,2))+1.25,r*.38) # 光球中心与掌面切线相接，不裁切球体。
	if a>=0.:orb.x-=StellarPose.travel(a);orb.y+=10.*smoothstep(0.,1.8,a)
	var active:=live>.5 and a<5.5 # 仅在光球有实际贡献的时间内启用绘制。
	p._field.visible=active;p._fx.visible=active
	var black:=smoothstep(0.,.1,a)*(1.-smoothstep(2.3,4.9,a)) if a>=0. else 0. # 释放后的短时身体压暗与渐进恢复。
	p._body_values(live,q*(1.-smoothstep(0.,.15,a)),0.,black,q*q*2.3*exp(-maxf(0.,a)*.85) if active else 0.,orb,r,p._mesh.clip_name=="stellar")
	if active:
		p._stellar.set_shader_parameter("center",orb);p._stellar.set_shader_parameter("radius",r);p._stellar.set_shader_parameter("palms",hand)
		p._stellar.set_shader_parameter("clock",t);p._stellar.set_shader_parameter("motion_clock",live);p._stellar.set_shader_parameter("power",q);p._stellar.set_shader_parameter("age",a)
		p._fx.wake_length=StellarPose.travel(a)-StellarPose.travel(a-1.7)
		p._stellar.set_shader_parameter("trail_length",p._fx.wake_length*218./550.)
		p._fx.clock=t;p._fx.live_clock=live;p._fx.power=q;p._fx.points=pts;p._fx.orb=orb;p._fx.radius=r;p._fx.queue_redraw()
	if p._cross(t,7.2):p.action_cue.emit(&"stellar_release");p._shake(Vector2(22.,13.),.65)
	p._previous=t

