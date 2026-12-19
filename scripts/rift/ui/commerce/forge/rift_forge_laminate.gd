## 副卡先卸下真正的弹药，然后进入辊隙。纸芯、面层和光箔从同一咬点分开，最后侧滚封星。
extends RiftForgeSequence

## 同原卡匹配的纸芯。
var fibre:RiftMaterialDeform
## 有原卡真实立绘的面层。
var face:RiftMaterialDeform
## 分离的无印金属箔。
var foil:RiftMaterialDeform
## 无字五角胚，独立于被丢弃的原词条。
var blank:Node3D
## 星胚的两条出料导轨。
var rails:Array[Node3D]=[]
## 侧封小车伸缩臂。
var arm:Node3D
## 辊缝世界点。
var nip:=Vector3.ZERO
## 平料的实际长宽及原卡比例。
var size_xy:=Vector2.ONE
## 静止进料平面。
var sheet_axes:=Basis.IDENTITY

## 首先截取供料、真实稀有度的项目，初始化三层材性不同的材料。
func setup()->void:
	formed_at=1.65
	ready_at=1.90
	stock.prepare_ammo(facts)
	nip=rig.site.anchor("input")
	sheet_axes=Basis(Vector3.RIGHT,-.31)
	var factor:=stock.donor.scale.x if stock.donor!=null else .36 # 纸幅按副卡缩放，和辊长吻合。
	size_xy=Vector2(3.36,2.40)*factor
	fibre=_sheet("PaperCore",.029,Color("bba785"),0.0)
	face=_sheet("PrintedPly",.011,Color("c7be96"),.12)
	foil=_sheet("SeparatedFoil",.011,Color("b5915b"),.91)
	if stock.donor!=null:
		face.ink(RiftPhysicalInk.face_stock(stock.donor.data))
		RiftPhysicalInk.bind_portrait(face.sheet_material,rig.stage.prepare_print(stock.donor.data))
	face.sheet_material.set_shader_parameter("sideways_print",true)
	blank=RiftForgeCast.star(rig.m,temp,Vector3.ZERO,.081,rig.m.GOLD)
	for i:int in 2: rails.append(rig.m.rod(temp,Vector3.ZERO,Vector3.UP,.015,rig.m.BRASS,10)) # 星胚只经过无纹短槽。
	arm=rig.m.rod(temp,Vector3.ZERO,Vector3.UP,.029,rig.m.STEEL,12)
	for row:Dictionary in stock.ammo: row.seed=stock.donor.to_global(stock.donor.anchor("socket",row.index)) # 真实原始槽口。

## [param title] 层名，[param thickness] 厚度，[param tint] 材料本色，[param metal] 金属度。
func _sheet(title:String,thickness:float,tint:Color,metal:float)->RiftMaterialDeform:
	var layer:=RiftMaterialDeform.new() # 厚度侧壁与正面共同变形。
	layer.build(temp,title,size_xy,thickness,tint,metal)
	layer.global_basis=sheet_axes
	return layer

