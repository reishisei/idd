---
mode: idd
card_id: 018-cmd-guard
split_review: ask
depends_on: []
budget:
  max_retry: 3
  max_minutes: 90
  max_ask: 3
write_whitelist:
  - "src/meta/amf/amf-idd/scripts/cmd-guard.sh"
  - "src/meta/amf/amf-idd/orchestrator/command-whitelist.txt"
  - "src/meta/amf/amf-idd/scripts/verify-objective.sh"
  - "src/meta/amf/amf-idd/orchestrator/reference/protocol.md"
  - "tests/idd/cmd-guard/"
test_commands:
  - "bash tests/idd/cmd-guard/run.sh"
---

# 意图卡 · 018-cmd-guard

## 1 · 目标（Goal）

循环内的 shell 命令在执行前先过白名单：新增 `idd-poc/bin/cmd-guard.sh`，提供 `check`（只判定、不执行）与 `run`（判定通过才用 `bash -c` 执行）两个子命令。判定结论以固定字面给出——放行时 exit 0、stdout 恰 1 行 `ALLOW rule=<id>`、stderr 0 行；拒绝时 check 为 exit 1、run 为 exit 126，两种情况 stdout 均 0 行、stderr 恰 1 行 `cmd-guard: DENY rule=<id>: <命令原文>`，被拒命令不执行。每次判定在给定 `--log <file>` 时追加 1 行固定字段记录，未给 `--log` 时零落盘。`idd-poc/verifier/verify-objective.sh` 把 test_commands 改由 `run` 通道执行：被拒那条在 `verify-result.yaml` 记 `denied: true` 与 `rule: "<id>"`，判定整体 `verdict: red`、脚本 exit 1，并在输出目录追加 `cmd-audit.log`；白名单外的验收命令因此在循环客观层被拦下，而非事后追责。协议正文新增 §0.3 小节承载该机制、改写 §8 第 1 条，使 `SKILL.md` 与 `protocol.md` 中对 §0.3 的引用均有落点。

## 2 · 约束（Constraints）

- 运行环境：bash 3.2 兼容（本机 macOS 3.2.57 可实跑）；不使用 mapfile 与关联数组；多字节字符紧邻变量时用 `${var}` 界定；新脚本首行 `#!/usr/bin/env bash`，以 `set -u` 运行。
- 依赖边界：零外部依赖，只允许 bash / awk / grep / sed / wc / cat / mktemp（测试侧）；不引入 yq / jq / python / node。
- 读写边界：`check` 不执行被检命令、不写任何文件；`run` 只执行通过判定的命令；策略文件只读；`--log` 是唯一写入口且只追加；`verify-objective.sh` 只写 `--out` 目录内既有产物与 `cmd-audit.log`；本卡不改 `idd-poc/runs/` 下既有内容，不改 `idd-poc/intents/` 下既有卡。
- 错误输出契约：check 放行 → exit 0、stdout 恰 1 行、stderr 0 行；check 拒绝 → exit 1、stdout 0 行、stderr 恰 1 行；run 放行 → 子命令退出码原样透传（0–125），stdout/stderr 原样透传、guard 不追加输出；run 拒绝 → exit 126、stdout 0 行、stderr 恰 1 行；入参错误（缺子命令、未知子命令、缺 `--`、命令为空、命令含换行、`--log` 父目录不存在、策略文件缺失或行格式非法）→ exit 2、stdout 0 行、stderr 恰 1 行且含 `用法` 或 `策略`。
- 凭据与越界：不读不写任何凭据与令牌，不联网；白名单外缺陷只上浮不就地消化，已登记 1 处——`protocol.md` 中 `§0.2` 与 `§0.4` 同样没有对应小节，本卡按需求只修 `§0.3`，其余留作上浮。
- R1 调用形态（本卡落定，见起草说明 pending_decisions）：
  - `bash idd-poc/bin/cmd-guard.sh check [--log <file>] -- <command>`
  - `bash idd-poc/bin/cmd-guard.sh run [--log <file>] -- <command>`
  - `<command>` 以单个 argv 传入；`run` 内部用 `bash -c "$cmd"` 执行；`--log` 至多 1 次，`--` 之后恰 1 个参数。
