## 花火立刻触发实际生产，再向当前棋盘错峰投放本等级的额外阳光。
extends CharacterSkillEffect

## 花粉绽放和天降阳光共同对齐收幕。
const Visual = preload("res://scripts/adventure/skills/sunflower_girl_field_visual.gd")
## 满级十二枚时覆盖六列两行，避免拾取点扎堆。
const RAIN_LAYOUT := Vector2i(6, 2)
## 额外天降阳光的单枚上限，最后一枚可保留不足整份的余数。
const MAX_PIECE: int = 25
## 第一枚在 Cut-in 开始退场附近从视口上方出现，单位为实际秒。
const RAIN_LEAD: float = 0.86

## 返回 [param rank] 的生产轮数和额外掉落价值。
func rank_description(rank: int) -> String:
	return "立即使全场友方阳光生产单位各生产 %d 次，并从空中额外落下共 %d 点可拾取阳光。开战即可使用。" % [
		_production_rounds(rank), _rain_value(rank)]

## 返回 [param rank] 的直接生产轮数和额外掉落价值。
func rank_metrics(rank: int) -> Dictionary[String, String]:
	return {"生产轮数": "%d轮" % _production_rounds(rank), "额外阳光": str(_rain_value(rank))}

## [param context] 必须属于可施放的战斗，并且存在本关的阳光掉落层。
func can_execute(context: CharacterSkillContext) -> bool:
	return context != null and context.is_active() and is_instance_valid(context.game.suns) \
		and context.game.suns.is_inside_tree() and not context.game.suns.is_queued_for_deletion()

## 按 [param context] 立即结算所有实际产光者。空场仍会安排额外天降阳光。
func execute(context: CharacterSkillContext) -> bool:
	var source: RepeaterShotContext = context.state_source() # 延时掉落不能穿过续战阶段或轮次。
	if source == null:
		return false
	var bounds: Rect2 = BoardQueries.bounds(context.board.cells()) # 演出尺度和雨点分布共用同一份棋盘边界。
	var origins: PackedVector2Array = _trigger_production(context, source, _production_rounds(context.rank)) # 绽放只标出实际产光者。
	var visual: SunflowerGirlFieldVisual = Visual.play_harvest(source, bounds, origins) # 散落阳光会向同一个世界演出登记。
	if source.is_active():
		_queue_rain(source, bounds, _rain_value(context.rank), visual)
	return true

## 为 [param context] 的友方生产单位结算 [param rounds] 轮，合并 [param source] 的生产声。
## 返回真实产光位置，供有限花瓣反馈使用。
func _trigger_production(context: CharacterSkillContext, source: RepeaterShotContext, rounds: int) -> PackedVector2Array:
	var origins := PackedVector2Array() # 伴生、多格占用不会重复登记同一单位。
	for plant: Plant000Base in CharacterSkillTargetQuery.friendly_plants(context): # 生产事件可能同步改变棋盘。
		if not source.is_active():
			break
		if not is_instance_valid(plant) or plant.is_hypno or plant.is_death or plant.is_queued_for_deletion():
			continue
		var producer: CreateSunComponent = CreateSunComponent.for_plant(plant) # 沿用原生转职、幼苗及成长产值。
		if producer == null or not producer.is_node_ready():
			continue
		var origin: Vector2 = plant.global_position # 在回调可能移除植株之前记录表现位置。
		var produced: bool = false # 每株无论产出几轮，只绘制一次绽放。
		for _round: int in rounds: # 不重启正常生产倒计时。
			if not is_instance_valid(producer) or not source.is_active():
				break
			produced = producer.produce_for_skill() or produced
		if produced:
			origins.append(origin)
	if not origins.is_empty() and source.is_active():
		SoundManager.play_character_SFX(&"Throw1")
	return origins

