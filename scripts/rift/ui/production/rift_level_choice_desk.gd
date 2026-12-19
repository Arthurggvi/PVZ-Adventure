## 等级奖励在温室桌上拆封。保底容量与选中收益保持各自的视觉位置。
extends Control

## 牌桌复用相同的安全区、背景与说明字号规则。
const Phone := preload("res://scripts/rift/ui/production/rift_mobile_desk.gd")

## 等级进度与领奖的同一枚铜印。
const LevelMark := preload("res://scripts/rift/ui/production/rift_level_mark.gd")
## 真实配置对应的实印牌和材质。
const Reward := preload("res://scripts/rift/ui/production/rift_level_reward_card.gd")
## 大厅木纹迁移，沿用现有一次性窗光材质。
const LIGHT := preload("res://shaders/rift/rift_table_arrival.gdshader")
## 原实体工艺的翻纸声。
const Foley := preload("res://scripts/rift/ui/production/rift_commerce_sound.gd")
## 奖励实体沿用事件的入场、印面和落桌阴影。
const EventProps := preload("res://scripts/rift/ui/production/event/rift_event_props.gd")
## 奖励翻回时用同一个黄铜绿印反面。
const COVER := Reward.PRINTS+"gilt_back.webp"
## 已领取的物件交给下一页时仍采用同一牌姿。
const PASS := {"x":960.0,"y":553.0,"w":302.0,"h":423.0,"z":0.0,"rx":0.0,"ry":0.0,"rz":-.045,"alpha":1.0}
## 透视与触区都在原温室坐标内。
const DESIGN := RiftRouteConfig.DESIGN
## 实体全部落稳后的看牌时间，单位为秒。
const CARD_REWARD_HOLD: float = 1.0

## 真实冻结的当前轮。
var _state: RiftRunState
## 只在按下候选时将意图发给正式 Run 控制器。
var _request: Callable
## 原温室桌上的独立前景。
var _stage: Control
## 同步选关的木纹。
var _table: TextureRect
## 大厅进桌期间临时持有。
var _lighting: ShaderMaterial
## 拆封和选择后的实体照片，离场前只用一个。
var _lead: RiftRouteCard
## 当前页持有的封套材质。
var _cover: Texture2D
## 原实体卡共用的柔边投影。
var _shadow: Texture2D
## 已达到的待领取等级。
var _rank: LevelMark
## 保底容量与等级贴在一起，始终由规则读取。
var _bonus: Control
## 使用生命与背包原来的桌角工具。
var _chrome: RiftRouteChrome
## 只有保存失败才有额外说明。
var _notice: Label
## 冻结奖励保留实际数量和顺序。
var _tiles: Array[Reward] = []
## 保存权威结果之前阻止再次提交。
var _pending := ""
## 进页和发牌期间锁定输入。
var _moving := true
## 暂停菜单是否盖住当前桌面。
var _menu := false
## 每次拆封只在旧徽记翻过侧边时更换一次数字。
var _rank_turned := false
## 此页唯一的真实秒时间轴。
var _motion: Tween

## [param state] 已保存的升级检查点。开发旧规则仍由相同权威效果展示。
static func accepts(state: RiftRunState) -> bool:
	return state!=null and state.data.phase==RiftRunState.LEVEL

## [param state] 只准备下一手真正用到的印纸和原翻页声。
static func arrival_resources(state: RiftRunState) -> PackedStringArray:
	var paths := PackedStringArray([COVER,RiftRouteConfig.texture_path("table"),RiftRouteConfig.texture_path("shadow"),
		RiftRouteConfig.ART+"RiftSerif.otf",Foley.EVENT_ROOT+"transfer.ogg",Foley.EVENT_ROOT+"page.ogg",RiftUiFeedback.SOUND_ROOT+"growth.ogg"]) # 基础素材与正式首帧一致。
	for item: Dictionary in Reward.options(state): # 一次只读取冻结选项的纸芯。
		var path: String = Reward.PRINTS+str(item.print)+"_face.webp" # 同种效果共用纹理。
		if not paths.has(path): paths.append(path)
	return paths

