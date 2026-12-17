## Ring Cosmo · 数值总览生成器
## 从 defs/ 与代码常量汇总数值，输出 docs/11-数值总览.md。
## 用法：python tools/balance_report.py
## 改了任何数值后重跑本脚本，不要手改文档，否则文档与 Def 会脱节。
import io
import json
import os
import re

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "docs", "11-数值总览.md")


def load(rel):
    with io.open(os.path.join(ROOT, rel), encoding="utf-8") as f:
        return json.load(f)


def const(rel, name):
    """从 .gd 里抓 const 数值，避免手抄失真。"""
    with io.open(os.path.join(ROOT, rel), encoding="utf-8") as f:
        src = f.read()
    m = re.search(r"const\s+%s(?::\s*\w+)?\s*:?=\s*([0-9.]+(?:\s*/\s*[0-9.]+)?)" % name, src)
    if not m:
        return None
    # 支持除式常量（如 1.0 / 30.0）：按斜杠拆开，从左往右除
    value = None
    for token in re.split(r"/", m.group(1)):
        number = float(token.strip())
        value = number if value is None else value / number
    return value


def const_def(def_name):
    """从结构 Def 表里按 defName 取一条。"""
    for entry in load("defs/ship/structures.json"):
        if entry.get("defName") == def_name:
            return entry
    return None


def fmt(value, digits=2):
    """去掉无意义的小数尾零；整数部分末尾的 0 必须保留（90 不能变成 9）。"""
    if value is None:
        return "—"
    text = ("%." + str(digits) + "f") % value
    if "." in text:
        text = text.rstrip("0").rstrip(".")
    return text if text else "0"


