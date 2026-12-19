## 低角度楔入、绷紧、脱扣过冲，再将同一片的印纹逐线转到空白书页。
extends RiftForgeSequence

## 原槽里真实的镶片。脱扣之前一直保持其原槽身份。
var source:Node3D
## 独立夹持件；与原片使用同一份造型和材质。
var lifted:Node3D
## 原镶片在卡上的实际比例。
var piece_scale:=Vector3.ONE
## 抽取回执指定的成书。
var output:Dictionary
## 成书在托架上的初始位置。
var book_origin:=Vector3.ZERO
## 受印页实际网格的平面长度，装书时读取。
var leaf_width:=0.0
## 受印页以及其可弯曲的局部原点。
var leaf:MeshInstance3D
## 逐线转印时压住片背的软辊。
var pad:Node3D

## 制备机器空白页并保留旧镶片的形状；书的品质从已保存的返回记录读取。
func setup()->void:
	formed_at=1.62
	ready_at=1.80
	source=main.part("affix",slot)
	if source!=null:
		lifted=stock.copy_part(source,temp)
		piece_scale=lifted.global_basis.get_scale()
		lifted.hide()
	output=facts.get("output",{})
	stock.prepare_book(output)
	if stock.book!=null:
		book_origin=stock.book.position
		leaf=stock.book.part("page",0) as MeshInstance3D
		if leaf!=null: leaf_width=leaf.mesh.get_aabb().size.x
	pad=rig.m.joint(temp,Vector3.ZERO)
	var pad_length:float=leaf.mesh.get_aabb().size.y*leaf.global_basis.y.length() if leaf!=null else .19 # 胶辊横跨整条实际印线。
	head.roller(pad,"TransferPad",pad_length,.043,rig.m.LEATHER)

