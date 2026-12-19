## 抽屉焦点只在可见按钮间循环。分别覆盖 Tab 次序和方向键的上下左右邻居。
extends RefCounted

## [param page] 当前独占柜台的工作面；库存翻页、品种切换、报价更新后重算。
static func wrap(page: Control) -> void:
	if not page.is_visible_in_tree(): return
	var items: Array[Button]=[] # 仅纳入可直接操作的入口。
	for child: Node in page.find_children("*","Button",true,false): # 不把隐藏页的货签留在焦点环里。
		var button:=child as Button # 来自当前抽屉或确认区。
		if button.is_visible_in_tree() and not button.disabled: items.append(button)
	for i: int in items.size(): # Tab/Shift+Tab 首尾相接。
		var button: Button=items[i] # 方向键优先走向画面对应方向。
		button.focus_next=button.get_path_to(items[(i+1)%items.size()])
		button.focus_previous=button.get_path_to(items[posmod(i-1,items.size())])
		for edge: Side in [SIDE_LEFT,SIDE_RIGHT,SIDE_TOP,SIDE_BOTTOM]: # 每个方向只选择当前抽屉内的按钮。
			var normal: Vector2=[Vector2.LEFT,Vector2.UP,Vector2.RIGHT,Vector2.DOWN][edge] # 与 Godot 的 Side 枚举顺序一致。
			var cost:=INF # 最近且同排或同列优先。
			var best: Button=button # 到边界时保留当前位置。
			for other: Button in items: # 包含库存与固定报价两区。
				var d: Vector2=other.get_global_rect().get_center()-button.get_global_rect().get_center() # 屏幕坐标差。
				var advance: float=d.dot(normal) # 正向才是方向键可达候选。
				if advance<=1: continue
				var score: float=absf(d.cross(normal))*2.8+advance # 排列错位可回退到最近有效入口。
				if score<cost:
					cost=score
					best=other
			button.set_focus_neighbor(edge,button.get_path_to(best))
