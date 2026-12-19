## 校时台上的二维角色。只写身体的环境色通道和最终画布投影，碰撞、状态材质与原生动画保持原样。
extends MultiMeshInstance2D

## 拾取与摄影共用的相机。
const Deck := preload("res://scripts/adventure/clock_tower/deck.gd")
## 与脚点判定共享每个角色真正受到的时间压力。
const Cut := preload("res://scripts/adventure/clock_tower/eternity/refraction.gd")
## 借用回拨已有的静帧绘制，不克隆角色或启动第二套骨架。
const Print := preload("res://scripts/adventure/clock_tower/workforce/imprint.gd")
## 同一行重用一个静帧，离开角色后仍留在刚才经过的地面。裁剪和遮挡由原生行负责。
class Echo extends Print:
	## 本次取样的对象编号，不持有角色。
	var subject := 0
	## 用甲板秒轮完成淡出。
	var until := .0

	## 只在曝光时记录可见关节。淡出沿用同一张绘制列表。
	func _draw() -> void:
		var actor := instance_from_id(subject) as Zombie000Base # 曝光到绘制之间可能已退场。
		if not is_instance_valid(actor) or not is_instance_valid(actor.body) or not actor.is_visible_in_tree():
			return
		var origin := actor.global_transform.affine_inverse() # 以当前的脚点为姿势原点。
		for part: Sprite2D in actor.body.find_children("*","Sprite2D",true,false): # 沿用当前帧的裁切和关节位置。
			if part.texture!=null and part.is_visible_in_tree():
				impress(part,origin*part.global_transform)

## 只在有敌人加速的行按需建立，最多七行。不创建每次曝光的补间或材质。
var echoes: Dictionary[int,Echo] = {}
## 首领离场后立即断开。只读其中的受压登记，不保留角色引用。
var field: Cut
## 受压时的上次脚点。植物的影子滞后，敌人每前进一段留下短暂余像。
var footprints: Dictionary[int,Vector2] = {}
## 全场共用下一次曝光时刻，避免满排跨线时同时拷贝所有关节。
var next_print := .0
## 不对超出画面预算的角色额外绘制接触阴影，原生影子仍可见。
const LIMIT := 256
## 登记本局的对象编号，避免延长死亡实体的生命。
var entities: Dictionary[int,bool] = {}
## 校时台的近景视口提供透明遮罩。
var tower: Node2D
## 特效设置关闭时保留大小，去掉反射和附加投影。
var reduced := false
## 机芯计时，用于高窗扫光。
var clock := .0
## 随炉光和天色变换的整体反射。
var color := Color.WHITE
## 当层窗光的斜率。
var sun_slant := 0.
## 角色更新的帧间隔，调色独立于物理倍率。
var sample_left := .0
## 当前帧是否重新取角色环境光。
var refresh := true

## 将 [param game] 的真实角色接入 [param scene] 的甲板照明。
func bind(game: MainGameManager, scene: Node2D) -> void:
	tower = scene
	var shadow := ShaderMaterial.new() # 当前关卡的透明投影材质。
	shadow.shader = preload("res://shaders/adventure/clock_tower/silhouette.gdshader")
	shadow.set_shader_parameter("deck",scene.get_node("Calibre").get_texture())
	shadow.set_shader_parameter("canvas_size",Deck.VIEW)
	material = shadow
	var plane := QuadMesh.new() # 轴向由每个角色实际的影子尺寸和光照方向决定。
	plane.size = Vector2.ONE
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_2D
	multimesh.use_custom_data = true
	multimesh.mesh = plane
	multimesh.instance_count = LIMIT
	multimesh.visible_instance_count = 0
	for cell: PlantCell in game.board.cells(): # 预置与后种的本局角色走同一入口。
		cell.signal_plant_create.connect(_on_plant)
		_on_plant(cell)
	game.zombie_manager.signal_zombie_created.connect(_follow)
	for zombie: Zombie000Base in game.zombie_manager.all_zombies_1d: # 可能已有恢复的角色。
		_follow(zombie)
	RenderingServer.frame_pre_draw.connect(_project)

## [param cell] 为刚种植的托盘，[param _plant_type] 只用于匹配种植完成信号。
func _on_plant(cell: PlantCell, _plant_type: int = -1) -> void:
	for plant: Plant000Base in cell.living_plants(true): # 包含承托与防护层。
		_follow(plant)

## 只登记 [param actor] 一次，复活、换格与附体沿用实体编号。
func _follow(actor: Character000Base) -> void:
	if is_instance_valid(actor):
		entities[actor.get_instance_id()] = true

