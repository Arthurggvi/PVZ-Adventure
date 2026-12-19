## 乔的局部身体动作曲线：刚性臂段固定长度，躯干承重，衣摆滞后，结束回原待机。
extends RefCounted

## 放电姿势的秒制关键点；0.96秒出手，近臂在首击后才开始收回。
const VOLTAGE_KEYS := [0., .15, .32, .53, .72, .82, .90, .96, 1.06, 1.26, 1.47, 1.66, 1.87, 2.10, 2.26, 2.35]
## 近肩的顺时针角度，先锁肩蓄力，再把机械臂推到释放位。
const VOLTAGE_NEAR_SHOULDER := [110., 110., 101., 82., 69., 66., 44., 11., 25., 24., 27., 42., 68., 97., 110., 110.]
## 远肩的顺时针角度；远臂一直留在胸核下方承重。
const VOLTAGE_FAR_SHOULDER := [-112., -112., -108., -99., -93., -93., -93., -88., -91., -93., -97., -102., -107., -111., -112., -112.]
## 近肘相对上臂的角度，蓄势叠肘，释放时仍保留弯曲和短回弹。
const VOLTAGE_NEAR_ELBOW := [14., 14., -8., -60., -105., -107., -73., -10., -31., -28., -32., -40., -31., -4., 14., 14.]
## 远肘相对上臂的角度，只以小幅转动抵住反冲。
const VOLTAGE_FAR_ELBOW := [-14., -14., -11., -5., 2., 3., 4., 11., 18., 13., 9., 4., -4., -11., -14., -14.]
## 固定鞋底的上身剪切，先蓄力后向目标方向压肩。
const VOLTAGE_LEAN := [0., 0., .012, .030, .052, .054, .025, -.030, -.048, -.036, -.028, -.017, -.008, 0., 0., 0.]
## 胸肩的下压量，单位为400×600原画坐标；放电后用低重心承住后坐力。
const VOLTAGE_SINK := [0., 0., 3., 10., 19., 20., 16., 10., 23., 20., 16., 11., 5., 1., 0., 0.]
## 挥指原片正常速关键点；0.55水平、0.75抬腕、0.96发令、1.65落臂。
const CT := [0.,.12,.25,.32,.40,.45,.50,.55,.60,.65,.70,.75,.80,.85,.90,.96,1.05,1.20,1.30,1.40,1.50,1.55,1.60,1.65,1.70,1.78,1.96,2.05]
## 由原片肩根到肘轴方向恢复的近臂角度；收回时折到父体后方，不提前向外露手。
const CR := [142.,142.,142.,141.,138.,121.,96.,76.,57.,42.,30.,25.,29.,21.,9.,0.,0.,0.,4.,22.,57.,78.,97.,116.,131.,143.,143.,143.]
## 原前臂裁片在参考帧中的总旋转角，分离肩肘后保留抬腕与收腕弧线。
const CF := [134.,134.,134.,128.,112.,91.,58.,30.,4.,-12.,-23.,-29.,-42.,-30.,-11.,0.,0.,-2.4,-21.,-27.5,8.,33.,58.,84.,104.,122.,134.,134.]
## 挥指躯干的独立承重时点，不改变0.9秒释放和整招5.6秒周期。
const CBT := [0.,.12,.25,.32,.40,.55,.73,.88,.96,1.12,1.42,1.65,1.76,1.96]
## 原片头、胸、近肩相对鞋底的水平位移映射，保留两次小幅准备及反冲。
const CBL := [0.,0.,0.,0.,-.011,-.026,-.009,-.010,.014,-.002,-.011,-.004,0.,0.]
## 原片同组锚点的垂直承重，单位为400×600原画坐标。
const CBS := [0.,0.,.8,1.2,4.7,6.9,5.7,5.,-1.6,-2.8,6.5,3.4,0.,0.]

## [param a]、[param b]为边界秒数，[param t]为动作时间；返回夹紧的平滑进度。
static func phase(a:float,b:float,t:float)->float:
	return smoothstep(a,b,t)

