## Ring Cosmo · 船体刚体数据（M2）
## 纯数据镜像：view/ 层把 mass / COM / 推力映射到 RigidBody2D。
## 力施加在引擎挂接点产生真实力矩；碰撞按落点换算到格级伤害（技术方案 §4.2）。
extends RefCounted
class_name ShipBody

const CELL_SIZE: float = FrameGrid.CELL_SIZE

var position: Vector2 = Vector2.ZERO
var velocity: Vector2 = Vector2.ZERO
var rotation: float = 0.0
var angular_velocity: float = 0.0
var mass: float = 1.0
var inertia: float = 1.0
var center_of_mass: Vector2 = Vector2.ZERO


func refresh(mass_calc: MassCalculator) -> void:
	mass = maxf(1.0, mass_calc.total_mass())
	center_of_mass = mass_calc.center_of_mass()
	inertia = mass_calc.inertia()


func apply_thrust(force: Vector2, at_world: Vector2, delta: float) -> void:
	velocity += force / mass * delta
	angular_velocity += _torque(force, at_world) / inertia * delta


func apply_impulse(impulse: Vector2, at_world: Vector2) -> void:
	velocity += impulse / mass
	angular_velocity += _torque(impulse, at_world) / inertia


func integrate(delta: float) -> void:
	position += velocity * delta
	rotation += angular_velocity * delta


func world_to_cell(point: Vector2) -> Vector2i:
	return Vector2i(floori(point.x / CELL_SIZE), floori(point.y / CELL_SIZE))


func cell_to_world(at: Vector2i) -> Vector2:
	return Vector2(at) * CELL_SIZE + Vector2(CELL_SIZE, CELL_SIZE) * 0.5


func _torque(force: Vector2, at_world: Vector2) -> float:
	var radius := at_world - center_of_mass
	return radius.x * force.y - radius.y * force.x
