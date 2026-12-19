## 嘉年华演员的分格原画。挂在原生 Body 下，受击变色、抛高、朝向、迷惑和退场仍随真身。
extends Sprite2D

## 当 [param joke] 对应的真实失手发生，在 [param point] 通知本关导播，标签本身不决定播出优先级。
signal missed(joke: StringName, point: Vector2)
## [param point] 处的真实重击，将 [param force] 传到台上的灯和两侧观众。
signal thump(point: Vector2, force: float)
## 高速横穿镜头前交出真正的机位 [param mark]，只在这卷短带内有效。
signal follow(mark: Node2D)

## 主人仅作弱节点引用，生命周期涵盖本图层。
var actor: Zombie000Base
## 行走与咀嚼用的动作时钟，单位为受速度倍率影响的秒。
var clock := 0.0
## 倒地时长。与死亡通知同步起算，不等演员的动作锁解除。
var _knockout := 0.0
## 图集里连续四张倒地画的起点，负值表示交给当前演员自己处理。
var _fall := 12
## 脚底注册点。它与场上碰撞基准不一定同高。
var _foot := Vector2.ZERO
## 仅在出生时计算每张整格的场内高度。
var _ratio := 1.0
## 特技与演技共用的本体取帧方法。
var _sample: Callable
## 实体动画树提供的播放位置，可用于对齐动画方法轨。
var track: AnimationNodeStateMachinePlayback

## [param who] 保留技能树与碰撞，[param atlas] 每行四格，格子在场内显示为 [param size] 像素。
## [param fall] 指向首张摔倒姿势，[param foot] 是相对真身的脚底偏移。仅在本体就绪时安装一次。
func dress(who: Zombie000Base, atlas: Texture2D, size: float, fall := 12, foot := Vector2.ZERO) -> void:
	actor = who
	name = &"Footlights"
	_sample = Callable(who, &"carnival_pose")
	texture = atlas
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	hframes = 4
	var step := atlas.get_width() / 4.0 # 图集规格以方形原画为单位。
	vframes = roundi(atlas.get_height() / step)
	_ratio = size / step
	offset = Vector2(0, 8.0 - step * 0.5)
	_foot = foot
	_fall = fall
	pose(0)
	var tree := who.get_node_or_null(^"AnimationTree") as AnimationTree # 仅需要与原生方法轨对齐的演员使用。
	if tree != null:
		track = tree.get("parameters/StateMachine/playback") as AnimationNodeStateMachinePlayback
	who.body.get_node(^"BodyCorrect").hide()
	var drops := who.body.get_node_or_null(^"NodeDrop") as CanvasItem # 避免旧骨架的散件和整张倒地姿势重叠。
	if drops != null:
		drops.hide()
		for fragment: Node in drops.get_children(): # 原生部件断裂后会重新挂到行容器，单独关闭其绘制。
			if fragment is CanvasItem:
				(fragment as CanvasItem).hide()
	who.body.add_child(self)

## 以 [param tag] 将动作报给有订阅的观众席。[param offset_at] 从角色基准移到实际出事处，倒挂时可另对准横杆。
func stumble(tag: StringName, offset_at := Vector2(0,-61)) -> void:
	if not actor.is_show and not actor.is_hypno and not actor.retiring_from_battle:
		missed.emit(tag,actor.global_position+offset_at)

## 切到 [param index] 号画，按像素施加 [param shift]，绕脚底旋转 [param tilt] 弧度。
## [param stretch] 只在起落点夸张体积，不负责制造中间帧。
func pose(index: int, shift := Vector2.ZERO, tilt := 0.0, stretch := Vector2.ONE) -> void:
	frame = index
	position = _foot + shift
	rotation = tilt
	scale = stretch * _ratio

## 按 [param seconds] 秒取一周动作中 [param frames] 个曝光位的当前索引，重复索引用于延长停顿。
func exposure(seconds: float, frames: int) -> int:
	return floori(clock * frames / seconds) % frames

## [param delta] 是游戏秒，冻结、停战时保持构图，死亡特写可以在硬控中完成。
func _process(delta: float) -> void:
	if actor.is_death and _fall >= 0:
		_knockout += delta
		if _knockout < 0.10:
			pose(_fall)
		elif _knockout < 0.29:
			var u := (_knockout - 0.10) / 0.19 # 翻身越过重心，身体落回原行。
			pose(_fall + 1,Vector2(12*u,-84*u*(1-u)),0.25*(u-0.5))
		elif _knockout < 0.45:
			pose(_fall + 2,Vector2(12,0))
		else:
			pose(_fall + 3,Vector2(13,5),0.0,Vector2(1.06,1.0))
			set_process(false)
		return
	var amount := delta # 展示模式不依赖棋盘和行动组件。
	if not actor.is_show:
		amount = 0.0 if actor.is_action_suspended() else delta * actor.speed_factor_product()
	clock += amount
	_sample.call(self,amount)
