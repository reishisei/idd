#!/usr/bin/env bash
# scripts/idd-next.sh · T21 步骤机判定器（step-map 驱动）
# 用法: idd-next.sh <card_id|intent.md> [--run-dir <dir>] [--no-gates]
# 职责: 只读 loop-state.yaml + run 目录产物，输出唯一下一步；缺产物/门禁失败即拦截
# 输出: 固定头三行 NEXT / STEP / STATUS(READY|WAIT|BLOCKED)，其后可选 WHY/MISSING/GATE/AFTER/HINT/WAIT/NOTE
# 退出码: 0 = 有下一步可执行（含等人） / 1 = 被拦截 / 2 = 入参或环境错误
# 单一状态源: loop-state.yaml（轮次/计数/状态），本脚本不写任何文件（check 门禁为只读）
# 兼容: bash 3.2（无 mapfile / 无关联数组；多字节字符前变量用 ${var} 界定）
set -u

SKILL_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." 2>/dev/null && pwd) || exit 2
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

STEP_MAP="$SKILL_DIR/orchestrator/step-map.yaml"
INTENTS="$PROJECT_ROOT/.idd/intents"
RUNS="$PROJECT_ROOT/.idd/runs"

usage() {
  printf '用法: idd-next.sh <card_id|intent.md> [--run-dir <dir>] [--no-gates]\n' >&2
  exit 2
}

# ---------- 基础解析 ----------
scalar() { # <file> <key> · 顶层标量；去引号与行尾注释
  [ -f "$1" ] || return 0
  awk -v k="$2" '
    $0 ~ "^" k "[ \t]*:" {
      v = $0
      sub("^" k "[ \t]*:[ \t]*", "", v)
      sub(/[ \t]+#.*$/, "", v)
      sub(/[ \t]+$/, "", v)
      gsub(/^"|"$/, "", v)
      if (v == "|" || v == ">") exit
      print v
      exit
    }' "$1"
}

sm_get() { # <step_id> <field>
  [ -f "$STEP_MAP" ] || return 0
  awk -v id="$1" -v f="$2" '
    $0 == "  - id: " id { inrec = 1; next }
    inrec && $0 ~ /^  - id: / { exit }
    inrec {
      pat = "^    " f ":"
      if ($0 ~ pat) {
        v = $0
        sub(pat, "", v)
        sub(/^[ \t]+/, "", v)
        sub(/[ \t]+$/, "", v)
        print v
        exit
      }
    }' "$STEP_MAP"
}

fill_cmd() { # 占位符替换
  local c="$1"
  c="${c//<intent>/$INTENT}"
  c="${c//<run_dir>/$RUN_DIR}"
  c="${c//<card>/$CARD_ID}"
  c="${c//<std>/$STD}"
  c="${c//<skill>/$SKILL_REL}"
  printf '%s' "$c"
}

emit() { # <step> <STATUS>
  printf 'NEXT: %s\n' "$1"
  printf 'STEP: %s\n' "$(sm_get "$1" name)"
  printf 'STATUS: %s\n' "$2"
}

fresh() { # <file> <ref> · file 存在且不早于 ref（同秒视为新鲜）
  [ -f "$1" ] || return 1
  [ -f "$2" ] || return 0
  [ ! "$2" -nt "$1" ]
}

GATE_OUT=""
run_gate() { # <step_id> · 捕获 stdout+stderr；返回门禁退出码
  local id="$1" cmd
  cmd=$(sm_get "$id" gate_cmd)
  [ -n "$cmd" ] || return 0
  cmd=$(fill_cmd "$cmd")
  GATE_OUT=$(bash -c "$cmd" 2>&1)
  return $?
}

gate_blocked() { # <step> <rc>
  emit "$1" BLOCKED
  printf 'GATE: %s\n' "$(fill_cmd "$(sm_get "$1" gate_cmd)")"
  printf 'REASON: 门禁未通过（exit %s）\n' "$2"
  if [ -n "$GATE_OUT" ]; then
    printf 'DETAIL:\n'
    printf '%s\n' "$GATE_OUT" | sed 's/^/  /'
  fi
  exit 1
}

# ---------- 入参 ----------
[ "$#" -ge 1 ] || usage
CARD_ARG=""
RUN_DIR=""
NO_GATES=0
while [ "$#" -gt 0 ]; do
  case "$1" in
    --run-dir)
      [ "$#" -ge 2 ] || usage
      RUN_DIR="$2"; shift 2 ;;
    --no-gates)
      NO_GATES=1; shift ;;
    -h|--help)
      usage ;;
    -*)
      printf '错误: 未知参数 %s\n' "$1" >&2; usage ;;
    *)
      [ -z "$CARD_ARG" ] || usage
      CARD_ARG="$1"; shift ;;
  esac
