# IDD 评估集编译协议（T6）

> 定位：意图卡入口的**评估集编译器**操作协议——把验收标准表编译成"客观测试片 + 语义判定片"的评估集。
> 决策依据：D3（路线 c 混合 + 三无人审机制）为核心；D7（AC >7 条体量信号上报）；D2（客观层一票否决）；T1（验收标准表"验收方式"列承接回填）。
> 执行者：T7 编排器入口环节的编译 agent（PoC 由主 agent 兼任；自举阶段可演进为独立编译 agent）。
> 时机：**点火前**——结构化检查之后、`split_review: ask` 人按点火键之前；循环中动态补测按 §4 追加规则。

---

## 1 · 输入与产出

| | 内容 |
|---|---|
| 输入 | ① 意图卡（已过结构化检查：三段齐、每条 AC 答得出怎么验收）② 意图卡 `write_whitelist`（测试文件落点约束） |
| 产出① | 评估集映射 `.idd/runs/<card_id>/eval-set.yaml`（§3 schema） |
| 产出② | 测试文件（落点在白名单内，越界即编译失败） |
| 产出③ | 回填意图卡：验收标准表"验收方式"列（`test: TD-00x` / `semantic`）+ `test_commands` 校对 |
| 出口 | `compiled`（交 T7 分流点火）或 `returned`（退回重写，§5——未点火、未耗任何预算） |

---

## 2 · 编译七步

### 步骤 1 · 逐条分类

对验收标准表每条 AC 回答一个问题：**"这条怎么验收"能否落成命令行可判（exit code）？**

| 分类 | 判据（满足其一） | 去向 |
|---|---|---|
| `test` | 能写出命令行测试，通过/失败映射为 exit 0/非 0 | 客观片（步骤 2–3） |
| `semantic` | 写不出可执行测试，但能指认**可观察证据**（diff / 输出 / 文件内容）+ 判定口径，交评审 agent 对照判定 | 语义片（步骤 4） |
| （两片都装不上） | 证据不可指认、判定口径含糊（如"质量要好"） | 退回重写（§5） |

- 分类粒度：**一条 AC 恰归一片**（不混编）；一条 AC 需多条测试覆盖时，多 TD 指回同一 AC。
- 发现 AC 表述里绑定**做法**而非结果 → 提示改写（意图卡是结果契约，D1），但不强制退回。

### 步骤 2 · 编写测试（客观片）

1. TD 编号：卡内自 `TD-001` 递增（全局唯一由 `card_id` 目录隔离保证）。
2. 测试文件落点 **MUST** 在 `write_whitelist` 内（否则 T3 白名单检查将红灯，编译即失败）。
3. 追溯标注双向：
   - 测试文件内注释每场景标 `# maps: AC-n`；
   - `eval-set.yaml` 的 `tests[].ac` 记同向映射。
4. **孤儿测试禁止**：不指回任何 AC 的测试不得存在（`orphan_tds` 恒空）。为写测试而写的"辅助场景"要么并入某 TD、要么不写。
5. 测试命令聚合：多条 test_commands 或单 run.sh 聚合均可，但 `eval-set.yaml` 的 `tests[].command` 必须与意图卡 frontmatter `test_commands` **逐条一致**（步骤 6 校对）。

### 步骤 3 · RED 验证（防永真假测试）

在**实现开始前**（此刻工作区只有测试文件，无实现）逐条跑 `tests[].command`，期望**非 0（红）**：

- 红 = 判定性失败：被测能力缺失（被测物不存在 / 断言不成立）。
- 先自检测试健康：测试脚本 `bash -n` 须过（语法错误的红不算红，先修测试本身）。
- 某测试起点即绿且非回归豁免 → **该测试无判定力** → 重写或剔除，不得放行。
- 回归豁免：防倒退类测试（测**既有**行为，起点本应绿）标 `red_exempt: regression` + 说明；允许起点绿，但须确认其断言对象是实现不会被动到的既有行为。
- RED 结果记入 `tests[].red_verified`（true/false）与 `red_note`（红在哪）。

### 步骤 4 · 语义片登记

每条 semantic AC 登记：

- `evidence`：评审 agent 观察什么证据（diff 的哪些文件 / 哪条命令输出 / 哪个文件内容）；
- `criteria`：一句话判定口径（"看到什么算达成"）；
- 差什么说不清 → 这条就是两片装不上，转 §5。

### 步骤 5 · 映射闭合检查（无人审机制 ②）

对照验收标准表全量核对 `eval-set.yaml`：

1. 每条 AC ∈ `covered_acs` ∪ `semantic_acs`（`uncovered_acs` 必须为空，非空即 §5 退回）；
2. 每条 TD 指回恰一条 AC（`orphan_tds` 必须为空）；
3. AC 总数 > 7 → 在 eval-set.yaml 顶部记 `size_signal: true`，上报 T7 触发体量检测分流（D7——拆不拆卡由 T7 流程定，编译器只报信号）。

### 步骤 6 · 回填意图卡

1. 验收标准表"验收方式"列逐条回填：`test: TD-00x`（多测试用逗号列 TD）或 `semantic`；
2. 校对 frontmatter `test_commands` 与 `tests[].command` 逐条一致；不一致时以评估集为准修正意图卡（并保持白名单不变）；
3. 回填不改变三段正文语义——只填列、不动"标准"文本本身（要动即 §5 退回）。

