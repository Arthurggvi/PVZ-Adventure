## 原生手套附加输入回归，不创建第二份战场或替代移动实现。
extends RefCounted

## 原生触点、鼠标与移动地块输入共用同一事务。
static func run(test,a: PlantCell,d: PlantCell,plant: Plant000Base) -> void:
	test._arm()
	test._tap(a)
	test._mouse(test._point(d),true)
	var hud: Vector2=test._game.battle_glove_button.get_global_transform_with_canvas()*(test._game.battle_glove_button.size*.5)
	test._motion(hud)
	test._mouse(hud,false)
	test._check(test._glove.selected==plant and plant.plant_cell==a and test._moves==4,"release on HUD cannot commit or toggle tool")
	test._mouse(test._point(a),true)
	var physical: Vector2=test._point(d)
	test._motion(physical)
	test._check(test._glove._target==d,"drag initial target")
	var prior: Vector2=d.position
	d.position+=Vector2(0,200)
	test._hand._glove_pointer.refresh_aim()
	test._check(test._glove._target!=d,"stationary finger re-hits moved tile")
	d.position=prior
	test._mouse(physical,false,true)
	test._hand.cancel_glove()
	test._arm()
	var emulated: bool=Input.emulate_mouse_from_touch
	Input.emulate_mouse_from_touch=false
	_raw(test,test._point(a),true,7)
	_raw(test,test._point(a),false,7)
	test._check(test._glove.selected==plant,"raw touch nonzero index selects")
	_raw(test,test._point(d),true,9)
	_raw(test,test._point(d),false,9)
	test._check(plant.plant_cell==d and test._moves==5,"raw touch pair submits exactly once")
	Input.emulate_mouse_from_touch=emulated
	await test._cooldown()
	test._arm()
	test._mouse(test._point(d),true,false,0)
	test._mouse(test._point(d),false,false,0)
	test._check(test._glove.selected==plant and test._hand.hm_item._real_glove.visible,"desktop keeps cursor and selects normal layer")
	test._mouse(test._point(a),true,false,0)
	test._mouse(test._point(a),false,false,0)
	test._check(plant.plant_cell==a and test._moves==6,"desktop two-click still moves")

static func _raw(test,point: Vector2,pressed: bool,index: int) -> void:
	var event:=InputEventScreenTouch.new()
	event.index=index
	event.position=point
	event.pressed=pressed
	test.get_viewport().push_input(event,true)
