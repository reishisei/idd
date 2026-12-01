#!/usr/bin/env bash
# scripts/idd.sh · T22 唯一入口（/idd）
#
# 用法:
#   idd.sh --new <card_id|需求原文>       起草入口（P0.0，交独立起草角色）
#   idd.sh <card_id|intent.md>            推进下一步（P0.1 … E3，每回合调一次）
#   idd.sh --resume <card_id|intent.md>   停车后重入（虚线答问 / 黄灯决策）
#
# 对外只有这三种形态，不暴露内部子命令。本脚本是**纯分派器**：
#   步骤判定 → bin/idd-next.sh（T21）· 状态与门禁 → orchestrator/loop-state.sh ·
#   三个角色 → drafter/draft-protocol.md · orchestrator/reference/protocol.md · reviewer/review-protocol.md
# 只读、零写盘；人只出现在「拍板卡」与「审交付」两处。
#
# 退出码：0 = 有下一步（含等人）/ 1 = 被拦截 / 2 = 入参或环境错误
set -u

SKILL_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." 2>/dev/null && pwd) || {
  printf '错误: 无法定位技能包根（本脚本须位于 scripts/ 下）\n' >&2
  exit 2
}
# 执行根解析（023 R1/R2）：IDD_PROJECT_ROOT 显式覆盖 > git 顶层兜底 > pwd 殿后
# 显式值剥首尾空白后为空串视为未提供；非有效目录 → exit 2 且 stderr 含路径原文，不回退 git 顶层
_root_env="$(printf '%s' "${IDD_PROJECT_ROOT:-}" | awk '{gsub(/^[ \t]+|[ \t]+$/, ""); print}')"
if [ -n "$_root_env" ]; then
  if ! PROJECT_ROOT="$(cd "$_root_env" 2>/dev/null && pwd)"; then
    printf '错误: 执行根不是有效目录: %s\n' "$_root_env" >&2
    exit 2
  fi
else
  PROJECT_ROOT=$(git -C "$SKILL_DIR" rev-parse --show-toplevel 2>/dev/null || pwd) || exit 2
fi
cd "$PROJECT_ROOT" || exit 2

SKILL_REL="${SKILL_DIR#"$PROJECT_ROOT"/}"
[ "$SKILL_REL" = "$SKILL_DIR" ] && SKILL_REL="$SKILL_DIR"

NEXT_SH="$SKILL_DIR/scripts/idd-next.sh"
RUNS="$PROJECT_ROOT/.idd/runs"
INTENTS="$PROJECT_ROOT/.idd/intents"

