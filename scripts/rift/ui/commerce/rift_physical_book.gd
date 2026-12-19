## 布面硬壳精装书。书帖、双面展示纸与铰轴保留身份，工艺变化只替换封皮印刷和可拆包件。
extends Node3D
class_name RiftPhysicalBook

## 双页版式共用词条的正式展示资料。
const Pages=preload("res://scripts/rift/ui/commerce/rift_physical_book_pages.gd")
## 只有选中或开启的书才持有一张双页墨版。
var _folio:Pages
## 尚在检视托上的书在短暂合拢时保留墨版，退回货架合拢后释放。
var _keep_folio:bool=false
## 随精装开合展露的订线底部。
var gutter: Node3D

## 装订内侧的真铰轴，封板和所有封面五金同轴。
var hinge:Node3D
## 与厚页块分开的薄页。
var leaves:Array[MeshInstance3D]=[]
## 独立的扣舌轴。
var latch:Node3D
## 全书固定部件索引。
var pieces:RiftPhysicalParts
## 书封、后封与书芯的网格。
var boards:Array[MeshInstance3D]=[]
## 上一轮归一化开度。
var last_amount:float=-1
## 上一份工艺与铭文快照。
var previous:Dictionary={}

## [param facts] 当前书目，[param initial] 静默安装的开度，[param registry] 供夹具与书封共享的角色表。
func build(facts:Dictionary,initial:float=0.0,registry:RiftPhysicalParts=null)->void:
	pieces=registry if registry else RiftPhysicalParts.new()
	hinge=pieces.pivot(self,"cover",-1,Vector3(-1.10,0,.216))
	var lid:=pieces.pivot(hinge,"front_board",-1,Vector3(1.10,0,0)) # 封板中心与书脊转轴位置不同。
	var back:=pieces.pivot(self,"back_cover",-1,Vector3(0,0,-.219)) # 后板背面朝 -Z。
	back.rotation.y=PI
	var stock:=pieces.pivot(self,"pages",-1,Vector3(-1.085,0,0)) # 厚书帖由订线约束，开合幅度很小。
	var block:=pieces.pivot(stock,"stock_center",-1,Vector3(1.085,0,0)) # 页块的几何中心与订口分离。
	pieces.pivot(self,"spine",-1,Vector3(-1.152,0,0))
	latch=pieces.pivot(self,"clasp",-1,Vector3(1.173,-.15,.305))
	var board:=RiftPhysicalMesh.slab(2.39,3.36,.110,.087,.019) # 实体板芯在装配分支中不释放。
	boards.append(RiftPhysicalMesh.mount(lid,board,Vector3.ZERO,[]))
	boards.append(RiftPhysicalMesh.mount(back,board,Vector3.ZERO,[]))
	boards.append(RiftPhysicalMesh.mount(block,RiftPhysicalMesh.slab(2.25,3.20,.302,.064,.013),Vector3.ZERO,[]))
	gutter=pieces.pivot(self,"gutter",-1,Vector3(-1.103,0,.174))
	RiftBookBinding.signatures(gutter)
	var shape:=RiftPhysicalMesh.shared(&"book_leaf",_page) # 所有书沿用同一个双面纸模；曲率仍由各页控制。
	for i:int in 2: # 编号 0 保持为工坊真正的工艺接触页。
		var sheet:=RiftPhysicalMesh.mount(self,shape,Vector3(-1.085,0,.155+.005*i),[]) # 闭合时留出封板内衬的净空。
		sheet.name="DisplayLeaf_"+str(i)
		sheet.custom_aabb=AABB(Vector3(-.03,-1.59,-.34),Vector3(2.24,3.18,.68))
		pieces.bind("page",i,sheet)
		leaves.append(sheet)
	update(facts)
	set_amount(initial,false)

