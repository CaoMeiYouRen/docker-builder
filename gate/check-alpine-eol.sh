#!/usr/bin/env bash
# =============================================================================
# check-alpine-eol.sh — 发布门禁：Alpine 基底是否已过 EOL
#
# 背景：Alpine 3.23 的 EOL 见下方「版本→EOL 映射」（来源 https://alpinelinux.org/releases/，
#       endoflife.date 同）。到期后 Alpine 不再提供安全更新，继续发布等于把已知风险
#       带进镜像，musl 1.2.5 这条线也随之结束，必须在那之前重新评估方案
#       （见 gate/README.md「3.23 之后怎么办」），而不是静默继续发布。
#
# 本文件的版本→EOL 映射是唯一事实源；切换 ALPINE_VERSION 时必须在下面的 case 里登记，
# 未登记的版本线会直接报错，避免新版本线沿用旧日期。
#
# 用法：
#   ./gate/check-alpine-eol.sh              # 未过期 exit 0；距 EOL ≤ 阈值时 WARN；已过期 exit 1
#   ./gate/check-alpine-eol.sh --self-test  # 边界自测（不依赖真实日期）
#
# 环境变量：
#   ALPINE_VERSION       基底版本线，默认 3.23（必须是下面已登记的版本）
#   ALPINE_EOL_DATE      覆盖 EOL 日期（YYYY-MM-DD）；未登记版本必须显式提供
#   ALPINE_EOL_WARN_DAYS 提前多少天开始 WARN，默认 180
#   EOL_CHECK_TODAY      覆盖“今天”（YYYY-MM-DD），仅供自测
#
# 判定口径：按 UTC 日期（`date -u`），例如 2027-11-01 表示 UTC 当天 00:00 起阻断。
#
# 退出码：0 未过期 / 1 已过期 / 3 参数、日期格式或未登记版本
# =============================================================================
set -uo pipefail

PROG=${0##*/}
ALPINE_VERSION=${ALPINE_VERSION:-3.23}
ALPINE_EOL_WARN_DAYS=${ALPINE_EOL_WARN_DAYS:-180}
TODAY=${EOL_CHECK_TODAY:-$(date -u +%F)}

usage() {
	cat <<EOF
$PROG — 校验 Alpine 基底是否已过 EOL（按 UTC 日期判定）

用法: $PROG [--self-test]
环境变量:
  ALPINE_VERSION        基底版本线（需已登记）
  ALPINE_EOL_DATE       覆盖 EOL 日期 YYYY-MM-DD
  ALPINE_EOL_WARN_DAYS  提前告警天数，默认 180
  EOL_CHECK_TODAY       覆盖当前日期，仅供自测
EOF
}

ensure_gnu_date() {
	if ! date -u -d '1970-01-01' +%F >/dev/null 2>&1; then
		printf '%s: 需要 GNU date（Linux / WSL / Git Bash），当前环境不支持 date -d\n' "$PROG" >&2
		exit 3
	fi
}

self_test() {
	ensure_gnu_date
	local failures=0 name expected rc
	run_case() {
		name=$1
		expected=$2
		shift 2
		rc=0
		env -u ALPINE_VERSION -u ALPINE_EOL_DATE -u ALPINE_EOL_WARN_DAYS -u EOL_CHECK_TODAY \
			"$@" bash "$0" >/dev/null 2>&1 || rc=$?
		if [ "$rc" -ne "$expected" ]; then
			printf '  [FAIL] %s：期望 exit %s，实际 %s\n' "$name" "$expected" "$rc" >&2
			failures=$((failures + 1))
		else
			printf '  [ OK ] %s（exit %s）\n' "$name" "$rc"
		fi
	}
	run_case '距 EOL 181 天：通过' 0 EOL_CHECK_TODAY=2027-05-04
	run_case '距 EOL 180 天：WARN 但通过' 0 EOL_CHECK_TODAY=2027-05-05
	run_case '距 EOL 1 天：WARN 但通过' 0 EOL_CHECK_TODAY=2027-10-31
	run_case 'EOL 当天：失败' 1 EOL_CHECK_TODAY=2027-11-01
	run_case 'EOL 次日：失败' 1 EOL_CHECK_TODAY=2027-11-02
	run_case '非法日期：参数错误' 3 EOL_CHECK_TODAY=2027-02-29
	run_case '非法告警阈值：参数错误' 3 ALPINE_EOL_WARN_DAYS=abc EOL_CHECK_TODAY=2026-01-01
	run_case '超大告警阈值：参数错误' 3 ALPINE_EOL_WARN_DAYS=99999999999999999999 EOL_CHECK_TODAY=2026-01-01
	run_case '告警阈值超过上限：参数错误' 3 ALPINE_EOL_WARN_DAYS=36501 EOL_CHECK_TODAY=2026-01-01
	run_case '告警阈值等于上限：通过' 0 ALPINE_EOL_WARN_DAYS=36500 EOL_CHECK_TODAY=2026-01-01
	run_case '未登记版本且无 EOL 日期：参数错误' 3 ALPINE_VERSION=3.26
	run_case '未登记版本 + 显式 EOL 日期：通过' 0 ALPINE_VERSION=3.26 ALPINE_EOL_DATE=2030-01-01 EOL_CHECK_TODAY=2026-01-01
	if [ "$failures" -gt 0 ]; then
		printf '%s: 自测失败（%d 项）\n' "$PROG" "$failures" >&2
		return 1
	fi
	printf '%s: 自测通过\n' "$PROG"
	return 0
}

case "${1:-}" in
	-h | --help)
		usage
		exit 0
		;;
	--self-test)
		self_test
		exit $?
		;;
	'') ;;
	*)
		printf '%s: 未知参数 %s\n' "$PROG" "$1" >&2
		usage >&2
		exit 3
		;;