# 展示用相对路径（项目根内剥前缀，其余原样）
rel() { case "$1" in "$PROJECT_ROOT"/*) printf '%s' "${1#"$PROJECT_ROOT"/}" ;; *) printf '%s' "$1" ;; esac; }

usage() {
  cat <<'EOF'
用法:
  idd.sh --new <card_id|需求原文>       起草（人只拍板，不写卡）
  idd.sh <card_id|intent.md>            推进下一步
  idd.sh --resume <card_id|intent.md>   停车后重入

退出码: 0 有下一步（含等人）· 1 被拦截 · 2 入参/环境错误
EOF
  exit 2
}

# 顶层标量读取（与 idd-next.sh 同口径：去引号、去行尾注释、块标量视为空）
scalar() { # <file> <key>
  awk -v k="$2" '
    index($0, k ":") == 1 {
      v = $0
      sub("^" k ":[ \t]*", "", v)
      sub(/[ \t]+#.*$/, "", v)
      gsub(/^"|"$/, "", v)
      sub(/[ \t]+$/, "", v)
      if (v == "|" || v == ">") exit
      print v
      exit
    }' "$1"
}

slug_ok() { case "$1" in '' | *[!a-z0-9-]*) return 1 ;; *) return 0 ;; esac; }

resolve_intent() { case "$1" in *.md) printf '%s' "$1" ;; *) printf '%s/%s.md' "$INTENTS" "$1" ;; esac; }

# 角色分派表（三权分立：起草 ≠ 执行 ≠ 评审）
role_of() {
  case "$1" in
    P0.0) printf 'drafter（独立起草角色：只读仓库、不写实现、不点火）' ;;
    R.4) printf 'reviewer（spawn 独立评审角色：不给决策日志）' ;;
    E1 | E2 | E3) printf 'orchestrator（出交付/停车报告，不代签）' ;;
    *) printf 'executor（主 agent 按协议正文执行）' ;;
  esac
}

# 人出现的位置：只认「拍板卡」与「审交付」
human_of() {
  case "$1" in
    P0.5) printf 'card-approval（拍板卡：mode / split_review / 预算 / write_whitelist + 点火键）' ;;
    E1) printf 'delivery-review（审交付：变更 + 客观验证 + 评审 + 决策日志）' ;;
    E2) printf 'delivery-review（停车决策：A 补信息 / B 提预算 / C 回退 / D 升级 SDD）' ;;
    E3) printf 'delivery-review（答反问：答案并入卡后方可重入）' ;;
    *) printf 'none' ;;
  esac
}

# ---------------- 入参解析（只有三种形态）----------------
MODE="advance"
CARD=""
while [ "$#" -gt 0 ]; do
  case "$1" in
    --new)
      [ "$MODE" = "advance" ] && [ -z "$CARD" ] || usage
      MODE="new"
      shift
      [ "$#" -ge 1 ] || usage
      CARD="$1"
      shift
      ;;
    --resume)
      [ "$MODE" = "advance" ] && [ -z "$CARD" ] || usage
      MODE="resume"
      shift
      [ "$#" -ge 1 ] || usage
      CARD="$1"
      shift
      ;;
    -h | --help) usage ;;
    -*) printf '错误: 未知参数 %s\n' "$1" >&2; usage ;;
    *)
      [ -z "$CARD" ] || usage
      CARD="$1"
      shift
      ;;
  esac
done
[ -n "$CARD" ] || usage

# ---------------- ① --new：交起草角色，本脚本不写卡 ----------------
if [ "$MODE" = "new" ]; then
  printf 'MODE: new\n'
  printf 'ROLE: %s\n' "$(role_of P0.0)"
  if slug_ok "$CARD"; then
    INTENT="$INTENTS/${CARD}.md"
    if [ -f "$INTENT" ]; then
      printf 'STATUS: EXISTS\n'
      printf 'REASON: 卡已存在: %s\n' "$(rel "$INTENT")"
      printf 'AFTER: bash %s/scripts/idd.sh %s\n' "$SKILL_REL" "$CARD"
      printf 'HUMAN: none\n'
      exit 0
    fi
    printf 'STATUS: DRAFT\n'
    printf 'TARGET: %s\n' "$(rel "$INTENT")"
  else
    printf 'STATUS: DRAFT\n'
    printf 'REQ: %s\n' "$CARD"
    printf 'TARGET: %s/<card_id>.md（card_id 由起草角色定，须匹配 ^[a-z0-9][a-z0-9-]*$）\n' "$(rel "$INTENTS")"
  fi
  printf 'PROTOCOL: %s/drafter/draft-protocol.md（§2 装配输入 / §3 下发任务 / §5 校验输出）\n' "$SKILL_REL"
  printf 'TEMPLATE: %s/templates/intent.md\n' "$SKILL_REL"
  printf 'AFTER: bash %s/scripts/idd.sh <card_id>\n' "$SKILL_REL"
  printf 'HUMAN: %s\n' "$(human_of P0.5)"
  exit 0
fi

INTENT="$(resolve_intent "$CARD")"
SLUG="$(basename "$INTENT" .md)"
RUN_DIR="$RUNS/$SLUG"
LS="$RUN_DIR/loop-state.yaml"

# ---------------- ② --resume：只解释停车态，不自作主张 ----------------
if [ "$MODE" = "resume" ]; then
  printf 'MODE: resume\n'
  if [ ! -f "$INTENT" ]; then
    printf 'STATUS: BLOCKED\nREASON: 卡不存在: %s\n' "$(rel "$INTENT")"
    printf 'HINT: 先起草：bash %s/scripts/idd.sh --new <card_id>\n' "$SKILL_REL"
    exit 1
  fi
  if [ ! -f "$LS" ]; then
    printf 'STATUS: BLOCKED\nREASON: 未点火，无状态可恢复: %s\n' "$(rel "$LS")"
    printf 'HINT: 从入口推进：bash %s/scripts/idd.sh %s\n' "$SKILL_REL" "$SLUG"
    exit 1
  fi
  RUN_STATUS="$(scalar "$LS" status)"
  case "$RUN_STATUS" in
    finished-green)
      printf 'NEXT: E1\nSTEP: 绿灯交付\nSTATUS: DONE\n'
      printf 'REASON: 已交付（finished-green），无可恢复状态\n'
      printf 'RUN: %s\n' "$(rel "$RUN_DIR")"
      printf 'HINT: 复审看 .idd/runs/%s/{verify-result.yaml,review-verdict.yaml,decision-log.md}\n' "$SLUG"
      printf 'HUMAN: %s\n' "$(human_of E1)"
      exit 0
      ;;
    stopped-dashed)
      printf 'NEXT: E3\nSTEP: 虚线停车（反问-重入）\nSTATUS: NEED-ANSWER\n'
      printf 'REASON: 缺关键信息，agent 不得自行推进\n'
      printf 'TODO: 把答案并入意图卡对应三段，并填 frontmatter resume.loop_state\n'
      printf 'GATE: bash %s/scripts/loop-state.sh init --intent %s --run-dir %s（计数恢复不清零）\n' "$SKILL_REL" "$INTENT" "$RUN_DIR"
      printf 'AFTER: bash %s/scripts/idd.sh %s\n' "$SKILL_REL" "$SLUG"
      printf 'HUMAN: %s\n' "$(human_of E3)"
      exit 0
      ;;
    stopped-yellow)
      printf 'NEXT: E2\nSTEP: 黄灯停车\nSTATUS: NEED-DECISION\n'
      printf 'REASON: 预算触顶 / 不可收敛 / 重试耗尽，选择权在人\n'
      printf 'OPTIONS: A 补信息重入（同虚线路径）/ B 提预算续跑 / C 回退快照 / D 升级 SDD\n'
      printf 'GATE: bash %s/scripts/loop-state.sh init --intent %s --run-dir %s（仅 A 选）\n' "$SKILL_REL" "$INTENT" "$RUN_DIR"
      printf 'AFTER: bash %s/scripts/idd.sh %s\n' "$SKILL_REL" "$SLUG"
      printf 'HUMAN: %s\n' "$(human_of E2)"
      exit 0
      ;;
  esac
  # 其余（running）= 无停车态可恢复，转推进
fi

# ---------------- ③ 推进：分派给步骤判定器 ----------------
OUT="$(bash "$NEXT_SH" "$INTENT" 2>&1)"
RC=$?
printf 'MODE: advance\n'
printf '%s\n' "$OUT"
STEP_ID="$(printf '%s\n' "$OUT" | awk '/^NEXT: /{print $2; exit}')"
[ -n "$STEP_ID" ] || STEP_ID=""
printf 'ROLE: %s\n' "$(role_of "${STEP_ID:-unknown}")"
printf 'HUMAN: %s\n' "$(human_of "${STEP_ID:-unknown}")"
printf 'ENTRY: bash %s/scripts/idd.sh %s\n' "$SKILL_REL" "$SLUG"
exit "$RC"