## 串台彩蛋的一次性准备，不参与每帧更新。
extends RefCounted

static func prepare(event: Node, cells: Array[PlantCell]) -> bool:
	match event.kind:
		&"tower":
			for i: int in range(8):
				var cell: PlantCell=cells[event.rng.randi_range(0,cells.size()-1)]
				var at: Vector2=event._action.point(cell)
				var born: float=0.65+0.105*i
				event.objects.append({"p":at,"v":Vector2(event.rng.randf_range(-25,25),event.rng.randf_range(-12,12)),
					"born":born,"due":born+event.rng.randf_range(1.48,1.92),"done":false,"spin":event.rng.randf_range(-2,2)})
		&"harming":
			var plants: Array[Plant000Base]=CharacterSkillTargetQuery.friendly_plants(event.context)
			for i: int in range(3):
				var at: Vector2=event._action.point(cells[event.rng.randi_range(0,cells.size()-1)])
				if not plants.is_empty():
					var plant: Plant000Base=plants.pop_at(event.rng.randi_range(0,plants.size()-1))
					at=event._action.actor_point(plant)
				event._add_throw(at,0.30+0.42*i,0.72)
		&"blaster":
			var l: float=event.area.position.x
			var r: float=event.area.end.x
			var t: float=event.area.position.y
			var b: float=event.area.end.y
			var mid: Vector2=event.area.get_center()
			event.beams.append_array([{"a":Vector2(l-8,t+12),"b":Vector2(r+30,b-24)},
				{"a":Vector2(r+12,t+12),"b":Vector2(l-30,b-24)},
				{"a":Vector2(r+16,mid.y),"b":Vector2(l-24,mid.y)}])
		&"tnt":
			# 优先落在战场内部而非地图边缘；仍从当前合法棋盘选点。
			var middle: Array[PlantCell] = []
			for cell: PlantCell in cells:
				var foot: Vector2 = event._action.point(cell)
				if absf(foot.x-event.area.get_center().x)<event.area.size.x*0.22:
					middle.append(cell)
			var choices: Array[PlantCell] = middle if not middle.is_empty() else cells
			var cell: PlantCell = choices[event.rng.randi_range(0,choices.size()-1)]
			var at: Vector2 = event._action.point(cell)+Vector2(0,18)
			event.objects.append({"p":at,"born":0.1,"due":4.1,"done":false,"height":0.0,
				"vy":0.2,"vx":event.rng.randf_range(-0.02,0.02),"tick":0})
		&"ejected":
			event._next=0.22
		&"pow":
			event.state.at=event.area.get_center()+Vector2(0,42)
		&"pokeball":
			var zombie: Zombie000Base=event._action.choose_capture()
			if zombie==null: return false
			event.state.target=weakref(zombie)
			event.state.at=event._action.actor_point(zombie)
			event.state.success=event.rng.randf()<lerpf(0.82,0.42,zombie.hp_component.living_health_fraction())
			event._add_throw(event.state.at,0.18,0.58)
		&"pentagram": event.state.at=event.area.get_center()
	return true
