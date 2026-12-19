## 回执上的实物展台。前景只装当前页的真实牌、书和物品，背后的账本保持原样。
extends Control

## 与 HUD 共用原检视浮签。
signal inspected(data: Dictionary, rect: Rect2)
signal inspection_ended
## 展台当前页已经落稳。
signal settled

## 最多三件同时在前景，这也是单次装材质的上限。
const PAGE_SIZE := 3
## 固定展示尺寸，跟随战果的等比画布。
const EXTENT := Vector2(734,341)
## 原生卡面和书脊使用同一物理高度。
const HEIGHT := 280.0
## 同页物件仍保留能看见木纹的间隙。
const SPACING := 222.0
## 承接后台材质准备，没有新全局缓存。
const ResourceBatch := preload("res://scripts/ui/transitions/resource_load_batch.gd")

## 已存奖励按真实实例保留，页码不影响入账。
var _facts: Array[Dictionary] = []
## 延迟构造的裁剪相机。
var _studio: RiftPhysicalStage
## 物件和热区分离，重放动画无需改输入区域。
var _hits: Control
## 导航只在真实溢出时出现。
var _previous: Button
var _next: Button
## 以零为首的展陈页。
var _page: int = 0
## 换页后丢弃迟到的材质工作。
var _revision: int = 0
## 当前页是否还在装料或缓落。
var busy: bool = false
## 本页物件进场动效。
var _motion: Tween
## 同一展示页正在准备的实际纹理。
var _batch: ResourceBatch
## 从温室桌面取样的胡桃木纹，只在有奖品的回执加载。
var _wood: Texture2D
## 表现柔光和贴地阴影用的一份无色衰减图。
var _falloff: GradientTexture2D

## 结算大画布每个设计像素对应的输出像素数，尚未布局时保持原画幅。
var _render_scale:float=1.0

## [param factor] 结算画布的实际像素倍率。未创建展台时只记录尺寸。
func fit_render_scale(factor:float)->void:
	_render_scale=factor
	if is_instance_valid(_studio): _studio.fit_render_targets(factor)

## 初始化定长陈列面和两侧导航。
func _ready() -> void:
	size = EXTENT
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hits = Control.new()
	_hits.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_hits)
	_previous = _ear(-1,Vector2(0,130))
	_next = _ear(1,Vector2(EXTENT.x-30,130))
	hide()

## [param step] 翻页方向，[param at] 稳定触点。
func _ear(step: int, at: Vector2) -> Button:
	var button := Button.new() # 直接沿用本局短轨的耳扣。
	add_child(button)
	RiftBattleSkin.navigation_ear(button,step)
	button.position = at
	button.size = Vector2(30,64)
	button.add_theme_font_size_override("font_size",35)
	button.pressed.connect(_flip.bind(step))
	return button

## [param facts] 同一份落盘回执中的真实物件。空列表不建立 3D 相机。
func present(facts: Array[Dictionary]) -> void:
	_facts = facts
	_page = 0
	_load_page()

## [param step] 只改变陈列页，原事务及总额保持不变。
func _flip(step: int) -> void:
	if busy:
		return
	_page += step
	inspection_ended.emit()
	_load_page()

