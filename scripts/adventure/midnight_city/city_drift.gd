## 不日城 Drift 路景。行程、相机、新闻源归现有战场所有，新增场景只在关卡内存活。
extends RefCounted

## 环城一圈的米数，与城市地块共用周期。
const LOOP := 1800.0
## 临路检修竖井仅更换结构网格，实例位置、商标、镜面和前景曝光由原场景管理。
const SERVICE_MESHES := {
	&"FrameGlass": "metro_near_glass",
	&"FrameBrass": "metro_near_brass",
	&"FrameTransit": "metro_near_transit"
}
## 街面和通勤列车。与广告一样由 SceneTransition 在进场时分帧交付，直入预览按原路径取用。
const STREET := "res://assets/adventure/midnight_city/world3d/drift_streets.scn"
## 空中灯箱的排播图集。
const MARQUEES := "res://assets/adventure/midnight_city/world3d/drift_marquees.webp"
## 站台画作。
const CAST_ART := "res://assets/adventure/midnight_city/world3d/drift_cast.webp"
## 街景人物。
const REUNION := "res://assets/adventure/midnight_city/world3d/drift_reunion.png"
## 横幅与竖屏共用的图集。
const NETWORK := "res://assets/adventure/midnight_city/world3d/drift_network.webp"
## 仅列出首屏安装街景立即需要的资产。
const FIRST_VIEW := [MARQUEES, CAST_ART, REUNION, STREET, NETWORK]
## 以米为单位的灯光主调、辅调和空气浓度。最后一段接回商业广场。
const KEYS := [
	[0.0, Color("ff265d"), Color("2859ff"), 0.82],
	[104.0, Color("ff1570"), Color("20d6ff"), 0.86],
	[225.0, Color("f62e30"), Color("ff9a36"), 0.64],
	[305.0, Color("ff23a4"), Color("04e4e7"), 0.75],
	[383.0, Color("ff5886"), Color("13defa"), 1.16],
	[477.0, Color("ff2685"), Color("7146ff"), 0.92],
	[545.0, Color("135fc8"), Color("f9a667"), 1.15],
	[674.0, Color("ff9635"), Color("235aca"), 1.52],
	[774.0, Color("ef8133"), Color("17bfa6"), 1.03],
	[859.0, Color("4129b9"), Color("138af1"), 0.82],
	[952.0, Color("fa1262"), Color("00dbfa"), 0.98],
	[1086.0, Color("a426ff"), Color("ff2682"), 1.05],
	[1175.0, Color("3046fb"), Color("19e2fe"), 0.80],
	[1301.0, Color("118cd7"), Color("ff375c"), 0.95],
	[1380.0, Color("0e5ea8"), Color("ef7812"), 0.75],
	[1469.0, Color("fa4809"), Color("f78b20"), 1.65],
	[1548.0, Color("ff4b11"), Color("ff8709"), 1.91],
	[1598.0, Color("68162c"), Color("172355"), 0.38],
	[1668.0, Color("fc1d85"), Color("3864ff"), 1.00],
	[1800.0, Color("ff265d"), Color("2859ff"), 0.82]
]
## 具备直播能力的灯箱中心及尺寸，供原生新闻机按可视性复用同一画面。
const RELAYS := [
	# 商业区中央保留原生曲屏，新增转播集中于霓虹区与返程入口。
	[Vector3(203, 6.8, -96.8), Vector2(15.88, 7.15)],
	[Vector3(752, 2.14, -86), Vector2(17.6, 7.65)],
	[Vector3(147, 3.85, -93), Vector2(17.4, 7.6)]
]
## 所有段共享一个不透明材质，走原生景深与镜面通道。
var _surface := ShaderMaterial.new()
## 环境散射和路面反光使用同一组沿程参数。
var _receivers: Array[ShaderMaterial] = []
## 每段按包围盒中心独立回卷，左右端均留出完整视锥。
var _blocks: Array[MeshInstance3D] = []
## 两条邻线采用同一车厢几何，运行方向相反。
var _trains: Array[MeshInstance3D] = []
## 航行在金融街和霓虹区之间的飞艇。
var _cruiser: MeshInstance3D
## 近路缘护栏，额外两个实例在视锥外接续。
var _curbs: Array[MeshInstance3D] = []
## 已绑定的新闻图像，新闻退出时归还引用。
var _feed: Texture2D
## 摄影机相对起点的周期内位置。
var _meter := 0.0


