# 原生栈归因总审计：v5主结果与v4复核

**四轮原生栈指向多个并列的主线程工作来源：画布/驱动提交、动画更新、其他脚本处理，以及重绘和物理查询回调。原生physics step祖先命中不到1%，不能据此排除其他物理相关工作。** v5排除了v4中的周期性长观察空窗；两轮主要调用链仍共同出现。

本文件仅合并已有证据，没有启动Godot、追加benchmark或修改项目/引擎源码。同名JSON保存核心对照、规则与质量指标，并以文件名和SHA指向v4/v5详稿；详稿保留逐族sample index、全部主要交集、外部叶子代表栈和输入哈希。

## 1. 身份、窗口和比例的含义

四轮均已重新计算诊断EXE的SHA-256，并与各自command.json、symbolized summary一致；native_stacks和symbol_map的哈希也逐一吻合。实际引擎SHA：

`b473f5a49e6058bdf0da055eb1277fa1ca7fdc197e97f64dfffbc83cb9fe222a`

地址解析使用已有lookup_rva：叶子RIP不调整，非叶子返回PC在采样器中减一，此处不重复减一。每轮相对RVA与PE首选ImageBase+RVA各抽查10个地址，10/10都成功解析并匹配。

统一选窗为 `检测begin+50ms ≤ context_perf_ns < 检测end−50ms`。下面的百分比分母是选中样本数。它是未按时间加权的墙钟栈命中份额，包含等待；不等于CPU独占百分比、帧耗时份额，也不能乘上官方帧时换算毫秒。

| 质量指标 | v4 fixed01 | v4 free01 | v5 fixed02 | v5 free02 |
|---|---:|---:|---:|---:|
| 全部/选中样本 | 784/778 | 999/993 | 984/977 | 1141/1134 |
| 已解析引擎帧/引擎帧 | 15068/15068 | 19293/19293 | 18606/18606 | 22089/22089 |
| zero_return/时间预算截断 | 755/23 | 975/18 | 952/25 | 1092/42 |
| 上下文间隔P50/P99 ms | 6.392/12.686 | 6.429/11.077 | 6.163/10.752 | 6.611/11.038 |
| 最大上下文间隔 ms | 228.612 | 212.286 | 13.048 | 12.022 |
| >100ms上下文间隔数 | 5 | 6 | 0 | 0 |
| 裁窗后未观察到的头部 ms | 321.628 | 342.190 | 176.737 | 202.260 |
| 选窗暂停往返总计 ms | 53.740 | 72.349 | 66.917 | 93.253 |
| 选窗暂停往返最大 ms | 0.5030 | 0.4072 | 0.4394 | 0.4139 |

四轮选窗均无记录到的回调读取、上下文捕获或恢复错误，无未知模块帧，也没有快照容量截断标记。100%解析仅指引擎帧；外部DLL内部地址仍未命名。v5的25/42次时间预算终止仍是部分调用链，不能把缺失祖先当成不存在。

## 2. 函数族主次：跨两轮、两模式复核

同一族内部采用union：一条栈即使命中多个同族方法，也只计一次。表行可重叠。动画只按明确的process/blend/graph/interpolate方法归组；不因看到Object::set或Variant就推定属于动画。场景变换族包含Node2D变换写入、CanvasItem通知/全局变换读取及相关RenderingServer通知，不包含所有矩阵运算。

| 函数族/集合 | v4 fixed01 | v4 free01 | v5 fixed02 | v5 free02 |
|---|---:|---:|---:|---:|
| 渲染提交链（含它调用到的驱动） | 234 / 30.08% | 255 / 25.68% | 294 / 30.09% | 284 / 25.04% |
| 画布裁剪/树遍历 | 42 / 5.40% | 58 / 5.84% | 55 / 5.63% | 45 / 3.97% |
| GLES3画布记录/提交 | 164 / 21.08% | 175 / 17.62% | 215 / 22.01% | 200 / 17.64% |
| 动画更新整体 | 185 / 23.78% | 214 / 21.55% | 238 / 24.36% | 210 / 18.52% |
| 动画_blend_apply写回 | 83 / 10.67% | 107 / 10.78% | 126 / 12.90% | 98 / 8.64% |
| 场景变换读写/通知并集 | 54 / 6.94% | 90 / 9.06% | 82 / 8.39% | 97 / 8.55% |
| 动画 ∩ 场景变换 | 22 / 2.83% | 40 / 4.03% | 45 / 4.61% | 38 / 3.35% |
| 动画 ∪ 场景变换 | 217 / 27.89% | 264 / 26.59% | 275 / 28.15% | 269 / 23.72% |
| CanvasItem重绘回调 | 84 / 10.80% | 128 / 12.89% | 108 / 11.05% | 159 / 14.02% |
| 其中：清空旧命令 | 28 / 3.60% | 45 / 4.53% | 35 / 3.58% | 52 / 4.59% |
| 其中：脚本_draw调用链 | 54 / 6.94% | 78 / 7.85% | 71 / 7.27% | 105 / 9.26% |
| 其中：其余回调部分 | 2 / 0.26% | 5 / 0.50% | 2 / 0.20% | 2 / 0.18% |
| 渲染提交 ∪ 重绘回调 | 318 / 40.87% | 383 / 38.57% | 402 / 41.15% | 443 / 39.07% |
| physics flush_queries/call_queries族 | 72 / 9.25% | 94 / 9.47% | 88 / 9.01% | 102 / 8.99% |
| physics step入口/步骤链 | 5 / 0.64% | 5 / 0.50% | 6 / 0.61% | 8 / 0.71% |
| 任意GDScript调用链 | 275 / 35.35% | 379 / 38.17% | 328 / 33.57% | 482 / 42.50% |
| 剔除专门路径后的其他脚本处理 | 149 / 19.15% | 210 / 21.15% | 176 / 18.01% | 280 / 24.69% |