## [param state] 冻结升级，[param requested] 原控制器，[param carry] 需要出现在第一帧的纸卡。
func setup(state: RiftRunState,requested: Callable,carry: Dictionary={}) -> void:
	_state=state
	_request=requested
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter=Control.MOUSE_FILTER_STOP
	_stage=Control.new()
	_stage.size=DESIGN
	_stage.clip_contents=true
	_stage.mouse_filter=Control.MOUSE_FILTER_IGNORE
	add_child(_stage)
	_table=TextureRect.new()
	_table.texture=RiftRouteConfig.texture("table")
	_table.size=DESIGN
	_table.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	_table.mouse_filter=Control.MOUSE_FILTER_IGNORE
	_stage.add_child(_table)
	_cover=load(COVER) as Texture2D
	_shadow=RiftRouteConfig.texture("shadow")
	_lead=RiftRouteCard.new()
	_lead.shadow_texture=_shadow
	_stage.add_child(_lead)
	_configure_photo(carry)
	_make_marks()
	_notice=RiftRouteConfig.caption(_stage,"",Vector2(470,878),Vector2(980,65),25)
	_notice.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	_notice.add_theme_color_override("font_color",Color("f0cd9b"))
	_chrome=RiftRouteChrome.new()
	_stage.add_child(_chrome)
	_chrome.setup(state,requested,true)
	_chrome.overlay_changed.connect(_overlay)
	_chrome.modulate.a=0.0
	_fill(state)
	if Global.mobile.enabled:
		Global.mobile.use_wide(self)
		Global.mobile.layout_changed.connect(_fit)
	resized.connect(_fit)
	_fit()

## [param launch] 大厅的同一窗光，转场完成后释放。
func prepare_table_light(launch: Texture2D) -> void:
	if launch==null: return
	_lighting=ShaderMaterial.new()
	_lighting.shader=LIGHT
	_lighting.set_shader_parameter(&"before_light",launch)
	_table.material=_lighting

## 旧的公共页面仍在绘制时，从透明木纹开始交接。
func cover_layout() -> void:
	_table.modulate.a=0.0

## [param state] 当前已保存候选，仅同一等级同一顺序允许原桌重读。
func matches(state: RiftRunState) -> bool:
	return accepts(state) and state.data.run_id==_state.data.run_id and state.data.level==_state.data.level \
		and state.data.level_offers==_state.data.level_offers

## [param state] 失败后读回的有效检查点，[param message] 本次失败提示。
func reconcile(state: RiftRunState,message: String) -> void:
	if not matches(state) or not preload("res://scripts/rift/ui/production/rift_view_revision.gd").accepts(_state,state): return
	_state=state
	_chrome.update_state(state)
	_pending=""
	_notice.text=message
	_sync_input()

## [param carry] 原战果或大厅相片，[param finished] 此轮牌已全部落定后开放输入。
func enter(carry: Dictionary,finished: Callable) -> void:
	if not carry.is_empty(): _configure_photo(carry)
	_deal(finished)

## [param state] 下一轮已提交的升级，[param carry] 上一份奖励翻出的纸卡，[param finished] 领取按钮恢复后调用。
func next_round(state: RiftRunState,carry: Dictionary,finished: Callable) -> void:
	_fill(state)
	enter(carry,finished)

## [param state] 存档的同一组候选。连续升级仍用现有桌角和等级徽记。
func _fill(state: RiftRunState) -> void:
	for tile: Reward in _tiles: # 只释放上一轮真正的牌面。
		_stage.remove_child(tile)
		tile.queue_free()
	_tiles.clear()
	_state=state
	_chrome.update_state(state)
	_notice.text=""
	for item: Dictionary in Reward.options(state): # 不生成新随机，也不改动候选顺序。
		var tile := Reward.new() # 原生输入区跟着印纸一起运动。
		_stage.add_child(tile)
		tile.setup(item,_shadow)
		tile.pressed.connect(_choose.bind(tile))
		tile.modulate.a=0.0
		_tiles.append(tile)
	_stage.move_child(_lead,-1)
	_stage.move_child(_chrome,-1)
	_moving=true
	_sync_input()

## [param carry] 实物的原图及设计坐标；空检查点用同工艺封套展开。
func _configure_photo(carry: Dictionary) -> void:
	var artwork: Texture2D = carry.get("art") as Texture2D # 正式场景只传值和资源键。
	if artwork==null and carry.has("face"):
		artwork=RiftRouteConfig.texture(str(carry.face))
	_lead.back_texture=artwork if artwork!=null else _cover
	_lead.set_pose(carry.get("pose",{"x":960.0,"y":520.0,"w":252.0,"h":353.0,"rz":-.09,"alpha":0.0}))

