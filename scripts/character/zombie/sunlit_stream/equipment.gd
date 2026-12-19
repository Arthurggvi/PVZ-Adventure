## 竹节、弦线和透光容器的装配。局部坐标与战场一致，竿端、浮标、瓶塞和信纸可以各自离手。
extends RefCounted

## 装束与漂流残片共用的小图集。
const Parts := preload("res://scripts/character/zombie/sunlit_stream/art.gd")
## 以整条溪流最后一遍合成为折射源，图鉴不依赖战场。
const GLASS := preload("res://shaders/adventure/sunlit_stream/bottle.gdshader")

## 挂载一段 [param width] 像素宽的 [param tint] 色线，端点由 [param parent] 下的局部骨骼计算。
static func line(parent: Node2D, width: float, tint: Color) -> Line2D:
	var band := Line2D.new() # 竹节边缘、钓丝和细柄共用圆端。
	band.width = width
	band.default_color = tint
	band.begin_cap_mode = Line2D.LINE_CAP_ROUND
	band.end_cap_mode = Line2D.LINE_CAP_ROUND
	band.joint_mode = Line2D.LINE_JOINT_ROUND
	band.antialiased = true
	parent.add_child(band)
	return band

## 把 [param count] 条独立的圆头直线挂到 [param parent] 下，按原来的叠色顺序一次提交。
static func strokes(parent: Node2D, count: int) -> MultiMesh:
	var layer := MultiMeshInstance2D.new() # 角色正身和倒影共用这批笔画。
	var ink := ShaderMaterial.new() # 距离场在每个目标的真实像素尺度上计算抗锯齿。
	ink.shader = preload("res://shaders/adventure/sunlit_stream/stroke.gdshader")
	layer.material = ink
	var batch := MultiMesh.new() # 每个实例只占线段外接矩形。
	batch.transform_format = MultiMesh.TRANSFORM_2D
	batch.use_colors = true
	batch.use_custom_data = true
	batch.mesh = QuadMesh.new()
	batch.instance_count = count
	layer.multimesh = batch
	parent.add_child(layer)
	return batch

## 在 [param batch] 的第 [param index] 层写入从 [param a] 到 [param b] 的圆头线。[param width] 为原画像素宽，[param tint] 为原画色。
static func stroke(batch: MultiMesh, index: int, a: Vector2, b: Vector2, width: float, tint: Color) -> void:
	var length := a.distance_to(b) # 两个圆心的间距，不含端帽。
	var along := a.direction_to(b) # 局部长轴。
	var side := Vector2(-along.y,along.x) # 局部短轴。
	var span := width+4. # 两侧各留两像素给缩放后的边缘覆盖。
	batch.set_instance_transform_2d(index,Transform2D(along*(length+span),side*span,(a+b)*.5))
	batch.set_instance_color(index,tint)
	batch.set_instance_custom_data(index,Color(.5*length,.5*width,.0,.0))

## [param parent] 中由 [param a] 到 [param b] 的直柄。用 [param core] 着色，[param width] 决定竹节大小。
static func stem(parent: Node2D, a: Vector2, b: Vector2, core: Color, width: float) -> void:
	var joints := ceili(a.distance_to(b)/25.)-1 # 保持原杆长与节数的关系。
	var batch := strokes(parent,3+2*joints) # 轮廓、主色、高光，另加每节两道色线。
	stroke(batch,0,a,b,width+2.3,Color("241a13"))
	stroke(batch,1,a,b,width,core)
	var dir := (b-a).normalized() # 握杆侧边的亮线。
	var side := Vector2(-dir.y,dir.x)*width*.45 # 横向竹节。
	stroke(batch,2,a+side*.52,b+side*.52,width*.21,core.lightened(.49))
	for i: int in range(1,joints+1): # 各关节在杆身上留一圈浅黄和深褐色。
		var center := a+dir*float(i)*23. # 节心。
		stroke(batch,2*i+1,center-side,center+side,1.8,Color("47351e"))
		stroke(batch,2*i+2,center+dir-side,center+dir+side,.93,Color("fecc6d"))

## [param parent] 下加入半透明的 [param key]，可选 [param background] 始终由当前战场持有。
static func vessel(parent: Node2D, key: StringName, background: Texture2D) -> Sprite2D:
	var sprite := Parts.piece(parent,key) # 仅处理器壁，信纸和虫子分开运动。
	var shader := ShaderMaterial.new() # 只给这一只容器修改转角。
	var region: Rect2 = Parts.CUTS[key][0] # 图集逻辑像素。
	var size := Parts.SHEET.get_size()/3. # 用原稿尺寸换算，兼容不同布局。
	shader.shader = GLASS
	shader.set_shader_parameter(&"crop",Vector4(region.position.x/size.x,region.position.y/size.y,region.size.x/size.x,region.size.y/size.y))
	shader.set_shader_parameter(&"lamp",1. if key==&"jar" else 0.)
	if background!=null:
		shader.set_shader_parameter(&"creek",background)
		shader.set_shader_parameter(&"filled",true)
	sprite.material = shader
	return sprite

## 给 [param vessel_sprite] 补上 [param background]，只有正式战场才会持有局部水面。
static func reflect(vessel_sprite: Sprite2D, background: Texture2D) -> void:
	if not is_instance_valid(vessel_sprite):
		return
	var shader := vessel_sprite.material as ShaderMaterial # 不替换角色生命组件可能设置的裁切材质。
	if shader!=null and shader.shader==GLASS:
		shader.set_shader_parameter(&"creek",background)
		shader.set_shader_parameter(&"filled",true)

## [param parent] 的几何中心放一团 [param size] 像素宽的 [param color] 柔光；镜像由场景单独取样。
static func light(parent: Node2D, size: float, color: Color) -> Sprite2D:
	var halo := Sprite2D.new() # 径向明度纹理由整套装束复用。
	halo.texture = preload("res://resources/adventure/sunlit_stream_glow.tres")
	halo.scale = Vector2.ONE*size/64.
	halo.self_modulate = color
	parent.add_child(halo)
	return halo

## 创建一捆独立的漂流竹排，按 [param index] 区分靠岸和远岸的明度与伸出量。
static func culm(parent: Node2D, index: int) -> Sprite2D:
	var cane := Parts.piece(parent,&"bamboo") # 端口不齐，避免整排折断时像一张图。
	cane.position = Vector2(sin(float(index)*3.7)*4.,-8.+float(index)*4.2)
	cane.self_modulate = Color.WHITE.darkened(.044*float(4-index))
	cane.scale *= Vector2(.95,.87)
	return cane
