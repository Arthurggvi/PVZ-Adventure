## V7：两档均保留完整的戏剧弧线，只区别镜头和环境权限。
extends RefCounted
const MAIN:float=6.65
const END:float=11.60
const LEAD:float=1.0
const TIMES:Array[float]=[0.,.70,2.15,2.85,3.05,3.55,4.65,5.40,6.65]
const RIG:Array[float]=[0.,.48,1.65,2.05,2.20,2.55,3.40,3.70,4.40]
static func clock(t:float,_final:bool)->float:
	if t<0.:return 0.
	for i:int in range(TIMES.size()-1):
		if t<=TIMES[i+1]:
			return lerpf(RIG[i],RIG[i+1],clampf((t-TIMES[i])/(TIMES[i+1]-TIMES[i]),0.,1.))
	return 4.40+t-MAIN
static func pose(t:float)->Dictionary:
	var keys:Array=[0.,.48,1.65,2.05,2.55,3.70]
	var ids:Array=[0,1,2,2,3,4]
	for i:int in range(keys.size()-1):
		if t<keys[i+1]:
			var q:float=smoothstep(float(keys[i]),float(keys[i+1]),t)
			return {"a":ids[i],"b":ids[i+1],"q":q}
	return {"a":4,"b":4,"q":0.}
## 断路短暗、再次击穿、压强和静默；不是一条从0到1的直线。
static func load_power(t:float)->float:
	if t<0.:return .08
	var base:float=lerpf(.10,.52,smoothstep(.06,2.68,t))
	base*=1.-.92*smoothstep(2.77,2.92,t)
	var arc:float=smoothstep(3.00,3.09,t)*(1.-smoothstep(6.43,6.58,t))
	var rise:float=lerpf(.65,1.,smoothstep(3.22,6.25,t))
	return clampf(base*(1.-arc)+arc*rise*(.92+.08*sin(t*23.)),0.,1.)
static func main_time(_final:bool)->float:return MAIN
static func duration(_final:bool)->float:return END
