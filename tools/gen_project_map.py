#!/usr/bin/env python3
"""
Ring Cosmo · 工程导航生成器

静态扫描源码、场景、数据文件，输出两份生成物：
  docs/project_map.json   机器可读依赖索引
  docs/16-工程导航.md     人类 / AI 接手导航

用法：python tools/gen_project_map.py
不修改任何源码；不写时间戳，同输入重复运行输出稳定。
生成物禁止手改，改结构后重跑本脚本。
"""
import json
import os
import re

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT_JSON = os.path.join(ROOT, "docs", "project_map.json")
OUT_MD = os.path.join(ROOT, "docs", "16-工程导航.md")

SCAN_DIRS = ["core", "game", "view", "scenes", "tools", "addons", "art/rigs"]
DATA_DIRS = ["defs", "assets/config", "lang", "mods"]
SKIP = {".godot", "build", "_screenshots", "__pycache__", ".git"}
SELF_REL = "tools/gen_project_map.py"

RE_SIGNAL = re.compile(r"^\s*signal\s+(\w+)")
RE_CONNECT = re.compile(r"\.connect\(")
RE_RES = re.compile(r'"(res://[^"]+)"')
RE_GETDEF = re.compile(r'get_def\(\s*"([^"]+)"')
RE_DEFLABEL = re.compile(r'def_label\(\s*"([^"]+)"')
RE_CLASS = re.compile(r"^\s*class_name\s+(\w+)")
RE_NODE_LINE = re.compile(r"^\[node\b(.*)\]$")
RE_EXT_PATH = re.compile(r'path="(res://[^"]+)"')
RE_CONST_SCENE = re.compile(r'^const\s+(\w+)\s*:?=\s*preload\("(res://[^"]+)"\)')


def walk_files(dirs, exts):
    out = []
    for d in dirs:
        base = os.path.join(ROOT, d)
        if not os.path.isdir(base):
            continue
        for dirpath, dirnames, filenames in os.walk(base):
            dirnames[:] = [x for x in dirnames if x not in SKIP]
            for name in filenames:
                if not name.endswith(exts):
                    continue
                rel = os.path.relpath(os.path.join(dirpath, name), ROOT).replace("\\", "/")
                if rel != SELF_REL:
                    out.append(rel)
    return sorted(out)


def read(rel):
    with open(os.path.join(ROOT, rel), encoding="utf-8") as fh:
        return fh.read()


def parse_autoloads():
    out = []
    in_section = False
    for line in read("project.godot").splitlines():
        s = line.strip()
        if s.startswith("["):
            in_section = (s == "[autoload]")
            continue
        if in_section and "=" in s and not s.startswith(";"):
            key, val = s.split("=", 1)
            out.append({"name": key.strip(),
                        "path": val.strip().strip('"').lstrip("*")})
    return out


def parse_main_scene():
    for line in read("project.godot").splitlines():
        if line.strip().startswith("run/main_scene="):
            return line.split("=", 1)[1].strip().strip('"')
    return ""


def scan_scripts(autoload_names):
    scripts = {}
    for rel in walk_files(SCAN_DIRS, (".gd",)):
        text = read(rel)
        lines = text.splitlines()
        scripts[rel] = {
            "class_name": (RE_CLASS.search(text).group(1)
                           if RE_CLASS.search(text) else ""),
            "signals": sorted(set(m.group(1) for m in
                                  (RE_SIGNAL.match(x) for x in lines) if m)),
            "connect_count": len(RE_CONNECT.findall(text)),
            "autoload_refs": sorted({n for n in autoload_names
                                     if re.search(r"\b" + re.escape(n) + r"\.", text)}),
            "res_paths": sorted(set(RE_RES.findall(text))),
            "def_keys": sorted(set(RE_GETDEF.findall(text) + RE_DEFLABEL.findall(text))),
        }
    return scripts


def scan_scenes():
    scenes = {}
    for rel in walk_files(SCAN_DIRS, (".tscn",)):
        nodes = []
        ext = []
        for line in read(rel).splitlines():
            m = RE_NODE_LINE.match(line)
            if m:
                body = m.group(1)
                def field(key):
                    f = re.search(key + r'="([^"]+)"', body)
                    return f.group(1) if f else ""
                nodes.append({"name": field("name"), "type": field("type"),
                              "parent": field("parent")})
            e = RE_EXT_PATH.search(line)
            if e:
                ext.append(e.group(1))
        scenes[rel] = {"nodes": nodes, "ext_resources": sorted(set(ext))}
    return scenes