## 取消过期的加载与姿态，再逐件挂上当前页的模型。
func _load_page() -> void:
	_cancel()
	for node: Node in _hits.get_children(): # 命中区在页码改变时立即退出。
		_hits.remove_child(node)
		node.queue_free()
	if _studio != null:
		for key: String in _studio.objects.keys(): # 卸下旧页印面和原软影。
			_studio.remove_object(key)
	visible = not _facts.is_empty()
	if not visible:
		_release_studio()
		_wood = null
		_falloff = null
		busy = false
		queue_redraw()
		return
	busy = true
	if _wood==null:
		_wood = RiftRouteConfig.texture("table")
		_falloff = GradientTexture2D.new()
		_falloff.width = 96
		_falloff.height = 96
		_falloff.fill = GradientTexture2D.FILL_RADIAL
		_falloff.fill_from = Vector2(0.5,0.5)
		_falloff.fill_to = Vector2(1.0,0.5)
		_falloff.gradient = Gradient.new()
		_falloff.gradient.offsets = PackedFloat32Array([0.0,0.38,0.75,1.0])
		_falloff.gradient.colors = PackedColorArray([Color.WHITE,Color(1,1,1,0.59),Color(1,1,1,0.10),Color(1,1,1,0)])
	queue_redraw()
	var start: int = _page * PAGE_SIZE # 当前实际物件起点。
	var visible_items: Array[Dictionary] = _facts.slice(start,start+PAGE_SIZE) # 一次最多展开三件。
	_previous.visible = _facts.size()>PAGE_SIZE
	_next.visible = _previous.visible
	_previous.disabled = true
	_next.disabled = true
	var revision: int = _revision # 只允许当前页交付后台资源。
	# 旧页的模型和热区已经排队释放，先跨一帧再上传新页，避免两页印版同时达到峰值。
	await get_tree().process_frame
	if revision != _revision or not is_inside_tree(): return
	for index: int in visible_items.size(): # 只把当前可见的三件物品解析为 GPU 纹理。
		visible_items[index] = RiftBattleRewardSheet.materialize(visible_items[index])
	var paths := PackedStringArray() # 同一工艺贴图由原加载门面去重。
	for item: Dictionary in visible_items:
		if item.has("physical"):
			paths.append_array(RiftPhysicalInk.display_resources(item.physical))
	if not paths.is_empty():
		if _studio == null:
			_studio = RiftPhysicalStage.new()
			_studio.set_room_kind("starter")
			add_child(_studio)
			move_child(_studio,0)
			_studio.setup(EXTENT,_render_scale)
		var batch := ResourceBatch.new() # 当前页独占，不在回执之间常驻。
		_batch = batch
		if batch.start(paths,1700)==OK:
			while batch.poll()==ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				await get_tree().process_frame
				if revision!=_revision:
					return
	else:
		_release_studio() # 仅普通物品的页面不需要保留 3D 视口。
	_motion = create_tween().set_parallel().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_ignore_time_scale(true)
	for index: int in visible_items.size(): # 先交付前张，再落下相邻的实物。
		_arrange(visible_items[index], index, visible_items.size())
	if _studio != null:
		_studio.wake(0.76)
		_motion.tween_method(_refresh_shadow,0.0,1.0,0.69)
	_motion.chain().tween_callback(_landed)

## [param item] 本次已保存的物件，[param index] 页内次序，[param count] 可见实物数。
func _arrange(item: Dictionary, index: int, count: int) -> void:
	var center := Vector2(_item_center(index,count),160.0) # 物件少时聚在实际托座中央。
	var delay: float = index*0.065 # 纸芯和硬封错开入场。
	var real: bool = item.has("physical") and _studio!=null # 可用真实印版的物件交给已有 3D 模型。
	if real:
		var object: RiftPhysicalObject = _studio.set_object(str(item.uid),item.physical,center,HEIGHT) # 卡角和书脊都有实际厚度。
		var rest := Vector3(-0.08,(-0.31 if object.is_book else -0.18)+index*0.08,0.075-index*0.07) # 书封稍偏，让光掠过厚书脊。
		var crest: Vector3 = _studio.point(center-Vector2(0,9),0.14) # 第一段略过落点，再让下缘贴合托面。
		object.position = _studio.point(Vector2(center.x-126,EXTENT.y+164.0),0.22)
		object.rotation = rest+Vector3(-0.16,0.40,-0.18)
		_motion.tween_property(object,"position",crest,0.39).set_delay(delay).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_motion.tween_property(object,"position",_studio.point(center),0.14).from(crest).set_delay(delay+0.39).set_trans(Tween.TRANS_SINE)
		_motion.tween_property(object,"rotation",rest,0.53).set_delay(delay).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_motion.tween_callback(RiftUiFeedback.cue.bind(self,"book" if object.is_book else "card")).set_delay(delay+0.49)
	var hit := RiftBattleRewardItem.new() # 背后的 3D 与实际可查看区域保持一致。
	_hits.add_child(hit)
	hit.position = center - Vector2(96,132)
	hit.size = Vector2(192,281)
	hit.setup(item,false,real)
	hit.disabled = true
	hit.focus_mode = Control.FOCUS_NONE
	hit.modulate.a = 0.0
	hit.inspected.connect(inspected.emit)
	hit.inspection_ended.connect(inspection_ended.emit)
	_motion.tween_property(hit,"modulate:a",1.0,0.30).set_delay(delay+0.20)

