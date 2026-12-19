## 盆栽短效使用的米制道具。静态网格和色料在首次动作中装配，同一场景内共享。
extends RefCounted

## 莲蓬喷头的实际出水位置，相对壶体轴心。
const POUR_TIP := Vector3(.309, .116, 0.)

## 不携带动画状态的道具零件，可由多个短效共享。
static var _shapes: Dictionary[StringName, Mesh] = {}
## 道具使用的固定色料。卡片上的具体植物贴图由中奖实例持有。
static var _paints: Dictionary[StringName, StandardMaterial3D] = {}


## 与家园其他绘制资源同批释放。
static func release_shared_art() -> void:
	_shapes.clear()
	_paints.clear()


## 在 [param parent] 装配有中空注水口、拱形把手和多孔莲蓬头的搪瓷水壶。
static func watering_can(parent: Node3D) -> Node3D:
	var can := Node3D.new() # 壶身中心也是倾倒时的枢轴。
	can.name = &"Can"
	parent.add_child(can)
	var enamel := _paint(&"enamel", Color("#529d8a"), .31, .09) # 海绿釉承接陶盆的青色釉带。
	var green := _paint(&"seam", Color("#306d66"), .45, .11) # 壶底翻边、内壁及小接缝用深釉。
	var cream := _paint(&"cream", Color("#fff0c6"), .32, .13) # 把手小握段与壶身两端的暖色收边。
	var brass := _paint(&"spout", Color("#d3a965"), .34, .4) # 喷头的暖色金属。
	var hole := _paint(&"hole", Color("#253b36"), .69) # 喷孔和入水腔暗面。
	var shell := _part(can, &"EnamelShell", _can_shell(), enamel) # 搪瓷外轮廓随光照显露中段鼓肚和上下倒圆。
	shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	var grip := _part(can, &"SideHandle", _torus(&"handle", .070, .103), enamel, Vector3(-.143, -.003, 0.)) # 把手中空，可见上下两个落点。
	grip.rotation.x = PI * .5
	grip.scale.z = 1.12
	_part(can, &"BaseHem", _torus(&"can_foot", .088, .114), green, Vector3(0., -.074, 0.), Vector3(1.0, .67, .81))
	_part(can, &"EnamelBand", _torus(&"can_band", .128, .142), cream, Vector3(0., -.032, 0.), Vector3(1.0, .45, .81))
	_part(can, &"MouthLip", _torus(&"can_lip", .051, .069), cream, Vector3(0., .089, 0.), Vector3(1.0, .75, .81))
	_part(can, &"MouthInside", _cylinder(&"can_mouth", .051, .047, .008), hole, Vector3(0., .059, 0.), Vector3(1., 1., .81))
	_pipe(can, &"TaperedSpout", Vector3(.096, -.050, 0.), Vector3(.261, .078, 0.), .040, .018, enamel)
	_pipe(can, &"RoseCollar", Vector3(.247, .066, 0.), Vector3(.271, .086, 0.), .024, .019, green)
	_pipe(can, &"PerforatedRose", Vector3(.266, .083, 0.), POUR_TIP, .020, .041, brass)
	var normal := (POUR_TIP - Vector3(.266, .083, 0.)).normalized() # 喷孔沿着同一出水圆面排开。
	var rim_axis := Vector3(0., 0., 1.) # 圆面上与壶宽同向的切线。
	var rim_up := normal.cross(rim_axis) # 另一轴在出水面内，跟着水壶倾倒。
	for index: int in 7: # 中间一孔及外圈六孔可使喷头在掠过镜头时仍可识别。
		var angle := float(index) * TAU / 6. # 喷口外圈为等距六孔。
		var spread := Vector3.ZERO if index == 6 else (rim_axis * cos(angle) + rim_up * sin(angle)) * .025 # 中孔落在原点。
		_part(can, &"Nozzle", _orb(&"fine", 8, 5), hole, POUR_TIP + normal * .001 + spread, Vector3.ONE * .008)
	return can


## 将浅蓝水滴放在 [param parent]，使用 [param name] 标识本次流和溅水的排程。
static func water_drop(parent: Node3D, name: StringName) -> MeshInstance3D:
	var ink := _paint(&"water", Color("#90e9fa"), .22, .07) # 略带冷色自发光，水线在阴影或盆边仍能读清。
	ink.emission_enabled = true
	ink.emission = Color("#4cc4dd")
	ink.emission_energy_multiplier = .28
	return _part(parent, name, _orb(&"fine", 8, 5), ink)


## 在 [param parent] 创建用于土面水纹的薄环。
static func water_ripple(parent: Node3D) -> MeshInstance3D:
	return _part(parent, &"WaterRing", _torus(&"ripple", .47, .50), _paint(&"ripple", Color("#82cdd5"), .28, .1))


