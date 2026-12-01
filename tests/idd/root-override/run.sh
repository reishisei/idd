#!/usr/bin/env bash
# 023-root-override · 执行根显式覆盖机检套件（IDD_PROJECT_ROOT 环境变量 / verify-objective.sh --root 参数）
# 聚合判定：全绿 exit 0；任一场景失败 exit 1（客观层一票否决，D2）。
# 场景 → 评估集映射（eval-set 023-root-override）：
#   S1-S3  maps: AC-2（TD-007：环境变量覆盖生效，三入口锚定夹具仓 R）
#   S4-S5  maps: AC-3（TD-008：--root 参数优先于环境变量）
#   S6-S10 maps: AC-4（TD-009：无效显式根 exit 2 + 空值视为未提供）
# 夹具仓 R 于 mktemp 临时目录内动态构造（git init + 1 次 commit），对引擎仓只读；
# RED 阶段实现缺失时 loop-state 可能误写引擎仓 .idd/runs/023-fx*（夹具名专属），EXIT 时清理。
set -u

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ENGINE_ROOT="$(git -C "$SCRIPT_DIR" rev-parse --show-toplevel)"
PASS=0; FAIL=0

# ---------- 夹具仓 R ----------
TMPD="$(mktemp -d)"
R="$TMPD/repo"
BAD="$TMPD/no-such-root"
cleanup() {
  rm -rf "$TMPD"
  rm -rf "$ENGINE_ROOT/.idd/runs/023-fx" "$ENGINE_ROOT/.idd/runs/023-fx-b"
}
trap cleanup EXIT

mkdir -p "$R/.idd/intents" "$R/tests"
git -C "$R" -c init.defaultBranch=main init -q
{
  printf '%s\n' '---'
  printf '%s\n' 'mode: idd'
  printf '%s\n' 'card_id: 023-fx'
  printf '%s\n' 'split_review: ask'
  printf '%s\n' 'write_whitelist:'
  printf '%s\n' '  - ".idd/"'
  printf '%s\n' '  - "tests/"'
  printf '%s\n' 'test_commands:'
  printf '%s\n' '  - "bash tests/probe.sh"'
  printf '%s\n' '---'
  printf '%s\n' '# 023-fx 夹具卡（root-override 套件私有）'
} > "$R/.idd/intents/023-fx.md"
printf '%s\n' '#!/usr/bin/env bash' 'pwd > "$(dirname "$0")/probe-out.txt"' > "$R/tests/probe.sh"
git -C "$R" add -A
git -C "$R" -c user.name=fx -c user.email=fx@idd.local commit -q -m init
R_HEAD="$(git -C "$R" rev-parse HEAD)"
cd "$ENGINE_ROOT"   # 全部场景以引擎仓为 cwd（覆盖生效与否的分水岭）

# ---------- 断言助手（bash 3.2 兼容）----------
run() { # $1=场景命令串（bash -c 执行）→ RC/OUT/ERR
  RC=0
  OUT="$(bash -c "$1" 2>"$TMPD/err.txt")" || RC=$?
  ERR="$(cat "$TMPD/err.txt")"
}
pass() { echo "PASS: $1"; PASS=$((PASS + 1)); }
fail() { echo "FAIL: $1 $2"; FAIL=$((FAIL + 1)); }
ck_rc()  { [ "$RC" -eq "$2" ] && pass "$1" || fail "$1" "exit=$RC want=$2"; }
ck_out() { case "$OUT" in *"$2"*) pass "$1" ;; *) fail "$1" "stdout 缺: $2" ;; esac; }
ck_err() { case "$ERR" in *"$2"*) pass "$1" ;; *) fail "$1" "stderr 缺: $2" ;; esac; }
ck_file() { [ -f "$2" ] && pass "$1" || fail "$1" "文件缺失: $2"; }
ck_file_is() { # 路径 期望内容（整串相等）
  if [ -f "$2" ] && [ "$(cat "$2")" = "$3" ]; then pass "$1"; else fail "$1" "内容不符: $(cat "$2" 2>/dev/null)"; fi
}
ck_snapshot() { # git_snapshot 字段 == R 的 HEAD sha
  if [ -f "$2" ] && grep -q "^git_snapshot: $3\$" "$2"; then pass "$1"; else fail "$1" "快照不符: $(grep '^git_snapshot:' "$2" 2>/dev/null)"; fi
}

SKILL="src/meta/amf/amf-idd/scripts"

# ---------- TD-007 · maps: AC-2（环境变量覆盖生效）----------