esac

ensure_gnu_date

case "$ALPINE_VERSION" in
	3.23) DEFAULT_ALPINE_EOL_DATE=2027-11-01 ;;
	*) DEFAULT_ALPINE_EOL_DATE='' ;;
esac

if [ -n "${ALPINE_EOL_DATE:-}" ]; then
	:
elif [ -n "$DEFAULT_ALPINE_EOL_DATE" ]; then
	ALPINE_EOL_DATE=$DEFAULT_ALPINE_EOL_DATE
else
	printf '[ERROR] Alpine %s 未登记 EOL 日期：先在 %s 的 case 里登记，或通过 ALPINE_EOL_DATE 显式提供。\n' \
		"$ALPINE_VERSION" "$PROG" >&2
	exit 3
fi

if ! [[ $ALPINE_EOL_WARN_DAYS =~ ^[0-9]{1,5}$ ]] || [ "$ALPINE_EOL_WARN_DAYS" -gt 36500 ]; then
	printf '%s: ALPINE_EOL_WARN_DAYS 需要 0..36500 的整数：%s\n' "$PROG" "$ALPINE_EOL_WARN_DAYS" >&2
	exit 3
fi

for value in "$TODAY" "$ALPINE_EOL_DATE"; do
	if ! [[ $value =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] || ! date -u -d "$value" +%F >/dev/null 2>&1; then
		printf '%s: 日期格式无效：%s（需要 YYYY-MM-DD）\n' "$PROG" "$value" >&2
		exit 3
	fi
done

if [ -n "${EOL_CHECK_TODAY:-}" ]; then
	printf '[TEST] 使用覆盖日期 %s（仅供自测）\n' "$EOL_CHECK_TODAY" >&2
fi

today_epoch=$(date -u -d "$TODAY" +%s)
eol_epoch=$(date -u -d "$ALPINE_EOL_DATE" +%s)
days_left=$(((eol_epoch - today_epoch) / 86400))

if [ "$today_epoch" -ge "$eol_epoch" ]; then
	printf '[ERROR] Alpine %s 已于 %s（UTC）EOL：不再提供安全更新，不得继续发布。\n' "$ALPINE_VERSION" "$ALPINE_EOL_DATE" >&2
	printf '        先按 gate/README.md「3.23 之后怎么办」确定替代方案，再同步调整 Dockerfile 与本门禁。\n' >&2
	exit 1
fi

if [ "$days_left" -le "$ALPINE_EOL_WARN_DAYS" ]; then
	printf '[WARN] Alpine %s 距 EOL（%s UTC）仅剩 %d 天：开始评估替代方案，见 gate/README.md。\n' \
		"$ALPINE_VERSION" "$ALPINE_EOL_DATE" "$days_left"
	exit 0
fi

printf '[INFO] Alpine %s EOL %s（UTC），今天 %s（UTC），剩余 %d 天（来源：https://alpinelinux.org/releases/）\n' \
	"$ALPINE_VERSION" "$ALPINE_EOL_DATE" "$TODAY" "$days_left"
