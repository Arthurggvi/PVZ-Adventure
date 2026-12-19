# 拟正式优化组合的独立源码审查

日期：2026-12-03。范围为 `combined/` 中五个脚本及 `fire_impact_constant_transforms/candidate/` 的一个资源；逐项对照 `canvas/original/`、`hit_context/baseline/`、`fixed_primitives/baseline/` 与 `fire_impact_constant_transforms/baseline/`。审阅者未运行 Godot、未修改远端正式工程、未提交。

## 结论和必须保留的约束

在下列文件版本和已审计的正式调用路径中，未发现必须返工的行为缺陷。重绘请求合并、候选竞选前置和恒定轨删除都有可说明的等价边界；固定 primitive 明确改变颜色数值路径，不能归类为逐字节等价。

以下是合入结论需要保留的验证与表述约束，并非另行要求用户批准：

1. **保留 primitive 两次原始 strict FAIL。** 可以另立有界误差审核，但必须列明原始 RGBA8 差异、状态精确要求、后端和覆盖范围，不能修改原 strict 结果或将其写成 strict PASS。历史 R5 的 `2/255` 合同可支持选择阈值，不能自动替代本候选的验收定义。
2. 本次精度图像证据支持本设备、Godot 4.7.2、`gl_compatibility` 的这 105 案例内，RGBA 各通道差值不超过 `2/255`、可见支持集合不变、状态一致。后续追加的 119 capture 容量覆盖另获 strict PASS（见第 5 节），但不能据此声称所有颜色、所有相位或其他渲染后端均满足同一上界。
3. 火焰命中特效的源码等价依赖当前场景默认值与单一属性所有权。正式采用前，应由协调者核对已有播放、克隆、重播、seek、暂停及回收专项证据；本文不把静态轨表比较当作运行通过。
4. 最终组合的收益、事件/HP 等价和错误日志以协调者冻结快照的统一结果为准。源码机制不能折算为毫秒，也不证明每一个子项都存在可测净收益。

## 1. 审查版本

| 文件（相对于项目） | 行数 | SHA-256 |
|---|---:|---|
| `scripts/adventure/research/cactus_effect_layer.gd` | 119 | `b451c350dc66027d832a4a4beda2cf161a373d15cb26bd82cf81eede2c3e4e3b` |
| `scripts/adventure/research/torchwood_pass_visual.gd` | 144 | `c6d7e1fc3d23e48ccd8ab2dc245b7091716287343d9136fe8099b924dccb54fe` |
| `scripts/adventure/research/umbrella_promotion_visual.gd` | 81 | `500f5ce9b056db928041c29c497d5f209518b15dbaa0a88f10ce3e6e85d752bf` |
| `scripts/adventure/research/transient_visual_redraw.gd`（combined） | 39 | `e41caf0948fc63a8d88d46ee476d8890749bab29c1fc18afff4ca1302bc6d68e` |
| `scripts/character/components/damage_transfer_effect.gd` | 85 | `fd336c88f4077bcc1d7e6438f2e2189045db7e730d9225bba94adb5459103636` |
| `resources/fx/fire_pea_impact.tres` | 149 | `4b8896cc2d2c8cd7273bec77c62d5ddcf3513538de7553e250211878dde4e39b` |

另已检查协调者建立的 `final/`：其余五文件与本表完全相同；helper 仅把第 5 行注释改为“晚于普通效果更新，在本轮绘制前统一提交重绘请求”，没有可执行代码变化。该最终 helper 的 SHA 为 `091f5f1112ff97d7b1bb666ad24d8ae89cd8c247c5dd084951cf88da4e41d3ed`。本审查同样适用于此注释修改。

## 2. 重绘请求合并：生命周期、暂停和同帧提交

三个原画布仍拥有并更新自身记录、elapsed、显隐与处理开关。新 helper 只保存“物理阶段存在待重绘请求”的一位状态，不改变寿命，也不复制绘制数据。发射入口的原 `queue_redraw()` 改为 helper 请求；原 `_process()` 中推进、过期清理及 `queue_redraw()` 保留。最终效果过期时仍会重建空命令列表，不存在以“没有活动记录”为由跳过清屏的新增分支。

