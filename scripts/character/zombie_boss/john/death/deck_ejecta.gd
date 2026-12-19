## 约翰爆裂时，压力依次抵达脚下的各座栈桥。钢板、炉壳与贴地灰墙在各自的纵深上向外射出。
extends Node2D

## 绘制实际桥面的灰墙卷边，一座桥一张有界画布。
const SURGE = preload("ejecta_surge.gdshader")
## 缺角长钢板的剖面，顺时针绕行，供各板材单独拉伸。
const OUTLINE = [Vector2(-1.,-.71),Vector2(-.64,-1.),Vector2(.67,-.83),Vector2(1.,-.37),Vector2(.85,.68),Vector2(.38,1.),Vector2(-.91,.66)]
## 当前关卡实际桥头、桥尾与桥面纵坐标。
var _rails: Array[Vector3] = []
## 停用区间中的绘制层会被隐藏，并随导演一同释放。
var _fronts: Array[ColorRect] = []
## 实际桥面图集，照见板面时沿爆前对应材质采样。
var _deck: Texture2D
## 全场独演允许碎块飞抵镜头；局部版保留玩家可操作的其它栈桥。
var _solo := true
## 移动端和低档减少独立碎块及灰墙的数量。
var _reduced := false
## 相对主爆的秒数。
var _age := -1.
## 首次起爆时锁定的胸口和脚点，后续抛物线独立于残躯。
var _chest: Vector2
## 冲量从这个真实落脚位置分给桥面。
var _anchor: Vector2

## 从 [param world] 取出实际桥的位置和纹理。[param solo] 决定波及范围；独立预览在收到脚点时创建单座参考桥。
func bind(world: MainGameManager, solo: bool) -> void:
	_solo = solo
	_reduced = OS.has_feature("mobile") or (is_instance_valid(Global.config_service) and Global.config_service.optional_rendering_disabled)
	if is_instance_valid(world) and is_instance_valid(world.board):
		var board_art := world.get_node_or_null("CanvasLayerBG/BoardArt") # 仅炉膛背景提供这个平台图集。
		if is_instance_valid(board_art) and "platform_texture" in board_art:
			_deck = board_art.get("platform_texture") as Texture2D
		for row: int in world.board.extent.x: # 位于这一行的成组桥板。
			var cells: Array[PlantCell] = world.board.row_cells(row) # 空行没有接触面。
			if not cells.is_empty():
				var left := cells[0].get_spawn_global_position() # 最左种植格。
				var right := cells[-1].get_spawn_global_position() # 最右种植格。
				_rails.append(Vector3(left.x-142.,right.x+180.,left.y-35.))
	hide()

## [param age] 是主爆后的秒数，[param centre] 与 [param foot] 是当帧世界胸口及脚点。只在爆发窗口提交灰墙和甲板。
func sample(age: float, centre: Vector2, foot: Vector2) -> void:
	if age>=0. and _age<0.:
		_chest = centre
		_anchor = foot
		if _rails.is_empty():
			_rails.append(Vector3(foot.x-990.,foot.x+850.,foot.y-8.))
		if _fronts.is_empty():
			_prepare_fronts()
	_age = age
	visible = age>0. and age<2.04
	if not visible:
		return
	for i: int in _fronts.size(): # 抬起各行的时间随传播距离错开。
		var front := _fronts[i] # 暴露的烟墙画布限于一座桥。
		var lane_age := age-absf(_rails[i].z-_anchor.y)*.00108 # 从脚点向前后行传播。
		front.visible = lane_age>0. and lane_age<1.73 and (_solo or absf(_rails[i].z-_anchor.y)<146.) and (not _reduced or absf(_rails[i].z-_anchor.y)<228.)
		if front.visible:
			(front.material as ShaderMaterial).set_shader_parameter("wave_age",lane_age)
	queue_redraw()

