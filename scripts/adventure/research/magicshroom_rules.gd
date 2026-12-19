## 魔术菇每株独立的出战规则及计数器。派生扑克只读取离手冻结的 SuitPayload。
extends RefCounted

## 可见牌型；普通扑克不附带任何花色词条。
enum Suit { PLAIN, HEART, CLUB, DIAMOND, SPADE, KNIFE }
## 各转职事件的确定性消费顺序与攻击次数门槛。
const SPECIALS: Dictionary = {
	"magic_dead": 7, "magic_knife": 4, "magic_hat": 6, "magic_laugh": 5
}
## 转职独立平衡参数；分裂伤害与词条强度有意分离。
const SPLIT_DAMAGE_FACTOR: float = 0.40
const SPLIT_EFFECT_FACTOR: float = 0.50
const KNIFE_WOUND_STACKS: int = 2
const SPADE_REPEAT_CHANCE: float = 0.50
## 散射每枚牌的独立伤害倍率；花色概率和状态效力不受此倍率影响。
const VOLLEY_DAMAGE_FACTORS: Array[float] = [1.0, 0.85, 0.75]
const LAUGH_ATTACK_RATE_BONUS: float = 0.30

## 花色每种独占25%概率区间，避免多种随机分支互相抢占。
const SUITS: Dictionary = {
	"magic_heart": Suit.HEART, "magic_club": Suit.CLUB,
	"magic_diamond": Suit.DIAMOND, "magic_spade": Suit.SPADE
}

## 只读离手载荷：主花色、弱化协同、派生标记和轨道参数。不会持有母株。
class SuitPayload extends RefCounted:
	## 当前显式主花色；飞刀不参与扑克花色。
	var suit: int = Suit.PLAIN
	## 梅花授予跨花色弱化能力。
	var cross: bool = false
	## 分裂牌伤害40%、词条50%，不再次创建分裂。
	var child: bool = false
	## 一轮散射冻结的单牌伤害倍率；派生牌继承同一母牌的倍率。
	var volley_damage_factor: float = 1.0
	## 环绕轨道起始角度、中心和尺度（世界坐标）。
	var orbit_angle: float = 0.0
	var orbit_center: Vector2 = Vector2.ZERO
	var orbit_pitch: Vector2 = Vector2.ONE
	## 分裂源的直接接触者及实际承伤者，避免出生重叠重复结算。
	var excluded_contact: int = 0
	var excluded_recipient: int = 0

	## [param color] 的词条效力：主花色100%，其他花色30%。
	func strength(color: int) -> float:
		if suit == Suit.PLAIN or suit == Suit.KNIFE:
			return 0.0
		var value: float = 1.0 if suit == color else (0.3 if cross else 0.0)
		return value * (SPLIT_EFFECT_FACTOR if child else 1.0)

	## 无限贯穿只授予主方片原牌；弱方片贯穿一次。
	func hit_limit() -> int:
		if suit == Suit.KNIFE or (suit == Suit.DIAMOND and not child):
			return -1
		return 2 if strength(Suit.DIAMOND) > 0.0 else 1

	## 分裂牌禁用继续分裂；弱梅花生成两枚而非六枚。
	func split_count() -> int:
		if child or strength(Suit.CLUB) <= 0.0:
			return 0
		return 6 if suit == Suit.CLUB else 2

	## [param angle]、[param center]、[param pitch] 冻结真实碰撞点及格距。
	func split(angle: float, center: Vector2, pitch: Vector2, contact_id: int, recipient_id: int) -> SuitPayload:
		var next := SuitPayload.new() # 每个轨道只持有自己的不可变发射载荷。
		next.suit = suit
		next.cross = cross
		next.child = true
		next.volley_damage_factor = volley_damage_factor
		next.orbit_angle = angle
		next.orbit_center = center
		next.orbit_pitch = pitch
		next.excluded_contact = contact_id
		next.excluded_recipient = recipient_id
		return next

