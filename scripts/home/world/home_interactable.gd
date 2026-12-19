## 单个家园物件的视觉装配、选取代理与焦点；不持有业务状态。
extends Node3D
class_name HomeInteractable

## 静态合批只在临时材质和软体反馈的起止点更新。
signal motion_submission_changed

## 一楼与阁楼的射线层，避免跨楼层选取。
const GROUND_LAYER := 1
const ATTIC_LAYER := 2
## 挂件按真实墙面使用家园已有的深度裁切材质。
const CutoutMaterials = preload("res://scripts/home/world/home_cutout_materials.gd")
## 模型的动作约束和轻量材质反馈均使用同一实例。
const Motion = preload("res://scripts/home/world/home_furniture_motion.gd")
## 每盏灯各自持有原始灯芯和渲染状态。
const LampPower = preload("res://scripts/home/world/home_lamp_power.gd")

## 稳定场景内物件身份。
@export var object_id: StringName
## 显示名称，用于观察和交互反馈。
@export var display_name: String
## 模型与交互尺寸配置。
@export var definition: HomeAssetDefinition
## 物件当前所属房间。
var room_id: StringName
## 承托家具身份，空身份使用地坪。
var support_id: String
## 承托家具的稳定层板编号，地面摆放为零。
var support_surface := 0
## 装配时使用的存档格点，墙挂件的实体坐标可精确贴墙。
var grid_point := Vector2.ZERO
## 装修持久的离散偏航，不从斜顶或游玩物理的欧拉角反推。
var placement_turns := 0
## 楼梯的视觉由正式结构节点显示，编辑仍通过本物件收回安装许可。
var structure_proxy := false
## 独立的选取代理，预览搬动时暂时停用。
var _hit_body: StaticBody3D
## 透明实物独立于射线选取层，只在游玩物理启用时参与碰撞。
var _solid_body: StaticBody3D
## 隐藏房间里的物件不会截获当前房间的选取射线。
var _room_pickable := true
## 游玩时静止家具额外占用本房间的碰撞位，0 表示只需普通选取。
var _play_layer := 0
## 物理移动期间保留实例自己的网格提交，不能渲染进停留在旧位置的静态批次。
var _play_moving := false
## 有灯的摆件独立持有开关反馈和实际局部照明。
var _lamp: LampPower
## 绑定的实体墙、模型根及裁切材质，仅墙挂件持有。
var _mount_wall: RefCounted
var _mount_visual: Node3D
## 墙负责裁切的实例网格，提前登记以排除房间级材质接管。
var _mount_meshes: Array[MeshInstance3D] = []
var _mount_cutouts: CutoutMaterials
var _mount_coverage := 1.0
## 只登记完全静态、单网格、不透明的导入资产；机械椅、灯和角色保留独立提交。
var _static_mesh: MeshInstance3D
var _idle_player: AnimationPlayer
## 仅在当前视图与交互状态需要时驱动。
var _motion: Motion
var _motion_suspended := false
## 居民拍在电视或洗衣机外壳上的短促回弹，模型与挂在模型上的屏面一起运动。
var _knock: Tween
## 外壳受力前的真实变换；连续两拍共用同一基准，收势或切房时精确复位。
var _knock_rest := Transform3D.IDENTITY

