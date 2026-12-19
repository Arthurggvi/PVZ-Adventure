## 备战时把本局真实的预览演员安排在浅水区。仍由 ZombieShowInStart 实例化、按图鉴隐藏和分批回收。
extends Panel

## 同一个反射相机供选卡和战斗使用。
const Mirror := preload("res://scripts/adventure/sunlit_stream/mirror.gd")
## 水面与镜头的有限生命周期。
const Stream := preload("res://scripts/adventure/sunlit_stream/stream.gd")
## 普通僵尸分件和本关泳姿。
const Swimmer := preload("res://scripts/character/zombie/sunlit_stream/swimmer.gd")
## 对齐关卡注册表的物种编号。
const Species := CharacterRegistry.ZombieType
## 每种只摆一位。浮标、竹篙、旗杆和左右臂需要额外空隙。
const PLACES := {
	Species.Z001Norm: Vector2(712.,164.),
	Species.Z002Flag: Vector2(842.,136.),
	Species.Z003Cone: Vector2(993.,184.),
	Species.Z005Bucket: Vector2(789.,263.),
	Species.Z012Snorkle: Vector2(933.,269.),
	Species.Z067Angler: Vector2(835.,446.),
	Species.Z068Punter: Vector2(968.,413.),
	Species.Z069LotusImp: Vector2(698.,351.),
	Species.Z070FireflyCatcher: Vector2(861.,340.),
	Species.Z071BottleDrifter: Vector2(831.,340.),
}
## 同一组动画由正式关卡的原生预览池维护。
var casting: ZombieShowInStart
## 玉色说明签由本关界面创建，位于备战卡栏旁。
var note: Label
## 近景的水流和反光。
var stream: Stream
## 对应实际分件姿态的倒影。
var mirror: Mirror
## 已经定位过的预览角色数，不重复执行姿势初始化。
var arranged := 0
## 上一位浮标提示对应的物种；鼠标离开恢复种植提示。
var focus := -1
## 关闭中同一帧可能还要提交镜像。
var active := true
## 按压或悬停时的短提示。只解释当前画面里看得见的种类。
const GUIDES := {
	Species.Z001Norm: ["游泳圈僵尸　·　慢悠悠地划水。","Ducky tube   ·   Paddles gently upstream."],
	Species.Z002Flag: ["游泳圈旗帜僵尸　·　红旗后面跟着一大波。","Flag bearer   ·   The next surge follows his flag."],
	Species.Z003Cone: ["游泳圈路障僵尸　·　路障先替他挡住攻击。","Conehead   ·   His cone takes the first hits."],
	Species.Z005Bucket: ["游泳圈铁桶僵尸　·　铁桶很结实，留足火力。","Buckethead   ·   Bring extra firepower."],
	Species.Z012Snorkle: ["潜水僵尸　·　循着气泡找他，进食时会浮上来。","Snorkeler   ·   Watch the bubbles. He surfaces to eat."],
	Species.Z067Angler: ["垂钓僵尸　·　浮漂点两下，他就会收线靠近。","Angler   ·   Two dips, then he reels himself in."],
	Species.Z068Punter: ["撑篙僵尸　·　打散竹筏，他就得自己划水。","Punter   ·   Break the raft to slow him down."],
	Species.Z069LotusImp: ["荷叶伞僵尸　·　靠近睡莲会举盾，雨大时会翻伞。","Lotus imp   ·   His leaf shields him until rain tips it."],
	Species.Z070FireflyCatcher: ["捕萤僵尸　·　三次命中就能放出罐里的萤火。","Firefly catcher   ·   Three hits free the lights."],
	Species.Z071BottleDrifter: ["漂流瓶僵尸　·　看好他怀里的信。","Bottle drifter   ·   Keep an eye on those letters."],
}
## 借卡提示只在选卡旁显示一次，不遮挡入场镜头。
const DEFAULT := ["没带睡莲时可借一张，种好再放植物。\n每片睡莲漂过两格，会结出 25 阳光。","Borrow a lily pad if needed. Plant on it to drift. Each pad yields 25 sun after two tiles."]