## [param seconds] 为机构时钟，[param light] 含本帧与光照一致的热量、暮色、日光及遮挡。
## [param low] 来自关卡的可选特效设置，切换时立即清除残留色。
func expose(seconds: float, light: Vector4, low: bool) -> void:
	refresh = low!=reduced or seconds>=sample_left or (not footprints.is_empty() and (field==null or field.applied.is_empty()))
	reduced = low
	clock = seconds
	for row: int in echoes: # 高密交会时也只更新行投影的透明度。
		var image := echoes[row] # 同一行被后一次曝光替换。
		if is_instance_valid(image) and image.visible:
			if clock>=image.until or reduced or field==null or not field.applied.has(image.subject):
				image.hide()
				image.queue_redraw() # 隐藏时丢弃上一份纹理命令。
			else:
				image.self_modulate.a = .314*smoothstep(.0,.232,image.until-clock)
	if not refresh:
		return
	sample_left = seconds+.044
	color = Color(.939,.984,1.075).lerp(Color(1.13,.936,.817),light.x)
	color = color.lerp(Color(1.006,.914,1.103),light.y)
	color = color.lerp(Color(1.114,1.036,.941),light.z)
	color = color.lerp(Color(.812,.927,1.122),light.w)
	sun_slant = .39+.726*sin(clock*.143)

## [param actor] 在登记表中的编号为 [param id]。只动渲染句柄，不改变脚点高度 [param y] 和角色碰撞。
func _body(actor: Character000Base, id: int, y: float) -> void:
	var body := actor.body # 主体和原生状态继续由各自的脚本更新。
	if not is_instance_valid(body) or not body.is_inside_tree():
		return
	var factor := lerpf(.913,1.051,smoothstep(259.,681.,y)) # 远行与近行遵循甲板透视。
	var pose := body.transform # 从每帧原姿态重建，避免在逻辑位置上积累误差。
	var parent := body.get_parent() as CanvasItem # 独立画布对象直接使用全局坐标。
	var foot := actor.global_position # 旋转角色仍保持面向进攻线。
	if parent!=null and not body.top_level:
		foot = Vector2.ZERO if parent==actor else parent.get_global_transform().affine_inverse()*foot
	pose.origin = foot+(pose.origin-foot)*factor
	pose.x *= factor
	pose.y *= factor
	RenderingServer.canvas_item_set_transform(body.get_canvas_item(),pose)
	if refresh:
		var spot := sin(clock*.943+actor.global_position.x*.0093-y*.0086) # 缓慢扫过身体的天窗反光。
		var glint := Color(.986+.038*spot,.988+.029*spot,1.+.035*spot) # 乘法时保持透明度不变。
		var ratio: float = field.applied.get(id,1.) if field!=null else 1. # 只计算钟声，保留本格倍率和战斗状态色。
		var ambient := Color.WHITE if reduced else color*glint # 受击闪白仍由角色自身合成。
		if ratio>1.:
			var weight := clampf(1.-1./ratio,.0,.75) # 两声叠乘后最高只用四分之三的滤色。
			var reflection := Color(.674,.955,1.65) if actor is Plant000Base else Color(1.48,.887,.723) # 植物冷凝，敌人反射红铜光。
			ambient = ambient.lerp(reflection,weight)
		body.set_environment_color(ambient)
		if not reduced and ratio>1.:
			_trail(actor,id,ratio)
		elif not footprints.is_empty() and footprints.erase(id):
			_restore_shadow(actor)

## [param actor] 以真实位移拉开时差。[param id] 为本局实例号，[param ratio] 为结界乘积。
func _trail(actor: Character000Base,id: int,ratio: float) -> void:
	var here := actor.global_position # 上桥时取角色本身的坐标，不跟随图集移动。
	var prior: Vector2 = footprints.get(id,here) # 首次进入时不与场外位置连线。
	var offset := prior-here # 回拨、换行和传送时切断长尾。
	if offset.length_squared()>6400.:
		offset = Vector2.ZERO
	if actor is Plant000Base:
		var lag := (offset*(1.-1./ratio)).limit_length(12.) # 大幅换轨时投影最多落后十二个逻辑像素。
		footprints[id] = here+lag
		var shadow := actor.shadow # 只改变画布上的阴影，原来隐藏的影子不显形。
		if is_instance_valid(shadow) and shadow.is_visible_in_tree():
			var pose := shadow.transform # 每帧从原始姿态出发，不能累乘比例。
			var parent := shadow.get_parent() as CanvasItem # 还原原生身体缩放前的坐标。
			if lag!=Vector2.ZERO and parent!=null and not shadow.top_level:
				lag = parent.get_global_transform().affine_inverse().basis_xform(lag)
			pose.origin += lag
			pose.x *= 1.+.235*(1.-1./ratio)
			RenderingServer.canvas_item_set_transform(shadow.get_canvas_item(),pose)
	elif actor is Zombie000Base:
		if offset==Vector2.ZERO or ratio<1.41:
			footprints[id] = here
		elif clock>=next_print and offset.length_squared()>=81.:
			next_print = clock+.107
			footprints[id] = here
			_echo.call_deferred(id,offset.limit_length(18.))

