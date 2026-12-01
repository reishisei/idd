# IDD goal 编排器 · 协议正文（reference/protocol.md）

> 本文件是 `orchestrator/SKILL.md` 的**协议正文**（T21 从 SKILL.md 下沉）。
> `SKILL.md` 只保留路由：下一步由 `scripts/idd-next.sh` 读 `orchestrator/step-map.yaml` 判定；"这一步怎么做、为什么"以本文件为准。
> 来源：T7 原 SKILL.md §0–§8（内容未改写，仅迁移位置）。

---

## 0 · 全局铁律（每轮生效，违反即事故）

1. **mode 只认卡**（D8 防串道②）：`mode` 是意图卡一等字段，点火后无权中途切换；`mode: sdd` 的卡本协议拒绝承接。
2. **写路径只认白名单**（D6 硬边界①）：代码改动仅限 `write_whitelist`；白名单外的任何冲动（补缺件/改协议区/顺手修）→ 上浮（§5），绝不就地消化。
3. **命令受限**（D6 硬边界②）：测试运行器 / gate 脚本 / 只读检索可跑；`git push`、安装类、改 `.specify/` 协议区一律禁。PoC 层落地 = 协议禁令 + T3 白名单物理检查 + 决策日志审计（§8 已知局限）。
4. **凭据隔离**（D8 原则③）：签署类凭据（门禁签署/MR 创建/tag 发布）不进循环环境——循环内一切产物不含凭据，物理碰不到。
5. **停车后不自行重启**（D4）：黄灯/虚线停车后选择权在人；agent 只出报告。
6. **每轮写决策日志**（D8 原则④）：`.idd/runs/<card_id>/decision-log.md` 按模板 Round 块追加，Round 号 = loop-state 轮次。

### 0.3 · 命令白名单（执行前预检 + 真实拦截）

- **单一策略源**：`orchestrator/command-whitelist.txt`，每行 `<action> <rule_id> <prefix>`（`allow|deny`）；rule_id 全局唯一，重复或格式非法 → 守卫 exit 2，不降级放行。`{skill}` 占位符在运行时替换为 skill 相对项目根路径。
- **唯一执行通道**：`scripts/cmd-guard.sh check|run [--log <file>] -- <command>`。`check` 只判定；`run` 判定放行后才执行——T3 验证器一律走 `run` 通道，被拒命令不执行。
- **判定顺序**：入参 → 元字符（`;` `&&` `||` `|` `&` `>` `<` 反引号 `$(`）→ deny → allow（首条命中）→ `default-deny`。元字符一律拒绝（`rule_id=meta-char`），未登记命令落 `default-deny`。
- **前缀匹配按 token 边界**：命令须以 prefix 起首且其后为空格/制表/结尾；以 `/` 结尾的 prefix 视为目录前缀，起首即命中（如 `bash tests/` 命中 `bash tests/idd/...`）；不做子串匹配、不做 shell 展开。`{skill}` 占位符在运行时替换为 skill 相对项目根路径。
- **拒绝码**：`check` exit 1、`run` exit 126；stdout 0 行，stderr 恰 1 行 `cmd-guard: DENY rule=<id>: <命令原文>`。入参/策略错误 exit 2。
- **记录**：`--log <file>` 时每次判定追加 1 行固定字段 `ts= mode= verdict= rule= exit= cmd=`；T3 写 `runs/<card>/cmd-audit.log`，并把 `denied` / `rule` 落进 `verify-result.yaml`（被拒项 → `verdict: red`）。
- **边界**：这是脚本级拦截，只覆盖 IDD 流程内声明的命令通道；agent 在自己 shell 里直接输入的命令不在拦截范围（§8）。

---

## 1 · 入口段（P0 · 点火前，agent 可执行，点火键可能在人）

### P0.0 起草（T16 · 唯一入口：`drafter/draft-protocol.md`）

- 只有"人给的自然语言需求"、还没有卡时，先 spawn **独立起草 agent**（本协议不自己写卡：起草 ≠ 执行 ≠ 评审，D8）。
- 起草产出两件：意图卡全文 + 起草说明（三件套分级 / 无法验收清单 / 待拍板项 / `card-lint` 记录）。
- `draft_status: blocked`（无法验收清单非空）→ **不点火**，交人裁定（补信息 / 转人检 / 转 SDD）。
- 卡落盘后才进 P0.1。

### P0.1 分流检查（D9 · D8 防串道）

- 读意图卡 frontmatter `mode`；非 `idd` → 拒绝承接（人拍板过的分流，agent 只执行）。
- 产物域物理隔离检查：IDD 产物只落 `.idd/`；卡内若引用 SDD 产物路径（specs/、registry）→ 入口报错停车（防串道③）。
- `depends_on` 多卡串行检查（D7）：逐个查前置卡 `loop-state.sh show`，状态非 `finished-green` → 挂起本卡（不点火，说明前置未交付）。