## 入树前配置的转职事件；不在战斗中重读存档。
var _selected: Dictionary[String, bool] = {}
## 每项特殊攻击独立计数，已提交事件从本池消费一次。
var _counts: Dictionary[String, int] = {}

## [param event] 来自统一研究快照，不接受未声明的事件。
func configure(event: Dictionary) -> void:
	var kind: String = str(event.get("kind", ""))
	if not SUITS.has(kind) and not SPECIALS.has(kind):
		return
	_selected[kind] = true
	if SPECIALS.has(kind) and not _counts.has(kind):
		_counts[kind] = 0

## 查询已选择的分支。
func has(kind: String) -> bool:
	return _selected.has(kind)

## 零转继续走原版精确时钟与发射入口。
func promoted() -> bool:
	return not _selected.is_empty()

## 两个攻速词条按现有加法口径合成。
func attack_rate() -> float:
	return 1.0 + (0.15 if has("magic_heart") else 0.0) + (LAUGH_ATTACK_RATE_BONUS if has("magic_laugh") else 0.0)

## 普通一轮只计一次攻击，不按散射、贯穿或分裂命中数放大。
## [param special] 非空时仅在袖里藏刀分支推进其他特殊攻击，排除自身避免自激。
func note_attack(special: String = "") -> void:
	if not special.is_empty() and not has("magic_knife"):
		return
	for kind: String in SPECIALS:
		if _counts.has(kind) and kind != special:
			_counts[kind] = mini(int(SPECIALS[kind]),_counts[kind]+1) # 无有效目标时保留一次就绪，不积攒无限欠债。

## 返回第一项已达到门槛的特殊攻击；不消费，供相位队列接纳后再提交。
func ready_specials() -> Array[String]:
	var ready: Array[String] = [] # 某项缺少目标时，其他已就绪技能仍可执行。
	for kind: String in SPECIALS:
		if _counts.get(kind, 0) >= int(SPECIALS[kind]):
			ready.append(kind)
	return ready

## [param kind] 的已接纳攻击只扣一次门槛；不丢弃溢出的真实攻击计数。
func consume_special(kind: String) -> void:
	if not _counts.has(kind) or _counts[kind] < int(SPECIALS[kind]):
		return
	_counts[kind] -= int(SPECIALS[kind])
	note_attack(kind)

## [param roll] 为一次[0,1)抽取；每种已选花色恰好占四分之一。
func card_for_roll(roll: float) -> SuitPayload:
	var card := SuitPayload.new()
	var boundary: float = 0.0 # 只有选中的花色占用概率槽。
	for kind: String in SUITS:
		if not has(kind):
			continue
		boundary += 0.25
		if roll < boundary:
			card.suit = int(SUITS[kind])
			card.cross = has("magic_club")
			break
	return card

## 生成一轮牌面；方片分支每次独立抽取1至3枚。
func draw_volley() -> Array[SuitPayload]:
	var cards: Array[SuitPayload] = []
	var amount: int = randi_range(1, 3) if has("magic_diamond") else 1
	for index: int in amount:
		var card: SuitPayload = card_for_roll(randf())
		card.volley_damage_factor = VOLLEY_DAMAGE_FACTORS[amount - 1]
		cards.append(card)
	return cards

## 保存/恢复只处理已经累计的整数攻击次数，不保存瞬时攻击动画。
func save_counts() -> Dictionary:
	return _counts.duplicate()

## 检查磁盘数据的结构和已知事件键；旧档可无此字段。
static func valid_counts(value: Variant) -> bool:
	if not value is Dictionary:
		return false
	for key: Variant in value:
		if not key is String or not SPECIALS.has(key) or not value[key] is int or value[key] < 0 or value[key] > int(SPECIALS[key]):
			return false
	return true

## [param value] 已通过持久化协议校验；只恢复本次出战确实选中的分支。
func restore_counts(value: Dictionary) -> void:
	for kind: String in _counts:
		_counts[kind] = int(value.get(kind, 0))
