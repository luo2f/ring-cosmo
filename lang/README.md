# Ring Cosmo 多语言（i18n）规范

## 设计原则

- **中文为源**：`zh_CN` 是 source locale，所有 key 必须先在源包存在；其他语言缺 key 时回退到 `zh_CN`，绝不回退到空。
- **全量 key 化**：游戏内一切可显示文本不写死在 Def/代码里，只存 key，译文集中在 `lang/<locale>.json`。
- **占位符一致**：同一 key 在所有语言里的占位符集合必须完全相同（校验器强制）。
- **Mod 友好**：Mod 可自带 `lang/<locale>.json` 追加/覆盖 key（见下方 Mod 规范）。

## Key 命名

| 域 | 格式 | 示例 |
|---|---|---|
| Def 文本 | `def.<DefType>.<defName>.<field>` | `def.EventDef.MeteorStrike.label` |
| UI 字符串 | `ui.<domain>.<name>` | `ui.command.assign` |
| 事件模板 | `event.<defName>.<slot>` | `event.MeteorStrike.message` |

- 段名用 PascalCase（DefType / defName）或 snake_case（field / domain / name），不含空格。
- 正则：`^(def|ui|event)\.[A-Za-z0-9_]+(\.[A-Za-z0-9_]+)+(#(zero|one|two|few|many|other))?$`
- **复数后缀**：`key#one` / `key#other` / `key#few`，中文用 `#other` 兜底；缺 `#other` 视为不完整。

## 占位符与复数

- 命名占位符：`{pawn}`、`{sector}`、`{count}`；正则 `\{([A-Za-z_][A-Za-z0-9_]*)\}`。
- 位置由各语言语法自定（如 `{pawn} 在 {sector} 死亡` 可译为 `{pawn} died in {sector}`），但**占位符名字与数量必须一致**。
- 数字/时间等也用占位符，不在译文里写死格式；运行时按 locale 格式化后填入。
- 复数按 CLDR 六类（`zero/one/two/few/many/other`），游戏只需实现所用语言涉及的类别。

## 语言包文件

`lang/<locale>.json`：

```json
{
  "meta": { "locale": "zh_CN", "source": true, "fallback": null, "name": "简体中文" },
  "strings": {
    "def.EventDef.MeteorStrike.label": "陨石撞击",
    "event.MeteorStrike.message": "{pawn} 在 {sector} 遭遇陨石撞击",
    "ui.command.assign": "指派"
  }
}
```

| meta 字段 | 说明 |
|---|---|
| `locale` | 语言代码，与文件名一致（zh_CN / en / ...） |
| `source` | 是否为源语言包，全局恰好一个为 true |
| `fallback` | 缺 key 时回退到的 locale；源包为 null，其他包填 `zh_CN` |
| `name` | 语言显示名 |

## 与 Def 的衔接

- `label`、`description` 字段存 key 字符串；Def 本身不含任何译文。
- `EventDef.messageKey`（可选）指向事件消息模板 key，模板带占位符。
- 未来新增可显示字段时，在 `defs/_schema.json` 的 `$i18n.i18nFields` 登记，校验器会自动检查。
- 示例期（本次）：只有 3 个 Def 改成 key，其余仍是中文文本——校验器对未 key 化的字段**告警不报错**，待全量迁移后再开 `--strict`。

## Godot 侧读取（引擎部署后）

- 启动时扫描 `lang/*.json` 建 `I18nDatabase`（Refcounted，非 Node，符合数据/节点分离红线）。
- 查询 `I18nDatabase.tr(key, placeholders, locale)` → 按 locale→fallback 链取串 → 替换占位符 → 复数按 count 选后缀。
- UI 节点在 `_ready` 订阅 locale 切换信号，切换时重刷文本；**不要在每帧查表**。
- 语言包随 Def 一起走 Mod 加载器：核心包先注册，Mod 包按依赖顺序覆盖同名 key。

## Mod 翻译包

```
mods/<mod_id>/
├── lang/
│   └── en.json        # 可选，追加/覆盖 key，格式同核心语言包
└── ...
```

- Mod 的 `lang/<locale>.json` 结构同核心包，`meta.source` 必须为 false。
- 同名 key 覆盖核心（用于修正误译或适配mod专有名词）；不同 key 追加。
- 校验器会检查 Mod 语言包的 key 格式、占位符一致性，以及是否覆盖了不存在的 key（告警）。

## 校验

```bash
python3 tools/validate_i18n.py              # 校验语言包与 Def 文本
python3 tools/validate_i18n.py --strict     # 未 key 化的 Def 文本也报错
python3 tools/validate_i18n.py --json       # 机器可读输出
```

校验项：源包唯一性、meta 合法、key 格式、占位符一致性、复数后缀配对、Def i18n 字段的 key 存在性、未 key 化告警、Mod 语言包覆盖检查。
