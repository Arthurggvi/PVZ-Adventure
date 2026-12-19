## 冻结姿态落地后沿双肩、胸架与颈部承重变形；靴底和撑地手掌保持接触。
extends RefCounted
## 每顶点八项权重，后两项控制原画上各自独立的手臂。
var _weights:=PackedFloat64Array()
## 撑地手掌的实际网格坐标，是近侧腕甲承力时的固定支点。
var _palm:Vector2
## 远侧肩窝的实际网格坐标，是远手被拽向胸口时的铰点。
var _shoulder:Vector2

## [param uv] 是着陆网格的原画坐标；[param palm]、[param shoulder] 是同一片段上的掌根与肩窝。
func configure(uv:PackedVector2Array,palm:Vector2=Vector2.ZERO,shoulder:Vector2=Vector2.ZERO)->void:
	_palm=palm;_shoulder=shoulder
	_weights.resize(uv.size()*8)
	for i:int in uv.size(): # 按实际拓扑顺序缓存，源动作可来自任一阶段。
		var q:Vector2=uv[i];var k:int=i*8 # 原图坐标与权重写入位置。
		var arm_pin:float=smoothstep(.62,.89,q.y)*smoothstep(.49,.64,q.x)*(1.-smoothstep(.83,.93,q.x)) # 掌根固定区。
		var foot_pin:float=smoothstep(.82,.96,q.y) # 双足贴地带。
		_weights[k]=1.-smoothstep(.55,.93,q.y)
		_weights[k+1]=1.-maxf(arm_pin,foot_pin)
		_weights[k+2]=exp(-pow((q.x-.42)/.14,2.)-pow((q.y-.45)/.15,2.))
		_weights[k+3]=exp(-pow((q.x-.48)/.26,2.)-pow((q.y-.55)/.25,2.))
		_weights[k+4]=exp(-pow((q.x-.745)/.19,2.)-pow((q.y-.29)/.25,2.))
		_weights[k+5]=exp(-pow((q.x-.22)/.16,2.)-pow((q.y-.285)/.20,2.))
		var near_axis:float=lerpf(.753,.654,smoothstep(.48,.92,q.y)) # 实际前臂从肘到着地指节的轴线。
		_weights[k+6]=smoothstep(.42,.61,q.y)*(1.-smoothstep(.061,.190,absf(q.x-near_axis)))
		var far_axis:float=lerpf(.191,.077,smoothstep(.285,.52,q.y)) # 远侧悬空臂从肩窝沿护腕延伸到指尖。
		_weights[k+7]=smoothstep(.23,.36,q.y)*(1.-smoothstep(.545,.68,q.y))*(1.-smoothstep(.060,.205,absf(q.x-far_axis)))

## 在 [param base] 上按原姿态时间 [param t]、回弹 [param compression]、起身 [param rise]、负载 [param pressure] 采样。
## [param effort] 依次为支撑、剪流、远臂被卷及最后一次反撑；末项为负表示反撑失败。
func sample(base:PackedVector2Array,t:float,compression:float,rise:float,pressure:float,effort:Vector4=Vector4.ZERO)->PackedVector2Array:
	var vertices:PackedVector2Array=base.duplicate() # 本帧原生网格坐标。
	var shift:=Vector2(-18.*compression+rise*9.,37.*compression-rise*62.) # 保留原动作的下沉和二次触地。
	var draw_in:float=smoothstep(3.8,6.40,t) # 胸甲在临界静止前已被引力拉紧。
	var nod:float=smoothstep(2.28,2.63,t)-.72*smoothstep(2.72,3.18,t) # 首次落膝时头部略慢于胸架。
	var head:=Vector2(-4.8*nod+4.2*draw_in,6.8*nod-7.5*draw_in) # 临界前抬眼，保留原画脸型。
	var torso:=Vector2(-3.8*draw_in,6.8*draw_in+sin(t*6.)*pressure*1.4) # 仅在逆吸中留下低幅受力振动。
	var near_slip:float=smoothstep(2.28,2.58,t) # 首次落膝让撑地一侧肩甲先脱锁。
	var far_slip:float=smoothstep(3.65,3.99,t) # 第二次塌身才掀动远侧较轻的甲片。
	var near_shoulder:=Vector2(8.5,-4.)*near_slip+Vector2(-16.,15.)*draw_in # 先张开，再向胸口斜压。
	var far_shoulder:=Vector2(-6.5,-5.)*far_slip+Vector2(12.,9.)*draw_in # 收拢方向和撑地臂相反。
	# 下肢支点保持不动，胸肩与颈部的反向位移形成倾身、失衡、回落三个剪影。
	shift+=Vector2(-19.,-24.)*effort.x+Vector2(12.,12.)*effort.y+Vector2(14.,8.)*effort.z+Vector2(10.,-35.)*effort.w
	head+=Vector2(7.,-6.)*effort.x+Vector2(-8.,4.)*effort.z+Vector2(-5.,-7.)*effort.w
	near_shoulder+=Vector2(12.,-13.)*effort.x+Vector2(-23.,12.)*effort.y+Vector2(8.,-8.)*effort.w
	far_shoulder+=Vector2(25.,17.)*effort.z+Vector2(-12.,-6.)*effort.w
	var near_pivot:=Transform2D(.17*effort.x-.45*effort.y+.09*effort.z+.21*effort.w,Vector2.ZERO) # 腕肘围绕撑地掌根折转，剪流瞬间反向。
	near_pivot.origin=_palm-near_pivot*_palm
	var far_pivot:=Transform2D(-.48*effort.z+.08*effort.w,Vector2.ZERO) # 悬空手从身体外侧扫向胸腹，肩窝承受反扭。
	far_pivot.origin=_shoulder-far_pivot*_shoulder
	for i:int in vertices.size(): # 肩片、腰腹、颈部由同一张皮连续过渡。
		var k:int=i*8 # 当前顶点在缓存中的首个权重。
		var out:Vector2=shift*_weights[k]*_weights[k+1] # 靴、手维持原生着地点。
		out+=head*_weights[k+2]+torso*_weights[k+3]
		out+=near_shoulder*_weights[k+4]+far_shoulder*_weights[k+5]
		out+=(near_pivot*base[i]-base[i])*_weights[k+6]+(far_pivot*base[i]-base[i])*_weights[k+7]
		vertices[i]+=out
	return vertices
