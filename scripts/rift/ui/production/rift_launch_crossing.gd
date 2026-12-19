## 将大厅抽出的纸卡交给桌面的实体投影。两个页面以同一个实际牌姿交接。
extends Node

## [param lobby] 已接受提交的大厅，[param gesture] 是否由撕封手势启动。
## [param ready] 焦点卡片的位置、尺寸和插画已可交给桌面时执行。
func play(lobby: RiftLobbyView, gesture: bool, ready: Callable) -> void:
	var packet := lobby._packet # 沿用已经完成拖拽、悬停及纸张挠动的实物。
	var profile := packet.config.duplicate() as RiftLaunchConfig # 只调整本次演出，不改共享预设。
	profile.click_enter_start = maxf(profile.click_enter_start, profile.click_extract_start + profile.click_extract_time)
	profile.gesture_enter_start = maxf(profile.gesture_enter_start, profile.gesture_extract_start + profile.gesture_extract_time)
	# 纸套整体滑出下沿。旧推进阶段交给桌面刚体动画，画卡保持抽出的位置。
	profile.sleeve_travel = maxf(profile.sleeve_travel,
		(RiftLaunchConfig.DESIGN.y - packet.origin().y + 100.0) / profile.packet_scale + 470.0)
	profile.final_zoom = profile.packet_scale
	profile.click_enter_time = 0.0
	profile.gesture_enter_time = 0.0
	profile.resume_enter_time = 0.0
	packet.config = profile
	lobby._motion.config = profile

	var extraction := profile.gesture_enter_start if gesture else profile.click_enter_start # 撕封时以实际抽出终点为准。
	var departure := extraction if packet.sealed else 0.10 # 续局保留短促的按钮回馈。
	lobby.play_committed(gesture, _hand_off.bind(packet, ready))
	var fade := create_tween().set_ignore_time_scale(true) # 操作字随纸套退场，交接时不会突兀消失。
	fade.tween_property(lobby._chrome, "modulate:a", 0.0, minf(0.30, departure)).set_delay(maxf(0.0, departure - 0.30))

## [param packet] 真实抽出的纸卡，[param ready] 消费其设计坐标和美术。
func _hand_off(packet: RiftLaunchPacket, ready: Callable) -> void:
	# 以原绘制中心和真实纹理尺寸接手，第一帧复现纸卡抽出的构图。
	var extracted := packet.config.card_travel * packet.extract if packet.sealed else 0.0 # 纸卡相对封套的上移量。
	var center := packet.pack_point(Vector2(0.0, 14.0 - extracted)) # 与原纸卡的桌面坐标相同。
	var artwork := packet._card # 共享已绘制的插画，直到第一次翻面结束。
	var extent := Vector2(572.0, 608.0) * packet.config.packet_scale # 与原绘制矩形一致，与纹理导入缩放无关。
	var pose := {"x": center.x, "y": center.y, "rz": packet.angle(),
		"w": extent.x, "h": extent.y, "alpha": packet.modulate.a} # 刚体节点的第一帧。
	ready.call(pose, artwork)
	queue_free()
