#!/usr/bin/env bash
# usage: ./reset.sh   실습·과제 정책과 집계 ClusterRole을 지우고 Namespace kca21(Pod·ConfigMap·Secret 포함)을 처음 상태(과제 ConfigMap kca21-limits만)로 다시 만듦 (클러스터·Kyverno·레지스트리 유지)
set -euo pipefail
. "$(dirname "$0")/lib.sh"
mode_init "${1:-}"
require_owned_cluster
lab_reset || exit 1
echo "초기화 완료: $CLUSTER, Namespace $LAB + ConfigMap kca21-limits(maxPods 2), 실습 정책 없음"
