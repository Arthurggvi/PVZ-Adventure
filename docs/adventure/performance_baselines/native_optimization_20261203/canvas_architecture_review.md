# 共享 Canvas 优化独立源码审查

日期：2026-12-03。范围：Godot 4.7.2、Compatibility/GLES3；仅源码审查，未运行 Godot 或测试。

## 建议与候选复核

本轮优先采用每个共享视觉层一个局部提交子节点，合并物理阶段的主动重绘请求。保留 `_emit` / `trigger` 中的数据修改、容量淘汰、种子、坐标转换，以及 owner 原 `_process` 的寿命更新顺序。普通阶段事件仍立即请求重绘；辅助节点使用 ALWAYS，在晚普通回调中提交物理阶段的 dirty 状态。

已只读复核 `canvas/coalesced/` 的辅助节点及火炬、仙人掌、伞叶三个 owner：正式入口均先 `add_child`，再调用事件方法，辅助节点 `_ready` 同步完成，`_canvas` 已绑定。普通 remove/add 不重新执行 `_ready`，仍使用原辅助节点；出树清 pending 和停止 helper，由 CanvasItem 再入树时的自动重绘恢复画面。未发现这些现有调用路径的生命周期阻断。

首次复核指出入树前事件入口的 helper 尚未初始化，以及显式 `request_ready()` 重入可能重复创建 helper。后续已只读复核更新后的三个 owner（含伞叶）：事件入口有 null fallback，`_ready` 只在 helper 为 null 时创建；这两个边界已在候选代码中补齐。辅助节点本身仍由 parent 独占，不支持外部单独重挂或释放后继续使用。

辅助节点在 owner 连续活跃期间保持处理注册是必要的：SceneTree 加入处理组会标记整个组的节点顺序为 dirty，下一次处理前排序；逐帧停用后重新启用会引入重复列表维护。只有活跃区间结束时再停用。

首次入树、显隐和其他引擎主动重绘仍可能产生额外 `_draw`。本方案仅合并选定共享视觉层的物理事件主动请求，不能宣称所有生命周期都严格每呈现一次重绘。生产 scripts 未查到 `RenderingServer.force_draw()` 调用。

## 主循环时序事实

- `CanvasItem::queue_redraw()` 使用 deferred `_redraw_callback`；`pending_update` 只覆盖该次 deferred 回调执行前的重复请求。
- `_redraw_callback` 在进入脚本 `_draw` 前清除旧命令。不能在 `_draw` 按帧号提前返回，否则会留下空命令表。
- `SceneTree::process` 顺序为 `process_frame`、消息队列 flush、节点普通更新、再次 flush。单纯移到 `process_frame` 仍然会过早重建。
- `RenderingServerDefault::draw` 发出 `frame_pre_draw` 后直接进入绘制，没有新的场景消息队列 flush。在此信号中 `queue_redraw` 会晚一轮。
- 主循环 `_in_physics=true` 覆盖 physics `flush_queries`，因此该判据也覆盖碰撞通知造成的视觉事件。
- 局部 helper 和 owner 同在普通处理遍历中请求重绘，随后同一消息队列 flush 执行最终 `_draw`；helper ALWAYS 避免物理事件后暂停吞掉已发生的新效果。

## 原生几何与批次事实

| 原入口 | Godot 4.7.2 GLES3 实际路径 | 对优化的含义 |
|---|---|---|
| 正宽 AA `draw_line` | 主体及四边缘均为 CommandPrimitive | 这类线不是 Polygon 缓冲申请释放的来源 |
| 正宽 `draw_multiline_colors` | 按段顺序调用相同的 `canvas_item_add_line` | 可保持线形和顺序，但仅减少脚本跨界次数；颜色应每段一个 |
| AA `draw_arc` | arc 采样后进入 polyline，主体及两侧羽化共三个 Polygon | 还包含原生闭合、宽度补偿、端帽，不能用独立线段替换 |
| 填充 AA `draw_circle` | 固定64段；66点中心扇面与130点羽化 strip，共两个 Polygon | 实体半径先减 `FEATHER_SIZE*0.25`，需要保留该细节 |
| `draw_polygon` | `Geometry2D::triangulate_polygon` 后 Polygon::create | GLES3 为每个 Polygon 创建 VBO/VAO；Polygon 始终开启新 batch |
| `draw_primitive` | 1至4点 CommandPrimitive；同点数/材质边界内可批处理 | 可减少 Polygon 生命周期，但颜色路径不精确等价 |
| `draw_mesh` | 已持有 Mesh RID 的 CommandMesh | 更新可复用 GPU 缓冲，但每个 Mesh 仍另起 batch |