v5 fixed中，渲染30.09%、动画24.36%、其他脚本18.01%构成前三个大路径；free中为渲染25.04%、其他脚本24.69%、动画18.52%。因此动画在两种模式都重要，但不是可以独自解释全部余量的唯一原因。free模式的排序和比例还受到每呈现周期物理步密度及事件组合影响。

动画写回占动画样本约45%–53%；四轮所有观察到的“动画∩场景变换”样本也都位于_blend_apply作用域。v5 fixed/free分别有45/38个这种交集样本。这个交集支持把变换传播作为动画写回的一部分调查，但不允许把整个动画族都等同于节点变换。

### v5明确的并集、交集与差集

| A / B | fixed交集/并集 | free交集/并集 |
|---|---:|---:|
| `animation_update` / `scene_transform_any` | 45/275 | 38/269 |
| `animation_writeback` / `scene_transform_any` | 45/163 | 38/157 |
| `rendering_submission_path` / `redraw_callback` | 0/402 | 0/443 |
| `canvas_cull` / `canvas_submit` | 0/270 | 0/245 |
| `redraw_clear` / `redraw_script_draw` | 0/106 | 0/157 |
| `redraw_clear` / `polygon_free` | 31/35 | 46/52 |
| `redraw_script_draw` / `polygon_create` | 42/71 | 56/105 |
| `script_dispatch` / `physics_flush_queries` | 78/338 | 92/492 |
| `script_dispatch` / `redraw_callback` | 71/365 | 105/536 |

other_script_processing = script_dispatch − (physics flush/query族 ∪ physics step ∪ redraw ∪ animation ∪ rendering)。它仍包含脚本同步调用的原生工作。v5 fixed的176个剩余脚本样本中，79个有_process祖先、80个有_physics_process祖先；free的280个中分别111/129个。不要把整个GDScript调用链份额与这些子路径相加。

physics flush/query族包含其触发的Area2D通知、信号与脚本处理；不是纯物理数学。step样本少，只说明该已观察祖先链稀少，不覆盖其他阶段的shape脏更新、碰撞对象变换或查询回调。

### 声明顺序的互斥展示

为展示样本覆盖，按首个匹配组分配：physics flush/query → physics step → redraw → animation → rendering → other script → 其他。它是人为的归组顺序，不是CPU独占时间分解。

| 首个匹配组 | v5 fixed | v5 free |
|---|---:|---:|
| `physics_flush_queries` | 88 / 9.01% | 102 / 8.99% |
| `physics_step` | 6 / 0.61% | 8 / 0.71% |
| `redraw_callback` | 108 / 11.05% | 159 / 14.02% |
| `animation_update` | 238 / 24.36% | 210 / 18.52% |
| `rendering_submission_path` | 294 / 30.09% | 284 / 25.04% |
| `other_script_processing` | 176 / 18.01% | 280 / 24.69% |
| `other_or_unclassified` | 67 / 6.86% | 91 / 8.02% |

## 3. 重绘的清空与_draw不能混为一项

redraw_clear是重绘回调与canvas_item_clear/Item::clear的交集；redraw_script_draw是回调与_gdvirtual__draw_call的交集。四轮这两组没有交集，旧命令清空稳定占重绘样本约32%–35%。v5 fixed为35/108，free为52/159。

这解释了为何只包裹脚本_draw正文会遗漏一部分重绘路径。v5清空样本中31/35、46/52还命中free_polygon；脚本_draw中的42/71、56/105命中polygon创建。它们是重建旧/新绘制命令资源的直接调用链证据，不是由重绘次数推算的耗时。

