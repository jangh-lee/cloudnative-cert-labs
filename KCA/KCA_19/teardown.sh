#!/usr/bin/env bash
# usage: ./teardown.sh   이 실습이 만든 kind 클러스터·레지스트리 컨테이너(kca19-registry)·호스트 실습 태그·실습 키 쌍·전용 kubeconfig 삭제
set -euo pipefail
. "$(dirname "$0")/lib.sh"
require_docker
mode_init "${1:-}"
if cluster_exists; then
  ensure_kubeconfig
  owned || die "$(owner_hint)"
  registry_down || exit 1
  kind delete cluster --name "$CLUSTER" --kubeconfig "$KCFG"
else
  echo "클러스터 $CLUSTER 없음"
  registry_down || exit 1
fi
local_tags_down || exit 1
[ "$(reg_state)" = none ] && echo "레지스트리 $REG_NAME 없음"
[ ! -L "$KEY_DIR" ] || die "$KEY_DIR 가 심볼릭 링크, 삭제하지 않음"
rm -rf "${KEY_DIR:?}"
rm -f "$KCFG" "$IDF"
echo "정리 완료"