## 实际脚点已知后才建立绘制面；灰墙在飞过镜头的板材后方。
func _prepare_fronts() -> void:
	for i: int in _rails.size(): # 每一层灰浪具有不同旋涡剖面。
		var rail := _rails[i] # 本层的有效桥长。
		var patch := ColorRect.new() # 避免占用 HUD 输入。
		patch.mouse_filter = Control.MOUSE_FILTER_IGNORE
		patch.size = Vector2(rail.y-rail.x,178. if _solo else 116.)
		patch.position=Vector2(rail.x,rail.z-patch.size.y+14.)
		patch.show_behind_parent = true
		var ash := ShaderMaterial.new() # 静态参数只在绑定时发送。
		ash.shader = SURGE
		ash.set_shader_parameter("rect_size",patch.size)
		ash.set_shader_parameter("origin_x",_anchor.x-rail.x)
		ash.set_shader_parameter("lane_seed",float(i)*3.87+.31)
		ash.set_shader_parameter("extent",1. if _solo else .60)
		patch.material=ash
		add_child(patch)
		patch.hide()
		_fronts.append(patch)

## [param key] 是每次重播都相同的钢板身份，返回小于一的伪随机数。
func _rand(key: float) -> float:
	return fposmod(sin(key*73.128+21.91)*41927.37,1.)

## 每块板独立翻转；两个近景炉壳最后提交，遮挡远处飞散物和已破裂的桥。
func _draw() -> void:
	if _age<=0. or _rails.is_empty():
		return
	var count := (13 if _solo else 7) if not _reduced else (8 if _solo else 5) # 远层钢梁和盖板。
	for i: int in count:
		_plate(i,false)
	_plate(0,true)
	if _solo:
		_plate(1,true)

