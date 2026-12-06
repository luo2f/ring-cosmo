## Ring Cosmo · 存档接口预留（M0）
## Demo 范围禁区：存档系统一行代码都不实现，此处仅保留调用签名。
extends RefCounted
class_name SaveManager

const SUPPORTED: bool = false


func save_game(_path: String) -> bool:
	return false


func load_game(_path: String) -> bool:
	return false