## 在 [param root] 的城市层安装模型，[param projection] 是同一混合镜头的参数纹理。
## [param atmosphere] 与 [param road] 分别负责城市景深和湿路表面，不更改车体材质。
## [param meshes] 提供原前景模型的精确引用，在注册前景快门之前只替换三种井架。
func install(root: Node3D, projection: Texture2D, atmosphere: ShaderMaterial, road: ShaderMaterial, meshes: Dictionary) -> void:
	_surface.shader = preload("res://shaders/adventure/midnight_city/drift_streets.gdshader")
	_surface.set_shader_parameter("marquees", load(MARQUEES) as Texture2D)
	_surface.set_shader_parameter("cast_art", load(CAST_ART) as Texture2D)
	_surface.set_shader_parameter("reunion", load(REUNION) as Texture2D)
	_surface.set_shader_parameter("projection_data", projection)
	_receivers.assign([atmosphere, road])
	var streets := (load(STREET) as PackedScene).instantiate() # 仅一个周期，不复制整座城市。
	var samples: PackedByteArray = streets.get_meta(&"drift_curves") # XYZ 路心和以米为单位的全长。
	var curves := Image.create_from_data(512, 8, false, Image.FORMAT_RGBAF, samples) # 每行一条近路。
	_surface.set_shader_parameter("guides", ImageTexture.create_from_image(curves))
	root.add_child(streets)
	var replacements: Dictionary = {} # 原网格到镂空结构的映射。
	for node: MeshInstance3D in streets.get_children(): # 分区网格。
		if SERVICE_MESHES.has(node.name):
			var original: Mesh = meshes.get(SERVICE_MESHES[node.name]) # 旧场景没有对应井架时跳过。
			if original != null:
				replacements[original] = node.mesh
			node.free()
			continue
		node.material_override = _surface
		node.extra_cull_margin = 380.0
		if node.name == &"Express":
			_trains.append(node)
		elif node.name == &"Cruiser":
			_cruiser = node
		elif node.name == &"Curb":
			_curbs.append(node)
		else:
			_blocks.append(node)
	# 此时快门副本尚未创建，替换一次后，所有曝光都来自同一镂空几何。
	var visited := {} # 同一屏幕与镜面共享的材质只需要换一次画源。
	var network := load(NETWORK) as Texture2D # 兼容原有排播表的条幅与竖屏。
	for target: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false): # 环境网格。
		var mat := target.material_override as ShaderMaterial # 同时覆盖有广告倒影的玻璃与车身。
		if mat != null and not visited.has(mat):
			visited[mat] = true
			var atlas := mat.get_shader_parameter(&"commercial_atlas") as Texture2D # 只接管商业信号，直播纹理独立。
			if atlas != null and atlas.resource_path.ends_with("/commercial_atlas.webp"):
				mat.set_shader_parameter(&"commercial_atlas", network)
		if target.layers == 8 and replacements.has(target.mesh):
			target.mesh = replacements[target.mesh]
			target.material_override = _surface
	var second := _trains[0].duplicate() as MeshInstance3D # 下层轨道的对向班次。
	streets.add_child(second)
	_trains.append(second)
	for i: int in range(2): # 左右护栏复用同一份网格。
		var curb := _curbs[0].duplicate() as MeshInstance3D # 接缝位于画面外。
		streets.add_child(curb)
		_curbs.append(curb)


## 俯视海湾时收回一部分俯角，保持码头和地平线同时可见。
## [param route] 是米制行程，[param tilt] 是原城市镜头角度，返回角度制结果。
func tilt_for(route: float, tilt: float) -> float:
	var s := fposmod(route, LOOP) # 环线内的绝对位置。
	var bay := 1.0 - smoothstep(0.0, 103.0, absf(s - 380.0)) # 海湾的水面留在中景。
	var angle := lerpf(tilt, -8.0, bay) # 只改变城市镜头，路缘锚点始终不动。
	var opening := absf(wrapf(s - 42.0, -900.0, 900.0)) # 起终点共用的俯冲。
	angle = lerpf(angle, -30.5, 1.0 - smoothstep(15.0, 137.0, opening))
	angle = lerpf(angle, -24.0, 1.0 - smoothstep(0.0, 102.0, absf(s - 557.0)))
	angle = lerpf(angle, -20.0, 1.0 - smoothstep(12.0, 121.0, absf(s - 839.0)))
	var transit := smoothstep(1218.0, 1308.0, s) * (1.0 - smoothstep(1486.0, 1588.0, s)) # 出站后再俯冲。
	return lerpf(angle, -22.0 - 12.0 * smoothstep(1316.0, 1450.0, s), transit)


