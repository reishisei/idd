#!/usr/bin/env bash
# IDD 命令白名单守卫（018-cmd-guard · 协议 §0.3）
#
# 调用形态：cmd-guard.sh check|run [--log <file>] -- <command>
#   check：只判定，不执行（放行 exit 0 / 拒绝 exit 1）
#   run  ：判定后放行才执行（放行透传子进程退出码 / 拒绝 exit 126）
# 判定顺序：入参 → 元字符 → deny → allow（首条命中）→ default-deny
# 输出契约：放行时 stdout 恰 1 行 ALLOW rule=<id>（run 时为子进程输出，guard 不追加）；
#           拒绝时 stdout 0 行、stderr 恰 1 行 DENY；入参/策略错误 exit 2 + stderr 1 行。
# 记录：--log <file> 时每次判定追加 1 行（ts/mode/verdict/rule/exit/cmd）。
#
# 定位：脚本级拦截（IDD agent 的 test_commands 通道），不是平台级沙箱；
#       agent 在自己 shell 里直接输入的命令不在拦截范围内（见协议 §8）。
set -u

NAME="cmd-guard"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SKILL_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
PROJECT_ROOT="$(git -C "$SKILL_DIR" rev-parse --show-toplevel 2>/dev/null || pwd)"
# {skill} 占位符替换值：包目录相对项目根路径（包不在项目内时结果为绝对路径，原样保留）
SKILL_REL="${SKILL_DIR#"$PROJECT_ROOT"/}"
POLICY="$SKILL_DIR/orchestrator/command-whitelist.txt"

usage() {
  cat >&2 <<'EOF'
Usage: cmd-guard.sh check|run [--log <file>] -- <command>

  check   只判定（放行 exit 0，拒绝 exit 1）
  run     判定放行后执行（透传子进程退出码；拒绝 exit 126）
  --log   追加 1 行判定记录（ts/mode/verdict/rule/exit/cmd）

Exit: 0 放行 · 1 check 拒绝 · 126 run 拒绝 · 2 入参或策略错误
EOF
  exit 2
}
fail_input() { echo "[$NAME] INPUT-ERROR: $*" >&2; exit 2; }

MODE=""
LOG=""
SEEN_LOG=0
HAS_SEP=0
ARG_CMD=""

# ---------- 入参解析 ----------
while [[ $# -gt 0 ]]; do
  case "$1" in
    check | run)
      [[ -z "$MODE" ]] || fail_input "重复指定子命令（已为 ${MODE}）"
      MODE="$1"
      shift
      ;;
    --log)
      [[ ${SEEN_LOG} -eq 0 ]] || fail_input "重复指定 --log"
      [[ $# -ge 2 && -n "${2:-}" ]] || fail_input "--log 缺参数"
      LOG="$2"
      SEEN_LOG=1
      shift 2
      ;;
    --)
      shift
      HAS_SEP=1
      break
      ;;
    -h | --help) usage ;;
    *) fail_input "未知参数: $1" ;;
  esac
done

[[ -n "$MODE" ]] || fail_input "缺子命令（check|run）"
[[ ${HAS_SEP} -eq 1 ]] || fail_input "缺 -- 分隔符（命令须作为单个 argv 传入）"
[[ $# -eq 1 ]] || fail_input "命令须为单个 argv（实际 ${#} 个）"
ARG_CMD="$1"
[[ -n "$ARG_CMD" ]] || fail_input "命令为空"

if [[ ${SEEN_LOG} -eq 1 ]]; then
  LOG_DIR="$(dirname "$LOG")"
  [[ -d "$LOG_DIR" ]] || fail_input "--log 目录不存在: $LOG_DIR"
fi

# ---------- 策略加载（格式错误一律 exit 2，不降级放行）----------
[[ -f "$POLICY" && -r "$POLICY" ]] || fail_input "策略文件不可读: $POLICY"

RULE_ACTIONS=()
RULE_IDS=()
RULE_PREFIXES=()
line_no=0
while IFS= read -r line || [[ -n "$line" ]]; do
  line_no=$((line_no + 1))
  line="${line%$'\r'}"
  trimmed="${line#"${line%%[![:space:]]*}"}"
  [[ -z "$trimmed" ]] && continue
  [[ "${trimmed:0:1}" == "#" ]] && continue

  action="${trimmed%%[[:space:]]*}"
  rest="${trimmed#"$action"}"
  rest="${rest#"${rest%%[![:space:]]*}"}"
  [[ -n "$rest" ]] || fail_input "策略第 ${line_no} 行格式错误（缺 rule_id）: $trimmed"
  rule_id="${rest%%[[:space:]]*}"
  prefix="${rest#"$rule_id"}"
  prefix="${prefix#"${prefix%%[![:space:]]*}"}"
  prefix="${prefix%"${prefix##*[![:space:]]}"}"
  [[ -n "$prefix" ]] || fail_input "策略第 ${line_no} 行格式错误（缺 prefix）: $trimmed"

  # 策略预处理：{skill} → 包目录相对项目根路径（纯字符串替换，不做 shell 展开）
  case "$prefix" in
    *'{skill}'*) prefix="${prefix//'{skill}'/$SKILL_REL}" ;;
  esac

  case "$action" in allow | deny) ;; *) fail_input "策略第 ${line_no} 行 action 非法: $action" ;; esac
  [[ "$rule_id" =~ ^[a-z][a-z0-9-]*$ ]] || fail_input "策略第 ${line_no} 行 rule_id 非法: $rule_id"
  for rid in ${RULE_IDS[@]+"${RULE_IDS[@]}"}; do
    [[ "$rid" == "$rule_id" ]] && fail_input "策略 rule_id 重复: $rule_id"
  done

  RULE_ACTIONS+=("$action")
  RULE_IDS+=("$rule_id")
  RULE_PREFIXES+=("$prefix")