## 将 [param manager] 的原生预览放进 [param creek] 的浅滩。用 [param glass] 生成倒影，[param caption] 显示已发现僵尸的提示。
func install(manager: ZombieManager, creek: Stream, glass: Mirror, caption: Label) -> void:
	add_theme_stylebox_override("panel",StyleBoxEmpty.new())
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	position = manager.main_game.camera_2d.zombie_preview_position
	size = Vector2(1066.,600.)
	casting = manager.zombie_show_in_start
	casting.show_zombie_panel = self
	casting.default_show_zombie_num_range = Vector2i.ONE
	casting.special_show_zombie_num_range = {Species.Z002Flag:Vector2i.ONE}
	stream = creek
	mirror = glass
	note = caption
	_hint(0)
	stream.staging.connect(_pose)

## 接入 [param actor] 的待机分件。选卡演员只改显示，不注册为存活的泳者。
func _seat(actor: Zombie000Base) -> void:
	actor.position = PLACES.get(actor.zombie_type,Vector2(887.,363.))
	actor.scale *= .88
	actor.shadow.hide()
	# 预览演员处在临时的画布上，阻断随机初始位置造成的真实池塘入水和二次下沉。
	actor.swim_box_component.lock_swim_pose()
	actor.swim_box_component.water_contact_area.monitoring = false
	if actor is Zombie001Norm:
		actor.is_idle = false
		actor.is_swimming = true
		var animator := actor.anim_component as AnimComponentNorm # 仍让普通僵尸的泳姿轨道接管头、手、衣摆和浪花。
		var playback := animator.animation_tree.get("parameters/StateMachine/playback") as AnimationNodeStateMachinePlayback # 预览无行走和攻击逻辑。
		playback.start(&"Zombie_swim")
		actor.get_node(^"Body/BodyCorrect/leg").hide()
		if actor is Swimmer:
			actor.costume.body.position.y -= 17.
			actor.costume.illuminate(stream.optics.view.get_texture())
		else:
			actor.get_node(^"Body/BodyCorrect/Zombie_duckytube").show()
		actor.body.pose_position.y = 30.
	elif actor is Zombie012Snorkle:
		actor.body.pose_position.y = 55.
		actor.swim_box_component.clip_at_waterline(false)
	mirror.capture(actor)

## [param species] 为已经显示的物种编号；0 表示回到种植提示。
func _hint(species: int) -> void:
	if focus==species or not is_instance_valid(note):
		return
	focus = species
	var hints: Array = GUIDES.get(species,DEFAULT) # 不展示未遇到的稀有漂流瓶。
	note.text = hints[0 if Global.localization.get_locale()=="zh_CN" else 1]

## [param delta] 是备战经过的秒数。演员随镜头从上游入画，交还控制权时关闭所有预览倒影。
func _pose(delta: float) -> void:
	if not active:
		return
	var actors := casting.show_zombies_array # 复用正在分批创建的原生数组。
	while arranged<actors.size():
		_seat(actors[arranged])
		arranged += 1
	var mouse := get_local_mouse_position() # 移动端轻触也能查看。
	var nearest := 0 # 没有选中任何人时介绍本关睡莲。
	var gap := 57.*57. # 取最接近指尖的中心。
	mirror.begin(delta)
	for actor: Zombie000Base in actors: # 各自保留原生待机表情。
		if not is_instance_valid(actor):
			continue
		var foot: Vector2 = PLACES.get(actor.zombie_type,Vector2(887.,363.)) # 水面接触点。
		actor.position = foot+Vector2(3.8*sin(stream.bank_time*.9+foot.x),1.97*sin(stream.bank_time*2.06+foot.y))
		var center := actor.position-Vector2(10.,30.) # 交互围绕人而非帽尖或鱼线。
		var d := center.distance_squared_to(mouse) # 多个可见人影相邻时只指向一位。
		if d<gap:
			gap = d
			nearest = actor.zombie_type
		var spot := actor.get_global_transform_with_canvas().origin # 采用新机位，覆盖选卡镜头横移。
		if spot.x<610. or spot.x>1108.:
			continue
		var p := stream.optics.footprint(spot) # 将 2D 预览脚点投回真实斜视水面。
		stream.surface.shade(p,Vector2(.128,.149),.71)
		mirror.cast(spot,p,true)
	_hint(nearest)
	mirror.expose(stream.surface)

## 卡组确认后即收起演员，统一区域管理器随后负责逐帧回收。
func depart() -> void:
	active = false
	hide()
	mirror.hide_image()
	if stream.staging.is_connected(_pose):
		stream.staging.disconnect(_pose)
