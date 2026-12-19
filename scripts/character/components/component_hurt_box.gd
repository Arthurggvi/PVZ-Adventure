extends ComponentNormBase
## 被攻击组件
class_name HurtBoxComponent

## 实际承受攻击的区域；攻击方使用其位置与重叠结果确定命中。
@onready var hurt_box_real: Area2D = %HurtBoxReal
## 只有正式出战的僵尸和僵王受当前战斗视口限制。
var _limited_to_battle_view: bool = false

## 先保留组件默认开关，等待正式角色明确启用入屏规则。
func _ready() -> void:
	super()
	set_physics_process(false)

## 初始就检查受击框，避免场外出生的单位先发布一次可用碰撞，再等待入屏。
func limit_to_battle_view() -> void:
	_limited_to_battle_view = true
	_sync_battle_view()
	set_physics_process(true)

## [param _delta] 不用于计时；每个物理步同步相机、角色和受击形状的位置。
func _physics_process(_delta: float) -> void:
	_sync_battle_view()

## 跨过视口边缘时更新碰撞资格，使已有重叠的索敌组件收到进入或退出事件。
func _sync_battle_view() -> void:
	var visible_now: bool = is_in_battle_view() # 每步只在资格变化时更新物理区域。
	if visible_now != bool(is_enable_factors.get(E_IsEnableFactor.BattleViewport, true)):
		change_is_enabling(visible_now, E_IsEnableFactor.BattleViewport)

## 返回此刻是否符合视口限制。受击形状与视口有交集即可，包括部分入屏的单位。
## 使用画布变换处理镜头缩放及偏移，大型僵王也按实际受击位置判断。
func is_in_battle_view() -> bool:
	if not _limited_to_battle_view:
		return true
	if not is_instance_valid(hurt_box_real) or not hurt_box_real.is_inside_tree():
		return false
	var view: Rect2 = hurt_box_real.get_viewport_rect() # 当前有效画幅，单位为视口像素。
	if hurt_box_real.get_child_count() == 1:
		var collider := hurt_box_real.get_child(0) as CollisionShape2D # 普通僵尸使用单个原生形状。
		if collider != null:
			return not collider.disabled and collider.shape != null \
				and view.intersects(collider.get_global_transform_with_canvas() * collider.shape.get_rect())
	var to_view: Transform2D = hurt_box_real.get_global_transform_with_canvas() # 多个形状共用区域的画布变换。
	for owner_id: int in hurt_box_real.get_shape_owners(): # 每个形状所有者可独立启停。
		if hurt_box_real.is_shape_owner_disabled(owner_id):
			continue
		var pose: Transform2D = to_view * hurt_box_real.shape_owner_get_transform(owner_id) # 含形状的局部偏移。
		for index: int in range(hurt_box_real.shape_owner_get_shape_count(owner_id)): # 多形状单位以任一有效形状为准。
			var shape: Shape2D = hurt_box_real.shape_owner_get_shape(owner_id, index) # 原生受击形状资源。
			if shape != null and view.intersects(pose * shape.get_rect()):
				return true
	return false

## 返回当前是否可作为受击候选，复核尚未同步给物理重叠的视口变化。
func can_be_hit() -> bool:
	return is_enabling and is_in_battle_view() \
		and (not owner is Character000Base or owner.phase_allows_hit())

 #在碰撞区域内修改属性似乎没有作用
## 启用组件
## [param is_enable_factor] 本次启用或禁用操作对应的原因，避免覆盖其他原因的禁用状态。
func enable_component(is_enable_factor:E_IsEnableFactor):
	super(is_enable_factor)
	if is_enabling:
		# 当前受击子区域；延迟更新其可被检测状态，避开物理回调期间直接修改。
		for area:Area2D in get_children():
			#area.set_deferred("monitorable", true)
			call_deferred("update_area_monitorable", area, true)

## 禁用组件
## [param is_enable_factor] 本次启用或禁用操作对应的原因，避免覆盖其他原因的禁用状态。
func disable_component(is_enable_factor:E_IsEnableFactor):
	#print_debug("受击组件")
	super(is_enable_factor)
	if is_enable_factor == E_IsEnableFactor.Death:
		set_physics_process(false)
	if not is_enabling:
		# 当前受击子区域；延迟更新其可被检测状态，避开物理回调期间直接修改。
		for area:Area2D in get_children():
			call_deferred("update_area_monitorable", area, false)
			#area.set_deferred("monitorable", false)

## 更新区域是否可以被检查
## [param area] 要更新检测状态的受击区域。
## [param v] 区域是否允许被其他区域检测，true 表示允许。
func update_area_monitorable(area:Area2D, v:bool) -> void:
	# 延迟调用可能跨相位提交；复核最终启停原因。
	if owner is Character000Base and is_instance_valid(owner.battle_phase_policy):
		v = v and is_enabling and owner.phase_allows_hit()
	area.monitorable = v

	## INFO: 更新 monitoring 才会更新 monitorable
	area.monitoring = not area.monitoring
	area.monitoring = not area.monitoring