# S1 · idd.sh：夹具卡在 R 下被解析（EXISTS 分支证明 INTENTS 锚定 R）
run "IDD_PROJECT_ROOT=\"$R\" bash $SKILL/idd.sh --new 023-fx"
ck_rc  "S1-exit (AC-2)" 0
ck_out "S1-exists (AC-2)" "STATUS: EXISTS"
ck_out "S1-path (AC-2)" ".idd/intents/023-fx.md"

# S2 · loop-state.sh：无 --run-dir 时状态文件落 R/.idd/runs，起点快照 = R 的 HEAD（从引擎 cwd 调用）
run "IDD_PROJECT_ROOT=\"$R\" bash $SKILL/loop-state.sh init --intent \"$R/.idd/intents/023-fx.md\""
ck_rc "S2-exit (AC-2)" 0
ck_file "S2-state (AC-2)" "$R/.idd/runs/023-fx/loop-state.yaml"
ck_snapshot "S2-snap (AC-2)" "$R/.idd/runs/023-fx/loop-state.yaml" "$R_HEAD"

# S3 · verify-objective.sh：测试命令 cwd 锚定 R（probe 记录 pwd），基线/变更集在 R 内取
run "IDD_PROJECT_ROOT=\"$R\" bash $SKILL/verify-objective.sh --intent \"$R/.idd/intents/023-fx.md\" --out \"$R/.idd/runs/023-fx\""
ck_rc "S3-exit (AC-2)" 0
ck_file_is "S3-cwd (AC-2)" "$R/tests/probe-out.txt" "$R"

# ---------- TD-008 · maps: AC-3（--root 参数优先于环境变量）----------

# S4 · 无 env、--root R：生效同 env（probe 重写，内容为 R）
run "bash $SKILL/verify-objective.sh --root \"$R\" --intent \"$R/.idd/intents/023-fx.md\" --out \"$R/.idd/runs/023-fx-b\""
ck_rc "S4-exit (AC-3)" 0
ck_file_is "S4-cwd (AC-3)" "$R/tests/probe-out.txt" "$R"

# S5 · 坏 env + --root R：param 短路 env 坏值，不 exit 2
run "IDD_PROJECT_ROOT=\"$R/../no-such-root\" bash $SKILL/verify-objective.sh --root \"$R\" --intent \"$R/.idd/intents/023-fx.md\" --out \"$R/.idd/runs/023-fx-b\""
ck_rc "S5-exit (AC-3)" 0
ck_file_is "S5-cwd (AC-3)" "$R/tests/probe-out.txt" "$R"

# ---------- TD-009 · maps: AC-4（无效显式根即拒 + 空值视为未提供）----------

# S6 · idd.sh：坏根 → exit 2 且 stderr 点名路径原文（而非 DRAFT exit 0）
run "IDD_PROJECT_ROOT=\"$BAD\" bash $SKILL/idd.sh --new t-x"
ck_rc  "S6-exit (AC-4)" 2
ck_err "S6-err (AC-4)" "$BAD"

# S7 · idd-next.sh：坏根 → exit 2 且 stderr 含路径原文（而非 BLOCKED exit 1）
run "IDD_PROJECT_ROOT=\"$BAD\" bash $SKILL/idd-next.sh t-x"
ck_rc  "S7-exit (AC-4)" 2
ck_err "S7-err (AC-4)" "$BAD"

# S8 · loop-state.sh：坏根 → exit 2 且 stderr 含路径原文（而非「状态文件不存在」）
run "IDD_PROJECT_ROOT=\"$BAD\" bash $SKILL/loop-state.sh show --run-dir \"$TMPD/any\""
ck_rc  "S8-exit (AC-4)" 2
ck_err "S8-err (AC-4)" "$BAD"

# S9 · verify-objective.sh：坏根 → exit 2 且 stderr 含路径原文（先于意图卡解析）
run "IDD_PROJECT_ROOT=\"$BAD\" bash $SKILL/verify-objective.sh --intent .idd/intents/001-card-lint.md --out \"$TMPD/out9\""
ck_rc  "S9-exit (AC-4)" 2
ck_err "S9-err (AC-4)" "$BAD"

# S10 · 空串 = 未提供：默认 git 顶层兜底，DRAFT 正常（回归子场景，起点绿）
run "IDD_PROJECT_ROOT= bash $SKILL/idd.sh --new t-x2"
ck_rc  "S10-exit (AC-4)" 0
ck_out "S10-draft (AC-4)" "STATUS: DRAFT"

echo "suite: root-override pass=$PASS fail=$FAIL (TD-007→AC-2 / TD-008→AC-3 / TD-009→AC-4)"
[ "$FAIL" -eq 0 ] || exit 1
