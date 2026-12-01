---
# 意图卡 · 首次点火（T8）
card_id: 001-card-lint
mode: idd
split_review: ask          # 首次点火：编译完成后等人按点火键（D8 原则①）
depends_on: []             # 无前置卡
budget:                    # 默认 3 / 60min / 3（首卡从简不覆盖）
  max_retry: 3
  max_minutes: 60
  max_ask: 3
write_whitelist:
  - src/meta/amf/amf-idd/scripts/
  - tests/idd/
test_commands:
  - "bash tests/idd/card-lint/run.sh"
---

# 目标

给 idd-poc 提供意图卡校验器 `idd-poc/bin/card-lint.sh`：单参数调用（意图卡路径），对 frontmatter 必填字段、budget 取值、三段正文结构做校验。通过时 exit 0 且无错误输出；失败时 exit 1 并逐条输出中文错误，指明缺什么/错什么。定位：T7 入口 P0.2 结构化检查清单的机器化——本卡自身即首次点火的真实需求。

# 约束

- bash 3.2 兼容：无 mapfile；空数组长度守卫；多字节字符前变量用 `${var}` 界定（项目既有教训）
- 零外部依赖：仅 bash / awk / grep / sed 核心工具
- 校验器只读：不得修改被校验的意图卡文件
- 错误输出走 stderr（stdout 留给摘要或为空）
- 边界即卡边界：本卡只做**结构与字段**校验；"AC 是否可验收"等语义判断属 T6 编译期职责，不在本卡范围
- 凭据类操作不存在（纯只读工具）

# 验收标准

> 编号供追溯（T6 编译回填"验收方式"列；每条须答得出怎么验收——D3 自检已过）

| # | 标准（怎么验收） | 验收方式 |
|---|------|---------|
| AC-1 | 对结构完整的合法卡（fixture `valid.md`：必填字段齐 + budget 合法 + 三段齐 + 验收方式列可空）exit 0 且 stderr 无错误 | test: TD-001 |
| AC-2 | 缺任一必填字段 → exit 1 且错误信息含缺失字段名（五个 fixture：缺 card_id / mode / split_review / write_whitelist / test_commands 各一） | test: TD-002 |
| AC-3 | mode 非 idd（fixture `sdd-mode.md`，mode: sdd）→ exit 1 且输出含"非 IDD"承接提示 | test: TD-003 |
| AC-4 | 三段正文缺失任一（fixture：缺目标 / 缺约束 / 缺验收标准各一）→ exit 1 且指明缺的段名 | test: TD-004 |
| AC-5 | budget 存在但取值非法（fixture：`max_retry: 0`、`max_minutes: abc`）→ exit 1 且指明非法字段与值 | test: TD-005 |
| AC-6 | 错误信息人类可读：简体中文、每条指明出问题的字段/段位置，不输出裸 traceback/栈类噪音 | semantic |
