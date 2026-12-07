#!/usr/bin/env bash
# usage: ./reset.sh   실습 정책·과제 정책·실습 ClusterRole을 지우고 Namespace kca17을 빈 상태로 다시 만듦 (클러스터·Kyverno 유지)
set -euo pipefail
. "$(dirname "$0")/lib.sh"
mode_init "${1:-}"
require_owned_cluster
lab_reset
echo "초기화 완료: $CLUSTER, Namespace $LAB 만 있음, 실습 정책·ClusterRole 없음"
