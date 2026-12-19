## 发射策略属于独立基座实例，不是物种、弹药或攻击时钟的属性。
extends RefCounted
class_name RiftFireStrategy

## 稳定存档身份，不受枚举重新排序影响。
const SERIAL: String = "serial"
const RANDOM: String = "random"
const CONCURRENT: String = "concurrent"
## 三种策略稳定顺序；具体权重由获取配置决定，与评分独立。
const IDS: Array[String] = [SERIAL, RANDOM, CONCURRENT]

## [param value] 是否为有效的实例策略。
static func is_valid(value: Variant) -> bool:
	return value is String and value in IDS

## [param id] 卡面、手册与检视共用的策略名称。
static func label(id: String) -> String:
	match id:
		SERIAL: return "串行"
		RANDOM: return "随机"
		CONCURRENT: return "并发"
	return "未配置"

## 取弹策略仅决定槽位选择，不改变原生离手时刻。
static func description(id: String) -> String:
	match id:
		SERIAL: return "每发按槽位顺序取弹"
		RANDOM: return "每发独立随机取槽，可重复"
		CONCURRENT: return "每轮按序取一槽，全轮共用"
	return ""
