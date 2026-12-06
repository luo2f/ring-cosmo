#!/usr/bin/env python3
"""
Ring Cosmo i18n 校验器（独立运行，不依赖 Godot）。

校验内容：
  1. 语言包 JSON 语法、结构（meta + strings）、meta 字段合法
  2. 源语言包全局唯一、fallback 链无环
  3. key 格式合法（def./ui./event. 命名规范）
  4. 占位符一致性：同一 key 在所有语言里的占位符集合完全相同
  5. 复数后缀（#one/#other）配对完整
  6. Def 的 i18n 字段（label/description）：值是合法 key 且在源包存在
  7. 未 key 化的 Def 明文告警（--strict 下升级为错误）
  8. Mod 语言包：source 必须为 false；覆盖核心 key 告警

用法：
  python3 tools/validate_i18n.py              # 常规校验
  python3 tools/validate_i18n.py --strict     # 未 key 化明文也报错
  python3 tools/validate_i18n.py --json       # 机器可读输出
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

ERRORS = []
WARNINGS = []
KEY_RE = None
PLACEHOLDER_RE = None
I18N_FIELDS = ["label", "description"]
OPTIONAL_I18N_FIELDS = ["messageKey", "descriptionKey"]
PLURAL_SUFFIXES = ("zero", "one", "two", "few", "many", "other")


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


def load_i18n_config():
    """从 schema 读取 i18n 配置，返回 (key_re, placeholder_re, i18n_fields)。"""
    global KEY_RE, PLACEHOLDER_RE, I18N_FIELDS, OPTIONAL_I18N_FIELDS
    raw = load_json(SCHEMA_PATH)
    cfg = raw.get("$i18n", {}) if isinstance(raw, dict) else {}
    try:
        KEY_RE = re.compile(cfg.get("keyPattern", r"^(def|ui|event)\."))
    except re.error as e:
        err(f"[schema] keyPattern 正则非法: {e}")
        KEY_RE = re.compile(r"^(def|ui|event)\.")
    try:
        PLACEHOLDER_RE = re.compile(cfg.get("placeholderPattern", r"\{([A-Za-z_][A-Za-z0-9_]*)\}"))
    except re.error as e:
        err(f"[schema] placeholderPattern 正则非法: {e}")
        PLACEHOLDER_RE = re.compile(r"\{([A-Za-z_][A-Za-z0-9_]*)\}")
    I18N_FIELDS = cfg.get("i18nFields", I18N_FIELDS)
    OPTIONAL_I18N_FIELDS = cfg.get("optionalI18nFields", OPTIONAL_I18N_FIELDS)


def load_lang_packs(base_dir, is_mod=False):
    """返回语言包列表。只认 lang/ 顶层的 JSON（词库等子目录不是语言包）。"""
    packs = []
    for name in sorted(os.listdir(base_dir)) if os.path.isdir(base_dir) else []:
        path = os.path.join(base_dir, name)
        if not os.path.isfile(path) or not name.endswith(".json") or name.startswith("_"):
            continue  # 跳过子目录（如 wordbanks/）与非 json
        data = load_json(path)
        if not isinstance(data, dict):
            continue
        meta = data.get("meta", {})
        strings = data.get("strings", {})
        if "meta" not in data and "strings" not in data:
            continue  # 既非 meta 也非 strings 结构，不是语言包
        if not isinstance(meta, dict):
            err(f"[语言包] {path}: meta 须为对象")
            continue
        if not isinstance(strings, dict):
            err(f"[语言包] {path}: strings 须为对象")
            continue
        locale = meta.get("locale")
        if not isinstance(locale, str) or not locale:
            err(f"[语言包] {path}: meta.locale 缺失")
            continue
        if os.path.basename(path) != locale + ".json":
            err(f"[语言包] {path}: 文件名须为 {locale}.json")
        if is_mod and meta.get("source", False):
            err(f"[语言包] {path}: Mod 语言包的 meta.source 必须为 false")
        packs.append({"locale": locale, "meta": meta, "strings": strings, "path": path, "mod": is_mod})
    return packs


def check_pack_meta(packs):
    """源包唯一性 + fallback 链无环。"""
    sources = [p for p in packs if p["meta"].get("source", False)]
    if len(sources) != 1:
        err(f"[源语言] 期望恰好 1 个 source=true 的语言包，实际 {len(sources)} 个"
            + (f"（{', '.join(p['locale'] for p in sources)}）" if sources else ""))
    for p in packs:
        meta = p["meta"]
        if not isinstance(meta.get("name"), str) or not meta["name"]:
            warn(f"[语言包] {p['path']}: meta.name 缺失")
        fb = meta.get("fallback")
        if meta.get("source", False):
            if fb is not None:
                warn(f"[语言包] {p['path']}: 源包的 fallback 应为 null")
        else:
            if not isinstance(fb, str) or not fb:
                err(f"[语言包] {p['path']}: 非源包必须声明 fallback")
    # fallback 链无环（只在核心包范围内）
    by_locale = {p["locale"]: p for p in packs}
    for p in packs:
        seen = set()
        cur = p["locale"]
        while cur:
            if cur in seen:
                err(f"[语言包] {p['path']}: fallback 链存在环: {cur}")
                break
            seen.add(cur)
            nxt = by_locale.get(cur)
            cur = nxt["meta"].get("fallback") if nxt else None


def collect_placeholders(value):
    return set(PLACEHOLDER_RE.findall(value)) if isinstance(value, str) else set()


def base_key(key):
    """去掉复数后缀，返回 base key。"""
    if "#" in key:
        return key.split("#", 1)[0]
    return key


def plural_suffix(key):
    return key.split("#", 1)[1] if "#" in key else None


def check_keys_and_placeholders(packs):
    """key 格式、占位符一致性、复数配对。"""
    all_keys = {}  # key -> locale -> placeholders
    for p in packs:
        for key, value in p["strings"].items():
            if not isinstance(value, str):
                err(f"[类型] {p['path']}: key {key!r} 的值须为字符串，实际 {type(value).__name__}")
                continue
            if not KEY_RE.match(key):
                err(f"[Key格式] {p['path']}: 非法 key {key!r}")
            all_keys.setdefault(key, {})[p["locale"]] = collect_placeholders(value)
    # 占位符一致性（跨核心包）
    for key, per_locale in all_keys.items():
        if len(per_locale) < 2:
            continue
        ref_locale, ref_set = next(iter(per_locale.items()))
        for locale, s in per_locale.items():
            if s != ref_set:
                diff = f"缺少 {sorted(ref_set - s)}" if ref_set - s else ""
                extra = f"多出 {sorted(s - ref_set)}" if s - ref_set else ""
                err(f"[占位符] key {key!r}: {locale} 的占位符与 {ref_locale} 不一致（{diff} {extra}）")
    # 复数后缀合法性 + #other 配对
    grouped = {}  # base -> {suffix: [locales]}
    for key in all_keys:
        suf = plural_suffix(key)
        if suf is not None:
            if suf not in PLURAL_SUFFIXES:
                err(f"[复数] key {key!r}: 未知复数后缀 #{suf}")
                continue
            grouped.setdefault(base_key(key), set()).add(suf)
    for base, sufs in grouped.items():
        if sufs - {"other"} and "other" not in sufs:
            warn(f"[复数] base key {base!r}: 存在非 other 后缀 {sorted(sufs)} 但缺 #other 兜底")


def check_def_i18n_fields(strict):
    """校验 Def 的 i18n 字段值是合法 key 且源包存在；未 key 化告警。"""
    source = next((p for p in CORE_PACKS if p["meta"].get("source", False)), None)
    if source is None:
        err("[i18n] 无源语言包，无法校验 Def 的 i18n 字段")
        return
    src_strings = source["strings"]
    # 收集所有 Def（核心 + mod），复用 defs 文件与 mod defs 文件
    files = find_json_files(DEFS_DIR) + []
    for mdir in find_mod_dirs():
        files += find_json_files(os.path.join(mdir, "defs"))
    for path in files:
        data = load_json(path)
        if not isinstance(data, list):
            continue
        for i, d in enumerate(data):
            if not isinstance(d, dict):
                continue
            dname = d.get("defName", f"<{i}>")
            for field in I18N_FIELDS + OPTIONAL_I18N_FIELDS:
                if field not in d:
                    continue
                value = d[field]
                if not isinstance(value, str):
                    err(f"[i18n字段] {path}: {dname}.{field} 须为字符串 key")
                    continue
                if KEY_RE.match(value):
                    if value not in src_strings:
                        err(f"[i18n字段] {path}: {dname}.{field} 的 key {value!r} 在源包 {source['locale']} 中不存在")
                else:
                    msg = f"[未key化] {path}: {dname}.{field} 为非 key 明文 {value!r}"
                    if strict:
                        err(msg)
                    else:
                        warn(msg)


def find_mod_dirs():
    dirs = []
    if not os.path.isdir(MODS_DIR):
        return dirs
    for name in sorted(os.listdir(MODS_DIR)):
        mdir = os.path.join(MODS_DIR, name)
        if os.path.isfile(os.path.join(mdir, "mod.json")):
            dirs.append(mdir)
    return dirs


def check_mod_lang_packs(core_packs):
    """Mod 语言包：覆盖核心 key 告警，新增 key 须在源包（若 Mod 自己声明了 source）。"""
    core_keys = set()
    for p in core_packs:
        core_keys |= set(p["strings"].keys())
    for mdir in find_mod_dirs():
        for p in load_lang_packs(os.path.join(mdir, "lang"), is_mod=True):
            overlap = core_keys & set(p["strings"].keys())
            if overlap:
                warn(f"[Mod语言包] {p['path']}: 覆盖核心 key {sorted(overlap)}（用于修正误译时请确认）")


def main():
    global ERRORS, WARNINGS, CORE_PACKS
    ap = argparse.ArgumentParser(description="Ring Cosmo i18n 校验器")
    ap.add_argument("--strict", action="store_true", help="未 key 化的 Def 明文报错")
    ap.add_argument("--json", action="store_true", help="机器可读 JSON 输出")
    args = ap.parse_args()
    ERRORS, WARNINGS = [], []

    load_i18n_config()
    CORE_PACKS = load_lang_packs(LANG_DIR, is_mod=False)
    if not CORE_PACKS:
        err(f"[语言包] 未在 {LANG_DIR} 找到任何语言包")

    check_pack_meta(CORE_PACKS)
    check_keys_and_placeholders(CORE_PACKS)
    check_def_i18n_fields(args.strict)
    check_mod_lang_packs(CORE_PACKS)

    stats = {
        "langPacks": len(CORE_PACKS),
        "keys": sum(len(p["strings"]) for p in CORE_PACKS),
        "errors": len(ERRORS),
        "warnings": len(WARNINGS),
    }
    if args.json:
        print(json.dumps({
            "ok": len(ERRORS) == 0,
            "errors": ERRORS,
            "warnings": WARNINGS,
            "stats": stats,
        }, ensure_ascii=False, indent=2))
    else:
        print("Ring Cosmo i18n 校验器")
        print(f"  语言包: {len(CORE_PACKS)} 个 / key 总数: {stats['keys']}")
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
        print("\n校验通过 ✓" + ("（strict 模式，无未 key 化明文）" if args.strict else "（可能有未 key 化告警，--strict 可开启严格模式）"))
    return 0 if not ERRORS else 1


if __name__ == "__main__":
    sys.exit(main())
