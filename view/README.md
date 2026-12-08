# view/ · 目录职责与逻辑分组

物理位置不变：41 个 `.gd` 全部平铺在 `view/`。本文件给出逻辑分组与命名规范；不移动文件，避免 `ExtResource`、`.gd.uid`、文档反查表按相对路径引用时断链。

## 1 逻辑分组

| 组 | 脚本 | 职责 |
|---|---|---|
| 世界渲染（10） | `ship_view.gd`、`pipe_view.gd`、`pawn_view_layers.gd`、`select_view.gd`、`build_ghost.gd`、`speech_layer.gd`、`structure_labels.gd`、`camera_rig.gd`、`sector_view.gd`、`cursor_temperature.gd` | 世界层绘制、选择与建造预览、相机、世界坐标读数 |
| UI 面板（23） | `build_panel.gd`、`build_queue_panel.gd`、`work_panel.gd`、`crew_panel.gd`、`info_panel.gd`、`action_bar.gd`、`action_button.gd`、`bio_window.gd`、`settings_panel.gd`、`restrict_panel.gd`、`float_menu.gd`、`health_view.gd`、`need_bars.gd`、`stat_bar.gd`、`ui_tooltip.gd`、`pawn_hover_card.gd`、`message_log.gd`、`bottom_bar.gd`、`crew_strip.gd`、`resource_column.gd`、`status_corner.gd`、`demo_panel.gd`、`pipe_menu.gd` | 全部 Control，挂 `scenes/game.tscn` 的 `UI`(CanvasLayer 2)；`action_button.gd` 是可复用的自绘正方形按钮，`action_bar.gd` 负责把它排成左下动作区，`ui_tooltip.gd` 是名册 / 工作栏 / 建筑栏共用的悬停说明层 |
| UI 工具（2） | `ui_style.gd`、`ui_motion.gd` | `RefCounted` 静态工具：面板样式工厂（底色 / 1px 边框 / 圆角）、底部面板滑入参数与补间；不含状态，供各面板调用 |
| 绘制工具（2） | `pawn_portrait.gd`、`pawn_icons.gd` | `RefCounted` 静态工具：名册头像槽、16×16 图标生成；不挂树，供 Control 在 `_draw` 里调用 |
| 入口（2） | `game_screen.gd`、`title_screen.gd` | 游戏主循环与标题界面 |
| 预览 / 调试（2） | `pawn_preview.gd`、`frame_preview.gd` | 预览板；`frame_preview.gd` 为调试遗留 |

## 2 命名规范

1. 文件名用 `snake_case.gd`；`class_name` 用 PascalCase，与职责一致。
2. 世界层脚本以 `_view` / `_layer` / `_ghost` 结尾；UI 面板以 `_panel` / `_window` / `_menu` / `_bar` / `_button` / `_strip` / `_column` / `_log` / `_card` / `_tooltip` 结尾；绘制工具以 `_portrait` / `_icons` 结尾；无状态工具类以名词命名（`ui_style` / `ui_motion` / `grid_flood`）。
3. 脚本头保留 4 行〔关联导览〕：读取 → 产出 → 调用方 → 扩展点。
4. 场景路径不写在脚本里，统一取 `core/scene_refs.gd` 常量。
5. 30 Hz 频率只取 `Simulation.DEFAULT_TICK_HZ`，不另写 `1.0 / 30.0`。

## 3 新增脚本

1. 先定挂哪一层：UI 一律挂 `UI`(CanvasLayer 2)；世界层脚本挂世界根。
2. 在 `README_AI.md` §4.4 登记相对路径与职责（写能力，不写实现细节）。
3. 重跑 `python tools/gen_project_map.py` 与 `python tools/check_file_registry.py`，两者退出码 0。
4. 依赖全图见 `docs/16-工程导航.md`，流程落点见 `docs/15-系统流程与循环.md`。
