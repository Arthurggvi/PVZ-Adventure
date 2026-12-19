## 使用正式事件纸页和实际 Run 行为生成实机预览。不接触玩家档案。
extends Node
const Fixture=preload("res://tests/rift/event_rework_fixture.gd")
const Chapter=preload("res://scripts/rift/ui/production/event/rift_event_chapter.gd")
var state: RiftRunState
var chapter: Control
var error: bool=false
var checked_frames: int=0
var violations: int=0
var closest_gap: float=INF
var max_pair_count: int=0

## Test-only projection of the actual mesh geometry; no collision scan in production.
func _process(_delta: float) -> void:
	if not is_instance_valid(chapter) or not is_instance_valid(chapter._props):
		return
	var props=chapter._props
	var stage=props._stage
	if not is_instance_valid(stage) or stage.objects.is_empty():
		return
	var projected: Array[Rect2]=[]
	var names: Array[String]=[]
	var crop: Rect2=Rect2(props.CROP.position*props.SCALE,props.CROP.size*props.SCALE)
	var photo: Rect2=Rect2()
	var points: PackedVector2Array=chapter._plate._near
	if not points.is_empty():
		photo=Rect2(points[0],Vector2.ZERO)
		for point: Vector2 in points:
			photo=photo.expand(point)
	var paper: Rect2=Rect2(chapter._folio.position,chapter._folio.size)
	for key: String in stage.objects:
		var object: RiftPhysicalObject=stage.objects[key]
		var bounds: Rect2=Rect2()
		var found: bool=false
		for mesh: MeshInstance3D in object.body.find_children("*","MeshInstance3D",true,false):
			if not mesh.is_visible_in_tree() or mesh.mesh==null:
				continue
			var aabb: AABB=mesh.get_aabb()
			for endpoint: int in 8:
				var pixel: Vector2=(stage.screen(mesh.to_global(aabb.get_endpoint(endpoint)))+props.CROP.position)*props.SCALE
				if not found:
					bounds=Rect2(pixel,Vector2.ZERO)
					found=true
				else:
					bounds=bounds.expand(pixel)
		if not found or bounds.position.y>=1080.0:
			continue
		projected.append(bounds)
		names.append(key)
		if bounds.position.x<crop.position.x or bounds.end.x>crop.end.x or bounds.position.y<crop.position.y or bounds.intersects(photo) or bounds.intersects(paper):
			_violation("edge/photo/paper "+key+" "+str(bounds)+" photo="+str(photo))
	checked_frames+=1
	max_pair_count=maxi(max_pair_count,projected.size())
	for i: int in projected.size():
		for j: int in range(i+1,projected.size()):
			var a: Rect2=projected[i]
			var b: Rect2=projected[j]
			var gap: float=maxf(b.position.x-a.end.x,a.position.x-b.end.x)
			closest_gap=minf(closest_gap,gap)
			if a.intersects(b):
				_violation("pair "+names[i]+" "+names[j]+" "+str(a)+" "+str(b))

func _violation(detail: String) -> void:
	violations+=1
	if violations<=12:
		push_warning("CLIP "+detail)


func _ready() -> void:
	call_deferred("_run")

func _wait_frames(count: int) -> void:
	for i: int in count:
		await get_tree().process_frame

func _settle() -> void:
	for i: int in 360:
		await get_tree().process_frame
		if not chapter._locked:
			await _wait_frames(15)
			return
	push_error("PREVIEW: paper did not unlock")
	error=true

func _request(command: String,id: String,args: Dictionary) -> void:
	if command!="action":
		return
	var next: RiftRunState=RiftRunState.decode(state.rules,JSON.parse_string(JSON.stringify(state.to_dict())))
	if next==null or not RiftRunFlow.room_action(next,id,args) or not Fixture.roundtrip(next):
		push_error("PREVIEW: rejected "+id+" "+str(args))
		error=true
		return
	state=next
	chapter.accept(state,func(): pass)

func _open(rules: RiftRunRules,id: String) -> bool:
	if is_instance_valid(chapter):
		chapter.queue_free()
		await _wait_frames(3)
	state=Fixture.create(rules)
	if not Fixture.enter(state,id):
		return false
	chapter=Chapter.new()
	add_child(chapter)
	chapter.setup(state,null,_request)
	await _settle()
	return not error

func _press(mode: String) -> bool:
	var btn: Button=null
	for item: Control in chapter._arrivals:
		if item is Button and not item.disabled:
			if mode=="target" and item.has_meta("target_value"):
				btn=item
				break
			elif mode=="confirm" and item.text.begins_with("确认"):
				btn=item
				break
			elif mode=="choice":
				btn=item
				break
	if btn==null:
		push_error("PREVIEW: no button "+mode)
		error=true
		return false
	btn.pressed.emit()
	await _settle()
	return not error

func _shot(name: String) -> void:
	await _wait_frames(12)
	await RenderingServer.frame_post_draw
	var path: String=ProjectSettings.globalize_path("res://.godot/event_preview_"+name+".png")
	get_viewport().get_texture().get_image().save_png(path)
	print("PREVIEW_PNG "+path)
	await _wait_frames(24)

func _run() -> void:
	var rules: RiftRunRules=load("res://resources/rift/run_event_rework_v2.tres")
	if not await _open(rules,"gear"):
		get_tree().quit(1)
		return
	await _shot("01_choice")
	if not await _press("choice"):
		get_tree().quit(1)
		return
	await _shot("02_target")
	if not await _press("target"):
		get_tree().quit(1)
		return
	await _shot("03_slot")
	if not await _press("target") or not await _press("confirm"):
		get_tree().quit(1)
		return
	await _shot("04_result")
	if not await _open(rules,"pages") or not await _press("choice"):
		get_tree().quit(1)
		return
	await _shot("05_compound")
	while state.data.event.stage=="followup" and not error:
		if not await _press("target"):
			break
	await _shot("06_compound_result")
	if not await _open(rules,"nail") or not await _press("choice") or not await _press("target") or not await _press("target") or not await _press("confirm"):
		get_tree().quit(1)
		return
	await _shot("07_socket")
	while state.data.event.stage=="followup" and not error:
		if not await _press("target"):
			break
	await _shot("08_socket_result")
	print("GEOMETRY_AUDIT frames=",checked_frames," max_objects=",max_pair_count," min_horizontal_gap=",closest_gap," intersections=",violations)
	error=error or violations>0 or max_pair_count<3
	print("PREVIEW_DONE ",not error)
	get_tree().quit(int(error))
