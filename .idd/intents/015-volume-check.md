---
mode: idd
card_id: 015-volume-check
split_review: ask
depends_on: []
budget:
  max_retry: 3
  max_minutes: 60
  max_ask: 3
  # declared_minutes: 45
write_whitelist:
  - "src/meta/amf/amf-idd/scripts/volume-check.sh"
  - "tests/idd/volume-check/"
test_commands:
  - "bash tests/idd/volume-check/run.sh"
---

# 意图卡 · 015-volume-check

## 1 · 目标（Goal）

新增 `idd-poc/bin/volume-check.sh <card>`：对单张意图卡做体量检测，逐项判定四个信号——①AC 条数 > 7 ②白名单中 IDD 域与外域并存 ③声明的预估时长超过 `budget.max_minutes` ④`depends_on` 非空。前三类任一命中时，stdout 每命中一类输出一行 `SPLIT-SUGGEST: <信号> <实测值>` 并 exit 3；仅第④类命中时 exit 0 并在 stdout 输出一行 `SERIAL-HINT: depends_on=<ids>`；入参错误（缺参数、文件不存在、无 frontmatter）exit 2 并中文写 stderr。定位：把 D7 体量检测从人工核对变为可执行判定，判定结果供人决定拆不拆卡。

## 2 · 约束（Constraints）

- 运行环境：bash 3.2 兼容，不使用 mapfile；多字节字符前变量用 ${var} 界定
- 依赖边界：零外部依赖，仅 bash / awk / grep / sed 核心工具；前置 T13（意图卡标准 v0.1）已完成，T13 是项目任务编号而非意图卡 card_id，故本卡 `depends_on` 留空
- 读写边界：只读被检意图卡与 `tests/idd/volume-check/` 下 fixture，不落任何文件，不修改被检卡
- 错误输出契约：判定结果（含 SPLIT-SUGGEST 与 SERIAL-HINT）一律走 stdout；入参错误说明走 stderr；退出码 0 = 无前三类信号（可带 SERIAL-HINT），3 = 前三类至少 1 类命中，2 = 入参错误（缺参数 / 文件不存在 / 首行非 `---` 或缺闭合 `---`）
- 凭据与越界：无任何凭据或令牌操作；白名单外的缺陷（如现有卡不合规）只上浮报告，不在本卡就地消化
- 判定约定（本卡落定，见起草说明 pending_decisions）：
  - 信号① AC 条数：统计正文中形如 `| AC-n |` 开头的表行，总数 > 7（即 ≥ 8）命中；恰为 7 不命中
  - 信号② 跨域：白名单条目先剥去行首 `./` 再按字面前缀归类——`idd-poc/` 或 `tests/idd/` 前缀属 IDD 域，其余前缀属外域；IDD 域与外域各存在至少 1 条即命中
  - 信号③ 声明时长：声明位置固定为 frontmatter `budget:` 块内的注释行 `# declared_minutes: <正整数>`（本卡 budget 块即样例）；声明值 > `budget.max_minutes` 命中；未声明的卡不触发本信号；等于 `budget.max_minutes` 不命中
  - 信号④ depends_on：`depends_on` 列表含至少 1 个 card_id 即输出串行提示，不参与退出码
- 输出行格式（供机检 needle 对齐，字面）：`SPLIT-SUGGEST: ac-count total=<N> limit=7`、`SPLIT-SUGGEST: cross-domain idd=<entry> external=<entry>`、`SPLIT-SUGGEST: duration declared=<N> budget=<M>`、`SERIAL-HINT: depends_on=<id1,id2>`
- 多信号并存：逐类输出全部命中项（每类 1 行），退出码取 3；depends_on 非空时 SERIAL-HINT 可与 SPLIT-SUGGEST 同时出现在 stdout
- 不做：串行调度（不读 loop-state、不排队、不点火、不调用任何调度脚本）；不做拆卡动作（只出信号）
- 自检（D3）：下方 7 条验收标准均答得出"怎么验收"——AC-1 对现有 5 张真实卡跑命令；AC-2～AC-7 对 `tests/idd/volume-check/` 下 fixture 跑命令核对 exit code 与 stdout

## 3 · 验收标准（Acceptance Criteria）

