#!/usr/bin/env python3
"""
Ring Cosmo 舰船程序生成原型（独立运行，不依赖 Godot）——验证形容词系数反馈。

流程（先掷形容词 → 系数决定预算 → 再生成内容）：
  1. 读 ShipGenRuleDef（scale 决定基准预算）
  2. 按 tone/intensity 约束从 ship 域形容词抽一个（可指定，便于对比）
  3. 用 wealthMultiplier / equipmentMultiplier 乘基准预算 → 实际财富与装备数
  4. 按预算生成舱室 / 装备 / 货物清单（requiredRooms 必放，其余按预算补）

用法：
  python3 tools/shipgen.py                                  # 每规则各生成一艘
  python3 tools/shipgen.py --rule RaiderSkiff --adj a_ship_gutted
  python3 tools/shipgen.py --compare                        # 对比模式：同规则不同形容词的财富差异
  python3 tools/shipgen.py --compare --all                  # 所有规则横向对比
  python3 tools/shipgen.py --batch                          # 批量：每规则×每形容词各生成一艘
  python3 tools/shipgen.py --batch --out out/ships.json     # 批量并导出 JSON
  python3 tools/shipgen.py --seed 7
"""

import argparse
import json
import os
import random
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DEFS_DIR = os.path.join(ROOT, "defs")
WB_DIR = os.path.join(ROOT, "lang", "wordbanks")

# scale → 基准（财富预算，装备槽位上限）
SCALE_BASE = {
    "small": {"wealth": 40, "equipment": 3},
    "medium": {"wealth": 80, "equipment": 6},
    "large": {"wealth": 150, "equipment": 10},
}
# 装备/货物候选池（简化，仅验证数量随预算变化）
EQUIPMENT_POOL = [
    ("制氧机", 8), ("水循环器", 7), ("反应堆", 30), ("引擎", 25),
    ("炮塔", 12), ("导航台", 6), ("床", 2), ("储物柜", 3),
]
CARGO_POOL = ["矿石", "维生补给", "零件", "燃料", "医药品"]


def load_json(path):
    with open(path, "r", encoding="utf-8") as f:
        return json.load(f)


def load_rules():
    data = load_json(os.path.join(DEFS_DIR, "content", "ship_rules.json"))
    return {r["defName"]: r for r in data}


def load_ship_adjectives():
    data = load_json(os.path.join(WB_DIR, "adjectives.json"))
    return [w for w in data["words"] if w.get("domain") == "ship"]


def pick_adjective(adjs, rng, tone=None, intensity=None):
    pool = [a for a in adjs
            if (tone is None or a["tone"] == tone)
            and (intensity is None or a["intensity"] == intensity)]
    if not pool:
        raise ValueError(f"无匹配形容词: tone={tone} intensity={intensity}")
    return rng.choice(pool)


def generate(rule, adj, rng):
    scale = rule["scale"]
    base = SCALE_BASE[scale]
    wealth_base = rule.get("wealthBase", base["wealth"])
    equip_base = rule.get("equipmentBase", base["equipment"])
    wealth = round(wealth_base * adj["wealthMultiplier"])
    equip_slots = max(1, round(equip_base * adj["equipmentMultiplier"]))

    required = list(rule["requiredRooms"])
    # 装备：按槽位数从候选池抽（允许重复取不同项，池不足则循环）
    equipment = [rng.choice(EQUIPMENT_POOL) for _ in range(equip_slots)]
    equip_cost = sum(c for _, c in equipment)
    # 货物：用剩余财富预算按件折算（简化：每件 5 财富）
    cargo_budget = max(0, wealth - equip_cost)
    cargo_count = cargo_budget // 5
    cargo = [rng.choice(CARGO_POOL) for _ in range(cargo_count)]

    return {
        "rule": rule["defName"],
        "scale": scale,
        "adjective": adj["term"],
        "adj_id": adj["id"],
        "wealthMultiplier": adj["wealthMultiplier"],
        "equipmentMultiplier": adj["equipmentMultiplier"],
        "wealth": wealth,
        "equip_slots": equip_slots,
        "rooms": required,
        "equipment": equipment,
        "cargo": cargo,
    }


def show(r):
    print(f"[{r['rule']} / {r['scale']}]  adjective={r['adjective']} "
          f"(wealth×{r['wealthMultiplier']}, equip×{r['equipmentMultiplier']})")
    print(f"  财富={r['wealth']}  装备槽={r['equip_slots']}  货物={len(r['cargo'])}件")
    print(f"  舱室: {', '.join(r['rooms'])}")
    print(f"  装备: {', '.join(f'{n}({c})' for n, c in r['equipment']) or '无'}")
    print(f"  货物: {', '.join(r['cargo']) or '无'}")