`request_redraw()` 在普通阶段仍立即调用父画布的 `queue_redraw()`，因此晚于 helper 的 idle 发射也保留原行为。物理阶段只设 `_pending` 并启用 helper 的普通处理；`SUBMIT_PRIORITY = 2147482000` 使其晚于当前普通效果更新。官方主循环在物理补步后进入普通处理，再完成消息队列及绘制准备；CanvasItem 重绘通过消息队列的延迟回调清除旧命令并执行 `_draw()`。因此，在当前项目调用路径下，多次物理发射的最终状态仍进入本轮呈现，不需要替代时钟。[1][2]

已经逐项核对的边界如下：

| 边界 | 源码判断 |
|---|---|
| 创建后首次发射 | 正式调用者先将画布加入树；helper 的 `_ready()` 同步绑定父画布。画布尚未建立 helper 时保留原 `queue_redraw()` 回退。 |
| 暂停 | helper 使用 `PROCESS_MODE_ALWAYS`，可提交暂停前已经发生的事件；不推进父画布 elapsed。父画布仍按原暂停策略冻结。 |
| 隐藏后重新显示 | 原数据和绘制函数保留；helper 不依据 visibility 丢弃脏状态。 |
| 离树、重新入树 | `_exit_tree()` 清除 pending 并关闭处理；CanvasItem 自身入树重绘恢复显示。普通 reenter 不重新绑定其他所有者。 |
| `request_ready()` 后再入树 | 父画布创建 helper 有空值守卫，不增加第二个子节点；已审查路径保持同一所有者。 |
| 活跃期间 | helper 保持注册，避免每帧反复启停导致处理组排序；父画布停处理后 helper 关闭。 |

暂停期间父画布的 `is_processing()` 可能仍为真，因此 helper 可能继续产生一次无工作的普通回调。这是有限的开销，不能误写成暂停时零回调；没有观察到因此推进视觉状态。

所有者假设明确：helper 是对应画布的私有子节点，当前正式调用者不会独立 reparent 或释放它。本次未发现 `force_draw()` 在物理阶段中途强行呈现这些画布的生产调用，也未发现这些 `_draw()` 依靠副作用执行业务逻辑；不向任意外部强制绘制或新线程处理模式外推等价性。

新增节点会消耗实例 ID。项目中存在以实例身份参与效果参数的代码；源码公式未变并不保证整个项目未来对象 ID 数列不变。窄探针的相同输入和种子证明局部形状/时序，完整场景仍应以冻结夹具的事件、HP 和实际画面证据判断，不能承诺全项目逐字节图像一致。

协调者已提供单独 `coalesced_all` 结果：105 案例严格像素一致、21 项生命周期边界均覆盖。该结果支持本项局部边界，不代表后续 primitive 的数值路径也严格相同。

## 3. 护卫竞选前置：近似同距与 getter 副作用

唯一逻辑移动是：计算距离后，先用原来的竞选条件排除不能胜过当前合格胜者的候选，再读取生命组件、护甲及受击框视野资格。原谓词完整保留：

```gdscript
distance < closest or (is_equal_approx(distance, closest)
    and (chosen == null or entry.protector_id < chosen_id))
```

这里 `<` 的优先分支和近似同距的 ID 分支不能替换成简单的 `>=` 过滤或先排序：略近候选与略远但近似同距候选的处理具有原代码定义的细节。候选顺序、行距、格宽、位置读取、存活/催眠/待销毁检查均未更改。只有通过资格检查后才更新 `chosen / chosen_id / closest`，所以无资格的近候选不会阻塞后面的有效候选。

可按循环归纳说明胜者等价：每一步开始时两版胜者元组相同；若原竞选谓词为假，原版即使继续读资格也不会更新胜者，候选版提前跳过；若谓词为真，两版执行相同资格检查并做相同更新。此证明的条件是被跳过的读取没有业务副作用。

