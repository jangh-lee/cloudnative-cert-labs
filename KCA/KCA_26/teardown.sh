#!/usr/bin/env bash
# usage: ./teardown.sh   이 실습이 만든 kind 클러스터 kca26과 전용 kubeconfig, 로컬 out/ 삭제 (~/.kca-lab/bin/kyverno·answer/ 는 유지)
set -euo pipefail
. "$(dirname "$0")/lib.sh"
mode_init "${1:-}"
local_reset || exit 1
if command -v kind >/dev/null 2>&1 && docker_ok && cluster_exists; then
  ensure_kubeconfig
  owned || die "$(owner_hint)"
  kind delete cluster --name "$CLUSTER" --kubeconfig "$KCFG"
else
  echo "클러스터 $CLUSTER 없음"
fi
rm -f "${KCFG:?}" "${IDF:?}"
echo "정리 완료"
