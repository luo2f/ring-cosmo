## Ring Cosmo · 意图对象（M1）
## 阶段①（纯计算）产出，阶段②（主线程串行）应用。
## 不持有 Node 引用，只描述"谁、做什么、去哪、优先级、理由"。
extends RefCounted
class_name Intent

var pawn_name: String = ""
var kind: String = "idle"          # eat / sleep / breathe / work / command / idle
var target: Vector2i = Vector2i.ZERO
var path: Array[Vector2i] = []
var priority: float = 0.0
var reason: String = ""
var is_command: bool = false
var discount: float = 1.0          # 打折执行时的效率系数


static func create(pawn_name: String, kind: String, target: Vector2i,
		path: Array[Vector2i], priority: float, reason: String) -> Intent:
	var intent := Intent.new()
	intent.pawn_name = pawn_name
	intent.kind = kind
	intent.target = target
	intent.path = path.duplicate()
	intent.priority = priority
	intent.reason = reason
	return intent


func describe() -> String:
	return "%s → %s @ %s（优先级 %.2f）%s" % [pawn_name, kind, str(target), priority, reason]