已独立检查正式实现：`hp_component`、`hurt_box_component` 是普通成员；`curr_hp_armor1` 有 setter 而没有自定义 getter；`is_in_battle_view()` 及其形状分支只读取树状态、视口、启用标记、矩形和变换，不调用同步碰撞开关或其他业务写入。没有发现派生类覆盖此方法或项目自定义 Shape2D `get_rect()`。官方 `get_global_transform()` 可能填充内部懒缓存，故不能称作“完全不写内存”，但该读取不触发业务回调或消息队列 flush；跳过它仅延后缓存计算。[1][6]

本项不跨命中缓存位置或资格，没有 await、信号或结算重排。性能收益依赖候选的顺序和可淘汰比例；更优但最终无资格的候选会先做一次比较，不能声称所有输入均更快。运行边界结果由 `hit_context` 专项及最终事件/HP 比较负责。

## 4. 固定 primitive：拓扑等价，颜色不是逐字节等价

只替换三处提交：火炬上冲的三点单色填充、伞 reflect 的五片三角形、伞 aura 的三片四边形。火炬七点外焰保留原 `draw_polygon()`；AA 线、AA arc、命令顺序、颜色输入、参数、种子和生命周期没有变化。未引入脚本三角剖分循环或增加 CanvasItem 命令数量。

官方 `canvas_item_add_primitive()` 接受 1–4 个点；传一个颜色时将首色用于其余顶点，空 UV 使用默认零向量。本候选不绑定纹理，`PackedColorArray([color])` 与显式空 `PackedVector2Array()` 均符合接口。原 polygon 则执行三角剖分及 `Polygon::create()`，在 GLES3 为其建立专属顶点/索引缓冲与 VAO，并在命令清理时释放；primitive 避免这组专属资源。四点 primitive 在 GLES3 内部写两份三角实例，存在固定提交成本，净收益必须实测。[3][4]

### 四边形与内部对角线

aura 相对顶点为 `A(-4,2), B(2,-8), C(5,0), D(0,5)`；相邻边叉积依次为 `78, 55, 35, 58`，均为正，面积 `56.5 px²`。运行中只有平移，所以始终严格凸。primitive 采用 `(0,1,2)`、`(0,2,3)`，两三角面积分别为 `39`、`17.5`，并集覆盖原四边形。原 ear clipping 即便采用另一条对角线，也不会改变统一颜色、无纹理填充的几何外轮廓或引入新的颜色梯度；栅格舍入和透明接缝仍应由像素检查确认。[4]

### FP16 与顺序

GLES3 polygon 颜色使用 float32 顶点属性或单色 `glVertexAttrib4f`。primitive 在 CPU 将顶点色乘画布基色后逐通道转 half，shader 再解包；因此即使统一颜色也不保证与 polygon 相同。候选没有改色值或补偿 shader。[4][5]

提交仍按原命令链顺序；兼容 primitive 可以批处理，但不是透明排序重排。四点内部的两个三角按固定顺序生成；统一颜色且共享边时没有设计上的双重覆盖。几何证明不取代像素验证，也不保证跨后端浮点路径一致。

## 5. 补充精度结果的独立核验

原 `visual_fixed_primitives_01` 严格报告由协调者提供：104/105 案例字节相同，`timing_umbrella_ready_reenter_2` 最大 RGBA 差 `[1,1,1,1]`，严格失败保留。本次补充运行保持同一严格判据，仅增加差异统计和失败图保存；它不是改阈值重跑。

独立读取的补充报告路径：

`D:\Dev\PvZ\_review\native_optimization_20261203\visual_combined_precision_01\visual_equivalence_report.json`

报告 SHA-256：`4a6dac65380b9517be22591cedfc8b1d927411f2ba486a3eec222b9ecf2900f6`。引擎为官方 `4.7.2-stable`，hash `ed1daf0bf001b61586d9930840f2f1394092c079`，Windows，`gl_compatibility`，60 physics ticks/s，time_scale 1。

105 案例中 104 字节相同，状态不一致数为 0，全部 21 项生命周期覆盖。唯一差异是 `timing_umbrella_reenter_2`，报告原 `status = FAIL`，没有运行错误。已将该帧两张 PNG 原字节取到 `review_evidence/`，按 SHA 核验并使用独立像素计算复算：