def scan_scene_refs():
    rel = "core/scene_refs.gd"
    out = []
    for line in read(rel).splitlines():
        m = RE_CONST_SCENE.match(line.strip())
        if m:
            out.append({"const": m.group(1), "path": m.group(2)})
    return out


def scan_data():
    return walk_files(DATA_DIRS, (".json",))


def build():
    autoloads = parse_autoloads()
    names = [a["name"] for a in autoloads]
    scripts = scan_scripts(names)
    scenes = scan_scenes()
    return {
        "main_scene": parse_main_scene(),
        "autoloads": autoloads,
        "scene_refs": scan_scene_refs(),
        "scripts": scripts,
        "scenes": scenes,
        "data_files": scan_data(),
        "counts": {
            "scripts": len(scripts),
            "scenes": len(scenes),
            "signal_decls": sum(len(v["signals"]) for v in scripts.values()),
            "connect_calls": sum(v["connect_count"] for v in scripts.values()),
            "res_paths": sum(len(v["res_paths"]) for v in scripts.values()),
            "def_keys": sum(len(v["def_keys"]) for v in scripts.values()),
            "data_files": len(scan_data()),
        },
    }


def md_table(header, rows):
    out = ["| " + " | ".join(header) + " |",
           "|" + "|".join(["---"] * len(header)) + "|"]
    for row in rows:
        out.append("| " + " | ".join(str(c).replace("|", "\\|") for c in row) + " |")
    return out