### 步骤 7 · 出口

- 全绿 → `status: compiled`，产出交 T7：`split_review: ask` 时**等人按点火键**（D8 原则①，编译 agent 无权点火）；`auto` 时直接点火进循环。
- 任一步触发退回 → `status: returned`，走 §5。

---

## 3 · eval-set.yaml schema

```yaml
card_id: 001-card-lint
compiled_at: "2026-11-05T15:00:00+08:00"
status: compiled          # compiled | returned
size_signal: false        # AC >7 条时 true（D7 体量信号，上报 T7）
return_reason: ""         # returned 时：装不上的 AC 列表 + 差什么

tests:                    # 客观片
  - td: TD-001
    ac: AC-1
    file: "tests/idd/card-lint/run.sh"   # 落点在白名单内
    command: "bash tests/idd/card-lint/run.sh"
    red_verified: true     # 步骤 3 结果
    red_exempt: ""         # "regression" + 理由；空 = 必须跑过红
    red_note: "起点：被测脚本不存在 exit 127"
    added_in_round: 0      # 0=入口编译；>0=循环中追加（见 §4）

semantic:                 # 语义片（T4 评审输入）
  - ac: AC-4
    evidence: "对仓库任一意图卡的执行计时（time 输出）"
    criteria: "单卡校验完成时间 < 1s"

traceability:             # 步骤 5 闭合结果（T4 对照检查）
  covered_acs: [AC-1, AC-2, AC-3]
  semantic_acs: [AC-4]
  uncovered_acs: []       # 恒空（非空即退回）
  orphan_tds: []          # 恒空
```

---

## 4 · 循环中追加（动态补测）

循环内 T4 评审判 `yellow` 且反馈"某 AC 证据不足"时，T7 可补编译：

1. TD 编号在卡内继续递增（不重排已有编号）；
2. 新增条目 `added_in_round: <当前轮次>`（区别于入口编译的 0）；
3. 补测同样须过 RED 验证（对已部分实现的卡：红须红在"该增量能力缺失"）；
4. 追加后重跑步骤 5 闭合检查。

---

## 5 · 退回重写（两片都装不上）

触发条件：步骤 1（分类不出）、步骤 3（重写后仍无判定力）、步骤 5（闭合不上）任一命中。

- 物理形态：**入口退回**——未点火、未进循环、未耗预算/轮次（区别于循环中的虚线反问：那是 D4 停车-重入，消耗 ask 预算）；
- `status: returned` + `return_reason` 列明：哪些 AC、两片各差什么、建议怎么改写；
- 信息直接上浮给人（D8 原则②）：改卡后**重新走完整入口**（结构化检查 → 再编译），不续用旧 eval-set。

---

## 6 · 消费约定（下游怎么用）

| 消费方 | 用什么 | 怎么用 |
|---|---|---|
| T3 客观验证器 | `tests[].command` | 与意图卡 `test_commands` 一致，逐条执行 exit code 一票否决 |
| T4 评审 agent | `traceability` + `semantic[]` | ① 追溯闭合复核（uncovered_acs / orphan_tests 两项对照本表须为空）② 语义片逐条按 `evidence`+`criteria` 判定，写入 per_ac 的 method=semantic |
| T5 状态机 | 落点 `.idd/runs/<card_id>/` | eval-set.yaml 与 loop-state.yaml 同目录，重入不清空 |
| T7 编排器 | `status` / `size_signal` / `return_reason` | ① compiled 才可点火（ask 时等人）② size_signal 触发体量检测分流 ③ returned 转人改卡 ④ 循环中按 §4 动态补测 |

---

## 7 · 操作示例（虚构 001-card-lint · 全流程走查）

输入：T1 模板填写示例卡（4 条 AC）。

- 步骤 1 分类：AC-1/2/3 皆可落命令行（对样例文件跑脚本看 exit code）→ `test`；AC-4（1 秒内完成）计时断言脆弱、且"性能不劣化"本质是对照性陈述 → `semantic`（证据=计时输出，口径=单卡 <1s）。
- 步骤 2 编写：`tests/idd/card-lint/run.sh` 三场景（正常卡/缺字段/非法 mode），场景注释 `# maps: AC-1` 等；卡内 test_commands 即 `bash tests/idd/card-lint/run.sh`，逐条一致。
- 步骤 3 RED：实现前 `bash tests/idd/card-lint/run.sh` → 被测脚本 `scripts/card-lint.sh` 不存在，exit 127 判定性红，`red_verified: true`；`bash -n` 自检通过（红不是测试语法错误）。
- 步骤 4 语义片：如 §3 示例所列。
- 步骤 5 闭合：covered=[AC-1,2,3] ∪ semantic=[AC-4] = 全量 4 条，uncovered 空；3 TD 各指回 1 AC，orphan 空；4 ≤ 7，`size_signal: false`。
- 步骤 6 回填：验收方式列 AC-1→`test: TD-001` … AC-4→`semantic`。
- 步骤 7 出口：`compiled`；`split_review: ask` → 停下等人按点火键。

> 真实首次编译在 T8（首个真实需求）执行——本协议的可操作性由 T8 实证。
