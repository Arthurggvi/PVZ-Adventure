## 在普通池和定位池分流前，按真实时间合并爆点。只记录触发历史，不持有声源和战局。
extends RefCounted

## 统一压缩和限峰的基础总线。
const BUS := &"SFX Explosion"
## 被动爆破共享一个窗口，各种重型爆炸独立保留第一次冲击。
const GROUPS := {
	&"Detonation": &"Detonation", &"ChainCherry": &"Detonation", &"ChainPotato": &"Detonation",
	&"explosion": &"explosion", &"cannon_burst": &"explosion",
	&"PotatoMine": &"PotatoMine", &"CherryBomb": &"CherryBomb",
	&"CornCobImpact": &"CornCobImpact", &"DoomShroom": &"DoomShroom",
}
## 各组在每个播放池中的声部上限，包含尚未播完的长尾。
const LIMITS := {
	&"Detonation": 4, &"explosion": 3, &"PotatoMine": 2,
	&"CherryBomb": 2, &"CornCobImpact": 3, &"DoomShroom": 2,
}
## 两次实际起音的最小间隔，单位毫秒。合并事件不会把下次起音继续往后推。
const MERGE_MS := 120
## 经过该时长的安静期后恢复首响，单位毫秒。
const RECOVERY_MS := 800

## 同组复用的混音结果及最近五个请求，合并掉的请求也计入密度。
class Burst:
	## 最近的真实触发时刻，单位毫秒。
	var requests: Array[int] = []
	## 上次放行时刻，初值保证开局第一声立即可听。
	var last_start: int = -MERGE_MS
	## 相对音量调整，单位 dB。
	var gain_db: float = 0.0
	## 短音效专用音高倍率。
	var pitch: float = 1.0
	## 是否改用无长尾的跟发素材。
	var short_tail: bool = false

## 每组最多一条历史。
var _bursts: Dictionary[StringName, Burst] = {}
## 切换战局时丢弃上局密度，场外预览使用零。
var _battle_id: int = 0
## 独立音高随机源，避免改变战斗的随机序列。
var _rng := RandomNumberGenerator.new()

## 按 [param battle_id] 隔离战局，返回 [param group] 本次的混音参数，窗口内重复触发返回空。
func take(group: StringName, battle_id: int) -> Burst:
	if _battle_id != battle_id:
		_battle_id = battle_id
		_bursts.clear()
	if not _bursts.has(group):
		_bursts[group] = Burst.new()
	var burst: Burst = _bursts[group] # 每次调用只改变本类的密度和音量。
	var now := Time.get_ticks_msec() # 不受暂停、慢镜和战斗倍速影响。
	var recent := burst.requests # 只需区分前五次，超过五次均按最高密度处理。
	while not recent.is_empty() and now - recent[0] >= RECOVERY_MS:
		recent.pop_front()
	var count := recent.size() # 不含本次请求。
	var gap: int = now - recent[-1] if count > 0 else RECOVERY_MS # 安静期按最后一次请求计。
	if count >= 5:
		recent.pop_front()
	recent.append(now)
	if now - burst.last_start < MERGE_MS:
		return null
	burst.last_start = now
	var density := 1.0 - smoothstep(280.0, float(RECOVERY_MS), float(gap)) # 稍有停顿就逐渐恢复冲击。
	var reduction := 15.0 if count >= 5 else (9.0 if count >= 2 else 4.0) # 跟发额外衰减量，单位 dB。
	burst.short_tail = group in [&"Detonation", &"explosion", &"PotatoMine"] and gap < RECOVERY_MS
	burst.pitch = _rng.randf_range(0.95, 1.04) if burst.short_tail else 1.0
	match group:
		&"Detonation":
			burst.gain_db = -3.0 - reduction * density
		&"explosion", &"PotatoMine":
			burst.gain_db = -1.5 - reduction * 0.75 * density
		_:
			burst.gain_db = -reduction * 0.45 * density
	return burst
