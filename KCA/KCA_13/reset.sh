#!/usr/bin/env bash
# usage: ./reset.sh   멈춘 kyverno 프로세스·admission controller 1개를 되돌리고 실습 정책을 지운 뒤 Namespace 2개·기존 Pod(old-latest)를 처음 상태로 (클러스터·Kyverno 유지)
set -euo pipefail
. "$(dirname "$0")/lib.sh"
mode_init "${1:-}"
require_owned_cluster
lab_reset
echo "초기화 완료: $CLUSTER, Namespace kca13-dev·kca13-prod, 기존 Pod kca13-prod/old-latest만 있음, 정책 없음"
