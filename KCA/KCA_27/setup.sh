#!/usr/bin/env bash
# usage: ./setup.sh   도구 점검(OS·Kyverno CLI v1.19.2) → 로컬 out/ 정리. 클러스터를 만들지 않음(kyverno test는 로컬 파일만 사용)
# 여러 번 실행해도 같은 상태(멱등). ~/.kube/config·kind 클러스터·helm 설정은 건드리지 않음.
set -euo pipefail
. "$(dirname "$0")/lib.sh"
mode_init "${1:-}"
trap 'echo "ERROR: setup 실패 (단계: ${STEP:-?}). 메시지 확인 후 ./setup.sh 재실행" >&2' ERR

STEP="도구 점검"; info "$STEP ($(uname -s))"
case "$(uname -s)" in Darwin|Linux) ;; *) die "macOS·Linux만 지원" ;; esac
kyverno_check
echo "    kyverno $kyv ($(tilde "$KYVERNO"))"

STEP="로컬 정리"; info "$STEP"
local_reset || die "로컬 out/ 정리 실패"
trap - ERR
echo
echo "준비 완료: 클러스터 없음(kyverno test는 로컬 파일만 사용)"
echo "다음: source ./env.sh"
echo "주의: Kyverno CLI는 v1.19.2만 사용(v1.20 이상은 과정 기준과 동작·출력이 다를 수 있음)"
