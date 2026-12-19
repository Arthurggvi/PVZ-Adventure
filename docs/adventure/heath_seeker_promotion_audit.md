# 石楠探索者回归验收

## 转职回归与实机预览（2026-12-02）

- `tests/adventure/test_heath_seeker_promotions.tscn`：正式草坪，八本书、16种四转组合及原版9枚主弹；最终发射矩阵全通过。强化碎花用例验证两枚小弹、30/75伤害、两次不同接触、重复及第三次接触拒绝、子弹击杀不递归派生。
- `tests/adventure/test_heath_seeker_boundaries.tscn`：引爆600/黑将军300、华彩1200、远处目标不误伤、重复退出/清场/跨轮门禁、流转25次击杀返还20秒、旧齐射不返还新冷却、跨行制导与魅惑目标排除。全部通过。
- 命中特效使用实际接触位置并继承飞镖颜色，小弹的特效缩放同步；引爆与华彩复用原生爆炸贴图，按真实伤害矩形绘制，沿用全场表现预算，无独立震屏。仅表现可被预算合并或抑制，不合并伤害。
- `tests/adventure/record_heath_seeker_promotions.tscn`：四条代表路线实机录制，Windows Compatibility / RTX 5060 Laptop GPU / 1066×600 / 30FPS，24.63秒。未执行 Android 实机及全部地图的回归，不构成移动设备性能认证。