## 同一徽记升到桌边，符号与保底容量各占独立位置。
func _make_marks() -> void:
	_rank=LevelMark.new()
	_stage.add_child(_rank)
	_rank.setup(Vector2(896,120),false)
	_rank.show_level(int(_state.data.level))
	_rank.pivot_offset=_rank.size*.5
	_rank.modulate.a=0.0
	_bonus=Control.new()
	_bonus.position=Vector2(1046,167)
	_bonus.mouse_filter=Control.MOUSE_FILTER_IGNORE
	_stage.add_child(_bonus)
	_bonus.modulate.a=0.0

## 当前等级和这一档保底容量同步刻印，绝不会与可选扩军混成一个数字。
func _present_rank() -> void:
	var level: int = int(_state.data.level)+1 # 尚待确认的等级恰好是已领等级加一。
	_rank.show_level(level)
	var gain: int = _state.rules.level_curve.capacity_gain(level) if _state.rules.level_curve!=null else 0 # 旧规则没有保底。
	for child: Node in _bonus.get_children(): # 上一级的微型容量印在换轮时清除。
		_bonus.remove_child(child)
		child.queue_free()
	_bonus.accessibility_name=Global.localization.revision_text("ui.rift.ui.production.rift_level_choice_desk._present_rank", "升级必得容量 +%d")%gain if gain>0 else ""
	if gain<=0: return
	var cube := RiftAssemblyGlyph.icon(_bonus,"capacity",31) # 符号与容量奖励共用同一语义。
	cube.size=Vector2(31,31)
	cube.tint=Color("e1c68e")
	var amount: Label = RiftRouteConfig.caption(_bonus,"+%d"%gain,Vector2(39,-3),Vector2(110,36),29) # 只保留必要的收益数字。
	amount.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	amount.add_theme_color_override("font_color",Color("f0d6a6"))

## [param weight] 徽记翻面进度。旧数字随金属一起翻，在侧边才切换成新等级。
func _turn_rank(weight: float) -> void:
	var travel: float = smoothstep(0.0,1.0,weight) # 起步和抵达的角速度收缓。
	_rank.scale=Vector2(maxf(.065,absf(cos(travel*PI))),1.0+.075*sin(travel*PI))
	if not _rank_turned and weight>=.5:
		_rank_turned=true
		_present_rank()
		RiftUiFeedback.cue(self,"growth")

## [param finished] 纸牌落定后释放输入。照片先翻出封套，候选顺着同一中心错开发出。
func _deal(finished: Callable) -> void:
	_moving=true
	_rank_turned=false
	_sync_input()
	_motion=_tween()
	var origin: Dictionary = _lead.get_pose() # 保留战果首帧的真实姿态。
	_lead.show()
	_lead.modulate.a=1.0
	_lead.front_texture=_cover
	_motion.tween_method(_flip_in.bind(origin),0.0,RiftRouteTrajectory.TURN_SECONDS,.49)
	_motion.tween_property(_lead,"modulate:a",0.0,.16).set_delay(.40)
	if _table.modulate.a<1.0: _motion.tween_property(_table,"modulate:a",1.0,.24)
	if _lighting!=null: _motion.tween_method(_table_light,0.0,1.0,.49)
	_motion.tween_property(_rank,"modulate:a",1.0,.20).set_delay(.08)
	_motion.tween_method(_turn_rank,0.0,1.0,.34).set_delay(.19).set_trans(Tween.TRANS_LINEAR)
	_motion.tween_method(_rank.imprint,0.0,1.0,.35).set_delay(.45).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_motion.tween_property(_bonus,"modulate:a",1.0,.20).set_delay(.48)
	_motion.tween_property(_bonus,"position:y",167.0,.25).from(176.0).set_delay(.48)
	_motion.tween_property(_chrome,"modulate:a",1.0,.24).set_delay(.38)
	for index: int in _tiles.size(): # 只有中牌领先，两侧随后推近真实落点。
		var tile: Reward = _tiles[index] # 与鼠标热区共用相同补间。
		var offset: float = index-float(_tiles.size()-1)*.5 # 适配少于三张的已有配置。
		var seat := Vector2(960+offset*409.0,555+absf(offset)*22.0)-Reward.EXTENT*.5 # 沿用选关的宽松扇形。
		var delay: float = .325+.092*absf(offset)+.027*maxf(0.0,offset) # 第二张从首张牌下滑出。
		tile.position=Vector2(PASS.x,PASS.y)-Reward.EXTENT*.5
		tile.scale=Vector2(.92,.87)
		tile.rotation=float(PASS.rz)
		_motion.tween_property(tile,"position",seat,.43).set_delay(delay).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_motion.tween_property(tile,"scale",Vector2.ONE,.38).set_delay(delay)
		_motion.tween_property(tile,"rotation",offset*.047,.40).set_delay(delay)
		_motion.tween_property(tile,"modulate:a",1.0,.17).set_delay(delay)
	_motion.tween_callback(Foley.contact.bind(self,"transfer_rub",.31)).set_delay(.22)
	_motion.tween_callback(Foley.contact.bind(self,"page_settle",.24)).set_delay(.61)
	_motion.finished.connect(_settle.bind(finished),CONNECT_ONE_SHOT)

