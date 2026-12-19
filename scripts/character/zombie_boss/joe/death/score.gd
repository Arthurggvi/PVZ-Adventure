## Terminal choreography. Every consumer receives the same named events.
## Timings are in cinematic seconds; force/exposure are not physical units.
extends RefCounted
const LEAD:float=1.20
const FINAL_MAIN:float=19.20
const FINAL_END:float=26.40
const LOCAL_MAIN:float=10.40
const LOCAL_END:float=15.40

static func main(final:bool)->float:return FINAL_MAIN if final else LOCAL_MAIN
static func end(final:bool)->float:return FINAL_END if final else LOCAL_END
static func launch(final:bool)->float:return 12.65 if final else 6.95
static func command(final:bool)->float:return 3.20 if final else 1.95
static func compress(final:bool)->float:return 8.40 if final else 4.10
static func curve(ts:Array,vs:Array,t:float)->float:
	if t<=float(ts[0]):return float(vs[0])
	for i:int in range(ts.size()-1):
		if t<=float(ts[i+1]):return lerpf(float(vs[i]),float(vs[i+1]),smoothstep(float(ts[i]),float(ts[i+1]),t))
	return float(vs[-1])

static func pulse(t:float,at:float,attack:float,decay:float)->float:
	var a:float=t-at
	if a<0.:return 0.
	return (1.-exp(-a/maxf(.001,attack)))*exp(-a/maxf(.001,decay))

static func state(t:float,final:bool)->Dictionary:
	var m:float=main(final)
	var l:float=launch(final)
	var c:float=compress(final)
	var cmd:float=command(final)
	var a:float=t-m
	var la:float=t-l
	var clamp_start:float=l-.57
	var preload_hush:float=smoothstep(clamp_start,clamp_start+.22,t)*(1.-smoothstep(l-.06,l+.035,t))
	var final_hush:float=smoothstep(m-.62,m-.38,t)*(1.-smoothstep(m-.05,m+.033,t))
	var hush:float=maxf(preload_hush,final_hush)
	var input:float=0.
	if final:
		input=smoothstep(cmd,cmd+.95,t)*lerpf(.42,1.,smoothstep(cmd+1.2,c+.7,t))
		input*=1.-smoothstep(l-.42,l-.20,t)
		# Released column pulls the network into a second, sustained load.
		input+=.68*smoothstep(l+.5,l+1.8,t)*(1.-smoothstep(m-.80,m-.42,t))
	else:
		input=.34*smoothstep(cmd,cmd+1.4,t)*(1.-smoothstep(l-.42,l-.20,t))
	var draw:float=smoothstep(cmd,c+.45,t)*(1.-smoothstep(l-.50,l-.10,t))
	var compression:float=smoothstep(c,l-.67,t)
	var pinch:float=smoothstep(l-.73,l-.22,t)*(1.-smoothstep(l-.08,l+.045,t))
	var fissure:float=lerpf(.0,.72,smoothstep(c+.55,l-.90,t))
	fissure*=1.-smoothstep(l-.39,l-.09,t)
	fissure+=.58*pulse(t,l+.02,.045,.42)
	var jet:float=pulse(t,l,.045,.57)
	# A sequence of irreversible load spikes, not a repeating flicker.
	var stress:float=0.
	var front_age:float=la # 当前一次开闸或回击的波头已运行多久，用于钢桥上的移动反光。
	for fraction:float in [.39,.68,.86]:
		var onset:float=l+(m-l-1.)*fraction # 三次既定过载的起始秒数。
		stress+=pulse(t,onset,.075,.40)*.65
		if t>=onset:front_age=t-onset
	var column:float=0.
	if la>=0.:
		column=(.76+.24*exp(-maxf(0.,la-.12)*.82)+.36*smoothstep(l+1.1,m-1.10,t))*smoothstep(0.,.24,la)
		column*=1.-smoothstep(m-.88,m-.34,t)
		if not final:column*=.64
	# The actual tip travels out from the chest; separate from column radiance.
	var reach:float=0. if la<0. else 1.-exp(-la*3.95)
	var final_charge:float=smoothstep(l+(.95 if final else .38),m-.65,t)
	var pressure:float=clampf(.24*draw+.42*compression+.38*column+.55*final_charge+.20*stress,0.,1.)
	var load:float=.18+.38*draw+.84*compression
	if la>=0.:load=.74+.54*final_charge+.38*jet
	if a>=0.:load=1.6*exp(-a*2.6)
	var burst:float=pulse(t,m,.013,.85)*(1.-smoothstep(2.75,4.2,a))
	var contact_age:float=a if a>=0. else la # 最近一次真实开闸或主爆后经过的秒数。
	var strike_ink:float=1.-smoothstep(.059,.093,contact_age) if contact_age>=0. else 0. # 前两帧压出剪影，紧接着显影为过曝实景。
	var residual:float=0. if a<0. else exp(-a*.48)*(1.-smoothstep(end(final)-m-1.,end(final)-m-.10,a))
	var stage:int=0
	if t>=cmd:stage=1
	if t>=c:stage=2
	if t>=clamp_start:stage=3
	if t>=l:stage=4
	if t>=l+1.2:stage=5
	if t>=m-.62:stage=6
	if t>=m:stage=7
	if a>=3.4:stage=8
	return {"t":t,"main":m,"launch":l,"command":cmd,"compress_at":c,"age":a,"launch_age":la,
		"stage":stage,"input":input,"draw":draw,"compression":compression,"pinch":pinch,
		"fissure":fissure,"column":column,"reach":reach,"jet":jet,"final_charge":final_charge,"stress":stress,
		"load":load,"hush":hush,"burst":burst,"residual":residual,"critical":maxf(compression*.65,final_charge),
		"pressure":pressure,"release":smoothstep(0.,.65,a),"strike_ink":strike_ink,"front_age":front_age,"final":final}

