#!/usr/bin/env python3
"""
Ring Cosmo Def 校验器（独立运行，不依赖 Godot）。

校验内容：
  1. JSON 语法与文件结构（顶层须为 Def 数组）
  2. def_type 已注册、必填字段齐全、字段类型正确
  3. const / enum 取值合法
  4. defName 全局唯一
  5. 引用字段（ref / ref_any）指向存在的 defName，且类型匹配
  6. Mod 依赖顺序校验 + Patch 应用（add / replace / remove 模拟）
  7. 错误定位到具体文件与 defName

注：i18n 文本（label/description/messageKey）的 key 合法性与占位符一致性
    由 validate_i18n.py 校验；本工具只校验其字段类型为 string。

用法：
  python3 tools/validate_defs.py                 # 校验 defs/ 与 mods/
  python3 tools/validate_defs.py --no-patch      # 只校验，不应用 Patch
  python3 tools/validate_defs.py --json          # 机器可读输出
"""

import argparse
import json
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DEFS_DIR = os.path.join(ROOT, "defs")
MODS_DIR = os.path.join(ROOT, "mods")
SCHEMA_PATH = os.path.join(DEFS_DIR, "_schema.json")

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
    except json.JSONDecodeError as e:
        err(f"[JSON语法] {path}:{e.lineno}:{e.colno} - {e.msg}")
        return None
    except OSError as e:
        err(f"[读取失败] {path} - {e}")
        return None


def find_json_files(base):
    out = []
    if not os.path.isdir(base):
        return out
    for dirpath, _, filenames in os.walk(base):
        for name in sorted(filenames):
            if name.endswith(".json") and not name.startswith("_"):
                out.append(os.path.join(dirpath, name))
    return sorted(out)


def check_type(value, spec, where):
    """返回 (是否通过, 标准化后的错误描述)。"""
    t = spec.get("type")
    ok = True
    if t == "string":
        ok = isinstance(value, str)
    elif t == "number":
        ok = isinstance(value, (int, float)) and not isinstance(value, bool)
    elif t == "integer":
        ok = isinstance(value, int) and not isinstance(value, bool)
    elif t == "boolean":
        ok = isinstance(value, bool)
    elif t == "array":
        ok = isinstance(value, list)
    elif t == "object":
        ok = isinstance(value, dict)
    if not ok:
        return False, f"{where} 应为 {t}，实际为 {type(value).__name__}"
    if "const" in spec and value != spec["const"]:
        return False, f"{where} 应为常量 {spec['const']!r}，实际 {value!r}"
    if "enum" in spec and value not in spec["enum"]:
        return False, f"{where} 取值 {value!r} 不在允许集合 {spec['enum']}"
    return True, ""


def collect_defs(files, schema_types, registry):
    """从文件收集 Def，返回 [(def, source_file)]，同时填充 registry[defName] = (type, file)。"""
    collected = []
    for path in files:
        data = load_json(path)
        if data is None:
            continue
        if not isinstance(data, list):
            err(f"[结构] {path}: 顶层须为 Def 数组，实际为 {type(data).__name__}")
            continue
        for i, d in enumerate(data):
            if not isinstance(d, dict):
                err(f"[结构] {path}[{i}]: 元素须为对象")
                continue
            dtype = d.get("def_type")
            dname = d.get("defName")
            where = f"{path}[{i}]"
            if dtype is None:
                err(f"[字段] {where}: 缺少 def_type")
                continue
            if dtype not in schema_types:
                err(f"[类型] {where}: 未注册的 def_type {dtype!r}")
                continue
            if not isinstance(dname, str) or not dname:
                err(f"[字段] {where}: 缺少合法的 defName")
                continue
            # 唯一性
            if dname in registry:
                prev = registry[dname][1]
                err(f"[唯一性] defName 重复: {dname!r}（{prev} 与 {path}）")
            else:
                registry[dname] = (dtype, path)
            collected.append((d, path))
    return collected


