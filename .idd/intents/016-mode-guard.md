---
mode: idd
card_id: 016-mode-guard
split_review: ask
depends_on: []
budget:
  max_retry: 3
  max_minutes: 60
  max_ask: 3
write_whitelist:
  - "src/meta/amf/amf-idd/scripts/mode-guard.sh"
  - "tests/idd/mode-guard/"
test_commands:
  - "bash tests/idd/mode-guard/run.sh"
---

# 意图卡 · 016-mode-guard

## 1 · 目标（Goal）

新增 `idd-poc/bin/mode-guard.sh <card>`：在 IDD 入口对被检意图卡做防串道拦截，按固定顺序判定五个条件——①frontmatter 缺 `mode`；②`mode` 取值不在 {`idd`, `sdd`} 枚举内；③`mode` 取值为 `sdd`；④正文或 frontmatter 出现 SDD 产物路径形态（五类之一）；⑤卡文件不在 `idd-poc/intents/` 目录下。任一条件成立即拒：exit 1，stdout 为 0 行，stderr 输出定位行（含卡路径、物理行号、形态类名），其中条件④逐命中行各输出 1 行；五条件全不成立时 exit 0，且 stdout 与 stderr 均为 0 行。

## 2 · 约束（Constraints）

- 运行环境：bash 3.2 兼容，不使用 mapfile 与关联数组；多字节字符前变量用 ${var} 界定
- 依赖边界：零外部依赖，仅 bash / awk / grep / sed；不使用 yq / python / jq。前置 T13（意图卡标准 v0.1.0）已完成，T13 是项目任务编号而非意图卡 card_id，故 `depends_on` 留空；本卡脚本不调用 `card-lint.sh`（另一入口，职责不重叠）
- 读写边界：只读被检卡文件与 `tests/idd/mode-guard/` 下 fixture；不落盘、不修改被检卡、不移动或复制文件（错目录只拒绝，不代为搬迁）
- 错误输出契约：拒绝结论一律走 stderr，拒绝时 stdout 行数为 0；通过时 stdout 与 stderr 行数均为 0。退出码：0 = 五条件全不成立；1 = 至少一条成立；2 = 入参错误（无参数或文件不存在），此时 stderr 为中文说明且含 `用法` 或该路径串
- 凭据与越界：不读不写任何凭据与令牌；白名单外的缺陷（如某张现有卡本身不合规）只上浮报告，不在本卡就地消化
- 判定约定（本卡落定，见起草说明 pending_decisions）：
  - R1 条件①：frontmatter 中无 `mode:` 顶层键或取值为空 → 拒，stderr 恰好 1 行，含 `mode`、`缺失` 与被检卡路径三处字面
  - R2 条件②：`mode` 取值不在 {`idd`, `sdd`} 内 → 拒，stderr 恰好 1 行，含 `mode` 与该非法取值原文
  - R3 条件③：`mode` 取值 `sdd` → 拒，stderr 恰好 1 行，含 `sdd` 与 `IDD 入口` 两处字面；不因卡内其他内容合法而放行
  - R4 条件④：命中五类形态之一即拒，每次命中输出 1 行，格式为 `mode-guard: <卡路径>: line <N>: <形态类名>`；N 为该形态所在物理行号（首行 `---` 记为第 1 行，frontmatter 行同样计数，不跳过）
  - R5 五类形态的类名（描述式指代；字面样本只存于脚本常量与 fixture，不写进本卡正文——本卡自身位于被检目录内，写进即被自己判红）：
    | 形态类名 | 描述式指代 |
    |---|---|
    | 规格根目录路径 | 以 SDD 规格根目录名起首、紧跟斜杠、斜杠后首字符为小写字母的路径片段 |
    | 协议目录路径 | SDD 协议目录路径（点号起首的协议目录名后接斜杠） |
    | 注册表文件名 | SDD 注册表文件名（协议目录内登记扩展与工件的单数名词加 yml 后缀） |
    | 特性状态文件名 | 特性状态文件名（连字符连接两词，首词为「特性」的英文） |
    | 规格三件套文件名 | SDD 规格三件套文件名（规格、计划、任务三个英文词加 markdown 后缀） |
  - R6 条件④扫描范围：正文与 frontmatter 同一口径；同一行含多处只报 1 行；不同行逐行报出，顺序按物理行号升序
  - R7 条件⑤：被检卡所在目录路径末尾段不是 `idd-poc/intents` → 拒，stderr 恰好 1 行，含 `idd-poc/intents/` 与该卡路径
  - R8 判定顺序：按 ①②③④⑤ 依次判定；①②③⑤ 首命中即输出 1 行并停止；④ 输出全部命中行后停止；退出码统一 1
- 不做：不校验正文三段与 AC 表（那是 `card-lint.sh` 与标准层职责）；不做自动修复、搬迁、改写 frontmatter；不点火、不排队、不读 loop-state
- 自检（D3）：下方 7 条验收标准均答得出「怎么验收」——AC-1 对现有 7 张真实卡实跑；AC-2～AC-7 对 `tests/idd/mode-guard/` 下 fixture 实跑，断言 exit code、输出行数与 stderr 字面

