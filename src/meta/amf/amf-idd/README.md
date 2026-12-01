# amf-idd

**模块 ID**：`amf-idd` · **Skill**：`idd`

## 概述

Meta 模块 `amf-idd`：IDD（Intent-Driven Development）唯一入口 `/idd`，按步骤机分派执行与独立评审角色；协议与角色细则见同目录 `SKILL.md`、`drafter/`、`reviewer/`、`orchestrator/reference/`。

## 用户与 Agent 如何使用

- **维护者**：先读概述与使用场景，再按快速使用操作；改 SSOT 后 deploy
- **Agent**：`/idd`，从项目根执行 Skill 包内 `scripts/` 脚本；运行时状态落 `.idd/`

## 项目内源码结构

```text
src/meta/amf/amf-idd/
├── SKILL.md                    # /idd 入口说明
├── README.md
├── module.yml                  # deploy 元信息
├── scripts/                    # 入口、步骤机、门禁、状态机、验证脚本
├── orchestrator/               # step-map / eval-compile / command-whitelist / reference/protocol.md
├── drafter/                    # 起草协议
├── reviewer/                   # 评审协议
├── standards/                  # 意图卡标准与修订（amendments/）
└── templates/                  # intent / decision-log / stop-report 模板
```

## 部署脚本与部署结构

- SSOT：`src/meta/amf/amf-idd/`
- Deploy：`./scripts/meta/framework/deploy/deploy-module.sh --module amf-idd`
- 运行时：`.cursor/skills/idd/`

## 文档与脚本注释约定

- Shell 脚本使用 `set -uo pipefail`；公共函数在脚本头部注释说明。
- `SKILL.md` 描述编排步骤；可执行路径使用 Skill 包内相对路径 `scripts/`。
- README 中 SSOT 指针仅作文档，非运行时依赖。

## 依赖说明

Bash 3.2（macOS 自带）；git（用于解析项目根）；项目根目录执行。

## 使用场景

1. 起草意图卡并逐轮推进 IDD 循环
2. 停车后重入（虚线答问 / 黄灯决策）
3. 交付审阅前跑客观验证与独立评审

## 快速使用

```bash
bash scripts/idd.sh --new <card_id|需求原文>
bash scripts/idd.sh <card_id|intent.md>
bash scripts/idd.sh --resume <card_id|intent.md>
```

## 进阶使用

- 步骤顺序只在 `orchestrator/step-map.yaml`，判定只在 `scripts/idd-next.sh`。
- 命令白名单单一策略源为 `orchestrator/command-whitelist.txt`，`{skill}` 占位符运行时替换为 skill 相对项目根路径。

## 自定义扩展

- 修订标准走 `standards/amendments/`；增删白名单规则须走意图卡。