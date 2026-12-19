# 源码包清单与实装风险说明

这是源码交付说明。V6两档已录制，独立关键帧审片未保留blocking项，两份AV报告通过；具体事实见QA_NOTES.md和docs/av_final.json、docs/av_continue.json。逐文件清单与SHA-256由tools/package_source.py生成，QA状态从policy读取。生产死亡hook与战斗性能仍未验收。

## 1. 运行入口与外部依赖

正式预览入口是 `preview.tscn` → `preview.gd`，安装位置为原项目 `tests/adventure/joe_death_reconstruction/`。它尚未接生产死亡 hook。当前依赖 Godot 4.7.2 与原工程的全局类、autoload、场景、纹理、选卡/存档隔离流程和炉膛 shader includes。

本包直接引用的原工程路径包括：

- `res://tests/adventure/joe_acceptance_stage.gd`
- `res://scripts/character/zombie_boss/joe/phase_two/camera.gd`
- `res://scripts/character/zombie_boss/joe/phase_two/lighting.gd`
- `res://scripts/character/zombie_boss/joe/phase_two/joe_light.gdshaderinc`

这些原工程文件继续依赖其自身的 helper 和共享炉膛光照 include。没有把依赖复制成第二套生产实现。仅将此目录当作全新独立 Godot 项目打开，不能运行真实舞台。

`stage/environment.gd` 强制 userdata 路径包含 `furnace-review`，并经原 `Stage.open(owner, false, true, false)` 进入真实舞台。此条件依赖既有隔离启动器；不能通过改掉检查字符串来替代隔离。

## 2. 必须进入可安装包的内容

| 路径 | 必须保留的用途 |
| --- | --- |
| `preview.tscn`、`preview.gd`、`score.gd` | 独立入口、统一导演、8/5 秒事件表。 |
| `rig/player.gd`、`skeleton.gd`、`skin.gd`、`parts.gd`、`underbody.gd` | skeleton/skin/parts 固定 `skin=4`；pose04 外表面贯穿全程。主皮肤仅 ID 1/2/3/8/9 有柔性权重，四段机械臂、四段腿甲、两只靴由十份刚性表面负责。 |
| `rig/body.gdshader`、`body_scene.gdshader` | 默认 shader 仍被 player 的 preload 引用；实际舞台使用带原生受光的 scene 版，不能遗漏默认版。 |
| `stage/environment.gd`、`state.gd`、`camera.gd`、`lighting.gd`、`compositor.gd` | 舞台租约、演员状态、镜头、表面接收器与唯一读屏光学层。 |
| `vfx/energy.gd`、`energy_volume.gd`、`pressure_volume.gd`、`optics.gdshader` | 当前前后景效果、主爆压力体与光学实现；以最终提交内容为准。 |
| `assets/pose_meshes.json` | 姿态库的源文件名、骨段、锚点与坐标变换；pose01–04 提供骨架目标，源表面固定 pose04。 |
| `assets/rig_hinges.json` | 当前 pose04 的独立可见近踝圈校正；运行时覆盖相应锚点，靴子绕此轴定尺寸旋转。 |
| `assets/joe_pose_00.webp` 至 `04.webp` | 保留完整姿态资源库；pose04 是整段唯一身体、机械臂和靴子源表面，其余图像作为设计备用保留。资源库有五张图不代表演出中切换五种皮肤。 |
| `assets/render_regions_00.png` 至 `04.png` | pose04 的当前标签含刚性 boots 的 ID 14/15；其余标签作为资源库和重建资料保留。不能用旧 `rig_regions` 替换当前标签。 |
| `assets/skin_pack_00_0.png` 至 `04_3.png` | 保留 20 张预烘焙四通道权重图；整段显示使用 pose04 对应四张。13 骨 ID 数据布局保留，机械臂腿通道为零。 |
| `assets/joe_pose_03_anchors.json`、`joe_pose_04_anchors.json` | 内部胸腹遮挡层与碎片源坐标/骨轴配准；两份都不可漏。 |
| `fragments/player.gd`、`physics.gd`、`surface.gdshader`、`fragment_manifest.json` | 六件碎片、实际接触物理、共享世界受光与源几何。 |
| `fragments/*_tight.png` 六件 | 碎片实际显示的紧裁透明源纹理。 |
| `fragments/total_delete_mask.png` | 与飞出碎片对应的本体删除遮罩。代码虽然容许缺省，正式交付必须包含，避免本体与飞件重复。 |
| `audio/joe_death_final.ogg`、`joe_death_continue.ogg` | 直接可播的 48 kHz 立体声音轨。 |
| `README.md`、本文件、`audio/` 来源及生成文件 | 安装边界、来源许可、事件表、重建路径和测量证据。 |
| `docs/DESIGN_BLUEPRINT_D1.txt`、`docs/REBUILD.md` | 原始设计记录与当前复建步骤；D1 不作为当前实现验收结论。 |
| `tools/package_source.py`、`source_whitelist.json`、两份视频工具 | 可重复生成源码 ZIP、最终视频与 AV 检查报告。 |

