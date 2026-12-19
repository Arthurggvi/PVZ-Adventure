## 在 Compatibility 的真实离屏渲染中检查每颗动能弹的冷暖弹头及重复释放。
extends Node

## 正式动能弹，保持其网格、材质构造和原生初始化入口。
const SHOT := preload("res://scenes/bullet/bullet_three_pea_kinetic.tscn")
## 棋盘的列、行和单格像素；每枚完整弹头与相邻格互不重叠。
const GRID := Vector2i(32, 24)
const CELL := Vector2i(36, 28)
## 每轮交换奇偶格的冷暖身份，复用同一张渲染目标。
const CYCLES := 3
## 低密度与高密度采样最多允许两档 8 位通道舍入差。
const TOLERANCE := 2.0 / 255.0

## 图像读回对象随用例退出释放。
var _view: SubViewport

## 仅隔离存档的真实 Compatibility 渲染可为本项判定结果。
func _ready() -> void:
	if not OS.get_user_data_dir().contains("kinetic-render-capacity") or DisplayServer.get_name() == "headless" \
			or RenderingServer.get_current_rendering_method() != "gl_compatibility":
		printerr("KINETIC_CAPACITY_FAIL requires isolated kinetic-render-capacity and graphical Compatibility")
		get_tree().quit(1)
		return
	get_tree().create_timer(50.0, true, false, true).timeout.connect(func():
		printerr("KINETIC_CAPACITY_FAIL render timeout")
		get_tree().quit(1))
	_run.call_deferred()

## 两发稀疏样本先验证颜色方向，再按格比对密集画面；清理后所有弹头中心应回到透明。
func _run() -> void:
	_view = SubViewport.new()
	_view.size = GRID * CELL
	_view.transparent_bg = true
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_view)
	var count := GRID.x * GRID.y # 同帧真实在场数。
	var missed := 0 # 累计所有未正确绘制的弹头，任意一个即判失败。
	var stale := 0 # 累计弹体退役后留下的格点。
	var references: Array[Color] = [] # 顺序固定为普通冷色、终结暖色。
	for index: int in 2: # 与密集场景共用原生弹体和采样坐标。
		_spawn(index, index == 1)
	var sparse := await _capture() # 同一渲染后端的实际参照。
	for index: int in 2: # 比较弹头实色处，避开中央高光。
		references.append(sparse.get_pixelv(_probe(index)))
	if references[0].a < 0.9 or references[1].a < 0.9 or references[0].b - references[0].r < 0.25 or references[1].r - references[1].b < 0.25:
		printerr("KINETIC_CAPACITY_FAIL invalid reference ", references)
		get_tree().quit(1)
		return
	_clear()
	await _capture()
	for cycle: int in CYCLES: # 释放并重建全部弹体，交错检查上一轮颜色残留。
		for index: int in count: # 每格放置一颗原生动能弹。
			_spawn(index, ((index + cycle) % 2) == 1)
		var dense := await _capture() # 一次读回后检验本轮所有弹头。
		for index: int in count: # 图像结果独立于渲染器是否记录了内部错误。
			var actual := dense.get_pixelv(_probe(index)) # 当前弹头实色像素。
			var expected := references[(index + cycle) % 2] # 由原始两发实测决定。
			var diff := Vector4(actual.r - expected.r, actual.g - expected.g, actual.b - expected.b, actual.a - expected.a).abs() # 检查全部 RGBA 通道。
			if diff[diff.max_axis_index()] > TOLERANCE:
				missed += 1
		_clear()
		var empty := await _capture() # 检查画布资源退役后视口真的清空。
		for index: int in count: # 每个曾显示弹头的位置都应为空。
			if empty.get_pixelv(_probe(index)).a > TOLERANCE:
				stale += 1
	var result := "PASS" if missed == 0 and stale == 0 else "FAIL" # 标记供回归工具同时核对退出码。
	print("KINETIC_CAPACITY_", result, " concurrent=", count, " cycles=", CYCLES, " heads=", count * CYCLES, " mismatch=", missed, " stale=", stale, " references=", references)
	get_tree().quit(0 if result == "PASS" else 1)

## 在 [param index] 对应格中心创建正式子弹，由 [param warm] 选择终结发。
func _spawn(index: int, warm: bool) -> void:
	var shot := SHOT.instantiate() as BulletLinear000Base # 正式子弹，测量时冻结在出生位置。
	shot.init_bullet({Bullet000NormBase.E_InitParasAttr.Position: Vector2(_center(index)), Bullet000NormBase.E_InitParasAttr.FinisherHighlight: warm})
	_view.add_child(shot)
	shot.set_physics_process(false)

## 返回 [param index] 的整数像素中心。
func _center(index: int) -> Vector2i:
	return Vector2i(index % GRID.x, floori(float(index) / GRID.x)) * CELL + Vector2i(18, 14)

## 返回 [param index] 的弹头内部无高光像素。
func _probe(index: int) -> Vector2i:
	return _center(index) + Vector2i(-4, 0)

## 走正式延迟释放边界，下一次读回覆盖退役后的帧。
func _clear() -> void:
	for shot in _view.get_children(): # 视口只持有本轮真实弹体。
		shot.queue_free()

## 仅在更新与实际绘制完成后读取渲染结果。
func _capture() -> Image:
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	return _view.get_texture().get_image()