done < "$POLICY"
[[ ${#RULE_IDS[@]} -gt 0 ]] || fail_input "策略文件无有效规则: $POLICY"

# ---------- 判定：元字符优先于任何 allow 前缀 ----------
RULE=""
VERDICT=""
case "$ARG_CMD" in
  *';'* | *'&'* | *'|'* | *'>'* | *'<'* | *'`'* | *'$('*)
    RULE="meta-char"
    VERDICT="deny"
    ;;
esac

starts_with_prefix() { # <cmd> <prefix>
  [[ "$1" == "$2"* ]] || return 1
  [[ ${#1} -eq ${#2} ]] && return 0
  # 尾斜杠前缀 = 目录前缀（如 bash tests/），命中即成立；其余前缀要求 token 边界
  case "$2" in */) return 0 ;; esac
  local boundary="${1:${#2}:1}"
  [[ "$boundary" == " " || "$boundary" == $'\t' ]]
}

if [[ -z "$VERDICT" ]]; then
  i=0
  # deny 先判（文件内 deny 顺序即优先级）
  while [[ $i -lt ${#RULE_IDS[@]} ]]; do
    if [[ "${RULE_ACTIONS[$i]}" == "deny" ]] && starts_with_prefix "$ARG_CMD" "${RULE_PREFIXES[$i]}"; then
      RULE="${RULE_IDS[$i]}"
      VERDICT="deny"
      break
    fi
    i=$((i + 1))
  done
fi

if [[ -z "$VERDICT" ]]; then
  i=0
  while [[ $i -lt ${#RULE_IDS[@]} ]]; do
    if [[ "${RULE_ACTIONS[$i]}" == "allow" ]] && starts_with_prefix "$ARG_CMD" "${RULE_PREFIXES[$i]}"; then
      RULE="${RULE_IDS[$i]}"
      VERDICT="allow"
      break
    fi
    i=$((i + 1))
  done
fi

if [[ -z "$VERDICT" ]]; then
  RULE="default-deny"
  VERDICT="deny"
fi

# ---------- 记录（--log 时每次判定追加 1 行）----------
write_log() { # <exit-field>
  [[ ${SEEN_LOG} -eq 1 ]] || return 0
  printf 'ts=%s mode=%s verdict=%s rule=%s exit=%s cmd=%s\n' \
    "$(date +%Y-%m-%dT%H:%M:%S%z)" "$MODE" "$VERDICT" "$RULE" "$1" "$ARG_CMD" >>"$LOG"
}

# ---------- 执行/输出 ----------
if [[ "$VERDICT" == "deny" ]]; then
  echo "[$NAME] DENY rule=${RULE}: $ARG_CMD" >&2
  if [[ "$MODE" == "check" ]]; then
    write_log 1
    exit 1
  fi
  write_log "-"
  exit 126
fi

if [[ "$MODE" == "check" ]]; then
  echo "ALLOW rule=${RULE}"
  write_log 0
  exit 0
fi

if bash -c "$ARG_CMD"; then
  code=0
else
  code=$?
fi
write_log "$code"
exit "$code"