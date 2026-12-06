#!/usr/bin/env python3
"""
Ring Cosmo 词库校验器（独立运行，不依赖 Godot）。

校验内容：
  1. 四类词库 JSON 语法、domain/tone/intensity 取值合法、id 组内唯一
  2. 词条必填字段齐全、term 非空
  3. 模板占位符语法合法（词性已注册、domain/tone 合法）
  4. 每个模板占位符在词库里有满足约束的候选词（intensity 精确匹配）
  5. 同模板内 #去重组 的候选词数量足够

用法：
  python3 tools/validate_wordbanks.py
  python3 tools/validate_wordbanks.py --json
"""

import argparse
import json
import os
import re
import sys
from collections import Counter

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
WB_DIR = os.path.join(ROOT, "lang", "wordbanks")
POS_FILES = {
    "名词": "nouns.json",
    "形容词": "adjectives.json",
    "副词": "adverbs.json",
    "动词": "verbs.json",
}
VALID_DOMAIN = {"person", "ship", "object", "place", "event", "general"}
VALID_TONE = {"positive", "negative", "neutral"}
PLACEHOLDER_RE = re.compile(r"\{([^{}:#]+):([^{}:#]+):([^{}:#]+?)(?::intensity=([0-9]+))?(#[^{}]+)?\}")
ANY_BRACE_RE = re.compile(r"\{[^{}]*\}")

ERRORS = []
WARNINGS = []


def err(msg):
    ERRORS.append(msg)


def warn(msg):
    WARNINGS.append(msg)


def load_json(path):
    try:
        with open(path, "r", encoding="utf-8") as f:
            return json.load(f)
    except (json.JSONDecodeError, OSError) as e:
        err(f"[读取] {path}: {e}")
        return None


