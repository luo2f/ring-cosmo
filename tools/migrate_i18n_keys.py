#!/usr/bin/env python3
"""
Ring Cosmo Def 明文 → i18n key 批量迁移脚本（幂等，可重复运行）。

行为：
  1. 扫描 defs/ 与 mods/*/defs/ 下所有 Def JSON 数组
  2. 对 label/description 字段：若为合法 i18n key 则跳过；若为明文则
     生成 def.<DefType>.<defName>.<field> 并回填 Def，同时把明文存入 zh_CN.json
  3. en.json 对新 key 填 ""（空串，运行时按回退链取 zh_CN）
  4. 不碰 mod.json 的 description（清单字段，非 Def i18n 字段）

用法：
  python3 tools/migrate_i18n_keys.py            # 执行迁移
  python3 tools/migrate_i18n_keys.py --dry-run  # 只报告改动，不写文件
"""

import argparse
import json
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DEFS_DIR = os.path.join(ROOT, "defs")
MODS_DIR = os.path.join(ROOT, "mods")
LANG_DIR = os.path.join(ROOT, "lang")
SCHEMA_PATH = os.path.join(DEFS_DIR, "_schema.json")
ZH_PATH = os.path.join(LANG_DIR, "zh_CN.json")
EN_PATH = os.path.join(LANG_DIR, "en.json")

FIELDS = ("label", "description")


def load_json(path):
    with open(path, "r", encoding="utf-8") as f:
        return json.load(f)


def save_json(path, data):
    with open(path, "w", encoding="utf-8") as f:
        json.dump(data, f, ensure_ascii=False, indent=2)
        f.write("\n")


def find_def_files():
    files = []
    for base, recursive in ((DEFS_DIR, True), (MODS_DIR, True)):
        if not os.path.isdir(base):
            continue
        for dirpath, _, names in os.walk(base):
            # 只取 defs 目录内的 json，跳过 mod.json 与 schema
            if "defs" not in dirpath.replace("\\", "/").split("/"):
                continue
            for n in sorted(names):
                if n.endswith(".json") and not n.startswith("_"):
                    files.append(os.path.join(dirpath, n))
    return sorted(set(files))


def main():
    ap = argparse.ArgumentParser(description="Def 明文 → i18n key 批量迁移")
    ap.add_argument("--dry-run", action="store_true")
    args = ap.parse_args()

    schema = load_json(SCHEMA_PATH)
    cfg = schema.get("$i18n", {})
    key_re = re.compile(cfg.get("keyPattern", r"^(def|ui|event)\."))

    zh = load_json(ZH_PATH)
    en = load_json(EN_PATH)
    zh_strings = zh["strings"]
    en_strings = en["strings"]

    migrated = 0
    conflicts = []
    for path in find_def_files():
        data = load_json(path)
        if not isinstance(data, list):
            continue
        changed = False
        for d in data:
            if not isinstance(d, dict):
                continue
            def_type = d.get("def_type")
            def_name = d.get("defName")
            if not def_type or not def_name:
                continue
            for field in FIELDS:
                if field not in d:
                    continue
                value = d[field]
                if not isinstance(value, str):
                    continue
                if key_re.match(value):
                    continue  # 已是 key，幂等跳过
                # 明文 → key
                key = f"def.{def_type}.{def_name}.{field}"
                if key in zh_strings:
                    conflicts.append(f"{key}: 已存在译文 {zh_strings[key]!r}，新明文 {value!r}")
                    continue
                zh_strings[key] = value
                en_strings[key] = ""
                d[field] = key
                migrated += 1
                changed = True
        if changed and not args.dry_run:
            save_json(path, data)

    if conflicts:
        print("冲突（未迁移）:")
        for c in conflicts:
            print("  ! " + c)

    if not args.dry_run:
        save_json(ZH_PATH, zh)
        save_json(EN_PATH, en)

    mode = "[dry-run] " if args.dry_run else ""
    print(f"{mode}迁移完成: {migrated} 处明文 → i18n key")
    print(f"{mode}zh_CN key 总数: {len(zh_strings)} / en key 总数: {len(en_strings)}")
    if conflicts:
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
