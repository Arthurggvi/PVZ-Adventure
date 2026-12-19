## HUD fault is a bounded visual copy; no original Control is reordered,
## moved, disabled or given an incorrect hitbox. Alerts stay above the copy.
extends CanvasLayer
const SHADER=preload("res://scripts/character/zombie_boss/joe/phase_two/hud_fault.gdshader")
var _game:MainGameManager
var _copy:BackBufferCopy
var _fault:ColorRect
var _material:ShaderMaterial
const Warning=preload("res://scripts/character/zombie_boss/joe/phase_two/warning_display.gd")
var _warning:Warning
var _old:Dictionary={}
var _huds:Array[CanvasLayer]=[]
var _slot:CardSlotBattle
var _released:bool=false
## 仅在故障画布可见的时段更新复制矩形；警报时钟始终完整采样。
var _fault_active:bool=false
func bind(game:MainGameManager)->void:
	_game=game;layer=55
	_slot=game.card_manager.card_slot_battle
	for n:String in ["CanvasLayerCardSlot","CanvasLayerCardSlotFront","CanvasLayerUI"]:
		var h:CanvasLayer=game.get_node_or_null(n) as CanvasLayer
		if h!=null:_old[h.get_instance_id()]=h.visible;_huds.append(h)
	_copy=BackBufferCopy.new();_copy.copy_mode=BackBufferCopy.COPY_MODE_DISABLED;add_child(_copy)
	_fault=ColorRect.new();_fault.mouse_filter=Control.MOUSE_FILTER_IGNORE
	_material=ShaderMaterial.new();_material.shader=SHADER;_fault.material=_material;add_child(_fault);_fault.hide()
	_warning=Warning.new();add_child(_warning);_warning.bind()
func sample(t:float,alarm:float,cycle:float)->void:
	var size:Vector2=get_viewport().get_visible_rect().size
	var restore:bool=t>=8.05
	if not _released:
		for h:CanvasLayer in _huds:
			if is_instance_valid(h):h.visible=restore and bool(_old.get(h.get_instance_id(),true))
		if restore:_released=true
	var disturbance:float=smoothstep(8.02,8.50,t)*(1.-smoothstep(12.9,14.15,t))
	disturbance*=.54+.46*pow(.5+.5*sin(t*8.7),3.)
	if disturbance<=.015:
		if _fault_active:
			_fault_active=false;_fault.hide();_copy.copy_mode=BackBufferCopy.COPY_MODE_DISABLED
		_warning.sample(t,cycle,size)
		return
	var rect:=Rect2(0.,0.,size.x*.42,size.y*.12)
	if is_instance_valid(_slot):
		var real:Rect2=_slot.get_global_transform_with_canvas()*Rect2(Vector2.ZERO,_slot.size)
		rect=real.intersection(Rect2(Vector2.ZERO,size))
	_fault_active=rect.has_area()
	_fault.visible=_fault_active
	_copy.copy_mode=BackBufferCopy.COPY_MODE_RECT if _fault_active else BackBufferCopy.COPY_MODE_DISABLED
	_copy.rect=rect.grow(2.).intersection(Rect2(Vector2.ZERO,size));_fault.position=rect.position;_fault.size=rect.size
	_material.set_shader_parameter("clock",t);_material.set_shader_parameter("amount",disturbance)
	_material.set_shader_parameter("hud_rect",Vector4(rect.position.x/size.x,rect.position.y/size.y,rect.size.x/size.x,rect.size.y/size.y))
	_warning.sample(t,cycle,size)
func restore()->void:
	if _released:return
	_released=true
	for h:CanvasLayer in _huds:
		if is_instance_valid(h):h.visible=bool(_old.get(h.get_instance_id(),true))

