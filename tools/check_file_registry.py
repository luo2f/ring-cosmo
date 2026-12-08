#!/usr/bin/env python3
"""
Ring Cosmo · 文件登记校验（READERS 用）

规矩：**新增任何源码/场景/工具文件，必须在 `README_AI.md` 里写明它干什么。**
本脚本扫描工程，找出「文件存在但 README 里没提」的条目，作为交付前的自检项。

判定（按优先级）：
  1. README 正文出现该文件的**相对路径**（如 `view/game_screen.gd`）→ 已登记；
  2. 相对路径未出现，但**文件名在全工程唯一**且正文出现该文件名 → 已登记（兼容旧登记格式）；
  3. 其余 → 未登记。
同名文件不再互相顶替；新登记一律写相对路径。

用法：
  python tools/check_file_registry.py          # 只报未登记
  python tools/check_file_registry.py -v       # 同时列出已登记
  python tools/check_file_registry.py --fix    # 把未登记写进附录
退出码：有未登记 = 1，全登记 = 0

注意：`art/` 下的图片按组登记（明细看各目录 README），不逐个校验；
      `build/`、`.godot/`、`_screenshots/` 为产物或临时目录，跳过。
      `SCAN_DIRS` 只列需要逐个登记的子目录根目录，不列 `art/`、`assets/` 整树。
"""

import argparse
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
README = os.path.join(ROOT, "README_AI.md")

SKIP_DIRS = {".godot", "build", "_screenshots", "bin", ".git", "__pycache__"}
SCAN_DIRS = ["core", "game", "view", "scenes", "tools", "defs", "lang", "mods", "docs",
             "addons", "art/rigs", "assets/config"]
EXTS = (".gd", ".tscn", ".py", ".json", ".md")


def collect() -> list:
    found = []
    for sub in SCAN_DIRS:
        base = os.path.join(ROOT, sub)
        if not os.path.isdir(base):
            continue
        for dirpath, dirnames, filenames in os.walk(base):
            dirnames[:] = [d for d in dirnames if d not in SKIP_DIRS]
            for name in filenames:
                if not name.endswith(EXTS):
                    continue
                if name.endswith(".uid") or name.endswith(".import"):
                    continue
                path = os.path.join(dirpath, name)
                rel = os.path.relpath(path, ROOT).replace("\\", "/")
                found.append((rel, name))
    # 根目录的文档与工程文件
    for name in sorted(os.listdir(ROOT)):
        if name.endswith(".md") or name == "project.godot":
            found.append((name, name))
    return sorted(found)


BEGIN = "<!-- AUTO-REGISTRY:BEGIN -->"
END = "<!-- AUTO-REGISTRY:END -->"
SECTION_TITLE = "## 附录 · 待补职责（脚本自动登记）"


def split_readme(text: str):
    """把 README 拆成「正文」和「自动登记附录」两段。"""
    if BEGIN in text and END in text:
        head, rest = text.split(BEGIN, 1)
        _, tail = rest.split(END, 1)
        return head, tail
    return text, ""


def write_appendix(rows: list) -> None:
    """把待补条目写进 README 附录（保留正文，整块重生）。"""
    with open(README, encoding="utf-8") as fh:
        text = fh.read()
    head, tail = split_readme(text)
    head = head.rstrip() + "\n\n"
    block = BEGIN + "\n" + SECTION_TITLE + "\n\n"
    block += "> 由 `tools/check_file_registry.py --fix` 生成。**职责必须人工补写**，补完把该行删掉。\n\n"
    if rows:
        block += "| 文件 | 职责 |\n|---|---|\n"
        for rel in rows:
            block += "| `%s` | TODO：待补职责 |\n" % rel
    else:
        block += "_当前没有待补条目。_\n"
    block += "\n" + END + "\n"
    with open(README, "w", encoding="utf-8") as fh:
        fh.write(head + block + (tail.lstrip("\n") if tail.strip() else ""))


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("-v", "--verbose", action="store_true")
    ap.add_argument("--fix", action="store_true",
                    help="把未登记文件自动写进 README 附录（职责留 TODO 待人工补）")
    args = ap.parse_args()

    if not os.path.isfile(README):
        print("缺少 README_AI.md")
        return 1
    with open(README, encoding="utf-8") as fh:
        text = fh.read()

    # 附录里的条目不算「已写明职责」——只有正文提到才算
    body, _ = split_readme(text)

    files = collect()
    name_counts = {}
    for _rel, name in files:
        name_counts[name] = name_counts.get(name, 0) + 1

    missing = []
    for rel, name in files:
        registered = (rel in body) or (name_counts[name] == 1 and name in body)
        if registered:
            if args.verbose:
                print("  ok   " + rel)
        else:
            missing.append(rel)

    if args.fix:
        write_appendix(missing)
        print("已把 %d 条未登记文件写入 README 附录（职责待补 TODO）" % len(missing))
        return 0

    print("扫描 %d 个文件，正文已登记 %d，未登记 %d" % (len(files), len(files) - len(missing), len(missing)))
    print("判定：相对路径命中，或文件名在全工程唯一且命中；同名文件不互相顶替")
    if missing:
        print("\n未登记（补进 §4 职责表，一律写相对路径）：")
        for rel in missing:
            print("  - " + rel)
        return 1
    print("全部已登记 ✓（附录里若有 TODO 行，说明职责还没写）")
    return 0


if __name__ == "__main__":
    sys.exit(main())
