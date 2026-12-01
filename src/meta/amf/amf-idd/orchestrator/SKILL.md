# IDD goal 编排器（SKILL.md · T7 / T21 薄化为路由）

> 定位：**循环引擎路由**——agent 会话按本文件找到"下一步"，按协议正文执行，不自由发挥。
> 三份文件分工：
>
> | 文件 | 管什么 |
> |---|---|
> | 本文件 `SKILL.md` | **路由**：怎么用、步骤有哪几步、下一步问谁 |
> | `orchestrator/step-map.yaml` | **步骤机数据**：每步的产物 / 门禁 / 默认下一步（机读，唯一元数据源） |
> | `orchestrator/reference/protocol.md` | **协议正文**：每步怎么做、为什么这么做（§0–§8 全文） |
>
> 状态只有一个来源：`.idd/runs/<card_id>/loop-state.yaml`（轮次 / 计数 / 阶段 / 状态）。
> 步骤机脚本 `scripts/idd-next.sh` 只读它 + run 目录产物，**不写任何文件**。

---

## 1 · 使用三步法（每个回合都这样做）

```bash
# ① 问下一步（唯一步骤判定入口）
bash scripts/idd-next.sh <card_id>
```

```text
NEXT: <步骤号>          # 下一步
STEP: <步骤名>
STATUS: READY | WAIT | BLOCKED
WHY / MISSING / GATE / AFTER / HINT / CHECK / NOTE / WAIT / REASON / DETAIL
```

```bash
# ② 按输出执行
#    STATUS: READY   → 跑 GATE 行给的命令（没有 GATE 行则按协议正文做本步）
#    STATUS: BLOCKED → 补齐 MISSING 指的文件；不要往下走
#    STATUS: WAIT    → 停下等人（点火键 / 停车决策 / 反问答案）；不要自行推进
#
# ③ 回到 ①
```

- `GATE:` 是**必须实跑**的命令，不是建议；`--no-gates` 只用于离线自测，正式流程禁用。
- `AFTER:` 是做完本步后要接着跑的命令（如 `R.2` 之后的 verify 命令）。
- 退出码：`0` 有下一步可执行（含等人）；`1` 被拦截；`2` 入参或环境错误。

---

## 2 · 步骤表（元数据见 `step-map.yaml`）

### 入口段 P0 · 点火前

| 步 | 名称 | 产物 | 门禁 |
|---|---|---|---|
| P0.0 | 起草（独立 drafter） | `intents/<card_id>.md` | 无（见 `drafter/draft-protocol.md`） |
| P0.1 | 分流检查（mode / 防串道 / depends_on） | — | `scripts/mode-guard.sh` |
| P0.2 | 结构化检查（标准层机检） | — | `scripts/card-lint.sh --std <std>` |
| P0.3 | 体量检测（四信号） | — | `scripts/volume-check.sh`（exit 3 = 出拆卡建议，不拦截） |
| P0.4 | 评估集编译（T6） | `eval-set.yaml` | 无（见 `eval-compile.md`） |
| P0.5 | 点火门禁（`split_review` 收口） | — | **human**（`ask` 必须人按点火键） |
| P0.6 | 点火执行（T5 init） | `loop-state.yaml` | `scripts/loop-state.sh init` |

> 入口门禁只在**未点火**时跑。已点火的卡冻结在点火时标准（D10 ④）——历史卡不得用当前 `std_version` 重判。

### 循环段 R · Round 1..n

| 步 | 名称 | 产物 | 门禁 |
|---|---|---|---|
| R.1 | 轮次推进 + 本轮拆解 | `loop-state.yaml`（round+1） | `loop-state.sh advance --phase execute` |
| R.2 | 执行（白名单内直改） | — | 无（硬边界见协议 §0.2/§0.3） |
| R.3 | 客观验证（T3 一票否决） | `verify-result.yaml` | `scripts/verify-objective.sh` |
| R.4 | 语义评审（T4 独立评审） | `review-verdict.yaml` | 无（见 `reviewer/review-protocol.md`，spawn 且不给决策日志） |
| R.5 | 预算检查（T5） | — | `loop-state.sh check`（exit 3 = STOP-INSTRUCTION） |
| R.6 | 三态判定（J1–J7） | — | 无（判定表见协议 §2 R.6） |

### 出口段 E · 三态

