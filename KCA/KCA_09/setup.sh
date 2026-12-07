#!/usr/bin/env bash
# usage: ./setup.sh   도구 점검 → kind 클러스터 → Kyverno v1.18.2(chart 3.8.2, 시작 버전·values 3개) → webhook 대기 → 정책·Deployment·리포트
# 여러 번 실행해도 같은 시작 상태(이미 시작 상태면 Kyverno는 그대로, 업그레이드 뒤면 3.8.2로 되돌림). 기존 다른 클러스터·~/.kube/config 는 건드리지 않음.
set -euo pipefail
. "$(dirname "$0")/lib.sh"
mode_init "${1:-}"
trap 'echo "ERROR: setup 실패 (단계: ${STEP:-?}). 메시지 확인 후 ./setup.sh 재실행" >&2' ERR

STEP="도구 점검"; info "$STEP ($(uname -s))"
case "$(uname -s)" in Darwin|Linux) ;; *) die "macOS·Linux만 지원" ;; esac
for t in docker kind helm; do command -v "$t" >/dev/null 2>&1 || die "$t 없음. 설치 후 재실행"; done
docker info >/dev/null 2>&1 || die "Docker daemon 응답 없음. Docker Desktop/서비스 시작 후 재실행"
kv="$(kind version | awk '{print $2}')"
[ "$kv" = "$WANT_KIND" ] || warn "kind $kv (검증 버전 $WANT_KIND)"
kubectl_check
hv="$(helm version --template '{{.Version}}' 2>/dev/null)"
ver_ge "${hv#v}" 3.14 || die "helm $hv, 3.14 이상 필요"
echo "    kind $kv · kubectl $kcv ($(tilde "$KUBECTL")) · helm $hv · docker $(docker version --format '{{.Server.Version}}')"
mem="$(docker info --format '{{.MemTotal}}')"
[ "$mem" -ge 4000000000 ] || warn "Docker 메모리 $((mem/1048576))MiB, 4GiB 이상 권장"
others="$(kind get clusters 2>/dev/null | grep -vx "$CLUSTER" | tr '\n' ' ' || true)"
[ -z "$others" ] || warn "실행 중인 다른 kind 클러스터: $others(메모리 부족 시 kind 기동 실패 가능, 이 스크립트는 건드리지 않음)"

STEP="inotify 점검"; info "$STEP"
docker image inspect "$NODE_IMAGE" >/dev/null 2>&1 || docker pull -q "$NODE_IMAGE" >/dev/null
ino="$(docker run --rm --entrypoint cat "$NODE_IMAGE" /proc/sys/fs/inotify/max_user_instances 2>&1)" \
  || die "inotify 값 확인 실패(docker run): $ino"
case "$ino" in ''|*[!0-9]*) die "inotify 값을 읽지 못함: $ino" ;; esac
if [ "$ino" -lt 512 ] && [ "${KCA_SKIP_INOTIFY:-0}" != 1 ]; then
  echo "    fs.inotify.max_user_instances=$ino (512 미만: kubelet 'too many open files'로 kind 기동 실패 가능)" >&2
  if [ "$(uname -s)" = Darwin ]; then
    echo "    해결(Docker VM, 재시작 시 원복): docker run --rm --privileged --pid=host alpine:3.20 sysctl -w fs.inotify.max_user_instances=512" >&2
  else
    echo "    해결: sudo sysctl -w fs.inotify.max_user_instances=512 (영구: /etc/sysctl.d/에 기록)" >&2
  fi
  die "inotify 한도 부족. 해결 후 재실행 (무시하려면 KCA_SKIP_INOTIFY=1)"
fi
echo "    max_user_instances=$ino"

STEP="kind 클러스터"; info "$STEP $CLUSTER"
state_dir_ok
reuse=0
if cluster_exists; then
  ensure_kubeconfig
  owned || die "$(owner_hint)"
  echo "    기존 실습 클러스터 재사용"
  reuse=1
else
  rm -f "${KCFG:?}" "${IDF:?}"
  kind create cluster --name "$CLUSTER" --image "$NODE_IMAGE" --kubeconfig "$KCFG" --wait 180s
  id="$(date +%s)-$$-$RANDOM"
  k -n kube-system create configmap kca-lab-owner --from-literal=lab="$LAB" --from-literal=topic="$TOPIC" \
    --from-literal=cluster="$CLUSTER" --from-literal=id="$id" >/dev/null \
    || die "소유 표식 기록 실패. 'kind delete cluster --name $CLUSTER' 후 재실행"
  printf '%s\n' "$id" > "$IDF"
fi

if [ "$reuse" = 1 ]; then
  STEP="실습 리소스 정리"; info "$STEP"
  lab_clean || die "실습 리소스 정리 실패(위 메시지 확인)"
fi

STEP="Kyverno $APP0 설치"; info "$STEP (chart $CHART0, 시작 버전)"
# --repo 직접 지정: 사용자 helm repo 설정 미변경. --reset-values + --set 3개: 재실행 때도 같은 시작 values
kyverno_start || die "Kyverno 시작 버전 설치 실패"

STEP="정책 webhook 대기"; info "$STEP"
wait_policy_webhook || die "정책 webhook 대기 실패"

STEP="실습 리소스"; info "$STEP $NS (ClusterPolicy kca09-require-team · Deployment web · PolicyReport)"
lab_start || die "실습 리소스 준비 실패"
trap - ERR
echo
echo "준비 완료: $CLUSTER (Kyverno $APP0, 실습에서 $APP 로 업그레이드)"
echo "다음: source ./env.sh"
echo "주의: v1.20 이상(chart 3.10.0 이상)으로 올리지 않음. v1.20 이상은 이 실습의 ClusterPolicy를 실행하지 않음, 목표는 $APP(chart $CHART)"
