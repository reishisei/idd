#!/usr/bin/env bash
# IDD 评估集测试 · 015-volume-check（TD-001~007）
# 追溯标注（T6）：每场景注释 maps: AC-n；孤儿场景禁止
# 聚合判定：全绿 exit 0；任一场景失败 exit 1（客观层一票否决，D2）
# 卡内契约：.idd/intents/015-volume-check.md §2（判定约定 / 输出行格式 / 退出码）
set -uo pipefail

DIR="$(cd "$(dirname "$BASH_SOURCE[0]")" && pwd)"
ROOT="$(cd "$DIR/../../.." && pwd)"
VC="$ROOT/src/meta/amf/amf-idd/scripts/volume-check.sh"           # 被测物
IFDIR="$ROOT/.idd/intents"                    # 真实卡目录
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

PASS=0
FAIL=0

# check_vc <id> <ac> <want_exit> <want_split:yes|no> <card> [needle...]
# needle 对 stdout 做字面匹配；统一在 $TMP 下执行（cwd 无关）
check_vc() {
  local id="$1" ac="$2" want="$3" split="$4" card="$5"
  shift 5
  local out="$TMP/${id}.out" err="$TMP/${id}.err" rc n ok
  ( cd "$TMP" && bash "$VC" "$card" ) >"$out" 2>"$err"
  rc=$?
  if [ "$rc" -ne "$want" ]; then
    echo "FAIL: $id (maps: $ac) exit=${rc} want=${want}"; sed 's/^/    /' "$out"; sed 's/^/    /' "$err"; FAIL=$((FAIL + 1)); return
  fi
  if [ "$split" = "no" ] && grep -Fq "SPLIT-SUGGEST" "$out"; then
    echo "FAIL: $id (maps: $ac) 不应出现 SPLIT-SUGGEST"; sed 's/^/    /' "$out"; FAIL=$((FAIL + 1)); return
  fi
  ok=1
  if [ "$#" -gt 0 ]; then
    for n in "$@"; do
      grep -Fqx -- "$n" "$out" || {
        echo "FAIL: $id (maps: $ac) stdout 缺整行 [${n}]"; sed 's/^/    /' "$out"; ok=0; break
      }
    done
  fi
  [ "$ok" -eq 1 ] || { FAIL=$((FAIL + 1)); return; }
  echo "PASS: $id (maps: $ac)"
  PASS=$((PASS + 1))
}

# mk_card <目标路径> <AC 条数>：派生结构合法的卡（白名单仅 IDD 域）
mk_card() {
  local p="$1" n="$2" i
  {
    printf '%s\n' \
      '---' 'mode: idd' 'card_id: fixture-volume' 'split_review: auto' 'depends_on: []' \
      'budget:' '  max_retry: 3' '  max_minutes: 60' '  max_ask: 3' \
      'write_whitelist:' '  - "src/meta/amf/amf-idd/scripts/x.sh"' \
      'test_commands:' '  - "bash tests/idd/volume-check/run.sh"' '---' '' \
      '# 意图卡 · fixture-volume' '' \
      '## 1 · 目标（Goal）' '' '派生夹具。' '' \
      '## 2 · 约束（Constraints）' '' \
      '- 运行环境：bash 3.2 兼容' '- 依赖边界：零外部依赖' '- 读写边界：只读夹具' \
      '- 错误输出契约：判定走 stdout，入参错误走 stderr' '- 凭据与越界：不读凭据' '' \
      '## 3 · 验收标准（Acceptance Criteria）' '' \
      '| # | 标准 | 验收方式 | 判据来源 | 反例 |' '|---|---|---|---|---|'
    i=1
    while [ "$i" -le "$n" ]; do
      printf '| AC-%s | 占位 | test: TD-001 | 卡内 | 反例：占位 |\n' "$i"
      i=$((i + 1))
    done
  } >"$p"
}

# ==========================================================================
# TD-001 · maps: AC-1（5 张真实卡 exit 0 且无 SPLIT-SUGGEST）
# ==========================================================================
for c in 001-card-lint 010-fault-yellow 011-fault-return 012-fault-dashed 013-log-check; do
  check_vc "T1-${c}" AC-1 0 no "$IFDIR/${c}.md"
done

# ==========================================================================
# TD-002 · maps: AC-2（8 条 AC → exit 3，ac-count 行）
# ==========================================================================
mk_card "$TMP/ac8.md" 8
check_vc T2 AC-2 3 yes "$TMP/ac8.md" "SPLIT-SUGGEST: ac-count total=8 limit=7"

# ==========================================================================
# TD-003 · maps: AC-3（IDD 域与外域并存 → exit 3，回显两侧取值）
# ==========================================================================
mk_card "$TMP/cross-domain.md" 3
awk '{ print } /^  - "src\/meta\/amf\/amf-idd\/scripts\/x.sh"$/ { print "  - \"src/factory/x.sh\"" }' \
  "$TMP/cross-domain.md" >"$TMP/cross-domain.tmp"
