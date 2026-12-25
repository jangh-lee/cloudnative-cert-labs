#!/usr/bin/env bash
# usage: ./reset.sh   실습 라벨 정책·예외를 지우고 Namespace kca29·kca29-exceptions를 빈 처음 상태로 다시 만듦 (클러스터·Kyverno·Helm values 유지, answer/ 유지)
set -euo pipefail
. "$(dirname "$0")/lib.sh"
mode_init "${1:-}"
require_owned_cluster
lab_reset || exit 1
echo "초기화 완료: $CLUSTER, Namespace kca29·kca29-exceptions, 실습 정책·예외 없음"