## 入树后装配模型和轻量射线碰撞体。
func _ready() -> void:
	set_process(false)
	if definition == null or structure_proxy:
		return
	var accent: Light3D # 先找已有场景内光源，再使用目录摆件生成的补光。
	if definition.model != null:
		var visual: Node = definition.model.instantiate() # 已导入视觉资源的唯一实例。
		if visual is Node3D:
			visual.scale = definition.model_scale
			add_child(visual)
			if HomeDecorLayout.Mount.kind(definition.asset_id) in [&"wall", &"window"]:
				_register_mount_visual(visual)
			accent = visual.get_node_or_null("Accent") as Light3D
			_play_idle(visual)
			_register_static_mesh(visual)
			_motion = Motion.new(self, visual, definition, HomeDecorCatalog.ASSETS.get(definition.asset_id, {}))
		else:
			visual.free()
	if accent == null:
		accent = get_node_or_null("Accent") as Light3D
		if accent != null:
			var origin := find_child("LightAnchor", true, false) as Node3D # 新灯具的真实发光位置。
			if origin != null:
				accent.global_position = origin.global_position
				var pendant := find_child("MotionPendant", true, false) as Node3D # 吊灯摆动时补光随真实灯泡。
				if pendant != null:
					accent.reparent(pendant, true)
	if accent != null and HomeDecorCatalog.is_light(definition.asset_id):
		_lamp = LampPower.new(self, accent)
	var body := StaticBody3D.new() # 仅使用独立选取层，不模拟物理。
	_hit_body = body
	body.collision_layer = ATTIC_LAYER if room_id == &"attic" else GROUND_LAYER
	body.collision_mask = 0
	body.set_meta("home_object", self)
	add_child(body)
	if definition.pick_boxes.is_empty():
		_add_box(body, AABB(definition.hit_center - definition.hit_size * .5, definition.hit_size))
	else:
		for bounds: AABB in definition.pick_boxes: # 按真实部位登记，留出可见空隙。
			_add_box(body, bounds)
	if not definition.solid_only_boxes.is_empty():
		_solid_body = StaticBody3D.new() # 透明部件不会遮挡可见陈列物的射线。
		_solid_body.collision_layer = 0
		_solid_body.collision_mask = 0
		add_child(_solid_body)
		for bounds: AABB in definition.solid_only_boxes:
			_add_box(_solid_body, bounds)

## [param visual] 为实际装配的旋梯模型，归位和裁切仍由结构所有者管理。
func bind_structure_motion(visual: Node3D) -> void:
	if _motion != null and _motion._art == visual:
		return
	if _motion != null:
		_stop_motion()
	_motion = Motion.new(self, visual, definition, HomeDecorCatalog.ASSETS[definition.asset_id])

## [param confirmed] 只回馈落位。普通短点执行真实部件的动作。
func play_motion(confirmed := false) -> void:
	if _motion == null or not _can_animate():
		return
	var already := _motion.needs_mesh() # 一次连续点击只占用一个本地材质实例。
	_motion.cue(confirmed)
	if _static_mesh != null and already != _motion.needs_mesh():
		motion_submission_changed.emit()
	set_process(_motion.active())

## [param active] 为普通模式下的当前家具近景。
func set_motion_focus(active: bool) -> void:
	if _motion != null:
		_motion.set_focus(active)
		set_process(_can_animate() and _motion.active())

## [param seconds] 是真实媒体的播放时长，负数代表循环，零停止。
func set_motion_media(seconds: float) -> void:
	if _motion != null:
		_motion.set_media(seconds)
		set_process(_can_animate() and _motion.active())

## 返回正式装配的模型根，其世界变换已经包含房间、家具摆放与资源缩放。正在搬运的物件不能承接住户。
func resident_model() -> Node3D:
	return _motion._art if visible and not _play_moving and not structure_proxy and _motion != null else null

## 居民手掌实际接触机壳时给出一次机械回弹；原屏幕和柜门保持各自已有的操作状态。
func resident_knock() -> void:
	if not _can_animate() or _motion == null:
		return
	var heavy := definition.asset_id == &"washing_machine" # 洗衣机四脚着地，箱体只承受较小的行程。
	if not heavy and definition.asset_id != &"crt_tv":
		return
	_reset_knock()
	_knock_rest = _motion._art.transform
	play_motion(true)
	_knock = create_tween()
	_knock.tween_method(_sample_knock.bind(.024 if heavy else .066), 0.0, 1.0, .32 if heavy else .38)
	_knock.tween_callback(_reset_knock)

