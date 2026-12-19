## 事件是角色变形、零件释放、声光、烟尘的共同时间源。
extends RefCounted
const P1_MAIN:float=2.86
const P2_MAIN:float=3.78
const P1_END:float=5.45
const P2_END:float=7.10
static func main_time(p2:bool)->float:return P2_MAIN if p2 else P1_MAIN
static func duration(p2:bool)->float:return P2_END if p2 else P1_END
static func events(p2:bool)->Array[Dictionary]:
	if not p2:
		return [
			{"at":.08,"anchor":"chest","kind":"internal","group":0,"amp":.50,"axis":Vector2(-.8,-.16)},
			{"at":1.48,"anchor":"right_shoulder","kind":"vent","group":3,"amp":.76,"axis":Vector2(.75,-.75)},
			{"at":2.13,"anchor":"chest","kind":"vent","group":1,"amp":.55,"axis":Vector2(-1.,-.2)},
			{"at":P1_MAIN,"anchor":"chest","kind":"main","group":-1,"amp":1.,"axis":Vector2(-1.,-.12)}]
	return [
		{"at":.08,"anchor":"chest","kind":"internal","group":0,"amp":.63,"axis":Vector2(-.8,-.2)},
		{"at":.72,"anchor":"chest","kind":"vent","group":1,"amp":.73,"axis":Vector2(-1.,-.28)},
		{"at":1.36,"anchor":"neck","kind":"vent","group":2,"amp":.66,"axis":Vector2(.76,-.85)},
		{"at":2.02,"anchor":"right_shoulder","kind":"vent","group":3,"amp":.87,"axis":Vector2(.9,-.45)},
		{"at":2.63,"anchor":"right_elbow","kind":"vent","group":4,"amp":.82,"axis":Vector2(1.,-.12)},
		{"at":P2_MAIN,"anchor":"chest","kind":"main","group":-1,"amp":1.55,"axis":Vector2(-1.,-.15)},
		{"at":3.93,"anchor":"neck","kind":"secondary","group":0,"amp":.83,"axis":Vector2(-.75,-.65)},
		{"at":4.13,"anchor":"pelvis","kind":"secondary","group":0,"amp":.65,"axis":Vector2(-1.,.15)}]

static func impulse(t:float,at:float,scale:float)->float:
	var a:float=t-at
	if a<0.:return 0.
	return sin(a*22.)*exp(-a*11.)*scale

static func pose(t:float,p2:bool)->Dictionary:
	var main:float=main_time(p2)
	var q:Dictionary={"mix":smoothstep(.025,.33,t),"lean":0.,"sink":0.,"cloth":1.1,"energy":.12,"strain":0.}
	# 手臂先失去静止锁，近手护住核心。每次爆炸有不同的反冲方向。
	var grasp:float=smoothstep(.18,.69,t)*(1.-smoothstep(main-.55,main-.14,t))
	var thrown:float=smoothstep(1.48,1.61,t)*(1.-smoothstep(1.68,1.97,t)) if not p2 else smoothstep(2.02,2.17,t)*(1.-smoothstep(2.25,2.48,t))
	q.right=lerpf(110.,102.,grasp)-55.*thrown
	q.re=lerpf(14.,104.,grasp)-38.*thrown
	q.left=lerpf(-112.,-89.,smoothstep(.16,.64,t))-12.*thrown
	q.le=lerpf(-14.,-18.,grasp)+10.*thrown
	q.lean=-.020*grasp
	q.sink=7.*grasp
	var charge:float=smoothstep(main-.78,main-.19,t)*(1.-smoothstep(main-.13,main,t))
	q.energy=.13+.57*charge
	q.heat=.12+charge*.88
	if p2:
		var fail:float=smoothstep(.72,2.93,t)
		q.right=lerpf(float(q.right),52.,fail*.58)
		q.re=lerpf(float(q.re),-15.,fail*.70)
		q.left=lerpf(float(q.left),-52.,fail*.45)
		q.energy+=.30*fail
	for event:Dictionary in events(p2):
		var a:float=t-float(event.at)
		if a<0. or a>.65:continue
		var strength:float=event.amp
		var axis:Vector2=event.axis
		var recoil:float=impulse(t,event.at,strength)
		q.lean-=axis.x*recoil*.14
		q.sink+=absf(recoil)*17.
		q.cloth+=strength*19.*exp(-a*7.5)
		q.right+=recoil*22.*axis.x
		q.re-=recoil*21.
		q.left-=recoil*17.
		q.energy+=strength*.70*exp(-a*11.)
		q.heat=maxf(float(q.heat),strength*exp(-a*9.))
	return q
