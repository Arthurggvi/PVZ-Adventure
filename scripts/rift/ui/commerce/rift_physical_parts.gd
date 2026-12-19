## 每件实物私有的部件表。角色枢轴是连续姿态的所有者，换工艺只替换枢轴下的独立几何。
extends RefCounted
class_name RiftPhysicalParts

## 按角色及序号存放当前实物的在场节点。
var nodes:Dictionary={}

## [param role] 部件角色，[param index] 同类零件编号；单件使用 -1。
func part(role:String,index:int=-1)->Node3D:
	return nodes.get(role+str(index))

## [param parent] 承载体，[param role] 工装识别名，[param index] 排位，[param at] 本地枢轴，复用既有节点。
func pivot(parent:Node3D,role:String,index:int=-1,at:Vector3=Vector3.ZERO)->Node3D:
	var node:Node3D=part(role,index) # 各零件可单独在工序中被夹住。
	if node==null:
		node=Node3D.new()
		node.name=role.capitalize().replace(" ","")+("_"+str(index) if index>=0 else "")
		parent.add_child(node)
		nodes[role+str(index)]=node
	node.position=at
	return node

## [param role] 工装识别名，[param index] 排位，[param node] 已有真实网格或铰轴。
func bind(role:String,index:int,node:Node3D)->void:
	nodes[role+str(index)]=node

## [param role] 夹持件角色，[param before] 旧槽身份系列，[param after] 新槽身份系列；先预约原位件，再让余件随真实卡号或词条移动。
func reorder(role:String,before:Array[String],after:Array[String])->void:
	var old:Array[Node3D]=[] # 旧表在重排全部完成前保持完整。
	var used:Dictionary={} # 每个真实件只分配一个新槽。
	var mapping:Dictionary={} # 新索引到旧索引，先保留原位件。
	for i:int in before.size(): # 旧空位也有位置，但不会留下伪件。
		old.append(part(role,i))
		nodes.erase(role+str(i))
	for i:int in mini(before.size(),after.size()): # 同 ID、同位置优先，同种词条也能保留各自的实体。
		if not after[i].is_empty() and old[i]!=null and before[i]==after[i]:
			mapping[i]=i
			used[i]=true
	for i:int in after.size(): # 从余下的同身份件中接回被挪动的一枚。
		if mapping.has(i) or after[i].is_empty(): continue
		for j:int in before.size(): # 数量为实际卡片规格，最多几个槽位。
			if old[j]!=null and not used.has(j) and before[j]==after[i]:
				mapping[i]=j
				used[j]=true
				break
	for i:int in mapping: # 没有重新建模，夹持件的铭文、金工和枢轴一同移动。
		nodes[role+str(i)]=old[mapping[i]]
	for j:int in old.size(): # 已被抽走的实际旧件才退场。
		if old[j]!=null and not used.has(j):
			old[j].get_parent().remove_child(old[j])
			old[j].queue_free()

## [param role] 工装识别名，[param index] 排位；缺席时返回，移除使用延迟释放。
func retire(role:String,index:int=-1)->void:
	var key:String=role+str(index) # 记录只能指向当前在场零件。
	var node:Node3D=nodes.get(key) # 不依赖渲染树是否已经有 World3D。
	if node!=null:
		nodes.erase(key)
		node.get_parent().remove_child(node)
		node.queue_free()

## [param node] 独立枢轴；拆出旧附属件，保留枢轴当前姿势。
static func strip(node:Node3D)->void:
	for child:Node in node.get_children(): # 同帧取消旧几何绘制与遍历。
		node.remove_child(child)
		child.queue_free()

## [param parent] 关节，[param label] 换装匣识别的铸件名。
static func hardware(parent:Node3D,label:String)->Node3D:
	var node:=Node3D.new() # 每个根含完整局部形状但不含别的关节或硬件根。
	node.name=label
	node.set_meta("forge_hardware",true)
	parent.add_child(node)
	return node