## [param phase] 从接触到复位；[param angle] 为绕底座俯仰的最大弧度，反向余震逐步衰减。
func _sample_knock(phase: float, angle: float) -> void:
	var recoil := sin(phase * TAU * 1.44) * pow(1.0 - phase, 2.1) # 先向后倾，再朝手掌方向短暂回摆。
	_motion._art.transform = _knock_rest * Transform3D(Basis(Vector3.RIGHT, -angle * recoil), Vector3.ZERO)

## 拍击结束、家具被搬起或离开当前视图时复位模型和它的真实屏面。
func _reset_knock() -> void:
	if _knock != null:
		_knock.kill()
		_knock = null
		_motion._art.transform = _knock_rest

## 房间提示与近景根据实际部件区分家具动作。
func has_motion_parts() -> bool:
	return _motion != null and _motion.articulated()

## 开合家具需要预先核对邻近空间。
func has_open_motion() -> bool:
	return _motion != null and _motion.opens()

## [param clearance] 为实际可用间隙换算的开合比例。
func set_opening_motion(clearance: float) -> void:
	if _motion != null:
		_motion.opening_room = clearance

## [param active] 在空间淡动接管材质前清除短暂的材质反馈。
func suspend_motion(active: bool) -> void:
	_motion_suspended = active
	_sync_motion()

## 一件家具完成动作或离开取景后立即归还临时材质。
func _process(delta: float) -> void:
	var already := _motion.needs_mesh() # 确认起止点才需要更新批次。
	_motion.advance(delta)
	_refresh_light()
	if _static_mesh != null and already != _motion.needs_mesh():
		motion_submission_changed.emit()
	if not _motion.active():
		set_process(false)

## 独立于鼠标的暂时屏蔽，保留物理、裁切和房间显示的权威状态。
func _can_animate() -> bool:
	return visible and is_visible_in_tree() and _room_pickable and _mount_coverage > .02 and not _motion_suspended and not _play_moving

## 在状态改变时暂停帧更新。墙完全收起时清除暂存在材质里的叠层。
func _sync_motion() -> void:
	if _motion == null:
		return
	if not _can_animate():
		_reset_knock()
		if is_processing() or _motion.needs_mesh():
			_stop_motion()
	else:
		set_process(_motion.active())

## 终止全部暂态并恢复真实光能。
func _stop_motion() -> void:
	var already := _motion.needs_mesh()
	_motion.stop()
	set_process(false)
	_refresh_light()
	if already and _static_mesh != null:
		motion_submission_changed.emit()

## 将 [param bounds] 的局部实体包络加入 [param body]，形状资源由定义共享。
func _add_box(body: CollisionObject3D, bounds: AABB) -> void:
	var shape := CollisionShape3D.new() # 独立形状节点，共享同定义的不可变盒。
	shape.shape = definition.pick_box_shape(bounds.size)
	shape.position = bounds.get_center()
	body.add_child(shape)

## 把实物形状共享给 [param body]；透明实物与可选取实物均参与游玩碰撞。
func copy_play_shapes(body: CollisionObject3D) -> void:
	for source_body: StaticBody3D in [_hit_body, _solid_body]:
		if source_body == null:
			continue
		for child: Node in source_body.get_children():
			var source := child as CollisionShape3D # 原有实物形状和本地偏移。
			var copy := CollisionShape3D.new() # 刚体持有独立节点，不复制形状资源。
			copy.shape = source.shape
			copy.transform = source.transform
			body.add_child(copy)

## [param moving] 决定是否退出静态合批。[param layer] 为非移动时的静态游玩碰撞位。
func set_play_state(moving: bool, layer: int) -> void:
	_play_moving = moving
	_play_layer = layer
	refresh_picking()

## [param hidden] 暂时隐藏已摆件及其代理，搬动预览失败时可以原位恢复。
func set_carried(hidden: bool) -> void:
	visible = not hidden
	refresh_picking()

## [param active] 为物件房间是否正在显示，搬动状态独立判定。
func set_room_pickable(active: bool) -> void:
	_room_pickable = active
	refresh_picking()

