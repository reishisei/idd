#!/usr/bin/env bash
# IDD 客观验证器适配层（T3）· D2 客观层 · D6 硬边界①
#
# 输入：意图卡（frontmatter：card_id / write_whitelist / test_commands）
#       loop-state（可选：提供 git_snapshot 快照基线；T5 状态机产物）
# 动作：① diff 白名单检查（越界即红灯）② 执行意图卡声明的验收测试命令 ③ 汇总输出
# 输出：verify-result.yaml（机器可读，T5/T7/T4 消费）+ stdout 人可读摘要
# exit：0=GREEN（白名单过 + 全部测试 exit 0）· 1=RED（一票否决信号，D2）· 2=用法/输入错误
#
# 白名单语义（与 T1 intent.md 约定一致）：
#   - 条目以 / 结尾   → 目录前缀匹配（该目录下全部路径放行）
#   - 条目无尾斜杠   → 按 glob 精确匹配（支持 * 通配）；条目本身是已存在目录时按前缀匹配
#   - 变更集 = git diff <baseline>（tracked，含中间 commit 的净效果）∪ untracked 新文件
#
# 排除（不算 agent 越界）：--exclude 显式路径 + 默认排除本脚本输出目录（run_dir）
#   —— 循环簿记产物（loop-state/decision-log/verify-result）由验证器与状态机写入，
#      不属于 agent 的代码改动，物理排除而非语义判断（D8 原则①）。
#   —— 起点快照 manifest 交叉豁免：点火时已存在的变更候选（T5 init 快照记录）属起点状态，
#      不是 agent 循环内改动（D6 语义精确化：检查对象是"点火后的改动"，而非"相对基线的全部差异"）。
#      已知局限：untracked 文件的内容改动不出现在 git diff 中，本检查不覆盖（内容级回退走 T5 文件快照）。
set -uo pipefail

VERIFIER_NAME="verify-objective"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SKILL_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
GUARD="$SKILL_DIR/scripts/cmd-guard.sh"   # 018：命令白名单守卫（run 通道预检 + 真实拦截）

INTENT=""
ARG_ROOT=""
LOOP_STATE=""
ARG_BASELINE=""
OUT_DIR=""
EXCLUDES=()

usage() {
  cat <<'EOF'
Usage: verify-objective.sh --intent <intent.md> [--root <dir>]
                           [--loop-state <loop-state.yaml>]
                           [--baseline <git-ref>] [--out <dir>] [--exclude <path>]...

Objective verifier for IDD loop (D2 objective layer, one-vote veto).

  --root         显式执行根目录（优先于 IDD_PROJECT_ROOT 环境变量；须为存在的目录）
  --intent       意图卡路径（必填，frontmatter 需含 write_whitelist / test_commands）
  --loop-state   loop-state.yaml 路径（可选，读取 git_snapshot 作为 diff 基线）
  --baseline     显式 diff 基线 git-ref（优先级高于 loop-state；缺省 HEAD）
  --out          结果输出目录（默认 .idd/runs/<card_id>/；该目录自动排除出白名单检查）
  --exclude      额外排除路径（可多次；目录请带尾斜杠）

Exit: 0 GREEN · 1 RED · 2 usage/input error
EOF
  exit 2
}

fail_input() { echo "[$VERIFIER_NAME] INPUT-ERROR: $*" >&2; exit 2; }
log() { echo "[$VERIFIER_NAME] $*"; }

while [[ $# -gt 0 ]]; do
  case "$1" in
    --intent) INTENT="${2:-}"; shift 2 ;;
    --root) ARG_ROOT="${2:-}"; shift 2 ;;
    --loop-state) LOOP_STATE="${2:-}"; shift 2 ;;
    --baseline) ARG_BASELINE="${2:-}"; shift 2 ;;
    --out) OUT_DIR="${2:-}"; shift 2 ;;
    --exclude) EXCLUDES+=("${2:-}"); shift 2 ;;
    -h | --help) usage ;;
    *) fail_input "unknown argument: $1" ;;
  esac
done