## [param times]为单调时点，[param values]为同长采样，[param t]为秒；连续切线防止逐关键帧停顿。
static func track(times:Array,values:Array,t:float)->float:
	if t<=float(times[0]):return float(values[0])
	for i:int in range(times.size()-1): # 本次查询的关键帧区间。
		if t>float(times[i+1]):continue
		var span:float=float(times[i+1])-float(times[i]) # 当前区间秒数。
		var u:float=clampf((t-float(times[i]))/span,0.,1.) # 当前归一化相位。
		var before:int=maxi(0,i-1) # 边界使用单侧切线。
		var after:int=mini(times.size()-1,i+2) # 下一侧有效关键帧。
		var ma:float=(float(values[i+1])-float(values[before]))/(float(times[i+1])-float(times[before]))*span # 左侧切线。
		var mb:float=(float(values[after])-float(values[i]))/(float(times[after])-float(times[i]))*span # 右侧切线。
		return (2.*u*u*u-3.*u*u+1.)*float(values[i])+(u*u*u-2.*u*u+u)*ma+(-2.*u*u*u+3.*u*u)*float(values[i+1])+(u*u*u-u*u)*mb
	return float(values[-1])

## [param action]选择动作，[param t]为秒制时钟；返回局部关节、能量、承重与纹理交接参数。
static func pose(action:StringName,t:float)->Dictionary:
	var out:Dictionary={"mix":0.,"left":-112.,"right":110.,"le":-14.,"re":14.,"lean":0.,"sink":0.,"cloth":1.2,"energy":.08,"strain":0.} # 固定的正常待机姿态。
	if action==&"idle":return out
	if action==&"voltage":
		var charge:float=phase(.24,.79,t)*(1.-phase(.92,1.26,t)) # 胸核在出手前持续升亮，回击后向余电过渡。
		var kick:float=phase(.89,.96,t)*(1.-phase(.96,1.22,t)) # 同步原放电拍的短促反冲。
		out.mix=phase(.15,.52,t)*(1.-phase(1.86,2.26,t))
		out.left=track(VOLTAGE_KEYS,VOLTAGE_FAR_SHOULDER,t)
		out.right=track(VOLTAGE_KEYS,VOLTAGE_NEAR_SHOULDER,t)
		out.le=track(VOLTAGE_KEYS,VOLTAGE_FAR_ELBOW,t)
		out.re=track(VOLTAGE_KEYS,VOLTAGE_NEAR_ELBOW,t)
		out.lean=track(VOLTAGE_KEYS,VOLTAGE_LEAN,t)
		out.sink=track(VOLTAGE_KEYS,VOLTAGE_SINK,t)
		out.energy=.08+.82*charge+1.82*kick
		out.strain=.19*charge+.33*kick
		out.cloth=1.2+5.6*phase(.96,1.12,t)*(1.-phase(1.12,1.64,t))
	elif action==&"summon":
		out.mix=phase(.13,.60,t)*(1.-phase(1.66,1.96,t))
		out.lean=track(CBT,CBL,t);out.sink=track(CBT,CBS,t)
		var shoulder:float=track(CT,CR,t) # 参考世界角已含身体承重，不再重复叠加Body的伴随转角。
		out.right=shoulder-rad_to_deg(float(out.lean)*.4)
		out.re=track(CT,CF,t)-shoulder
		out.energy=.2+2.8*exp(-pow((t-.91)/.17,2.))+.5*phase(.35,.7,t)*(1.-phase(1.2,1.8,t))
		out.cloth=1.2+5.*exp(-pow((t-1.03)/.28,2.))
	else:
		var barrier:bool=action==&"boundary" # 屏障直到碎片清除才允许放手。
		var release:float=17.48 if barrier else 23.75 # 发力结束后的收势开始时间。
		var settle:float=19.2 if barrier else 26.0 # 退回同一待机的时间。
		var up:float=phase(.12,1.48,t) # 双肩由低位向外撑开。
		var down:float=phase(release,settle,t) # 完整退场后的下放阶段。
		var hold:float=up*(1.-down) # 当前持续承重相位。
		var stress:float=(.75+.13*sin(t*2.3)+.08*sin(t*5.1))*hold # 与墙体压力同步的发力节拍。
		out.mix=phase(.16,.77,t)*(1.-phase(release+.45,settle,t))
		out.right=lerpf(110.,4.+.7*sin(t*2.3),hold)
		out.left=lerpf(-112.,-4.-.9*sin(t*2.3+.3),hold)
		out.re=lerpf(14.,-7.-stress*2.,hold);out.le=lerpf(-14.,8.+stress*2.,hold)
		out.lean=-.025*hold+.006*sin(t*2.3)*hold
		out.sink=(10.+7.*stress)*hold
		out.strain=stress
		out.energy=(.75+stress*.75)*hold
		out.cloth=1.2+2.6*hold
		if not barrier:
			var recoil:float=exp(-pow((t-22.12)/.18,2.)) # 爆轰后的明确躯干反冲。
			out.lean+=.08*recoil;out.sink+=10.*recoil;out.cloth+=12.*recoil;out.energy+=2.5*recoil
	return out