## 绘制编号 [param index] 的飞板。[param near] 指靠镜的厚炉壳，有自己的旋转、近远缩短和受光侧壁。
func _plate(index: int, near: bool) -> void:
	var key := float(index)*5.73+(73.8 if near else 6.46) # 材质切口和轨迹固定。
	var side := -1. if index%2==0 else 1. # 两侧都被炸开。
	var branch := _rails[index%_rails.size()] # 远处钢梁由对应实体桥段上拔。
	var source := Vector2(clampf(_anchor.x+side*(18.+_rand(key+1.)*458.),branch.x,branch.y),branch.z) # 实际取材坐标。
	var uv_source := source # 炸起前这块板在背景图集对应的位置。
	if not _solo and absf(source.y-_anchor.y)>142. and not near:
		return
	var delay := absf(source.x-_anchor.x)*.00092+absf(source.y-_anchor.y)*.00096 # 行波到达后这一段才掀起。
	if near:
		source=_chest+Vector2(side*(17.+index*15.),21.+index*17.)
		delay=.022+.078*index
	var flight := _age-delay # 起爆后到达本件的独立弹道时钟。
	if flight<=0. or flight>1.85:
		return
	var reach := 1. if _solo else .54 # 局部版缩小影响半径。
	var outward := (235.+_rand(key+2.)*280.) if not near else (527. if index==0 else 408.) # 横向速度。
	var rise := (142.+_rand(key+3.)*264.) if not near else (154. if index==0 else 270.) # 两块近壳从不同侧穿过画幅。
	var delta := Vector2(side*outward*flight,-rise*flight+(230. if not near else 343.)*flight*flight)*reach # 外抛并受重力折向下方。
	var perspective := 1./maxf(.34,1.-flight*(1.26 if near else .12+_rand(key+4.)*.28)*reach) # 近壳加速掠过镜头。
	var centre := _chest+(source+delta-_chest)*perspective # 以真实爆心作投影中心。
	var hw := (19.+_rand(key+5.)*43.) if not near else (112. if index==0 else 82.) # 原始半宽。
	var hh := hw*(.27+.44*_rand(key+6.)) if not near else hw*(.53 if index==0 else .73) # 钢梁和厚炉盖各自的比例。
	var tumble := (key if not near else .31+index*1.04)+flight*(3.2+_rand(key+7.)*5.2) # 绕长轴翻卷。
	var tilt := maxf(.115,absf(cos(tumble))) # 避免正对棱边时产生退化切面。
	var spin := (key if not near else -.37+index*.68)+side*flight*(1.35+_rand(key+8.)*1.85) # 画面平面的旋转。
	var sx := Vector2.from_angle(spin)*hw*perspective*reach # 大面沿长轴的投影。
	var sy := Vector2.from_angle(spin+PI*.5+sin(tumble)*.23)*hh*tilt*perspective*reach # 面内的短轴。
	var opacity := smoothstep(0.,.033,flight)*(1.-smoothstep(1.26,1.85,flight)) # 延续弹道的位移后淡出。
	var vertices := PackedVector2Array() # 完整有厚度的黑钢正面。
	var uv := PackedVector2Array() # 地图原材质与断口位置一致。
	var depth := Vector2(-side*2.2,4.2+absf(sin(tumble))*hh*.27).rotated(spin)*perspective*reach # 可见侧壁的厚度。
	for unit: Vector2 in OUTLINE: # 复用同一凸剖面，板长、翻转角和真实板面纹理各不相同。
		vertices.append(centre+sx*unit.x+sy*unit.y)
		uv.append((uv_source+Vector2(200.+unit.x*hw,4.+unit.y*minf(17.,hh)))/Vector2(1500.,750.))
	var under := PackedVector2Array() # 向背光方向挤出的下侧轮廓。
	for vertex: Vector2 in vertices:
		under.append(vertex+depth)
	draw_colored_polygon(under,Color(.046,.033,.065,opacity))
	var lit := maxf(0.,cos(tumble)) # 原板面翻到灯光方向的比例。
	var face := Color(.029+.136*lit,.019+.096*lit,.045+.134*lit,opacity) # 背面为暗紫生铁。
	draw_colored_polygon(vertices,face)
	if _deck!=null and lit>.06:
		draw_polygon(vertices,PackedColorArray([Color(.60+.31*lit,.47+.31*lit,.60+.31*lit,opacity*(.46+.42*lit))]),uv,_deck)
	var broken := PackedVector2Array([vertices[2],vertices[3],under[3],under[2]]) # 朝向爆心的断面吸收金紫反光。
	draw_colored_polygon(broken,Color(.43+.25*lit,.23+.20*lit,.37+.21*lit,opacity))
	draw_line(vertices[1],vertices[2],Color(.81,.62+.17*lit,.74,opacity*.86),maxf(.85,perspective*reach*1.9),true)
	var rib_a := centre-sx*.81+sy*.29 # 铁板冲压的折筋贯穿半个大面。
	var rib_b := centre+sx*.65+sy*.29 # 随本件转向的折筋端点。
	draw_line(rib_a,rib_b,Color(.02,.014,.036,opacity*.9),maxf(1.,hw*.054*perspective*reach),true)
	draw_line(rib_a-sy*.065,rib_b-sy*.065,Color(.55,.38,.55,opacity*(.19+.30*lit)),maxf(.7,perspective*reach),true)
	if near:
		for end: float in [-.67,.51]: # 大件可见压铆件与金属亮沿。
			var bolt := centre+sx*end-sy*.38 # 铆钉随壳面转动。
			draw_circle(bolt,hw*.047*perspective*reach,Color(.032,.021,.042,opacity),true,-1.,true)
			draw_circle(bolt-depth*.16,hw*.022*perspective*reach,Color(.69,.48,.54,opacity),true,-1.,true)
	else:
		var splinter := centre+sx*.82+Vector2(side*44.*flight,-38.*flight) # 剥落的小钢尖在主板前方掠过。
		draw_line(splinter-side*sx*.35,splinter,Color(.90,.65,.48,opacity*.84),maxf(1.,1.8*reach),true)
