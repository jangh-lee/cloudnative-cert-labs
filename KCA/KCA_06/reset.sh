#!/usr/bin/env bash
# usage: ./reset.sh   Kyverno 릴리스·CRD·실습 리소스를 지우고 설치 전 상태(빈 Namespace kca06)로 되돌림 (클러스터 유지)
set -euo pipefail
. "$(dirname "$0")/lib.sh"
mode_init "${1:-}"
require_owned_cluster
lab_reset
echo "초기화 완료: $CLUSTER, Kyverno 미설치, Namespace $LAB 비어 있음"
