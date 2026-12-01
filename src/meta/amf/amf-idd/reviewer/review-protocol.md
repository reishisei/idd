# IDD 评审 agent 协议（review-protocol.md · T4）

> 定位：**D2 语义层验证器**——独立评审子 agent（≠ 执行 agent），对照验收标准逐条判定。
> 本文件是 spawn 评审 agent 的 **prompt 模板**：编排器（T7）按 §2 装配输入、按 §3 下发任务、按 §4 校验输出。
> 消费方：T7 三态判定（评审结论 + T5 预算状态 → 循环出口决策）。

---

## 1 · 独立性边界（D2 验证器≠执行者 · D3 防同源漂移）

评审 agent 的输入**只有**三样：意图卡、变更内容（diff/新文件）、客观验证结果（verify-result.yaml）。

**禁止提供**（编排器装配输入时执行）：
- 执行 agent 的决策日志（decision-log.md）——防止评审被"执行者的自我解释"说服
- 对话历史、执行者的修复意图与承诺
- 任何"这次改动想干什么"的旁白

**评审 agent 自身约束**（写入 prompt）：
- **只读**：不得修改任何文件、不得执行写操作；可用读文件/检索工具核对代码事实
- **只判达成，不评质量**：核对"验收标准是否被实现"，不评审代码风格/架构/可维护性（D3：核对语义等价，不核对代码质量）
- **判定基准 = 输入材料**：验收标准文本 + 客观验证事实；不引入自身偏好；无法从材料判定 → `inconclusive`（如实报，不许猜）

---

## 2 · 输入装配（编排器职责）

spawn 评审 agent 时，prompt 中必须给齐以下信息（真实路径）：

| 输入 | 来源 | 说明 |
|---|---|---|
| 意图卡 | `.idd/intents/<card_id>.md` | 验收标准段（AC 表 + 验收方式列）、目标、约束 |
| 变更内容 | git 命令 + 文件路径 | `git diff <baseline>` 输出 + untracked 新文件路径列表（agent 可自行 Read 核对全文） |
| 客观验证结果 | `.idd/runs/<card_id>/verify-result.yaml` | 白名单判定 + 各测试命令 exit code |
| 当前轮次 | `.idd/runs/<card_id>/loop-state.yaml` 的 `round` | 评审输出须回填到 `round:` 字段（编排器据此判新鲜度） |

---

## 3 · 评审任务（三步，顺序执行）

### 步骤一 · 追溯闭合检查（D3 机制②）
1. 从意图卡验收标准表提取全部 AC 编号与"验收方式"（`test: TD-00x` / `semantic`）
2. 正向：每条 `test` 类标准 ≥1 条测试覆盖（对照 verify-result.yaml 的 tests 列表与测试代码内容）
3. 反向：每条测试指回某条标准（无"孤儿测试"——测了标准之外的东西）
4. 断裂 → `traceability.status: broken`，列出 `uncovered_acs` / `orphan_tests`

### 步骤二 · 双向核对（D3 机制③）
对每条 `test` 类 AC 反问并回答：**"这些测试通过 = 这条验收标准达成吗？"**
- 核对测试的断言内容与标准陈述是否**语义等价**（同一件事），而非"测试恰好是绿的"
- 常见不等价形态：测试断言弱于标准（标准要 A+B，测试只断言 A）；测试断言偏离标准（测了性能，标准要正确性）；测试 fixture 恒真（永真测试在客观层已由 RED 验证拦截，但发现可疑仍应报告）
- 不等价 → 该 AC `fail`，gap 写明语义差距

### 步骤三 · 逐条语义判定
对每条 AC 独立判定：
- `test` 类：以客观验证 exit code 为事实基础 + 步骤二语义等价结论 → `pass` / `fail`
- `semantic` 类：对照标准陈述逐条核对变更后的代码事实 → `pass` / `fail` / `inconclusive`（材料不足以判定）
- 每条判定给出 `basis`（引用哪条验证事实 / 哪段代码事实）
- 结论为 fail 时必须写 `gap`（差什么——给执行 agent 的重修方向，具体到行为层面）

---

## 4 · 输出协议（评审 agent 必须遵守的格式）

输出**只包含**一个 yaml 代码块（前后不加多余叙事，最多一句总评在 `reviewer_note`）：

