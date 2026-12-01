---
mode: idd
card_id: 023-root-override
split_review: ask
depends_on: []
budget:
  max_retry: 3
  max_minutes: 90
  max_ask: 3
write_whitelist:
  - "src/meta/amf/amf-idd/scripts/idd.sh"
  - "src/meta/amf/amf-idd/scripts/idd-next.sh"
  - "src/meta/amf/amf-idd/scripts/verify-objective.sh"
  - "src/meta/amf/amf-idd/scripts/loop-state.sh"
  - "tests/idd/root-override/"
test_commands:
  - "bash tests/idd/card-lint/run.sh"
  - "bash tests/idd/idd-entry/run.sh"
  - "bash tests/idd/log-check/run.sh"
  - "bash tests/idd/cmd-guard/run.sh"
  - "bash tests/idd/mode-guard/run.sh"
  - "bash tests/idd/volume-check/run.sh"
  - "bash tests/idd/root-override/run.sh"
---

# 意图卡 · 023-root-override

## 1 · 目标（Goal）

引擎四脚本（scripts/idd.sh · scripts/idd-next.sh · scripts/verify-objective.sh · scripts/loop-state.sh）的执行根从「SKILL_DIR 反推 git 顶层」改为可显式覆盖：环境变量 `IDD_PROJECT_ROOT`（四脚本全部认）与 `--root <path>` 参数（仅 verify-objective.sh 认）优先，git 顶层兜底，pwd 殿后。显式值生效时：意图卡与 run 目录按 `<执行根>/.idd/intents` 与 `<执行根>/.idd/runs` 解析；verify-objective.sh 的 diff 基线校验、变更集收集与测试命令 cwd 锚定执行根；loop-state.sh 的起点快照（git rev-parse HEAD / git diff / git ls-files）锚定执行根。显式路径不存在或非目录 → 该脚本 exit 2、stderr 含路径原文与「执行根」字样，不回退 git 顶层。未显式指定时，四脚本的输出、退出码、路径语义与改前一致（单仓零变化）。

## 2 · 约束（Constraints）

- 运行环境/兼容性：bash 3.2 兼容（macOS 自带 3.2.57 可实跑）；不用 mapfile 与关联数组；多字节字符紧邻变量用 `${var}` 界定。
- 依赖边界：零外部依赖，只允许 bash / awk / grep / sed / wc / cat / mktemp / git；不引入 yq / jq / python / node。
- 读写边界：四脚本读写面不变——idd.sh 与 idd-next.sh 零写盘；loop-state.sh 只写 `--run-dir` 及其下 `snap/`；verify-objective.sh 只写 `--out` 目录；新增 `tests/idd/root-override/` 只在 `mktemp -d` 临时目录造夹具仓（git init + 1 次 commit + 夹具卡 + tests/probe.sh），对引擎仓只读，不写引擎仓 `.idd/runs/`、不改既有卡。
- 错误输出契约：显式执行根无效（目录不存在）→ exit 2、stderr 至少 1 行且含路径原文与「执行根」字样；四脚本既有退出码语义不变（idd.sh 0/1/2 · idd-next.sh 0/1/2 · loop-state.sh 0/2/3 · verify-objective.sh 0/1/2）。
- 凭据与越界：无凭据、不联网、不触发任何签署类操作；白名单外缺陷只上浮不就地消化——已上浮 1 处：cmd-guard.sh 与 volume-check.sh 同样以 SKILL_DIR 反推 git 顶层，BK-001 未把二者列入本卡四脚本，留待后续卡处置（见起草说明）。
- R1 解析次序（四脚本统一）：`--root`（仅 verify-objective.sh）> `IDD_PROJECT_ROOT` > `git -C <SKILL_DIR> rev-parse --show-toplevel` > `pwd`。env 与 param 值剥首尾空白后为空串时视为未提供。未提供时后两级解析与现状一致，含 SKILL_REL 前缀剥离的现状分支（SKILL_DIR 不在执行根下时 SKILL_REL 为绝对路径）。
- R2 显式根校验与归一：显式值经 `cd <path> && pwd` 归一为绝对路径；归一失败 → exit 2 且 stderr 含路径原文，不回退 git 顶层。param 先于 env 生效：`--root` 已给出且有效时不再校验 env 值（坏 env 值被短路）。
- R3 cwd 锚定：idd.sh、idd-next.sh、verify-objective.sh 维持既有「解析后 cd 执行根」行为；loop-state.sh 仅在显式覆盖生效时 cd 执行根（起点快照与 rollback 的 git 操作随之锚定），未显式覆盖时不 cd——「在目标 git 仓库根目录调用」既有约定与相对 `--intent` / `--run-dir` 语义零变化；显式覆盖生效时，loop-state.sh 的相对路径参数以执行根为基准。
- R4 公开接口：idd.sh 对外仍只有 `--new` / `<card>` / `--resume` 三形态，不加 `--root`；`--root` 只作为 verify-objective.sh 既有命名参数接口的新增项（usage 文本同步登记）；SKILL.md 与 protocol.md 本卡不改。
- R5 不做（non_goals）：不改 cmd-guard.sh 与 volume-check.sh 的根解析（同型问题上浮）；不做 registry、workspace clone、卡模型多仓字段（T24–T28 范围）；不改变未指定执行根时的任何路径语义与输出字节。
- 自检（D3）：4 条验收标准均答得出怎么验收——AC-1 由六套件 run.sh 的 exit code 断言；AC-2–AC-4 由 `tests/idd/root-override/run.sh` 对 mktemp 夹具仓实跑断言（输出行字面、状态文件字段值、探针文件内容、退出码）。