## [param t] 工作点先沿卡面滑动，后沿面法线拔出；楔口在脱扣反冲后才转向书。
func sample(t:float)->void:
	var mount:=phase(0,.22,t) # 床托在钳尖到达前即固定，拉拔期间不升降。
	support(lerpf(bed_start,-.79,mount),phase(0,.19,t)*(1.-phase(1.56,1.78,t)),mount)
	var target:=point("affix",slot)-main.global_basis.z*.031 # 从真实印面回到已装片的基准中心。
	var axes:=tool_axes() # 固定切面，负 Z 指向纸的上沿。
	var face_axes:=main.global_basis.orthonormalized() # 复制件姿态由原卡平面派生。
	var page:=rig.site.anchor("book") # 无书时亦保留安全的工位落点。
	if stock.book!=null:
		var deliver:=phase(1.53,1.795,t) # 书扣闭合，书才进入右侧真实回收盘。
		stock.book.position=book_origin.lerp(rig.site.anchor("return")+Vector3.UP*.085,deliver)
		stock.book.rotation.x=lerpf(-1.02,-1.39,deliver)
		stock.book.set_opening_silent(.89*(1.-phase(1.35,1.595,t)))
		page=stock.book.to_global(stock.book.anchor("page",0))
	var wedge:=phase(.035,.30,t) # 楔尖从下缘沿切面插入。
	var strain:=phase(.30,.63,t) # 一只卡扣松开后，片角明显抬起。
	var release:=phase(.77,.827,t) # 与重击不同，先向外过冲然后退回夹紧高度。
	var recoil:=phase(.828,.919,t) # 弹性回拉。
	var carried:=phase(.86,1.139,t) # 夹着原片横移到页角。
	var transfer:=phase(1.14,1.35,t) # 滚贴接触线沿页宽推进。
	var over:=.197*release-.108*recoil # 钳尖与片角同步反冲。
	var rise:=.040*strain+over # 材料脱扣前只有少量行程。
	var p:=target+axes.y*rise # 真实片心。
	var lifted_axes:=face_axes.rotated(face_axes.x,.37*strain+.21*release) # 片角离卡时沿原卡下缘翻起。
	var front_u:=clampf(1.05*transfer-.025,0.,1.) # 与受印页着色器 travel 的混合中心完全相同。
	var contact:=_page_contact(front_u,page) # 同一 UV 同时驱动实物辊底与显墨界线。
	var face_rotation:=lifted_axes.slerp(contact.basis,carried) # 到达页根时嵌片已顺实际页曲面切向。
	var place:=contact.origin+contact.basis.z*(.003+.035*(1.-carried)) # 印模背面紧贴受印纸的外法线。
	p=p.lerp(place,carried)+axes.y*.15*sin(PI*carried)
	if lifted!=null:
		if t>=.30 and t<formed_at:
			if is_instance_valid(source): source.hide()
			lifted.global_transform=Transform3D(face_rotation*Basis.from_scale(piece_scale),p)
		lifted.visible=t>=.30 and t<1.35
	var tip:=p+axes.z*(.16*(1.-wedge)+.047*(1.-carried))+face_rotation.z*.008 # 刮入时钳尖沿卡，入页后沿受印件。
	var receiving_axes:=Basis(contact.basis.x,contact.basis.z,-contact.basis.y) # 页面对夹具的实际支承方向。
	var head_axes:=axes.rotated(axes.x,-.92).slerp(receiving_axes.rotated(receiving_axes.x,-.26),carried) # 抵达期间连续转向。
	drive(tip+face_rotation.z*.15*phase(1.35,1.48,t),head_axes,phase(0,.23,t)*(1.-phase(1.39,1.73,t)))
	for i:int in 2: # 分别开锁，钳口的短过冲始终夹住实物。
		var latch:=main.part("latch",slot*2+i) # 原槽位确实留空，支承不动。
		if latch!=null and not formed: latch.rotation.y=(1. if i==0 else -1.)*.82*phase(.26+i*.46,.46+i*.32,t)*(1.-phase(.88,1.03,t))
		head.joints["Jaw%d"%i].rotation.z=(1. if i==0 else -1.)*(-.24+.39*phase(.23+i*.04,.40+i*.04,t)+.07*(release-recoil)-.32*phase(1.28,1.43,t))
	var rolled:float=front_u*leaf_width*leaf.global_basis.x.length() if leaf!=null else 0. # 正交辊轴有自己的真实滚距。
	pad.global_basis=Basis(contact.basis.y,contact.basis.z,contact.basis.x).rotated(contact.basis.y,rolled/.043)
	pad.position=contact.origin+contact.basis.z*.047
	pad.visible=t>=1.14 and t<=1.35
	if stock.book!=null and not formed: stock.book.set_front("page",0,transfer)
	hit(.16,t,"wedge_scrape",target,.71)
	hit(.63,t,"tension",target,.76)
	hit(.782,t,"jaw_release",target)
	hit(1.17,t,"transfer_rub",contact.origin,.75)
	hit(1.38,t,"page_settle",page,.58)
	hit(1.58,t,"clasp_close",page,.74)

## [param u] 受印页从订口起的真实 UV 横坐标，[param fallback] 缺页时使用的世界锚；返回前沿中心的正交切平面。
func _page_contact(u:float,fallback:Vector3)->Transform3D:
	if leaf==null or leaf_width<=0.0: return Transform3D(main.global_basis.orthonormalized(),fallback)
	var bounds:=leaf.mesh.get_aabb() # 网格顶端与远端对应 UV 的 0 与 1。
	var a:=PI*u # 与实体页着色器使用同一个沿页弯曲角。
	var curl:=float(leaf.get_meta("curl",0.)) # 当前开度影响受印页拱度。
	var height:=curl*leaf_width*sin(a)*sin(.5*a) # 曲面离未弯纸面的高度。
	var slope:=curl*PI*(cos(a)*sin(.5*a)+.5*sin(a)*cos(.5*a)) # 当前接触点的精确切线斜率。
	var surface:=leaf.to_global(Vector3(bounds.position.x+leaf_width*u,bounds.get_center().y,bounds.end.z+height)) # 实际外侧的曲面点。
	var along:=(leaf.global_basis*Vector3(1,0,slope)).normalized() # 沿 UV 横轴穿过印线。
	var across:=leaf.global_basis.y.normalized() # 沿页长的辊轴。
	return Transform3D(Basis(along,across,along.cross(across)).orthonormalized(),surface)

## 房间刷新前，原槽已经正确为空，成书已经装订到真实输出档位。
func form_result()->void:
	if is_instance_valid(source): source.show()
	if not after.is_empty(): main.apply_result(after,["affix"])
	if stock.book!=null: stock.book.apply_result(output,["page","cover"])