| # | 标准 | 验收方式 | 判据来源 | 反例 |
|---|------|---------|---------|------|
| AC-1 | 现有 5 张真实卡（`idd-poc/intents/001-card-lint.md`、`010-fault-yellow.md`、`011-fault-return.md`、`012-fault-dashed.md`、`013-log-check.md`，AC 数依次 6/3/3/3/4）逐张单独执行 `bash idd-poc/bin/volume-check.sh <card>` 均 exit 0，且 stdout 不含 `SPLIT-SUGGEST` | test: TD-001 | 卡内：§3 AC-1（5 个真实卡路径 + AC 数）+ §2 判定约定 | 反例：任一张现卡 exit 3；或输出含 SPLIT-SUGGEST；或 013（模板路径在 idd-poc/ 下）被判为跨域 |
| AC-2 | AC 条数信号：fixture `ac8.md`（8 行以 `AC-` 开头的表行、白名单仅 `idd-poc/bin/x.sh`、无 declared_minutes 注释、depends_on 空）→ exit 3，stdout 含 1 行 `SPLIT-SUGGEST: ac-count total=8 limit=7` | test: TD-002 | 卡内：§2 判定约定信号① + 输出行格式第 1 项 | 反例：exit 0；或输出 total=7；或只写中文"AC 过多"而无 total=/limit= 字面 |
| AC-3 | 跨域信号：fixture `cross-domain.md`（白名单含 `idd-poc/bin/x.sh` 与 `src/factory/x.sh` 各 1 条，其余信号不命中）→ exit 3，stdout 含 1 行且含 `SPLIT-SUGGEST: cross-domain` 与 `idd=idd-poc/bin/x.sh`、`external=src/factory/x.sh` 两处取值 | test: TD-003 | 卡内：§2 判定约定信号② + 输出行格式第 2 项 | 反例：exit 0；或把 `idd-poc/` 与 `tests/idd/` 判成两个域而误命中；或 external= 后为空 |
| AC-4 | 时长信号：fixture `duration-over.md`（`budget.max_minutes: 60` 且 budget 块含 `# declared_minutes: 90`，其余信号不命中）→ exit 3，stdout 含 1 行 `SPLIT-SUGGEST: duration declared=90 budget=60` | test: TD-004 | 卡内：§2 判定约定信号③ + 输出行格式第 3 项 | 反例：exit 0；或 declared= 取成注释外的其他数字；或把 90 与 60 的位置写反 |
| AC-5 | 边界不误报：fixture `ac7.md`（恰 7 条 AC）、`duration-equal.md`（`# declared_minutes: 60` 与 `max_minutes: 60` 相等）、`idd-only.md`（白名单仅 `idd-poc/` 与 `tests/idd/` 两类 IDD 前缀）各 exit 0 且 stdout 不含 `SPLIT-SUGGEST` | test: TD-005 | 卡内：§2 判定约定信号①②③的阈值与"不命中"分支 | 反例：恰 7 条判命中；声明值等于预算判命中；`tests/idd/` 被归为外域而命中 |
| AC-6 | depends_on 串行提示：fixture `with-depends.md`（`depends_on: [013-log-check]`，其余三信号均不命中）→ exit 0，stdout 含 1 行 `SERIAL-HINT: depends_on=013-log-check` 且不含 `SPLIT-SUGGEST` | test: TD-006 | 卡内：§2 判定约定信号④ + 输出行格式第 4 项 | 反例：exit 3；或 exit 0 但 stdout 无 SERIAL-HINT 行；或把 card_id 拼成列表字面 `[013-log-check]` |
| AC-7 | 入参错误：①无参数 ②文件路径不存在 ③fixture `no-frontmatter.md`（首行非 `---`）三种调用均 exit 2，stderr 含中文错误且分别含 `用法`、该路径串、`frontmatter` 三者之一对应关键词 | test: TD-007 | 卡内：§2 错误输出契约（退出码 2 的三种触发条件） | 反例：缺 frontmatter 时 exit 0 / 1 / 3；或错误写到 stdout；或 stderr 为空 |

## 4 · 无法验收清单（Unverifiable）

（空）——原因：7 条 AC 均可用 `bash tests/idd/volume-check/run.sh` 对 5 张真实卡与 7 份 fixture 实跑，断言项（exit code、stdout 字面行、stderr 关键词）均已在卡内给出；无依赖人裁定业务口径的条目。