def main():
    global ERRORS, WARNINGS
    ap = argparse.ArgumentParser(description="Ring Cosmo 词库校验器")
    ap.add_argument("--json", action="store_true")
    args = ap.parse_args()
    ERRORS, WARNINGS = [], []

    banks = {}
    all_ids = []
    for pos, fname in POS_FILES.items():
        path = os.path.join(WB_DIR, fname)
        data = load_json(path)
        if not isinstance(data, dict) or "words" not in data:
            err(f"[结构] {path}: 须含 words 数组")
            continue
        banks[pos] = data["words"]
        if not isinstance(data["words"], list):
            err(f"[结构] {path}: words 须为数组")
            continue
        local_ids = []
        for i, w in enumerate(data["words"]):
            where = f"{path}[{i}]"
            if not isinstance(w, dict):
                err(f"[结构] {where}: 词条须为对象")
                continue
            wid = w.get("id")
            if not isinstance(wid, str) or not wid:
                err(f"[字段] {where}: id 缺失")
            else:
                local_ids.append(wid)
                all_ids.append(wid)
            if not isinstance(w.get("term"), str) or not w["term"]:
                err(f"[字段] {where}: term 缺失或为空")
            if w.get("domain") not in VALID_DOMAIN:
                err(f"[标签] {where}: domain {w.get('domain')!r} 非法，须为 {sorted(VALID_DOMAIN)}")
            if w.get("tone") not in VALID_TONE:
                err(f"[标签] {where}: tone {w.get('tone')!r} 非法，须为 {sorted(VALID_TONE)}")
            it = w.get("intensity")
            if not isinstance(it, int) or isinstance(it, bool) or it not in (1, 2, 3):
                err(f"[标签] {where}: intensity {it!r} 非法，须为 1/2/3")
            # 生成系数边界：仅 ship 域形容词允许/必须带系数
            if pos == "形容词":
                is_ship = w.get("domain") == "ship"
                for cf in ("wealthMultiplier", "equipmentMultiplier"):
                    val = w.get(cf)
                    if is_ship:
                        if not isinstance(val, (int, float)) or isinstance(val, bool) or val <= 0:
                            err(f"[系数] {where}: ship 域形容词必须有正数 {cf}，实际 {val!r}")
                    elif cf in w:
                        err(f"[系数] {where}: 非 ship 域形容词不应带 {cf}（系数只作用于舰船生成）")
        dup = [k for k, v in Counter(local_ids).items() if v > 1]
        if dup:
            err(f"[唯一性] {path}: id 重复 {sorted(dup)}")
    global_dup = [k for k, v in Counter(all_ids).items() if v > 1]
    if global_dup:
        err(f"[唯一性] 跨词库 id 重复: {sorted(global_dup)}")

    # 模板校验
    tpl_path = os.path.join(WB_DIR, "narrative_templates.json")
    tpl_data = load_json(tpl_path)
    templates = tpl_data.get("templates", []) if isinstance(tpl_data, dict) else []
    if not isinstance(templates, list):
        err(f"[结构] {tpl_path}: templates 须为数组")
        templates = []
    tpl_ids = []
    for t in templates:
        if not isinstance(t, dict):
            err(f"[结构] {tpl_path}: 模板须为对象")
            continue
        tid = t.get("id", "<无id>")
        tpl_ids.append(tid)
        text = t.get("text", "")
        if not isinstance(text, str) or not text:
            err(f"[字段] {tpl_path}: {tid}.text 缺失")
            continue
        # 所有花括号占位符都须匹配类型化语法
        for m in ANY_BRACE_RE.finditer(text):
            raw = m.group(0)
            if not PLACEHOLDER_RE.fullmatch(raw):
                err(f"[占位符] {tid}: 非法占位符 {raw!r}，须为 {{词性:domain:tone[:intensity=N][#tag]}}")
        # 每个占位符候选池非空
        tag_needs = Counter()
        for m in PLACEHOLDER_RE.finditer(text):
            pos, domain, tone, intensity, tag = m.groups()
            if pos not in POS_FILES:
                err(f"[占位符] {tid}: 未注册词性 {pos!r}")
                continue
            if domain not in VALID_DOMAIN:
                err(f"[占位符] {tid}: 非法 domain {domain!r}")
            if tone not in VALID_TONE:
                err(f"[占位符] {tid}: 非法 tone {tone!r}")
            pool = [w for w in banks.get(pos, [])
                    if w.get("domain") in (domain, "general")
                    and w.get("tone") == tone
                    and (intensity is None or w.get("intensity") == int(intensity))]
            if not pool:
                err(f"[占位符] {tid}: {m.group(0)} 在词库中无候选词")
            if tag:
                tag_needs[(pos, domain, tone, intensity)] += 1
        # 去重组候选数量
        for (pos, domain, tone, intensity), n in tag_needs.items():
            pool = [w for w in banks.get(pos, [])
                    if w.get("domain") in (domain, "general")
                    and w.get("tone") == tone
                    and (intensity is None or w.get("intensity") == int(intensity))]
            if len(pool) < n:
                err(f"[占位符] {tid}: 去重组 {{{pos}:{domain}:{tone}}} 需 {n} 个不同词，候选仅 {len(pool)}")
    tpl_dup = [k for k, v in Counter(tpl_ids).items() if v > 1]
    if tpl_dup:
        err(f"[唯一性] 模板 id 重复: {sorted(tpl_dup)}")

    stats = {
        "wordbanks": len(banks),
        "words": sum(len(v) for v in banks.values()),
        "templates": len(templates),
        "errors": len(ERRORS),
        "warnings": len(WARNINGS),
    }
    if args.json:
        print(json.dumps({"ok": not ERRORS, "errors": ERRORS, "warnings": WARNINGS, "stats": stats},
                         ensure_ascii=False, indent=2))
    else:
        print("Ring Cosmo 词库校验器")
        print(f"  词库: {stats['wordbanks']} 类 / 词条: {stats['words']} / 模板: {stats['templates']}")
        if WARNINGS:
            print(f"\n警告 ({len(WARNINGS)}):")
            for w in WARNINGS:
                print("  - " + w)
        if ERRORS:
            print(f"\n错误 ({len(ERRORS)}):")
            for e in ERRORS:
                print("  x " + e)
            print("\n校验失败")
            return 1
        print("\n校验通过 ✓")
    return 0 if not ERRORS else 1


if __name__ == "__main__":
    sys.exit(main())
