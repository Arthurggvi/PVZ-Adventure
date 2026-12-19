# 原生栈归因审计 — v4

本报告只重新分析已完成的采样、符号映射及相邻验收记录。所有百分比是所选样本的命中份额，包含等待；不是CPU独占时间，也不按相邻采样间隔进行时长加权。

## 可核查范围

每轮均重新计算实际诊断EXE SHA-256，并与command.json及符号summary一致；原始栈和symbol_map的SHA也与summary一致。RVA使用已有lookup_rva，非叶子返回地址不再减一。两个输入均按 context_perf_ns ∈ [检测begin+50ms, 检测end−50ms) 选择。

诊断EXE SHA-256：`b473f5a49e6058bdf0da055eb1277fa1ca7fdc197e97f64dfffbc83cb9fe222a`。

| 质量指标 | fixed | free |
|---|---:|---:|
| 全部/选中样本 | 784 / 778 | 999 / 993 |
| 名义裁窗秒数 | 6.338714 | 7.900426 |
| 已解析引擎帧/引擎帧 | 15068 / 15068 | 19293 / 19293 |
| zero_return / 时间预算截断 | 755 / 23 | 975 / 18 |
| 首个上下文距裁窗起点 ms | 321.628 | 342.190 |
| 上下文间隔 p50 / p99 / max ms | 6.392 / 12.686 / 228.612 | 6.429 / 11.077 / 212.286 |
| 选窗暂停往返 sum / p99 / max ms | 53.740 / 0.367 / 0.503 | 72.349 / 0.191 / 0.407 |
| 全部样本暂停往返最大 ms | 0.503 | 2.090 |

所有映射帧均逐帧校验地址位于相应模块、RVA=PC−模块加载基址。引擎帧100%有函数名，并不意味着ntdll/NVIDIA等外部DLL内部函数已解析。zero_return也是展开终止状态，不是对优化掉的尾调用、inline运行时帧或全部时间覆盖的证明。

## 函数族的并集与交集

表中每行是对应函数名集合或集合表达式的一次union命中；一条栈同族内只计一次。不同表行可重叠。完整正则、匹配到的函数名、逐族样本index和所有主要族两两交集/并集均在JSON。

| 路径/集合 | fixed 样本/比例 | free 样本/比例 |
|---|---:|---:|
| RenderingServerDefault::_draw（严格祖先） | 234 / 30.08% | 255 / 25.68% |
| 画布/视口渲染提交链（包含驱动调用） | 234 / 30.08% | 255 / 25.68% |
| 画布树渲染入口 | 209 / 26.86% | 237 / 23.87% |
| 画布裁剪/遍历 | 42 / 5.40% | 58 / 5.84% |
| GLES3画布记录/批次提交 | 164 / 21.08% | 175 / 17.62% |
| AnimationMixer::_process_animation（严格祖先） | 185 / 23.78% | 214 / 21.55% |
| 动画更新函数族 | 185 / 23.78% | 214 / 21.55% |
| 动画_blend_apply写回 | 83 / 10.67% | 107 / 10.78% |
| 场景变换写入/通知 | 51 / 6.56% | 86 / 8.66% |
| 场景全局变换读取 | 4 / 0.51% | 14 / 1.41% |
| 场景变换读取、写入与通知并集 | 54 / 6.94% | 90 / 9.06% |
| 动画 ∩ 场景变换 | 22 / 2.83% | 40 / 4.03% |
| 动画写回 ∩ 场景变换 | 22 / 2.83% | 40 / 4.03% |
| 动画 ∪ 场景变换 | 217 / 27.89% | 264 / 26.59% |
| CanvasItem重绘回调 | 84 / 10.80% | 128 / 12.89% |
| 重绘回调内清空旧命令 | 28 / 3.60% | 45 / 4.53% |
| 重绘回调内脚本_draw路径 | 54 / 6.94% | 78 / 7.85% |
| 重绘回调其余已观察部分 | 2 / 0.26% | 5 / 0.50% |
| 渲染提交链 ∪ 重绘回调 | 318 / 40.87% | 383 / 38.57% |
| 2D查询通知/回调刷新 | 72 / 9.25% | 94 / 9.47% |
| 2D step入口/求解步骤链 | 5 / 0.64% | 5 / 0.50% |
| 任意GDScript调用链 | 275 / 35.35% | 379 / 38.17% |
| 剔除上述专门路径后的其他脚本调用链 | 149 / 19.15% | 210 / 21.15% |
| 其他脚本链 ∩ _process | 71 / 9.13% | 75 / 7.55% |
| 其他脚本链 ∩ _physics_process | 65 / 8.35% | 110 / 11.08% |
| 已命名引擎分配/释放API | 54 / 6.94% | 76 / 7.65% |
| 已命名引擎等待/加锁链 | 5 / 0.64% | 5 / 0.50% |
| 已命名引擎解锁链 | 4 / 0.51% | 1 / 0.10% |

