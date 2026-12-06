#!/usr/bin/env python3
"""
Ring Cosmo Def → Godot 4 资源转换器（打通数据层到引擎的桥）。

把 defs/ 下所有 JSON Def 转成 Godot 4 可直接加载的 Resource：
  - 每个 Def  → 一个 .tres 文本资源（DefResource 自定义 Resource 脚本）
  - 生成 def_index.gd（defName → 资源路径 的静态索引，供 DefDatabase 加载）
  - 生成 DefResource.gd（Resource 脚本定义，字段对齐 schema）
  - 生成 def_manifest.json（机器可读清单：类型分布、数量、路径）

设计原则：
  - 数据与 Node 分离：产出的是纯 Resource，运行时由 DefDatabase 加载，不挂场景。
  - 保真：Def 的字段原样写入 .tres 的 data 字典；i18n key 不翻译。
  - 可复现：固定排序，重复运行产出一致。

用法：
  python3 tools/def_to_godot.py                    # 导出到 build/godot/
  python3 tools/def_to_godot.py --out <目录>       # 指定输出目录
  python3 tools/def_to_godot.py --dry-run          # 只统计不写文件
"""

import argparse
import json
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DEFS_DIR = os.path.join(ROOT, "defs")
SCHEMA_PATH = os.path.join(DEFS_DIR, "_schema.json")


def load_json(path):
    with open(path, "r", encoding="utf-8") as f:
        return json.load(f)


def find_def_files(base):
    out = []
    if not os.path.isdir(base):
        return out
    for dirpath, _, filenames in os.walk(base):
        for name in sorted(filenames):
            if name.endswith(".json") and not name.startswith("_"):
                out.append(os.path.join(dirpath, name))
    return sorted(out)


def collect_defs(schema_types):
    """返回 [(def, source_file)]，按 defName 排序，跳过 schema。"""
    collected = []
    for path in find_def_files(DEFS_DIR):
        data = load_json(path)
        if not isinstance(data, list):
            continue
        for d in data:
            if isinstance(d, dict) and d.get("def_type") in schema_types and d.get("defName"):
                collected.append((d, path))
    collected.sort(key=lambda t: t[0]["defName"])
    return collected


# Godot Resource 脚本模板（字段用 data 字典承载，避免为每个类型写死字段）
RESOURCE_GD = '''## Ring Cosmo Def 资源基类（自动生成，勿手改）
## 所有 Def 统一用一个 DefResource 承载；具体字段放 data 字典。
## 这样 schema 增字段时无需改 Resource 脚本，数据层保持面向 Mod。
extends Resource
class_name DefResource

@export var def_name: String = ""
@export var def_type: String = ""
@export var data: Dictionary = {}

func get_field(key: String, default = null):
    return data.get(key, default)
'''

# GDScript 字面量转义：JSON 字符串与 GDScript 双引号规则基本一致（\" \\ \n \t）
def gd_str(s):
    out = json.dumps(s, ensure_ascii=False)
    return out


def def_to_tres(d):
    """把一个 Def 转成 Godot .tres 文本资源。"""
    lines = [
        "[gd_resource type=\"Resource\" load_steps=2 format=3]",
        "",
        "[ext_resource type=\"Script\" path=\"res://defs/DefResource.gd\" id=\"1_defres\"]",
        "",
        "[resource]",
        "script = ExtResource(\"1_defres\")",
        f"def_name = {gd_str(d['defName'])}",
        f"def_type = {gd_str(d['def_type'])}",
    ]
    # data 字典逐字段写出，键排序保证可复现
    items = []
    for k in sorted(d.keys()):
        if k in ("defName", "def_type"):
            continue
        items.append(f"\t{gd_str(k)}: {gd_str(d[k])},")
    if items:
        lines.append("data = {")
        lines.extend(items)
        lines.append("}")
    else:
        lines.append("data = {}")
    return "\n".join(lines) + "\n"


def build_index_gd(index):
    """生成 defName → 资源路径 的静态索引脚本。"""
    lines = [
        "## Ring Cosmo Def 资源索引（自动生成，勿手改）",
        "## defName → res:// 路径；DefDatabase 启动时会遍历加载。",
        "const INDEX: Dictionary = {",
    ]
    for name in sorted(index.keys()):
        lines.append(f"\t{gd_str(name)}: {gd_str(index[name])},")
    lines.append("}")
    lines.append("")
    return "\n".join(lines)


def main():
    ap = argparse.ArgumentParser(description="Def → Godot 4 资源转换器")
    ap.add_argument("--out", default=os.path.join(ROOT, "build", "godot"),
                    help="输出目录（默认 build/godot/）")
    ap.add_argument("--dry-run", action="store_true", help="只统计不写文件")
    args = ap.parse_args()

    schema = load_json(SCHEMA_PATH)
    schema_types = schema.get("types", {})
    collected = collect_defs(schema_types)

    # 唯一性检查（重复 defName 不能导出）
    seen = {}
    dup = []
    for d, path in collected:
        n = d["defName"]
        if n in seen:
            dup.append(n)
        seen[n] = path
    if dup:
        print(f"✗ 存在重复 defName，拒绝导出: {sorted(set(dup))}")
        return 1

    # 统计
    type_count = {}
    for d, _ in collected:
        type_count[d["def_type"]] = type_count.get(d["def_type"], 0) + 1

    print("Ring Cosmo Def → Godot 4 资源转换器")
    print(f"  待转换 Def: {len(collected)} 个 / {len(type_count)} 种类型")
    for t in sorted(type_count):
        print(f"    {t:<22}{type_count[t]}")
    if args.dry_run:
        print("\n[dry-run] 未写任何文件")
        return 0

    out = args.out
    res_dir = os.path.join(out, "defs")
    os.makedirs(res_dir, exist_ok=True)

    # 写 Resource 脚本
    with open(os.path.join(out, "DefResource.gd"), "w", encoding="utf-8") as f:
        f.write(RESOURCE_GD)

    # 写每个 Def 的 .tres，文件名用 defName（Godot 资源路径）
    index = {}
    for d, path in collected:
        fname = d["defName"] + ".tres"
        with open(os.path.join(res_dir, fname), "w", encoding="utf-8") as f:
            f.write(def_to_tres(d))
        index[d["defName"]] = f"res://defs/{fname}"

    # 写索引脚本
    with open(os.path.join(out, "def_index.gd"), "w", encoding="utf-8") as f:
        f.write(build_index_gd(index))

    # 写清单
    manifest = {
        "total": len(collected),
        "typeCount": type_count,
        "resourceDir": "res://defs/",
        "defs": {d["defName"]: {"type": d["def_type"], "path": index[d["defName"]]}
                 for d, _ in collected},
    }
    with open(os.path.join(out, "def_manifest.json"), "w", encoding="utf-8") as f:
        json.dump(manifest, f, ensure_ascii=False, indent=2)

    print(f"\n✓ 导出完成 → {out}")
    print(f"  DefResource.gd   资源基类")
    print(f"  defs/*.tres       {len(collected)} 个资源")
    print(f"  def_index.gd     defName→路径索引")
    print(f"  def_manifest.json 清单")
    return 0


if __name__ == "__main__":
    sys.exit(main())
