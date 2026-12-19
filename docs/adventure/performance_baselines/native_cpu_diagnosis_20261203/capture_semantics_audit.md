# Godot 4.7.2 capture interpretation and coverage

Audit of completed `fixed_profile01` and `free_profile01` captures only. Engine reported `4.7.2.stable.official.ed1daf0bf`. The device was read without changing files or running benchmarks. Exact input paths and SHA-256 hashes, raw warning categories, and source excerpts are retained in the accompanying JSON.

## Findings

Both selected server-profiler windows are complete with zero missing frames, duplicate frames, unresolved selected function signatures, or decode errors. Stop-time message overflows affect the accumulated `profile_total` signature stream, not these selected per-frame rows. Use per-frame aggregation.

Native method rows are **global method aggregates**. The apparent script prefix is a retained label after Godot merges native calls by the signature suffix. It does not establish which script caused the work. Native and script call times are inclusive elapsed measurements; never add their totals or treat summed script self time as exclusive CPU.

The visual profiler identifies about **5.79 ms fixed / 6.05 ms free** per rendered frame in disjoint CPU canvas-tree culling and Render CanvasItems intervals. These are **91.19% / 90.48% of the measured renderer Internal Begin→End CPU interval**, not of whole-frame CPU time. The much larger post-canvas GPU-clock tail spans viewport completion, screen blit and buffer swap. It is not evidence of GPU-active time or a GPU bottleneck.

## Coverage and transport

| Measure | Fixed | Free |
|---|---:|---:|
| Marker frames begin → end | 685 → 985 | 4320 → 4497 |
| Selected server range | 686–984 | 4321–4496 |
| Selected / expected server frames | 299 / 299 | 176 / 176 |
| Selected function rows | 109,828 | 76,200 |
| Maximum function rows in one selected frame | 477 | 505 |
| Selected unresolved function signatures | 0 | 0 |
| Selected visual frames | 297 | 174 |
| Missing visual frames | 983, 984 | 4495, 4496 |
| Marker wall-time window, seconds | 8.888 | 8.012 |
| Physics step difference between markers | 300 | 481 |
| Warning packets | 260 | 260 |
| Stop overflow: dropped messages | 8,264 | 8,447 |
| `profile_total` unresolved unique signature IDs | 8,264 | 8,447 |

Selection is strictly `begin.frame < frame_number < end.frame`. The missing last two visual frames are consistent with Godot's delayed GPU-query readback and stopping the visual profiler at the end marker. Visual statistics use their actual 297/174-frame denominators. No extrapolation fills those frames.