- R2 策略文件：路径 `idd-poc/orchestrator/command-whitelist.txt`，UTF-8，每行 `<action> <rule_id> <prefix>`；`action` 取 `allow` 或 `deny`；`rule_id` 匹配 `^[a-z][a-z0-9-]*$`；`prefix` 为第三个 token 起的余下原文（首尾空白剥离，内部空格保留）；空行与 `#` 起首行忽略。至少含下列规则（可增补，不得删除或放宽）：

  | rule_id | action | prefix |
  |---|---|---|
  | test-runner | allow | `bash tests/` |
  | gate-bin | allow | `bash idd-poc/bin/` |
  | state-bin | allow | `bash idd-poc/orchestrator/` |
  | read-git | allow | `git status` |
  | read-git-diff | allow | `git diff` |
  | read-git-log | allow | `git log` |
  | read-ls | allow | `ls` |
  | read-cat | allow | `cat` |
  | read-grep | allow | `grep` |
  | deny-git-write | deny | `git push` |
  | deny-install | deny | `npm install` |

- R3 前缀匹配：命令串以 `prefix` 起首、且 `prefix` 之后为串尾或空白字符（token 边界）即为命中；以 `/` 结尾的 `prefix` 视为目录前缀，起首即命中（不再要求 token 边界，如 `bash tests/` 命中 `bash tests/idd/...`）；比较大小写敏感；不做变量展开、不解析 `cd`、不剥离 `env` 前缀。命中多条 allow 时取文件中自上而下第一条；同一 `rule_id` 重复出现视为策略非法（exit 2）。
- R4 元字符：命令串含分号、双与号、双竖线、单竖线、单与号、大于号、小于号、反引号、`$(` 任一 → 判定拒绝，`rule_id` 固定 `meta-char`；引号内出现同样拒绝（PoC 已知误杀，见起草说明 non_goals）。
- R5 判定顺序：入参校验 → 元字符 → deny 规则 → allow 规则 → 固定 `default-deny`；deny 命中即停，不再看 allow。
- R6 结论输出：check 放行 stdout 恰 1 行 `ALLOW rule=<rule_id>`；拒绝行统一为 `cmd-guard: DENY rule=<rule_id>: <命令原文>`，写入 stderr 恰 1 行；`run` 放行时 guard 不输出任何自有行。
- R7 记录格式：`--log <file>` 时每次调用追加 1 行，字段顺序固定为 `ts=<YYYY-MM-DDTHH:MM:SS±ZZZZ> mode=<check 或 run> verdict=<allow 或 deny> rule=<rule_id> exit=<n 或 -> cmd=<命令原文>`；check 的 `exit` 取 guard 自身退出码 0 或 1；run 的 `exit` 取子进程退出码，被拒记 `-`；`cmd=` 之后直到行尾均为命令原文，故每次调用恰 1 行。
- R8 verifier 接入：`verify-objective.sh` 的每条 test_command 改经 `run` 通道执行，`--log` 固定为 `<out_dir>/cmd-audit.log`（追加）。记录字段：既有 `cmd` / `exit_code` / `seconds` / `status` 保留；新增 `rule: "<rule_id>"` 与 `denied: true|false`；被拒时 `exit_code: 126`、`status: fail`。任一条被拒即 `tests.status: fail`、`verdict: red`、脚本 exit 1。
- R9 §0.3 落笔：`protocol.md` 在 `## 0 · 全局铁律` 六条列表之后、紧邻的 `---` 之前新增三级标题 `### 0.3 · 命令白名单（执行前预检 + 真实拦截）`，正文非空且含 `idd-poc/bin/cmd-guard.sh`、`idd-poc/orchestrator/command-whitelist.txt`、`default-deny`、`exit 126` 四处字面；§8 第 1 条改写为含 `cmd-guard.sh` 与 `协议层` 两处字面，且全文不再出现 `无平台级拦截`；`SKILL.md` 不改动，其第 67 行对 `§0.3` 的引用由新增标题解析。
- R10 不做（non_goals）：不做操作系统级隔离（容器、seccomp、用户隔离、内核沙箱一律不涉及）；不拦截 agent 直接在自己 shell 输入的命令（无平台钩子，只提供 `run` 入口 + 协议强制 + verifier 自动边界）；不改 `idd-poc/bin/idd-next.sh` 的 GATE 自动执行路径；不新增 `§0.2` 与 `§0.4` 小节。
- 自检（D3）：7 条验收标准均答得出「怎么验收」——AC-1 至 AC-5 对 `tests/idd/cmd-guard/run.sh` 内 fixture 实跑断言 exit code、两路行数与字面；AC-6 用临时卡实跑 `verify-objective.sh` 后断言 yaml 字段与副作用文件；AC-7 用 grep/awk 断言协议正文标题与字面。

## 3 · 验收标准（Acceptance Criteria）