## [param id] 仍在结界中才将身体留在 [param offset] 处，静帧随原行画布自然裁剪。
func _echo(id: int,offset: Vector2) -> void:
	if reduced or field==null or not field.applied.has(id) or not is_inside_tree():
		return
	var zombie := instance_from_id(id) as Zombie000Base # 延迟到提交画面后再增删子节点。
	if not is_instance_valid(zombie) or not zombie.is_inside_tree() or zombie.is_queued_for_deletion() or zombie.is_death:
		return
	var row := zombie.get_parent() as ZombieRow # 只沿正常行进画布曝光，不跟随近镜头或退场动画。
	if row==null or zombie.lane<0 or zombie.lane>=Deck.SIDE:
		return
	var paper: Echo = echoes.get(zombie.lane) # 静帧由相同行的下一次加速重用。
	if not is_instance_valid(paper):
		paper = Echo.new()
		paper.z_index = -1
		row.add_child(paper,false,Node.INTERNAL_MODE_BACK)
		echoes[zombie.lane] = paper
	paper.subject = id
	paper.until = clock+.232
	paper.self_modulate = Color(1.41,.674,.306,.314)
	paper.global_transform = zombie.global_transform.translated(offset)
	paper.show()
	paper.queue_redraw()

## [param actor] 解除钟影或离场时立刻还原活着的投影。
func _restore_shadow(actor: Character000Base) -> void:
	if actor is Plant000Base and is_instance_valid(actor.shadow):
		RenderingServer.canvas_item_set_transform(actor.shadow.get_canvas_item(),actor.shadow.transform)

## 最终姿态在原生动画后送入画布，附加投影合为一次提交。
func _project() -> void:
	if not is_inside_tree() or not is_instance_valid(tower) or get_tree().paused:
		return
	var count := 0 # 实际进入画面的附加阴影数。
	for id: int in entities.keys(): # 失效的场内实体从下帧登记表剔除。
		var actor := instance_from_id(id) as Character000Base # 死亡角色不保留强引用。
		if not is_instance_valid(actor) or not actor.is_inside_tree() or actor.is_queued_for_deletion():
			entities.erase(id)
			if footprints.erase(id) and is_instance_valid(actor):
				_restore_shadow(actor)
			continue
		if not actor.is_node_ready() or not actor.is_visible_in_tree():
			if not footprints.is_empty() and footprints.erase(id):
				_restore_shadow(actor)
			continue
		_body(actor,id,actor.global_position.y)
		if not visible or reduced or count>=LIMIT or not is_instance_valid(actor.shadow) or not actor.shadow.is_visible_in_tree():
			continue
		var foot := actor.shadow.global_position # 使用美术本来的脚点，兼顾跳跃和水陆形态。
		if foot.y<173. or foot.y>729. or foot.x<160. or foot.x>1370.:
			continue
		var width := clampf(actor.shadow.get_rect().size.x*absf(actor.shadow.global_scale.x),28.,91.) # 原生足迹。
		var cast := Vector2(sun_slant+.0013*(foot.x-711.),.588).normalized() # 光源与脚点的横向差。
		var axis := cast*width*1.016 # 椭圆长轴。
		multimesh.set_instance_transform_2d(count,Transform2D(axis,cast.orthogonal()*width*.553,foot+axis*.182))
		multimesh.set_instance_custom_data(count,Color(.419*actor.shadow.modulate.a,0.,0.,0.))
		count+=1
	multimesh.visible_instance_count = count

## 同帧退出时撤回专属色和渲染比例，不影响场景接纳后的下一局。
func _exit_tree() -> void:
	if RenderingServer.frame_pre_draw.is_connected(_project):
		RenderingServer.frame_pre_draw.disconnect(_project)
	for id: int in entities: # 仍存在的角色可能正转交原生清场流程。
		var actor := instance_from_id(id) as Character000Base # 释放前不访问已失效的子节点。
		if is_instance_valid(actor) and is_instance_valid(actor.body):
			if footprints.has(id):
				_restore_shadow(actor)
			actor.body.set_environment_color(Color.WHITE)
			RenderingServer.canvas_item_set_transform(actor.body.get_canvas_item(),actor.body.transform)
	for row: int in echoes: # 投影挂在原生行，按实际释放顺序归还。
		if is_instance_valid(echoes[row]):
			echoes[row].queue_free()
	echoes.clear()
	field = null
	footprints.clear()
	entities.clear()