## [param t] 实际时间。轮子转角从进料距离除以半径得到。
func sample(t:float)->void:
	support(lerpf(bed_start,-.69,phase(0,.23,t)),phase(.06,.27,t)*(1.-phase(1.69,1.89,t)),phase(0,.23,t))
	var axes:=Basis(sheet_axes.y,sheet_axes.z,sheet_axes.x) # 两辊横跨副卡，吞入方向沿局部 Z。
	var active:=phase(0,.29,t)*(1.-phase(1.68,1.89,t)) # 机头只在供料位装入、卸下。
	drive(nip,axes,active)
	var feed:=phase(.44,1.25,t) # 牵引距离决定卡尾和滚筒的共同接触时刻。
	var len_x:=size_xy.x # 整张供料卡的展开长度。
	var center:=nip+sheet_axes.x*len_x*(feed-.5) # 超过咬点的纸材分流。
	var fold_x:=len_x*(.5-feed) # 同一世界咬点在滑进材料局部坐标中的位置。
	var entry:=center-sheet_axes.x*.26*(1.-phase(.30,.44,t)) # 第一角先碰辊，尾端略斜。
	if stock.donor!=null:
		var turn:=Basis(-sheet_axes.y,sheet_axes.x,sheet_axes.z) # 卡顶转到进料方向。
		var pose:=phase(.235,.44,t) # 先退出弹药，接着翻向辊隙。
		stock.donor.global_position=stock.origin.origin.lerp(entry,pose)
		stock.donor.quaternion=stock.origin.basis.orthonormalized().get_rotation_quaternion().slerp(turn.get_rotation_quaternion(),pose)
		stock.donor.visible=t<.444
	_unload(t)
	var rolling:=t>=.444 and t<1.32 and stock.donor!=null # 仅在已接近辊面时交给可形变的同版原料。
	fibre.visible=rolling
	face.visible=rolling
	foil.visible=rolling and feed>.02
	fibre.position=center
	face.position=center+sheet_axes.z*.019
	foil.position=center+sheet_axes.z*.013
	fibre.bend(fold_x,.17,-1.55,.053*sin(PI*feed))
	face.bend(fold_x,.165,-1.52,.051*sin(PI*feed))
	foil.bend(fold_x,.114,1.65,.012*sin(PI*feed))
	face.crop(-.02,1.-feed+.035)
	fibre.crop(maxf(-.02,1.-feed-.95),minf(1.02,1.-feed+.23))
	foil.crop(1.-feed,minf(1.02,1.-feed+.18))
	for i:int in 2: head.joints["Roll%d"%i].rotation.x=feed*len_x/.118*(1. if i==0 else -1.) # 两个表面在辊隙同向送纸。
	var star:=point("star",slot) # 主卡只增加星级。
	var start:=nip.lerp(star,.30)+sheet_axes.z*.10 # 无纹出料导道，与废料路径分开。
	var run:=phase(1.25,1.52,t) # 先出槽、后封边。
	blank.position=start.lerp(star,run)+sheet_axes.z*(.018+.029*sin(PI*run))
	blank.global_basis=main.global_basis.orthonormalized()
	blank.visible=t>=1.25 and t<formed_at
	for i:int in rails.size(): # 槽边在星坯下方，保留中心开口。
		var ofs:=main.global_basis.y.normalized()*(i-.5)*.14-sheet_axes.z*.013 # 左右间距。
		_span(rails[i],start+ofs,star+ofs)
		rails[i].visible=t>.93 and t<1.71
	var sealer:Node3D=head.joints.Sealer # 独立叉臂离开进料轴，到主卡作侧滚。
	var rest:=head.root.to_global(head.rests.Sealer.origin) # 安装在侧架的原点。
	var stamp:=tool_axes() # 侧滚围绕目标星位。
	var sweep:=phase(1.50,1.65,t) # 以半径换算封边转角。
	var shoe:=star+stamp.x*lerpf(-.125,.12,sweep)+stamp.y*.064 # 滚轮底部是接触线。
	sealer.global_position=rest.lerp(shoe,phase(1.28,1.50,t)*(1.-phase(1.66,1.82,t)))
	sealer.global_basis=Basis(stamp.z,stamp.y,-stamp.x).rotated(stamp.z,sweep*.245/.063)
	_span(arm,rest,sealer.global_position)
	arm.visible=t>1.28 and t<1.82
	hit(.31,t,"roller_start",nip,.63)
	hit(.445,t,"roller_feed",nip)
	hit(1.24,t,"tail_slap",nip,.68)
	hit(1.52,t,"star_seat",star,.72)
	hit(1.63,t,"edge_seal",star)

## [param t] 原始弹药件沿本槽法向退出，再进入各自的回收托位置。
func _unload(t:float)->void:
	for i:int in stock.ammo.size(): # 绝不为无弹副卡制造返回件。
		var row:Dictionary=stock.ammo[i] # 每一项对应真实回执。
		var start:Vector3=row.seed # 槽在卡未移动时的真实位置。
		var u:=phase(.018+.035*i,.235+.024*i,t) # 槽间稍微错开；全体先于吞卡。
		var piece:Node3D=row.piece # 同形装配件。
		if u<=0: continue
		if is_instance_valid(row.source): row.source.hide()
		piece.show()
		var outside:=start+stock.origin.basis.z.normalized()*.15 # 先退出卡座。
		piece.position=start.lerp(outside,smoothstep(0,.24,u)).lerp(rig.site.anchor("return")+Vector3(.12*i,.03*i,.025),smoothstep(.22,1.,u))
		hit(.052+.035*i,t,"ammo_return",piece.position,.61)

## [param beam] 单位长连杆，[param a] 固定端，[param b] 运动端。
func _span(beam:Node3D,a:Vector3,b:Vector3)->void:
	var delta:=b-a # 不让零长导臂产生无效四元数。
	beam.position=(a+b)*.5
	if delta.length_squared()>.000001: beam.quaternion=Quaternion(Vector3.UP,delta.normalized())
	beam.scale.y=maxf(.001,delta.length())

## 纸芯已分离、星坯封边才更新真实星级。
func form_result()->void:
	if not after.is_empty(): main.apply_result(after,["star"])
