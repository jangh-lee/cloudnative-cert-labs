#!/usr/bin/env bash
# usage: ./reset.sh   실습·과제 정리 정책과 실습 ClusterRole을 지우고 Namespace kca24·kca24-other를 처음 상태(과제 Deployment 5개·Deployment 삭제 집계 ClusterRole)로 다시 만듦 (클러스터·Kyverno 유지)
set -euo pipefail
. "$(dirname "$0")/lib.sh"
mode_init "${1:-}"
require_owned_cluster
lab_reset || exit 1
echo "초기화 완료: $CLUSTER, Namespace kca24·kca24-other, 과제 Deployment 5개, 정리 정책 없음"