def render_md(d):
    L = []
    c = d["counts"]
    L += ["# 16 · 工程导航（脚本生成，禁止手改）", "",
          "生成命令：`python tools/gen_project_map.py`。同输入重复运行输出稳定，改结构后重跑，不要手改本篇与 `docs/project_map.json`。",
          "",
          "扫描口径：%d 个 `.gd`、%d 个 `.tscn`、%d 个数据文件；signal 声明 %d 处、`.connect(` %d 处、`res://` 字面量 %d 处、Def 字符串键 %d 处。生成器自身不计入。"
          % (c["scripts"], c["scenes"], c["data_files"], c["signal_decls"],
             c["connect_calls"], c["res_paths"], c["def_keys"]),
          "", "---", "",
          "## 1 启动链与 autoload", "",
          "`project.godot` → `run/main_scene = %s` → 标题 → 新游戏 → `res://scenes/game.tscn`。" % d["main_scene"], ""]
    L += md_table(["autoload 名", "脚本"],
                  [[a["name"], "`%s`" % a["path"]] for a in d["autoloads"]])
    L += ["", "autoload 为全局单例，脚本内直接以名字引用；编辑器可跳转定义，但不显示在场景树里。", "",
          "---", "", "## 2 场景引用（单一来源 `core/scene_refs.gd`）", ""]
    L += md_table(["常量", "路径", "类型"],
                  [[x["const"], "`%s`" % x["path"], "preload PackedScene"]
                   for x in d["scene_refs"]])
    L += ["", "另有 `WALL_MASK_PATH` / `DOOR_PATH` 两个贴图路径常量，因动态 mask 与按需加载保留 `load()`。",
          "新增场景只改 `core/scene_refs.gd`，调用处不写 `res://` 字符串；`preload` 使编辑器可跳转定义与查找引用。",
          "`TITLE_SCENE`（`view/game_screen.gd`）仍为字符串：`change_scene_to_file` 只接受路径，属 HANDOFF §10.3 第 2 类残留。", "",
          "---", "", "## 3 场景节点树与跨场景引用", ""]
    for rel, info in d["scenes"].items():
        L += ["### `%s`" % rel, ""]
        if info["ext_resources"]:
            L += md_table(["ExtResource 路径"],
                          [["`%s`" % p] for p in info["ext_resources"]])
            L += [""]
        rows = [[n["name"], n["type"] or "（实例）", n["parent"] or "（根）"]
                for n in info["nodes"][:40]]
        L += md_table(["节点", "type", "parent"], rows)
        if len(info["nodes"]) > 40:
            L += ["", "（节点 %d 个，表内列前 40 个）" % len(info["nodes"])]
        L += [""]
    L += ["---", "", "## 4 signal 声明与连接", ""]
    rows = []
    for rel, info in d["scripts"].items():
        if info["signals"]:
            rows.append(["`%s`" % rel, "、".join("`%s`" % s for s in info["signals"]),
                         info["connect_count"]])
    L += md_table(["脚本", "signal 声明", "`.connect(` 次数"], rows)
    L += ["", "连接点集中在 `view/game_screen.gd`（面板 / 选择器 / 建造预览 / 队列 / 底栏的信号接线）。", "",
          "---", "", "## 5 autoload 引用", ""]
    rows = []
    for a in d["autoloads"]:
        users = [r for r, v in d["scripts"].items() if a["name"] in v["autoload_refs"]]
        rows.append([a["name"], "、".join("`%s`" % u for u in users) or "—"])
    L += md_table(["autoload", "引用脚本"], rows)
    L += ["", "---", "", "## 6 Def 字符串键（运行时查表）", "",
          "`db.get_def(\"<键>\")` 与 `Loc.def_label(\"<键>\", db)` 为运行时字符串查表。编辑器无法跳转定义或补全；改键须同步 `defs/**/*.json` 与 `lang/*.json`。",
          "架构红线 §6.5：Def 驱动不改 typed Resource。", ""]
    rows = []
    for rel, info in d["scripts"].items():
        if info["def_keys"]:
            rows.append(["`%s`" % rel, "、".join("`%s`" % k for k in info["def_keys"][:12])
                         + ("…" if len(info["def_keys"]) > 12 else "")])
    L += md_table(["脚本", "静态字面量键"], rows)
    L += ["", "---", "", "## 7 数据文件", ""]
    L += md_table(["文件"], [["`%s`" % p] for p in d["data_files"]])
    L += ["", "---", "", "## 8 接手路径", "",
          "按任务查文件；完整流程落点见 `docs/15-系统流程与循环.md`，逐脚本边界与弊端见 `README_AI.md` §4.12。", ""]
    L += md_table(["要做什么", "读哪里"], [
        ["开工前必读", "`docs/HANDOFF.md` §1 §4；skill `ringcosmo-godot-workflow`；`README_AI.md`"],
        ["加场景 / 改场景路径", "`core/scene_refs.gd`；`scenes/*.tscn`；§2 §3"],
        ["加 Def 字段 / 条目", "`defs/_schema.json` → `defs/<域>/*.json` → `validate_defs.py` → `balance_report.py`"],
        ["加 UI 面板", "`docs/04` §UI 分层；挂 `scenes/game.tscn` 的 `UI`(CanvasLayer 2)；信号接 `game_screen.gd`"],
        ["改 30 Hz 节拍", "`core/simulation.gd::DEFAULT_TICK_HZ`（唯一来源）；`game_screen.STEP_SECONDS` 引用它"],
        ["改拆除行为", "`view/game_screen.gd::_demolish_at`（唯一入口）；两个调用方 `_on_demolish_requested` / `_demolish_structure`"],
        ["改小人形象", "`assets/config/pawn/default.json`；`art/placeholders/pawn_ratkin/`；`view/pawn_view_layers.gd`"],
        ["改船体与建造", "`docs/02`；`game/ship/`；`view/ship_view.gd`"],
        ["跑全部检查", "`docs/07` 命令表；`docs/HANDOFF.md` §5"],
        ["看依赖全图", "`docs/project_map.json`（本篇的机器可读版本）"],
    ])
    L += ["", "---", "", "*本篇由脚本生成，禁止手改。*", ""]
    return "\n".join(L)


def main() -> int:
    data = build()
    with open(OUT_JSON, "w", encoding="utf-8", newline="\n") as fh:
        json.dump(data, fh, ensure_ascii=False, indent=2, sort_keys=True)
        fh.write("\n")
    with open(OUT_MD, "w", encoding="utf-8", newline="\n") as fh:
        fh.write(render_md(data))
    c = data["counts"]
    print("生成 %s" % os.path.relpath(OUT_JSON, ROOT).replace("\\", "/"))
    print("生成 %s" % os.path.relpath(OUT_MD, ROOT).replace("\\", "/"))
    print("覆盖 %d 个 .gd、%d 个 .tscn、%d 个数据文件；signal %d、connect %d、res 路径 %d、Def 键 %d"
          % (c["scripts"], c["scenes"], c["data_files"], c["signal_decls"],
             c["connect_calls"], c["res_paths"], c["def_keys"]))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