## Native shoulders and body parent carry the whole build-up: command,
## pull against the load, close into containment, then force open on release.
static func body(t:float,final:bool)->Dictionary:
	var m:float=main(final);var l:float=launch(final);var c:float=compress(final);var cmd:float=command(final)
	var q:Dictionary={"mix":0.,"left":-112.,"right":110.,"le":-14.,"re":14.,"lean":0.,"sink":0.,"cloth":1.2,"energy":.08,"strain":0.,
		"torso":0.,"head":0.,"pelvis":Vector2.ZERO,"step":0.,"cloth_wind":0.,"arm_loss":0.}
	if t<0.:return q
	var r:Array=[0.,.22,cmd*.42,cmd,cmd+.65,c-.38,c+.55,l-1.05,l-.27,l+.12,l+.68,l+1.25,m-1.5,m-.38,m+.10,m+.48,m+1.55]
	q.mix=smoothstep(.20,cmd*.65,t)
	q.right=curve(r,[110.,110.,70.,-12.,-32.,-9.,34.,60.,69.,-48.,-27.,-12.,-35.,-17.,-70.,50.,95.],t)
	q.re=curve(r,[14.,14.,-18.,-42.,-21.,-10.,-59.,-75.,-81.,-32.,-15.,-12.,-33.,-17.,-52.,34.,48.],t)
	q.left=curve(r,[-112.,-112.,-98.,-78.,-65.,-23.,-41.,-61.,-71.,46.,29.,16.,31.,14.,57.,-44.,-92.],t)
	q.le=curve(r,[-14.,-14.,-8.,11.,24.,17.,48.,67.,80.,34.,16.,12.,30.,16.,55.,-25.,-32.],t)
	q.torso=curve(r,[0.,0.,-.03,-.08,-.07,.045,-.09,-.14,-.20,.22,.14,.075,.27,.21,-.22,.52,1.12],t)
	q.head=curve(r,[0.,0.,-.06,-.16,-.10,.04,-.11,-.18,-.25,.29,.17,.12,.36,.27,-.18,.38,.65],t)
	q.pelvis=Vector2(curve(r,[0.,0.,-3.,-9.,-12.,-4.,-11.,-18.,-23.,13.,8.,5.,15.,12.,-15.,33.,61.],t),
		curve(r,[0.,0.,2.,6.,7.,12.,17.,23.,27.,13.,15.,17.,25.,22.,9.,69.,165.],t))
	q.step=curve(r,[0.,0.,0.,.35,.91,1.,1.,1.,1.,1.,1.,1.,1.,1.,1.,1.,1.],t)
	var power:Dictionary=state(t,final)
	q.energy=clampf(power.load*1.65,0.,2.8)
	q.strain=power.pressure
	q.cloth_wind=19.*power.input+28.*power.compression+53.*power.jet+35.*power.column+60.*power.burst
	q.cloth=1.2+4.*power.input
	# Discrete impulses with recovery and permanent final posture changes.
	var recoil:float=0.
	for at:float in [cmd,c+.55,l,m-.88]:
		var age:float=t-at
		if age>=0. and age<.36:recoil+=sin(age*19.)*exp(-age*12.)
	q.torso+=recoil*.054;q.head+=recoil*.042;q.re+=recoil*9.;q.le-=recoil*11.
	if t>=l and t<m-.65:
		q.torso+=power.stress*.12;q.head-=power.stress*.06
		q.re-=power.stress*24.;q.le+=power.stress*18.
		q.pelvis+=Vector2(4.,8.)*power.stress
		q.cloth_wind+=power.stress*24.
	return q