def apply_defaults(d, spec):
    """为缺失的可选字段填默认值，返回字段值字典。"""
    result = {}
    for field, fspec in spec["fields"].items():
        if field in d:
            result[field] = d[field]
        elif "default" in fspec:
            result[field] = fspec["default"]
    return result


def validate_def(d, path, schema_types):
    dtype = d["def_type"]
    dname = d["defName"]
    spec = schema_types[dtype]
    fields = spec["fields"]
    # 未知字段告警
    for k in d:
        if k not in fields:
            warn(f"[未知字段] {path}: {dname}.{k} 未在 schema 中定义")
    # 必填与类型
    for field, fspec in fields.items():
        present = field in d
        if fspec.get("required") and not present:
            err(f"[必填] {path}: {dname}.{field} 缺失")
            continue
        if not present:
            continue
        value = d[field]
        ok, msg = check_type(value, fspec, f"{path}: {dname}.{field}")
        if not ok:
            err(f"[类型] {msg}")
            continue
        # 数组元素
        if fspec.get("type") == "array" and "items" in fspec:
            item_spec = fspec["items"]
            for j, item in enumerate(value):
                iok, imsg = check_type(item, item_spec, f"{path}: {dname}.{field}[{j}]")
                if not iok:
                    err(f"[类型] {imsg}")
    return fields


def validate_references(d, path, fields, registry):
    """校验 ref / ref_any（字段本身或数组元素）。"""
    dname = d["defName"]
    for field, fspec in fields.items():
        if field not in d:
            continue
        value = d[field]
        targets = fspec.get("ref_any") or ([fspec["ref"]] if "ref" in fspec else None)
        if not targets:
            continue
        values = value if isinstance(value, list) else [value]
        for v in values:
            if not isinstance(v, str):
                continue
            if v not in registry:
                err(f"[引用] {path}: {dname}.{field} 引用了不存在的 defName {v!r}")
            elif registry[v][0] not in targets:
                err(f"[引用] {path}: {dname}.{field} 引用 {v!r} 的类型为 {registry[v][0]}，期望 {targets}")


def snake_to_pascal(s):
    """snake_case -> PascalCase（left_arm -> LeftArm），用于锚点↔部位名匹配。"""
    return "".join(p[:1].upper() + p[1:] for p in s.split("_") if p)


def validate_body_anchors(collected, registry):
    """规则：BodyDef.parts 中的每个部位，应在 anchorPoints 里有对应挂点。
    允许 snake_case（left_arm）或原名（LeftArm）两种写法。缺失报 warning。
    同时反向检查：anchorPoints 里指向 BodyPartDef 名字的挂点，其对应部位须在 parts 中。
    """
    part_defs = {}
    for d, path in collected:
        if d.get("def_type") == "BodyPartDef":
            part_defs[d["defName"]] = d
    for d, path in collected:
        if d.get("def_type") != "BodyDef":
            continue
        name = d["defName"]
        parts = set(d.get("parts", []))
        anchors = d.get("anchorPoints", {}) or {}
        anchor_names = set()
        for k in anchors:
            anchor_names.add(k)
            anchor_names.add(snake_to_pascal(k))
        for part in parts:
            if part in anchor_names:
                continue
            pdef = part_defs.get(part, {})
            # 内脏/不可见部位允许无外显锚点
            if pdef.get("vital") or part == "Heart":
                continue
            warn(f"[部件锚点] {path}: {name}.parts 的 {part} 在 anchorPoints 中无对应挂点")
        # 反向：锚点名若恰好等于某 BodyPartDef，需在 parts 内
        for k in anchors:
            cand = snake_to_pascal(k)
            if cand in part_defs and cand not in parts:
                warn(f"[部件锚点] {path}: {name}.anchorPoints.{k} 对应部位 {cand} 未在 parts 中")