## 在 [param source] 的棋盘 [param bounds] 内分批投放总计 [param value] 的额外阳光。
## 将成功生成的阳光登记给 [param visual]，演出离场后仍按战斗规则掉落。
func _queue_rain(source: RepeaterShotContext, bounds: Rect2, value: int, visual: SunflowerGirlFieldVisual) -> void:
	var game: MainGameManager = source.game # 由整场战斗持有时间轴，退出场景时自动释放。
	var screen: Rect2 = game.get_viewport().get_visible_rect() # 视口坐标使落点能避开卡栏及屏幕边缘。
	var safe_area := Rect2(screen.position + screen.size * Vector2(0.12, 0.25), screen.size * Vector2(0.78, 0.62)) # 小视口也保留拾取边距。
	var canvas: Transform2D = game.get_canvas_transform() # 将世界棋盘与实际可见区对齐。
	var area: Rect2 = safe_area.intersection(canvas * bounds) # 优先覆盖可见的种植区。
	if area.size.x < safe_area.size.x * 0.60 or area.size.y < safe_area.size.y * 0.6:
		area = safe_area # 稀疏或移动棋盘也保持分散、可拾取。
	var to_world: Transform2D = canvas.affine_inverse() # 落点随此后的相机运动与战场保持一致。
	var pitch: Vector2 = area.size / Vector2(RAIN_LAYOUT) # 每枚独占一个分区，抖动小于分区边距。
	var random := RandomNumberGenerator.new() # 这里只为演出采样，独立于自然刷怪和掉落随机流。
	var partitions: int = RAIN_LAYOUT.x * RAIN_LAYOUT.y # 满级输出也不会重复使用分区。
	var count: int = ceili(float(value) / float(MAX_PIECE)) # 未满级时最后一枚补足精确价值。
	var offset: int = random.randi_range(0, partitions - 1) # 每次由不同方向开始。
	var observer: WeakRef = weakref(visual) if visual != null else null # 雨点时间轴可活得比演出节点更久。
	var timeline: Tween = game.create_tween().set_ignore_time_scale(true) # 错峰跟随 Cut-in 的实际时间，暂停照常停止。
	timeline.tween_interval(RAIN_LEAD)
	for index: int in range(count): # 与十二互质的步长跳开相邻列，并交错上下两层。
		var slot: int = (offset + index * 5) % partitions # 有限投放也分布在不同方向。
		var column: int = slot % RAIN_LAYOUT.x # 分区横向索引。
		var row: int = floori(float(slot) / float(RAIN_LAYOUT.x)) # 同列两枚分属不同的前后排。
		var jitter := Vector2(random.randf_range(-0.22, 0.22), random.randf_range(-0.20, 0.20)) # 同时打破规则横线与纵线。
		var landing: Vector2 = area.position + pitch * (Vector2(column, row) + Vector2(0.5, 0.5) + jitter) # 本枚真实落点。
		var origin := Vector2(landing.x + pitch.x * random.randf_range(-0.40, 0.40), screen.position.y - screen.size.y * 0.10) # 从屏外略带侧滑入场。
		var seconds: float = 0.88 + (landing.y - origin.y) / screen.size.y * 0.65 + random.randf_range(-0.13, 0.13) # 深处多飞一会，入场先后与触地先后错开。
		var piece: int = mini(MAX_PIECE, value - index * MAX_PIECE) # 保证额外总值逐级精确。
		timeline.tween_callback(_drop_sun.bind(source, to_world * origin, to_world * landing, seconds, piece, observer))
		if index < count - 1:
			timeline.tween_interval(random.randf_range(0.058, 0.113))

## [param source] 仍有效时，让 [param value] 点阳光在 [param seconds] 游戏秒内从 [param origin] 到达 [param landing]。
## [param observer] 若仍能找到演出节点，则在真实阳光上添加尾迹。
func _drop_sun(source: RepeaterShotContext, origin: Vector2, landing: Vector2,
		seconds: float, value: int, observer: WeakRef) -> void:
	if not source.is_active():
		return
	var sun: Sun = BattleSunDrop.spawn_falling(source.game, origin, landing, value, seconds) # 保留原生掉落的交互和寿命。
	var visual: SunflowerGirlFieldVisual = observer.get_ref() as SunflowerGirlFieldVisual if observer != null else null # 回调被接纳后才读取软引用。
	if sun != null and visual != null and not visual.is_queued_for_deletion():
		visual.track_harvest_sun(sun, landing, seconds)

## [param rank] 满级时增加一轮独立的真实生产。
static func _production_rounds(rank: int) -> int:
	return 2 if rank >= CharacterSkillRoster.MAX_RANK else 1

## 返回 [param rank] 额外落地的阳光总值。
static func _rain_value(rank: int) -> int:
	return roundi(CharacterSkillRoster.rank_value(100.0, 300.0, rank))
