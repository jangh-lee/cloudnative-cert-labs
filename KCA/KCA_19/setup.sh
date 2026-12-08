#!/usr/bin/env bash
# usage: ./setup.sh   도구 점검 → kind 클러스터 → 내부 레지스트리(매번 비우고 다시) → Kyverno(HTTP 레지스트리 허용) → webhook 대기
#                     → 키 쌍 새로 생성·이미지 6개 push·app 서명·공개키 Secret → 실습 Namespace kca19(정책·Pod 없음)
# 여러 번 실행해도 같은 상태(멱등, 키·digest는 실행마다 새 값). 기존 다른 클러스터·~/.kube/config 는 건드리지 않음.
set -euo pipefail
. "$(dirname "$0")/lib.sh"
mode_init "${1:-}"
trap 'echo "ERROR: setup 실패 (단계: ${STEP:-?}). 메시지 확인 후 ./setup.sh 재실행" >&2' ERR

STEP="도구 점검"; info "$STEP ($(uname -s))"
case "$(uname -s)" in Darwin|Linux) ;; *) die "macOS·Linux만 지원" ;; esac
for t in docker kind helm curl; do command -v "$t" >/dev/null 2>&1 || die "$t 없음. 설치 후 재실행"; done
docker info >/dev/null 2>&1 || die "Docker daemon 응답 없음. Docker Desktop/서비스 시작 후 재실행"
kv="$(kind version | awk '{print $2}')"
[ "$kv" = "$WANT_KIND" ] || warn "kind $kv (검증 버전 $WANT_KIND)"
kubectl_check
cosign_check
hv="$(helm version --template '{{.Version}}' 2>/dev/null)"
ver_ge "${hv#v}" 3.14 || die "helm $hv, 3.14 이상 필요"
echo "    kind $kv · kubectl $kcv ($(tilde "$KUBECTL")) · cosign $cov ($(tilde "$COSIGN")) · helm $hv · docker $(docker version --format '{{.Server.Version}}')"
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

STEP="내부 레지스트리"; info "$STEP $REG_NAME (호스트 $REG_HOST, 클러스터 $REG_IN)"
# 매번 비운 상태로 다시 만듦: 이전 서명·tag가 남지 않음
registry_down || die "레지스트리 정리 실패"
local_tags_down || die "호스트 실습 태그 정리 실패"
registry_up || die "레지스트리 준비 실패"
echo "    $REG_NAME → kind 네트워크, 노드 /etc/containerd/certs.d/$REG_IN/hosts.toml → http://$REG_IN"

STEP="Kyverno $APP 설치"; info "$STEP (chart $CHART, features.registryClient.allowInsecure=true)"
# --repo 직접 지정: 사용자 helm repo 설정 미변경
# allowInsecure: HTTP 레지스트리 kca19-registry:5000 접속(컨테이너 플래그 --allowInsecureRegistry=true)
# 부하로 API 서버가 일시 재시작하면 helm이 forbidden·EOF로 실패할 수 있음: 30초 뒤 최대 2회 재시도(멱등)
for try in 1 2 3; do
  if hout="$(h upgrade --install kyverno kyverno --repo https://kyverno.github.io/kyverno/ \
      -n kyverno --create-namespace --version "$CHART" --set features.registryClient.allowInsecure=true \
      --wait --timeout 10m 2>&1)"; then break; fi
  [ "$try" -lt 3 ] || die "helm 설치 실패: $(printf '%s' "$hout" | tail -1)"
  warn "helm 설치 재시도 $try/2 (API 서버 응답 대기 30초): $(printf '%s' "$hout" | tail -1 | cut -c1-160)"
  sleep 30
done
img="$(k -n kyverno get deploy kyverno-admission-controller -o jsonpath='{.spec.template.spec.containers[0].image}')"
case "$img" in *":$APP") echo "    $img" ;; *) die "Kyverno 이미지 $img, 기대 $APP" ;; esac
k -n kyverno get deploy kyverno-admission-controller -o jsonpath='{range .spec.template.spec.containers[0].args[*]}{@}{"\n"}{end}' \
  | grep -qx -- '--allowInsecureRegistry=true' || die "admission controller에 --allowInsecureRegistry=true 없음"
echo "    --allowInsecureRegistry=true"

STEP="정책 webhook 대기"; info "$STEP"
# 서버 dry-run 전용 정책(저장 안 함): Kyverno 정책 webhook이 응답하면 성공
probe_policy() { printf '%s\n' 'apiVersion: kyverno.io/v1' 'kind: ClusterPolicy' 'metadata:' '  name: kca19-probe' 'spec:' '  rules:' \
  '    - name: probe' '      match:' '        any:' '          - resources:' '              kinds: ["ConfigMap"]' \
  '      validate:' '        failureAction: Audit' '        message: probe' '        pattern:' '          metadata:' '            name: "?*"'; }
# 전체 120초 마감(SECONDS 기준): 요청마다 남은 시간(1초 이상) 안에서 최대 10초, 남은 시간 3초 이하면 중단
okp=0; last=""; end=$((SECONDS+120))
while :; do
  rt=$((end-SECONDS)); [ "$rt" -ge 1 ] || break; [ "$rt" -le 10 ] || rt=10
  # 정책 검증 webhook 구성이 등록된 뒤의 서버 dry-run 성공만 인정
  if last="$(k get validatingwebhookconfiguration kyverno-policy-validating-webhook-cfg -o name --request-timeout=${rt}s 2>&1)" \
     && last="$(probe_policy | k apply --dry-run=server --request-timeout=${rt}s -f - 2>&1)"; then okp=1; break; fi
  [ $((end-SECONDS)) -gt 3 ] || break
  sleep 3
done
[ "$okp" = 1 ] || die "정책 webhook 120초 내 응답 없음. 마지막 오류: $last
  확인: source ./env.sh && kubectl -n kyverno get pods"

STEP="키·이미지·서명"; info "$STEP"
lab_images || die "이미지·서명 준비 실패"
echo "    키 쌍 $(tilde "$KEY_DIR")/cosign.key·cosign.pub (새로 생성, 비밀키는 이 폴더에만)"
echo "    push: $LAB_IMAGES"
echo "    서명: kca19/app:signed (실습 키), kca19/app:other (일회용 키, 삭제함)"
echo "    공개키 Secret: kyverno/$KEY_SECRET (cosign.pub)"

STEP="실습 Namespace"; info "$STEP $LAB"
ns_check
lab_reset || die "실습 Namespace 준비 실패"
trap - ERR
echo
echo "준비 완료: $CLUSTER (Kyverno $APP)"
echo "다음: source ./env.sh"
echo "주의: Kyverno v1.20 이상은 이 실습의 ClusterPolicy를 실행하지 않음. setup.sh가 고정한 v1.19.2만 사용"