done
[ -n "$CARD_ARG" ] || usage
[ -f "$STEP_MAP" ] || {
  printf '错误: 缺步骤表 %s（在仓库根执行）\n' "$STEP_MAP" >&2
  exit 2
}

case "$CARD_ARG" in
  *.md) INTENT="$CARD_ARG" ;;
  *)    INTENT="$INTENTS/$CARD_ARG.md" ;;
esac

if [ -z "$RUN_DIR" ]; then
  _base=$(basename "$INTENT")
  RUN_DIR="$RUNS/${_base%.md}"
fi

STD=$(scalar "$STEP_MAP" std_version)
if [ -f "$INTENT" ]; then
  CARD_ID=$(scalar "$INTENT" card_id)
else
  CARD_ID=""
fi
if [ -z "$CARD_ID" ]; then
  _base=$(basename "$INTENT")
  CARD_ID="${_base%.md}"
fi

NOTE=""

# ---------- 入口段（无 loop-state） ----------
if [ ! -f "$INTENT" ]; then
  emit P0.0 BLOCKED
  printf 'MISSING: %s\n' "$INTENT"
  printf 'HINT: 先按 %s/drafter/draft-protocol.md 起草意图卡\n' "$SKILL_REL"
  exit 1
fi

if [ ! -f "$RUN_DIR/loop-state.yaml" ]; then
  # 入口门禁只在未点火时跑；已点火/已交付的卡冻结在点火时标准（D10 ④）
  if [ "$NO_GATES" -eq 0 ]; then
    run_gate P0.1
    _rc=$?
    [ "$_rc" -eq 0 ] || gate_blocked P0.1 "$_rc"

    run_gate P0.2
    _rc=$?
    [ "$_rc" -eq 0 ] || gate_blocked P0.2 "$_rc"

    run_gate P0.3
    _rc=$?
    case "$_rc" in
      0) ;;
      3) NOTE="体量信号命中：按 P0.3 出拆卡建议交人核对（split_review=ask 时在 P0.5 一并确认）" ;;
      *) gate_blocked P0.3 "$_rc" ;;
    esac
  fi

  ES="$RUN_DIR/eval-set.yaml"
  if [ ! -f "$ES" ]; then
    emit P0.4 BLOCKED
    printf 'MISSING: %s\n' "$ES"
    printf 'HINT: 按 %s/orchestrator/eval-compile.md 编译评估集并落盘\n' "$SKILL_REL"
    exit 1
  fi
  _es=$(scalar "$ES" status)
  if [ "$_es" = returned ]; then
    emit P0.4 BLOCKED
    printf 'REASON: eval-set status=returned（入口退回，不点火、不耗预算）\n'
    _rr=$(scalar "$ES" return_reason)
    [ -n "$_rr" ] && printf 'HINT: %s\n' "$_rr"
    exit 1
  fi

  _split=$(scalar "$INTENT" split_review)
  if [ "$_split" = ask ]; then
    emit P0.5 WAIT
    printf 'WAIT: human（展示意图卡回填 + eval-set 摘要 + 预算，人按点火键）\n'
    printf 'AFTER: %s\n' "$(fill_cmd "$(sm_get P0.6 gate_cmd)")"
    exit 0
  fi

  emit P0.6 READY
  [ -n "$NOTE" ] && printf 'NOTE: %s\n' "$NOTE"
  printf 'GATE: %s\n' "$(fill_cmd "$(sm_get P0.6 gate_cmd)")"
  exit 0
fi

# ---------- 有 loop-state：出口态优先 ----------
LS="$RUN_DIR/loop-state.yaml"
STATUS=$(scalar "$LS" status)