## [param _amount] 当前落座时刻；阴影以原 3D 光照实时跟随。
func _refresh_shadow(_amount: float) -> void:
	_studio.sync_shadows()

## 唤回这一页的按钮与导航，数据已经在真实结算确认。
func _landed() -> void:
	_batch = null
	busy = false
	_previous.disabled = _page<=0
	_next.disabled = (_page+1)*PAGE_SIZE>=_facts.size()
	for hit: Button in _hits.get_children(): # 待物件真正可见才接受焦点。
		hit.disabled = false
		hit.focus_mode = Control.FOCUS_ALL
	settled.emit()

## 清除过期任务和印面批次，错误重试视图可以立刻接手。
func _cancel() -> void:
	_revision += 1
	if _motion!=null and _motion.is_valid():
		_motion.kill()
	if _batch!=null:
		_batch.abandon()
		_batch=null

## 无实体奖品时归还独立 3D 颜色、深度及 MSAA 渲染目标。
func _release_studio() -> void:
	if not is_instance_valid(_studio): return
	var previous: RiftPhysicalStage = _studio # 先撤销本页对旧舞台的引用。
	_studio = null
	remove_child(previous)
	previous.queue_free()

## 原场景离树时解除后台结果的接收权。
func _exit_tree() -> void:
	_cancel()

## 只在物件周围绘制透视木座、接触阴影及由实际品质决定的散射光。
func _draw() -> void:
	var items: Array[Dictionary] = _facts.slice(_page*PAGE_SIZE,(_page+1)*PAGE_SIZE) # 托座宽度由当前实物决定。
	if items.is_empty() or _falloff==null:
		return
	var width: float = 256.0+(items.size()-1)*SPACING # 每增加一件就增加一段承托木板。
	var left: float = (EXTENT.x-width)*0.5 # 沿实物重心对称。
	var right: float = left+width # 台前沿的另一端。
	draw_texture_rect(_falloff,Rect2(left-54,278,width+108,84),false,Color(0.055,0.037,0.022,0.87))
	for index: int in items.size(): # 同牌和书脊的稀有度一致，光不盖住印面。
		var fact: Dictionary = items[index].get("physical",{}) # 品质只读自已保存的卡或书。
		var tint: Color = fact.get("tint",Color("cdb385")) # 普通物品也有室内暖光。
		tint = tint.lerp(Color("dcc99f"),0.28)
		var x: float = _item_center(index,items.size()) # 光斑投在当前奖品后侧。
		draw_texture_rect(_falloff,Rect2(x-193,11,386,310),false,Color(tint,0.15 if int(fact.get("rarity",0))==0 else 0.27))
	var face := PackedVector2Array([Vector2(left,306),Vector2(right,306),Vector2(right-4,319),Vector2(left+4,319)]) # 实木前沿向下收起。
	draw_polygon(face,PackedColorArray([Color("604d37"),Color("443522"),Color("231e16"),Color("32271e")]))
	var top := PackedVector2Array([Vector2(left+32,261),Vector2(right-32,261),Vector2(right,306),Vector2(left,306)]) # 桌面进深和光线来自同一个方向。
	var uv := PackedVector2Array([Vector2(0.21,0.55),Vector2(0.77,0.55),Vector2(0.77,0.66),Vector2(0.21,0.66)]) # 仅取桌心的木纹。
	draw_polygon(top,PackedColorArray([Color("a08f75"),Color("827259"),Color("b6a085"),Color("c3ad93")]),uv,_wood)
	draw_line(top[3],top[2],Color("d1b384ba"),1.5,true)
	draw_line(face[3],face[2],Color("7f664fa0"),1.3,true)

## [param index] 页内次序，[param count] 本页数量。实物、阴影与色光共享中心。
func _item_center(index: int,count: int) -> float:
	return EXTENT.x*0.5+(index-(count-1)*0.5)*SPACING
	draw_line(Vector2(43,308),Vector2(690,308),Color("131a12cf"),7.0,true)
