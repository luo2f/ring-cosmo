#!/usr/bin/env python3
"""
Ring Cosmo 程序化叙事抽词原型（独立运行，不依赖 Godot）。

读取 lang/wordbanks/ 下的四类词库，解析模板中的类型化占位符
{词性:domain:tone[:intensity=N][#去重组]}，按三维标签过滤候选词并抽词替换。

用法：
  python3 tools/narrative.py                       # 每个模板各生成一句
  python3 tools/narrative.py --template t_ship_approach_rich --n 5
  python3 tools/narrative.py --seed 42             # 固定随机种子，可复现
  python3 tools/narrative.py --intensity           # 强度公式批量验证（财富×叙事者×难度）
  python3 tools/narrative.py --compare-storytellers # 三叙事者行为对比
"""

import argparse
import json
import math
import os
import random
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
WB_DIR = os.path.join(ROOT, "lang", "wordbanks")
POS_FILES = {
    "名词": "nouns.json",
    "形容词": "adjectives.json",
    "副词": "adverbs.json",
    "动词": "verbs.json",
}
# 类型化占位符：{词性:domain:tone[:intensity=N][#tag]}
PLACEHOLDER_RE = re.compile(r"\{([^{}:#]+):([^{}:#]+):([^{}:#]+?)(?::intensity=([0-9]+))?(#[^{}]+)?\}")


def load_json(path):
    with open(path, "r", encoding="utf-8") as f:
        return json.load(f)


def load_wordbanks():
    banks = {}
    for pos, fname in POS_FILES.items():
        data = load_json(os.path.join(WB_DIR, fname))
        banks[pos] = data["words"]
    return banks


def load_templates():
    data = load_json(os.path.join(WB_DIR, "narrative_templates.json"))
    return {t["id"]: t for t in data["templates"]}


def match_word(word, pos, domain, tone, intensity, locale="zh_CN"):
    if word.get("domain") not in (domain, "general"):
        return False
    if word.get("tone") != tone:
        return False
    if intensity is not None and word.get("intensity") != int(intensity):
        return False
    return True


def pick(banks, pos, domain, tone, intensity, rng, used_ids):
    candidates = [w for w in banks.get(pos, []) if match_word(w, pos, domain, tone, intensity) and w["id"] not in used_ids]
    if not candidates:
        raise ValueError(f"候选词池为空: {{{pos}:{domain}:{tone}" + (f":intensity={intensity}" if intensity else "") + "}}")
    return rng.choice(candidates)


def render(text, banks, rng):
    used = {}
    result = text

    def repl(m):
        pos, domain, tone, intensity, tag = m.group(1), m.group(2), m.group(3), m.group(4), m.group(5)
        key = f"{pos}:{domain}:{tone}:{intensity or ''}"
        used_ids = used.get(key, set())
        word = pick(banks, pos, domain, tone, intensity, rng, used_ids)
        if tag:  # 带 #tag 的去重组：同 key 后续抽词避开已用
            used.setdefault(key, set()).add(word["id"])
        return word["term"]

    prev = None
    while prev != result:
        prev = result
        result = PLACEHOLDER_RE.sub(repl, result)
    return result


DEFS_DIR = os.path.join(ROOT, "defs")


def load_defs(subdir, name):
    """读 defs/<subdir>/<name>.json，返回 def 列表。"""
    with open(os.path.join(DEFS_DIR, subdir, name + ".json"), "r", encoding="utf-8") as f:
        return json.load(f)


def wealth_factor(wealth, scale=100.0):
    """财富→强度因子：1 + log10(1+wealth/scale)，平滑增长，反惩罚设计。
    wealth=0→1.0, 100→1.30, 1000→2.0, 10000→2.7。"""
    return 1.0 + math.log10(1.0 + wealth / scale)


