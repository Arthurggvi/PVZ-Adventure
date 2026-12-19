# 石楠花导弹素材

本体、飞镖和命中动画来自 PvZ2 国际版 9.3.1 的 `PlantHeathSeeker` 资源组。图集以 1536 档解码，卡面裁自 `UI_SeedPackets_768` 中的 `IMAGE_UI_PACKETS_HEATHSEEKER`。分层动画保持 PAM 的 30 帧每秒、保留式显示列表和颜色轨道。基础外观采用无装扮图层。起手和命中音效来自 `PLANT_HEATHSEEKER.BNK`。[资源包存档](https://archive.org/details/plants-vs-zombies-2-v-9.3.1)

战斗机制以原版一级数据为基准；冒险版平衡参数为175阳光、40秒冷却（开局10秒）、每枚飞镖穿透伤害100、终结伤害250。发射标记取自 `HEATHSEEKER.PAM`，参数取自 `HeathSeekerDefault` 和 `HeathSeekerDefaultProjectile`。冒险版的解锁和星级成长沿用研究室配方和现有成长规则。

转职由研究目录与 `heath_seeker_volley.gd` 统一解析。先累计额外根弹，再执行交响翻倍；茂盛与三转组合为13发，交响后26发。碎花小弹继承30%的两档出手伤害，最多接触两个不同敌人，不再次分裂；小弹仍可触发其他已选飞镖词条。流转每次使用最多返还20秒，仅返还实际来源卡的当前冷却。凝冰的特殊冻结和减速计时并行，复用深寒及韧性门禁。引爆与华彩的基础爆炸伤害固定为600与1200，范围为以触发点为中心的一格；引爆对Boss减半。爆炸击杀可返还流转，但不递归产生碎花或引爆；跨战局清场不产生华彩。

## 转职回归与实机预览（2026-12-02）

- `tests/adventure/test_heath_seeker_promotions.tscn`：正式草坪，八本书、16种四转组合及原版9枚主弹；最终发射矩阵全通过。强化碎花用例验证两枚小弹、30/75伤害、两次不同接触、重复及第三次接触拒绝、子弹击杀不递归派生。
- `tests/adventure/test_heath_seeker_boundaries.tscn`：引爆600/黑将军300、华彩1200、远处目标不误伤、重复退出/清场/跨轮门禁、流转25次击杀返还20秒、旧齐射不返还新冷却、跨行制导与魅惑目标排除。全部通过。
- 命中特效使用实际接触位置并继承飞镖颜色，小弹的特效缩放同步；引爆与华彩复用原生爆炸贴图，按真实伤害矩形绘制，沿用全场表现预算，无独立震屏。仅表现可被预算合并或抑制，不合并伤害。
- `tests/adventure/record_heath_seeker_promotions.tscn`：四条代表路线实机录制，Windows Compatibility / RTX 5060 Laptop GPU / 1066×600 / 30FPS，24.63秒。未执行 Android 实机及全部地图的回归，不构成移动设备性能认证。
