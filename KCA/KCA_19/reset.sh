#!/usr/bin/env bash
# usage: ./reset.sh   실습·과제 정책을 지우고 Namespace kca19를 빈 상태로 다시 만들고 web 저장소 서명을 지움
#                     (클러스터·Kyverno·레지스트리 이미지·app 서명·키·공개키 Secret 유지)
set -euo pipefail
. "$(dirname "$0")/lib.sh"
mode_init "${1:-}"
require_owned_cluster
lab_reset
echo "초기화 완료: $CLUSTER, Namespace $LAB 만 있음, 실습 정책 없음, kca19/web 서명 없음"
