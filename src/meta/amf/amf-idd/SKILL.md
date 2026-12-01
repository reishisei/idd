---
name: idd
description: IDD 唯一入口 /idd：--new 起草 / <card> 推进 / --resume 重入；内部按步骤机分派执行与独立评审角色，人只出现在「拍板卡」与「审交付」两处。
compatibility: bash 3.2（macOS 自带）；零外部依赖
category: 编排与流程
capabilities:
  - 起草入口（--new，交独立起草角色）
  - 推进下一步（<card>，读步骤机输出 NEXT）
  - 停车后重入（--resume，虚线答问 / 黄灯决策）
  - 角色分派（drafter / executor / reviewer 三权分立）
requirements:
  - bash >= 3.2
outputs:
  - next-step
  - role
  - human-gate
non_goals:
  - 不暴露内部子命令（只认 --new / <card> / --resume）
  - 不写任何文件（分派器，零写盘）
  - 不自行 commit / push
  - 不代签人拍板（P0.5 点火键、E1–E3 交付审阅）
---

# idd · IDD 唯一入口

人只说一句话：**`/idd`**。其余由本入口分派——三权分立的三类角色由脚本与协议各自约束，不靠 agent 自觉。

> 与 amf-* 同构的入口/能力分层：本 Skill 是**入口**，只做"下一步是什么、谁来做、要不要人"；
> 能力在 `scripts/` 与 `orchestrator/`，协议在 `drafter/` `reviewer/` `orchestrator/reference/`。
> 部署：`deploy-module.sh --module amf-idd`（Meta Factory 仓库内执行），注册为 `/idd`（`module.yml` 的 `skill_name: idd`）。

## 1 · 三种形态（对外全部）

```bash
bash scripts/idd.sh --new <card_id|需求原文>     # 起草：交独立起草角色，本入口不写卡
bash scripts/idd.sh <card_id|intent.md>          # 推进：输出 NEXT / STATUS / ROLE / HUMAN
bash scripts/idd.sh --resume <card_id|intent.md> # 重入：虚线答问 / 黄灯决策
```

无参数或参数非法 → `exit 2`；被步骤机拦截 → `exit 1`；有下一步（含等人）→ `exit 0`。

## 2 · 每回合的固定动作

1. 跑上表对应的一行；
2. 读 `NEXT` / `STATUS` / `ROLE` / `HUMAN` / `GATE` / `AFTER`；
3. `STATUS: READY` → 按 `ROLE` 分派执行，跑 `GATE`（门禁必须实跑）；
   `STATUS: WAIT` → 停下等人，只报告不推进；
   `STATUS: BLOCKED` → 补齐 `MISSING`，不往下走；
4. 回到第 1 步。

**不要**手工判断"该到哪一步了"——步骤顺序只在 `orchestrator/step-map.yaml`，判定只在 `scripts/idd-next.sh`。

## 3 · 角色分派（三权分立）

| 步骤 | 角色 | 约束 |
|---|---|---|
| P0.0 | **drafter** | 独立上下文、只读仓库、不写实现、不点火；见 `drafter/draft-protocol.md` |
| P0.1–P0.6 · R.1–R.3 · R.5–R.6 · E1–E3 | **executor** | 白名单内直改；门禁实跑；见 `orchestrator/reference/protocol.md` |
| R.4 | **reviewer** | spawn 独立评审，不给决策日志；见 `reviewer/review-protocol.md` |

## 4 · 人只在两处出现

| 位置 | 输出 `HUMAN:` | 人要做什么 |
|---|---|---|
| **P0.5 点火** | `card-approval` | 拍板 mode / split_review / 预算 / 白名单，并按点火键 |
| **E1–E3 交付** | `delivery-review` | 审交付包（E1）或做停车决策（E2：A/B/C/D；E3：答反问） |

其余步骤一律 `HUMAN: none`——agent 不得把"要不要继续"抛回给人。

## 5 · 与其他文件的关系

| 文件 | 关系 |
|---|---|
| `scripts/idd-next.sh` + `orchestrator/step-map.yaml` | 本入口的步骤判定内核（T21） |
| `orchestrator/SKILL.md` | 循环引擎路由（本入口的执行侧细则） |
| `orchestrator/reference/protocol.md` | 协议正文 §0–§8 |
| `scripts/loop-state.sh` | 唯一状态源（init / advance / retry / check / stop / finish） |
| `scripts/mode-guard.sh` · `scripts/card-lint.sh` · `scripts/volume-check.sh` | 入口门禁 |
| `scripts/verify-objective.sh` | 客观验证（一票否决） |
| `tests/idd/idd-entry/run.sh` | 本入口的回归测试 |