def main():
    needs = load("defs/core/needs.json")
    structures = load("defs/ship/structures.json")
    kinds = load("defs/pawns/kinds.json")
    races = load("defs/pawns/races.json")
    hediffs = load("defs/pawns/hediffs.json")
    work_types = load("defs/pawns/work_types.json")
    skill_rules = load("defs/core/skill_rules.json")
    rules = skill_rules[0] if skill_rules else {}
    thermal_rules = load("defs/core/thermal_rules.json")
    trules = thermal_rules[0] if thermal_rules else {}
    thoughts = load("defs/core/thoughts.json")
    materials = load("defs/core/materials.json")
    mat_map = {m["defName"]: m for m in materials}


    def effective_cost(s):
        """与 StructureCost.of 同口径：材质决定资源与倍率。"""
        base = s.get("buildCost") or {}
        if not base:
            return {}
        raw = sum(float(v) for v in base.values())
        if raw <= 0:
            return {}
        mat = mat_map.get(s.get("material", "Steel"), {})
        return {mat.get("costResource", "materials"): max(1.0, round(raw * float(mat.get("costMult", 1.0))))}


    step = const("view/game_screen.gd", "STEP_SECONDS")
    decay_scale = const("view/game_screen.gd", "NEED_DECAY_SCALE")
    build_rate = const("view/game_screen.gd", "BUILD_RATE")
    meters = const("game/pawn/locomotion.gd", "METERS_PER_CELL")
    walk_speed = const("game/pawn/locomotion.gd", "DEFAULT_SPEED")
    jog_speed = const("game/pawn/locomotion.gd", "SPEED_JOG")
    wander_scale = const("game/pawn/idle_behavior.gd", "WANDER_SPEED_SCALE")
    stride_rad = const("view/pawn_view_layers.gd", "STRIDE_RAD_PER_METER")
    ticks_per_day = const("game/ship/world_clock.gd", "TICKS_PER_DAY")
    lines = []
    add = lines.append

    add("# 11 数值总览")
    add("")
    add("> 由 `tools/balance_report.py` 从 `defs/` 与代码常量生成。")
    add("> **改数值后重跑脚本，不要手改本文**，否则文档与 Def 会脱节。")
    add("")

    # ---- 1 时间与常量 ----
    add("## 1 时间与全局系数")
    add("")
    add("| 项 | 值 | 出处 |")
    add("|---|---|---|")
    add("| 模拟步长 | %s 秒（%d Hz） | `game_screen.STEP_SECONDS` |" % (
        fmt(step, 4), int(round(1.0 / step))))
    add("| 需求衰减系数 | %s | `game_screen.NEED_DECAY_SCALE` |" % fmt(decay_scale, 3))
    add("| 建造基础速率 | %s 工时/秒 × 速度倍率 | `game_screen.BUILD_RATE` |" % fmt(build_rate))
    add("| 建造速度倍率 | %s + %s × 等级（0 级 %s / 10 级 %s / 20 级 %s） | `SkillRuleDef` |" % (
        fmt(float(rules.get("speedBase", 0.75)), 2),
        fmt(float(rules.get("speedPerLevel", 0.025)), 3),
        fmt(float(rules.get("speedBase", 0.75)), 2),
        fmt(float(rules.get("speedBase", 0.75)) + 10 * float(rules.get("speedPerLevel", 0.025)), 2),
        fmt(float(rules.get("speedBase", 0.75)) + 20 * float(rules.get("speedPerLevel", 0.025)), 2)))
    add("| 建造经验 | %s 经验/工时（按实际推进量给） | `SkillRuleDef.xpPerWork` |" % (
        fmt(float(rules.get("xpPerWork", 16.0)), 0)))
    add("| 拆除返还 | 无返还（完工时材料已从工地消耗，拆除不再散地生成） | `game_screen._demolish_at` |")
    add("| 游戏天 | %s ticks = %s 现实秒（约 %s 分钟） | `world_clock.TICKS_PER_DAY` |" % (
        fmt(ticks_per_day, 0), fmt(ticks_per_day * step, 0), fmt(ticks_per_day * step / 60.0, 1)))
    add("| 游戏小时 | %s ticks = %s 现实秒 | TICKS_PER_DAY ÷ 24 |" % (
        fmt(ticks_per_day / 24.0, 0), fmt(ticks_per_day / 24.0 * step, 1)))
    add("| 语音重复窗口 | 1.5 秒 | `voice_player.REPEAT_WINDOW` |")
    add("| 时间倍速 | 1× / 3× / 5×（右上角按钮） | `game_screen.time_scale` |")
    add("| 历法 | 1 月 = 30 天，1 年 = 12 月 | `world_clock.DAYS_PER_MONTH` / `MONTHS_PER_YEAR` |")
    add("| 氧气供给 | 管道房间不降，每秒 +0.004 回升；死管（未连供氧设施）照常衰减 | `game_screen.OXYGEN_RESUPPLY_RATE` |")
    add("| 一格边长 | %s 米 | `locomotion.METERS_PER_CELL` |" % fmt(meters))
    add("| 气泡停留 | 语音时长 + 0.7 秒 | `speech_layer.HOLD` |")
    add("| 舱内温度 | 供氧舱目标 20°C / 失压舱 −40°C，叠加热源与舱间传导 | `ThermalRuleDef` |")
    add("| 舱外温度 | −270°C（宇宙背景 2.7K） | `temperature.gd` |")
    add("| 热源升温 | %s °C/档 × 结构 `heatOutput` | `ThermalRuleDef.heatPerSource` |" % (
        fmt(float(trules.get("heatPerSource", 4.0)), 1)))
    add("| 舱间传导 | 邻舱温差 × %s × (1−隔热)，夹 ±%s °C | `ThermalRuleDef` |" % (
        fmt(float(trules.get("conductionShare", 0.18)), 2),
        fmt(float(trules.get("maxConductionC", 12.0)), 0)))
    add("| 外墙失温 | 每等效暴露格 −%s °C | `ThermalRuleDef.exteriorCoolPerWall` |" % (
        fmt(float(trules.get("exteriorCoolPerWall", 1.5)), 1)))
    add("| 通风孔均温 | 两侧舱温差 × %s（远高于普通传导） | `ThermalRuleDef.ventShare` |" % (
        fmt(float(trules.get("ventShare", 0.9)), 2)))
    add("| 双层墙温差折半 | 隔墙外侧仍为墙 → 传导/暴露 × %s | `ThermalRuleDef.doubleWallFactor` |" % (
        fmt(float(trules.get("doubleWallFactor", 0.5)), 2)))
    add("| 点燃方式 | 概率式：`p/tick = clamp((舱温−建筑 ignitionC) × %s, 0, %s) × 步长`；温度超阈值越多概率越高 | `ThermalRuleDef.ignitionChancePerDegree` / `ignitionChanceMax` |" % (
        fmt(float(trules.get("ignitionChancePerDegree", 0.02)), 3),
        fmt(float(trules.get("ignitionChanceMax", 0.35)), 2)))
    add("| 燃点 | 写在建筑属性 `ignitionC`，按材质填（织物 42 / 聚合物 55 / 玻璃 65 / 钢 72 / 合金 82 °C） | `MaterialDef.ignitionC` → `StructureDef` / `WallDef` / `FrameDef` |")
    add("| 燃烧伤害 | 每秒 %s 点耐久；墙 / 基架（金属）烧毁即破舱 | `ThermalRuleDef.ignitionDamagePerSec` |" % (
        fmt(float(trules.get("ignitionDamagePerSec", 8.0)), 1)))
    add("| 火势产热 | 每燃烧格 %s 档 × 热源系数 → 舱温上升 → 逐级点燃更高燃点材质 | `ThermalRuleDef.fireHeatPerStructure` |" % (
        fmt(float(trules.get("fireHeatPerStructure", 2.0)), 1)))
    add("| 破舱失温 | 舱体漏气后目标 −270°C，速率 %s °C/秒；供氧同步失效 → 无氧灭火 | `ThermalRuleDef.breachCoolRate` |" % (
        fmt(float(trules.get("breachCoolRate", 20.0)), 0)))
    add("| 温度舒适区间 | 15~26°C（人类） | `RaceDef.comfortMin/comfortMax` |")
    add("")
    add("**实际每秒衰减 = `decayRate` × %s**，下表已换算。" % fmt(decay_scale, 3))
    add("")

    # ---- 2 需求 ----
    add("## 2 需求")
    add("")
    add("| 需求 | decayRate | 每秒衰减 | 见底阈值 | 满足阈值 | 临界 | 满→见底 | 满→空 |")
    add("|---|---|---|---|---|---|---|---|")
    for n in needs:
        rate = float(n.get("decayRate", 0))
        per_s = rate * (decay_scale or 0)
        seek = float(n.get("seekBelow", 0))
        sat = float(n.get("satisfiedAt", 1))
        crit = float(n.get("criticalThreshold", 0))
        to_seek = (1.0 - seek) / per_s if per_s > 0 else None
        to_zero = 1.0 / per_s if per_s > 0 else None
        add("| %s | %s | %s | %s | %s | %s | %s 秒 | %s 秒 |" % (
            n["defName"], fmt(rate), fmt(per_s, 3), fmt(seek), fmt(sat), fmt(crit),
            fmt(to_seek, 0), fmt(to_zero, 0)))
    add("")
    add("「见底阈值」= 低于它就该去找设施；「满足阈值」= 恢复到它就用完收工。")
    add("")

    # ---- 3 恢复设施 ----
    add("## 3 恢复类设施（使用回需求）")
    add("")
    add("| 设施 | 使用时长 | 每秒恢复 | 恢复到满足阈值约需 | 实际占用 | 造价 |")
    add("|---|---|---|---|---|---|")
    need_map = {n["defName"]: n for n in needs}
    for s in structures:
        use_for = float(s.get("useFor", 0) or 0)
        restore = s.get("restoreNeeds") or {}
        if use_for <= 0 or not restore:
            continue
        parts = []
        longest = 0.0
        for key, value in restore.items():
            parts.append("%s +%s" % (key, fmt(float(value), 3)))
            nd = need_map.get(key)
            if nd:
                span = float(nd.get("satisfiedAt", 1)) - float(nd.get("seekBelow", 0))
                if float(value) > 0:
                    longest = max(longest, span / float(value))
        cost = effective_cost(s)
        cost_text = "、".join("%s×%s" % (k, fmt(float(v), 0)) for k, v in cost.items()) or "—"
        add("| %s | %s 秒 | %s | %s 秒 | %s 秒 | %s |" % (
            s["defName"], fmt(use_for, 0), "、".join(parts), fmt(longest, 1),
            fmt(min(use_for, longest), 1), cost_text))
    add("")
    add("「实际占用」= min(使用时长, 恢复到满足阈值所需时间)，到点即收工，不会空站。")
    add("")

    # ---- 4 全部设施 ----
    add("## 4 全部设施")
    add("")
    add("> 造价列为 `StructureCost.of` 口径：`{材质.costResource : round(buildCost 总量 × 材质.costMult)}`，与建造扣料、取消、财富估算同源。")
    add("")
    add("| 设施 | 有效造价 | 工时 | 建完耗时 | 质量 | 电耗 | 容量 | 可通行 |")
    add("|---|---|---|---|---|---|---|---|")
    nominal_level = 10.0  # 人类基准建造等级
    speed = (build_rate or 0) * (float(rules.get("speedBase", 0.75))
        + float(rules.get("speedPerLevel", 0.025)) * nominal_level)
    for s in structures:
        cost = effective_cost(s)
        cost_text = "、".join("%s×%s" % (k, fmt(float(v), 0)) for k, v in cost.items()) or "—"
        work = float(s.get("workAmount", 0) or 0)
        add("| %s | %s | %s | %s 秒 | %s | %s | %s | %s |" % (
            s["defName"], cost_text, fmt(work, 0),
            fmt(work / speed, 1) if speed > 0 else "—",
            fmt(float(s.get("mass", 0) or 0), 0),
            fmt(float(s.get("powerDraw", 0) or 0), 0),
            fmt(float(s.get("capacity", 0) or 0), 0) if s.get("capacity") else "—",
            "是" if s.get("passable") else "否"))
    add("")
    add("### 4.1 移动（一格 = 一米）")
    add("")
    add("| 项 | 值 | 出处 |")
    add("|---|---|---|")
    add("| 一格 | %s 米 | `locomotion.METERS_PER_CELL` |" % fmt(meters))
    add("| 自由步行 | %s 米/秒 | `locomotion.DEFAULT_SPEED` |" % fmt(walk_speed, 1))
    add("| 走一格耗时 | %s 秒 | 1 ÷ 步行速度 |" % fmt(meters / walk_speed, 2))
    add("| 横穿演示船 | %s 秒 / 17 格 | 17 × 一格耗时 |" % fmt(17 * meters / walk_speed, 1))
    add("| 小跑参考 | %s 米/秒 | `locomotion.SPEED_JOG` |" % fmt(jog_speed, 1))
    add("| 闲置散步 | %s 米/秒（×%s） | `idle_behavior.WANDER_SPEED_SCALE` |" % (
        fmt(walk_speed * wander_scale, 1), fmt(wander_scale, 1)))
    add("| 脚步相位 | %s 弧度/米 | `pawn_view.STRIDE_RAD_PER_METER`（步幅 0.72 米） |" % fmt(stride_rad, 1))
    add("")
    add("移动是连续推进（`Locomotion.step`），一 tick 走 %s 米；视图按 30 Hz 数据做固定步长插值，"
        "逐帧位移恒定。格子只用于寻路与占用，不限制人站在哪里。" % fmt(walk_speed * (step or 1.0 / 30.0), 3))
    add("")
    add("建完耗时按名义等级 %s 算（%s 工时/秒）；实际受速度曲线、状态效果与移动时间影响。" % (
        fmt(nominal_level, 0), fmt(speed, 1)))
    add("")

    # ---- 5 单位 ----
    add("## 5 单位")
    add("")
    add("| 种族 | 基础属性 | 移动速度 | 声线 | 音高微调 | 芯片 |")
    add("|---|---|---|---|---|---|")
    race_map = {r["defName"]: r for r in races}
    for k in kinds:
        race = race_map.get(str(k.get("race", "")), {})
        base = race.get("baseStats", {})
        over = k.get("abilities", {}) or {}
        merged = {}
        for key, value in base.items():
            if key != "moveSpeed":
                merged[key] = value
        merged.update(over)
        attr = "、".join("%s %s" % (kk, fmt(float(vv), 0)) for kk, vv in merged.items())
        move = over.get("moveSpeed", base.get("moveSpeed"))
        add("| %s | %s | %s | %s | %s | %s |" % (
            k["defName"], attr, fmt(float(move), 1) if move is not None else "—",
            k.get("voice", "—"), fmt(float(k.get("voiceDetune", 0) or 0), 0),
            "有" if k.get("chipped") else "无"))
    add("")

    # ---- 6 状态效果 ----
    add("## 6 状态效果")
    add("")
    add("| 效果 | 触发需求 | 触发阈值 | 效率乘数 | 心情 |")
    add("|---|---|---|---|---|")
    for h in hediffs:
        add("| %s | %s | %s | ×%s | %s |" % (
            h["defName"], h.get("triggerNeed", "—"), fmt(float(h.get("triggerBelow", 0)), 2),
            fmt(float(h.get("efficiency", 1)), 2), fmt(float(h.get("moodOffset", 0)), 2)))
    add("")
    add("效率乘数进属性管道：`结果 = (基础 + Σoffset) × Πfactor`。")
    add("")

    # ---- 7 工种 ----
    add("## 7 工种")
    add("")
    add("| 工种 | naturalPriority | 顺序 |")
    add("|---|---|---|")
    for w in sorted(work_types, key=lambda x: -float(x.get("naturalPriority", 0))):
        add("| %s | %s | %s |" % (w["defName"], fmt(float(w.get("naturalPriority", 0)), 0),
                                  fmt(float(w.get("order", 0)), 0)))
    add("")
    add("优先级 0 = 关闭，1 最高 … 4 最低，默认 3；初始最多激活 6 个工种。")
    add("")

    # ---- 8 平衡观察 ----
    add("## 8 平衡观察")
    add("")
    add("由上面数值直接推导，用来判断节奏是否合理：")
    add("")
    hunger = need_map.get("Hunger", {})
    rest = need_map.get("Rest", {})
    if hunger and decay_scale:
        per_s = float(hunger["decayRate"]) * decay_scale
        cycle_work = (1.0 - float(hunger.get("seekBelow", 0))) / per_s
        eat_seconds = 2.5
        duty = eat_seconds / (cycle_work + eat_seconds) * 100
        add("- **饥饿循环**：满到需要进食 %s 秒，取食机用 %s 秒 → 进食占约 %s%% 的时间。"
            % (fmt(cycle_work, 0), fmt(eat_seconds, 1), fmt(duty, 1)))
    if rest and decay_scale:
        per_s = float(rest["decayRate"]) * decay_scale
        cycle = (1.0 - float(rest.get("seekBelow", 0))) / per_s
        # Bed 的 Rest 恢复速率（Def 驱动）：从见底阈值睡回满足阈值所需秒数
        bed_restore = 0.003
        bed = const_def("Bed")
        if bed is not None:
            bed_restore = float((bed.get("restoreNeeds", {}) or {}).get("Rest", bed_restore))
        nap_fill = (float(rest.get("satisfiedAt", 0.9)) - float(rest.get("seekBelow", 0.4))) / bed_restore
        add("- **睡眠循环**：满到需要睡 %s 秒（16 游戏小时见底）；从见底睡回满足阈值 %s 秒（≈8 游戏小时），"
            "剩余时长不会空站。"
            % (fmt(cycle, 0), fmt(nap_fill, 0)))
    if hunger and decay_scale and walk_speed:
        per_s = float(hunger["decayRate"]) * decay_scale
        until_empty = 1.0 / per_s
        add("- **移动预算**：满饥饿到见底 %s 秒，按 %s 米/秒可走 %s 米（约 %s 格），"
            "够横穿演示船 %s 次；饿着找饭吃来得及，但走远路会来不及。"
            % (fmt(until_empty, 0), fmt(walk_speed, 1), fmt(until_empty * walk_speed, 0),
               fmt(until_empty * walk_speed, 0), fmt(until_empty * walk_speed / 17.0, 1)))
    add("- **开局物资**：材料 60，够建 %d 张床或 %d 台反应堆。" % (
        int(60 / 2), int(60 / 20)))
    add("- **一座床**：2 材料、40 工时，名义 %s 秒建完。" % fmt(40.0 / speed, 1))
    add("")
    add("## 技能成长与建造品质")
    add("")
    xp_table = rules.get("xpTable", [])
    xp_per_work = float(rules.get("xpPerWork", 16.0))
    add("- **经验表**：RimWorld 21 级累计表，0 级 0 → 20 级 %s 经验；所有能力轴共用。" % (
        fmt(float(xp_table[-1]), 0) if xp_table else "—"))
    if xp_table and xp_per_work > 0:
        for lvl in (6, 10, 20):
            need = float(xp_table[lvl]) / xp_per_work
            add("- **%d 级**：%s 工时 ≈ %s 个中等结构（工时 60），按基准 0 级起算。" % (
                lvl, fmt(need, 0), fmt(need / 60.0, 0)))
    interest_xp = rules.get("interestXp", [0.35, 1.0, 1.5])
    add("- **学习兴趣**：无 ×%s / 好奇 ×%s / 狂热 ×%s，只影响经验倍率，不影响工作速度。" % (
        fmt(float(interest_xp[0]), 2), fmt(float(interest_xp[1]), 2), fmt(float(interest_xp[2]), 2)))
    add("- **建造品质**：%s + %s × 等级 ± %s，夹 [%s, %s]；只对带 `restoreNeeds` 的设施生效，"
        "需求恢复速率等比例缩放。" % (
            fmt(float(rules.get("qualityBase", 0.75)), 2),
            fmt(float(rules.get("qualityPerLevel", 0.025)), 3),
            fmt(float(rules.get("qualityJitter", 0.08)), 2),
            fmt(float(rules.get("qualityMin", 0.6)), 2),
            fmt(float(rules.get("qualityMax", 1.2)), 2)))
    add("- **品质档位**：粗糙 <0.85 / 普通 0.85 / 良好 0.95 / 优良 1.05 / 卓越 1.15。")
    add("- **不做**：日经验上限、10 级以上衰减、品质影响容量；兴趣加成心情已在第 3 阶段补上。")
    add("")
    add("## 想法与心情")
    add("")
    offsets = [float(t.get("moodOffset", 0.0)) for t in thoughts]
    if offsets:
        add("- **想法条目**：%d 条 `ThoughtDef`，心情偏移 %+.2f ~ %+.2f（0–1 制，RimWorld 100 制 ÷100）。" % (
            len(offsets), min(offsets), max(offsets)))
    add("- **同组互斥**：同 `group` 只取 |mood| 最大的一条；组内多层按 `stackFactor` 递减，最多 `stackLimit` 层（默认 0.75）。")
    smooth = const("view/game_screen.gd", "MOOD_SMOOTH_RATE") or 0.05
    add("- **心情平滑**：目标心情立即变动，当前心情以 %s /秒逼近（约 %s 秒走完 1.0）。" % (
        fmt(smooth, 2), fmt(1.0 / smooth, 0)))
    add("- **崩溃临界**：轻度 %s / 中度 %s / 重度 %s，只做提示，不触发事件。" % (
        fmt(const("view/game_screen.gd", "BREAK_MINOR") or 0.35, 2),
        fmt(const("view/game_screen.gd", "BREAK_MAJOR") or 0.20, 2),
        fmt(const("view/game_screen.gd", "BREAK_EXTREME") or 0.05, 2)))
    add("- **美观 6 档**：单设施 = 基础美观 `beauty` × 材质 `beautyMult` × 耐久度(hp/上限) × "
        "同舱其他建筑 `beautyAura` 连乘(夹 0.6~1.8)；舱美观 = clamp(0.5 + Σ/舱格数 × 0.5, 0, 1)，"
        "阈值 0.85/0.70/0.58/0.42/0.30/0.15，心情 %+.2f ~ %+.2f（同组 `beauty` 取最强）。" % (0.15, -0.15))
    add("- **社交 3 条**：有人作伴 +0.03（同舱≥1）、孤身入眠 −0.04（睡着且同舱 0 人）、"
        "拥挤不堪 −0.05（同舱≥5）；同组 `social` 取最强。")
    add("- **疼痛 4 档**：全身疼痛 = Σ `HediffDef.pain`，阈值 0.01/0.15/0.40/0.80，"
        "心情 −0.05/−0.10/−0.15/−0.20；**hediff.moodOffset 不再直接计入心情**，避免双重扣分。")
    add("- **睡眠补正不计衣物**：`sleep_cold` / `sleep_hot` 用不含保暖的体感温度判定（wiki 同规则）。")
    add("- **睡眠时心情条锁定**：睡着时 mood / mood_target / mood_state 全部冻结，醒来恢复平滑；"
        "活跃想法照常刷新供面板显示。")
    add("- **概率式点燃**：每 tick 对每个可燃层算 `p = clamp((舱温 − 建筑 ignitionC) × %s, 0, %s) × 步长`；"
        "阈值为建筑自身属性（按材质填），代码不写死温度。燃烧格按 %s 点/秒扣耐久并产热。" % (
            fmt(float(trules.get("ignitionChancePerDegree", 0.02)), 3),
            fmt(float(trules.get("ignitionChanceMax", 0.35)), 2),
            fmt(float(trules.get("ignitionDamagePerSec", 8.0)), 1)))
    add("")

    # ---- 材质与火势 ----
    add("## 材质、火势与破舱")
    add("")
    add("| 材质 | 美观乘数 | 造价资源 | 造价倍率 | 燃点 | 应用 |")
    add("|---|---|---|---|---|---|")
    usage = {
        "Fabric": "床品软装", "Polymer": "储物 / 膏体机", "Glass": "观景窗",
        "Steel": "墙 / 基架 / 门 / 金属设备", "Alloy": "生命维持设备",
    }
    for m in materials:
        add("| %s | %s | %s | %s | %s °C | %s |" % (
            m["defName"], fmt(float(m["beautyMult"]), 2), m["costResource"],
            fmt(float(m["costMult"]), 2), fmt(float(m["ignitionC"]), 0),
            usage.get(m["defName"], "—")))
    add("")
    add("- **金属燃烧**：墙(`HullWall`)与基架(`StandardFrame`/`ReinforcedFrame`)为 Steel，`flammable=true`、"
        "燃点 %s °C，与金属设备同燃点；烧毁任一格即标记舱体漏气。" % fmt(72, 0))
    add("- **火势蔓延**：燃烧格每格 %s 档热源 → 舱温上升 → 逐级点燃更高燃点材质（织物→聚合物→玻璃→钢→合金）；"
        "邻舱经 `conduction_delta` 传导，通风孔走 `ventShare=%s` 加速。" % (
            fmt(float(trules.get("fireHeatPerStructure", 2.0)), 1),
            fmt(float(trules.get("ventShare", 0.9)), 2)))
    add("- **破舱灭火**：漏气舱目标温度直接指 −270°C、速率 %s °C/秒；`_refresh_oxygen_supply` 剔除该舱 → "
        "无氧环境无法燃烧 → 火熄灭。破舱是蔓延的终止条件，不设火势天花板。" % (
            fmt(float(trules.get("breachCoolRate", 20.0)), 0)))
    add("- **搬运守恒**：入队只验料(含队列预留)不扣料 → 乘员到仓储逐趟 `manual_carry` 把实物搬到工地 → "
        "完工从工地消耗；取消/作废/拆除不散地返还、不凭空生成，杜绝刷物品。")
    add("- **不做**：灭火工种与灭火行为、乘员烧伤、火跨真空格、材质合成配方、燃烧耗氧、"
        "美观/社交/疼痛想法的记忆型事件、精神崩溃与灵感事件、屋顶分类、食物冷藏、中暑/低温症。")
    add("")

    add("调参建议：改 `decayRate` 动整体节奏，改 `seekBelow` 动「什么时候去」，"
        "改 `restoreNeeds` 动「回多快」，改 `xpPerWork` 动成长速度，四者互不影响。")
    add("")

    with io.open(OUT, "w", encoding="utf-8", newline="\n") as f:
        f.write("\n".join(lines))
    print("写出 %s（%d 行）" % (OUT, len(lines)))


if __name__ == "__main__":
    main()