## 与正式选取层共享的可见资格；纯装修射线不能绕过墙体裁切。
func surface_pickable() -> bool:
	return visible and is_visible_in_tree() and _room_pickable and _mount_coverage > .37

## 根据当前桌面位置的楼层和可见状态重绑选取层。
func refresh_picking() -> void:
	if _hit_body != null:
		var layer := ATTIC_LAYER if room_id == &"attic" else GROUND_LAYER # 与楼层镜头一致。
		var desired := layer if surface_pickable() else 0 # 与装修投影共用可见资格。 # 射线仍会随楼层和取景改变。
		if visible and not _play_moving: # 镜头裁切仅收起选取层，静态障碍保留。
			desired |= _play_layer
		if _hit_body.collision_layer != desired:
			_hit_body.collision_layer = desired
	if _solid_body != null:
		var solid_layer := _play_layer if visible and not _play_moving else 0 # 不加入任何选取层。
		if _solid_body.collision_layer != solid_layer:
			_solid_body.collision_layer = solid_layer
	# 隐藏楼层、搬动中的对象无需持续计算待机动画；保留播放器进度。
	if is_instance_valid(_idle_player):
		var should_animate := visible and _room_pickable
		if _idle_player.active != should_animate:
			_idle_player.active = should_animate
	_sync_motion()

## 已装配实际照明的灯具才在交互面板提供开关。
func is_lamp() -> bool:
	return _lamp != null

## 显示已确认的目标状态，灯光继续完成短暂的亮灭过渡。
func lamp_is_on() -> bool:
	return _lamp != null and _lamp.on

## 房间按设计能量汇总灯具额度。
func lamp_nominal_energy() -> float:
	return _lamp.nominal_energy if _lamp != null else 0.0

## [param value] 来自正式档案。[param immediate] 用于装配首帧与试铺。
func set_lamp_on(value: bool, immediate := false) -> void:
	if _lamp != null:
		_lamp.set_on(value, immediate)

## [param value] 为房间照明额度比例。
func set_lamp_budget(value: float) -> void:
	if _lamp != null:
		_lamp.set_budget(value)

## [param alpha] 与正在切换的房间模型同步。
func set_light_stage(alpha: float) -> void:
	if _lamp != null:
		_lamp.set_stage(alpha)

## 光强同步实际墙覆盖率与家具反馈，保留每间房固有的补光额度。
func _refresh_light() -> void:
	if _lamp != null:
		var gain := _motion.light_gain if _motion != null else 1.0 # 保留安装完成与摆动反馈的能量变化。
		_lamp.refresh(_mount_coverage, gain)

## 将 [param visual] 纳入墙面裁切；原挂件与其承托物共用登记流程。
func _register_mount_visual(visual: Node3D) -> void:
	_mount_visual = visual
	if visual is MeshInstance3D:
		_mount_meshes.append(visual)
	for mesh: MeshInstance3D in visual.find_children("*", "MeshInstance3D", true, false):
		_mount_meshes.append(mesh)
	for mesh: MeshInstance3D in _mount_meshes:
		mesh.set_meta(&"home_fade_managed", true)

## 从墙挂承托面移回地面时完整恢复原材质及合批资格。
func _release_inherited_wall_visual() -> void:
	if _mount_cutouts != null:
		_mount_cutouts.restore()
		_mount_cutouts = null
	for mesh: MeshInstance3D in _mount_meshes:
		if is_instance_valid(mesh):
			mesh.remove_meta(&"home_fade_managed")
	if is_instance_valid(_mount_visual):
		_mount_visual.show()
	_mount_visual = null
	_mount_meshes.clear()

