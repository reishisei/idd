#!/usr/bin/env bash
# IDD 评估集测试 · 016-mode-guard（TD-001~007）
# 追溯标注（T6）：每场景注释 maps: AC-n；孤儿场景禁止
# 聚合判定：全绿 exit 0；任一场景失败 exit 1（客观层一票否决，D2）
# 卡内契约：.idd/intents/016-mode-guard.md §2 R1–R8
# 夹具运行时派生（不落仓库）；仅 AC-7 需按卡面字面路径 tests/idd/mode-guard/fixtures/elsewhere/ok.md 建目录，退出时清理
set -uo pipefail

DIR="$(cd "$(dirname "$BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$DIR/../../.." && pwd)"
GUARD="$ROOT/src/meta/amf/amf-idd/scripts/mode-guard.sh"          # 被测物
IFDIR="$ROOT/.idd/intents"                    # 真实卡目录
BASE001="$IFDIR/001-card-lint.md"                # AC-7 对照组原卡
ELSE="$DIR/fixtures/elsewhere"                   # AC-7 错目录（字面路径，运行时建）
ELSECARD="$ELSE/ok.md"
TMP="$(mktemp -d)"
cleanup() { rm -rf "$TMP" "$DIR/fixtures"; }
trap cleanup EXIT

PASS=0
FAIL=0

# check_card <id> <ac> <want_exit> <want_out_lines> <want_err_lines> <card> [needle...]
# 统一从 $TMP 下执行（cwd 无关性：路径解析不得依赖当前工作目录）
check_card() {
  local id="$1" ac="$2" want="$3" wantout="$4" wanterr="$5" card="$6"
  shift 6
  local out="$TMP/${id}.out" err="$TMP/${id}.err" rc lo le n ok
  ( cd "$TMP" && bash "$GUARD" "$card" ) >"$out" 2>"$err"
  rc=$?
  lo="$(wc -l <"$out" | tr -d ' ')"
  le="$(wc -l <"$err" | tr -d ' ')"
  if [ "$rc" -ne "$want" ]; then
    echo "FAIL: $id (maps: $ac) exit=${rc} want=${want}"; sed 's/^/    /' "$err"; FAIL=$((FAIL+1)); return
  fi
  if [ "$lo" -ne "$wantout" ]; then
    echo "FAIL: $id (maps: $ac) stdout 行数=${lo} want=${wantout}"; sed 's/^/    /' "$out"; FAIL=$((FAIL+1)); return
  fi
  if [ "$le" -ne "$wanterr" ]; then
    echo "FAIL: $id (maps: $ac) stderr 行数=${le} want=${wanterr}"; sed 's/^/    /' "$err"; FAIL=$((FAIL+1)); return
  fi
  ok=1
  if [ "$#" -gt 0 ]; then
    for n in "$@"; do
      grep -Fq -- "$n" "$err" || {
        echo "FAIL: $id (maps: $ac) stderr 缺 [${n}]"; sed 's/^/    /' "$err"; ok=0; break
      }
    done
  fi
  [ "$ok" -eq 1 ] || { FAIL=$((FAIL+1)); return; }
  echo "PASS: $id (maps: $ac)"
  PASS=$((PASS+1))
}

# mk_card <目标路径>：派生一份结构合法的 IDD 卡（正文无任何 SDD 形态）
mk_card() {
  cat >"$1" <<'CARDEOF'
---
mode: idd
card_id: fixture-mode-guard
split_review: auto
budget:
  max_retry: 3
  max_minutes: 60
  max_ask: 3
write_whitelist:
  - "src/meta/amf/amf-idd/scripts/"
test_commands:
  - "bash tests/idd/mode-guard/run.sh"
---

# 意图卡 · fixture-mode-guard

## 1 · 目标（Goal）

派生夹具：仅用于 mode-guard 判定，不含任何 SDD 产物路径形态。

## 2 · 约束（Constraints）

- 运行环境：bash 3.2 兼容
- 依赖边界：零外部依赖
- 读写边界：只读夹具
- 错误输出契约：结论走 stderr，exit 0 或 1
- 凭据与越界：不读凭据，白名单内作业

## 3 · 验收标准（Acceptance Criteria）

| # | 标准 | 验收方式 | 判据来源 | 反例 |
|---|---|---|---|---|
| AC-1 | 占位断言 | test: TD-001 | 卡内：§1 | 反例：占位 |
CARDEOF
}

mk_card "$TMP/base.md"