## [param elapsed] 透视翻面的原设计真实秒，[param origin] 首帧的实际相纸。
func _flip_in(elapsed: float,origin: Dictionary) -> void:
	_lead.set_pose(RiftRouteTrajectory.turn_pose(elapsed,origin,PASS))

## [param weight] 大厅与温室之间的窗光迁移率。
func _table_light(weight: float) -> void:
	_lighting.set_shader_parameter(&"light_travel",weight)
	if is_equal_approx(weight,1.0):
		_table.material=null
		_lighting=null

## [param finished] 最后一本已经落稳，可以交还真实选择。
func _settle(finished: Callable) -> void:
	_lead.hide()
	_lead.back_texture=null
	_lead.front_texture=null
	_moving=false
	_pending=""
	_sync_input()
	RiftTutorialCue.offer(self,"rift_level","选一项成长",_tiles,false,func(): return not _moving and not _menu and _pending.is_empty())
	if finished.is_valid(): finished.call()

## [param tile] 明确选中的冻结收益，一次点击即提交原事务。
func _choose(tile: Reward) -> void:
	if _moving or _menu or not _pending.is_empty(): return
	_pending=tile.id
	_notice.text=""
	_sync_input()
	_request.call("level",_pending,{})

## [param state] 已确认的快照，[param id] 真正领到的奖励，[param finished] 交出翻好的实体。
func play_committed(state: RiftRunState,id: String,finished: Callable) -> bool:
	if id!=_pending or not _tiles.any(func(tile: Reward) -> bool: return tile.id==id): return false
	RiftTutorialCue.complete(self,"rift_level")
	_moving=true
	_sync_input()
	_motion=_tween()
	var target := Vector2(PASS.x,PASS.y)-Reward.EXTENT*.5 # 最后一张牌翻回中心路径。
	var keep: Reward # 只有已保存的原牌收起。
	for tile: Reward in _tiles:
		_motion.tween_property(tile,"position",target,.36)
		_motion.tween_property(tile,"rotation",float(PASS.rz),.32)
		if tile.id==id:
			keep=tile
			tile.mark_claimed()
			_motion.tween_property(tile,"scale",Vector2.ONE*1.065,.15).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		else:
			_motion.tween_property(tile,"modulate:a",0.0,.22)
			_motion.tween_property(tile,"scale",Vector2.ONE*.69,.31)
	_stage.move_child(keep,_lead.get_index()-int(keep.get_index()<_lead.get_index()))
	if state.data.phase!=RiftRunState.LEVEL:
		_motion.tween_property(_rank,"modulate:a",0.0,.24).set_delay(.14)
		_motion.tween_property(_bonus,"modulate:a",0.0,.23).set_delay(.10)
	else:
		_motion.tween_property(_bonus,"modulate:a",0.0,.23)
	_motion.tween_property(_chrome,"modulate:a",0.0,.25)
	_motion.tween_callback(Foley.contact.bind(self,"transfer_rub",.34)).set_delay(.035)
	_motion.finished.connect(_show_card_rewards.bind(keep,state,finished),CONNECT_ONE_SHOT)
	return true

