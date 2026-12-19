## 新增转职、角色技能和模式机制的状态档案；纯展示，不依赖战斗运行时。
extends RefCounted

const ENTRIES: Array[Dictionary] = [
	# 实现依据：cactus_battle_effects.gd / torchwood_infusion.gd / spike_promotion_effects.gd。
	{
		"buff_id": &"cactus_shock", "title": "感电",
		"category": "特殊标记", "color": Color("73dfff"), "symbol": "电",
		"summary": "目标实际损失战斗血池时，向附近其他敌人释放闪电链。",
		"stats": {"原生感电": "0.3秒 / 3跳 / 10伤害", "火炬感电": "0.6秒 / 3跳 / 10伤害"},
		"effects": [{"title": "规则与边界", "options": {"触发": "起点不承受自身电链；只有真实血池损失才触发，电链自身不会递归触发。", "叠加": "同一目标共用标记与冷却，原生感电优先于火炬感电；重复施加不增加电链数量。随目标和来源战局有效期存在。"}}],
		"sources": "火炬树桩「感电」、仙人掌「感电」、地刺「电压棘刺」。",
		"preview": {"subject": "zombie", "amount": 10},
	},
	# 实现依据：component_hp.gd / cactus_battle_effects.gd。
	{
		"buff_id": &"cactus_wound", "title": "创伤",
		"category": "数值削弱", "color": Color("d7aa76"), "symbol": "创",
		"summary": "每层使后续非零攻击增加1点固定伤害。",
		"stats": {"每层附伤": "1点", "层数上限": "50", "附伤上限": "本击原伤害×2"},
		"effects": [{"title": "规则与边界", "options": {"叠加": "各次合格命中累加，附伤与本次命中共同结算，并非独立一击。", "持续": "随目标存在，不自然衰减。"}}],
		"sources": "仙人掌「创伤」。",
		"preview": {"subject": "zombie", "amount": 20, "input": 10},
	},
	# 实现依据：cactus_battle_effects.gd。
	{
		"buff_id": &"cactus_thunder", "title": "惊雷",
		"category": "特殊标记", "color": Color("f9d470"), "symbol": "雷",
		"summary": "累计5层时消耗5层并在目标实际占据的格子落雷。",
		"stats": {"阈值": "5层", "基础伤害": "60", "范围": "目标所在格"},
		"effects": [{"title": "规则与边界", "options": {"叠加": "同一目标跨来源累积；重复命中遵循转职的每轮登记规则。若单次超过阈值，保留超出5层的余量。", "结算": "落雷命中该格合法敌人；不是五次各自落雷。"}}],
		"sources": "仙人掌「惊雷」。",
		"preview": {"subject": "zombie", "amount": 60},
	},
	# 实现依据：adventure_garlic_poison_effect.gd。
	{
		"buff_id": &"garlic_poison", "title": "蒜毒",
		"category": "持续伤害", "color": Color("9bdb70"), "symbol": "蒜",
		"summary": "独立的永久叠层毒素，每秒按总层数扣除本体最大生命比例。",
		"stats": {"间隔": "1战斗秒", "每层流失": "最大本体生命×2%", "自然到期": "不会"},
		"effects": [{"title": "规则与边界", "options": {"叠加": "新增层数不重置计时；一次跳伤按总层数合计取整。", "结算": "直接本体生命流失，不由护卫转伤；保留无敌与阶段门槛。与普通中毒、灼烧分别结算。"}}],
		"sources": "大蒜转职。",
		"preview": {"subject": "zombie", "interval": 1, "fraction": 0.02, "amount": 3},
	},
	# 实现依据：cailleach_plant_grief.gd。
	{
		"buff_id": &"sorrow_cold", "title": "悲寒",
		"category": "寒冷控制", "color": Color("7186c9"), "symbol": "悲",
		"summary": "每层降低植物10%行动速度，满10层封锁活动。",
		"stats": {"每层行动速度": "−10%", "上限": "10层", "满层": "停止行动"},
		"effects": [{"title": "规则与边界", "options": {"独立状态": "不同妇人可以叠到同一株；满层仍保留受击与占格。", "解除": "净化清除层数与活动封锁；负面抑制期间保留层数但不生效。"}}],
		"sources": "雪山老妇人。",
		"preview": {"subject": "plant", "amount": 10},
	},
	# 实现依据：cactus_battle_effects.gd。
	{
		"buff_id": &"cactus_flood", "title": "泛滥标记",
		"category": "死亡标记", "color": Color("96ca6c"), "symbol": "刺",
		"summary": "被标记的僵尸死亡时，向四周发射尖刺并传递自身创伤层数。",
		"stats": {"尖刺数量": "12", "触发": "目标死亡", "次数": "每个目标一次"},
		"effects": [{"title": "规则与边界", "options": {"标记": "首次有效来源记录死亡观察；不会因普通重复命中增加亡语次数。", "结算": "尖刺是真实弹体，沿各自弹道命中并传递死亡瞬间创伤。"}}],
		"sources": "仙人掌「泛滥」。",
		"preview": {"subject": "zombie", "amount": 12},
	},
	# 实现依据：snow_pea_statue_mark.gd。
	{
		"buff_id": &"statue_mark", "title": "冰雕标记",
		"category": "死亡标记", "color": Color("8adcf2"), "symbol": "雕",
		"summary": "斯卡蒂命中后留下标记，目标满足条件死亡时形成冰雕。",
		"stats": {"触发": "合格死亡", "叠加": "不叠加", "寒冷免疫": "不阻止标记"},
		"effects": [{"title": "规则与边界", "options": {"例外": "火焰或冥弹造成的致死伤害不生成冰雕。", "生命周期": "重复命中更新来源，死亡、魅惑或原战局失效后撤销。标记自身不减速。"}}],
		"sources": "寒冰射手「斯卡蒂」。",
		"preview": {"subject": "zombie"},
	},
	# 实现依据：plantern_light_entry.gd / component_hp.gd。
	{
		"buff_id": &"stacked_vulnerability", "title": "易伤",
		"category": "数值削弱", "color": Color("e5a5a0"), "symbol": "易",
		"summary": "增加目标承伤，不降低其输出；按比例累计，与脆弱独立。",
		"stats": {"镇邪每秒": "＋7%承伤", "叠加": "加算"},
		"effects": [{"title": "规则与边界", "options": {"结算": "与劣化、脆弱的承伤加成共同进入原生伤害放大，再计算防护。", "持续": "镇邪每次登记的易伤保留在目标生命组件中，并非离开光照立即撤销的临时劣化。"}}],
		"sources": "路灯花「镇邪」。",
		"preview": {"subject": "zombie", "input": 100, "amount": 0.21},
	},
	# 实现依据：plantern_light_entry.gd / plant_000_base.gd。
	{
		"buff_id": &"negative_suppression", "title": "负面状态抑制",
		"category": "防护增益", "color": Color("c8e8a5"), "symbol": "抑",
		"summary": "负面状态仍能施加和保留，但受支持的效果被暂时屏蔽。",
		"stats": {"触发": "进入净化光照", "解除": "离开最后一个有效来源"},
		"effects": [{"title": "规则与边界", "options": {"区别": "免疫拒绝施加，净化清除状态，抑制只屏蔽效果。", "多来源": "光照按来源登记；撤销后仍存在的负面效果重新生效。"}}],
		"sources": "路灯花「净化」。",
		"preview": {"subject": "plant"},
	},
	# 实现依据：tiramisu_life_floor_effect.gd / component_hp_plant.gd。
	{
		"buff_id": &"life_floor", "title": "生命下限",
		"category": "防护增益", "color": Color("f0d58e"), "symbol": "命",
		"summary": "战斗伤害不能将受保护植物的本体生命降至指定下限以下。",
		"stats": {"不凋花": "1～200点 / 3～9秒", "真形": "10点"},
		"effects": [{"title": "规则与边界", "options": {"边界": "低于下限时不会额外治疗；护甲与其他防护仍按原生逻辑结算。", "来源": "不凋花保护期间新种植植物也受益；真形只作用于自身。"}}],
		"sources": "提拉米苏「不凋花」、路灯花「真形」。",
		"preview": {"subject": "plant", "input": 300, "amount": 200},
	},
	# 实现依据：plant_ice_shell.gd / snow_mountain_balance.gd。
	{
		"buff_id": &"ice_shell", "title": "冰壳",
		"category": "寒冷控制", "color": Color("91d9ef"), "symbol": "壳",
		"summary": "植物被冻结时可形成独立耐久的冰壳，击破可解除相应冻结。",
		"stats": {"通常耐久": "3000", "边境雪山主线": "800", "耐久": "独立于本体"},
		"effects": [{"title": "规则与边界", "options": {"持续": "普通冰壳随冻结结束消失；猎人持久冰封直到破壳、清寒或离场。", "重复": "普通重复冻结不补回本次已损失的冰壳耐久；冰壳有独立敌方设施受击代理。"}}],
		"sources": "植物原生冻结、猎人持久冰封。",
		"preview": {"subject": "plant", "amount": 800, "input": 200},
	},
	# 实现依据：damage_reduction_effect.gd / rift_classic_fire.gd。
	{
		"buff_id": &"reduction_erosion", "title": "减伤侵蚀",
		"category": "数值削弱", "color": Color("cc926e"), "symbol": "蚀",
		"summary": "永久削减目标当前生效的百分比减伤百分点，不改变原减伤来源。",
		"stats": {"累计上限": "75个百分点", "最低减伤": "0%"},
		"effects": [{"title": "规则与边界", "options": {"结算": "与减伤相减而非把承伤直接乘以易伤；负面抑制可暂时屏蔽，净化可清除。", "模式": "此条记录时空乱流实伤附加机制，具体每次侵蚀量取附魔参数。"}}],
		"sources": "时空乱流经典火力侵蚀词条。",
		"preview": {"subject": "zombie", "input": 100, "amount": 0.2},
	},
	# 实现依据：rainy_postman_dance.gd / character_skill_runtime.gd。
	{
		"buff_id": &"card_recovery_boost", "title": "卡牌冷却加速",
		"category": "生产增益", "color": Color("8ccadd"), "symbol": "速",
		"summary": "提高卡牌冷却恢复速度，缩短剩余冷却所需的战斗时间。",
		"stats": {"持续": "4～12战斗秒", "恢复速度": "＋80%～100%", "作用对象": "卡牌冷却时钟"},
		"effects": [{"title": "规则与边界", "options": {"规则": "与常驻被动增益组合；不是植物攻速，也不是立即减少固定秒数。", "结束": "持续来源失效即撤销，已经恢复的冷却进度保留。"}}],
		"sources": "雨中邮差「雨中舞」。",
		"preview": {"subject": "plant", "rate": 2},
	},
	# 实现依据：scripts/adventure/research/corn_poison.gd。
	{
		"buff_id": &"corn_poison", "title": "玉米中毒",
		"category": "持续伤害", "color": Color("c18de8"), "symbol": "毒",
		"summary": "玉米粒命中后叠加独立毒素，每层每秒造成目标最大本体生命0.05%的基础真实伤害。",
		"stats": {"结算间隔": "1战斗秒", "上限": "5层（每秒0.25%）", "自然到期": "不会"},
		"effects": [{"title": "规则与边界", "options": {"累积": "每次玉米粒命中叠1层；不足1点的伤害余数留至后续跳伤。", "独立结算": "真实伤害使用正式受伤及免疫入口，不允许护卫转伤；与普通中毒、蒜毒、灼烧分别结算。"}}],
		"sources": "玉米投手「谢谢惠顾」。",
		"preview": {"subject": "zombie", "amount": 5, "interval": 1, "fraction": 0.0005},
	},
]