具体数量以本次 ZIP 里的 `SOURCE_MANIFEST.json` 为准。打包器从 pose/fragment 元数据扩展动态依赖，并检查字面量 `preload/load/include` 的本地依赖是否进入白名单；原工程 `res://` 依赖单独记录。所有姿态资源保留，不能因外表面固定为04而删掉资源初始化和设计备用数据。

当前共有12份身体材质（主皮肤1、刚性机械部件10、内部底板1）与1份碎片共用材质，总计13份，原生接收器分为8+5。近踝校正写在 `rig_hinges.json`，不通过任意拉伸靴子补偿。两名普通演员的审片站位临时安排为原lane的col7/6；原global_position由租约恢复。植物和普通移动被冻结，演出不用于下战斗性能或自然AI结论。

`.uid` 文件建议随对应源码保留。Godot 的生成缓存与导入中间结果不作为源码依赖；收到包后由原项目正常导入。

## 3. 建议保留的重建与来源资料

当前 `fx_owner` 使用 `z_as_relative=false`，通过 `_canvas_depth(native_body)` 读取正式Joe累计Canvas Z；当前值为3600+140=3740，代码不写死该常数。子body相对层为0，continue保留原lane；不能用旧owner=15的录像验收新的Joe/John遮挡关系。

`assets/` 中的 PNG 母图、各姿态锚点、语义分区、`joe_asset_manifest.json` 和 `POSE_ASSET_NOTES.md` 建议与运行资产一起保留。这些记录说明图像来源与质量边界，且是 baker 的有效输入。运行时固定使用 pose04 表面，不代表可以丢掉其他姿态的骨架目标和设计备用文件，或丢掉供复现的 PNG。`*_color.png` 等显示用诊断图可留审片目录，不列为实装资产。

`rig/bake_meshes.py`、`pose_mapping.py`、`bake_skin_weights.py`、`bake_body_weights.py`、`bake_rigid_parts.py` 保存离线网格、权重与部件标签构建逻辑。依赖 Python、NumPy、Pillow；部分步骤另需 SciPy。部分脚本已经支持相对目录或 `--assets`，不能据此推断全部旧提取脚本已可移植。

`fragments/extract_fragments.py`、`fragment_geometry.py` 和提取说明保留机械像素归属的重建逻辑。运行包只需清单中的紧裁纹理、总删除遮罩、manifest 与脚本；各件全画布 RGBA/alpha/ownership 可作为可重建制作数据另存。联系表、重组对照、`clean_*`、爆炸分解图及轮廓放大图留审片目录，不列为实装资产。这些审片图证明的是源图拆分，不是运行时整段已通过最终验收。

`audio/` 已有六份重建/分析脚本、`sources.json`、`timeline.json`、`audio_metrics.json`、`audio_transfer_manifest.json`、`README_audio.md` 和 `INSTALL_audio.md`。两条 OGG 已与远程原文件逐字节 SHA-256 核对。WAV 母版及下载缓存留在远程制作目录，未纳入这次本地源码包；直接播放 OGG 不依赖这些缓存。

音轨重建还需要原工程只读素材 `assets/adventure/zombies/arbiter_x/audio/impact_explosion.ogg` 和 `touchdown_scrape.ogg`。`build_audio.py` 以安装路径的上级目录定位原工程，因此单独移动 audio 目录后应恢复约定目录结构再重建。

## 4. 不应误当正式安装入口或最终证据的内容