## 3 · 验收标准（Acceptance Criteria）

| 编号 | 标准 | 验收方式（编译后填） | 判据来源 | 反例 | 断言覆盖 |
|---|---|---|---|---|---|
| AC-1 | 未显式指定执行根时行为零变化：六个既有套件 card-lint / idd-entry / log-check / cmd-guard / mode-guard / volume-check 全量回归，各自 run.sh exit 0 | test: TD-001,TD-002,TD-003,TD-004,TD-005,TD-006 | 卡内：§1 末句 | 任一套件 exit 非 0；或套件自报 FAIL 行数非 0 | 断言: 六条命令 exit=0 |
| AC-2 | 环境变量覆盖生效：夹具仓 R（git init + 1 次 commit，含 `.idd/intents/023-fx.md` 与 `tests/probe.sh`，夹具卡 write_whitelist 含 `.idd/` 与 `tests/`、test_commands 为 `bash tests/probe.sh`）下，以引擎仓目录为 cwd 依次：① `IDD_PROJECT_ROOT=R bash idd.sh --new 023-fx` → exit 0、输出含 `STATUS: EXISTS` 且 REASON 行含 `.idd/intents/023-fx.md`；② `IDD_PROJECT_ROOT=R bash loop-state.sh init --intent <R>/.idd/intents/023-fx.md`（不给 --run-dir）→ exit 0、`<R>/.idd/runs/023-fx/loop-state.yaml` 生成且其中 git_snapshot 字段值等于 R 的 HEAD sha；③ `IDD_PROJECT_ROOT=R bash verify-objective.sh --intent <R>/.idd/intents/023-fx.md --out <R>/.idd/runs/023-fx` → exit 0、`<R>/tests/probe-out.txt` 生成且内容恰为 R 的绝对路径 | test: TD-007 | 卡内：§1 第 2 句；§2 R1、R3 | 反例 4 类：卡解析到引擎仓（`STATUS: DRAFT` 而非 EXISTS）；状态文件落在引擎仓 `.idd/runs` 或 git_snapshot 为引擎仓 HEAD；verify 在引擎仓取基线（exit 2）或测试命令 cwd 为引擎仓（probe-out.txt 内容为引擎路径或不生成） | 断言: ① exit=0 且含 `STATUS: EXISTS` 与 `.idd/intents/023-fx.md`; ② 状态文件存在于 R 且 git_snapshot=R 的 HEAD; ③ exit=0 且 probe-out.txt 内容==R |
| AC-3 | `--root` 参数优先于环境变量（仅 verify-objective.sh）：夹具仓 R 同 AC-2：① 无 env、`--root <R>` 调 verify-objective.sh（其余入参同 AC-2 ③）→ exit 0 且 `<R>/tests/probe-out.txt` 内容恰为 R；② `IDD_PROJECT_ROOT=<R>/../no-such-root`（不存在路径）且 `--root <R>` 同调 → exit 0 且 `<R>/tests/probe-out.txt` 内容恰为 R（坏 env 值被 `--root` 短路，不 exit 2） | test: TD-008 | 卡内：§1 第 1 句；§2 R2 | 反例 3 类：`--root` 不被认（回退 env 坏值报 exit 2）；env 先于 `--root` 校验导致误拒；`--root` 生效但测试命令 cwd 仍为引擎仓 | 断言: 两组 exit=0; 两组 probe-out.txt 内容==R |
| AC-4 | 无效显式根即拒 + 空值视为未提供：① `IDD_PROJECT_ROOT=<临时目录>/no-such-root` 分别调 idd.sh（`--new t-x`）、idd-next.sh（`t-x`）、loop-state.sh（`show --run-dir <临时目录>/any`）、verify-objective.sh（`--intent .idd/intents/001-card-lint.md`）→ 四次均 exit 2 且 stderr 含 `no-such-root` 路径原文；② `IDD_PROJECT_ROOT=`（空串）调 `bash idd.sh --new t-x2` → exit 0 且输出含 `STATUS: DRAFT` | test: TD-009 | 卡内：§1 第 3 句；§2 R1、R2 | 反例 3 类：无效根被回退 git 顶层（exit 0 或 1 而非 2）；错误行不含路径原文（定位不到哪个值错）；空串被当成无效根误拒 | 断言: ① 四次 exit=2 且 stderr 各含路径原文; ② exit=0 且含 `STATUS: DRAFT` |

## 4 · 无法验收清单（Unverifiable）

（空）——原因：4 条 AC 全部落在机器可判域（套件 exit code、输出行字面、状态文件字段值、探针文件内容、退出码），由 `bash tests/idd/root-override/run.sh` 与六个既有套件 run.sh 实跑断言。
