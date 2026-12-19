# Citron / 充能柚子
原始参考为本机保留的 PVZ2 6.1.1 OBB 中 PlantCitron 资源、原卡面与原音频银行。
PAM 转为 Godot 分层 Sprite2D / AnimationPlayer；基础普攻使用原始动作和弹体。
初始蓄能 8 秒沿用前次已确认参数；原版 30fps 攻击第 9 帧发射，随后余下 30 帧与 43 帧收招。
仅实现普通攻击，不包含叶绿素大招和转职。伤害、耗费及速度接入正式原生战斗管线。
冒险合成登记 recipe_p056，果肉与充能晶石、统一 2000 金币；不擅自设置关卡奖励或修改玩家存档。
原版音频事件与媒体 ID 见 tools/art_bake/citron/source/audio_events.json；蓄能音源来自 StreamingWave，其余来自 PLANT_CITRON.BNK。
