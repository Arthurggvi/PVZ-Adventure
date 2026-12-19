## 已付工序独占的供料、回收件与待决纸样。只读真实材料记录，普通刷新保留已出料实体。
extends RefCounted
class_name RiftForgeStock

## 机器所属房间。
var rig:RiftForgeRig
## 退料口的世界点，供旧版取舍界面使用。
var mouth:Vector3
## 可持续至接受或保留的真实纸样。
var plate:RiftMaterialDeform
## 真实副卡或书，可能没有选用。
var donor:RiftPhysicalObject
## 抽出的书直到下一工序仍留在回收托中。
var book:RiftPhysicalObject
## 保留的出料节点包括书及每枚真实弹药。
var returns:Node3D
## 取回材料的身份与运动起点。
var ammo:Array[Dictionary]=[]
## 当次供料在固定抽屉中的原位。
var origin:=Transform3D.IDENTITY

## [param machine] 机台与其已经绘制的固定料口。
func build(machine:RiftForgeRig)->void:
	rig=machine
	mouth=rig.site.anchor("waste")

## [param facts] 经保存的材料快照；清除旧出料，抓取本次真实副料。
func prepare(facts:Dictionary)->void:
	clear()
	if is_instance_valid(returns):
		returns.hide()
		returns.queue_free()
	returns=rig.m.joint(rig,Vector3.ZERO)
	returns.name="ReturnTrayContents"
	ammo.clear()
	book=null
	donor=rig.stage.get_object("forge_material_%d"%int(facts.get("donor_slot",0)))
	if donor!=null:
		origin=donor.global_transform
		rig.stage.set_layer(donor,rig.stage.WORK)
		rig.stage.request_layout_update()

## [param facts] 副卡中本来存在的弹药，凭每枚实际索引从嵌槽取出同形实体。
func prepare_ammo(facts:Dictionary)->void:
	if donor==null: return
	for row:Dictionary in facts.get("returns",[]): # 没有回执行就没有这枚返还。
		var i:=int(row.slot) # 原插槽索引。
		var src:=donor.part("ammo",i) # 台面上真正装备的部件。
		var piece:Node3D # 原件的同形复制品在槽口交接，未安装弹药不产生动画。
		if src!=null: piece=copy_part(src,returns)
		else:
			var item:=RiftPhysicalObject.new() # 兼容较早缺少可分离挂点的实物投影。
			returns.add_child(item)
			item.configure(row.data)
			item.scale=Vector3.ONE*.073
			piece=item
		piece.hide()
		rig.stage.set_layer(piece,rig.stage.WORK)
		ammo.append({"index":i,"piece":piece,"source":src})

## [param source] 真实物件的某个可分离零件，[param parent] 本次材料架；用相同世界姿态接过该零件。
func copy_part(source:Node3D,parent:Node3D)->Node3D:
	var replica:=source.duplicate(0) as Node3D # 不带脚本或信号，材料资源与真正零件一致。
	parent.add_child(replica)
	replica.global_transform=source.global_transform
	replica.show()
	return replica

## [param output] 抽取回执的真实成书，打开的中性纸页由机器提供，并沿压印前沿获得同一纹样。
func prepare_book(output:Dictionary)->void:
	if output.is_empty(): return
	var blank:=output.duplicate(true) # 封皮和书脊按返还书的真实工艺预制，空白页不预印词条。
	blank.merge({"blank":true,"title":"","detail":"","affixes":[],"art":null,"signature":str(output.signature)+"/unprinted"},true)
	book=RiftPhysicalObject.new()
	returns.add_child(book)
	book.configure(blank)
	book.scale=Vector3.ONE*.35
	book.position=rig.site.anchor("book")
	book.rotation=Vector3(-1.02,.12,.035)
	book.set_opening_silent(.89)
	book.begin_front(output,"page",0)
	rig.stage.set_layer(book,rig.stage.WORK)

## [param facts] 当前付费候选；打印和恢复都用同一纸型。
func prepare_plate(facts:Dictionary)->void:
	plate=RiftForgeProofPlate.make(rig,facts)
	rig.stage.set_layer(plate,rig.stage.WORK)

## 返回纸样落在样架后的固定位置。
func proof_point()->Vector3:
	return rig.site.anchor("output")+Vector3.UP*.15

## [param facts] 直接还原当前待决记录，相同签名复用已经落定的纸样。
func restore(facts:Dictionary)->void:
	var sig:=str(facts.get("signature",facts.hash())) # 交易指纹，防止连续刷新换掉正在阅读的纸。
	if is_instance_valid(plate) and not plate.is_queued_for_deletion() and str(plate.get_meta("signature",""))==sig: return
	clear()
	prepare_plate(facts)
	plate.position=proof_point()
	plate.rotation=Vector3(-.64,.05,-.055)
	plate.print_to(1.02)

## 清除已离开待决状态的纸样。回收托上的出料一直保留到下一次工序。
func clear()->void:
	if is_instance_valid(plate):
		plate.hide()
		plate.queue_free()
	plate=null