## 让挂件跟随 [param wall] 的实体遮挡变化，移动时可换用同一房间的另一面墙。
func bind_wall(wall: RefCounted, inherited := false) -> void:
	var own_wall := HomeDecorLayout.Mount.kind(definition.asset_id) in [&"wall", &"window"] # 固有挂件始终保留裁切登记。
	if inherited and wall != null and _mount_visual == null and _motion != null:
		_register_mount_visual(_motion._art)
	if _mount_wall == wall:
		return
	if _mount_wall != null:
		_mount_wall.coverage_changed.disconnect(_wall_coverage)
	_mount_wall = wall
	if wall != null:
		wall.coverage_changed.connect(_wall_coverage)
	_wall_coverage(wall.solid_coverage() if wall != null else 1.0)
	if not own_wall and wall == null:
		_release_inherited_wall_visual()

## 同步正式墙的 [param coverage]，只在发生裁切时创建覆盖材质。
func _wall_coverage(coverage: float) -> void:
	_mount_coverage = coverage
	if _mount_visual != null:
		if _mount_cutouts == null and coverage > .001 and coverage < .999:
			_mount_cutouts = CutoutMaterials.new(_mount_meshes)
		if _mount_cutouts != null:
			_mount_cutouts.set_coverage(coverage)
		_mount_visual.visible = coverage > .001
	if _motion != null:
		_motion.set_wall_coverage(coverage)
	_refresh_light()
	refresh_picking()

## 静态批次只使用已验证的单网格，源对象仍保留完整射线代理。
func static_render_mesh() -> MeshInstance3D:
	return null if _play_moving or _mount_wall != null or (_motion != null and _motion.needs_mesh()) else _static_mesh

## GLB 的单一不透明网格可共享同一 Mesh；不碰带脚本、灯光或独立关节的 TSCN。
func _register_static_mesh(visual: Node3D) -> void:
	if not definition.model.resource_path.ends_with(".glb") or not definition.animation_map.is_empty():
		return
	if HomeDecorCatalog.ASSETS.get(definition.asset_id, {}).get("category") != &"furniture":
		return
	if _mount_visual != null:
		return
	var meshes := visual.find_children("*", "MeshInstance3D", true, false)
	if visual is MeshInstance3D:
		meshes.append(visual)
	if meshes.size() != 1 or not visual.find_children("*", "AnimationPlayer", true, false).is_empty() \
			or not visual.find_children("*", "Light3D", true, false).is_empty():
		return
	var candidate := meshes[0] as MeshInstance3D
	if candidate.mesh == null or not candidate.visible or candidate.material_override != null \
			or candidate.material_overlay != null or candidate.skin != null:
		return
	# 特殊 LOD、裁切、透明度或遮挡配置仍使用独立网格。
	if candidate.lod_bias != 1.0 or candidate.visibility_range_begin != 0.0 \
			or candidate.visibility_range_end != 0.0 or candidate.transparency != 0.0 \
			or candidate.extra_cull_margin != 0.0 or candidate.custom_aabb != AABB():
		return
	for surface: int in candidate.mesh.get_surface_count():
		var material := candidate.get_active_material(surface) as StandardMaterial3D
		if material == null or material.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED \
				or candidate.get_surface_override_material(surface) != null:
			return
	_static_mesh = candidate

## 返回相机使用的世界坐标焦点。
func focus_position() -> Vector3:
	return to_global(definition.focus_offset) if definition != null else global_position

## [param visual] 的动画映射只作用于本实例，禁止修改共享导入动画资源。
func _play_idle(visual: Node3D) -> void:
	var clip: StringName = definition.animation_map.get(&"idle", &"") # 内容定义提供的语义映射。
	if clip.is_empty():
		return
	for child: Node in visual.find_children("*", "AnimationPlayer", true, false): # 兼容导入器生成的任意层级。
		var player := child as AnimationPlayer # 本实例的播放器。
		if player.has_animation(clip):
			player.animation_finished.connect(_repeat_idle.bind(player, clip))
			_idle_player = player
			player.play(clip)
			return

## [param finished] 为刚结束的片段；只循环配置的待机动作。
func _repeat_idle(finished: StringName, player: AnimationPlayer, clip: StringName) -> void:
	if finished == clip and is_instance_valid(player):
		player.play(clip)
		player.seek(0.0, true)