动画更新族以_process_animation、blend阶段、AnimationNode处理/混合和轨道插值等命名工作为条件；不因泛用Object::set或Variant操作就猜它属于动画。变换族单独记录场景读写/通知，不把全部矩阵数学都算进去。画布提交族包含它调用到的驱动与同步路径，不能改称活跃CPU绘制时间。

redraw_clear = redraw_callback ∩ canvas_item_clear/Item::clear；redraw_script_draw = redraw_callback ∩ _gdvirtual__draw_call；其余回调样本为差集。脚本_draw包含同步的原生命令/多边形构建；旧命令清空可能进入GPU驱动资源释放。

physics_step的低份额只描述该祖先链；不覆盖所有碰撞对象变换、脏shape更新或其他路径。flush_queries包含其触发的脚本/信号处理，不能称为物理解算器独占。

### 明确顺序的互斥样本分组

只为展示覆盖，每条栈分配给首个匹配组：physics_flush_queries → physics_step → redraw_callback → animation_update → rendering_submission_path → other_script_processing → 其余。这个人为分配不会产生CPU独占耗时。

| 首个匹配组 | fixed | free |
|---|---:|---:|
| 2D查询通知/回调刷新 | 72 / 9.25% | 94 / 9.47% |
| 2D step入口/求解步骤链 | 5 / 0.64% | 5 / 0.50% |
| CanvasItem重绘回调 | 84 / 10.80% | 128 / 12.89% |
| 动画更新函数族 | 185 / 23.78% | 214 / 21.55% |
| 画布/视口渲染提交链（包含驱动调用） | 234 / 30.08% | 255 / 25.68% |
| 剔除上述专门路径后的其他脚本调用链 | 149 / 19.15% | 210 / 21.15% |
| other_or_unclassified | 49 / 6.30% | 87 / 8.76% |

## 外部DLL叶子：沿已知引擎祖先归因

外部RVA保留原名，不给ntdll或nvoglv64内部地址编造函数名。属性可重叠；另外提供顺序分组：首个引擎帧前的NVIDIA模块 → 已命名引擎heap API → 已命名等待/加锁 → 已命名解锁 → 其余。NVIDIA路径内可能分配、同步或执行CPU工作，仅凭这些栈不能拆开。

### ntdll.dll

| 分类/属性 | fixed | free |
|---|---:|---:|
| 叶子总数 / 全样本比例 | 107 / 13.75% | 113 / 11.38% |
| nvidia_driver_prefix（DLL叶子内部比例） | 59 / 55.14% | 65 / 57.52% |
| named_engine_heap_api（DLL叶子内部比例） | 32 / 29.91% | 39 / 34.51% |
| named_engine_wait_or_lock（DLL叶子内部比例） | 4 / 3.74% | 4 / 3.54% |
| named_engine_unlock（DLL叶子内部比例） | 2 / 1.87% | 1 / 0.88% |
| other_or_unknown（DLL叶子内部比例） | 10 / 9.35% | 4 / 3.54% |
| ∩ 画布/视口渲染提交链（包含驱动调用） | 56 | 58 |
| ∩ 重绘回调内清空旧命令 | 1 | 3 |
| ∩ 重绘回调内脚本_draw路径 | 11 | 14 |
| ∩ 原生polygon创建 | 7 | 12 |
| ∩ 原生polygon释放 | 1 | 3 |
| ∩ 2D step入口/求解步骤链 | 4 | 3 |

最近的已解析引擎符号（绝对数量；下表行在每列互斥）：

