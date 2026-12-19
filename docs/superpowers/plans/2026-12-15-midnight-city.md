# 不日城等画质优化实施计划

> 使用 superpowers:executing-plans 依序执行。范围为 12 月 15 日确认的整关性能方案。

**目标**　在近年中端 Adreno 和 Mali 上以 60 Hz 连续呈现普通及噩梦战斗，保留现有视觉和交互。

**架构**　沿用原生战斗、场景切换和资源租约。依实际投影排除无贡献工作，保持画面采样、物理和事件时序。所有候选先在隔离快照量测。

**技术栈**　Godot 4.7.2 GL Compatibility、GDScript、空间及画布着色器。

**依据**　[性能协议](../../adventure/performance_architecture.md) 和用户确认的整关方案。当前正式配置为四行十列、普通和噩梦各 60 波，噩梦清场后登场。

## 共用约束

不以减少角色、分辨率、曝光、质量、天气和动态光影换取性能。不得绕过租约、加入常驻探针、改玩家档或自动推送。小样仅作探索，三次交错帧时与画面对照后决策。目标为不限帧 P95 ≤ 14 ms、P99 ≤ 16.67 ms，60 Hz 发行构建另验实际呈现、连续长帧和热稳定。

## 复核重点

- 城市混合投影、天际线及反射边缘在跨圈和俯冲时仍连续。
- 车辆、雾、变速快门、雨水与霓虹亮度保持一致。
- 直播采集、演出转阶段和退出不会残留影像或持有上局资源。
- 演员、弹体、阴影的投影不影响伤害与点击。
- 噩梦续战和中途返回不提前发布 Boss，不重复结算。

## 执行

### Task 1 - 基线

- [x] 用 tools/performance/run_baseline.py 固定快照身份，复用原生拍摄入口，采集普通、噩梦、固定时刻、分项和离场数据。
### Task 2 - 空间与材质

- [x] 检查 scripts/adventure/midnight_city/city_world_3d.gd、city_drift.gd 的街区与光源遍历，排除无贡献对象及重复提交。对比城市全周期镜头和过渡段。
### Task 3 - 镜面与后处理

- [x] 在 city_world_3d.gd、shaders/adventure/midnight_city/world3d_road.gdshader、drift_asphalt.gdshaderinc 与相关投影中保留像素中心与滤波边界。验证路缘、雨滴、天空、亮部及快门，若偏差不可控则撤回。
### Task 4 - 战斗与演出

- [x] 复核 city_depth_presentation.gd、heart/heart_config.gd、heart/heart_director.gd 和现有战斗资源入口。拆量加载与首帧创建，按实测分散成本，保护原时序、恢复与中断。
### Task 5 - 验收

- [x] 按协议复测原生部署、命中、结算与时空乱流，涉及加载时执行启动回归。汇总各版本的画面、内存和分位数，分别标注未测范围，按独立可回退单元提交。

## 执行结果

以上勾选标记实施和现有环境的复测完成。普通、噩梦、真实部署、模式切换、回收、画面对比和已知回归的证据见[不日城等画质复核](../../adventure/performance_baselines/midnight_city_visual_20261215.md)。桌面移动尺寸下的持续弹幕仍超预算。Adreno 和 Mali 真机验收待完成，尚未满足安卓稳定 60 帧的目标。