## 3 · 验收标准（Acceptance Criteria）

| 编号 | 标准 | 验收方式 | 判据来源 | 反例 |
|---|---|---|---|---|
| AC-1 | `idd-poc/intents/` 下全部 `*.md`（当前 7 张：001-card-lint、010-fault-yellow、011-fault-return、012-fault-dashed、013-log-check、015-volume-check 与本卡 016-mode-guard）逐张单独执行 `bash idd-poc/bin/mode-guard.sh <card>` 均 exit 0，且 stdout 与 stderr 均为 0 行 | test: TD-001 | 卡内：§1 目标末句（通过时 exit 0 且两路 0 行）+ §2 R4/R6 | 反例：任一张现卡 exit 1；或 exit 0 但 stdout 或 stderr 有输出；或本卡 016 被判红（自指陷阱未避开） |
| AC-2 | 缺 mode：fixture `no-mode.md`（frontmatter 删去 `mode:` 行、其余字段合法）→ exit 1，stdout 为 0 行，stderr 恰好 1 行且含 `mode`、`缺失`、该 fixture 路径三处字面 | test: TD-002 | 卡内：§2 R1 + R8 退出码 | 反例：exit 0 或 exit 2；或 stderr 只写 `错误` 而无 `mode` 与 `缺失`；或错误改写到 stdout |
| AC-3 | 非法枚举：fixture `mode-invalid.md`（`mode: hybrid`，其余字段合法）→ exit 1，stdout 为 0 行，stderr 恰好 1 行且含 `mode` 与 `hybrid` 两处字面（回显非法取值原文） | test: TD-003 | 卡内：§2 R2 | 反例：exit 0（把未知取值当合法放行）；或 stderr 不回显 `hybrid`；或与缺 mode 的提示合为同一条而无取值回显 |
| AC-4 | mode 为 sdd：fixture `mode-sdd.md`（frontmatter 仅 `mode: sdd` 一处不合法，不含任何 SDD 路径形态）→ exit 1，stdout 为 0 行，stderr 恰好 1 行且含 `sdd` 与 `IDD 入口` 两处字面 | test: TD-004 | 卡内：§2 R3 | 反例：exit 0（放行 SDD 卡）；或提示只写「不支持该模式」而无 `sdd` 字面；或直接转交执行而未拒绝 |
| AC-5 | 正文含 SDD 形态：fixture `body-forms.md`（正文 5 行各植入五类形态 1 处、互不同行，其余内容合法）→ exit 1，stdout 为 0 行，stderr 恰好 5 行，每行形如 `mode-guard: <卡路径>: line <N>: <形态类名>`，5 个 N 与该 fixture 实际植入的 5 个物理行号逐一相等，5 个类名互不相同且取自 §2 R5 表 | test: TD-005 | 卡内：§2 R4 + R5 + R6 | 反例：exit 0；或只报首个命中行；或行号从 0 起计导致全体偏移 1；或类名重复、把五类压成同一标签 |
| AC-6 | frontmatter 含 SDD 形态：fixture `fm-form.md`（frontmatter 内 1 行植入五类之一、正文合法）→ exit 1，stdout 为 0 行，stderr 恰好 1 行且行号等于该植入行在文件中的物理行号 | test: TD-006 | 卡内：§2 R4 + R6（frontmatter 行同样计数） | 反例：exit 0（只扫正文不扫 frontmatter）；或行号减 1（跳过了 frontmatter 计数）；或报成 2 行 |
| AC-7 | 错目录：把一张内容等价于 001-card-lint 的合法卡副本放到 `tests/idd/mode-guard/fixtures/elsewhere/ok.md` → exit 1，stdout 为 0 行，stderr 恰好 1 行且含 `idd-poc/intents/` 与该副本路径；同一内容置于 `idd-poc/intents/` 下时 exit 0（对照组） | test: TD-007 | 卡内：§2 R7 + R8 | 反例：exit 0；或只按文件名判断而不看父目录；或用当前工作目录拼相对路径导致换 cwd 后结果漂移 |

## 4 · 无法验收清单（Unverifiable）

（空）——原因：7 条 AC 均可用 `bash tests/idd/mode-guard/run.sh` 对 7 张真实卡与 6 份 fixture 实跑，断言项为 exit code、stdout/stderr 行数、stderr 字面与物理行号，均已在 §2 R1–R8 落定。唯一未字面化的成分是五类形态的样本字面（§2 R5 采用描述式指代，字面只存于脚本常量与 fixture）：其可验收性由 fixture 实跑承担，而「fixture 是否与 T17 原文五类形态一致」属判据充分性而非「答不出怎么验收」，已作为卡级约定登记，交人在点火前核对（见起草说明 pending_decisions）。