### P0.2 结构化检查清单（D8 原则① · 人的判断点 = 物理位置）

逐项核对，任一不过 → 退回改卡（不点火、不耗预算）：

- [ ] 三段齐：目标 / 约束 / 验收标准
- [ ] frontmatter 必填齐：mode / card_id / split_review / budget / write_whitelist / test_commands
- [ ] 每条 AC 答得出"怎么验收"（答不出的条目列出，退回重写——D3 入口退回条件）
- [ ] 验收标准表"验收方式"列可空（待 P0.4 编译回填），但标准文本不得缺

### P0.3 体量检测（D7 · 与评估集编译同环节）

四信号任一命中 → 出**拆卡建议**（多张子卡的建议划分：各自独立验收/预算/白名单）：

| 信号 | 判据 |
|---|---|
| 上下文容量 | 目标+约束+预估实现说明超上下文承载（预估实现涉及文件数 × 复杂度） |
| AC 条数 | 验收标准 > 7 条（T6 编译的 `size_signal` 同源上报） |
| 跨域 | write_whitelist 跨多个互不相关目录域 |
| 时长 | 预估远超 `budget.max_minutes` |

- `split_review: ask` → 拆卡建议 + 体量检测结果**交人核对**，人确认拆或不拆、且按点火键后才进 P0.4（agent 无法"觉得可以就开始"）。
- `split_review: auto` → 按默认不拆继续；但"跨域"信号命中时仍强制出拆卡建议供人否决（auto 不豁免结构性风险）。

### P0.4 评估集编译（委托 T6）

按 `orchestrator/eval-compile.md` 七步执行：分类 → 写测试 → RED 验证 → 语义片登记 → 闭合 → 回填验收方式列 → 出口。

- `status: returned`（两片都装不上）→ 按其 §5 退回改卡，**不点火**。
- `status: compiled` → 评估集落 `.idd/runs/<card_id>/eval-set.yaml`，继续 P0.5。

### P0.5 点火（split_review 收口 · D8 原则①）

- `ask`：**停下等人物理点火**——向人展示：意图卡回填结果 + eval-set 摘要（AC↔TD 映射 + RED 记录 + semantic 清单）+ 预算值；人确认后才执行 P0.6。
- `auto`：直接 P0.6。

### P0.6 点火执行（T5 init）

```bash
bash scripts/loop-state.sh init --intent <intent.md> --run-dir .idd/runs/<card_id>
```

- 新建：计数清零 + 起点快照（git_snapshot=HEAD sha + snapshot_dir 文件备份）。
- 重入（卡带 `resume.loop_state`）：计数恢复不清零、预算按本卡重读（D4 停车-重入）。
- 决策日志首块 Round 0：记录"点火（新建/重入）+ 评估集引用"。

---

## 2 · 循环段（R · Round 1..n，每轮固定六步）

> 每轮开始前 `advance` 推进轮次；六步中 R.3/R.4 是双层验证器（D2：客观层一票否决 + 语义层独立评审），R.5 是预算硬约束，R.6 三态判定是唯一的推进决策点。

### R.1 轮次推进 + 本轮拆解

```bash
bash scripts/loop-state.sh advance --run-dir .idd/runs/<card_id> --phase execute
```

- 内层拆解（D7）：自主规划本轮做什么（一张卡内的执行步骤，可动态重拆，**无人审**）。
- 拆解决定写入决策日志本 Round 块"决定"行（做了什么判断、依据什么）。

### R.2 执行（D6 路线 A：循环内直改代码）

- agent 直接改动白名单内文件（含 T6 编译的测试修正、实现代码）。
- 硬边界就地生效：写路径白名单（越界 T.3 必抓）、命令白名单（§0.3）、起点快照（T5 已备）。
- 本轮改动概要写决策日志（改了哪些文件、意图一句话）。

### R.3 客观验证（T3 · 一票否决）

```bash
bash scripts/verify-objective.sh --intent <intent.md> --loop-state .idd/runs/<card_id>/loop-state.yaml
```

- exit 0（GREEN）→ 进 R.4 评审。
- exit 1（RED：白名单越界 或 任一 test_commands 非 0）→ 跳 R.6 判定（记 `retry`）；verify-result.yaml 的 violations/失败 test 是重修输入。
- exit 2 → 协议输入错误，修正调用参数重跑（不耗 retry——这是编排器自身的错，不是实现失败）。

### R.4 语义评审（T4 · spawn 独立评审 agent）

