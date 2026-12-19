## 单个主动技能的静态定义；与时装、商店、HUD 和战斗生命周期解耦。
extends Resource
class_name CharacterSkillDefinition

## 跨版本稳定 ID，必须与角色养成目录登记的 ID 相同。
@export var id: StringName
## 玩家看到的技能名称。
@export var display_name: String
## 技能说明；不在这里拼接 UI 冷却文本。
@export_multiline var description: String
## 战斗按钮的完整图标，运行时按需加载。
@export var icon: Texture2D
## Cut-in 使用的立绘或动作脚本所需的分件图集。静态立绘缺省时使用技能图标。
@export var cut_in_portrait: Texture2D
## 替换人物立绘的可选动作脚本。按技能定义构造，沿用原斜幕、字图和时间轴。
@export var cut_in_animation: Script
## 技能名的专用透明字图；未设置时使用 [member display_name] 的文字排版。
@export var cut_in_title: Texture2D
## 可选的专用幕布，沿用通用 Cut-in 的进出场与主题色参数；空值使用默认幕布。
@export var cut_in_backdrop: Shader
## 可选的立绘与标题材质；着色器可用 [code]elapsed[/code] 读取演出的实际秒数。
@export var cut_in_foreground: Shader
## 专用幕布上的主题纹章，随整场演出放缩并始终位于立绘背后。
@export var cut_in_emblem: Texture2D
## 成功施放时由共用演出播放的起手音，可为空；命中和落点音效仍由各自效果负责。
@export var cut_in_sound: AudioStream
## Cut-in 斜幕、描边和速度线的主题色。
@export var cut_in_accent: Color = Color("c4a772")
## 让退场沿斜刀口裂开，立绘与标题分别从两侧甩出。
@export var cut_in_blade_exit: bool = false
## 成功释放后进入冷却的游戏秒数；不跟随阶段重置。
@export_range(0.0, 3600.0, 0.1) var cooldown_seconds: float = 120.0
## 7 级冷却秒数，-1 使用旧技能统一的每级冷却减免。
@export_range(-1.0, 3600.0, 0.1) var max_rank_cooldown_seconds: float = -1.0
## 为 true 时，首次开战立即进入一轮完整冷却；连续阶段保留剩余时间。
@export var starts_on_cooldown: bool = false
## 通过子资源实现的具体效果；不得把角色 ID 判断写入运行时。
@export var effect: CharacterSkillEffect
## 本场装配等级，仅由技能目录基于入场快照设置。
var rank: int = 1

## 返回 [param skill_rank] 的基础冷却秒数，未计本场被动减免。
func cooldown_at_rank(skill_rank: int) -> float:
	if max_rank_cooldown_seconds >= 0.0:
		return CharacterSkillRoster.rank_value(cooldown_seconds, max_rank_cooldown_seconds, skill_rank)
	return CharacterSkillRoster.cooldown(cooldown_seconds, skill_rank)

## 拒绝无 ID、无有效效果和非法冷却的资源，阻止半成品技能出现在战场。
func is_valid() -> bool:
	return not id.is_empty() and not display_name.is_empty() and icon != null \
		and effect != null and is_finite(cooldown_seconds) \
		and cooldown_seconds >= 0.0 and cooldown_seconds <= 3600.0 \
		and (max_rank_cooldown_seconds == -1.0 or (max_rank_cooldown_seconds >= 0.0 \
			and max_rank_cooldown_seconds <= 3600.0))