| 编号 | 标准 | 验收方式 | 判据来源 | 反例 | 断言覆盖 |
|---|---|---|---|---|---|
| AC-1 | 五组放行断言：① `check -- bash tests/idd/cmd-guard/run.sh` 为 exit 0、stdout 恰 1 行 `ALLOW rule=test-runner`、stderr 0 行；② `check -- bash idd-poc/bin/card-lint.sh --std 0.2.0 <本卡>` 为 exit 0、stdout 恰 1 行 `ALLOW rule=gate-bin`；③ `check -- git status --porcelain` 为 exit 0、stdout 恰 1 行 `ALLOW rule=read-git`；④ `check -- bash tests/idd/cmd-guard/fixtures/touch-marker.sh <临时目录>/a.txt` 为 exit 0 且 `a.txt` 不存在；⑤ 运行时枚举 `idd-poc/intents/*.md`，抽取每张卡 `test_commands` 的每一条（含本卡共 10 张卡、10 条），逐条 check 均 exit 0 且 stdout 为 `ALLOW rule=test-runner` | test: TD-001 | 卡内：§2 R3、R6；§1 第 2 句 | 反例 4 类：放行分支把命令一起执行（`a.txt` 出现）；stdout 行数不为 1 或多出多余文本；现有某卡 test_commands 被判拒绝；`bash idd-poc/bin/` 被误判为 `test-runner` 之外规则导致字面不符 | 断言: 五组 exit=0; 每组 stdout 恰 1 行且含 `ALLOW rule=<对应 id>`; stderr 0 行; `a.txt` 不存在; 全部现有卡命令 rule=test-runner |
| AC-2 | 三类拒绝断言：① `check -- git push origin main` 为 exit 1、stdout 0 行、stderr 恰 1 行且含 `DENY`、`deny-git-write`、`git push origin main`；② `check -- npm install left-pad` 为 exit 1、stdout 0 行、stderr 恰 1 行且含 `deny-install`；③ `check -- node -e "process.exit(0)"` 为 exit 1、stdout 0 行、stderr 恰 1 行且含 `default-deny` | test: TD-002 | 卡内：§2 R2、R5、R6 | 反例 3 类：显式 deny 被放行成 exit 0；未登记命令被当成放行；拒绝结论写到 stdout 或 stderr 多于 1 行 | 断言: 三次 exit=1; stdout 0 行; 三次 stderr 各恰 1 行且分别含 `deny-git-write`、`deny-install`、`default-deny`；第一组 stderr 另含命令原文 |
| AC-3 | 元字符优先于 allow 前缀：① `check -- cat tests/idd/cmd-guard/fixtures/data.txt > <临时目录>/redir.txt`（前缀本可命中 `read-cat`）为 exit 1、stdout 0 行、stderr 恰 1 行含 `meta-char`，且 `redir.txt` 不存在；② `run -- cat tests/idd/cmd-guard/fixtures/data.txt ; git push origin main` 为 exit 126、stdout 0 行、stderr 恰 1 行含 `meta-char`，且未产生任何文件 | test: TD-003 | 卡内：§2 R4、R5；§1 第 2 句 | 反例 3 类：元字符命令因命中 allow 前缀被放行；重定向文件被创建；`run` 在该串上执行了前半段 `cat` | 断言: 两次 exit 分别为 1 与 126; stdout 均 0 行; stderr 各恰 1 行且含 `meta-char`; `redir.txt` 不存在 |
| AC-4 | `run` 的放行与拒绝：① `run -- bash tests/idd/cmd-guard/fixtures/echo-exit.sh` 的 stdout 含 `HELLO-OK`、guard exit 为 7；② `run -- bash -c 'touch <临时目录>/b.txt'` 为 exit 126、stdout 0 行、stderr 恰 1 行含 `default-deny`，且 `b.txt` 不存在 | test: TD-004 | 卡内：§2 R1、R5、R6 | 反例 4 类：拒绝分支仍执行命令（`b.txt` 出现）；把子进程的 7 改写成 guard 的 0 或 1；guard 吞掉子进程 stdout；放行时 guard 追加自有输出行 | 断言: 放行组 exit=7 且 stdout 含 `HELLO-OK` 且 guard 无自有输出; 拒绝组 exit=126、stdout 0 行、stderr 1 行含 `default-deny`; `b.txt` 不存在 |
| AC-5 | 记录追加与字段：同一 `--log <临时目录>/audit.log` 连续三次调用——`check -- git status`（放行）、`check -- git push origin main`（拒绝）、`run -- bash tests/idd/cmd-guard/fixtures/echo-exit.sh`（放行，子进程 exit 7）；运行后文件恰 3 行，逐行匹配 `^ts=` 加 ISO 时间、`mode=` 取 `check` 或 `run`、`verdict=` 取 `allow` 或 `deny`、`rule=` 匹配 `^[a-z][a-z0-9-]*$`、`exit=` 取 0、1、7 或 `-`、`cmd=` 至行尾；三行依次为 `mode=check verdict=allow rule=read-git exit=0`、`mode=check verdict=deny rule=deny-git-write exit=1`、`mode=run verdict=allow rule=test-runner exit=7`，第三行以 `cmd=bash tests/idd/cmd-guard/fixtures/echo-exit.sh` 结尾；另测 `--log <临时目录>/no-such-dir/x.log` 时 `run` 为 exit 2 且目标命令未执行 | test: TD-005 | 卡内：§2 R7 | 反例 4 类：记录覆盖而非追加（行数 1）；字段顺序漂移或拒绝记成 allow；`--log` 目录不存在仍执行命令；记录使用多个物理行 | 断言: 文件恰 3 行; 三行字段依次如上; 时间戳与 rule 正则匹配; 第三行尾部 cmd 原文; 坏目录组 exit=2 且副作用不存在 |
| AC-6 | verifier 真实拦截：在 `mktemp -d` 内派生一张合法临时卡，`test_commands` 两条——`bash tests/idd/cmd-guard/fixtures/touch-marker.sh <临时目录>/ran.txt` 与 `bash -c 'touch <临时目录>/blocked.txt'`；执行 `verify-objective.sh --intent <临时卡> --out <临时目录>/run` 后：exit 1；`verify-result.yaml` 中第二条记录含 `denied: true`、`rule: "default-deny"`、`exit_code: 126`、`status: fail`，第一条记录含 `denied: false`、`rule: "test-runner"`、`status: pass`；`ran.txt` 存在、`blocked.txt` 不存在；`<临时目录>/run/cmd-audit.log` 恰 2 行（1 条 allow、1 条 deny） | test: TD-006 | 卡内：§2 R8；§1 第 4 句 | 反例 4 类：verifier 仍用旧的直执行路径（`blocked.txt` 出现）；拒绝被当成普通失败而不写 `denied` 与 `rule`；verdict 仍为 green 或 exit 0；`cmd-audit.log` 缺失或行数不为 2 | 断言: exit=1; yaml 两条记录的 denied/rule/exit_code/status 四字段逐一符合; `ran.txt` 存在且 `blocked.txt` 不存在; cmd-audit.log 恰 2 行 |
| AC-7 | 悬空引用消除：① `protocol.md` 中匹配 `^### 0\.3 · 命令白名单` 的标题行恰 1 行；② 该标题到下一个 `^#{1,3} ` 标题之间正文非空且含 `idd-poc/bin/cmd-guard.sh`、`idd-poc/orchestrator/command-whitelist.txt`、`default-deny`、`exit 126` 四处字面；③ `protocol.md` 全文不出现 `无平台级拦截`；④ §8 的第一个列表项含 `cmd-guard.sh`；⑤ `SKILL.md` 仍含 `§0.3` 至少 1 次，且 `protocol.md` 至少 1 处 `§0.3` 引用（其落点由 ① 提供） | test: TD-007 | 卡内：§2 R9；§1 末句 | 反例 4 类：只删 `SKILL.md` 里的 `§0.3` 而不补小节（引用消失但机制无正文）；标题存在但正文只有「见脚本」而缺四处字面；§8 仍保留 `无平台级拦截`；标题写成二级或四级导致引用落点不符 | 断言: 标题行数=1 且前缀匹配; 正文含四处字面; `无平台级拦截` 计数=0; §8 首项含 `cmd-guard.sh`; `SKILL.md` 与 `protocol.md` 的 `§0.3` 计数均≥1 |

## 4 · 无法验收清单（Unverifiable）

（空）——原因：7 条 AC 均可由 `bash tests/idd/cmd-guard/run.sh` 机判（exit code、stdout/stderr 行数与字面、文件存在性、yaml 字段、grep 标题与字面）。原需求中「循环内 agent 直接在自己 shell 输入的命令」不在本卡可验收范围：PoC 已把范围限定为仓库内可执行脚本层，该项写进 §2 R10 的 non_goals，不伪装成可验收 AC，也未静默删除；其残余风险与后续出口登记在起草说明 `pending_decisions`。