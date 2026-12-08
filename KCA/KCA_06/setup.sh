#!/usr/bin/env bash
# usage: ./setup.sh   도구 점검 → kind 클러스터 → 실습 Namespace (Kyverno는 설치하지 않음: 실습 4단계에서 학습자가 helm으로 설치)
# 여러 번 실행해도 같은 결과(멱등). 기존 다른 클러스터·~/.kube/config 는 건드리지 않음.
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
if cluster_exists; then
  ensure_kubeconfig
  owned || die "$(owner_hint)"
  echo "    기존 실습 클러스터 재사용"
else
  rm -f "$KCFG" "$IDF"
  kind create cluster --name "$CLUSTER" --image "$NODE_IMAGE" --kubeconfig "$KCFG" --wait 180s
  id="$(date +%s)-$$-$RANDOM"
  k -n kube-system create configmap kca-lab-owner --from-literal=lab="$LAB" --from-literal=topic="$TOPIC" \
    --from-literal=cluster="$CLUSTER" --from-literal=id="$id" >/dev/null \
    || die "소유 표식 기록 실패. 'kind delete cluster --name $CLUSTER' 후 재실행"
  printf '%s\n' "$id" > "$IDF"
fi

STEP="Kyverno 상태"; info "$STEP"
if h status kyverno -n kyverno >/dev/null 2>&1; then
  echo "    릴리스 kyverno 있음(그대로 둠). 설치 전 상태로: ./reset.sh"
else
  echo "    Kyverno 미설치 · Kyverno 관련 CRD $(k get crd -o name 2>/dev/null | grep -cE '\.(kyverno\.io|wgpolicyk8s\.io)$' || true)개 (실습 4단계에서 chart $CHART 설치)"
fi

STEP="실습 Namespace"; info "$STEP $LAB"
ns_check
k apply -f "$LAB_DIR/00-namespace.yaml" >/dev/null
trap - ERR
echo
echo "준비 완료: $CLUSTER (Kyverno는 실습 4단계에서 chart $CHART · $APP 설치)"
echo "다음: source ./env.sh"
echo "주의: Kyverno v1.20 이상은 이 실습의 ClusterPolicy를 실행하지 않음. --version 3.9.2(앱 v1.19.2)만 사용"
