## Ring Cosmo · 跨层伤害结算（M3）
## 外部撞击落点同时结算甲板格与同坐标管线格，并触发断电/漏气/殉爆重算。
extends RefCounted
class_name DamageSystem

var frame_grid: FrameGrid = null
var pipe_grid: PipeGrid = null
var network: PipeNetwork = null
var explosion: ExplosionSystem = null
var last_result: Dictionary = {}


func configure(frames: FrameGrid, pipes: PipeGrid, net: PipeNetwork, blasts: ExplosionSystem) -> void:
	frame_grid = frames
	pipe_grid = pipes
	network = net
	explosion = blasts


func apply_impact(at: Vector2i, amount: float, cause: String = "") -> Dictionary:
	var frame_layer := frame_grid.apply_damage(at, amount) if frame_grid != null else ""
	var pipe_layers: Array[String] = []
	if pipe_grid != null:
		for medium in pipe_grid.mediums_at(at):
			if pipe_grid.damage_pipe(at, medium, amount * 0.5):
				pipe_layers.append(medium)
	var blast := {"exploded": false, "cells": []}
	if explosion != null and pipe_grid != null and pipe_grid.get_pipe(at, "ammo") != "":
		blast = explosion.maybe_explode(at, "ammo")
	if network != null:
		network.recompute()
	last_result = {
		"cell": at, "amount": amount, "cause": cause,
		"frame_layer": frame_layer, "pipe_layers": pipe_layers, "blast": blast
	}
	return last_result
