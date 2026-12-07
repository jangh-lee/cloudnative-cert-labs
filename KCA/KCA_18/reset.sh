#!/usr/bin/env bash
# usage: ./reset.sh   실습·과제 정책, 정책이 만든 ConfigMap·Secret(전 Namespace), 실습 ClusterRole, 실습 Namespace를 지우고 시작 상태를 다시 만듦 (클러스터·Kyverno 유지)
set -euo pipefail
. "$(dirname "$0")/lib.sh"
mode_init "${1:-}"
require_owned_cluster
lab_reset
echo "초기화 완료: $CLUSTER, Namespace kca18-src·kca18-old·kca18-plain 만 있음, 정책·ClusterRole 없음"