## 在 [param parent] 创建 [param index] 号土粒。错开的明暗与同一盆泥土协调。
static func loose_soil(parent: Node3D, index: int) -> MeshInstance3D:
	var soil := _paint(&"loose_soil", Color("#65422a"), .93) if index % 3 == 0 \
		else _paint(&"loose_dark", Color("#432a20"), .95) # 泥粒在越过陶盆浅色唇缘时保持清晰轮廓。
	return _part(parent, &"SoilCrumb", _orb(&"crumb", 6, 4), soil)


## 在 [param parent] 装配 [param index] 号压纹钱币。钱币两面都有浅金底与叶压纹。
static func coin(parent: Node3D, index: int) -> Node3D:
	var token := Node3D.new() # 盘形钱币绕自身轴翻转，厚边始终可见。
	token.name = StringName("Coin%d" % index)
	parent.add_child(token)
	var edge := _paint(&"coin_edge", Color("#dc963e"), .31, .45) # 侧边和主盘之间的金色层次。
	var face := _paint(&"coin_face", Color("#ffcf66"), .33, .33) # 家园暖光下较亮的正面压片。
	var engrave := _paint(&"coin_engrave", Color("#a75c27"), .39, .35) # 中间的深纹不能与底色并成一块。
	_part(token, &"Rim", _cylinder(&"coin_edge", .054, .054, .015), edge)
	for sign: float in [-1., 1.]: # 双面叠盘，翻到背面仍保留叶纹形状。
		_part(token, &"Medallion", _cylinder(&"coin_face", .046, .046, .005), face, Vector3(0., sign * .008, 0.))
		_part(token, &"InnerBraid", _torus(&"coin_line", .036, .040), edge, Vector3(0., sign * .010, 0.), Vector3(1., .38, 1.))
		var leaf := _part(token, &"LeafMint", _orb(&"fine", 8, 5), engrave, Vector3(.003, sign * .011, .001), Vector3(.040, .004, .021)) # 真实浮雕叶，不依赖贴图。
		leaf.rotation.y = -.6
	return token


## 在 [param parent] 装配立体收获卡；[param art] 是当前植株已共享的卡面贴图，可为空。
static func harvest_card(parent: Node3D, art: Texture2D) -> Node3D:
	var card := Node3D.new() # 面纸、实厚卡背与地面同属世界深度。
	card.name = &"Card"
	parent.add_child(card)
	var edging := _paint(&"card_edge", Color("#365f53"), .65) # 深绿衬底与青釉盆呼应。
	var paper := _paint(&"card_paper", Color("#f5e5bc"), .85) # 稍暖的正面卡纸。
	var foil := _paint(&"card_foil", Color("#e3b96a"), .48, .18) # 边框和卡顶压条。
	_part(card, &"CardBack", _box(), edging, Vector3.ZERO, Vector3(.246, .336, .019))
	_part(card, &"Foil", _box(), foil, Vector3(0., 0., .010), Vector3(.231, .321, .005))
	_part(card, &"Paper", _box(), paper, Vector3(0., 0., .0134), Vector3(.213, .302, .005))
	_part(card, &"Nameplate", _box(), foil, Vector3(0., -.114, .017), Vector3(.138, .011, .004))
	_part(card, &"BackDye", _box(), foil, Vector3(0., 0., -.0105), Vector3(.096, .096, .003)).rotation.z = PI * .25
	if art == null:
		_part(card, &"Leaf", _orb(&"fine", 8, 5), edging, Vector3(0., .026, .016), Vector3(.14, .075, .004)).rotation.z = .53
		return card
	var portrait := StandardMaterial3D.new() # 只使用当前植株纹理，由卡片生命周期释放。
	portrait.albedo_texture = art
	portrait.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	portrait.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	portrait.alpha_scissor_threshold = .46
	var source := Vector2(art.get_size()) # 保留宽叶与细高植物的构图比例。
	var fit := minf(.173 / source.x, .213 / source.y) # 留出卡纸底部的压纹位置。
	_part(card, &"Portrait", _quad(), portrait, Vector3(0., .028, .017), Vector3(source.x * fit, source.y * fit, 1.))
	return card


## 把 [param mesh] 和 [param ink] 放在 [param holder] 的米制 [param offset]。
## [param stretch] 沿局部轴缩放；[param label] 只用于现场检查。
static func _part(holder: Node3D, label: StringName, mesh: Mesh, ink: Material,
		offset := Vector3.ZERO, stretch := Vector3.ONE) -> MeshInstance3D:
	var part := MeshInstance3D.new() # 所有移动仍走世界正常遮挡。
	part.name = label
	part.mesh = mesh
	part.material_override = ink
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	part.position = offset
	part.scale = stretch
	holder.add_child(part)
	return part


## 连接 [param start] 与 [param end]，按 [param radius_in]、[param radius_out] 扩缩截面。
## [param holder] 及 [param label] 指定壶上位置与名称，[param ink] 为道具色料。
static func _pipe(holder: Node3D, label: StringName, start: Vector3, end: Vector3, radius_in: float,
		radius_out: float, ink: Material) -> void:
	var direction := end - start # 圆柱轴对准喷管的实际出水方向。
	var piece := _part(holder, label, _cylinder(label, radius_out, radius_in, direction.length()), ink, (start + end) * .5) # 局部中心位于两端之间。
	piece.basis = Basis(Quaternion(Vector3.UP, direction.normalized()))