def event_intensity(wealth, storyteller, difficulty=1.0, scale=100.0):
    """强度三因子：财富因子 × 叙事者倍率 × 难度系数。
    storyteller: StorytellerDef dict（取 intensityMultiplier）。
    """
    return wealth_factor(wealth, scale) * storyteller.get("intensityMultiplier", 1.0) * difficulty


def mode_intensity():
    """强度公式批量验证：财富 × 三叙事者 × 三难度。"""
    storytellers = load_defs("content", "storytellers")
    wealths = [0, 50, 100, 300, 1000, 3000]
    diffs = [0.7, 1.0, 1.5]
    print("=== 事件强度 = 财富因子 × 叙事者倍率 × 难度系数 ===\n")
    print("财富因子: 1 + log10(1 + wealth/100)  —— 平滑增长，避免造得好多被罚")
    print("叙事者倍率: " + ", ".join(
        f"{s['defName']}={s.get('intensityMultiplier',1.0)}" for s in storytellers))
    print(f"难度系数: {diffs}\n")
    for diff in diffs:
        print(f"--- 难度 {diff} ---")
        header = f"{'财富':<8}{'财富因子':<10}" + "".join(
            f"{s['defName']:<12}" for s in storytellers)
        print(header)
        for w in wealths:
            wf = wealth_factor(w)
            cells = "".join(f"{event_intensity(w, s, diff):<12.2f}" for s in storytellers)
            print(f"{w:<8}{wf:<10.2f}{cells}")
        print()


def mode_compare_storytellers():
    """三叙事者行为对比：节奏曲线、事件偏好、强度倍率。"""
    storytellers = load_defs("content", "storytellers")
    events = load_defs("content", "events")
    categories = sorted({e["category"] for e in events})
    print("=== 三叙事者行为对比 ===\n")
    print(f"{'叙事者':<12}{'强度倍率':<10}{'节奏曲线(5阶段)':<28}{'事件偏好'}")
    for s in storytellers:
        curve = "/".join(f"{v:.1f}" for v in s.get("rhythmCurve", []))
        bias = s.get("eventBias", {})
        bias_s = ", ".join(f"{k}×{v}" for k, v in sorted(bias.items())) or "无"
        print(f"{s['defName']:<12}{s.get('intensityMultiplier',1.0):<10}{curve:<28}{bias_s}")
    print("\n--- 事件类别在各叙事者下的有效权重（weight × 偏好）---")
    print(f"{'类别':<10}" + "".join(f"{s['defName']:<12}" for s in storytellers))
    for cat in categories:
        cells = []
        for s in storytellers:
            bias = s.get("eventBias", {}).get(cat, 1.0)
            base = sum(e["weight"] for e in events if e["category"] == cat)
            cells.append(f"{base * bias:<12.1f}")
        print(f"{cat:<10}" + "".join(cells))
    print("\n注：偏好缺省=1.0；有效权重仅示意相对倾向，非最终抽取概率（未含 minWealth 与随机归一化）。")


def main():
    ap = argparse.ArgumentParser(description="Ring Cosmo 叙事抽词原型")
    ap.add_argument("--template", help="只生成指定 id 的模板")
    ap.add_argument("--n", type=int, default=1, help="每条模板生成几句")
    ap.add_argument("--seed", type=int, help="随机种子（可复现）")
    ap.add_argument("--intensity", action="store_true", help="强度公式批量验证")
    ap.add_argument("--compare-storytellers", action="store_true", help="三叙事者行为对比")
    args = ap.parse_args()

    if args.intensity:
        mode_intensity()
        return 0
    if args.compare_storytellers:
        mode_compare_storytellers()
        return 0

    banks = load_wordbanks()
    templates = load_templates()
    rng = random.Random(args.seed)

    targets = [templates[args.template]] if args.template else list(templates.values())
    for t in targets:
        print(f"[{t['id']}] 模板: {t['text']}")
        for _ in range(args.n):
            try:
                print("  → " + render(t["text"], banks, rng))
            except ValueError as e:
                print("  ✗ " + str(e))
        print()


if __name__ == "__main__":
    sys.exit(main())