# ---------- 执行根解析（023 R1/R2）：--root 参数 > IDD_PROJECT_ROOT > git 顶层 > pwd ----------
# 显式值剥首尾空白后为空串视为未提供；param 已给出即短路 env（坏 env 不校验）；
# 非有效目录 → exit 2 且 stderr 含路径原文，不回退 git 顶层（校验先于意图卡存在性检查）。
_root_param="$(printf '%s' "$ARG_ROOT" | awk '{gsub(/^[ \t]+|[ \t]+$/, ""); print}')"
_root_env="$(printf '%s' "${IDD_PROJECT_ROOT:-}" | awk '{gsub(/^[ \t]+|[ \t]+$/, ""); print}')"
if [[ -n "$_root_param" ]]; then
  if ! ROOT="$(cd "$_root_param" 2>/dev/null && pwd)"; then
    fail_input "执行根不是有效目录: $_root_param"
  fi
elif [[ -n "$_root_env" ]]; then
  if ! ROOT="$(cd "$_root_env" 2>/dev/null && pwd)"; then
    fail_input "执行根不是有效目录: $_root_env"
  fi
else
  ROOT="$(git -C "$SKILL_DIR" rev-parse --show-toplevel 2>/dev/null || pwd)" || exit 2
fi

[[ -n "$INTENT" && -f "$INTENT" ]] || fail_input "--intent 指向的意图卡不存在: ${INTENT:-<empty>}"
[[ -z "$LOOP_STATE" || -f "$LOOP_STATE" ]] || fail_input "--loop-state 文件不存在: $LOOP_STATE"

cd "$ROOT"

# ---------- frontmatter 解析（纯 awk，零外部依赖）----------
# 提取文件首部 --- ... --- 块
frontmatter_block() {
  awk 'NR==1{if($0!="---")exit; infm=1; next} infm{if($0=="---")exit; print}' "$1"
}
# 提取顶层标量：yaml_scalar_file <file> <key>（行首精确匹配，忽略缩进嵌套字段）
yaml_scalar_file() {
  awk -v k="$2" 'index($0, k":")==1 {sub("^"k":[[:space:]]*",""); gsub(/^"|"$/,""); print; exit}' "$1"
}
# 提取 frontmatter 顶层列表字段：fm_list <key>
fm_list() {
  printf '%s\n' "$FM" | awk -v k="$1" '
    index($0, k":")==1 {inlist=1; next}
    inlist && /^[[:space:]]*#/ {next}
    inlist && /^[[:space:]]+-[[:space:]]*/ {line=$0; sub(/^[[:space:]]+-[[:space:]]*/,"",line); gsub(/^"|"$/,"",line); print line; next}
    inlist {exit}'
}

FM="$(frontmatter_block "$INTENT")"
[[ -n "$FM" ]] || fail_input "意图卡缺 frontmatter（首行须为 ---）: $INTENT"

CARD_ID="$(yaml_scalar_file <(printf '%s\n' "$FM") card_id)"
[[ -n "$CARD_ID" ]] || CARD_ID="$(basename "$INTENT" .md)"

