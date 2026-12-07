#!/usr/bin/env bash
# usage: ./teardown.sh   로컬 out/ 삭제. 이 실습은 클러스터·kubeconfig를 만들지 않음(~/.kca-lab/bin/kyverno·answer/ 는 유지)
set -euo pipefail
. "$(dirname "$0")/lib.sh"
mode_init "${1:-}"
local_reset || exit 1
echo "정리 완료: 로컬 out/ 삭제 (클러스터 없음)"
