#!/usr/bin/env bash
# usage: ./reset.sh   로컬 out/(6단계 보고서) 삭제, 클러스터 kca26이 있으면 Namespace kca26(Pod 포함)를 빈 상태로 다시 만듦
# 과제 답안 answer/ 는 지우지 않음. 클러스터가 없으면 로컬만 초기화
set -euo pipefail
. "$(dirname "$0")/lib.sh"
mode_init "${1:-}"
local_reset || exit 1
st="$(cluster_state)" || st=""
case "$st" in
  none) echo "초기화 완료: 로컬 out/ 삭제 (클러스터 $CLUSTER 없음 또는 Docker 미실행, 10단계 전 ./setup.sh)" ;;
  owned) lab_reset || exit 1; echo "초기화 완료: 로컬 out/ 삭제, $CLUSTER 의 Namespace $LAB 만 있음(Pod 없음)" ;;
  foreign) owned || true; die "$(owner_hint)" ;;
  *) die "클러스터 상태 확인 실패" ;;
esac