## 以 [param label] 缓存可共享的材质。[param color] 为底色，[param rough] 为粗糙度，[param metal] 为金属度。
static func _paint(label: StringName, color: Color, rough: float, metal := 0.) -> StandardMaterial3D:
	if not _paints.has(label):
		var material := StandardMaterial3D.new() # 固定的光照参数只创建一次。
		material.albedo_color = color
		material.roughness = rough
		material.metallic = metal
		_paints[label] = material
	return _paints[label]


## [param label] 的圆柱可在同次动效的多个部件中复用。[param top]、[param bottom] 是米制半径，[param height] 为轴长。
static func _cylinder(label: StringName, top: float, bottom: float, height: float) -> Mesh:
	if not _shapes.has(label):
		var shape := CylinderMesh.new() # 喷头与钱币保留低边数的厚轮廓。
		shape.top_radius = top
		shape.bottom_radius = bottom
		shape.height = height
		shape.radial_segments = 24
		shape.rings = 1
		_shapes[label] = shape
	return _shapes[label]


## [param label] 的圆环从 [param inner] 到 [param outer] 扫掠，可用于水纹或金属翻边。
static func _torus(label: StringName, inner: float, outer: float) -> Mesh:
	if not _shapes.has(label):
		var shape := TorusMesh.new() # 低边数的环仅在短反馈出现。
		shape.inner_radius = inner
		shape.outer_radius = outer
		shape.rings = 28
		shape.ring_segments = 8
		_shapes[label] = shape
	return _shapes[label]


## [param label] 的单位颗粒保留 [param slices] 个纵截面与 [param stacks] 层，用尺寸区分水滴和土粒。
static func _orb(label: StringName, slices: int, stacks: int) -> Mesh:
	if not _shapes.has(label):
		var shape := SphereMesh.new() # 水滴细小，土粒边数更少且呈多角形。
		shape.radial_segments = slices
		shape.rings = stacks
		_shapes[label] = shape
	return _shapes[label]


## 单位方盒按节点变换生成硬卡纸的层叠厚度。
static func _box() -> Mesh:
	if not _shapes.has(&"box"):
		_shapes[&"box"] = BoxMesh.new()
	return _shapes[&"box"]


## 单位正面用于压在实物卡上的植物像。
static func _quad() -> Mesh:
	if not _shapes.has(&"quad"):
		var shape := QuadMesh.new() # 中心同盒状卡纸。
		shape.size = Vector2.ONE
		_shapes[&"quad"] = shape
	return _shapes[&"quad"]


## 在壶外壳、卷口和凹进去的内壁上扫掠椭圆剖面。
static func _can_shell() -> Mesh:
	if _shapes.has(&"can_shell"):
		return _shapes[&"can_shell"]
	var profile := PackedVector2Array([Vector2(.006, -.084), Vector2(.092, -.084), Vector2(.109, -.074),
			Vector2(.122, -.059), Vector2(.137, -.033), Vector2(.139, -.003), Vector2(.134, .030),
			Vector2(.121, .056), Vector2(.094, .072), Vector2(.065, .083), Vector2(.060, .090),
			Vector2(.052, .090), Vector2(.050, .080), Vector2(.050, .057)]) # 每项为米制半径与高度。
	var shell := SurfaceTool.new() # 加入连续剖面法线，留下柔和的釉光。
	shell.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segments := 32 # 圆形侧壁在特写仍接近连续轮廓。
	for ring: int in profile.size(): # 由壶底向壶口，最后进入上口内壁。
		var point := profile[ring] # 当前截面的半径、高度。
		var slope := profile[mini(ring + 1, profile.size() - 1)] - profile[maxi(ring - 1, 0)] # 中心差分让倒圆免于出现硬折线。
		for slice: int in segments: # 相邻圆周截面共享顶点。
			var angle := float(slice) * TAU / segments # 截面内旋转位置。
			var radial := Vector2.from_angle(angle) # 横向相同半径，深向缩窄适配盆的镜头。
			shell.set_normal(Vector3(radial.x * slope.y, -slope.x, radial.y * slope.y / .81).normalized())
			shell.add_vertex(Vector3(radial.x * point.x, point.y, radial.y * point.x * .81))
	for ring: int in profile.size() - 1: # 以内外一致的绕序连接相邻轮廓。
		for slice: int in segments: # 尾段回连首段，不留接缝。
			var a := ring * segments + slice # 当前面底部的前一顶点。
			var b := ring * segments + (slice + 1) % segments # 当前面底部的下一顶点。
			for vertex: int in [a, b, b + segments, a, b + segments, a + segments]: # 每个面由两片有向三角组成。
				shell.add_index(vertex)
	_shapes[&"can_shell"] = shell.commit()
	return _shapes[&"can_shell"]