# object 字段里“隐式引用”：字段名 -> (被引用的 Def 类型 或 枚举来源说明)
# 这些键不是 schema 声明的 ref 字段，单独校验
IMPLICIT_OBJECT_REFS = {
    ("PawnKindDef", "abilities"): ("AbilityDef", "defName"),
    ("RaceDef", "baseStats"): ("AbilityDef", "defName"),
    ("StorytellerDef", "eventBias"): ("EventDef", "category"),
    ("StorytellerDef", "behaviorWeights"): (None, "free"),
}


def validate_implicit_refs(collected, registry):
    """校验 object 字典字段的键是否指向存在的 Def（或合法枚举值）。
    缺失报 warning——这些是隐式约定，可能随设计调整，不阻断校验。
    """
    for d, path in collected:
        dtype, dname = d.get("def_type"), d.get("defName")
        for (otype, field), (ref_type, key_kind) in IMPLICIT_OBJECT_REFS.items():
            if dtype != otype or field not in d:
                continue
            obj = d[field]
            if not isinstance(obj, dict):
                continue
            if key_kind == "free":
                continue
            for key in obj:
                if key_kind == "defName":
                    # 非能力类的数值字段（移动速度等）是合法特例
                    non_ability = {"moveSpeed", "hp", "speed", "health"}
                    if key in non_ability:
                        continue
                    if key not in registry:
                        warn(f"[隐式引用] {path}: {dname}.{field} 的键 {key!r} 不是已注册 Def")
                    elif registry[key][0] != ref_type:
                        warn(f"[隐式引用] {path}: {dname}.{field} 的键 {key!r} 类型为 "
                             f"{registry[key][0]}，期望 {ref_type}")
                elif key_kind == "category":
                    categories = {"neutral", "trade", "threat", "nature", "resource"}
                    if key not in categories:
                        warn(f"[隐式引用] {path}: {dname}.{field} 的类别 {key!r} 非法，"
                             f"应为 {sorted(categories)}")


def load_mods(mods_dir):
    """返回按依赖拓扑排序的 [(mod_id, mod_dir, manifest)]。"""
    mods = []
    if not os.path.isdir(mods_dir):
        return mods
    for name in sorted(os.listdir(mods_dir)):
        mdir = os.path.join(mods_dir, name)
        mjson = os.path.join(mdir, "mod.json")
        if not os.path.isfile(mjson):
            continue
        data = load_json(mjson)
        if not isinstance(data, dict):
            continue
        mid = data.get("id", name)
        mods.append({"id": mid, "dir": mdir, "manifest": data, "deps": data.get("depends", [])})
    # 拓扑排序（简单实现）
    ordered = []
    remaining = list(mods)
    while remaining:
        progressed = False
        for m in list(remaining):
            if all(dep in [o["id"] for o in ordered] for dep in m["deps"]):
                ordered.append(m)
                remaining.remove(m)
                progressed = True
        if not progressed:
            for m in remaining:
                err(f"[Mod依赖] {m['id']}: 依赖无法满足或存在循环: {m['deps']}")
            break
    return ordered


def parse_path(obj, dotted):
    """按点分路径取父对象与末键，支持数组下标。"""
    parts = dotted.split(".")
    cur = obj
    for p in parts[:-1]:
        if isinstance(cur, list):
            try:
                cur = cur[int(p)]
            except (ValueError, IndexError):
                return None, None
        elif isinstance(cur, dict):
            cur = cur.get(p)
            if cur is None:
                return None, None
        else:
            return None, None
    return cur, parts[-1]