Each run has 261 envelopes named `error`: 260 have the warning flag set and are GDScript compilation warnings, all before the measured window. The sole nonwarning packet is `TOO_MANY_MESSAGES` after the end marker. After that marker, fixed sends 2,240 new function signatures and free sends 2,057, followed by accumulated totals covering 11,090/11,095 rows. Their 8,264/8,447 missing unique signature IDs exactly match reported drops. Selected per-frame signatures are all resolved. The remote error envelope explicitly contains the warning boolean; the overflow is sent as a debugger message and need not appear as an `ERROR` in engine.log. [S13](https://github.com/godotengine/godot/blob/4.7.2-stable/core/debugger/debugger_marshalls.cpp) [S14](https://github.com/godotengine/godot/blob/4.7.2-stable/core/debugger/remote_debugger.cpp)

## Visual intervals

Each table entry is **mean / p95 in milliseconds**. P95 uses nearest rank `ceil(0.95*n)`. For each frame, all-canvas culling intervals are summed before computing cross-frame statistics; rendering intervals are handled the same way. They are disjoint elapsed CPU scopes. P95 columns must not be added.

| Scope | Fixed, 297 frames | Free, 174 frames |
|---|---:|---:|
| All canvases: tree culling (CPU) | 1.100 / 1.294 | 1.175 / 1.464 |
| All canvases: Render CanvasItems (CPU) | 4.694 / 5.318 | 4.870 / 5.546 |
| Main viewport canvas2: tree culling (CPU) | 1.003 / 1.178 | 1.063 / 1.305 |
| Main viewport canvas2: Render CanvasItems (CPU) | 4.037 / 4.506 | 4.065 / 4.521 |
| Through last canvas: CPU span | 5.859 / 6.656 | 6.128 / 6.968 |
| Completion + screen blit + swap: CPU tail | 0.492 / 0.684 | 0.550 / 0.758 |
| Whole Internal Begin→End: CPU span | 6.354 / 7.190 | 6.681 / 7.534 |
| Through last canvas: GPU-clock span | 5.888 / 6.923 | 6.183 / 7.102 |
| Completion + screen blit + swap: GPU-clock tail | 14.142 / 23.439 | 16.729 / 29.913 |
| Whole Internal Begin→End: GPU-clock span | 20.032 / 29.510 | 22.913 / 35.725 |

The culling scope starts at `Cull CanvasItem Tree` and ends at `Render CanvasItems`; it includes tree culling and construction of the render list. The next scope runs through the closing `< Render Canvas N` marker and includes `canvas_render_items` plus its return bookkeeping. [S6](https://github.com/godotengine/godot/blob/4.7.2-stable/servers/rendering/renderer_canvas_cull.cpp) [S7](https://github.com/godotengine/godot/blob/4.7.2-stable/servers/rendering/renderer_viewport.cpp)

The through-last-canvas measurement ends before remaining viewport completion, screen blit and swap. In the OpenGL branch, Godot invokes `blit_render_targets_to_screen` and `gl_end_frame` **before** recording `< Render Viewport`; on Windows this reaches `SwapBuffers`. Consequently the tail is a combined scope, and these packets cannot separate blit execution, presentation, queueing and idle. [S8](https://github.com/godotengine/godot/blob/4.7.2-stable/servers/rendering/renderer_viewport.cpp) [S9](https://github.com/godotengine/godot/blob/4.7.2-stable/drivers/gles3/rasterizer_gles3.cpp) [S12](https://github.com/godotengine/godot/blob/4.7.2-stable/platform/windows/gl_manager_windows_native.cpp)

Godot records GPU timestamps with `glQueryCounter(GL_TIMESTAMP)`, then converts CPU/GPU clocks into separate frame-relative offsets. This is elapsed GPU-clock time, not a utilization counter. A timestamp issued after a swap may wait for subsequent submission; this is a plausible explanation for a large tail, not a demonstrated cause in these captures. Do not conclude that the entire tail is VSync, GPU execution, or CPU waiting. [S10](https://github.com/godotengine/godot/blob/4.7.2-stable/drivers/gles3/storage/utilities.cpp) [S11](https://github.com/godotengine/godot/blob/4.7.2-stable/servers/rendering/rendering_server_default.cpp) [S19](https://github.com/KhronosGroup/OpenGL-Registry/blob/main/extensions/ARB/ARB_timer_query.txt) [S20](https://registry.khronos.org/OpenGL/extensions/EXT/WGL_EXT_swap_control.txt)

For frame 822 specifically, last-canvas end was CPU 5.641 / GPU 6.272 ms; viewport end was CPU 6.461 / GPU 24.676 ms. The tail is therefore **0.820 ms on the CPU clock and 18.404 ms on the GPU clock**. The GPU value is not 18.404 ms of established active rendering.

Old GPU query results are retrieved before the next `Internal Begin` marker. Any blocking readback wait therefore lies outside the reported Internal Begin→End CPU interval. These visual intervals also exclude scene processing and animation work occurring before rendering. [S10](https://github.com/godotengine/godot/blob/4.7.2-stable/drivers/gles3/storage/utilities.cpp)

## Global native methods: top 10 by inclusive elapsed time

Columns are counts and inclusive elapsed time summed over selected server frames. The per-frame values use all 299/176 selected server frames, not only frames containing that method. **Rows overlap; there is no sum or exclusive-CPU percentage.** A method may call scripts and other native methods. Script prefixes are intentionally omitted from the tables. [S1](https://github.com/godotengine/godot/blob/4.7.2-stable/modules/gdscript/gdscript.cpp) [S5](https://github.com/godotengine/godot/blob/4.7.2-stable/modules/gdscript/gdscript_vm.cpp)

### Fixed

| Rank | Global native method | Calls | Inclusive elapsed, ms | Calls / frame | Inclusive ms / frame |
|---|---|---:|---:|---:|---:|
| 1 | `CanvasItem.draw_arc` | 22,672 | 200.452 | 75.826 | 0.670 |
| 2 | `CanvasItem.draw_colored_polygon` | 68,323 | 186.068 | 228.505 | 0.622 |
| 3 | `PackedScene.instantiate` | 1,441 | 132.558 | 4.819 | 0.443 |
| 4 | `Node.add_child` | 1,568 | 71.326 | 5.244 | 0.239 |
| 5 | `CanvasItem.draw_polygon` | 13,958 | 49.678 | 46.682 | 0.166 |
| 6 | `Viewport.get_mouse_position` | 299 | 36.490 | 1.000 | 0.122 |
| 7 | `AudioStreamPlayer.play` | 71 | 22.786 | 0.237 | 0.076 |
| 8 | `GDScript.new` | 6,337 | 21.839 | 21.194 | 0.073 |
| 9 | `CanvasItem.draw_line` | 130,925 | 20.393 | 437.876 | 0.068 |
| 10 | `Node.reparent` | 446 | 10.417 | 1.492 | 0.035 |

### Free

| Rank | Global native method | Calls | Inclusive elapsed, ms | Calls / frame | Inclusive ms / frame |
|---|---|---:|---:|---:|---:|
| 1 | `PackedScene.instantiate` | 2,276 | 190.010 | 12.932 | 1.080 |
| 2 | `CanvasItem.draw_arc` | 19,976 | 182.940 | 113.500 | 1.039 |
| 3 | `CanvasItem.draw_colored_polygon` | 56,987 | 160.689 | 323.790 | 0.913 |
| 4 | `Node.add_child` | 2,429 | 98.775 | 13.801 | 0.561 |
| 5 | `CanvasItem.draw_polygon` | 12,692 | 48.919 | 72.114 | 0.278 |
| 6 | `AudioStreamPlayer.play` | 115 | 38.530 | 0.653 | 0.219 |
| 7 | `GDScript.new` | 10,480 | 35.267 | 59.545 | 0.200 |
| 8 | `Viewport.get_mouse_position` | 176 | 19.422 | 1.000 | 0.110 |
| 9 | `CanvasItem.draw_line` | 119,849 | 19.323 | 680.960 | 0.110 |
| 10 | `Node.reparent` | 738 | 15.327 | 4.193 | 0.087 |

## Global native methods: top 10 by call count

### Fixed

| Rank | Global native method | Calls | Inclusive elapsed, ms | Calls / frame | Inclusive ms / frame |
|---|---|---:|---:|---:|---:|
| 1 | `Object.is_queued_for_deletion` | 268,662 | 9.033 | 898.535 | 0.030 |
| 2 | `Node.is_inside_tree` | 252,911 | 8.867 | 845.856 | 0.030 |
| 3 | `CanvasItem.draw_line` | 130,925 | 20.393 | 437.876 | 0.068 |
| 4 | `Shape2D.get_rect` | 82,873 | 2.980 | 277.167 | 0.010 |
| 5 | `Node.get_tree` | 69,528 | 2.040 | 232.535 | 0.007 |
| 6 | `CanvasItem.draw_colored_polygon` | 68,323 | 186.068 | 228.505 | 0.622 |
| 7 | `CanvasItem.get_global_transform_with_canvas` | 64,927 | 9.632 | 217.147 | 0.032 |
| 8 | `Node.get_child_count` | 64,927 | 4.574 | 217.147 | 0.015 |
| 9 | `Node.get_child` | 64,628 | 8.733 | 216.147 | 0.029 |
| 10 | `CanvasItem.get_viewport_rect` | 64,628 | 4.644 | 216.147 | 0.016 |

### Free

| Rank | Global native method | Calls | Inclusive elapsed, ms | Calls / frame | Inclusive ms / frame |
|---|---|---:|---:|---:|---:|
| 1 | `Node.is_inside_tree` | 410,355 | 14.053 | 2331.563 | 0.080 |
| 2 | `Object.is_queued_for_deletion` | 383,207 | 11.121 | 2177.313 | 0.063 |
| 3 | `Shape2D.get_rect` | 134,893 | 4.292 | 766.438 | 0.024 |
| 4 | `CanvasItem.draw_line` | 119,849 | 19.323 | 680.960 | 0.110 |
| 5 | `Node.get_tree` | 109,436 | 3.417 | 621.795 | 0.019 |
| 6 | `Node.get_child_count` | 106,813 | 7.298 | 606.892 | 0.041 |
| 7 | `CanvasItem.get_global_transform_with_canvas` | 106,813 | 12.169 | 606.892 | 0.069 |
| 8 | `Node.get_child` | 106,637 | 12.089 | 605.892 | 0.069 |
| 9 | `CanvasItem.get_viewport_rect` | 106,637 | 7.683 | 605.892 | 0.044 |
| 10 | `Object.get_instance_id` | 84,390 | 2.621 | 479.489 | 0.015 |

High call count does not imply high elapsed cost. Very short calls also encounter microsecond timer resolution. The fixed and free captures have different pacing and physics catch-up work per screen frame; differences in the tables are descriptive, not an optimization result.

## Script timing and redraw caveats

GDScript's `total_s` is full elapsed execution, including synchronous native callees. `self_s` subtracts the VM's tracked `function_call_time`. The `OPCODE_CALL_SELF_BASE` path does not add its base-call duration to that tracked value, so a thin `super()` wrapper can retain child work in self time while the child also records it. Do not sum script self rows as exclusive CPU. [S2](https://github.com/godotengine/godot/blob/4.7.2-stable/modules/gdscript/gdscript_vm.cpp) [S3](https://github.com/godotengine/godot/blob/4.7.2-stable/modules/gdscript/gdscript_vm.cpp)

`internal_s` is populated after global native-call collation. It can therefore include other callers' native time under a retained script row and even exceed that row's total. For example, fixed `torchwood_pass_visual._draw` reports total 180.000 ms but internal 235.746 ms. The 180.000 ms is already inclusive; adding 235.746 ms would be invalid. Awaited continuations also increment call counters when resumed, so an FX activation count is not an FX creation count. [S4](https://github.com/godotengine/godot/blob/4.7.2-stable/modules/gdscript/gdscript.cpp) [S15](https://github.com/godotengine/godot/blob/4.7.2-stable/modules/gdscript/gdscript_vm.cpp)

The torchwood script's direct `_draw` counters are separate from global native labels. Fixed has 506 calls over 299 frames (92 frames with 1, 207 with 2); free has 473 calls over 176 frames (7 with 1, 65 with 2, 80 with 3, 24 with 4). Godot's pending-redraw flag deduplicates only until the deferred redraw callback runs. The callback calls `_draw` then clears the flag; main flushes deferred calls inside each physics iteration and again after idle processing. Thus catch-up can rebuild CPU draw commands several times before one screen render. [S16](https://github.com/godotengine/godot/blob/4.7.2-stable/scene/main/canvas_item.cpp) [S17](https://github.com/godotengine/godot/blob/4.7.2-stable/scene/main/canvas_item.cpp) [S18](https://github.com/godotengine/godot/blob/4.7.2-stable/main/main.cpp)

## Native physics phase coverage

The five emitted `physics_2d` phase values are **not the complete native physics step**. The exact 4.7.2 implementation is under `modules/godot_physics_2d/`.

`GodotPhysicsServer2D::step()` calls `_update_shapes()` before invoking the timed stepper. Inside `GodotStep2D::step()`, `space->setup()` updates mass/inertia properties before the first timer begins. Constraint cleanup, space unlock and step bookkeeping occur after the last phase timer. Those costs, as well as physics-related scene/API updates occurring elsewhere, are absent from the five-phase sum. [S21](https://github.com/godotengine/godot/blob/4.7.2-stable/modules/godot_physics_2d/godot_physics_server_2d.cpp) [S22](https://github.com/godotengine/godot/blob/4.7.2-stable/modules/godot_physics_2d/godot_step_2d.cpp) [S24](https://github.com/godotengine/godot/blob/4.7.2-stable/modules/godot_physics_2d/godot_space_2d.cpp)

Broadphase update **is included**: `space->update()` executes inside the `integrate_forces` timed region and forwards to `broadphase->update()`. Constraint setup/solve timings include worker task submission and waits for completion; these are elapsed intervals, not summed CPU time across worker threads. [S22](https://github.com/godotengine/godot/blob/4.7.2-stable/modules/godot_physics_2d/godot_step_2d.cpp) [S24](https://github.com/godotengine/godot/blob/4.7.2-stable/modules/godot_physics_2d/godot_space_2d.cpp)

`flush_queries` wraps body-state and area-monitor callback dispatch. Synchronous gameplay/scripts called by these callbacks are inside that elapsed time, along with small profiler packaging overhead. The stored simulation-phase values are published during a following query flush; multiple physics iterations can append several entries with the same phase name into one rendered frame's server data. Do not describe `flush_queries` as pure physics mathematics or add it to overlapping script/native method totals. A defensible label for a derived 0.18 ms/step is “sum of the five reported simulation-phase intervals,” with the exclusions above; this audit does not independently recompute that caller-supplied number. [S23](https://github.com/godotengine/godot/blob/4.7.2-stable/modules/godot_physics_2d/godot_physics_server_2d.cpp) [S24](https://github.com/godotengine/godot/blob/4.7.2-stable/modules/godot_physics_2d/godot_space_2d.cpp)

## Source and artifact provenance

All Godot source URLs are pinned to `4.7.2-stable`; the JSON includes precise file ranges and excerpts for S1–S18 and S21–S24. GPU API sources are official Khronos specifications. The JSON retains the full read-only audit output and independent hashes of both original JSONL inputs. The accompanying extractor only reads the named capture files and prints JSON; it does not create or change device files.
