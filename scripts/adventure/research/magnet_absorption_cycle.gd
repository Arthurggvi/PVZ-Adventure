## 吸附批次：领取铁器、保存真实耐久、共用消化时钟。
extends RefCounted
const Selection=preload("res://scripts/adventure/research/magnet_target_selection.gd")
const Effects=preload("res://scripts/adventure/research/magnet_combat_effects.gd")
const Throw=preload("res://scripts/adventure/research/magnet_iron_throw.gd")
const BaseVisual=preload("res://scripts/adventure/research/magnet_base_visual.gd")
const FieldVisual=preload("res://scripts/adventure/research/magnet_field_visual.gd") # 有界批次视效。
var rules:Dictionary={}
var items:Array[Dictionary]=[]
var _claiming: bool = false

func configure(event:Dictionary)->void:
	rules[str(event.kind)]=event.duplicate(true)

func capacity()->int:
	return 1+int(rules.get("magnet_field",{}).get("extra",0))+int(rules.get("magnet_phobia",{}).get("extra",0))

func duration(base:float,count:int)->float:
	return base*float(rules.get("magnet_flux",{}).get("multiplier",1.0))+maxi(0,count-1)*float(rules.get("magnet_phobia",{}).get("seconds",0.0))

## 同步领取装备后再处理引力，防止重入造成重复吸取。
func absorb(component:Node,plant:Plant000Base,game:MainGameManager)->bool:
	if _claiming or not is_instance_valid(component) or not component.can_claim_equipment() or not items.is_empty():
		return false # 防止同步卸甲信号再次进入同一领取批次。
	_claiming = true
	var accepted: bool = _claim_batch(component, plant, game)
	_claiming = false
	return accepted

func _claim_batch(component: Node, plant: Plant000Base, game: MainGameManager) -> bool:
	var candidates:Array=Selection.collect(game,plant.plant_cell,rules.has("magnet_eternity"),capacity())
	if candidates.is_empty():
		return false
	var shot:=RepeaterShotContext.from_plant(plant)
	if shot==null:
		return false
	var affected:Array[PlantCell]=[]
	for candidate:Variant in candidates:
		if items.size()>=capacity() or not shot.is_active() or plant.is_death:
			break
		if not is_instance_valid(candidate):
			continue
		var iron:IronNode
		var durability:int=0
		var cell:PlantCell
		if candidate is Zombie000Base and Selection.can_take_from(candidate):
			iron=candidate.iron_node
			durability=Selection.remaining_iron(candidate)
			cell=CharacterSkillTargetQuery.grid_target_cell(shot.board,candidate)
		elif candidate is Ladder and Selection.valid_ladder(candidate):
			iron=candidate.iron_node
			durability=maxi(0,candidate.current_hp)
		else:
			continue
		var origin:Vector2=iron.global_position
		if not iron.try_claim():
			continue
		var visual:=iron.duplicate(0) as Node2D
		component.curr_iron_container.add_child(visual)
		if is_instance_valid(plant.battle_phase_policy):
			plant.battle_phase_policy.register_execution_participant(visual)
		visual.global_position=origin
		visual.show()
		if candidate is Zombie000Base:
			candidate.be_magnet_iron()
			if is_instance_valid(cell):
				affected.append(cell)
		else:
			candidate.ladder_death()
		items.append({"visual":visual,"hp":durability,"tween":null})
	if items.is_empty():
		return false
	if not shot.is_active() or not is_instance_valid(plant) or plant.is_death or plant.is_queued_for_deletion():
		if is_instance_valid(component):
			cancel(component)
		return true # 已领取的铁器不可逆，不跨战局发放新效果。
	component.is_attack_cd=true
	component.curr_iron=items[0].visual
	component.signal_attack_start.emit()
	SoundManager.play_character_SFX("magnetshroom")
	_arrange(plant.is_floor_companion())
	if not rules.is_empty():
		FieldVisual.absorb(shot,component.curr_iron_container,items)
	component.attack_cd_timer.start_scaled(duration(component.attack_cd,items.size()))
	if rules.has("magnet_gravity"):
		Effects.gravity(shot,affected,rules["magnet_gravity"])
	return true

## 多件铁器以压缩扇形吸入；复用各自真实防具贴图。
func _arrange(attached:bool)->void:
	var count:int=items.size()
	for i:int in range(count):
		var item:Dictionary=items[i]
		var visual:Node2D=item.visual
		if not is_instance_valid(visual):
			continue
		var offset:=Vector2.ZERO
		var factor:float=1.0
		if count>1 or attached:
			var angle:float=(float(i)-float(count-1)*0.5)*0.26
			offset=Vector2(sin(angle)*24.0,-absf(cos(angle))*10.0)
			factor=0.52 if count>1 else 0.60
			if attached:
				offset=Vector2(-25.0 if i%2==0 else 25.0,3.0) # 收进左右磁极，不遮住宿主或南瓜。
		var tween:Tween=visual.create_tween().set_parallel()
		if count>1 or attached:
			tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tween.tween_property(visual,"position",offset,0.5)
		if factor!=1.0:
			tween.tween_property(visual,"scale",visual.scale*factor,0.5)
		# 多件铁器完整飞入，但静态消化只保留至多三件代表，真实耐久及投射仍逐件保存。
		if attached or (count>3 and i not in [0,floori(count*0.5),count-1]):
			tween.chain().tween_callback(visual.hide)
		item.tween=tween

## 抛射和护甲共享同一份只读耐久，各自结算，不提前发放。
func finish(component:Node,plant:Plant000Base)->void:
	var batch:Array[Dictionary]=items
	items=[]
	var shot:=RepeaterShotContext.from_plant(plant) if not rules.is_empty() else null
	var total:int=0
	for item:Dictionary in batch:
		total+=int(item.hp)
	if shot!=null and rules.has("magnet_conversion") and total>0:
		Effects.grant_front(shot,plant,total)
	for item:Dictionary in batch:
		var tween:Tween=item.tween
		if tween!=null and tween.is_valid():
			tween.kill()
		var visual:Node2D=item.visual
		if not is_instance_valid(visual):
			continue
		if shot!=null and rules.has("magnet_slingshot"):
			Throw.launch(shot,plant,visual,int(item.hp))
		else:
			visual.queue_free()
	component.curr_iron=null

## 战局结束只清理本批已领取视觉，不重发转职效果。
func cancel(component: Node) -> void:
	for item: Dictionary in items:
		var tween: Tween = item.tween
		if tween != null and tween.is_valid():
			tween.kill()
		var visual: Node2D = item.visual
		if is_instance_valid(visual):
			visual.queue_free()
	items.clear()
	component.curr_iron = null

## 低矮基座只改变本株身体及磁铁挂点，不改变其他植物。
func install_base(plant:Plant000Base,component:Node)->void:
	if not plant.is_floor_companion():
		return
	plant.body.get_node("BodyCorrect").hide()
	plant.shadow.hide()
	plant.z_index-=1
	component.curr_iron_container.position=Vector2(0,1)
	component.curr_iron_container.z_index=0
	var visual:=BaseVisual.new()
	visual.name=&"MagnetAttachmentBase"
	visual.position=Vector2(0,6)
	visual.configure(plant,component)
	plant.body.add_child(visual)
	for child:Node in plant.get_children(): # 基座角标避让宿主的中心角标。
		if child is Control and child.has_meta(&"plant_growth_badge"):
			child.position+=Vector2(-25,13)
