## 书扣、双角揭印、横移夹具和延迟锁片；覆盖旧词条时单独退废，不产生返还书。
extends RiftForgeSequence

## 按真实新词条形状制造的转移嵌片。
var insert:Node3D
## 揭片时被牵起的牺牲性薄载纸。
var skin:RiftMaterialDeform
## 被替换旧片的实体，沿废道离开。
var scrap:Node3D
## 旧槽中的真实物件。
var old_piece:Node3D
## 当前书在承书侧座的位置。
var book_at:=Vector3.ZERO
## 记忆嵌片真实最终比例。
var plate_scale:=Vector3.ONE

## 把已付词条的真形状放在开书工位，主卡槽内旧件可单独移出。
func setup()->void:
	formed_at=1.40
	ready_at=1.85
	book_at=rig.site.anchor("book")+Vector3.UP*.10
	var model:=pattern(after) # 样模仅用来获取真实新嵌片和三维包套。
	var result:=model.part("affix",slot) # 不以整张书或卡面纹样代替结果。
	if result!=null:
		insert=stock.copy_part(result,temp)
		plate_scale=insert.global_basis.get_scale()
	if stock.donor!=null:
		var blank:=stock.donor.data.duplicate(true) # 页上的可揭纹样同角部载纸逐渐离去。
		blank.blank=true
		stock.donor.begin_front(blank,"page",0)
	old_piece=main.part("affix",slot)
	if old_piece!=null:
		scrap=stock.copy_part(old_piece,temp)
		scrap.hide()
	skin=RiftMaterialDeform.new()
	skin.build(temp,"PeelCarrier",Vector2(.298,.159),.008,Color("ecdaa9"),.28)

## [param t] 两角先后离页，过横移最高点才朝卡槽减速、倾斜插入。
func sample(t:float)->void:
	var load:=phase(0,.25,t) # 装夹单独降到适合横移的工位。
	support(lerpf(bed_start,-.75,load),phase(.055,.265,t)*(1.-phase(1.55,1.82,t)),load)
	var axes:=tool_axes() # 固定唇先从负 X 接受嵌片。
	var target:=point("affix",slot)-axes.y*.031*main.scale.x # 从外印面回到嵌件基座。
	var source:=book_at # 真实页移动之后随页追踪。
	if stock.donor!=null:
		var seated:=phase(0,.255,t) # 承书盘在开书的同时接住书脊。
		var collect:=phase(1.48,1.82,t) # 已用完的书进入收料口。
		stock.donor.position=stock.origin.origin.lerp(book_at,seated).lerp(stock.mouth,collect)
		stock.donor.quaternion=stock.origin.basis.orthonormalized().get_rotation_quaternion().slerp(Quaternion.from_euler(Vector3(-.92,.05,.035)),seated)
		stock.donor.set_opening_silent(.92*phase(.012,.32,t)*(1.-phase(1.41,1.70,t)))
		stock.donor.visible=t<1.815
		source=stock.donor.to_global(stock.donor.anchor("page",0))
		stock.donor.set_front("page",0,phase(.32,.70,t))
	var peel:=phase(.32,.70,t) # 薄片先从远角抬起。
	var across:=phase(.70,1.12,t) # 水平方向源于真正的两个工位。
	var approach:=target-axes.x*.12+axes.y*.087 # 预留固定唇所需的水平插入距离。
	var lifted:=source+axes.y*(.014+.25*peel) # 夹头抬离时一侧页角仍被载纸牵住。
	var p:=lifted.lerp(approach,across)+axes.y*.090*sin(PI*across) # 横移期间惯性引起单一小摆。
	p=p.lerp(target,phase(1.12,1.335,t))
	var plane:=main.global_basis.orthonormalized() # 用物理厚度构建横向入槽姿态。
	var lean:float=.42*peel*(1.-across)-.22*sin(across*TAU)-.18*across*(1.-phase(1.22,1.34,t)) # 经过死点后才落平。
	if insert!=null:
		insert.global_transform=Transform3D(plane.rotated(plane.y,lean)*Basis.from_scale(plate_scale),p)
		insert.visible=t>=.23 and t<formed_at
	skin.position=p-axes.y*.013
	skin.global_basis=plane.rotated(plane.y,lean)
	skin.bend(-.092+.15*peel,.068,1.05*sin(PI*peel),.049*sin(PI*phase(.39,.70,t)))
	skin.visible=t>=.29 and t<.73
	if scrap!=null and t>=.73 and t<formed_at:
		old_piece.hide()
		var discard:=phase(.76,1.075,t) # 旧件落入废道，绝不进入回收书格。
		scrap.position=target.lerp(stock.mouth,discard)+axes.y*.14*sin(PI*discard)
		scrap.visible=discard<1.
	drive(p+axes.y*(.005+.15*phase(1.41,1.55,t)),axes,phase(.06,.32,t)*(1.-phase(1.50,1.82,t)))
	for side:int in 2: # 夹纸两角分开闭合，动作定义在各自铆销下。
		var g:=phase(.31+.064*side,.47+.063*side,t)*(1.-phase(1.40,1.51,t)) # 夹持区间覆盖横移全程。
		head.joints["Jaw%d"%side].rotation.z=(-1. if side==0 else 1.)*(.19-.31*g)
		var latch:=main.part("latch",slot*2+side) # 两只实际片锁相差五十毫秒落下。
		if latch!=null: latch.rotation.y=(1. if side==0 else -1.)*.82*phase(.70,.85,t)*(1.-phase(1.268+.050*side,1.323+.050*side,t))
	hit(.070,t,"clasp_open",source,.55)
	hit(.378,t,"paper_peel",source)
	hit(.78,t,"plate_slide",p,.57)
	hit(1.313,t,"latch_first",target,.80)
	hit(1.365,t,"latch_second",target)
	hit(1.73,t,"book_collect",stock.mouth,.52)

## 新件在爪中已落平以后，才将胚件交接给稳定槽位。
func form_result()->void:
	if is_instance_valid(old_piece): old_piece.show()
	if not after.is_empty(): main.apply_result(after,["affix"])
	var result:=main.part("affix",slot) # 同一个槽位可能复用旧支架。
	if result!=null: result.show()