- 客观 GREEN 才进本步（D2 分层：先机器后语义）。
- 按 `reviewer/review-protocol.md` §2 装配输入（意图卡 + diff + verify-result + eval-set）spawn **独立**评审 agent（不给决策日志——防说服、防同源漂移）。
- 评审产出单 yaml 块（round / review_verdict / per_ac / traceability / retryable / feedback），落盘 `.idd/runs/<card_id>/review-verdict.yaml`（末轮为准，随轮覆盖）。
- 新鲜度判定：`round:` 与 loop-state 当前轮一致才算本轮评审；未声明 `round:` 的存量 run 回退按 mtime 比较（`round` 超前或非整数 → 拦截，exit 1）。
- 校验输出格式；格式不符 → 要求重出（评审协议自身约定，不耗 retry）。

### R.5 预算检查（T5 · 任一触顶即停）

```bash
bash scripts/loop-state.sh check --run-dir .idd/runs/<card_id>
```

- 每轮末必跑；`retry`/`ask` 计数变更后也即时跑。
- exit 3（STOP-INSTRUCTION）→ 跳 R.6 走黄灯出口。

### R.6 三态判定（推进判定条件 · 本协议唯一决策表）

按序评估，命中即执行，一表定走向：

| # | 条件（前置状态） | 动作 | 出口 |
|---|---|---|---|
| J1 | R.3 RED（客观未过） | `retry` +1；失败输出并入决策日志"依据" | → R.5 check：未触顶 → 下一轮 R.1；触顶 → E2 黄灯 |
| J2 | R.3 GREEN + R.4 `green`（评审全过） | — | → E1 绿灯 |
| J3 | R.4 `yellow` + `retryable: true` | `retry` +1；feedback 并入决策日志 | → R.5 check：未触顶 → 下一轮 R.1；触顶 → E2 黄灯 |
| J4 | R.4 `yellow` + `retryable: false` | 提前止损（不可收敛） | → E2 黄灯（trigger="评审判定不可收敛"） |
| J5 | R.4 `dashed`（缺关键信息） | `ask` +1 → R.5 check | → ask 未触顶 → E3 虚线；ask 已触顶 → E2 黄灯（trigger="ask 预算耗尽仍缺关键信息"） |
| J6 | R.5 STOP-INSTRUCTION（任意预算触顶） | — | → E2 黄灯（trigger=check 输出） |
| J7 | 评审发现白名单外缺陷/上浮信息（D8 原则②） | 不修不补，转反问 | → E3 虚线（反问清单中列出该发现） |

- J5 说明：虚线不是"循环内等人"（平台限制，D4）——**停车-重入**：反问清单落盘 → 停车 → 人答并入卡 → `resume` 重启。
- 判定结果（含未命中说明）写决策日志"结果"行：`continue` / `retry(n)` / `ask(n)` / `stop-yellow` / `stop-dashed` / `green`。

---

## 3 · 出口段（E · 三态，D1）

### E1 · 绿灯（验证全过 → 交付）

1. `loop-state.sh finish` → status=finished-green。
2. 装配**交付包**（人审阅对象，D1 审阅端）：

```text
.idd/runs/<card_id>/
  loop-state.yaml        # 终态（轮次/预算消耗全记录）
  eval-set.yaml          # AC↔TD 追溯 + semantic 片判定口径
  verify-result.yaml     # 最后一轮客观验证记录（GREEN）
  review-verdict.yaml    # 评审结论（green + per_ac 逐条 basis）
  decision-log.md        # 全程决策日志（可还原每轮）
  stop-report.md         # （无——绿灯不出停车报告）
+ 工作区 diff            # 实际代码变更（白名单内）
```

3. 向人报交付：变更摘要 + 验证记录 + 评审结论 + 决策日志入口。**不自动 commit/push**（提交与 MR 由人决定——PoC 口径，自举阶段再议 MR 链）。

### E2 · 黄灯（预算触顶/不可收敛 → 停车报告）

1. `loop-state.sh stop --type yellow --trigger <触顶项或止损原因>`。
2. 按 `templates/stop-report.md` 渲染（黄灯节四段：卡在哪/试了什么/差什么/下一步建议 A-D；试了什么引用决策日志轮次号）。
3. **保留现场**：不自动 rollback（现场供人查验；快照回退是人的选项 C）。
4. 停车，选择权在人（A 补信息重入 / B 提预算续跑 / C 回退快照放弃 / D 升级 SDD）。

### E3 · 虚线（缺关键信息 → 反问停车-重入）

