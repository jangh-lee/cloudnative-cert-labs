#!/usr/bin/env bash
# usage: ./reset.sh   로컬 테스트 폴더 out/ 삭제(0·8·9단계에서 만든 폴더). 과제 답안 answer/ 는 지우지 않음
set -euo pipefail
. "$(dirname "$0")/lib.sh"
mode_init "${1:-}"
local_reset || exit 1
echo "초기화 완료: 로컬 out/ 삭제"
