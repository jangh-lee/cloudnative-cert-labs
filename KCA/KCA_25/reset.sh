#!/usr/bin/env bash
# usage: ./reset.sh   실습·과제 정책과 그 정책이 만든 ValidatingAdmissionPolicy를 지우고 Namespace kca25·kca25-other를 처음 상태(kca25에 Deployment web·plain)로 다시 만듦 (클러스터·Kyverno 유지)
set -euo pipefail
. "$(dirname "$0")/lib.sh"
mode_init "${1:-}"
require_owned_cluster
lab_reset || exit 1
echo "초기화 완료: $CLUSTER, Namespace kca25·kca25-other, Deployment web·plain, 실습 정책 없음"