def main():
    ap = argparse.ArgumentParser(description="舰船生成原型（形容词系数反馈）")
    ap.add_argument("--rule", help="只生成指定规则")
    ap.add_argument("--adj", help="指定形容词 id（便于对比）")
    ap.add_argument("--compare", action="store_true", help="对比模式：同规则每形容词各生成一艘")
    ap.add_argument("--all", action="store_true", help="配合 --compare：横向对比所有规则")
    ap.add_argument("--batch", action="store_true", help="批量：每规则×每形容词各生成一艘")
    ap.add_argument("--out", help="批量结果导出为 JSON 文件")
    ap.add_argument("--tone", choices=["positive", "negative", "neutral"])
    ap.add_argument("--intensity", type=int, choices=[1, 2, 3])
    ap.add_argument("--seed", type=int)
    args = ap.parse_args()

    rules = load_rules()
    adjs = load_ship_adjectives()
    rng = random.Random(args.seed)

    if args.compare:
        if args.all:
            # 所有规则横向对比：每个规则用同一组形容词，输出财富区间
            print("=== 横向对比：所有 ShipGenRuleDef × 形容词 ===\n")
            print(f"{'规则':<20}{'scale':<9}{'财富区间':<16}{'装备槽区间':<14}{'样本数'}")
            for rule in sorted(rules.values(), key=lambda r: r["defName"]):
                rows = [generate(rule, adj, rng) for adj in adjs]
                ws = [r["wealth"] for r in rows]
                es = [r["equip_slots"] for r in rows]
                print(f"{rule['defName']:<20}{rule.get('scale',''):<9}"
                      f"{f'{min(ws)}~{max(ws)}':<16}{f'{min(es)}~{max(es)}':<14}{len(rows)}")
            return 0
        rule = rules[args.rule] if args.rule else rules["RaiderSkiff"]
        print(f"=== 对比：{rule['defName']}（{rule['scale']}）在不同形容词下的财富 ===\n")
        rows = []
        for adj in sorted(adjs, key=lambda a: a["wealthMultiplier"]):
            r = generate(rule, adj, rng)
            rows.append((r["adjective"], r["wealthMultiplier"], r["wealth"], r["equip_slots"], len(r["cargo"])))
        print(f"{'形容词':<12}{'财富系数':<10}{'实际财富':<10}{'装备槽':<8}{'货物件数'}")
        for name, wm, wealth, slots, cargo in rows:
            print(f"{name:<12}{wm:<10}{wealth:<10}{slots:<8}{cargo}")
        return 0

    if args.batch:
        # 批量：每规则 × 每形容词
        results = []
        targets = [rules[args.rule]] if args.rule else list(rules.values())
        for rule in targets:
            for adj in adjs:
                results.append(generate(rule, adj, rng))
        print(f"批量生成 {len(results)} 艘（{len(targets)} 规则 × {len(adjs)} 形容词）")
        counts = {}
        for r in results:
            counts[r["rule"]] = counts.get(r["rule"], 0) + 1
        for rule in sorted(counts):
            print(f"  {rule:<20}{counts[rule]}")
        if args.out:
            out_dir = os.path.dirname(os.path.abspath(args.out))
            if out_dir:
                os.makedirs(out_dir, exist_ok=True)
            with open(args.out, "w", encoding="utf-8") as f:
                json.dump(results, f, ensure_ascii=False, indent=2)
            print(f"\n✓ 已导出 → {args.out}")
        return 0

    targets = [rules[args.rule]] if args.rule else list(rules.values())
    for rule in targets:
        if args.adj:
            adj = next((a for a in adjs if a["id"] == args.adj), None)
            if not adj:
                print(f"✗ 形容词 id 不存在: {args.adj}")
                return 1
            chosen = [adj]
        else:
            tone = args.tone or (None if rule.get("adjectiveTone", "any") == "any" else rule["adjectiveTone"])
            try:
                chosen = [pick_adjective(adjs, rng, tone, args.intensity)]
            except ValueError as e:
                print(f"✗ {e}")
                return 1
        for adj in chosen:
            show(generate(rule, adj, rng))
        print()
    return 0


if __name__ == "__main__":
    sys.exit(main())
