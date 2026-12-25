#!/usr/bin/env bash
# usage: ./reset.sh   실습 정책·Pod를 지우고 Kyverno values를 chart 기본값으로(바뀐 경우만, admission controller 재시작), 빈 Namespace kca30·kca30-skip (클러스터 유지)
set -euo pipefail
. "$(dirname "$0")/lib.sh"
mode_init "${1:-}"
require_owned_cluster
lab_reset || exit 1
echo "초기화 완료: $CLUSTER, Namespace kca30·kca30-skip 비어 있음, Kyverno chart 기본 values"