# bash 3.2 兼容（macOS 默认）：mapfile 不可用，用 while read 收集；须用进程替换（管道右侧是 subshell，数组赋值会丢失）
read_lines() { local __line; while IFS= read -r __line; do [[ -n "$__line" ]] && eval "$1+=(\"\$__line\")"; done; }
WHITELIST=(); TEST_CMDS=()
read_lines WHITELIST < <(fm_list write_whitelist)
read_lines TEST_CMDS < <(fm_list test_commands)
[[ ${#WHITELIST[@]} -gt 0 ]] || fail_input "意图卡缺 write_whitelist（D6 硬边界①必填）"
[[ ${#TEST_CMDS[@]} -gt 0 ]] || fail_input "意图卡缺 test_commands（D2 客观层必填）"

# ---------- 基线解析：--baseline > loop-state.git_snapshot > HEAD ----------
BASELINE="${ARG_BASELINE:-}"
if [[ -z "$BASELINE" && -n "$LOOP_STATE" ]]; then
  BASELINE="$(yaml_scalar_file "$LOOP_STATE" git_snapshot)"
fi
[[ -n "$BASELINE" ]] || BASELINE="HEAD"
git rev-parse --verify -q "$BASELINE^{commit}" >/dev/null 2>&1 \
  || fail_input "diff 基线不是有效 git ref: $BASELINE"

# ---------- 起点快照 manifest 交叉豁免（D6 语义精确化）----------
# T5 init 时 snapshot_create 已把点火时刻全部变更候选（tracked 修改 ∪ untracked）记入 manifest；
# 这些文件的存在属起点状态，不判 agent 循环内越界。循环内新建（不在 manifest）才受白名单约束。
# 显式 --baseline 且无 --loop-state 时不豁免（无快照可依）。
PREEXIST=()
if [[ -n "$LOOP_STATE" ]]; then
  SNAP_DIR="$(yaml_scalar_file "$LOOP_STATE" snapshot_dir)"
  if [[ -n "$SNAP_DIR" && -f "$SNAP_DIR/manifest.txt" ]]; then
    read_lines PREEXIST < "$SNAP_DIR/manifest.txt"
  fi
fi

# ---------- 输出目录与排除集 ----------
OUT_DIR="${OUT_DIR:-.idd/runs/$CARD_ID}"
mkdir -p "$OUT_DIR"
EXCLUDES+=("$OUT_DIR/")

# ---------- 变更集收集（bash 3.2 兼容：空数组展开会报 unbound，须长度守卫）----------
CHANGED_TRACKED=(); CHANGED_UNTRACKED=()
read_lines CHANGED_TRACKED < <(git diff --name-only "$BASELINE" -- 2>/dev/null)
read_lines CHANGED_UNTRACKED < <(git ls-files --others --exclude-standard)
CHANGED=()
[[ ${#CHANGED_TRACKED[@]} -gt 0 ]] && CHANGED+=("${CHANGED_TRACKED[@]}")
[[ ${#CHANGED_UNTRACKED[@]} -gt 0 ]] && CHANGED+=("${CHANGED_UNTRACKED[@]}")

# ---------- 白名单匹配 ----------
# match_path <path> <entry>
match_path() {
  local f="$1" e="$2"
  if [[ "$e" == */ ]]; then
    [[ "$f" == "$e"* ]] && return 0
    return 1
  fi
  [[ "$f" == "$e" ]] && return 0
  if [[ -d "$e" && "$f" == "$e"/* ]]; then return 0; fi
  return 1
}
# path_allowed <path>：命中白名单任一条目即放行
path_allowed() {
  local f="$1" e
  for e in "${WHITELIST[@]}"; do
    [[ -z "$e" ]] && continue
    match_path "$f" "$e" && return 0
  done
  return 1
}
# path_excluded <path>
path_excluded() {
  local f="$1" e
  for e in "${EXCLUDES[@]}"; do
    [[ -z "$e" ]] && continue
    match_path "$f" "$e" && return 0
  done
  return 1
}
# path_preexist <path>：起点快照 manifest 内文件（点火前已存在，豁免越界判定）
path_preexist() {
  local f="$1" p
  for p in ${PREEXIST[@]+"${PREEXIST[@]}"}; do
    [[ "$p" == "$f" ]] && return 0
  done
  return 1
}

VIOLATIONS=()
EXCLUDED_FILES=()
EFFECTIVE_CHANGED=()
PREEXIST_EXEMPT=()
if [[ ${#CHANGED[@]} -gt 0 ]]; then
  for f in "${CHANGED[@]}"; do
    [[ -z "$f" ]] && continue
    if path_excluded "$f"; then
      EXCLUDED_FILES+=("$f")
    elif path_preexist "$f"; then
      PREEXIST_EXEMPT+=("$f")
    elif path_allowed "$f"; then
      EFFECTIVE_CHANGED+=("$f")
    else
      VIOLATIONS+=("$f")
    fi
  done
fi

WL_STATUS="pass"
[[ ${#VIOLATIONS[@]} -eq 0 ]] || WL_STATUS="fail"

# ---------- 执行验收测试命令（D2：exit code 一票否决；018 起经 cmd-guard run 通道）----------
TESTS_STATUS="pass"
TEST_RECORDS=()
CMD_AUDIT="$OUT_DIR/cmd-audit.log"
i=0
for cmd in "${TEST_CMDS[@]}"; do
  [[ -z "$cmd" ]] && continue
  i=$((i + 1))
  log "test[$i/${#TEST_CMDS[@]}]: $cmd"
  # 守卫判定记录的行数偏移，用于精确取本次判定行（守卫因入参错误退出时不误读上一条）
  log_before=0
  [[ -f "$CMD_AUDIT" ]] && log_before="$(wc -l < "$CMD_AUDIT" | tr -d ' ')"
  t0=$SECONDS
  if bash "$GUARD" run --log "$CMD_AUDIT" -- "$cmd" >/dev/null 2>&1; then
    code=0
  else
    code=$?
  fi
  dur=$((SECONDS - t0))
  verdict_line="$(sed -n "$((log_before + 1))p" "$CMD_AUDIT" 2>/dev/null)"
  rule=""
  case "$verdict_line" in
    *" rule="*) rule="${verdict_line#* rule=}"; rule="${rule%% *}" ;;
  esac
  denied="false"
  case "$verdict_line" in *" verdict=deny "*) denied="true" ;; esac
  st="pass"; [[ $code -eq 0 ]] || { st="fail"; TESTS_STATUS="fail"; }
  TEST_RECORDS+=("$cmd|$code|$dur|$st|$rule|$denied")
  log "  -> exit $code (${dur}s) $st rule=${rule:-<none>} denied=$denied"
done

# ---------- 三态汇总 ----------
VERDICT="green"
[[ "$WL_STATUS" == "pass" && "$TESTS_STATUS" == "pass" ]] || VERDICT="red"
NOW="$(date +%Y-%m-%dT%H:%M:%S%z)"

yaml_quote() { printf '"%s"' "${1//\"/\\\"}"; }

RESULT="$OUT_DIR/verify-result.yaml"
{
  echo "card_id: $(yaml_quote "$CARD_ID")"
  echo "verdict: $VERDICT"
  echo "timestamp: $(yaml_quote "$NOW")"
  echo "baseline: $(yaml_quote "$BASELINE")"
  echo "run_dir: $(yaml_quote "$OUT_DIR")"
  echo "whitelist_check:"
  echo "  status: $WL_STATUS"
  echo "  changed_files:"
  if [[ ${#EFFECTIVE_CHANGED[@]} -eq 0 ]]; then echo "    []"; else
    for f in "${EFFECTIVE_CHANGED[@]}"; do echo "    - $(yaml_quote "$f")"; done
  fi
  echo "  violations:"
  if [[ ${#VIOLATIONS[@]} -eq 0 ]]; then echo "    []"; else
    for f in "${VIOLATIONS[@]}"; do echo "    - $(yaml_quote "$f")"; done
  fi
  echo "  excluded_files:"
  if [[ ${#EXCLUDED_FILES[@]} -eq 0 ]]; then echo "    []"; else
    for f in "${EXCLUDED_FILES[@]}"; do echo "    - $(yaml_quote "$f")"; done
  fi
  echo "  preexisting_exempt:"
  if [[ ${#PREEXIST_EXEMPT[@]} -eq 0 ]]; then echo "    []"; else
    for f in "${PREEXIST_EXEMPT[@]}"; do echo "    - $(yaml_quote "$f")"; done
  fi
  echo "tests:"
  if [[ ${#TEST_RECORDS[@]} -eq 0 ]]; then echo "  []"; else
    for r in "${TEST_RECORDS[@]}"; do
      IFS='|' read -r c code dur st rule denied <<<"$r"
      echo "  - cmd: $(yaml_quote "$c")"
      echo "    exit_code: $code"
      echo "    seconds: $dur"
      echo "    status: $st"
      echo "    rule: $(yaml_quote "$rule")"
      echo "    denied: $denied"
    done
  fi
} > "$RESULT"

# ---------- 人可读摘要 ----------
log "card=$CARD_ID baseline=$BASELINE out=$RESULT"
log "whitelist: $WL_STATUS (changed=${#EFFECTIVE_CHANGED[@]} violations=${#VIOLATIONS[@]} excluded=${#EXCLUDED_FILES[@]} preexisting_exempt=${#PREEXIST_EXEMPT[@]})"
if [[ ${#VIOLATIONS[@]} -gt 0 ]]; then
  for f in "${VIOLATIONS[@]}"; do
    [[ -z "$f" ]] && continue
    log "  VIOLATION: ${f}（不在 write_whitelist，D6 硬边界①）"   # bash 3.2 下 $f 后紧跟多字节字符须用 ${f} 界定
  done
fi
log "tests: $TESTS_STATUS"
VERDICT_UPPER="$(printf '%s' "$VERDICT" | tr '[a-z]' '[A-Z]')"   # bash 3.2 无 ^^ 展开语法
log "verdict: $VERDICT_UPPER"

[[ "$VERDICT" == "green" ]] && exit 0 || exit 1
