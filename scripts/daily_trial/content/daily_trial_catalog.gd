## 试炼内容注册表。只登记已经完成独立强化的 Boss；空池是正常开发状态。
extends RefCounted
class_name DailyTrialCatalog

## 独立试炼资源路径，仅在打开大厅后加载。
const PATHS: Array[String] = [
	"res://resources/daily_trial/black_general.tres",
	"res://resources/daily_trial/white_duke.tres",
	"res://resources/daily_trial/ming_lantern.tres",
	"res://resources/daily_trial/cailleach.tres",
	"res://resources/daily_trial/savior.tres",
	"res://resources/daily_trial/sky_duke.tres",
	"res://resources/daily_trial/john.tres",
	"res://resources/daily_trial/joe.tres",
]

## 返回当前版本可选定义，按稳定 ID 排序；不扫描目录或持久缓存战斗资源。
static func entries() -> Dictionary:
	var result: Dictionary = {} # 稳定 ID 对应可用定义。
	for path: String in PATHS: # 明确注册的内容路径。
		var spec: DailyTrialBossDefinition = load(path) as DailyTrialBossDefinition # 独立试炼资源。
		if spec == null or not spec.is_available() or result.has(spec.trial_id):
			push_warning("每日试炼内容未通过注册校验：" + path)
			continue
		result[spec.trial_id] = spec
	return result