| 最近引擎符号 | fixed | free |
|---|---:|---:|
| `RasterizerCanvasGLES3::_render_batch(RendererCanvasRender::Light*, unsigned int, RenderingServerTypes::RenderInfo*)` | 38 | 47 |
| `void* Memory::alloc_static<false>(unsigned long long, bool)` | 26 | 28 |
| `RasterizerCanvasGLES3::_enable_attributes(unsigned int, bool, unsigned int)` | 11 | 4 |
| `GLES3::Utilities::buffer_allocate_data(unsigned int, unsigned int, unsigned int, void const*, unsigned int, String)` | 3 | 4 |
| `RendererViewport::draw_viewports(bool)` | 2 | 3 |
| `Memory::realloc_static(void*, unsigned long long, bool)` | 1 | 4 |
| `mingw_stdthread::recursive_mutex::lock()` | 1 | 3 |
| `RasterizerCanvasGLES3::request_polygon(Vector<int> const&, Vector<Vector2> const&, Vector<Color> const&, Vector<...` | 1 | 3 |
| `mingw_stdthread::vista::condition_variable::wait_unique(mingw_stdthread::windows7::mutex*, unsigned long)` | 2 | 2 |
| `mingw_stdthread::recursive_mutex::unlock()` | 2 | 1 |
| `RasterizerCanvasGLES3::_bind_canvas_texture(RID, RenderingServerEnums::CanvasItemTextureFilter, RenderingServerE...` | 2 | 1 |
| `GLES3::Texture::gl_set_repeat(RenderingServerEnums::CanvasItemTextureRepeat)` | 0 | 2 |
### nvoglv64.dll

| 分类/属性 | fixed | free |
|---|---:|---:|
| 叶子总数 / 全样本比例 | 107 / 13.75% | 158 / 15.91% |
| nvidia_driver_prefix（DLL叶子内部比例） | 107 / 100.00% | 158 / 100.00% |
| named_engine_heap_api（DLL叶子内部比例） | 0 / 0.00% | 0 / 0.00% |
| named_engine_wait_or_lock（DLL叶子内部比例） | 0 / 0.00% | 0 / 0.00% |
| named_engine_unlock（DLL叶子内部比例） | 0 / 0.00% | 0 / 0.00% |
| other_or_unknown（DLL叶子内部比例） | 0 / 0.00% | 0 / 0.00% |
| ∩ 画布/视口渲染提交链（包含驱动调用） | 62 | 88 |
| ∩ 重绘回调内清空旧命令 | 19 | 36 |
| ∩ 重绘回调内脚本_draw路径 | 21 | 33 |
| ∩ 原生polygon创建 | 21 | 33 |
| ∩ 原生polygon释放 | 19 | 36 |
| ∩ 2D step入口/求解步骤链 | 0 | 0 |

最近的已解析引擎符号（绝对数量；下表行在每列互斥）：

| 最近引擎符号 | fixed | free |
|---|---:|---:|
| `RasterizerCanvasGLES3::_render_batch(RendererCanvasRender::Light*, unsigned int, RenderingServerTypes::RenderInfo*)` | 34 | 54 |
| `RasterizerCanvasGLES3::request_polygon(Vector<int> const&, Vector<Vector2> const&, Vector<Color> const&, Vector<...` | 14 | 19 |
| `RasterizerCanvasGLES3::free_polygon(unsigned long long)` | 11 | 19 |
| `ShaderGLES3::_version_bind_shader(RID, int, unsigned long long)` | 12 | 13 |
| `GLES3::Utilities::buffer_free_data(unsigned int)` | 8 | 17 |
| `GLES3::Utilities::buffer_allocate_data(unsigned int, unsigned int, unsigned int, void const*, unsigned int, String)` | 7 | 15 |
| `RasterizerCanvasGLES3::_enable_attributes(unsigned int, bool, unsigned int)` | 5 | 10 |
| `RendererViewport::draw_viewports(bool)` | 3 | 5 |
| `RasterizerCanvasGLES3::canvas_begin(RID, bool, bool)` | 1 | 4 |
| `NO_ENGINE_ANCESTOR_OBSERVED` | 5 | 0 |
| `RasterizerCanvasGLES3::canvas_render_items(RID, RendererCanvasRender::Item*, Color const&, RendererCanvasRender:...` | 2 | 2 |
| `GLES3::Texture::gl_set_repeat(RenderingServerEnums::CanvasItemTextureRepeat)` | 1 | 0 |

