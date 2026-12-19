## 002-CMT。两声钟各切出一对半平面，时间压力相乘。甲板受光和脚点判定共用直线的法式方程。
extends RefCounted

## 本关共用的角色簿与托盘地锚。
const Crew := preload("res://scripts/adventure/clock_tower/workforce/crew.gd")
## 从第一声开始，两声钟各自作用的时间。
const DURATION := 12.
## 脚点判定与日食边缘共用的矩形，单位是未缩放的战场逻辑像素。
const BOUNDS := Rect2(184.,219.,1003.,516.)
## 战场原生角色登记表。
var crew: Crew
## 受光面仅限当前升降台。
var metal: ShaderMaterial
## 两条直线的法向、截距和是否已敲响。只在实际换向时上传，不随余辉产生数组拷贝。
var normals := PackedVector4Array([Vector4.ZERO,Vector4.ZERO])
## 前两项为负侧、正侧的真实倍率。后两项为其二进制对数，材质可直接叠加光照级差。
var ratios := PackedVector4Array([Vector4.ONE,Vector4.ONE])
## 两次余音分别倒数。
var remains := Vector2.ZERO
## 本源当前施加的合成倍率，用来及时撤销离场影响。
var applied: Dictionary[int,float] = {}
## 交点取自甲板中央三个区，第二声必须横过第一声。
var pivot := Vector2.ZERO
## 两枚对向斜切的法向弧度。
var directions := Vector2.ZERO

## 塔井与眼前的薄雾只接收折射，不会改变承台或人物的位置。
var sky: ShaderMaterial
## 近景透镜只在落钟的瞬间接收抵达的焦散。
var lens: ShaderMaterial
## 两口祷钟各自触到铜壁的投影位置，和音源共用同一组点。
var mouths := Vector4.ZERO
## 镜头与板材共用两次触点的局部秒数，负数表示尚未撞响。
var trace := Vector4(-1.,-1.,.0,.0)
## 两声各自的可见度、交点日面的像素半径和日冕亮度。稳定期不再提交相同的常量。
var chime_light := Vector4.ZERO

## [param nave] 只折射塔井，[param glass] 负责近处的锋面。两个接触点 [param left] 和 [param right] 取自装配后的钟舌。
func listen(nave: ShaderMaterial,glass: ShaderMaterial,left: Vector2,right: Vector2) -> void:
	sky = nave
	lens = glass
	mouths = Vector4(left.x,left.y,right.x,right.y)
	for face: ShaderMaterial in [metal,sky,lens]: # 统一使用战场像素，兼容战斗镜头的反冲和回正。
		face.set_shader_parameter("strikers",mouths)
		face.set_shader_parameter("field_box",Vector4(BOUNDS.get_center().x,BOUNDS.get_center().y,BOUNDS.size.x*.5,BOUNDS.size.y*.5))

## 取渲染插值的游戏秒 [param ahead]，把钟口到刻线的传播时间交给材质。
## [param sparse] 保留分区、明暗边界与日环，只省去细碎的流光；返回是否还需要近景透镜。
func engrave(ahead: float,sparse: bool) -> bool:
	if remains==Vector2.ZERO:
		return false
	trace = Vector4(-1.,-1.,pivot.x,pivot.y)
	var fade := Vector4.ZERO # 两次衰减只在当前帧算一遍，供前后景同时使用。
	var recent := false # 维持约一拍，之后只看板面和井壁。
	for i: int in range(2): # 十二拍后先响的一侧先撤去。
		if remains[i]>.0:
			trace[i] = minf(DURATION,DURATION-remains[i]+ahead)
			recent = recent or trace[i]<1.42
			fade[i] = smoothstep(.0,.46,DURATION-trace[i])
	if fade.x*fade.y>.0:
		fade.w = .0 if sparse else 1.-smoothstep(.08,1.13,trace.y)
		fade.z = (30.+15.*fade.w)*smoothstep(.0,.222,trace.y)
	if fade!=chime_light:
		chime_light = fade
		metal.set_shader_parameter("chime_light",fade)
		sky.set_shader_parameter("chime_light",fade)
	metal.set_shader_parameter("division",trace)
	metal.set_shader_parameter("spare_marks",sparse)
	sky.set_shader_parameter("division",trace)
	lens.set_shader_parameter("division",Vector4(-1.,-1.,.0,.0) if sparse else trace)
	return recent and not sparse

## 把 [param group] 的地锚与 [param deck] 的受光面关联起来。
func _init(group: Crew, deck: ShaderMaterial) -> void:
	crew = group
	metal = deck

