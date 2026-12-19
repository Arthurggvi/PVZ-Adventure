## 家园家具藏品。由 tools/home/export_collection.py 从模型和配置生成。
extends RefCounted

## 按陈列序列保存稳定物品身份与真实米制尺寸。
const ASSETS := {
	&"fertilizer_mixer": {"name": "化肥合成机", "category": &"furniture", "size": Vector2(0.857, 0.776), "height": 1.4, "group": "特殊家具", "motion": [
		["MotionCrank", "rx", 360.0, 1.13, "spin"],
		["MotionNeedle", "rz", 64.0, 0.82, "swing"]
	]},
	&"growth_catalyst": {"name": "生长剂催化机", "category": &"furniture", "size": Vector2(0.764, 0.771), "height": 1.321, "group": "特殊家具", "motion": [
		["MotionBubbles", "y", 0.044, 1.75, "idle"],
		["MotionNeedle", "rz", 52.0, 0.92, "swing"]
	]},
	&"lab_bench": {"name": "实验台", "category": &"furniture", "size": Vector2(1.264, 0.72), "height": 1.483, "group": "特殊家具", "motion": [
		["MotionTray", "ry", 360.0, 1.82, "spin"]
	]},
}
