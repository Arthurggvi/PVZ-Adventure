## 手套可见状态。手机不用鼠标光标，选中原株和落点分别使用真实格轮廓。
extends RefCounted

const SOURCE_COLOR:=Color(.98,.77,.29,.23)
const VALID_COLOR:=Color(.53,.93,.38,.23)
const INVALID_COLOR:=Color(.96,.31,.24,.24)
const DESKTOP_VALID:=Color(.62,.89,.38,.34)
const DESKTOP_INVALID:=Color(.94,.36,.28,.34)
var _cursor: Sprite2D
var _layer: Node2D
var _button: Button
var _targets: Array[Polygon2D]=[]
var _sources: Array[Polygon2D]=[]
var _carry: Node2D
var _hint: Label
var _hint_labels: PackedStringArray=[]

func _init(cursor: Sprite2D,layer: Node2D,button: Button,target: Polygon2D) -> void:
	_cursor=cursor
	_layer=layer
	_button=button
	_targets.append(target)

func activate(touch: bool) -> void:
	_cursor.visible=not touch
	if touch: _ensure_hint()
	if not touch and is_instance_valid(_hint): _hint.hide()

## 选株后只创建一次静态卡面，保留转职和模仿外观。
func select(plant: Plant000Base) -> void:
	_clear_carry()
	_hide(_targets,0)
	_hide(_sources,0)
	if not is_instance_valid(plant): return
	var reference: ResourceCardReference=ResourceCardReference.create(ResourceCardReference.CardType.Plant,plant.spawn_species_id(),plant.is_imitater_material)
	if not AllCards.is_battle_card(reference): return
	var tier: int=plant.plant_spawn_profile.promotion_tier() if plant.plant_spawn_profile!=null else 0
	_carry=AllCards.create_static_preview(reference,tier)
	if _carry==null: return
	if _carry.get_child_count()>0:
		var art:=_carry.get_child(0) as Node2D
		if art!=null: art.scale=Vector2.ONE
	_carry.z_index=1
	_carry.hide()
	_layer.add_child(_carry)

## 目标图始终以实际落点为基准；移动甲板、屋顶和多格植株沿用原占格几何。
func update(plant: Plant000Base,target: PlantCell,touch: bool,aiming: bool,choices: int) -> void:
	if touch:
		_cursor.hide()
		_ensure_hint()
		var next_text: String=_hint_labels[0] if plant==null else (_hint_labels[2] if choices>1 else _hint_labels[1])
		if _hint.text!=next_text: _hint.text=next_text
		_hint.show()
	else:
		_cursor.show()
		_cursor.global_position=BattleEnvironmentLens.mouse_position(_cursor)
		if is_instance_valid(_hint): _hint.hide()
	if not is_instance_valid(plant):
		_hide(_targets,0)
		_hide(_sources,0)
		if is_instance_valid(_carry): _carry.hide()
		return
	var source: PlantCell=plant.plant_cell
	if touch:
		_draw_many(_sources,plant.battle_placement_cells,SOURCE_COLOR,true)
	else:
		_hide(_sources,0)
	if is_instance_valid(_carry):
		_carry.scale=Vector2.ONE*(1.0 if touch else .8)
		_carry.modulate.a=.58 if touch else .85
		_carry.visible=not touch
		if not touch: _carry.global_position=_cursor.global_position+Vector2(0,-10)
	if not is_instance_valid(target) or plant.battle_placement_cells.has(target):
		_hide(_targets,0)
		return
	var footprint: Array[PlantCell]=source.relocation_footprint(plant,target)
	if footprint.is_empty():
		_draw_many(_targets,[target],INVALID_COLOR if touch else DESKTOP_INVALID,touch)
		return
	_draw_many(_targets,footprint,VALID_COLOR if touch else DESKTOP_VALID,touch)
	if touch and aiming and is_instance_valid(_carry):
		var slot: CharacterRegistry.PlacePlantInCell=CharacterRegistry.PlacePlantInCell.Norm
		var owner_slot: Variant=source.plant_in_cell.find_key(plant)
		if owner_slot!=null: slot=owner_slot
		var anchor: Vector2=target.get_new_plant_static_shadow_global_position(slot)
		_carry.position=_layer.get_global_transform_with_canvas().affine_inverse()*(target.get_canvas_transform()*anchor)
		_carry.show()

