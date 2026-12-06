# Ring Cosmo Mod 规范

## 目录结构

```
mods/<mod_id>/
├── mod.json           # 清单（必需）
├── defs/              # 新增 Def（JSON 数组，命名任意）
│   └── *.json
├── patches/           # Patch 操作（可选）
│   └── *.json
└── lang/              # 翻译包（可选，追加/覆盖 key）
    └── <locale>.json
```

## 翻译包

Mod 可在 `lang/<locale>.json` 提供译文，格式与核心语言包一致（`meta` + `strings`）：

```json
{
  "meta": { "locale": "en", "source": false, "fallback": "zh_CN", "name": "English" },
  "strings": {
    "def.TraitDef.NightOwl.label": "Night Owl",
    "ui.command.assign": "Assign"
  }
}
```

- `meta.source` 必须为 false（源语言只有核心包的中文本）。
- 同名 key 覆盖核心译文（改误译/适配专有名词），新 key 追加。
- 占位符集合须与核心一致，`validate_i18n.py` 会校验。详见 `lang/README.md`。

## mod.json 字段

| 字段 | 必需 | 说明 |
|---|---|---|
| `id` | 是 | 全局唯一 id（应与目录名一致） |
| `name` | 是 | 显示名 |
| `version` | 是 | 语义化版本 |
| `author` | 否 | 作者 |
| `description` | 否 | 描述 |
| `depends` | 否 | 依赖的 mod id 列表，按拓扑顺序加载 |

## Def 文件格式

每个 `.json` 文件是一个 Def 数组，元素须含 `def_type` 与 `defName`：

```json
[
  {
    "def_type": "TraitDef",
    "defName": "NightOwl",
    "label": "夜猫子",
    "moodBias": 0.02
  }
]
```

- `defName` 全局唯一（核心 + 所有 mod 一起校验，重复即报错）。
- 引用字段填目标 Def 的 `defName`，校验器会核对目标存在且类型匹配。
- 字段规范见 `defs/_schema.json`；未知字段只告警不报错（为后续扩展留口）。

## Patch 格式

`patches/*.json` 是 Patch 操作数组，每条含 `op` / `target` / `value`：

```json
[
  { "op": "replace", "target": "StandardFrame.mass", "value": 4 },
  { "op": "add", "target": "Steady.intensityMultiplier", "value": 0.95 }
]
```

| op | 语义 |
|---|---|
| `add` | 在目标路径添加/插入字段 |
| `replace` | 替换已存在字段（字段不存在则报错） |
| `remove` | 删除字段 |

`target` 格式：`defName.field.path`，支持点分路径与数组下标。Patch 按 mod 依赖顺序应用。

## 校验

```bash
python3 tools/validate_defs.py
```

校验语法、必填、类型、引用、唯一性、Patch 路径与依赖顺序。改动 Def 后务必先过校验。