| 指标 | 复算值 |
|---|---|
| 图像尺寸 | 384 × 288，RGBA8 |
| 差异像素 | 295 / 110592，即 0.266746% |
| 差异包围框（含端点） | x=203…232，y=124…157 |
| 最大绝对 RGBA 差 | `[0,1,0,1]` |
| candidate − reference | `[0,-1,0,-1]` 275 像素；`[0,-1,0,0]` 9；`[0,0,0,-1]` 11 |
| 仅一侧 alpha > 0 的像素 | 两侧均 0 |
| 差异像素 alpha 范围 | reference 172…246；candidate 171…246 |
| 差异像素在可见支持边缘/内部 | 8 邻域定义下 171 / 124 |
| `PNG RGB × alpha / 255` 最大差 | R 0.521569、G 1.764706、B 0.439216 个 8 位单位 |

最后一项只描述 PNG 数字的乘积，不假设 SubViewport 输出一定使用直通 alpha；不能据此重复乘 alpha 后声称得到了唯一物理正确的合成指标。

放大原图及差异图可见，差异覆盖 reflect 五片碎屑的现有面域和部分边缘，方向均为绿色/alpha 微降；没有可见支持新增、轮廓位移、孤立增亮点或内部对角线状缝。该失败帧只有两项 reflect 记录、没有 aura，所以此次差异本身不涉及四边形对角线。另查四个含 aura 的几何案均 RGBA 字节一致；35 个 cactus 案均一致。

这支持独立的有界视觉接受结论：**在已测输入中，差异与已知半精度路径相符，量级低于 2/255，未发现几何、时序或状态改变。** 它不是数学上对所有可能输入的误差上界证明。原 strict FAIL 有效且应留存；无需为得到“全绿”改原颜色或放宽状态/显隐/时序要求。

本次证据文件：

- `review_evidence/precision_case_analysis.json`：独立计算结果。
- `review_evidence/precision_case_review.png`：原图与差异域放大对照。
- `review_evidence/timing_umbrella_reenter_2_reference.png`：SHA `de072f271f3d04e1808eea6dd7e038d97a0a440689f63a61183ab8ca366f260a`。
- `review_evidence/timing_umbrella_reenter_2_candidate.png`：SHA `bdd021f75443572ea399ea484a516876151c03aa823ea4706a87047dfa1a7499`。

### 追加容量上限覆盖（独立结果，不覆盖旧失败）

后续只读核验 `D:\Dev\PvZ\_review\native_optimization_20261203\visual_final_density_01\visual_equivalence_report.json`，SHA 为 `74f67cb0781916cecda0d1d78b3538c30296075aacb6dbd1754e60c48003718c`。实际输入为 `final/`，helper 仅有上述注释修改。

共 119 capture，69 项几何案 = 原 54 项 + 15 项 dense，其余为实际时序捕获；原始报告 strict PASS，非同字节案例 0、状态差异 0，21/21 生命周期边界覆盖。已逐案读 records 数量，而非仅相信 dense 标签：

| 追加分组 | 案例数 | 每案双侧实际记录数 | 相位 |
|---|---:|---:|---|
| torch，morph=false/true | 6 | 48 / 48 | 各 t=0.17、0.57、0.91 |
| umbrella，aura/reflect/gust | 9 | 40 / 40 | 各 t=0.17、0.57、0.91 |

原始 elapsed 为 `0.0714 / 0.2394 / 0.3822`；两层正式 `LIFE=0.42`，上限分别确为 `MAX_BURSTS=48` 和 `LIMIT=40`。所有 15 项最大 RGBA 差均为 0，状态一致；摘录保存在 `review_evidence/density_report_summary.json`。

这些结果补充了上限数量、叠加和较低 alpha 阶段的证据。真实时序采样受帧相位影响，两次旧运行已出现 1 色阶量化差异；新增全零结果不能消除该事实，也不是改变 half 路径后实现了数值完全相同。

## 6. 火焰命中特效：恒定轨、默认值与属性所有权