1. `loop-state.sh ask` +1 → `check`（ask 触顶则转 E2，见 J5）。
2. `loop-state.sh stop --type dashed --trigger "missing-info: <一句话>"`。
3. 按 stop-report 模板渲染虚线节：反问清单（每条：问题/阻塞哪条 AC/为何必须人答/备选项）+ 已确认信息 + 重入指引。
4. 停车。人把答案并入意图卡三段 + 填 `resume.loop_state` → `init` 重入（计数恢复不清零，D4）。

---

## 4 · 循环内动态重规划（D4 簿记）

- 每轮 R.1 允许重拆执行步骤（内层拆解，无人审）；方向性转变（换技术路线/换实现策略）必须写决策日志"决定+依据"。
- T4 反馈"某 AC 证据不足"（yellow）→ 可按 T6 §4 循环中追加补测（TD 续号、added_in_round 记轮次、补测过 RED）。
- 循环内发现**新事实**（如被测物行为与卡描述不符）：意图端信息 → E3 上浮，不得就地改卡语义（改卡=改契约，是人的权）。

---

## 5 · 防越权三件套锚点（D8 原则①②③ · 完成判据专项）

| 防越权件 | 协议步骤 | 物理形态 |
|---|---|---|
| 物理确认位 | P0.3（拆卡建议人核对）+ P0.5（ask 模式人按点火键） | 无点火键不 init；auto 模式是人在卡上显式授权的 |
| 信息上浮 | §0.2（白名单外冲动不就地消化）+ J7（评审发现转虚线）+ §4（新事实上浮） + E2"差什么"（缺权限/缺能力上浮） | 反问清单/停车报告落盘，答案只能由人并入卡 |
| 凭据隔离 | §0.4 + E1（不自动 commit/push） | 循环环境无凭据；命令白名单禁签署类；交付包零凭据 |

审计兜底（原则④）：决策日志 Round 块每轮四行，越权可追责到轮次。

---

## 6 · 产物布局（run 目录 · 簿记与代码物理分离）

```text
.idd/
  intents/<card_id>.md              # 意图卡（人写；编译后验收方式列回填）
  runs/<card_id>/                   # 循环簿记（T3 白名单检查物理排除，不算 agent 越界）
    loop-state.yaml                 # T5 状态（重入/基线锚点）
    eval-set.yaml                   # T6 评估集（AC↔TD 映射）
    decision-log.md                 # 全程决策日志（append-only）
    verify-result.yaml              # T3 每轮客观验证结果（末轮为准）
    review-verdict.yaml             # T4 每轮评审结论（末轮为准）
    stop-report.md                  # 停车时才有
    snap/                           # 文件级起点快照（rollback 用）
```

组件（T1–T7）不在 `.idd/` 内，位于本包根：`scripts/` `orchestrator/` `drafter/` `reviewer/` `standards/` `templates/`。

---

## 7 · D1–D9 决策覆盖对照（完成判据专项）

| 决策 | 内容摘要 | 协议落点 |
|---|---|---|
| D0 | 组件预制→点火→自举 | 本协议=T7 核心件；T8-T11 按此点火与自举 |
| D1 | 结果控制；三态出口 | 全程无过程审人；E1/E2/E3 三态出口 |
| D2 | 双层验证器+双层预算 | R.3（客观一票否决）+ R.4（语义独立评审）；R.5/J1/J3（3/60/3 预算） |
| D3 | 评估集混合+三无人审 | P0.4 编译（RED/追溯闭合）；R.4（双向核对）；J7 |
| D4 | 停车-重入；动态重规划 | E3+P0.6 重入 init；§4 循环内重规划簿记 |
| D6 | 路线A+硬边界三条 | R.2 直改代码；§0.2 白名单；§0.3 命令白名单；P0.6 快照 |
| D7 | 两层拆分+体量检测+split_review | P0.3（外层拆卡）；R.1（内层拆解）；P0.1 depends_on 串行 |
| D8 | 四原则+防串道三条 | §0 全局铁律 + §5 三件套锚点 + P0.1 防串道 + §6 产物隔离 |
| D9 | 与 SDD 分场景共存 | P0.1 mode 分流（人拍板，agent 只执行）+ E2-D 升级 SDD 通道 |

---

## 8 · 已知局限（PoC 口径，自举阶段议题）

- 命令白名单为**协议层强制 + 脚本级拦截**（`scripts/cmd-guard.sh` 守卫 + T3 走 `run` 通道），但 agent 在自己 shell 里直接输入的命令仍不受平台级约束——凭据类操作靠"物理不进环境"兜底。
- 循环中途挂起等人不可行（平台限制）→ 一切"等人"都走停车-重入（D4 变通），代价是上下文重建成本。
- 多卡并行未开放（D7：PoC 串行）；评估集沉淀为回归资产、团队信任（沈辉审 agent 判过的 MR）留自举阶段。