if [ "$STATUS" = finished-green ]; then
  _miss=""
  for _f in eval-set.yaml verify-result.yaml review-verdict.yaml decision-log.md; do
    [ -f "$RUN_DIR/$_f" ] || _miss="$_miss $RUN_DIR/$_f"
  done
  if [ -n "$_miss" ]; then
    emit E1 BLOCKED
    for _m in $_miss; do printf 'MISSING: %s\n' "$_m"; done
    printf 'HINT: 交付包六件不齐（含 loop-state.yaml 共五件 + 工作区 diff）\n'
    exit 1
  fi
  _vv=$(scalar "$RUN_DIR/verify-result.yaml" verdict)
  _rv=$(scalar "$RUN_DIR/review-verdict.yaml" review_verdict)
  if [ "$_vv" != green ] || [ "$_rv" != green ]; then
    emit E1 BLOCKED
    printf 'REASON: 交付包结论不一致（verify=%s review=%s）\n' "${_vv:-<空>}" "${_rv:-<空>}"
    exit 1
  fi
  emit E1 READY
  printf 'HINT: 交付包齐备（loop-state/eval-set/verify-result/review-verdict/decision-log + 工作区 diff）\n'
  printf 'NOTE: 向人报交付；不自动 commit/push\n'
  exit 0
fi

case "$STATUS" in
  stopped-yellow|stopped-dashed)
    if [ "$STATUS" = stopped-yellow ]; then _step=E2; else _step=E3; fi
    if [ ! -f "$RUN_DIR/stop-report.md" ]; then
      emit "$_step" BLOCKED
      printf 'MISSING: %s/stop-report.md\n' "$RUN_DIR"
      printf 'GATE: %s\n' "$(fill_cmd "$(sm_get "$_step" gate_cmd)")"
      exit 1
    fi
    emit "$_step" WAIT
    if [ "$_step" = E2 ]; then
      printf 'WAIT: human（A 补信息重入 / B 提预算续跑 / C 回退快照 / D 升级 SDD）\n'
    else
      printf 'WAIT: human（答反问清单 → 并入意图卡 → init 重入，计数恢复）\n'
    fi
    exit 0
    ;;
esac

# ---------- 循环段（running） ----------
ROUND=$(scalar "$LS" round)
case "$ROUND" in
  ''|*[!0-9]*) ROUND=0 ;;
esac

if [ "$ROUND" -eq 0 ]; then
  emit R.1 READY
  [ -n "$NOTE" ] && printf 'NOTE: %s\n' "$NOTE"
  printf 'GATE: %s\n' "$(fill_cmd "$(sm_get R.1 gate_cmd)")"
  exit 0
fi

if [ ! -f "$RUN_DIR/decision-log.md" ]; then
  emit R.1 BLOCKED
  printf 'MISSING: %s/decision-log.md\n' "$RUN_DIR"
  printf 'HINT: 每轮写决策日志（Round 号 = loop-state 轮次）\n'
  exit 1
fi

if [ ! -f "$RUN_DIR/eval-set.yaml" ]; then
  emit P0.4 BLOCKED
  printf 'MISSING: %s/eval-set.yaml\n' "$RUN_DIR"
  printf 'HINT: 评估集是验收契约，缺失即不能继续循环\n'
  exit 1
fi

V="$RUN_DIR/verify-result.yaml"
RV="$RUN_DIR/review-verdict.yaml"

if ! fresh "$V" "$LS"; then
  emit R.2 READY
  printf 'WHY: Round %s 尚无新鲜客观验证记录（verify-result.yaml 缺失或早于 loop-state）\n' "$ROUND"
  printf 'AFTER: %s\n' "$(fill_cmd "$(sm_get R.3 gate_cmd)")"
  exit 0
fi

_vv=$(scalar "$V" verdict)
if [ "$_vv" != green ]; then
  emit R.6 READY
  printf 'WHY: R.3 RED（verdict=%s）→ J1\n' "${_vv:-<空>}"
  printf 'GATE: bash %s/scripts/loop-state.sh retry --run-dir %s\n' "$SKILL_REL" "$RUN_DIR"
  printf 'AFTER: bash %s/scripts/loop-state.sh check --run-dir %s（未触顶 → 下一轮 R.1）\n' "$SKILL_REL" "$RUN_DIR"
  exit 0