JSON保存每类代表栈的sample index、外部前缀、全部已解析引擎祖先及最近调用点文件/行，能回到原始记录复查。例如request_polygon与free_polygon分别证实新命令构建、旧命令清理也会进入驱动，不能把全部驱动叶子份额只归到最终render或GPU活跃时间。

## 时序扰动与取样盲区

- **fixed**：选窗首个sample index=0，总调用190.603 ms，其中request→suspend_request 187.294 ms、暂停往返0.117 ms、实际unwind 3.154 ms。选窗内有5个>100ms上下文间隔；完整sample调用时间合计3.181 s，暂停往返合计53.740 ms。
- **free**：选窗首个sample index=0，总调用204.765 ms，其中request→suspend_request 199.983 ms、暂停往返0.075 ms、实际unwind 4.676 ms。选窗内有6个>100ms上下文间隔；完整sample调用时间合计3.918 s，暂停往返合计72.349 ms。

request→suspend_request的长延迟是测量事实；该区间包含代码中的模块/线程刷新，因此与周期刷新一致，但没有专门的refresh计时器，不能排除调度因素。不能把约200ms sample延迟写成200ms目标暂停或200ms栈展开。选窗起点到首个上下文之间的空档也不会因裁50ms自动消失。

样本是非均匀、相关的离散观察。暂停往返总和不是程序净减速；恢复后展开与采样进程运行还会带来调度/缓存影响。线程CPU计数另外采用status.cpu_window；它是未裁边的marker窗，既不是整个sampler生命周期，也不是精确裁窗CPU时间。

## 构建与运行口径

本轮诊断是相同4.7.2源码基础的LLVM-MinGW O2、DWARF4、无LTO编辑器构建；D3D12/ANGLE/AccessKit/WinRT关闭、Vulkan保留。构建还包含为xatlas编译补充stdlib声明的兼容性改动。它与官方发布二进制、编译器/库/链接选项不同，不能把这里的份额直接乘到官方帧耗时。

下表用各报告内部的 begin/end tick 与frame差计算描述性的marker均值；原始报告p50/P95另列。free的运行轨迹和每帧物理步密度不同，不能当严格相同工作量A/B；固定组的trace哈希可直接核查。

| 运行 | marker均值 ms/帧 | 报告p50/P95 ms | 物理步/帧 | trace前12位 |
|---|---:|---:|---:|---|
| timer_fixed01 | 24.955 | 24.876 / 28.365 | 1.000 | `4e0ef35898f4` |
| timer_fixed02 | 24.736 | 24.629 / 28.023 | 1.000 | `4e0ef35898f4` |
| timer_fixed03 | 24.789 | 24.627 / 28.204 | 1.000 | `4e0ef35898f4` |
| timer_free01 | 31.170 | 31.426 / 36.459 | 1.872 | `5809660d5fbf` |
| timer_free02 | 31.561 | 31.803 / 37.002 | 1.894 | `6ef8904115ed` |
| timer_free03 | 31.374 | 31.650 / 36.975 | 1.882 | `ff647e38da86` |
| symbol_control_fixed01 | 22.400 | 22.363 / 25.790 | 1.000 | `4e0ef35898f4` |
| symbol_control_fixed02 | 21.151 | 21.000 / 24.043 | 1.000 | `4e0ef35898f4` |
| symbol_control_free01 | 24.493 | 24.202 / 31.271 | 1.468 | `950419907ec9` |
| symbol_control_free02 | 28.872 | 29.370 / 35.202 | 1.730 | `17e5ce8fe690` |
| symbol_sample_fixed01 | 21.406 | 21.367 / 24.703 | 1.000 | `4e0ef35898f4` |
| symbol_sample_fixed02 | 21.660 | 21.638 / 25.174 | 1.000 | `4e0ef35898f4` |
| symbol_sample_free01 | 26.587 | 26.883 / 32.531 | 1.591 | `cf5e99a2e05f` |
| symbol_sample_free02 | 31.304 | 31.687 / 38.098 | 1.879 | `b4bdffd90dfd` |

单次custom control与sample之间的差值不是采样开销的可靠估计；顺序、缓存和自由模式的工作组成都可能变化。共同比例/调用链用于筛选原生工作方向，再与官方构建的定量阶段计时及干预实测交叉验证。

## 重现

分析脚本：`analyze_native_attribution.py`。JSON包含完整定义、交集、样本membership、输入哈希和代表栈，未重跑引擎，也未修改游戏或引擎源文件。
