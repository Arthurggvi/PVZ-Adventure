# 从源码与已保存资产复建

## 当前范围

这份包可恢复本次隔离预览的源码、已烘焙资产和两条OGG。原PVZ-Adventure工程与Godot4.7.2是外部依赖，生产死亡hook仍未接线。V6关键帧审片与AV已完成，具体结果和范围见上级QA_NOTES.md；D1蓝图仍是历史设计记录。

解压后，把 install/tests/adventure/joe_death_reconstruction/ 复制到原项目同名路径。不要替换原工程 project.godot；包中没有该文件。source_assets/ 另存为制作来源，不需要装入运行目录。正常预览直接使用已有 WEBP、标签、权重、碎片与 OGG，不必重跑离线 baker。

## 图像与骨架数据

依赖 Python、NumPy、Pillow；姿态映射、归属填充和碎片提取还需要 SciPy。全部重建先在独立工作副本进行，保留交付 manifest 中的原文件哈希。

最初的 assets_work/extract_idle.py、extract_poses.py 和 fragments/extract_fragments.py 仍含制作机的绝对路径。若要从原始大图重新提取，先把这些脚本的 ROOT 指向工作副本；把 idle 的 source 指向 source_assets/original/joe_idle_original.png，把姿态板的 SOURCE 指向 source_assets/original/joe_pose_board_original.png。这些输入已经归档，不需要再次生成图像。

重新提取会输出五姿态 PNG、源分区与锚点。之后在预览目录依次运行：

    python rig/bake_meshes.py
    python rig/bake_skin_weights.py
    python rig/bake_body_weights.py
    python rig/bake_rigid_parts.py

bake_meshes.py 从已裁取 PNG/锚点建立 WEBP、骨段数据和初始 rig_regions。后续步骤输出完整归属、四张 RGBA 权重包和刚性部件的 render_regions。当前主皮肤只有 ID 1/2/3/8/9 为有效柔性通道，机械臂 4–7、腿甲 10–13、靴 14/15 由刚性表面负责。

assets/rig_hinges.json 是手工核对后的独立铰接校正数据，必须保留。当前 pose04 的近踝局部点为 [66.20192308, -38.61778846]，对应源图可见踝圈中心 [341, 365.5]。bake_rigid_parts.py 包含近踝误归衣摆像素的标签修正；它报告踝圈位置，不覆写这份 hinges 数据。

碎片重建前调整 fragments/extract_fragments.py 的 ROOT，再运行该脚本；源是包内 assets/joe_pose_04.png，选择几何在 fragment_geometry.py。当前 tight 纹理、总删除遮罩和 manifest 已随包保存。重建后的像素或文件若有差异，先与清单和来源说明核对，不把重新生成的概念图当成原素材替代品。

## 音轨和视频

音轨重建遵循 audio/INSTALL_audio.md，并依赖其列出的两份原项目音频。源素材均有 audio/sources.json 中的来源/许可记录；WAV 母版与缓存仍在远程备份。预览直接加载随包 OGG。

tools/package_video.py 只在最终 PNG 帧录完后使用，full AAC 为 128k，mobile AAC 为 96k。tools/verify_video_audio.py 需要 NumPy，用源 OGG 核对两份 MP4 的格式、时长、削波和五个事件窗口的采样偏移；它不启动播放器。实际验收结果由最后一次调用生成的 JSON 给出，不能用脚本存在或语法可用代替通过结论。

## 刷新源码包

制作目录内使用：

    python tools/package_source.py --force

从解压后的目录重新打包时，显式提供独立原素材归档，例如：

    python install/tests/adventure/joe_death_reconstruction/tools/package_source.py --source-assets source_assets --output-dir repacked

白名单和QA状态在tools/source_whitelist.json。打包器从policy读取状态，记录逐文件SHA-256、源码行数与原工程引用，并校验ZIP内容和清单一致。它拒绝超过200行的源码、缺失必需资源、未显式允许的覆盖和打包期间被修改的源文件。最终视频与AV的观察范围以QA_NOTES及对应报告为准。
