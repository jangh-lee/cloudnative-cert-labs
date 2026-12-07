#!/usr/bin/env bash
# usage: ./reset.sh   reports controller를 1개로 되돌리고 실습 정책을 지운 뒤 Namespace kca14·기존 Pod(old-nolabel·sys-agent)를 처음 상태로 (클러스터·Kyverno 유지)
set -euo pipefail
. "$(dirname "$0")/lib.sh"
mode_init "${1:-}"
require_owned_cluster
lab_reset
echo "초기화 완료: $CLUSTER, Namespace kca14, 기존 Pod old-nolabel·sys-agent만 있음, 정책 없음"
