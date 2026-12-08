# addons/ · 编辑器插件

本目录为 Godot 编辑器扩展，不参与游戏运行时逻辑；`art/rigs/` 存插件产出的 `.tscn` 骨架。

## 1 目录

| 文件 | 职责 |
|---|---|
| `pawn_rig_editor/plugin.cfg` | 插件清单：`name` / `description` / `author` / `version` / `script` 五项齐全 |
| `pawn_rig_editor/pawn_rig_editor.gd` | `EditorPlugin`：挂右侧停靠面板、转发画布输入（鼠标选点） |
| `pawn_rig_editor/editor_panel.gd` | 停靠面板：贴图父子树、定点添加/编辑、跨图点连接（`RemoteTransform2D`）、`AnimationPlayer` 关键帧、分类折叠资源库 |

## 2 规范

1. 插件根目录名 = 插件名；新增插件在 `project.godot` 的 `[editor_plugins] enabled` 登记。
2. `plugin.cfg` 缺 `author` / `version` 时编辑器报警告，必须补齐。
3. 新增 `.gd` 在 `README_AI.md` §4.11 按相对路径登记；`tools/check_file_registry.py` 已把 `addons/` 纳入扫描。
4. 插件只用 Godot 原生能力（场景树、`UndoRedo`、`RemoteTransform2D`、内置动画面板），不重复实现引擎已有控件。
5. 插件成品场景存 `art/rigs/`，登记见 `README_AI.md` §4.8；尚未接入游戏渲染。
