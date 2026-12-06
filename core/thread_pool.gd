## Ring Cosmo · WorkerThreadPool 封装（M0 空壳/直通）
## Demo 期单核：任务按提交顺序同步执行。
## 正式期：阶段①换成本封装的 add_task，任务内仍禁止访问 Node。
extends RefCounted
class_name ThreadPool


func run_tasks(tasks: Array) -> void:
	for task in tasks:
		if task is Callable and task.is_valid():
			task.call()


func add_task(task: Callable) -> int:
	if task.is_valid():
		task.call()
	return 0