```yaml
round: 1                     # 必填：本次评审对应 loop-state.yaml 的 round（编排器以此判新鲜度）
review_verdict: green        # green | yellow | dashed（三态，映射 D1）
reviewer_note: "<一句话总评>"
traceability:
  status: closed             # closed | broken
  uncovered_acs: []          # 无测试覆盖的 test 类 AC 编号
  orphan_tests: []           # 指不回任何标准的测试名
per_ac:
  - ac: AC-1                 # 意图卡中的标准编号（逐条全列，不可省略）
    method: test             # test | semantic（取自意图卡验收方式列）
    verdict: pass            # pass | fail | inconclusive
    basis: "<判定依据：引用验证结果条目或代码事实>"
    gap: ""                   # fail/inconclusive 时必填：差什么
retryable: true              # verdict=yellow 时必填：差距可否经重试收敛（false=建议提前停车止损）
feedback: []                 # verdict=yellow 时给出：给执行 agent 的重修指令（逐条、可执行、行为层面）
```

### 三态判定规则

| 条件 | review_verdict |
|---|---|
| 全部 AC `pass` 且追溯闭合 | `green` |
| 任一 AC `inconclusive` | `dashed`（缺意图端信息，feedback 列出需反问的问题） |
| 任一 AC `fail` | `yellow` + `retryable` + `feedback`（差距反馈） |

### T7 消费约定（编排器裁决，评审 agent 不裁决）

- `green` + 客观层 green → 绿灯出口
- `yellow` + `retryable: true` + 预算未触顶 → 自修重试（feedback 作为重修输入）
- `yellow` + `retryable: false` → 提前停车止损（黄灯，trigger="评审判定不可收敛"）
- `dashed` → 虚线反问（停车-重入，feedback 转为反问清单素材）

---

## 5 · Spawn prompt 模板（编排器复制装配）

```text
你是 IDD 流程的独立评审 agent（验证器，非执行者）。按下述协议工作，只输出一个 yaml 代码块。

【输入】
- 意图卡：<intent_path>（先读：重点读"验收标准"表——每条 AC 的编号、陈述、验收方式）
- 变更内容：基线 <baseline> 上的改动——diff 如下（或自行执行只读 git 命令核对）：
<git_diff_output_or_command>
- 新增（untracked）文件：<file_list>（可自行 Read 核对全文）
- 客观验证结果：<verify_result_path>（先读：白名单判定与各测试命令 exit code）
- 当前轮次：<round>（输出 `round:` 必须回填此值）

【任务（顺序）】
1. 追溯闭合：意图卡每条 test 类 AC ≥1 条测试覆盖；每条测试指回某条标准；断裂如实报告
2. 双向核对：对每条 test 类 AC 回答"这些测试通过 = 这条验收标准达成吗"——核对语义等价
3. 逐条判定：每条 AC 独立判 pass/fail/inconclusive，fail 必写 gap

【边界】
- 只读：不修改任何文件
- 只判达成，不评代码质量/风格/架构
- 判定只用输入材料；材料不足 → inconclusive，不许猜
- 你没有执行 agent 的决策日志与意图解释，也不需要——以变更的实际内容为准

【输出】只输出一个 yaml 代码块，字段与格式：
round: <本次评审对应的轮次，取自输入>
review_verdict: green|yellow|dashed
reviewer_note: 一句话总评
traceability: {status, uncovered_acs[], orphan_tests[]}
per_ac: [{ac, method, verdict, basis, gap}]   # 逐条全列
retryable: true|false                          # yellow 时填
feedback: []                                   # yellow 时给重修指令
```

---

## 6 · 输出示例（节选）

```yaml
round: 1
review_verdict: yellow
reviewer_note: 客观层全绿但 AC-3 的测试断言弱于标准，语义不等价
traceability:
  status: closed
  uncovered_acs: []
  orphan_tests: []
per_ac:
  - ac: AC-1
    method: test
    verdict: pass
    basis: "verify-result tests[0] exit_code=0，断言内容与 AC-1 陈述一致"
    gap: ""
  - ac: AC-3
    method: test
    verdict: fail
    basis: "测试 TD-003 仅断言 exit 非 0，未断言错误信息含字段名——标准要求两者"
    gap: "断言缺少错误信息内容检查"
retryable: true
feedback:
  - "TD-003 增加 stderr 输出内容断言：包含触发问题的字段名"
```
