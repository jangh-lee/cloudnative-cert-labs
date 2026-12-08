#!/usr/bin/env bash
# usage: ./reset.sh   실습 리소스·백업 파일을 지우고 시작 상태(Kyverno v1.18.2·values 3개·정책·Deployment·리포트)로 되돌림 (클러스터 유지)
set -euo pipefail
. "$(dirname "$0")/lib.sh"
mode_init "${1:-}"
require_owned_cluster
lab_reset
echo "초기화 완료: $CLUSTER, Kyverno $APP0(chart $CHART0), $NS 시작 상태"