def apply_patches(mods, registry, schema_types):
    """应用 Patch（简化模拟：仅内存态，验证路径与语义）。"""
    by_name = {}
    # 重建可写引用：从 registry 无法拿到对象，这里重新收集
    for path in find_json_files(DEFS_DIR):
        data = load_json(path)
        if isinstance(data, list):
            for d in data:
                if isinstance(d, dict) and "defName" in d:
                    by_name[d["defName"]] = d
    for m in mods:
        pdir = os.path.join(m["dir"], "patches")
        for path in find_json_files(pdir):
            data = load_json(path)
            if not isinstance(data, list):
                err(f"[Patch结构] {path}: 顶层须为 Patch 数组")
                continue
            for i, op in enumerate(data):
                if not isinstance(op, dict):
                    err(f"[Patch结构] {path}[{i}]: 元素须为对象")
                    continue
                kind = op.get("op")
                target = op.get("target")
                if kind not in ("add", "replace", "remove"):
                    err(f"[Patch] {path}[{i}]: 未知 op {kind!r}")
                    continue
                if not isinstance(target, str) or "." not in target:
                    err(f"[Patch] {path}[{i}]: target 须为 'defName.field.path' 形式")
                    continue
                dname, field_path = target.split(".", 1)
                if dname not in by_name:
                    err(f"[Patch] {path}[{i}]: 目标 defName {dname!r} 不存在")
                    continue
                parent, last = parse_path(by_name[dname], field_path)
                if parent is None:
                    err(f"[Patch] {path}[{i}]: 路径 {field_path!r} 无法解析")
                    continue
                try:
                    if kind == "add":
                        if isinstance(parent, dict):
                            parent[last] = op.get("value")
                        elif isinstance(parent, list):
                            parent.insert(int(last), op.get("value"))
                    elif kind == "replace":
                        if isinstance(parent, dict):
                            if last not in parent:
                                err(f"[Patch] {path}[{i}]: 替换目标 {field_path!r} 不存在")
                            else:
                                parent[last] = op.get("value")
                        elif isinstance(parent, list):
                            parent[int(last)] = op.get("value")
                    elif kind == "remove":
                        if isinstance(parent, dict):
                            parent.pop(last, None)
                        elif isinstance(parent, list):
                            parent.pop(int(last), None)
                except (ValueError, IndexError) as e:
                    err(f"[Patch] {path}[{i}]: 应用失败 - {e}")


def main():
    global ERRORS, WARNINGS
    ap = argparse.ArgumentParser(description="Ring Cosmo Def 校验器")
    ap.add_argument("--no-patch", action="store_true", help="不应用 Patch")
    ap.add_argument("--json", action="store_true", help="机器可读 JSON 输出")
    args = ap.parse_args()
    ERRORS, WARNINGS = [], []

    schema_raw = load_json(SCHEMA_PATH)
    if not isinstance(schema_raw, dict) or "types" not in schema_raw:
        print("致命错误: 无法加载 schema: " + SCHEMA_PATH)
        return 2
    schema_types = schema_raw["types"]

    registry = {}
    core_files = [f for f in find_json_files(DEFS_DIR) if not f.endswith("_schema.json")]
    collected = collect_defs(core_files, schema_types, registry)

    # 校验每个 Def 的字段与引用
    for d, path in collected:
        fields = validate_def(d, path, schema_types)
        validate_references(d, path, fields, registry)

    # Mod 加载
    mods = load_mods(MODS_DIR)
    all_collected = list(collected)
    for m in mods:
        mdefs = find_json_files(os.path.join(m["dir"], "defs"))
        mod_collected = collect_defs(mdefs, schema_types, registry)
        all_collected.extend(mod_collected)
        for d, path in mod_collected:
            fields = validate_def(d, path, schema_types)
            validate_references(d, path, fields, registry)

    # 新增规则：部件锚点 + 隐式引用（基于全部 Def，含 Mod）
    validate_body_anchors(all_collected, registry)
    validate_implicit_refs(all_collected, registry)

    if not args.no_patch:
        apply_patches(mods, registry, schema_types)

    if args.json:
        print(json.dumps({
            "ok": len(ERRORS) == 0,
            "errors": ERRORS,
            "warnings": WARNINGS,
            "stats": {"defs": len(registry), "mods": len(mods), "errors": len(ERRORS), "warnings": len(WARNINGS)}
        }, ensure_ascii=False, indent=2))
    else:
        print(f"Ring Cosmo Def 校验器")
        print(f"  已注册 Def: {len(registry)} 个")
        print(f"  Mod: {len(mods)} 个")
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