## [param facts] 真实书籍结果。保留板芯、书帖、页片及开度，只有跨档时换装完整五金。
func update(facts:Dictionary)->void:
	var profile:=RiftFinishProfile.resolve(facts) # 当前书记载的质量分数。
	var finish:bool=previous.is_empty() or previous.get("rarity")!=facts.get("rarity") # 同档升质不安装新硬件。
	var lid:=pieces.part("front_board") # 独立于铰轴的前封真正中心。
	var back:=pieces.part("back_cover") # 后封有自己的反向面。
	var block:=pieces.part("stock_center") # 厚页块的实体原点。
	if finish:
		var skin:=RiftPhysicalInk.hardware(profile.enamel.lightened(.09),.025,.83,3) # 板缘包皮。
		var stock:=RiftPhysicalInk.solid(Color("cfb98f"),0,.87) # 留得见纸张边芯。
		for i:int in 2: # 前后板对开时皆露出内衬纸。
			boards[i].set_surface_override_material(1,RiftPhysicalInk.print_mat("endpaper",facts))
			boards[i].set_surface_override_material(2,skin)
		boards[2].set_surface_override_material(1,stock)
		boards[2].set_surface_override_material(2,stock)
		RiftPhysicalFrame.install(lid,pieces,profile,.056)
		RiftPhysicalFrame.install(back,pieces,profile,.056,true)
		RiftBookBinding.spine_finish(pieces.part("spine"),profile)
		RiftBookBinding.fore_edge(pieces.pivot(block,"fore_edge"),profile)
		RiftBookBinding.clasp(latch,profile)
		var clasp_seat:=pieces.pivot(self,"clasp_seat",-1,Vector3(1.173,-.15,.015)) # 后封包边上的固定扣座。
		var keeper:=pieces.pivot(lid,"keeper",-1,Vector3(1.173-.164*(1.+profile.tier*.13),-.15,.056)) # 钩眼与闭合的闩舌对齐。
		RiftBookBinding.keeper_set(clasp_seat,keeper,profile)
		var front:=pieces.pivot(lid,"emblem",-1,Vector3(0,.256,.059)) # 浮雕章圈让出词条的真实类别图章。
		RiftPhysicalParts.strip(front)
		RiftBookBinding.cover_mark(front,profile)
		var rear:=pieces.pivot(back,"back_emblem",-1,Vector3(0,0,.064)) # 后板与装订背章成对安装。
		RiftPhysicalParts.strip(rear)
		RiftPhysicalFrame.emblem(rear,profile,1.82)
	var reink:bool=finish or previous.get("affixes")!=facts.get("affixes") or previous.get("quality")!=facts.get("quality") or previous.get("blank")!=facts.get("blank") or previous.get("optional_rendering_disabled")!=facts.get("optional_rendering_disabled") # 墨迹与刻线是局部更新。
	if reink:
		boards[2].set_surface_override_material(0,RiftPhysicalInk.print_mat("page",facts))
		boards[0].set_surface_override_material(0,RiftPhysicalInk.print_mat("cover",facts))
		boards[1].set_surface_override_material(0,RiftPhysicalInk.print_mat("book_back",facts))
		for i:int in leaves.size(): # 每页保留独立曲率，初始前后纸面相同厚度。
			var leaf:=leaves[i] # 索引决定哪一面在展开后供阅读。
			for side:int in 2: # 两面不同的印版，页背和书芯不会复印同一图。
				var layout:int=1 if i==0 and side==0 else (2 if i==1 and side==1 else 0) # 右正页、左背页和书帖素面。
				var mat:=RiftPhysicalInk.print_mat("page",facts,null,layout) # 仅右正页与压印工位联通。
				mat.set_shader_parameter("flexible",true)
				mat.set_shader_parameter("curl",float(leaf.get_meta("curl",0.)))
				leaf.set_surface_override_material(side,mat)
		var ticks:=pieces.pivot(self,"quality_ticks",-1,Vector3(-1.151,0,.267)) # 品质刻线独立于脊箍，不会改造书芯。
		RiftBookBinding.quality(ticks,facts)
	if finish or previous.get("title")!=facts.get("title"):
		var title:=pieces.pivot(lid,"title",-1,Vector3(0,-.878,.060)) # 避开包角、书扣和书脊槽。
		RiftPhysicalParts.strip(title)
		RiftPhysicalCard.title_on(title,str(facts.get("title","")),Vector3.ZERO,.192,1.65,RiftPhysicalInk.folio_font(650))
	previous=facts.duplicate(true)
	if reink:
		if bool(previous.get("blank",false)):
			_drop_folio()
		elif is_instance_valid(_folio):
			_folio.typeset(previous)
			_bind_spread()
		elif _keep_folio or last_amount>.055:
			prepare_reading(false)

## [param retain] 是否在当前检视结束前保留墨版。货架上从未检查的合拢书不分配额外缓冲。
func prepare_reading(retain:bool=true)->void:
	_keep_folio=_keep_folio or retain
	if is_instance_valid(_folio) or bool(previous.get("blank",false)) or not is_inside_tree(): return
	_folio=Pages.new()
	_folio.name="PrintedSpread"
	add_child(_folio)
	_folio.rendered.connect(_bind_spread)
	_folio.typeset(previous)

## 转出检视托后停止保留。若书页还在画面上，等它实际合拢再释放。
func release_reading()->void:
	_keep_folio=false
	if last_amount<=0.: _drop_folio()

## 先解开所有材料对画布纹理的引用，再释放临时渲染目标。
func _drop_folio()->void:
	if not is_instance_valid(_folio): return
	var old:=_folio # 旧画布可能还在等最后一次重印的帧尾。
	_folio=null
	_bind_spread()
	old.queue_free()

