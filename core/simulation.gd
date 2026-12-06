## Ring Cosmo · 三阶段帧模拟循环（M0）
## Demo 期全部串行跑在同一循环，但代码按三阶段分函数；
## 正式期只把阶段①的调用换成线程池任务，阶段②/③不动（技术方案 §4.1）。
## 〔关联导览〕读取 → advance(delta) → 三阶段分函数
## 产出 → phase1 纯计算 / phase2 写世界 / phase3 映射 Node
## 调用方 → 未被主场景采用；GameScreen._process 与本类两套 30 Hz 累加器并存
## 扩展点 → 正式期仅阶段①换线程池；统一入口见 HANDOFF §7「统一步进入口」
extends RefCounted
class_name Simulation

## 30 ticks / 现实秒；1 游戏天 = 30000 ticks（见 game/ship/world_clock.gd）
const DEFAULT_TICK_HZ: float = 30.0
const MAX_STEPS_PER_ADVANCE: int = 8

var tick_rate: float = DEFAULT_TICK_HZ
var accumulator: float = 0.0
var tick_count: int = 0


## 返回本次实际推进的 tick 数。phase1/2/3 分别为纯计算 / 串行写世界 / 数据映射 Node。
func advance(delta: float, phase1: Callable, phase2: Callable, phase3: Callable) -> int:
	accumulator += delta
	var step := 1.0 / tick_rate
	var steps := 0
	while accumulator >= step and steps < MAX_STEPS_PER_ADVANCE:
		accumulator -= step
		tick_count += 1
		steps += 1
		phase1.call()
		phase2.call()
		phase3.call()
	if steps >= MAX_STEPS_PER_ADVANCE:
		accumulator = 0.0  # 防止长帧后无限补帧
	return steps
