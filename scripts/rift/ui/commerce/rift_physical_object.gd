## 可连续操纵的实物。房间刷新、付费回执和工装前沿共享稳定部件，姿态归实物而非印刷数据所有。
extends Node3D
class_name RiftPhysicalObject

## 上次实际展示的权威快照。
var data:Dictionary={}
## 是否为可开合的书。
var is_book:bool=false
## 只在固定小货格使用，不建立可打开的铰链、背板装饰或加工挂点。
var sample_only: bool=false
## 小货格常驻的立体纸坯，换品类时只替换网格与正面材质。
var _sample: MeshInstance3D
## 连续姿态与对象局部受力的承载节点。
var body:=Node3D.new()
## 残余角速度，X 偏航、Y 俯仰，单位弧度每秒。
var angle_velocity:=Vector2.ZERO
## 从合拢到展开的归一化开度。
var opening:float:
	get: return _opening
	set(value):
		_opening=clampf(value,0,1)
		if is_instance_valid(_book): _book.set_amount(_opening)
## 即使实物处于换装中，也由书本自身保存开度。
var _opening:float=0.0
## 独立书壳装订总成。
var _book:RiftPhysicalBook
## 独立卡牌纸坯与安装总成。
var _card:RiftPhysicalCard
## 本实例的部件表。
var _parts:=RiftPhysicalParts.new()
## 房间反复摆货时的早退依据。
var _signature:String=""
## 刚刚接触的局部印面，前沿结束即释放引用。
var _printing:Dictionary={}

## [param facts] 新描述，[param print] 房间可复用的印版；同份同类实体原位增量更新。
func configure(facts:Dictionary,print:Texture2D=null)->void:
	var sig:=_sig(facts) # 视觉开关是印版状态的一部分。
	if body.get_parent()!=null and sig==_signature: return
	if body.get_parent()==null:
		body.name="Body"
		add_child(body)
	if sample_only:
		_configure_sample(facts,print,sig)
		return
	if not data.is_empty() and facts.get("kind")==data.get("kind") and str(facts.get("identity",""))==str(data.get("identity","")):
		_update(facts,print)
		return
	RiftPhysicalParts.strip(body)
	_card=null
	_book=null
	_parts=RiftPhysicalParts.new()
	_parts.bind("body",-1,body)
	_printing.clear()
	is_book=facts.get("kind","")=="book"
	data=facts.duplicate(true)
	_signature=sig
	if is_book:
		_book=RiftPhysicalBook.new()
		_book.name="Binding"
		body.add_child(_book)
		_book.build(facts,opening,_parts)
	else:
		_card=RiftPhysicalCard.new()
		_card.build(body,_parts,facts,print)
	_layers()

## [param facts] 货格材料，[param print] 已合成的正面，[param signature] 本次显示指纹。
## 只绘制有厚度的封板与可辨印面；星级、容量和品质刻度在货格的原生属性行展示。
func _configure_sample(facts: Dictionary,print: Texture2D,signature: String) -> void:
	var profile := RiftFinishProfile.resolve(facts) # 保留真实品阶的色板与封边。
	var book: bool=facts.get("kind")=="book" # 合拢的书仍有明显的纸帖厚度。
	var material := RiftPhysicalInk.print_mat("cover" if book else "face",facts,print) # 正面仍取用真实印花。
	var edge:Material=RiftPhysicalInk.solid(Color("cfb98f"),.02,.82) if book else RiftPhysicalFrame.edge_material(profile) # 小货格与正面共用实心截面材质。
	var bevel:float=[.012,.016,.021,.025][profile.tier] # 货格和手持卡的截面厚度一致。
	var slab := RiftPhysicalMesh.slab(2.39,3.36,.45 if book else profile.caliper,.145,bevel,profile.clipped_corners) # 同档货格复用原型体积。
	if _sample==null:
		_sample=MeshInstance3D.new()
		_sample.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF # 货格只用现成的接触半影。
		body.add_child(_sample)
	_sample.mesh=slab
	_sample.set_surface_override_material(0,material)
	_sample.set_surface_override_material(1,edge)
	_sample.set_surface_override_material(2,edge)
	is_book=book
	data=facts
	_signature=signature

## [param after] 真实回执，[param changed] 调用方的部件提示。最后以字段实际差异为准，保留未变的实物及姿态。
func apply_result(after:Dictionary,changed:Array[String]=[])->void:
	if after.is_empty(): return
	if data.is_empty() or after.get("kind")!=data.get("kind"):
		configure(after)
		return
	if changed.is_empty() and _printing.is_empty() and _signature==_sig(after): return
	_update(after,null)

## [param after] 新权威描述，[param print] 房间合版。结束暂态前沿，保留工装已经安装好的几何身份。
func _update(after:Dictionary,print:Texture2D)->void:
	for surfaces:Array in _printing.values(): # 局部压印完成后新材质接替，不留下湿润的行程。
		for mat:ShaderMaterial in surfaces: # 已卸下的旧材质也重置。
			RiftPhysicalInk.release_target(mat)
	_printing.clear()
	if is_book: _book.update(after)
	else: _card.update(after,print)
	data=after.duplicate(true)
	_signature=_sig(after)
	_layers()

## [param facts] 旧描述可缺签名，新描述附加实际档位和印版身份。
func _sig(facts:Dictionary)->String:
	return str(facts.get("signature",facts.hash()))+"|"+str(facts.get("finish_id",""))+"|"+str(facts.get("optional_rendering_disabled",false))+"|"+str(facts.get("blank",false))

