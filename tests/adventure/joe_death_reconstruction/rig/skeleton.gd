## 分段骨架：机械臂按角度转动，双腿用两段IK维持真实落脚。
extends RefCounted
## 当前源姿态、目标姿态和插值；所有局部点均以桥面为参考。
var a:Dictionary
var b:Dictionary
var surface_pose:Dictionary # 当前皮肤的真实附着点。
var q:float
var joints:Dictionary={}
var root_angle:float=0.
## [param bank]姿态库；[param phase]唯一时序区间；[param age]主爆后实际秒。
func solve(bank:Array,phase:Dictionary,time:float,age:float)->Dictionary:
	a=bank[int(phase.a)].anchors;b=bank[int(phase.b)].anchors;q=float(phase.q)
	joints.clear()
	var drop:float=1.-exp(-maxf(age,0.)*3.4) # 失撑后骨盆连续下坠，脚仍由IK约束。
	var strain:float=smoothstep(2.15,4.4,time)*(1.-drop) # 断路反噬后的细小负载颤动。
	var bend:float=smoothstep(3.4,4.4,time) # 主爆前持续后仰，末姿态也保持受力。
	var recoil:float=sin(maxf(age,0.)*14.)*exp(-maxf(age,0.)*5.5) if age>=0. else 0.
	root_angle=.11*bend+.38*drop+.14*recoil
	joints.pelvis=a.pelvis.lerp(b.pelvis,q)+Vector2(-24.*drop+9.*bend+13.*recoil,68.*drop+4.*bend+8.*absf(recoil))+Vector2(sin(time*37.),sin(time*53.)*.65)*strain*.9
	joints.neck=joints.pelvis+_vector(a.neck-a.pelvis,b.neck-b.pelvis,q).rotated(root_angle)
	for key:String in a:
		joints[key]=_map(key,"pelvis","neck",joints.pelvis,joints.neck)
	var skin:int=4 # 同一身体的固定附着结构，只改变骨轴和关节。
	var donor:Dictionary=bank[skin].anchors # 当前皮肤的肩髋必须与自己的躯干像素对齐。
	surface_pose=donor
	var source_axis:Vector2=donor.neck-donor.pelvis # 当前皮肤躯干骨轴。
	var target_axis:Vector2=joints.neck-joints.pelvis # 连续动作躯干骨轴。
	var parent_frame:=Transform2D(Vector2.from_angle(target_axis.angle())*target_axis.length()/source_axis.length(),Vector2.from_angle(target_axis.angle()+PI*.5),joints.pelvis) # 保留躯干截面厚度。
	var attachment:Transform2D=parent_frame*Transform2D(source_axis.angle(),donor.pelvis).affine_inverse() # 与GPU同一母骨变换。
	for key:String in donor:
		if key.contains("shoulder") or key.ends_with("_hip") or key.begins_with("chest") or key.begins_with("waist") or key.begins_with("coat") or key.begins_with("spine"):
			joints[key]=attachment*Vector2(donor[key])
	# 头颈绕实际颈点转动，不能独立平移导致断颈。
	joints.head=joints.neck+_vector(a.head-a.neck,b.head-b.neck,q).rotated(root_angle*.85+.12*recoil)
	for key:String in ["head_top","head_chin","eye"]:joints[key]=_map(key,"neck","head",joints.neck,joints.head)
	for side:String in ["near","far"]:
		_arm(side,strain,time)
		_leg(side,int(phase.a),int(phase.b),time)
	return joints.duplicate()
## [param va]/[param vb]两端骨轴；角度插值保留长度，避免大角度转动中缩短。
func _vector(va:Vector2,vb:Vector2,f:float)->Vector2:
	return Vector2.from_angle(lerp_angle(va.angle(),vb.angle(),f))*lerpf(va.length(),vb.length(),f)
## [param key]附着点；[param first]/[param last]母骨端点；[param start]/[param end]当前母骨。
func _map(key:String,first:String,last:String,start:Vector2,end:Vector2)->Vector2:
	if not a.has(key) or not b.has(key):return start
	var va:Vector2=a[last]-a[first] # 起始姿态母骨。
	var vb:Vector2=b[last]-b[first] # 目标姿态母骨。
	var la:Vector2=(a[key]-a[first]).rotated(-va.angle()) # 起始局部形体。
	var lb:Vector2=(b[key]-b[first]).rotated(-vb.angle()) # 目标局部形体。
	var local:Vector2=la.lerp(lb,q) # 保留横向厚度变化与透视。
	local.x*=start.distance_to(end)/maxf(lerpf(va.length(),vb.length(),q),.01)
	return start+local.rotated((end-start).angle())
