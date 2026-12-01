---
card_id: fixture-valid
mode: idd
split_review: auto
depends_on: []
budget:
  max_retry: 3
  max_minutes: 60
  max_ask: 3
write_whitelist:
  - src/
test_commands:
  - "bash tests/run.sh"
---

# 目标

fixture 合法卡：结构与字段完整，约束覆盖五类，供 card-lint 正向用例使用（3 个 test + 1 个 semantic，占比 25%）。

# 约束

- 运行环境：bash 3.2 兼容，不使用 mapfile
- 依赖边界：零外部依赖，仅 bash / grep / awk
- 读写边界：只读被校验文件，不落任何文件
- 错误输出契约：错误走 stderr，合法时 exit 0 且无输出
- 凭据与越界：无凭据操作；越界即报错（白名单外不写）

# 验收标准

| # | 标准 | 验收方式 | 判据来源 | 反例 | 断言覆盖 |
|---|------|---------|---------|------|---------|
| AC-1 | 结构完整即合法 | test: TD-001 | 卡内：本节 AC-1 | 反例：缺 card_id 的卡 | 断言: exit=0; 无输出 |
| AC-2 | 缺必填字段可检出 | test: TD-002 | 卡内：本节 AC-2 | 反例：漏 write_whitelist | 断言: exit=1; stderr 含"card_id" |
| AC-3 | 正文段缺失可检出 | test: TD-003 | 卡内：本节 AC-3 | 反例：删除验收标准段 | 断言: exit=1; stderr 含"验收标准" |
| AC-4 | 错误信息人类可读 | semantic | 卡外：src/meta/amf/amf-idd/standards/intent-contract.md#SC-08@0.2.0 | 无反例：可读性无机械反例 | 断言: 不适用（人检） |

# 无法验收清单

（空：本卡 4 条标准均已可判，无"答不出怎么验收"的项）