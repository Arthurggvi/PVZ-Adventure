## 桌面方向光投影与原生渲染验收：横、纵、复合翻转、近退化及反面。
extends Node

const Quad=preload("res://scripts/rift/ui/production/rift_route_quad.gd")
var passed:int=0
var failed:int=0

func check(ok:bool,label:String)->void:
	if ok:
		passed+=1
	else:
		failed+=1
		printerr("ROUTE PROJECTION FAIL ",label)

func _ready()->void:
	_run.call_deferred()

func _run()->void:
	var samples:int=0
	var valid:int=0
	var affine:bool=true
	var unambiguous:bool=true
	for height:float in [0.0,12.0,35.0,50.0,120.0,400.0]:
		for pitch:float in [-PI,-PI/2.0,-.8,-.2,0.0,.2,.8,PI/2.0,PI]:
			for yaw:float in [-PI,-PI/2.0,-.9,-.3,0.0,.3,.9,PI/2.0,PI]:
				for padding:float in [12.0,40.0+height*.09]:
					var space:Transform3D=RiftRouteProjection.card_space(RiftRouteProjection.normalized({"x":1405.0,"y":570.0,"z":height,"rx":pitch,"ry":yaw,"rz":.052}))
					var points:PackedVector2Array=RiftRouteProjection.ground_corners(space,padding)
					samples+=1
					if points.size()!=4:
						affine=false
						continue
					affine=affine and (points[0]+points[2]).distance_to(points[1]+points[3])<.004
					var area:float=absf((points[1]-points[0]).cross(points[3]-points[0]))
					if area>.05:
						unambiguous=unambiguous and Quad.visible(points)
						valid+=1
	check(affine,"all %d ground projections retain affine four-corner topology"%samples)
	check(unambiguous and valid>0,"all %d nondegenerate quads retain consistent winding"%valid)
	check(not Quad.visible(PackedVector2Array([Vector2.ZERO,Vector2.RIGHT,Vector2(2.0,0.0),Vector2(3.0,0.0)])),"edge-on quad rejected")
	check(not Quad.visible(PackedVector2Array([Vector2.ZERO,Vector2.ONE,Vector2.RIGHT,Vector2.DOWN])),"crossed quad rejected")
	var card:=RiftRouteCard.new()
	add_child(card)
	card.back_texture=RiftRouteConfig.texture("back_shop")
	card.front_texture=card.back_texture
	card.shadow_texture=RiftRouteConfig.texture("shadow")
	check(card.back_texture!=null and card.shadow_texture!=null,"actual route textures")
	card.configure_finish("shop","商店",true)
	var draws:int=0
	for phase:int in [0,1]:
		if phase==1:
			card.shadow_texture=null
		for i:int in range(90):
			var t:float=float(i)/89.0
			card.pose={"x":960.0,"y":540.0,"z":12.0+48.0*sin(t*PI),"rx":.6*sin(t*TAU),"ry":lerpf(-PI,PI,t),"rz":.12*sin(t*PI)}
			await get_tree().process_frame
			draws+=1
	check(draws==180,"actual textured and fallback shadow draw frames")
	card.queue_free()
	await get_tree().process_frame
	print("ROUTE_PROJECTION_RESULT passed=",passed," failed=",failed)
	get_tree().quit(int(failed>0))
