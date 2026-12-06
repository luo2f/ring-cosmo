## Ring Cosmo · 弹药线殉爆（M3）
## 带载荷的弹药管受损 → 范围伤害 → 递归判定邻近弹药管（深度上限防连锁过久）。
extends RefCounted
class_name ExplosionSystem

const BLAST_RADIUS: int = 1
const MAX_DEPTH: int = 3

var frame_grid: FrameGrid = null
var pipe_grid: PipeGrid = null
var db: DefDatabase = null
var last_affected: Array[Vector2i] = []


func configure(frames: FrameGrid, pipes: PipeGrid, database: DefDatabase) -> void:
	frame_grid = frames
	pipe_grid = pipes
	db = database


func maybe_explode(at: Vector2i, medium: String, depth: int = 0) -> Dictionary:
	last_affected.clear()
	if medium != "ammo" or pipe_grid == null or depth > MAX_DEPTH:
		return {"exploded": false, "cells": last_affected}
	if db == null:
		return {"exploded": false, "cells": last_affected}
	var def_name := pipe_grid.get_pipe(at, "ammo")
	if def_name.is_empty() or pipe_grid.get_payload(at, "ammo") <= 0.0:
		return {"exploded": false, "cells": last_affected}
	var def := db.get_def(def_name)
	if def == null or not bool(def.get_field("explosive", false)):
		return {"exploded": false, "cells": last_affected}

	pipe_grid.clear_payload(at, "ammo")
	var damage := float(def.get_field("capacity", 20.0)) * 0.5
	for dx in range(-BLAST_RADIUS, BLAST_RADIUS + 1):
		for dy in range(-BLAST_RADIUS, BLAST_RADIUS + 1):
			var target := at + Vector2i(dx, dy)
			last_affected.append(target)
			frame_grid.apply_damage(target, damage)
			for other in pipe_grid.mediums_at(target):
				pipe_grid.damage_pipe(target, other, damage)

	for neighbor in last_affected:
		if neighbor == at:
			continue
		if pipe_grid.get_payload(neighbor, "ammo") <= 0.0:
			continue
		maybe_explode(neighbor, "ammo", depth + 1)
	return {"exploded": true, "cells": last_affected}
