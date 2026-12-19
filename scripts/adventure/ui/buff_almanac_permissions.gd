## 行动资格、死亡触发与战场时钟状态；独立于角色或关卡运行时。
extends RefCounted

const ENTRIES: Array[Dictionary] = [
	# 实现依据：starfruit_battle_runtime.gd。
	{
		"buff_id": &"starfruit_refraction", "title": "折射标记",
		"category": "死亡标记", "color": Color("ead878"), "symbol": "星",
		"summary": "被折射星弹命中的僵尸死亡时，向四周发出一圈星弹。",
		"stats": {"触发": "合格死亡", "星弹伤害": "原星弹的30%", "数量": "10枚", "触发次数": "每个目标一次"},
		"effects": [{"title": "规则与边界", "options": {"登记": "首次有效来源保留至死亡或阶段失效，重复命中不会叠加星圈。", "边界": "魅惑、退场与旧战局失效不会触发；从死亡时的实际受击位置发射。"}}],
		"sources": "杨桃「折射」。",
		"preview": {"subject": "zombie"},
	},
	# 实现依据：plant_030_star_fruit.gd / plant_026_plantern.gd / component_detect.gd。
	{
		"buff_id": &"concealment", "title": "隐蔽",
		"category": "防护增益", "color": Color("86c8b7"), "symbol": "隐",
		"summary": "隐蔽植物不会成为普通僵尸的主动索敌及常规直击目标。",
		"stats": {"作用对象": "植物", "持续": "由物种或转职决定"},
		"effects": [{"title": "规则与边界", "options": {"并非无敌": "载具碾压等明确允许命中隐蔽植物的行为仍然有效。", "来源差异": "伴生磁力菇还具有独立负面免疫，不能将该免疫归因于隐蔽。"}}],
		"sources": "杨桃「蛰伏」、路灯花「真形」、伴生磁力菇。",
		"preview": {"subject": "plant"},
	},
	# 实现依据：school_phase_runtime.gd / adventure_control_resilience.gd。
	{
		"buff_id": &"school_mist", "title": "迷雾化",
		"category": "环境状态", "color": Color("a4a2b3"), "symbol": "雾",
		"summary": "废弃学校交替切换黑白与胶片状态，改变植物、僵尸以及攻击载荷的行动许可。",
		"stats": {"黑白态": "僵尸迷雾化", "胶片态": "植物迷雾化", "迷雾僵尸移速": "×0.8"},
		"effects": [{"title": "规则与边界", "options": {"黑白态": "僵尸不可被常规命中，普通敌对僵尸按迷雾移动；植物在许可内蓄积攻击载荷。", "胶片态": "植物攻击及相关主动索敌暂停，但仍能受击；已积蓄的攻击按阶段规则释放。", "状态隔离": "切换不重置原生命或既存状态；僵尸迷雾期间不消费或恢复原韧性预算。"}}],
		"sources": "废弃学校双相战场。",
		"preview": {"subject": "zombie"},
	},
	# 实现依据：character_000_base.gd / zombie_033_ski.gd / adventure_plant_negative_effects.gd。
	{
		"buff_id": &"control_immunity", "title": "控制免疫",
		"category": "防护增益", "color": Color("b7e0d7"), "symbol": "抗",
		"summary": "拒绝需要行动控制资格的效果，不等同于免疫持续伤害或伤害状态。",
		"stats": {"范围": "由物种与当前动作决定", "普通伤害": "仍结算"},
		"effects": [{"title": "规则与边界", "options": {"独立资格": "控制免疫与负面状态免疫、寒冷免疫和伤害无敌分别判断；毒、劣化、脆弱等仍可依其自身资格施加。", "特殊移动": "滑雪僵尸仅实际飞行期间拒绝控制与寒冷，落地后恢复原资格；三叶草拥有专门风力改道入口。"}}],
		"sources": "滑雪僵尸飞行等具有专用控制资格的单位。",
		"preview": {"subject": "zombie"},
	},
	# 实现依据：clockmaker_time_contract.gd / midnight_clockmaker_contract_effect.gd。
	{
		"buff_id": &"time_contract", "title": "时间契约",
		"category": "生产增益", "color": Color("b6a3dc"), "symbol": "契",
		"summary": "允许三张不同的出战植物卡透支剩余冷却直接种植，成功后将债务加入新冷却。",
		"stats": {"名额": "3张不同卡", "偿还比例": "100%～60%"},
		"effects": [{"title": "规则与边界", "options": {"资格": "仍需支付阳光并满足正常种植资格；同一张卡本次契约只允许透支一次。", "结算": "只在真正种植成功时消费名额；不会直接清空卡牌冷却，跨阶段来源失效。"}}],
		"sources": "午夜钟表匠「时间契约」。",
		"preview": {"subject": "plant", "amount": 3},
	},
	# 实现依据：component_hp_plant.gd / rift_classic_life.gd。
	{
		"buff_id": &"damage_reflection", "title": "反伤",
		"category": "防护增益", "color": Color("d3a875"), "symbol": "反",
		"summary": "把实际损失的护甲及本体生命按比例返还给有效的攻击者。",
		"stats": {"荆棘血返还": "实际损失×100%", "对僵王": "再乘10%"},
		"effects": [{"title": "规则与边界", "options": {"结算": "只对能够确定活体攻击来源的实际损失结算；伤害按攻击者自己的生命与防护规则处理。", "多来源": "附魔比例按实际词条取值，与物种原有反伤基值按原生规则组合。"}}],
		"sources": "高坚果「荆棘血」、时空乱流荆棘附魔。",
		"preview": {"subject": "plant", "input": 100, "amount": 1},
	},
]