## 敲击 [param i] 号钟。[param fallen] 时差扩大，急侧明显失色，双重急侧才出现日全食。
func chime(i: int,fallen: bool) -> void:
	if i==0:
		pivot = Vector2(randf_range(536.,814.),randf_range(372.,541.))
		var side := 1. if randf()<.5 else -1. # 第一条线从左上或右上进入。
		directions = Vector2(side*randf_range(.64,1.18),-side*randf_range(.66,1.11))
	var n := Vector2.from_angle(directions[i]+(PI if randf()<.5 else .0)) # 正侧随机，决定哪半边承受高压。
	normals[i] = Vector4(n.x,n.y,pivot.dot(n),1.)
	var mild := randi_range(2,4)+(2 if fallen else 0) # 以十二等分音程确定较缓侧。
	var severe := randi_range(6,9)+(3 if fallen else 0) # 较急侧两次叠乘后最多四倍。
	ratios[i] = Vector4(pow(2.,mild/12.),pow(2.,severe/12.),mild/12.,severe/12.)
	remains[i] = DURATION
	for face: ShaderMaterial in [metal,sky,lens]: # 井壁和薄雾从绝对时间求衰减，只需在实际换向时读入法线。
		face.set_shader_parameter("ratios",ratios)
		face.set_shader_parameter("meridians",normals)
	_refresh()

## [param point] 所处的两片钟影。僵尸直接取积，植物取倒数。
func pressure(point: Vector2) -> float:
	var multiplier := 1. # 不在任何钟影下时保持原速。
	for i: int in range(2): # 两条分界独立退场。
		if remains[i]>.0:
			var cut := normals[i] # 点积同下方甲板着色器。
			multiplier *= ratios[i].y if cut.x*point.x+cut.y*point.y>=cut.z else ratios[i].x
	return multiplier

## 每个物理步重新判定跨界脚点，分别扣除 [param delta] 秒。
func advance(delta: float) -> void:
	if remains==Vector2.ZERO:
		return
	for i: int in range(2): # 单独到时的切线先撤销，另一道仍保留全部效力。
		remains[i] = maxf(.0,remains[i]-delta)
	_refresh()

## 僵尸过最外格与植物换盘都在同一帧刷新，不把首领当作杂兵。
func _refresh() -> void:
	if remains==Vector2.ZERO:
		release()
		return
	for id: int in applied.keys(): # 移出本关登记表的实体需清掉速度源。
		if not crew.actors.has(id):
			_revoke(id)
	for id: int in crew.actors: # 读取实体而非把倍率绑在伤害区上。
		var body := instance_from_id(id) as Character000Base # 只遍历当前存活的角色。
		if not crew.memory.living(body):
			applied.erase(id)
			continue
		var at := body.global_position # 僵尸的真实行走脚点。
		if body is Plant000Base and is_instance_valid(body.plant_cell):
			at = Crew.foot(body.plant_cell)
		elif not body is Zombie000Base or body.is_hypno:
			if applied.has(id):
				_revoke(id)
			continue
		var ratio := pressure(at) if BOUNDS.has_point(at) else 1. # 尚在井外的敌人不受影响。
		if is_equal_approx(applied.get(id,1.),ratio):
			continue
		if ratio==1.:
			_revoke(id)
			continue
		if body is Plant000Base:
			body.set_action_slowdown(get_instance_id(),1./ratio)
		else:
			body.set_action_speedup(get_instance_id(),ratio)
		applied[id] = ratio

## 解除 [param id] 的钟影，保留平台、怀表及枯竭对它的作用。
func _revoke(id: int) -> void:
	var actor := instance_from_id(id) as Character000Base # 移出场景的实体可已销毁。
	if crew.memory.living(actor):
		if actor is Plant000Base:
			actor.set_action_slowdown(get_instance_id(),1.)
		else:
			actor.set_action_speedup(get_instance_id(),1.)
	applied.erase(id)

## 两声全部静默或首领死亡时清理速度源。
func release() -> void:
	remains = Vector2.ZERO
	normals.fill(Vector4.ZERO)
	chime_light = Vector4.ZERO
	trace = Vector4(-1.,-1.,.0,.0)
	for face: ShaderMaterial in [metal,sky,lens]: # 跨阶段的余震可以继续，过期的刻度不能还留在雾里。
		if face:
			face.set_shader_parameter("meridians",normals)
			face.set_shader_parameter("division",trace)
			face.set_shader_parameter("chime_light",chime_light)
	for id: int in applied.keys(): # 使用快照，解除时会同步删项。
		_revoke(id)