## 将增量加入的独立部件放回其承载实物的工作层或货架层。
func _layers()->void:
	if not has_meta("commerce_layer"): return
	var layer:int=int(get_meta("commerce_layer")) # 由观看场地分配，离架后可以改变。
	for mesh:Node in body.find_children("*","GeometryInstance3D",true,false): # 包含新换入的嵌件和印字。
		(mesh as GeometryInstance3D).layers=layer

## [param role] 稳定角色，[param index] 零起始索引；不存在或已取出的件返回 null。
func part(role:String,index:int=-1)->Node3D:
	if role=="page" and index==-1: index=0
	return _parts.part(role,index)

## [param role] 空值或封皮指全书硬件，affix 指单块嵌片，[param index] 嵌片或单个装配位的索引。返回互不嵌套的实际铸件根。
func get_finish_hardware(role:String="",index:int=-1)->Array[Node3D]:
	var root:Node3D=body if role.is_empty() or (is_book and role=="cover") else part(role,index) # 前后板、扣座及书脊俱在书的全套换装内。
	var found:Array[Node3D]=[] # 根之间没有父子包含关系，可以独立送料。
	if root==null: return found
	for node:Node in root.find_children("*","Node3D",true,false): # 跳过皮面、纸芯和关节本身。
		if node.has_meta("forge_hardware"): found.append(node as Node3D)
	return found

## [param after] 已知结果，[param role] 要滚压的 cover、affix 或 page，[param index] 真实装配位。只准备目标印版，保留旧表面。
func begin_front(after:Dictionary,role:String,index:int=-1)->void:
	var node:=part(role,index) # 当前夹持的材质承载体。
	if node==null: return
	var next:Dictionary=RiftPhysicalCard.entry(after,false,index) if role=="affix" and after.has("affixes") and after.get("kind")!="book" else after # 书本或单独嵌片可直接提供资料。
	if next.is_empty(): return
	var key:String=role+str(index) # 作用在独立印面上。
	var mats:=_materials(node,role) # 过滤板背或相邻的另一页。
	var inputs:=RiftPhysicalInk.channels(role,next,RiftFinishProfile.resolve(next)) # 各通道同时准备。
	for mat:ShaderMaterial in mats: # 起点保持原印版本身。
		RiftPhysicalInk.target(mat,inputs)
		mat.set_shader_parameter("contact_imprint",role=="page")
		mat.set_shader_parameter("travel",0.)
	_printing[key]=mats

## [param role] 接触面的角色，[param index] 实物索引，[param progress] 0 至 1，由左向右推进。
func set_front(role:String,index:int,progress:float)->void:
	var key:String=role+str(index) # 工序可对同一书的不同页面并行压印。
	if not _printing.has(key): begin_front(data,role,index)
	for mat:ShaderMaterial in _printing.get(key,[]): # 只动本次正在改变的材料。
		mat.set_shader_parameter("travel",clampf(progress,0,1))

## [param root] 局部零件，[param role] 需要的印面；只处理由原生印刷工艺注册的材料。
func _materials(root:Node3D,role:String)->Array[ShaderMaterial]:
	var meshes:Array=root.find_children("*","MeshInstance3D",true,false) # 附件下也可承载局部印图。
	if root is MeshInstance3D: meshes.append(root)
	var result:Array[ShaderMaterial]=[] # 不在材质之间复制几何或创建依赖全局的状态。
	for obj:MeshInstance3D in meshes: # 一个书板有封皮、内衬和侧缘。
		if obj.mesh==null: continue
		for i:int in obj.mesh.get_surface_count(): # 只对有该材质角色的印面压印。
			var mat:Material=obj.get_active_material(i) # 表面可能是普通金属或纸芯。
			if mat is ShaderMaterial and mat.get_meta("plate_role","")==role and not result.has(mat): result.append(mat)
	return result

## [param retain] 是否在合拢时仍保留预热墨版；普通开书请求在合拢后释放。
func prepare_reading(retain:bool=true)->void:
	if is_instance_valid(_book): _book.prepare_reading(retain)

## 放回货架或交给成交轨道，仍展开的书保留排印直到合拢或离场。
func release_reading()->void:
	if is_instance_valid(_book): _book.release_reading()

## [param amount] 静默复原保存的开度，不播放装订声。
func set_opening_silent(amount:float)->void:
	_opening=clampf(amount,0,1)
	if is_instance_valid(_book): _book.set_amount(_opening,false)

## [param tag] 星印、词条、弹槽、书页、扣座或表面，[param index] 索引，返回对象局部坐标，零件退出后仍可取固定座口。
func anchor(tag:String,index:int=0)->Vector3:
	if not is_book: return body.transform*RiftPhysicalCard.anchor(data,tag,index)
	var node:Node3D=part("page",index) if tag=="page" else (part("clasp") if tag=="clasp" else part("front_board")) # 书页和扣舌的真实姿态。
	if node==null: return body.position
	var p:Vector3=Vector3(1.09,0,.002+float(node.get_meta("curl",0.))*1.54) if tag=="page" else (Vector3(-.14,0,.024) if tag=="clasp" else Vector3(0,0,.060)) # 平行原板的局部印面中心。
	var current:Node3D=node # 离树的装配样板也能计算自己的接触点。
	while current!=null and current!=self:
		p=current.transform*p
		current=current.get_parent() as Node3D
	return p