原资源 21 条轨，候选 11 条。独立解析确认仅删除以下原索引：`1,2,3,4,8,9,10,11,16,18`。所有 11 条保留轨在统一轨号后逐块相同，顺序未变，包括动态位置/scale、重复时间点的纹理键和 self_modulate；库 UID、动画名 `fire_done`、长度 0.75 s、step 0.083333 均保留。

| 节点 | 删除的属性 | 所有键的恒值 / 场景默认值 |
|---|---|---|
| `Anim_flame` | position、rotation、scale、skew | `(0,0)`、0、`(1,1)`、0 |
| `Anim_done` | position、rotation、scale、skew | `(0,0)`、0、`(1,1)`、0 |
| `Layer1` | rotation、skew | 0、0 |

这些都是连续 value 轨，每条 10 个相同键；场景中对应节点没有自定义脚本。根、Body 的位置与 scale 以及 Layer1 的动态局部变换不在删除范围。没有方法轨、碰撞轨、RESET 或其他动画需要这些属性参与切换。

已独立核对当前使用路径：普通火豌豆命中特效在实例自己的 AnimationPlayer 播放，完成后回收；基类只变更效果根的 reparent、世界位置/z；贯穿分支先克隆未播放效果再各自激活；灼烧分支实例化后在完成时重播、抑制仅控制根可见；图鉴通过正式 `_copy_branch` 拷贝初值、筛选视觉库，再 seek。当前所审计消费者没有写入上述被删局部属性。材质变体等专项仍应以协调者审计和运行结果为准。

删除恒定轨不等于任意情形下恒等：若未来代码写这些精灵的 rotation、skew 等，原动画会把它们写回默认值，而候选不会。因此本结论绑定当前所有权，不应推广为“所有恒定轨都可删”。当前没有发现要求保留这些写回的调用者，故没有据此提出多余补偿代码。

原资源 SHA 为 `b975f193ab91faca554f4b5234e8e047b7f544917e19e8caa9b23696fac0dc2e`；未改场景 SHA 为 `fc0cb07a35068648a865d7c04cde600287d5e7ec997d85519777b86b4d6bf659`。专项覆盖范围与旧工具局限见 `fire_impact_constant_transforms/validation_contract.md`。本文不以静态比较代替未在本文复核的运行证据。

## 参考依据

以下官方源码通过 GitHub 连接器读取，版本均为 `4.7.2-stable`。GLES3 结论不外推其他后端。

1. [CanvasItem 变换缓存、queue_redraw 及绘制入口](https://github.com/godotengine/godot/blob/4.7.2-stable/scene/main/canvas_item.cpp)，blob `d731e2e0993bc8512a12ad0aa68bf73e933b51be`。
2. [SceneTree 普通/物理处理](https://github.com/godotengine/godot/blob/4.7.2-stable/scene/main/scene_tree.cpp)，blob `dd92f0f498c9345acdf0d19ce2f57ac9cc217d29`；[主循环消息队列与绘制顺序](https://github.com/godotengine/godot/blob/4.7.2-stable/main/main.cpp)，blob `2fc62fdc54303e51951a69317055aa2982f3f945`。
3. [Canvas primitive/polygon 参数和创建](https://github.com/godotengine/godot/blob/4.7.2-stable/servers/rendering/renderer_canvas_cull.cpp)，blob `9a0c442d8fc9ec500ade6520c758ec39315eda2f`。
4. [GLES3 命令批处理、四点拆分、颜色 half 打包及 polygon 缓冲生命周期](https://github.com/godotengine/godot/blob/4.7.2-stable/drivers/gles3/rasterizer_canvas_gles3.cpp)，blob `3b570522c95561f7f8186fad781894265adae3bb`。
5. [Canvas shader 的 primitive 颜色解包](https://github.com/godotengine/godot/blob/4.7.2-stable/drivers/gles3/shaders/canvas.glsl)，blob `37d851a3c00336b254b17d3c41b9e84539ce5ef4`。
6. `hit_context/native_getter_audit.json` 记录同版原生 getter 函数、内容 SHA 与源码位置；本次还对正式 GDScript 的成员与方法逐项阅读。

本审查仅提出源码和已提供证据能支持的结论。它不取代最终组合的性能判定、窄事件验证或正式合入决定。