正宽 `draw_multiline_colors` 的点数为 2N、颜色数为 N（或统一一个颜色）。只合并原本相邻、同宽同 AA 的线，不能跨越其他透明图元或把多 burst 按颜色重新排序。

## 精度与持久几何

- `request_polygon` 对逐顶点色用 `GL_FLOAT`；统一颜色用 `glVertexAttrib4f`。
- Primitive 先将颜色乘 `base_color`，再将四通道打包为 half float。把原 Polygon 三角形改成 Primitive 会改变颜色精度和调制路径；不能未经图形对照就称作精确等价。
- 默认 ArrayMesh `ARRAY_COLOR` 在 GLES3 为 RGBA8 normalized。现有 `joe/death/field/triangle_pool.gd` 采用这一量化，不宜直接套用于要求等价的渐变和渐隐效果。
- `mesh_surface_update_vertex_region`、`attribute_region`、`index_region` 的 GLES3 实现确实写入既有缓冲（`glBufferSubData`），但仍有上传和可能的同步成本。
- Canvas GLES3 Shader 有 CUSTOM0/CUSTOM1 路径，未来可独立验证浮点自定义颜色属性；必须同时验证格式、材质调制和平台，不在本轮最小修复中实现。
- 现有 `john/aa_canvas_batch.gd` 是自制屏幕近似羽化与端帽，不能直接当作原生 AA 精确复刻。

新增 helper 会消耗实例 ID；火炬和部分仙人掌效果使用来源/目标实例 ID 产生视觉种子。几何验收应在同一进程重放相同事件参数和 seed，不修改正式种子以通过截图比较。

## 验收边界

几何对照使用两个独立透明 SubViewport，同一事件、年龄、变换、调制和绘制顺序，比较原始图像字节、逐通道最大差和变化像素数。时序使用实际 physics/idle 回调，覆盖多物理步、物理后暂停、owner 普通更新后事件、最后效果清空、显隐和出入树。不能只以 `_draw` 数量下降代替整帧分位数和事件/HP验收。

## 官方源码参考

- [canvas_item.cpp](https://github.com/godotengine/godot/blob/4.7.2-stable/scene/main/canvas_item.cpp)：重绘 callback 143–180；queue 553–565；arc 877–900；primitive 1036–1041。
- [scene_tree.cpp](https://github.com/godotengine/godot/blob/4.7.2-stable/scene/main/scene_tree.cpp)：普通流程 688–790；处理组 1177–1235；注册 dirty 1400–1427。
- [main.cpp](https://github.com/godotengine/godot/blob/4.7.2-stable/main/main.cpp)：物理及渲染顺序 4977–5095。
- [rendering_server_default.cpp](https://github.com/godotengine/godot/blob/4.7.2-stable/servers/rendering/rendering_server_default.cpp)：443–452。
- [renderer_canvas_cull.cpp](https://github.com/godotengine/godot/blob/4.7.2-stable/servers/rendering/renderer_canvas_cull.cpp)：line 747起；polyline 980起；multiline 1247–1297；ellipse 1467–1567；primitive 1729–1755；polygon 1758–1797。
- [rasterizer_canvas_gles3.cpp](https://github.com/godotengine/godot/blob/4.7.2-stable/drivers/gles3/rasterizer_canvas_gles3.cpp)：Polygon/Primitive batching 1091–1173；mesh 1175起；Polygon颜色 2470–2486。
- [mesh_storage.cpp](https://github.com/godotengine/godot/blob/4.7.2-stable/drivers/gles3/storage/mesh_storage.cpp)：区域更新 539–596；RGBA8 951–956。
- [canvas.glsl](https://github.com/godotengine/godot/blob/4.7.2-stable/drivers/gles3/shaders/canvas.glsl)：Primitive与MultiMesh颜色解包、自定义属性、基础调制路径。

上述行号对应检索到的 `4.7.2-stable` 文件，全文引用仅用于定位，本文没有复制大段引擎源码。