v5在nvoglv64叶子下，fixed有27个样本属于重绘清空、26个属于脚本_draw；free分别37/40个。这些驱动调用发生在重绘阶段，不能把全部驱动叶子简单算到最终render提交，也不能把驱动内部未知成本说成GPU活跃时间。

## 4. ntdll与NVIDIA叶子的已知祖先

这里只命名已解析的引擎祖先。ntdll/nvoglv64内部函数保留RVA；驱动内部可能在处理命令、分配或同步，现有数据不能拆开CPU活动与等待。

| v5外部叶子与路径属性 | fixed | free |
|---|---:|---:|
| **ntdll.dll叶子总数 / 全样本比例** | **121 / 12.38%** | **122 / 10.76%** |
| ntdll.dll：首个引擎帧前有NVIDIA模块 | 72 | 68 |
| ntdll.dll：有Memory API或memdelete内存/对象释放祖先 | 35 | 41 |
| ntdll.dll：有已命名同步/worker completion作用域 | 9 | 8 |
| ntdll.dll：有已命名unlock祖先 | 2 | 4 |
| ntdll.dll：∩渲染提交链 | 64 | 59 |
| ntdll.dll：∩重绘清空 | 1 | 2 |
| ntdll.dll：∩脚本_draw | 17 | 14 |
| **nvoglv64.dll叶子总数 / 全样本比例** | **164 / 16.79%** | **185 / 16.31%** |
| nvoglv64.dll：首个引擎帧前有NVIDIA模块 | 164 | 185 |
| nvoglv64.dll：有Memory API或memdelete内存/对象释放祖先 | 1 | 3 |
| nvoglv64.dll：有已命名同步/worker completion作用域 | 0 | 0 |
| nvoglv64.dll：有已命名unlock祖先 | 0 | 0 |
| nvoglv64.dll：∩渲染提交链 | 108 | 107 |
| nvoglv64.dll：∩重绘清空 | 27 | 37 |
| nvoglv64.dll：∩脚本_draw | 26 | 40 |

这些属性行可以重叠。JSON另保留明确顺序的DLL内部互斥分组：NVIDIA前缀 → 内存/对象释放作用域 → 同步/完成作用域 → unlock → 其余。

在ntdll叶子中，v5 fixed/free的72/121、68/122先经过NVIDIA驱动；35/41个有Memory分配/重分配/释放或memdelete对象释放祖先。其余只有少量可见的同步/完成范围或未知路径，不能把ntdll高占比整体叫作锁等待。

`engine_heap_api`是本报告沿用的键名，定义明确包含memdelete；对象析构范围可能做其他工作，因此不是纯allocator桶。同样，WorkerThreadPool::wait_for_group_task_completion的祖先命中可以处于完成处理、解锁或等待，不能从函数名断言当时已阻塞。

### 可回到原始sample index的代表链

- **v5 fixed，sample 72，ntdll.dll叶子**：最近引擎祖先依次为 `void* Memory::alloc_static<false> → CowData<unsigned char>::_alloc_exact → Error CowData<unsigned char>::resize<false> → Vector<unsigned char>::resize → RasterizerCanvasGLES3::request_polygon`。完整外部RVA前缀及文件/行保存在JSON的external_leaf_audit.examples。
- **v5 fixed，sample 18，nvoglv64.dll叶子**：最近引擎祖先依次为 `RasterizerCanvasGLES3::free_polygon → RendererCanvasRender::Item::clear → RendererCanvasCull::canvas_item_clear → CanvasItem::_redraw_callback → CallQueue::_call_function`。完整外部RVA前缀及文件/行保存在JSON的external_leaf_audit.examples。
- **v5 fixed，sample 65，nvoglv64.dll叶子**：最近引擎祖先依次为 `GLES3::Utilities::buffer_free_data → RasterizerCanvasGLES3::free_polygon → RendererCanvasRender::Item::clear → RendererCanvasCull::canvas_item_clear → CanvasItem::_redraw_callback`。完整外部RVA前缀及文件/行保存在JSON的external_leaf_audit.examples。
- **v5 fixed，sample 2，nvoglv64.dll叶子**：最近引擎祖先依次为 `RasterizerCanvasGLES3::request_polygon → RendererCanvasRender::Polygon::create → RendererCanvasCull::canvas_item_add_polygon → RenderingServerDefault::canvas_item_add_polygon → CanvasItem::draw_polygon`。完整外部RVA前缀及文件/行保存在JSON的external_leaf_audit.examples。
- **v5 free，sample 8，ntdll.dll叶子**：最近引擎祖先依次为 `void* Memory::alloc_static<false> → CowData<Variant>::_alloc_exact → Error CowData<Variant>::resize<true> → Vector<Variant>::resize → Callable::bindp`。完整外部RVA前缀及文件/行保存在JSON的external_leaf_audit.examples。
- **v5 free，sample 26，nvoglv64.dll叶子**：最近引擎祖先依次为 `RasterizerCanvasGLES3::free_polygon → RendererCanvasRender::Item::clear → RendererCanvasCull::canvas_item_clear → CanvasItem::_redraw_callback → CallQueue::_call_function`。完整外部RVA前缀及文件/行保存在JSON的external_leaf_audit.examples。
- **v5 free，sample 76，nvoglv64.dll叶子**：最近引擎祖先依次为 `GLES3::Utilities::buffer_free_data → RasterizerCanvasGLES3::free_polygon → RendererCanvasRender::Item::clear → RendererCanvasCull::canvas_item_clear → CanvasItem::_redraw_callback`。完整外部RVA前缀及文件/行保存在JSON的external_leaf_audit.examples。
- **v5 free，sample 23，nvoglv64.dll叶子**：最近引擎祖先依次为 `RasterizerCanvasGLES3::request_polygon → RendererCanvasRender::Polygon::create → RendererCanvasCull::canvas_item_add_polygon → RenderingServerDefault::canvas_item_add_polygon → CanvasItem::draw_polygon`。完整外部RVA前缀及文件/行保存在JSON的external_leaf_audit.examples。

