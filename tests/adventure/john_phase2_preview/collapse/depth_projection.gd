## Analytic 2.5D projection, from a real wall attachment through a vertical drop
## to gravitational capture. Units in source-art pixels, depth independent of screen position.
extends RefCounted
const HOLE:=Vector2(890.88,330.24) # Original lens UV (.58,.43), not a new visual centre.
const LENS_RADIUS:=103.0
const FOCAL:=1.55
static func perspective(depth:float)->float:
	return FOCAL/(FOCAL+maxf(depth,0.))
static func rand(seed:float)->float:return fposmod(sin(seed*127.1+311.7)*43758.5453,1.)
static func ease(a:float,b:float,t:float)->float:return smoothstep(a,b,t)
static func hinge_angle(row:Dictionary,age:float)->float:
	var u:float=clampf(age/float(row.hold),0.,1.)
	return float(row.handed)*(.07*sin(u*PI*4.)*u+.48*pow(u,1.8))
static func release_center(row:Dictionary)->Vector2:
	return row.hinge+(row.center-row.hinge).rotated(hinge_angle(row,float(row.hold)))
## Independent depth. First, downward acceleration with very little lateral attraction.
## Then an inward orbit, with angular velocity increasing as the radius contracts.
static func fall(start:Vector2,d0:float,age:float,life:float,hand:float,seed:float)->Dictionary:
	var t:float=clampf(age,0.,life)
	var u:float=t/life
	var catch_time:float=minf(1.65,life*.30)
	var vertical:float=minf(t,catch_time)
	var initial:float=perspective(d0)
	var depth:float=d0+.16*t+.14*t*t+1.6*pow(u,4.)
	var s:float=perspective(depth)/initial
	var v:float=lerpf(18.,44.,rand(seed+4.))
	var drift:Vector2=Vector2(hand*(12.+rand(seed+3.)*24.)*vertical,v*vertical+96.*vertical*vertical)
	var p:Vector2=HOLE+(start-HOLE+drift)*s
	var capture:float=clampf((t-catch_time)/(life-catch_time),0.,1.)
	if t>catch_time:
		var dcatch:float=d0+.16*catch_time+.14*catch_time*catch_time+1.6*pow(catch_time/life,4.)
		var scatch:float=perspective(dcatch)/initial
		var a:Vector2=(start-HOLE+drift)*scatch
		var radial:float=pow(1.-capture,1.35)
		var spin:float=hand*(.30*capture+2.1*pow(capture,2.5))
		# Elliptical projected orbits share the disk's flattened viewing plane.
		var plane:=Vector2(a.x,a.y/.64)
		plane=plane.rotated(spin)*radial
		p=HOLE+Vector2(plane.x,plane.y*.64)
	var tide:float=smoothstep(.65,.97,u)
	var alpha:float=1.-smoothstep(.88,1.,u)
	var heat:float=.12+.88*smoothstep(.46,.93,u)
	return {"pos":p,"depth":depth,"scale":s,"age":t,"u":u,"capture":capture,"tide":tide,"alpha":alpha,"heat":heat}
static func major(row:Dictionary,age:float)->Dictionary:
	var hold:float=float(row.hold)
	var seed:float=float(row.id)*18.21+13.
	var hand:float=float(row.handed)
	if age<hold:
		var angle:float=hinge_angle(row,age)
		var p:Vector2=row.hinge+(row.center-row.hinge).rotated(angle)
		return {"pos":p,"depth":float(row.depth),"scale":1.,"age":age,"u":0.,"capture":0.,"tide":0.,
			"alpha":smoothstep(0.,.18,age),"heat":.12,"roll":angle,
			"pitch":.08*sin(age*4.),"yaw":.15*sin(age*2.),"hinged":true}
	var a:float=age-hold
	var r:=fall(release_center(row),float(row.depth),a,float(row.life),hand,seed)
	var u:float=r.u
	r.roll=hinge_angle(row,hold)+hand*(.52*a+.19*a*a)
	r.pitch=sin(a*1.3+seed)*.75*smoothstep(0.,.45,a)
	r.yaw=cos(a*1.1+seed)*.78*smoothstep(0.,.55,a)
	r.hinged=false
	return r
## The near pass is limited to the actual margins. Its weight smoothly transfers
## to the middle pass, then to the deep pass, as the same object descends.
static func weights(r:Dictionary,allow_near:bool)->Vector3:
	var p:Vector2=r.pos
	var depth:float=r.depth
	var edge:float=maxf(1.-smoothstep(140.,350.,p.x),smoothstep(1180.,1390.,p.x))
	var n:float=(1.-smoothstep(.15,.75,depth))*edge if allow_near else 0.
	var f:float=smoothstep(.72,1.85,depth)
	return Vector3((1.-n)*f,(1.-n)*(1.-f),n)

