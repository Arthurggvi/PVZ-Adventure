## 热辊按实际工件宽度推进，纸芯、页铰和卡身不换实例。只有实际跨档才开五金送料匣。
extends RiftForgeSequence

## 工件表面的角色和局部索引。
var role:String
## 单张书封用 -1，嵌件使用真实槽号。
var index:int
## 当前工件自己的覆箔尺寸。
var area:=Vector2.ONE
## 唯一的透明载膜脚本与本次实际收卷网格。
const Foil:=preload("res://scripts/rift/ui/commerce/forge/rift_forge_foil.gd")
## 透明载膜和可弯卷的金属边。
var film: Foil
## 四只独立外围定位夹。
var clamps:Array[Node3D]=[]
## 跨档分支的真实装配工具，同档为空。
var kit:RiftForgeExchange
## 硬件装配所需的额外工作时间。
var delay:=0.0

## 组合实际旧、新品质，分别选择装订夹具或微型镶片框。
func setup()->void:
	role="cover" if main.is_book else "affix"
	index=-1 if main.is_book else slot
	var old:Dictionary=before if main.is_book else RiftPhysicalCard.entry(before,false,slot) # 词条工艺永远取嵌片本身。
	var next:Dictionary=after if main.is_book else RiftPhysicalCard.entry(after,false,slot) # 新品质已保存，可跨档或仅增加同档细刻。
	if int(old.get("rarity",0))!=int(next.get("rarity",0)):
		delay=.48
	formed_at=1.60+delay
	ready_at=1.90+delay
	area=(Vector2(2.30,3.16) if main.is_book else Vector2(.311,.157))*main.scale.x
	film=Foil.new()
	film.build(temp,area,.0022 if main.is_book else .0008)
	main.begin_front(after,role,index)
	for i:int in 4: # 书后封由床托支承；嵌片边夹不压到相邻卡槽。
		var clamp:=rig.m.joint(temp,Vector3.ZERO) # 小夹框独立对准指定边缘。
		clamp.name="GaugeClamp%d"%i
		var sign_x:float=-1. if i%2==0 else 1. # 压脚从外缘向内伸。
		var points:=PackedVector2Array([Vector2(0,.065),Vector2(sign_x*.04,.13),Vector2(sign_x*.108,.135),Vector2(sign_x*.14,.09),Vector2(sign_x*.13,-.10),Vector2(sign_x*.085,-.12),Vector2(sign_x*.081,.026),Vector2(0,.019)]) # 叉口沿板边夹紧上下表面。
		RiftForgeCast.casting(rig.m,clamp,"EdgeDog",Vector3.ZERO,points,.072,rig.m.STEEL)
		rig.m.bolt(clamp,Vector3(sign_x*.092,.095,.042),.033)
		clamps.append(clamp)

## [param t] 工序实际时刻，换五金期间保持热辊在止动位。
func sample(t:float)->void:
	var s:=t-minf(maxf(0.,t-.32),delay) # 先完整合书、坐实后托，才停在装配位等候送料。
	var seat:=phase(0,.29,s) # 将书压在后托，嵌片只拉紧主卡边爪。
	var angle:=lerpf(bed_start,-1.01 if main.is_book else -.73,seat) # 两套工装具有不同掠射角。
	support(angle,phase(0,.32,s)*(1.-phase(1.60,1.88,s)),seat)
	var axes:=tool_axes() # 热辊局部 Z 指向工件纵长方向。
	var target:=point("surface" if main.is_book else "affix",slot) # 副书不是被淬质主件。
	if delay>0. and t>=.32 and not formed:
		if kit==null:
			kit=RiftForgeExchange.new()
			kit.build(self,pattern(after),role,index)
		kit.sample(t-.32)
	var lay:=phase(.32,.60,s) # 先铺入并拉平。
	var roll:=phase(.60,1.32,s) # 轴心速度与接触线同步。
	var peel:=phase(1.32,1.60,s) # 收箔轴卷回载膜。
	var retreat:=phase(1.60,1.88,s) # 金属框卸力。
	var front:=target+axes.x*(roll-peel-.5)*area.x # 前行热压、回程揭箔；实际收箔轴始终随弯折前沿运动。
	var small:=.47 if not main.is_book else 1. # 微型嵌件使用窄辊与小压脚。
	drive(front+axes.y*(.15*(1.-lay)+.009+.15*retreat),axes,phase(.08,.43,s)*(1.-retreat))
	head.root.scale=Vector3(small,small,area.y/.42)
	rig.at(rig.selected,head.root.position)
	head.joints.HotRoll.rotation.z=-(roll-peel)*area.x/(.077*small)
	head.joints.Takeup.rotation.z=peel*area.x/(.058*small)
	head.joints.Carriage.position.x=.017*sin(PI*lay)
	film.visible=s>=.30 and s<1.605
	film.global_basis=main.global_basis.orthonormalized()
	film.position=target+axes.y*(.012+.07*(1.-lay))+axes.x*(lay-1.)*.19
	var reel:Node3D=head.joints.Takeup # 从真实收箔轴读卷心；落床厚度、书与嵌件尺度均得到保留。
	film.wind(lay,roll,peel,reel.global_position,.058*small,rig.stage.active_camera)
	if not formed: main.set_front(role,index,roll)
	for i:int in clamps.size(): # 压紧时只碰书边或本槽两端。
		var side:=Vector2(-1 if i%2==0 else 1,-1 if i<2 else 1) # 四个角相互独立。
		var dog:=clamps[i] # 退夹留出取件空间。
		var open:=1.-phase(.015,.30,s)+retreat # 离边距离。
		dog.global_position=target+axes.x*side.x*(area.x*.51+open*.16*small)+axes.z*side.y*(area.y*.47)+axes.y*.045*open
		dog.global_basis=axes*Basis.from_scale(Vector3.ONE*small)
		dog.visible=s<1.86
	if stock.donor!=null:
		var feed:=phase(.09,.53,s) # 只有权威选择了折价书，侧槽才进书。
		stock.donor.position=stock.origin.origin.lerp(rig.site.anchor("input"),feed)
		stock.donor.visible=feed<1.
	hit(.14,s,"frame_clamp",target,.61)
	if kit!=null:
		hit(.365,t,"hardware_feed",rig.site.anchor("input"),.72)
		hit(.668,t,"hardware_seat",target,.88)
	hit(.39,s,"foil_tension",target,.60)
	hit(.605,s,"hot_roll",front,.91)
	hit(1.325,s,"foil_peel",front)
	hit(1.74,s,"frame_release",target,.58)

## 涂层前沿已走完，真实新档零件接过安装工装，保持原书纸芯和铰链。
func form_result()->void:
	if kit!=null:
		kit.finish()
		kit.seq=null
		kit=null
	if not after.is_empty(): main.apply_result(after,[role])
