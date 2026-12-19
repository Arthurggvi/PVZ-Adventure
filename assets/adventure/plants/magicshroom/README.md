# 魔术菇 Magic-shroom
原版资产来源：官方中文版 4.3.0 Android 安装包 plant2.rsb.smf，PlantMagicShroom_1200、PlantMagicShroom_Common、PlantMagicShroomAudio。
图集为 ASTC 6×6 解码，PAM 分层动作转为 Godot 离散轨道。普通攻击仅消费第 14 帧第一个 fire 事件；后续事件保留作原版高阶参考，不发出额外实弹。
扑克飞行及命中取 MAGICSHROOM_PROJECTILE / MAGICSHROOM_HIT；原版攻击/命中音效由 PLANT_MAGICSHROOM.BNK 中对应 Wwise 事件解码。
本工程卡面由原版待机首帧渲染裁切；基础攻速与伤害依据公开图鉴 1.4 秒、50 点，175 阳光、15 秒冷却、300 HP。飞行速度、碰撞盒和挂点为本工程棋盘尺度适配；不假称其为原版内部精确数值。
不包含叶绿素、五阶或转职。配方 ID 57，关卡掉落不在本轮改动范围。