mv "$TMP/cross-domain.tmp" "$TMP/cross-domain.md"
check_vc T3 AC-3 3 yes "$TMP/cross-domain.md" \
  "SPLIT-SUGGEST: cross-domain idd=src/meta/amf/amf-idd/scripts/x.sh external=src/factory/x.sh"

# ==========================================================================
# TD-004 · maps: AC-4（declared 90 > max 60 → exit 3，duration 行）
# ==========================================================================
mk_card "$TMP/duration-over.md" 3
awk '{ print } /^  max_ask: 3$/ { print "  # declared_minutes: 90" }' \
  "$TMP/duration-over.md" >"$TMP/duration-over.tmp"
mv "$TMP/duration-over.tmp" "$TMP/duration-over.md"
check_vc T4 AC-4 3 yes "$TMP/duration-over.md" "SPLIT-SUGGEST: duration declared=90 budget=60"

# ==========================================================================
# TD-005 · maps: AC-5（三个边界：恰 7 条 / 声明等于预算 / 仅 IDD 域 → 均放行）
# ==========================================================================
mk_card "$TMP/ac7.md" 7
check_vc T5a AC-5 0 no "$TMP/ac7.md"

mk_card "$TMP/duration-equal.md" 3
awk '{ print } /^  max_ask: 3$/ { print "  # declared_minutes: 60" }' \
  "$TMP/duration-equal.md" >"$TMP/duration-equal.tmp"
mv "$TMP/duration-equal.tmp" "$TMP/duration-equal.md"
check_vc T5b AC-5 0 no "$TMP/duration-equal.md"

mk_card "$TMP/idd-only.md" 3
awk '{ print } /^  - "src\/meta\/amf\/amf-idd\/scripts\/x.sh"$/ { print "  - \"tests/idd/volume-check/x.sh\"" }' \
  "$TMP/idd-only.md" >"$TMP/idd-only.tmp"
mv "$TMP/idd-only.tmp" "$TMP/idd-only.md"
check_vc T5c AC-5 0 no "$TMP/idd-only.md"

# ==========================================================================
# TD-006 · maps: AC-6（depends_on 非空 → exit 0 + SERIAL-HINT，无方括号字面）
# ==========================================================================
mk_card "$TMP/with-depends.md" 3
sed 's/^depends_on: \[\]$/depends_on: [013-log-check]/' "$TMP/with-depends.md" >"$TMP/with-depends.tmp"
mv "$TMP/with-depends.tmp" "$TMP/with-depends.md"
check_vc T6 AC-6 0 no "$TMP/with-depends.md" "SERIAL-HINT: depends_on=013-log-check"

# ==========================================================================
# TD-007 · maps: AC-7（三种入参错误均 exit 2 且中文 stderr 命中对应关键词）
# ==========================================================================
mk_card "$TMP/no-frontmatter.md" 3
sed '1s/^-*$/mode: idd/' "$TMP/no-frontmatter.md" >"$TMP/no-frontmatter.tmp"
mv "$TMP/no-frontmatter.tmp" "$TMP/no-frontmatter.md"

check_arg() { # id 描述关键词 命令模式（无参 / 路径 / 卡）
  local id="$1" needle="$2" kind="$3" card="$4" rc err
  err="$TMP/${id}.err"
  case "$kind" in
    noarg) ( cd "$TMP" && bash "$VC" ) >"$TMP/${id}.out" 2>"$err" ;;
    *)     ( cd "$TMP" && bash "$VC" "$card" ) >"$TMP/${id}.out" 2>"$err" ;;
  esac
  rc=$?
  if [ "$rc" -ne 2 ]; then
    echo "FAIL: $id (maps: AC-7) exit=${rc} want=2"; sed 's/^/    /' "$err"; FAIL=$((FAIL + 1)); return
  fi
  if [ -s "$TMP/${id}.out" ]; then
    echo "FAIL: $id (maps: AC-7) 错误不应写 stdout"; sed 's/^/    /' "$TMP/${id}.out"; FAIL=$((FAIL + 1)); return
  fi
  if ! grep -Fq -- "$needle" "$err"; then
    echo "FAIL: $id (maps: AC-7) stderr 缺 [${needle}]"; sed 's/^/    /' "$err"; FAIL=$((FAIL + 1)); return
  fi
  echo "PASS: $id (maps: AC-7)"
  PASS=$((PASS + 1))
}
check_arg T7a "用法" noarg ""
check_arg T7b "$TMP/not-exist.md" card "$TMP/not-exist.md"
check_arg T7c "frontmatter" card "$TMP/no-frontmatter.md"

echo ""
echo "=========================================="
echo "STM RESULT: $PASS passed, $FAIL failed (015-volume-check TD-001~007)"
echo "=========================================="
[ "$FAIL" -eq 0 ] || exit 1