| 路径或类别 | 处理建议 / 风险 |
| --- | --- |
| 根 `project.godot`、`rig_review.gd`、`rig_review.tscn` | 独立骨架审查 harness。可作为开发资料保留，但不覆盖原项目根配置；不是实际舞台入口。 |
| `audio_work/` | 制作工作副本与 MP3 试听；正式可安装音频已集中到 `audio/`，避免两套同名脚本导致误用。 |
| `transfer/*.zip`、`review/*delta*.zip` 等传输快照 | 旧增量包可能覆盖新文件，建议不放进安装包。最终只部署当前源树。 |
| `review/` 旧截图、IK 报告、`PROGRESS.txt` | 历史工作记录，不自动代表最终状态。可放审查附件，明确版本。 |
| `.godot/`、`__pycache__/`、日志和临时编码目录 | 可重建缓存/中间产物，不作源码安装内容。 |
| `rig_regions_*.png`、`skin_weights_*.png` | 中间语义/归属图，保留作重建；当前 runtime 使用 `render_regions` 和四通道 `skin_pack`。 |
| `fragments/runtime_qa.json` | 旧默认时序的独立检查；continue 提前 0.20 秒后，旧结果不能证明新分支已运行验证。 |
| `stage/environment_static_check.json` | 舞台合同的静态检查，不是运行游戏、相机边界或最终着色效果的验收报告。 |
| vfx/INTEGRATION.md中的历史检查 | 只覆盖当时版本，已排除出安装包；V6的具体观察和剩余边界以QA_NOTES.md为准。 |

白名单不删除制作目录中的这些文件，但将它们排除出安装 ZIP。ZIP 内 `install/tests/adventure/joe_death_reconstruction/` 是实装源码；顶层 `source_assets/` 是独立原素材归档，二者不混装。

## 5. 已识别的可移植性限制

`assets_work/extract_idle.py`、`extract_poses.py` 和 `fragments/extract_fragments.py` 仍含原 scratch 绝对路径。原站姿与既有姿态板已按字节归档到独立 `source_assets/original/`，并记录 SHA-256。重新提取时按 `docs/REBUILD.md` 调整输入/输出路径；不能标注为解压后无配置一键重建。当前已烘焙 PNG、WEBP、锚点、权重和紧裁碎片可直接用于预览。

独立原素材归档还保留源坐标碎片 RGBA/alpha/ownership 与分离后母体。联系表、clean_* 和放大诊断图继续留在制作审片目录。现有原素材已经齐备，重建沿用这些字节，不以重新生成图像替代源像素。

素材说明中的“没有写入远程”“只有本目录”等句子描述对应制作阶段，不概括整个集成项目的后续部署。图像质量与可见部件的限制仍有效。

## 6. 时序修正与验证状态

final 的主爆是 4.40 秒，continue 是 2.65 秒；总长分别 8 与 5 秒。主爆后六件首次接地的绝对时间为：

| 碎片 | final | continue |
| --- | ---: | ---: |
| 01 胸框上弧 | 5.74 s | 3.79 s |
| 02 胸框下弧 | 5.87 s | 3.92 s |
| 03 最大肩罩 | **5.80 s** | **3.85 s** |
| 04 前臂肘侧环 | 5.93 s | 3.98 s |
| 05 前臂腕侧环 | 5.98 s | 4.03 s |
| 06 脊柱支架弧 | 5.76 s | 3.81 s |

这是对 `LAND_AT` 与 continue 的 0.20 秒显式偏移所作的静态算术核对。`state.impact_times` 已读取每件实际 `land_at`。没有把整段物理时间乘系数，也没有修改 score。最终录制仍应对最大肩罩接触、声音接地和短震做同帧邻域核对。

源码行数由打包器对实际收取的 `.gd`、`.gdshader`、`.gdshaderinc`、`.py` 逐文件记录；超过200行即停止发布。文档、蓝图与JSON数据不受这一源码行数限制。ZIP CRC与逐成员SHA-256核对只说明交付字节完整，不说明画面或性能通过。

package_video.py保留full AAC128k、mobile AAC96k。最终两份AV报告均passed=true，四条MP4的五事件窗相对源OGG均为0采样偏移，样本削波和4倍采样间过载计数均为0。视觉事件仍受30 fps采样限制；当前policy状态为v6_preview_visual_reviewed_av_passed，完整观察和数值随QA_NOTES及两份AV JSON归档。