## [param keep] 已领取的选项纸卡，[param state] 保存后的库存，[param finished] 新桌的接手回调。
## 实体落稳并展示片刻后再翻页；没有新增卡时直接交接。
func _show_card_rewards(keep: Reward,state: RiftRunState,finished: Callable) -> void:
	var cards: Array[Dictionary] = _claimed_card_faces(state) # 实体展示使用本次入库的实际牌面。
	if not cards.is_empty():
		var props := EventProps.new() # 只在发卡时建立陈列，翻页前释放。
		props.mouse_filter=Control.MOUSE_FILTER_IGNORE
		# 将事件的左侧牌组移到桌面前沿，留出上方选项纸卡的空间。
		props.position=Vector2(DESIGN.x*.5,DESIGN.y-180.0)-EventProps.SEATS[0]
		_stage.add_child(props)
		props.present(cards)
		await props.settled
		RiftUiFeedback.cue(self,"card")
		_motion=_tween()
		_motion.tween_property(props,"modulate:a",0.0,.20).set_delay(CARD_REWARD_HOLD)
		await _motion.finished
		props.queue_free()
	_turn_claim(keep,finished)

## [param state] 本次领取后保存的快照。返回陈列可容纳的新增卡面，同名牌按实例区分。
func _claimed_card_faces(state: RiftRunState) -> Array[Dictionary]:
	var cards: Array[Dictionary] = [] # 两种卡共用事件的实体印刷资料。
	for kind: String in ["base","projectile"]: # 两类库存分别按自己的稳定实例编号排序。
		for uid: String in state.build.inventory.ids(kind): # 对比原桌仍持有的领取前库存。
			if _state.build.inventory.has_card(uid,kind):
				continue
			var record: Dictionary = state.build.inventory.card(uid) # 获取已冻结的稀有度、牌面和词条。
			cards.append(RiftPhysicalDescriptor.from_record(state,record,false,uid))
			if cards.size()==EventProps.MAX_ON_DESK:
				return cards
	return cards

## [param keep] 已领取的原纸，[param finished] 新桌的真实接手动作。
func _turn_claim(keep: Reward,finished: Callable) -> void:
	_motion=_tween()
	_motion.tween_property(keep,"scale",Vector2(.07,1.0),.16).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_motion.finished.connect(_offer_photo.bind(keep,finished),CONNECT_ONE_SHOT)

## [param keep] 已经转到侧边的纸面，[param finished] 接手同一个设计位置。
func _offer_photo(keep: Reward,finished: Callable) -> void:
	keep.hide()
	_lead.show()
	_lead.back_texture=_cover
	_lead.front_texture=null
	_lead.modulate.a=1.0
	_open_edge(0.0)
	_motion=_tween()
	_motion.tween_method(_open_edge,0.0,1.0,.21).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_motion.tween_callback(Foley.contact.bind(self,"page_settle",.27)).set_delay(.13)
	_motion.finished.connect(func(): finished.call(_lead.get_pose(),_cover),CONNECT_ONE_SHOT)

## [param weight] 侧边与平放的宽度插值，牌心保持相同。
func _open_edge(weight: float) -> void:
	var pose: Dictionary = PASS.duplicate() # 保留下一张桌能够消费的明确姿态。
	pose.w=lerpf(Reward.EXTENT.x*.07,float(PASS.w),weight)
	_lead.set_pose(pose)

## [param active] 暂停菜单锁住桌面。打开后只原地保留真实候选。
func _overlay(active: bool) -> void:
	_menu=active
	_sync_input()

## 所有工具与候选共享同一保存和翻转锁。
func _sync_input() -> void:
	var locked: bool = _moving or not _pending.is_empty() # 动画停稳才允许领取下一项。
	for tile: Reward in _tiles:
		tile.disabled=locked or _menu
		tile.focus_mode=Control.FOCUS_NONE if tile.disabled else Control.FOCUS_ALL
	_chrome.set_locked(locked)

## 统一按设计比例排版，字体、实体和点击区随窗口一起改变。
func _fit() -> void:
	if not is_instance_valid(_stage) or not _stage.is_inside_tree():
		return
	Phone.fit_photo(self, _stage, _table)

## 动画使用真实时间，暂停恢复与战斗倍速不改变落桌感。
func _tween() -> Tween:
	return create_tween().set_parallel(true).set_ignore_time_scale(true).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