## [param route] 决定街区位置，跨圈不重置行程。[param news] 可为空。
## [param reduced] 跟随正式特效开关，禁用额外散射与可选时变灯效。
func advance(route: float, news: Texture2D, reduced: bool) -> void:
	_meter = fposmod(route, LOOP)
	for node: MeshInstance3D in _blocks: # 每个地块只在镜头附近提交。
		var center := node.mesh.get_aabb().get_center().x # 固定地块中心。
		var relative := wrapf(_meter + center, -900.0, 900.0) # 最近一次经过。
		node.position.x = relative - center
		node.visible = absf(relative) < 368.0
	var air := _meter - 867.0 # 飞艇随相机同向移动，经过高架时没有碰撞位置跳转。
	_cruiser.position = Vector3(air * .71, -1.8 + .89 * sin(air * .025), -91.8)
	_cruiser.rotation.z = .055 * sin(air * .027)
	_cruiser.visible = absf(air) < 165.0
	for i: int in range(_curbs.size()): # 路缘周期独立于城市主循环。
		_curbs[i].position.x = wrapf(route, -32.0, 32.0) + (i - 1) * 64.0
	var transit := _meter - 1308.0 # 站台中心距。
	for i: int in range(_trains.size()): # 轨道上的车身速度相对行驶方向有别。
		var train := _trains[i] # 当前列车。
		train.position = Vector3(transit * .53, -8.4, -89.6) if i == 0 else Vector3(transit * 1.58 - 15.0, -13.8, -139.0)
		train.visible = absf(transit) < 190.0
	if news != _feed:
		_feed = news
		_surface.set_shader_parameter("broadcast", news)
	var state := Vector4(route, route / 40.0, float(news != null), float(not reduced)) # 路灯动画的时间基准。
	_surface.set_shader_parameter("drift_state", state)
	for i: int in range(1, KEYS.size()): # 相邻两路灯色以距离插值。
		var b: Array = KEYS[i] # 终点。
		if _meter > b[0]:
			continue
		var a: Array = KEYS[i - 1] # 起点。
		var mix_factor := smoothstep(a[0], b[0], _meter) # 连续过渡。
		var warm: Color = a[1].srgb_to_linear().lerp(b[1].srgb_to_linear(), mix_factor) # 沿街灯具。
		var cool: Color = a[2].srgb_to_linear().lerp(b[2].srgb_to_linear(), mix_factor) # 远方天光。
		warm.a = lerpf(a[3], b[3], mix_factor)
		_surface.set_shader_parameter("guide_tint", warm)
		_surface.set_shader_parameter("drift_fill", cool)
		for mat: ShaderMaterial in _receivers: # 道路与远景同步。
			mat.set_shader_parameter("drift_state", state)
			mat.set_shader_parameter("drift_key", warm)
			mat.set_shader_parameter("drift_fill", cool)
		break


## 将经过当前可见区域的曲屏追加到 [param result]，沿用 [param project] 的实际城市投影。
func append_screens(result: Array[Rect2], project: Callable) -> void:
	for panel: Array in RELAYS: # 面板原点与尺寸。
		var p: Vector3 = panel[0] # 最近周期的中心。
		p.x = wrapf(p.x + _meter, -900.0, 900.0)
		if absf(p.x) > 88.0:
			continue
		var half := Vector3(panel[1].x, panel[1].y, 0.0) * .5 # 对角线半长。
		var bounds := Rect2(project.call(p - half), Vector2.ZERO).expand(project.call(p + half)) # 逻辑屏幕边界。
		var clipped := bounds.intersection(Rect2(0, 120, 1422, 216)) # 去除卡槽和路缘遮挡。
		if clipped.size.x >= 32.0 and clipped.size.y >= 25.0:
			result.append(clipped)