| 步 | 名称 | 产物 | 门禁 |
|---|---|---|---|
| E1 | 绿灯（交付包） | 交付包五件 + 工作区 diff | `loop-state.sh finish` |
| E2 | 黄灯（停车报告） | `stop-report.md` | `loop-state.sh stop --type yellow` |
| E3 | 虚线（反问停车-重入） | `stop-report.md` | `loop-state.sh ask` + `stop --type dashed` |

---

## 3 · 硬组件（都是脚本或协议，不靠自觉）

| 组件 | 路径 | 作用 |
|---|---|---|
| 步骤判定 | `scripts/idd-next.sh` + `orchestrator/step-map.yaml` | 读状态输出 `NEXT`，缺产物即拦截 |
| 状态机 | `scripts/loop-state.sh` | init / advance / retry / ask / check / stop / finish / rollback / show |
| 客观验证 | `scripts/verify-objective.sh` | 白名单越界 + 测试失败一票否决 |
| 语义评审 | `reviewer/review-protocol.md` | spawn 独立评审 agent，输出单 yaml 块 |
| 评估集编译 | `orchestrator/eval-compile.md` | AC ↔ TD 映射 + RED 验证 + semantic 片 |
| 起草 | `drafter/draft-protocol.md` | 独立起草 agent（起草 ≠ 执行 ≠ 评审） |
| 入口机检 | `scripts/mode-guard.sh` · `scripts/card-lint.sh` · `scripts/volume-check.sh` | 防串道 / 标准层 / 体量四信号 |
| 模板 | `templates/` | intent / stop-report / decision-log |

---

## 4 · 全局铁律（每轮生效，详细见协议 §0）

1. **mode 只认卡**：点火后无权中途切换；`mode: sdd` 的卡本协议拒绝承接。
2. **写路径只认白名单**：白名单外的冲动（补缺件 / 改协议区 / 顺手修）→ 上浮，不就地消化。
3. **命令受限**：测试运行器 / gate 脚本 / 只读检索可跑；`git push`、安装类、改 `.specify/` 一律禁。
4. **凭据隔离**：签署类凭据不进循环环境；循环内产物零凭据。
5. **停车后不自行重启**：黄灯 / 虚线停车后选择权在人，agent 只出报告。
6. **每轮写决策日志**：`runs/<card_id>/decision-log.md` 按模板 Round 块追加，Round 号 = loop-state 轮次。

---

## 5 · 三态出口（详见协议 §2 R.6 / §3）

| 条件 | 出口 |
|---|---|
| 客观 GREEN + 评审 green（J2） | **E1 绿灯** → 交付包，不自动 commit/push |
| 预算触顶 / 评审判不可收敛 / 重试耗尽（J4/J6） | **E2 黄灯** → 停车报告，选择权在人（A 补信息 / B 提预算 / C 回退 / D 升级 SDD） |
| 缺关键信息（J5）/ 白名单外发现（J7） | **E3 虚线** → 反问清单 + 停车-重入 |

---

## 6 · 产物布局（簿记与代码物理分离）

```text
.idd/
  intents/<card_id>.md              # 意图卡（人写；编译后验收方式列回填）
  runs/<card_id>/                   # 循环簿记（T3 白名单检查物理排除）
    loop-state.yaml                 # 单一状态源
    eval-set.yaml                   # AC↔TD 映射 + semantic 片
    decision-log.md                 # 全程决策日志（append-only）
    verify-result.yaml              # 末轮客观验证
    review-verdict.yaml             # 末轮评审结论
    stop-report.md                  # 停车时才有
    snap/                           # 文件级起点快照（rollback 用）
```

组件（T1–T7）不在 `.idd/` 内，位于本包根：`scripts/` `orchestrator/` `drafter/` `reviewer/` `standards/` `templates/`。

---

## 7 · 协议正文入口

| 要看什么 | 去哪 |
|---|---|
| 每步怎么做 / 为什么 / 反例 | `orchestrator/reference/protocol.md` |
| 每步产物与门禁字段 | `orchestrator/step-map.yaml` |
| J1–J7 判定表 | `reference/protocol.md` §2 R.6 |
| 防越权三件套 | `reference/protocol.md` §5 |
| D1–D9 决策覆盖对照 | `reference/protocol.md` §7 |
| 已知局限（PoC 口径） | `reference/protocol.md` §8 |