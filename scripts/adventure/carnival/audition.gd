## 选卡册对面的演员排位。沿用原生分帧加载与隐藏规则，在冒险切场揭幕以前站到木台上。
extends ZombieShowInStart

## 每个公开工种一位代表。只变更展示实例的站位，战斗波次不读这份名单。
func create_prepare_show_zombies() -> void:
	await super()
	if not is_inside_tree() or is_queued_for_deletion():
		return
	var count := show_zombies_array.size() # 防止空名单除零。
	if count<=0:
		return
	var rows := clampi(ceili(count/6.0),1,4) # 充分利用下层全部纵深。
	var columns := ceili(count/float(rows)) # 每排演员的最大数量。
	for index: int in count: # 稍作错落，留出前后两排的脑袋。
		var guest: Zombie000Base = show_zombies_array[index] # 只移动展示物，不移动战斗实例。
		if not is_instance_valid(guest) or not guest.is_show:
			continue
		var row := floori(index/float(columns)) # 从后向前的行号。
		var length := mini(columns,count-row*columns) # 末排居中。
		var dx := minf(121,516.0/maxi(1,length-1)) # 两侧留帘和选角册边。
		guest.global_position = Vector2(1106+(index%columns-(length-1)*0.5)*dx+19*(1-2*(row%2)),
			628+(row-(rows-1)*0.5)*minf(105,246.0/maxi(1,rows-1))+6*sin(2.18*index))