fi

_rvr=$(scalar "$RV" round)
if [ -n "$_rvr" ]; then
  case "$_rvr" in
    *[!0-9]*)
      emit R.4 BLOCKED
      printf 'REASON: review-verdict.yaml 的 round 非法: %s（须为非负整数）\n' "$_rvr"
      exit 1 ;;
  esac
  if [ "$_rvr" -gt "$ROUND" ]; then
    emit R.4 BLOCKED
    printf 'REASON: review-verdict.yaml 的 round=%s 超前于 loop-state round=%s\n' "$_rvr" "$ROUND"
    exit 1
  fi
fi

# 新鲜度：声明了 round 以 round 为准（同轮覆盖即新鲜）；未声明回退 mtime（存量 run 兼容）
if [ -n "$_rvr" ]; then
  _rv_stale=0
  [ "$_rvr" -eq "$ROUND" ] || _rv_stale=1
else
  _rv_stale=0
  fresh "$RV" "$V" || _rv_stale=1
fi

if [ "$_rv_stale" -ne 0 ]; then
  emit R.4 READY
  if [ -n "$_rvr" ]; then
    printf 'WHY: 客观 GREEN，缺本轮语义评审（review-verdict.yaml 属 Round %s，当前 Round %s）\n' "$_rvr" "$ROUND"
  else
    printf 'WHY: 客观 GREEN，缺本轮语义评审（review-verdict.yaml 缺失或早于 verify-result，且未声明 round）\n'
  fi
  printf 'HINT: 按 %s/reviewer/review-protocol.md spawn 独立评审 agent（不给决策日志）\n' "$SKILL_REL"
  exit 0
fi

_rvd=$(scalar "$RV" review_verdict)
case "$_rvd" in
  green)
    _rc=0
    run_gate R.5 || _rc=$?
    if [ "$_rc" -eq 3 ]; then
      emit E2 READY
      printf 'WHY: R.5 check 触顶（STOP-INSTRUCTION）→ J6\n'
      printf 'GATE: %s\n' "$(fill_cmd "$(sm_get E2 gate_cmd)")"
      exit 0
    elif [ "$_rc" -ne 0 ]; then
      gate_blocked R.5 "$_rc"
    fi
    emit E1 READY
    printf 'CHECK: %s\n' "$(printf '%s\n' "$GATE_OUT" | head -1)"
    printf 'WHY: 客观 GREEN + 评审 green + 预算 CONTINUE → J2\n'
    printf 'GATE: %s\n' "$(fill_cmd "$(sm_get E1 gate_cmd)")"
    exit 0
    ;;
  yellow)
    _ret=$(scalar "$RV" retryable)
    if [ "$_ret" = true ]; then
      emit R.6 READY
      printf 'WHY: 评审 yellow + retryable → J3\n'
      printf 'GATE: bash %s/scripts/loop-state.sh retry --run-dir %s\n' "$SKILL_REL" "$RUN_DIR"
      printf 'AFTER: bash %s/scripts/loop-state.sh check --run-dir %s（未触顶 → 下一轮 R.1）\n' "$SKILL_REL" "$RUN_DIR"
      exit 0
    elif [ "$_ret" = false ]; then
      emit E2 READY
      printf 'WHY: 评审 yellow + retryable=false → J4 提前止损\n'
      printf 'GATE: %s\n' "$(fill_cmd "$(sm_get E2 gate_cmd)")"
      exit 0
    fi
    emit R.4 BLOCKED
    printf 'REASON: review-verdict.yaml 的 retryable 非 true/false（yellow 时必填）\n'
    exit 1
    ;;
  dashed)
    emit E3 READY
    printf 'WHY: 评审 dashed（缺关键信息）→ J5\n'
    printf 'GATE: %s\n' "$(fill_cmd "$(sm_get E3 gate_cmd)")"
    exit 0
    ;;
  *)
    emit R.4 BLOCKED
    printf 'REASON: review-verdict.yaml 缺 review_verdict 或取值非法: %s\n' "${_rvd:-<空>}"
    exit 1
    ;;
esac