# ==========================================================================
# TD-001 · maps: AC-1（现有真实卡逐张 exit 0，且两路 0 行 · 含自指 016）
# ==========================================================================
for c in "$IFDIR"/*.md; do
  [ -f "$c" ] || continue
  check_card "T1-$(basename "$c" .md)" AC-1 0 0 0 "$c"
done

# ==========================================================================
# TD-002 · maps: AC-2（缺 mode → exit 1，1 行含 mode / 缺失 / 路径）
# ==========================================================================
sed '/^mode:/d' "$TMP/base.md" >"$TMP/no-mode.md"
check_card T2 AC-2 1 0 1 "$TMP/no-mode.md" "mode" "缺失" "$TMP/no-mode.md"

# ==========================================================================
# TD-003 · maps: AC-3（非法枚举 → exit 1，1 行回显取值原文）
# ==========================================================================
sed 's/^mode: idd$/mode: hybrid/' "$TMP/base.md" >"$TMP/mode-invalid.md"
check_card T3 AC-3 1 0 1 "$TMP/mode-invalid.md" "mode" "hybrid"

# ==========================================================================
# TD-004 · maps: AC-4（mode: sdd → exit 1，1 行含 sdd 与 IDD 入口）
# ==========================================================================
sed 's/^mode: idd$/mode: sdd/' "$TMP/base.md" >"$TMP/mode-sdd.md"
check_card T4 AC-4 1 0 1 "$TMP/mode-sdd.md" "sdd" "IDD 入口"

# ==========================================================================
# TD-005 · maps: AC-5（正文五类形态各 1 行 → 5 行定位，行号与类名逐一对应）
# ==========================================================================
BF="$TMP/body-forms.md"
mk_card "$BF"
CUR="$(wc -l <"$BF" | tr -d ' ')"
: >"$TMP/body-expect"
# add_form <正文行> <期望类名>
add_form() {
  printf '%s\n' "$1" >>"$BF"
  CUR=$((CUR + 1))
  printf '%s\t%s\n' "$CUR" "$2" >>"$TMP/body-expect"
}
add_form '参考片段：规格根目录 specs/demo 下的内容' "规格根目录路径"
add_form '参考片段：协议目录 .specify/extensions 下的内容' "协议目录路径"
add_form '参考片段：注册表 registry.yml 的内容' "注册表文件名"
add_form '参考片段：特性状态 feature-status 的内容' "特性状态文件名"
add_form '参考片段：三件套 spec.md 的内容' "规格三件套文件名"

FAIL_BEFORE="$FAIL"
check_card T5 AC-5 1 0 5 "$BF"
# 五个 (行号, 类名) 逐一对应（stderr 恰 5 行 + 五对全中 ⇒ 无多余无串位）
# 基础断言已红时不再叠加明细，避免同一场景重复计数
if [ "$FAIL" -eq "$FAIL_BEFORE" ]; then
  while IFS="$(printf '\t')" read -r ln cls; do
    [ -n "${ln}" ] || continue
    grep -Fq -- "line ${ln}: ${cls}" "$TMP/T5.err" || {
      echo "FAIL: T5-detail (maps: AC-5) 缺 [line ${ln}: ${cls}]"
      sed 's/^/    /' "$TMP/T5.err"
      FAIL=$((FAIL + 1))
      PASS=$((PASS - 1))
      break
    }
  done <"$TMP/body-expect"
fi

# ==========================================================================
# TD-006 · maps: AC-6（frontmatter 内 1 处 → 1 行，行号为物理行号）
# ==========================================================================
# 在第 2 行（mode 行）之后插入，插入行物理行号 = 3
awk 'NR==1{print; next} NR==2{print; print "  note: registry.yml"; next} {print}' \
  "$TMP/base.md" >"$TMP/fm-form.md"
check_card T6 AC-6 1 0 1 "$TMP/fm-form.md" "line 3: 注册表文件名"

# ==========================================================================
# TD-007 · maps: AC-7（错目录拒绝；同内容置于 .idd/intents 下放行）
# ==========================================================================
mkdir -p "$ELSE"
cp "$BASE001" "$ELSECARD"
check_card T7a AC-7 1 0 1 "$ELSECARD" ".idd/intents/" "$ELSECARD"
check_card T7b AC-7 0 0 0 "$BASE001"

echo ""
echo "=========================================="
echo "STM RESULT: $PASS passed, $FAIL failed (016-mode-guard TD-001~007)"
echo "=========================================="
[ "$FAIL" -eq 0 ] || exit 1