## [param side]机械臂侧；[param strain]/[param time]提供失速的轻微末端颤动。
func _arm(side:String,strain:float,time:float)->void:
	var shoulder:String=side+"_shoulder" # 肩轴名称。
	var elbow:String=side+"_elbow" # 肘轴名称。
	var wrist:String=side+"_wrist" # 腕轴名称。
	var palm:String=side+"_palm" # 掌心名称。
	joints[elbow]=joints[shoulder]+_vector(a[elbow]-a[shoulder],b[elbow]-b[shoulder],q).rotated(root_angle)
	var shake:float=sin(time*31.+(1.4 if side=="near" else 0.))*strain*.014 # 机械末端微振幅。
	joints[wrist]=joints[elbow]+_vector(a[wrist]-a[elbow],b[wrist]-b[elbow],q).rotated(root_angle+shake)
	joints[palm]=_skin_map(palm,elbow,wrist,joints[elbow],joints[wrist])
## [param side]腿侧；[param ai]/[param bi]决定是否有真实换步。
func _leg(side:String,ai:int,bi:int,time:float)->void:
	var hip:String=side+"_hip" # 髋点。
	var knee:String=side+"_knee" # 膝点。
	var ankle:String=side+"_ankle" # 独立踝轴，不把鞋和小腿焊死。
	var sole:String=side+"_sole_contact" # 唯一鞋底接触点。
	var f:float=q # 两脚交替换步，中间保留承重窗口。
	if ai!=bi:f=smoothstep(.52,1.,q) if side=="near" else smoothstep(0.,.48,q)
	var target:Vector2=a[sole].lerp(b[sole],f) # 当前真实鞋底目标。
	if ai!=bi:
		target.y=lerpf(target.y,0.,smoothstep(0.,.10,q)*(1.-smoothstep(.90,1.,q)))
		var lift:float=6. if ai>=2 else 8.+minf(absf(b[sole].x-a[sole].x)*.12,12.)
		target.y-=sin(PI*f)*lift
	var shoe_axis:Vector2=surface_pose[side+"_forefoot"]-surface_pose[side+"_heel"] # 固定源鞋底方位。
	var level:float=PI if shoe_axis.x<0. else 0. # 承重时鞋底水平，失撑后回到源画鞋尖翘起角。
	var rotation:float=lerp_angle(shoe_axis.angle(),level,1.-smoothstep(3.2,3.7,time))-shoe_axis.angle()
	var offset:Vector2=(surface_pose[sole]-surface_pose[ankle]).rotated(rotation) # 独立脚踝旋转后的接地偏移。
	joints[ankle]=target-offset
	var upper:float=lerpf(a[hip].distance_to(a[knee]),b[hip].distance_to(b[knee]),q) # 大腿骨长。
	var lower:float=lerpf(a[knee].distance_to(a[ankle]),b[knee].distance_to(b[ankle]),q) # 小腿骨长。
	var branch_a:float=signf((a[ankle]-a[hip]).cross(a[knee]-a[hip])) # 连续投影膝侧。
	var branch_b:float=signf((b[ankle]-b[hip]).cross(b[knee]-b[hip]))
	if branch_a==0.:branch_a=branch_b
	if branch_b==0.:branch_b=branch_a
	joints[knee]=_ik(joints[hip],joints[ankle],upper,lower,lerpf(branch_a,branch_b,q))
	for key:String in surface_pose:
		if key.begins_with(side+"_") and (key.contains("heel") or key.contains("forefoot") or key.contains("sole") or key.contains("toe")):
			joints[key]=joints[ankle]+(surface_pose[key]-surface_pose[ankle]).rotated(rotation)
	for key:String in [side+"_knee_inner",side+"_knee_outer"]:
		if a.has(key):joints[key]=_map(key,hip,knee,joints[hip],joints[knee])
## 将真实皮肤标注投到同一母骨，确保手掌、鞋底和画面像素一致。
func _skin_map(key:String,first:String,last:String,start:Vector2,end:Vector2)->Vector2:
	var source:Vector2=surface_pose[last]-surface_pose[first] # 源皮肤骨轴。
	var local:Vector2=(surface_pose[key]-surface_pose[first]).rotated(-source.angle()) # 源皮肤附着点。
	local.x*=start.distance_to(end)/maxf(source.length(),.001)
	return start+local.rotated((end-start).angle())
## [param root]/[param tip]髋踝；[param bend]为连续投影膝侧，跨侧先接近伸直。
func _ik(root:Vector2,tip:Vector2,upper:float,lower:float,bend:float)->Vector2:
	var distance:float=maxf(root.distance_to(tip),.001) # 髋踝距离。
	var direction:Vector2=(tip-root)/distance # 大腿总体方向。
	var along:float=clampf((upper*upper-lower*lower+distance*distance)/(2.*distance),0.,upper) # 膝在轴上的投影。
	var height:float=sqrt(maxf(0.,upper*upper-along*along)) # 两段骨架的横向弯曲量。
	var perpendicular:=Vector2(-direction.y,direction.x) # 候选膝方向。
	return root+direction*along+perpendicular*height*bend
