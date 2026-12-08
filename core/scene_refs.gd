## RingCosmo · 场景与资源路径单一引用表
## 〔关联导览〕读取 → 无；产出 → 4 个场景 PackedScene 常量 + 2 个贴图路径常量
## 调用方 → scenes/main.gd、view/game_screen.gd、view/pawn_preview.gd、view/ship_view.gd
## 扩展点 → 新增场景只在此加一条 preload，调用处不写 res:// 字符串
## preload 让编辑器可跳转定义与查找引用；字符串 load 不可。
class_name SceneRefs

const SHIP := preload("res://scenes/ship.tscn")
const PAWN := preload("res://scenes/pawn.tscn")
const PIPE_MENU := preload("res://scenes/ui/pipe_menu.tscn")
const DEMO_PANEL := preload("res://scenes/ui/demo_panel.tscn")

## 动态 mask 与静态门贴图保留 load（按格式串取值），路径只在此定义一处。
const WALL_MASK_PATH := "res://art/placeholders/wall/mask_%d.png"
const DOOR_PATH := "res://art/placeholders/door.png"