## 5. v4→v5修正了观察间隔，未建立性能收益

v4中，fixed/free首个sample调用总耗时190.60/204.76ms，但实际unwind仅3.15/4.68ms，暂停往返0.117/0.075ms。长时间主要位于request→suspend_request（187.29/199.98ms）。该代码段包含周期模块/线程刷新，与每秒出现的长间隔一致；没有独立refresh计时器，所以不能排除其中的调度因素。

v5将刷新周期改为60秒，并在DENSE_READY先采样一次。预热sample0在检测begin之前1.57/2.10秒，正确被排除。正式窗相邻上下文没有>20ms间隔，最大13.05/12.02ms；因此v4的周期性200ms盲区已消失。

仍需保留两个限制：v5首个正式上下文距裁窗起点176.74/202.26ms，50ms裁边并未覆盖这个头部空档；完整sample包含恢复后2–3ms量级的展开和采样进程工作，会改变调度。v5选窗暂停往返合计66.92/93.25ms，不等于程序净减速。两组最大暂停仅0.4394/0.4139ms。v4 free的2.0902ms最大往返位于裁窗之外，应与选窗统计分开。

零读取错误与高解析率提高了地址证据的可用性，但不让样本变成均匀、独立或调度器确认的on-CPU事件。没有使用采样间隔给某个函数补权重；不能把一条栈当作整个长间隔内持续执行的函数。

## 6. 官方与自编译构建、环境和源码边界

四轮使用同一个诊断二进制：4.7.2标签基础的LLVM-MinGW、O2、DWARF4、无LTO editor；D3D12/ANGLE/AccessKit/WinRT关闭、Vulkan保留，另含xatlas所需stdlib声明兼容性补丁。它与官方发布构建的编译器、库、链接及组件条件不同。

在已有v4数据中，custom control fixed的报告P50为22.363ms，官方三轮为24.876/24.629/24.627ms；custom control free为24.202ms，官方三轮为31.426/31.803/31.650ms。它们描述这批运行的速度差异，不能据此把原生份额套回官方约25/32ms，也不能从单次sample/control差值估计采样开销。free的轨迹、帧数和物理步密度已经不同。

v5 fixed02可用RAM约5.2GB，free02约3.9–4.1GB。采集后观察到额外官方Godot进程接近一个核心，以及BCUT/livehime/Defender活动；该Godot随即退出，没取得创建时间。因此不能证明其与哪一轮采集重叠，也不能把02当作受控的编译收益或采样开销A/B。

工作仓库之后推进到b585c8，而被测快照保持58670f11。操作方核对两次并行提交涉及三线射手19的平衡与测试，不在本次植物2/29/38/23组合中。这里的归因对应锁定快照，不声称验证新HEAD全部行为。

## 7. 证据能支持的调查顺序

1. 并列检查画布/驱动提交与动画/属性写回：两轮均稳定出现；动画的变换交集只是其一部分。
2. 结合脚本正文计时检查redraw整体生命周期，尤其旧命令清空→free_polygon/驱动释放和新命令创建。只看_draw正文会遗漏约三分之一重绘样本范围。
3. 将物理查询回调及普通_process/_physics_process脚本与原生step分开；当前数据不支持把solver视为主要余量。
4. 优化收益仍由官方构建上的明确干预验证；这组栈用于定位工作链，不给出可以相加的CPU毫秒预算。

复现脚本：`analyze_native_attribution.py`产生各代详稿，`merge_native_attribution.py`仅合并已有JSON并校验membership、互斥分组总数及关键交集。