## 两张有字的纸面使用同一份墨版；静默合拢回架后可立即撤走引用。
func _bind_spread()->void:
	var available:bool=is_instance_valid(_folio) and _folio.has_ink # 第一次画布绘制完成前始终取素纸。
	var texture:Texture2D=_folio.get_texture() if available else null # 直接取样渲染目标，不读回显存。
	for i:int in leaves.size(): # 底页取正面，上页只在翻左时取背面。
		var mat:=leaves[i].get_surface_override_material(i) as ShaderMaterial # 白色纸芯与封皮不绑定墨版。
		mat.set_shader_parameter("spread_ink",texture)
		mat.set_shader_parameter("spread_present",available)

## [param amount] 归一化开度，[param audible] 是否由实际过点触发拟音。正程先解扣，逆程先落页再合板。
func set_amount(amount:float,audible:bool=true)->void:
	if is_equal_approx(last_amount,amount): return
	if amount>.055 and not is_instance_valid(_folio): prepare_reading(false)
	if amount<=0. and not _keep_folio: _drop_folio()
	if audible and last_amount>=0:
		_book_cue(amount,.094,"clasp")
		_book_cue(amount,.268,"leather")
		_book_cue(amount,.707,"paper")
	last_amount=amount
	var release:float=smoothstep(0.,.181,amount) # 闩舌先从书扣滑开，然后离开封面。
	var cover:float=smoothstep(.075,.972,amount) # 硬板带动薄纸，接近摊开时先落定。
	var turn:float=smoothstep(.154,1.0,amount) # 纸页在中段稍滞后，前后两程的角速度均连续。
	var stock:float=smoothstep(.23,.930,amount) # 右侧厚书帖随订口轻抬。
	hinge.rotation.y=-deg_to_rad(164.)*cover
	latch.rotation.y=deg_to_rad(110.)*release
	latch.position.z=.305+.026*sin(PI*release)
	pieces.part("pages").rotation.y=-.019*stock
	gutter.position.z=lerpf(.173,.291,smoothstep(.405,.953,amount))
	leaves[0].rotation.y=-.019*stock
	leaves[1].rotation.y=-deg_to_rad(157.)*turn
	leaves[1].position.z=lerpf(.160,.279,smoothstep(.410,.963,amount))
	for i:int in leaves.size(): # 硬壳先走，翻纸向内屈起，远端缓慢回落。
		var leaf:=leaves[i] # 与读稿和工坊压辊共享真实曲率。
		var curve:float=.008*sin(PI*stock) if i==0 else -.122*sin(PI*turn) # 纸页拱向内面，避开正在转动的硬封。
		if curve==float(leaf.get_meta("curl",0.)): continue
		leaf.set_meta("curl",curve)
		for side:int in 2: # 带字的那一面也用同一个变形网格。
			leaf.get_surface_override_material(side).set_shader_parameter("curl",curve)

## [param amount] 当前开度，[param threshold] 拟音对应的运动点，[param kind] 接触材质。
func _book_cue(amount:float,threshold:float,kind:String)->void:
	if (last_amount<threshold and amount>=threshold) or (last_amount>=threshold and amount<threshold):
		_material_sound(kind)

## [param kind] 书扣、皮革或纸张的接触材质。
func _material_sound(kind:String)->void:
	var sfx:=AudioStreamPlayer.new() # 随实物释放的短音。
	sfx.stream=load("res://assets/rift/ui/commerce/sfx/rift_physical_"+kind+".ogg")
	sfx.bus=&"SFX"
	sfx.volume_db=-10.0 if kind=="paper" else -12.0
	add_child(sfx)
	sfx.finished.connect(sfx.queue_free)
	sfx.play()

## 返回书脊固定的双面纸模。正反印面独立 UV，沿页宽分二十段以形成自由边弯曲。
static func _page()->ArrayMesh:
	var mesh:=ArrayMesh.new() # 右页正面保持为工装需要的材质面 0。
	for side:int in [1,-1]: # 双面法线相反，文字由各自的 UV 指向读者。
		var st:=SurfaceTool.new() # 不在翻页帧重建网格。
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i:int in 20: # 自装订内缘到纸口，弯曲沿横向连续。
			var corners:Array[Vector2]=[Vector2(i,0),Vector2(i+1,0),Vector2(i+1,1),Vector2(i,0),Vector2(i+1,1),Vector2(i,1)] # 面片提交到 Godot 的顺时针正面。
			if side<0: corners.reverse()
			for p:Vector2 in corners: # 位移和弯曲导数由着色器统一计算。
				var u:float=p.x/20. # 自订口向书口的距离比例。
				st.set_normal(Vector3(0,0,side))
				st.set_uv(Vector2(u if side>0 else 1.-u,p.y))
				st.add_vertex(Vector3(2.18*u,(.5-p.y)*3.10,side*.0009))
		st.commit(mesh)
	return mesh