## 一个反馈节点复用到同一格；边框使色弱玩家也可看清落点轮廓。
func _draw_many(nodes: Array[Polygon2D],cells: Array[PlantCell],color: Color,outline: bool) -> void:
	while nodes.size()<cells.size():
		var polygon:=Polygon2D.new()
		polygon.antialiased=true
		_cursor.get_parent().add_child(polygon)
		nodes.append(polygon)
	for index: int in cells.size():
		var cell: PlantCell=cells[index]
		if not is_instance_valid(cell):
			nodes[index].hide()
			continue
		_draw(nodes[index],cell,color,outline)
	_hide(nodes,cells.size())

func _draw(node: Polygon2D,cell: PlantCell,color: Color,outline: bool) -> void:
	var polygon: PackedVector2Array=cell.board_definition.hit_polygon if cell.board_definition!=null else PackedVector2Array()
	if polygon.is_empty():
		var size: Vector2=cell.size
		polygon=PackedVector2Array([Vector2(2,2),Vector2(size.x-2,2),size-Vector2(2,2),Vector2(2,size.y-2)])
	node.transform=node.get_canvas_transform().affine_inverse()*cell.get_global_transform_with_canvas()
	node.polygon=polygon
	node.color=color
	var line:=node.get_node_or_null("Outline") as Line2D
	if outline:
		if line==null:
			line=Line2D.new()
			line.name="Outline"
			line.width=3.2
			line.closed=true
			line.antialiased=true
			node.add_child(line)
		line.points=polygon
		line.default_color=Color(color,1)
		line.show()
	elif line!=null: line.hide()
	_status_mark(node,cell,polygon,color,outline and color!=SOURCE_COLOR)
	node.show()

## 对红绿不敏感的玩家也可通过勾叉识别落点；每个标记最多两个线段节点。
func _status_mark(node: Polygon2D,cell: PlantCell,polygon: PackedVector2Array,color: Color,visible_mark: bool) -> void:
	var at: Vector2=cell.size*Vector2(.20,.19)
	if visible_mark and not Geometry2D.is_point_in_polygon(at,polygon): at=cell.size*.5
	var edge: float=clampf(minf(cell.size.x,cell.size.y)*.12,6.0,12.0)
	for index: int in 2:
		var name: String="Mark%d"%index
		var stroke:=node.get_node_or_null(name) as Line2D
		if not visible_mark:
			if stroke!=null: stroke.hide()
			continue
		var valid: bool=color==VALID_COLOR
		if valid and index==1:
			if stroke!=null: stroke.hide()
			continue
		if stroke==null:
			stroke=Line2D.new()
			stroke.name=name
			stroke.width=3.5
			stroke.antialiased=true
			stroke.z_index=2
			node.add_child(stroke)
		stroke.default_color=Color(color,1)
		stroke.position=at
		if valid:
			stroke.points=PackedVector2Array([Vector2(-.8,0)*edge,Vector2(-.2,.62)*edge,Vector2(.95,-.75)*edge])
		else:
			var direction:=Vector2(1,1 if index==0 else -1)
			stroke.points=PackedVector2Array([-direction*edge*.67,direction*edge*.67])
		stroke.show()

func _hide(nodes: Array[Polygon2D],from: int) -> void:
	for i: int in range(from,nodes.size()):
		if is_instance_valid(nodes[i]): nodes[i].hide()

func _ensure_hint() -> void:
	if is_instance_valid(_hint): return
	_hint_labels=PackedStringArray([
		Global.localization.revision_text("ui.battle.glove.pick","点选植物"),
		Global.localization.revision_text("ui.battle.glove.drop","点目标格"),
		Global.localization.revision_text("ui.battle.glove.layer","点目标格 · 原格换层")])
	_hint=Label.new()
	_hint.name="GloveTouchHint"
	_hint.mouse_filter=Control.MOUSE_FILTER_IGNORE
	_hint.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	_hint.add_theme_font_size_override("font_size",19)
	_hint.add_theme_color_override("font_color",Color("fff2ca"))
	_hint.add_theme_color_override("font_outline_color",Color("241b13"))
	_hint.add_theme_constant_override("outline_size",5)
	_hint.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	_button.add_child(_hint)
	_hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_hint.offset_left=-57
	_hint.offset_right=57
	_hint.offset_top=2
	_hint.offset_bottom=30

func _clear_carry() -> void:
	if is_instance_valid(_carry):
		_carry.hide()
		_carry.queue_free()
	_carry=null

func clear() -> void:
	_clear_carry()
	_hide(_sources,0)
	_hide(_targets,0)
	_cursor.hide()
	if is_instance_valid(_hint): _hint.hide()
