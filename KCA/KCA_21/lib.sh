# KCA-21 실습 공통 설정·함수 (setup/verify/reset/teardown 에서 source)
# bash 3.2(macOS)·Linux 호환
LAB=kca21
# 소유 표식 주제: 같은 번호의 이전 주제 클러스터(2026-11-28 회차 재편 전 kca<NN>)를 구분
TOPIC=context-apicall
LAB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
STATE_DIR="${KCA_LAB_HOME:-$HOME/.kca-lab}"
# 상대 경로는 실행 위치 기준 절대 경로로 고정(이후 cd와 무관)
case "$STATE_DIR" in /*) ;; *) STATE_DIR="$PWD/${STATE_DIR#./}" ;; esac
NODE_IMAGE='kindest/node:v1.35.8@sha256:07b2536e30b803ed61d1677a79df6115f798ce64c80f9e22f6ed45afd09323c0'
WANT_KIND=v0.33.0
LABEL='lecture.kca/lab=kca21'
# 내부 레지스트리(19강 방식 재사용): 호스트 127.0.0.1:5021 → 컨테이너 5000
#   클러스터 안 이름 kca21-registry:5000(Kyverno imageRegistry 조회용), Pod 제출은 server dry-run이라 노드 이미지 받기 없음
REG_NAME=kca21-registry
REG_PORT=5021
REG_HOST="localhost:${REG_PORT}"
REG_IN="${REG_NAME}:5000"
REG_IMAGE='registry:2.8.3@sha256:a3d8aaa63ed8681a604f1dea0aa03f100d5895b6a58ace528858a7b332415373'
# setup이 만드는 이미지: registry:2.8.3 + LABEL, nonroot만 USER 65532(이미지 config의 User)
LAB_IMAGES="kca21/app:nonroot kca21/app:root"
# Kyverno admission controller ServiceAccount(chart 3.9.2 기본 이름)
KSA="system:serviceaccount:kyverno:kyverno-admission-controller"

die()  { echo "ERROR: $*" >&2; exit 1; }
warn() { echo "WARN:  $*" >&2; }
info() { echo "==> $*"; }

# 기준: Kyverno v1.19.2 단일(레거시 ClusterPolicy 실행 최종 minor). v1.20 이상은 ClusterPolicy 미실행
mode_init() {
  case "${1:-}" in ''|legacy) ;; *) die "인자 없음(기준 v1.19.2 단일): $1" ;; esac
  MODE=legacy; CLUSTER=kca21; CHART=3.9.2; APP=v1.19.2
  CTX="kind-$CLUSTER"
  KCFG="$STATE_DIR/$CLUSTER.kubeconfig"
  IDF="$STATE_DIR/$CLUSTER.id"
}

# 전용 kubeconfig만 사용: ~/.kube/config·현재 context 미변경
k() { kubectl --kubeconfig "$KCFG" --context "$CTX" "$@"; }
h() { helm --kubeconfig "$KCFG" --kube-context "$CTX" "$@"; }

state_dir_ok() {
  [ ! -L "$STATE_DIR" ] || die "$STATE_DIR 가 심볼릭 링크, 실제 디렉터리만 사용"
  mkdir -p "$STATE_DIR" || die "$STATE_DIR 생성 실패"
  for f in "$KCFG" "$IDF"; do [ ! -L "$f" ] || die "$f 가 심볼릭 링크"; done
}
# x.y.z 비교: ver_ge 1.35.0 1.34 → 참
ver_ge() { awk -v a="$1" -v b="$2" 'BEGIN{split(a,x,".");split(b,y,".");for(i=1;i<=3;i++){if((x[i]+0)>(y[i]+0))exit 0;if((x[i]+0)<(y[i]+0))exit 1}exit 0}'; }
# 실습용 kubectl: KCA_KUBECTL → $STATE_DIR/bin/kubectl → PATH 순. node v1.35.8, 지원 client 1.34~1.36
KUBECTL_WANT=v1.35.8
kubectl_pick() {
  if [ -n "${KCA_KUBECTL:-}" ]; then KUBECTL="$KCA_KUBECTL"
  elif [ -x "$STATE_DIR/bin/kubectl" ]; then KUBECTL="$STATE_DIR/bin/kubectl"
  else KUBECTL=kubectl; fi
  case "$KUBECTL" in /*) ;; */*) KUBECTL="$PWD/$KUBECTL" ;; *) KUBECTL="$(command -v "$KUBECTL" 2>/dev/null || true)" ;; esac
  export KUBECTL
  # 이 스크립트의 kubectl·eval 명령·하위 프로세스가 같은 바이너리 사용
  case "$KUBECTL" in
    */kubectl) PATH="${KUBECTL%/*}:$PATH"; export PATH ;;
    ?*) kubectl() { "$KUBECTL" "$@"; }; export -f kubectl ;;
  esac
}
kubectl_pick
tilde() { case "$1" in "$HOME"/*) echo "~/${1#"$HOME"/}" ;; *) echo "$1" ;; esac; }
kubectl_hint() { echo "README 'kubectl v1.35' 절차(임시 파일 → sha256 확인 성공 시에만 $(tilde "$STATE_DIR/bin")/kubectl 로 이동), 또는 KCA_KUBECTL=<v1.35 kubectl 경로>"; }
# client minor 1.34~1.36 밖이면 경고, 결과 버전은 kcv
kubectl_check() {
  [ -n "$KUBECTL" ] && [ -x "$KUBECTL" ] || die "kubectl 없음. 설치: $(kubectl_hint)"
  kcv="$("$KUBECTL" version --client -o json 2>/dev/null | awk -F'"' '/gitVersion/{print $4; exit}')"
  { ver_ge "${kcv#v}" 1.34 && ver_ge 1.36.99 "${kcv#v}"; } \
    || warn "kubectl $kcv ($(tilde "$KUBECTL")): node v1.35 지원 범위 1.34~1.36 밖. 설치: $(kubectl_hint)"
}
require_docker() { docker info >/dev/null 2>&1 || die "Docker daemon 응답 없음. Docker 시작 후 재실행"; }
cluster_exists() {
  out="$(kind get clusters 2>&1)" || die "kind get clusters 실패: $out"
  printf '%s\n' "$out" | grep -qx "$CLUSTER"
}
# kubeconfig는 매번 kind에서 다시 받아 kind 클러스터 이름과 묶음
ensure_kubeconfig() {
  state_dir_ok
  kind export kubeconfig --name "$CLUSTER" --kubeconfig "$KCFG" >/dev/null 2>&1 \
    || die "kubeconfig 생성 실패: kind export kubeconfig --name $CLUSTER"
}
# 소유 표식: kube-system/kca-lab-owner {lab, topic, cluster, id} = 로컬 $IDF (topic 다르거나 없으면 다른 실습)
owned() {
  got=""
  [ -s "$IDF" ] || return 1
  got="$(k -n kube-system get configmap kca-lab-owner -o jsonpath='{.data.lab}/{.data.topic}/{.data.cluster}/{.data.id}' 2>/dev/null)" || return 1
  [ "$got" = "$LAB/$TOPIC/$CLUSTER/$(cat "$IDF")" ]
}
owner_hint() { echo "소유 확인 실패: $CLUSTER 의 kube-system/kca-lab-owner 와 $IDF 불일치(기대 $LAB/$TOPIC/$CLUSTER, 현재 ${got:-확인 못 함}). 다른 주제·이전 번호 실습의 클러스터일 수 있음. 필요 없는 클러스터가 확실하면 직접 'kind delete cluster --name $CLUSTER'"; }
require_owned_cluster() {
  require_docker
  cluster_exists || die "클러스터 $CLUSTER 없음. 먼저: ./setup.sh"
  ensure_kubeconfig
  owned || die "$(owner_hint)"
}

# 초기화 단계 실패: 메시지 출력 후 1 반환. 호출부가 종료 상태를 확인(set -e·서브셸 여부와 무관)
rfail() { echo "ERROR: $*" >&2; return 1; }
# Kyverno가 실습 Namespace에 만드는 보고서 종류: managed-by=kyverno 예외는 이 종류에만 적용
REPORT_KINDS="policyreports.wgpolicyk8s.io ephemeralreports.reports.kyverno.io"
# 실습 외 리소스 선택자: 이 회차 라벨 값이 아닌 객체(라벨 없음·다른 회차 값 모두 포함)
foreign_sel() {
  s="lecture.kca/lab!=$LAB"
  case " $REPORT_KINDS " in *" $1 "*) s="$s,app.kubernetes.io/managed-by!=kyverno" ;; esac
  echo "$s"
}
# 실습 Namespace 소유 확인: 없으면 0, 있고 라벨 맞으면 0, 라벨 없거나 다르면 1
ns_check() {
  n="$(k get namespace "$LAB" --ignore-not-found -o name)" || { rfail "Namespace 조회 실패"; return 1; }
  [ -z "$n" ] && return 0
  v="$(k get namespace "$LAB" -o jsonpath='{.metadata.labels.lecture\.kca/lab}')" || { rfail "Namespace 라벨 조회 실패"; return 1; }
  [ "$v" = "$LAB" ] || { rfail "Namespace $LAB 에 실습 라벨 없음, 건드리지 않음"; return 1; }
}
# 실습 라벨 워크로드의 하위 객체(ownerReferences UID 연쇄)
lab_uids() {
  u="$(k -n "$LAB" get deployment -l "$LABEL" -o jsonpath='{range .items[*]}{.metadata.uid}{" "}{end}')" || { rfail "실습 워크로드 조회 실패"; return 1; }
  r="$(k -n "$LAB" get replicaset -o jsonpath='{range .items[*]}{.metadata.uid}{"|"}{.metadata.ownerReferences[0].uid}{"\n"}{end}')" || { rfail "ReplicaSet 조회 실패"; return 1; }
  for line in $r; do o="${line#*|}"; case " $u " in *" $o "*) [ -n "$o" ] && u="$u ${line%%|*}" ;; esac; done
  echo "$u"
}
# 실습 외 리소스 탐지(삭제 전): 이 회차 라벨 값이 아닌 객체 중 기본 SA·root CA·이벤트·Kyverno 보고서·실습 워크로드 하위 객체 제외
foreign_left() {
  u="$(lab_uids)" || return 1; uids=" $u "
  res="$(k api-resources --verbs=list,delete --namespaced -o name 2>/dev/null)" || { rfail "api-resources 조회 실패"; return 1; }
  for r in $res; do
    case "$r" in events|events.events.k8s.io) continue ;; esac
    o="$(k -n "$LAB" get "$r" -l "$(foreign_sel "$r")" \
         -o jsonpath='{range .items[*]}{.metadata.name}{"|"}{.metadata.ownerReferences[0].uid}{"\n"}{end}' 2>/dev/null)" \
      || { rfail "$r 조회 실패: $(k -n "$LAB" get "$r" -o name 2>&1 | grep -v '^Warning:' | head -2)"; return 1; }
    while IFS='|' read -r n own; do
      [ -n "$n" ] || continue
      case "$r/$n" in serviceaccounts/default|configmaps/kube-root-ca.crt) continue ;; esac
      if [ -n "$own" ]; then case "$uids" in *" $own "*) continue ;; esac; fi
      echo "$r/$n"
    done <<EOF_LIST
$o
EOF_LIST
  done
}

# 레지스트리 소유: 컨테이너 라벨 lecture.kca/lab=kca21·lecture.kca/id=<클러스터 id>. none|owned|foreign
reg_state() {
  v="$(docker inspect -f '{{index .Config.Labels "lecture.kca/lab"}}|{{index .Config.Labels "lecture.kca/id"}}' "$REG_NAME" 2>/dev/null)" || { echo none; return 0; }
  [ -s "$IDF" ] && [ "$v" = "$LAB|$(cat "$IDF")" ] && echo owned || echo foreign
}
reg_hint() { echo "컨테이너 $REG_NAME 이 이 실습 소유가 아님(라벨 lecture.kca/lab·lecture.kca/id 불일치). 필요 없는 컨테이너가 확실하면 직접 'docker rm -f $REG_NAME'"; }
# 생성 또는 재사용 → 실행 → kind 네트워크 연결(Kyverno Pod가 kca21-registry:5000 이름으로 접속)
registry_up() {
  st="$(reg_state)"
  case "$st" in
    foreign) rfail "$(reg_hint)"; return 1 ;;
    none)
      used="$(docker ps -a --filter "publish=${REG_PORT}" --format '{{.Names}}')"
      [ -z "$used" ] || { rfail "호스트 포트 ${REG_PORT} 사용 중: $used"; return 1; }
      docker image inspect "$REG_IMAGE" >/dev/null 2>&1 || docker pull -q "$REG_IMAGE" >/dev/null || { rfail "레지스트리 이미지 받기 실패"; return 1; }
      docker run -d --name "$REG_NAME" --label "lecture.kca/lab=$LAB" --label "lecture.kca/id=$(cat "$IDF")" \
        -p "127.0.0.1:${REG_PORT}:5000" --network bridge "$REG_IMAGE" >/dev/null || { rfail "레지스트리 컨테이너 실행 실패"; return 1; } ;;
    owned)
      [ "$(docker inspect -f '{{.State.Running}}' "$REG_NAME")" = true ] || docker start "$REG_NAME" >/dev/null || { rfail "레지스트리 시작 실패"; return 1; } ;;
  esac
  [ "$(docker inspect -f '{{json .NetworkSettings.Networks.kind}}' "$REG_NAME")" != null ] \
    || docker network connect kind "$REG_NAME" || { rfail "kind 네트워크 연결 실패"; return 1; }
  for _ in $(seq 1 15); do curl -fsS "http://${REG_HOST}/v2/" >/dev/null 2>&1 && return 0; sleep 1; done
  rfail "http://${REG_HOST}/v2/ 응답 없음"
}
# 소유 레지스트리만 삭제(저장 데이터 볼륨 포함)
registry_down() {
  st="$(reg_state)"
  case "$st" in
    none) return 0 ;;
    foreign) rfail "$(reg_hint)"; return 1 ;;
    owned) docker rm -f -v "$REG_NAME" >/dev/null || { rfail "레지스트리 삭제 실패"; return 1; } ;;
  esac
}
# 호스트 Docker의 실습 태그(localhost:5021/kca21/*)만 삭제, registry:2.8.3 원본은 유지
local_tags_down() {
  t="$(docker images --format '{{.Repository}}:{{.Tag}}' | grep "^${REG_HOST}/kca21/" || true)"
  # shellcheck disable=SC2086
  [ -z "$t" ] || docker rmi $t >/dev/null || { rfail "로컬 태그 삭제 실패"; return 1; }
}
# 저장소 tag의 manifest digest(레지스트리가 돌려주는 Docker-Content-Digest)
reg_digest() {
  curl -fsSI -H 'Accept: application/vnd.oci.image.index.v1+json' -H 'Accept: application/vnd.docker.distribution.manifest.list.v2+json' \
    -H 'Accept: application/vnd.oci.image.manifest.v1+json' -H 'Accept: application/vnd.docker.distribution.manifest.v2+json' \
    "http://${REG_HOST}/v2/$1/manifests/$2" 2>/dev/null | tr -d '\r' | awk 'tolower($1)=="docker-content-digest:"{print $2}'
}
# 이미지 2개 build·push: nonroot = USER 65532, root = USER 없음
lab_images() {
  df="$(mktemp "${TMPDIR:-/tmp}/kca21-df-XXXXXX")" || { rfail "임시 파일 생성 실패"; return 1; }
  for it in $LAB_IMAGES; do
    u=""; [ "${it#*:}" = nonroot ] && u='USER 65532'
    printf 'FROM %s\nLABEL lecture.kca/lab=%s kca21.image=%s\n%s\n' "$REG_IMAGE" "$LAB" "$it" "$u" \
      > "$df" || { rfail "Dockerfile 작성 실패"; return 1; }
    # linux/amd64 단일 플랫폼(Kyverno 레지스트리 클라이언트는 index에서 linux/amd64를 고름), provenance 첨부 없음
    #   RUN이 없어 에뮬레이션 불필요, provenance 옵션이 없는 docker build는 옵션 없이 다시 시도
    { docker build -q --platform linux/amd64 --provenance=false -t "${REG_HOST}/${it}" - <"$df" >/dev/null 2>&1 \
      || docker build -q --platform linux/amd64 -t "${REG_HOST}/${it}" - <"$df" >/dev/null 2>&1; } || { rm -f "${df:?}"; rfail "$it 이미지 build 실패"; return 1; }
    docker push -q "${REG_HOST}/${it}" >/dev/null || { rm -f "${df:?}"; rfail "$it push 실패"; return 1; }
  done
  rm -f "${df:?}"
  a1="$(reg_digest kca21/app nonroot)"; a2="$(reg_digest kca21/app root)"
  [ -n "$a1" ] && [ -n "$a2" ] && [ "$a1" != "$a2" ] || { rfail "app 이미지 digest 확인 실패 또는 중복"; return 1; }
}
# 준비 상태 점검: 레지스트리 실행·이미지 2개
lab_check() {
  [ "$(reg_state)" = owned ] || { rfail "레지스트리 $REG_NAME 없음 또는 소유 아님(./setup.sh)"; return 1; }
  [ "$(docker inspect -f '{{.State.Running}}' "$REG_NAME")" = true ] || docker start "$REG_NAME" >/dev/null || { rfail "레지스트리 시작 실패"; return 1; }
  for _ in $(seq 1 15); do curl -fsS "http://${REG_HOST}/v2/" >/dev/null 2>&1 && break; sleep 1; done
  for it in $LAB_IMAGES; do
    [ -n "$(reg_digest "${it%%:*}" "${it#*:}")" ] || { rfail "이미지 $it 없음(./setup.sh 재실행)"; return 1; }
  done
}

# 실습 정책 이름(단계마다 kca21-ctx 교체, 3단계 kca21-ctx-nons는 생성 거부 예상), 과제 KCA-D5-088 정책 이름(라벨 누락 답안도 정리)
LAB_CPOL="kca21-ctx kca21-ctx-nons"
Q088_CPOL="kca21-pod-gate"
# 7단계 집계 ClusterRole(Kyverno admission controller에 Secret get 추가)
LAB_CROLE="kca21:admission-secret"
# kubectl 실행 후 Warning 줄(deprecated 안내)만 빼고 실패 시 메시지 반환
kq() { o="$(k "$@" 2>&1)" || { printf '%s\n' "$o" | grep -v '^Warning:' >&2; return 1; }; }
# 실습 시작 상태: Namespace kca21(라벨 env 없음) + 과제 ConfigMap kca21-limits(maxPods 2, 캐시 라벨 없음), Pod·정책 없음
lab_base() {
  kq apply -f "$LAB_DIR/00-namespace.yaml" || { rfail "00-namespace.yaml 적용 실패"; return 1; }
  # 새 Namespace의 default ServiceAccount 생성 대기(없으면 Pod 서버 dry-run이 serviceaccount not found로 실패), 최대 30초
  ok_sa=0
  for _ in $(seq 1 15); do
    [ -n "$(k -n "$LAB" get serviceaccount default --ignore-not-found -o name --request-timeout=5s 2>/dev/null)" ] && { ok_sa=1; break; }
    sleep 2
  done
  [ "$ok_sa" = 1 ] || { rfail "Namespace $LAB 의 default ServiceAccount 30초 내 생성 안 됨"; return 1; }
  kq apply -f "$LAB_DIR/01-cm-limits.yaml" || { rfail "01-cm-limits.yaml 적용 실패"; return 1; }
}
# 실습 리소스 초기화: 컨트롤러 준비 → 레지스트리 확인 → 소유 확인 → 실습 외 리소스 확인(삭제 전) → 정책 → 집계 ClusterRole → Namespace 삭제(Pod·ConfigMap·Secret 포함) → 다시 생성
#   단계마다 종료 상태 확인, 실패하면 다음 변경 전에 1 반환
lab_reset() {
  k -n kyverno wait --for=condition=Available deploy --all --timeout=180s >/dev/null || { rfail "Kyverno 컨트롤러 준비 안 됨: kubectl -n kyverno get pods"; return 1; }
  lab_check || return 1
  ns_check || return 1
  n="$(k get namespace "$LAB" --ignore-not-found -o name)" || { rfail "Namespace 조회 실패"; return 1; }
  if [ -n "$n" ]; then
    left="$(foreign_left)" || { rfail "실습 외 리소스 확인 실패, 아무것도 삭제하지 않음"; return 1; }
    [ -z "$left" ] || { rfail "Namespace $LAB 에 실습 외 리소스 존재, 아무것도 삭제하지 않음: $(echo $left)"; return 1; }
  fi
  kq delete clusterpolicy -l "$LABEL" --ignore-not-found || { rfail "ClusterPolicy 삭제 실패"; return 1; }
  # shellcheck disable=SC2086
  kq delete clusterpolicy $LAB_CPOL $Q088_CPOL --ignore-not-found || { rfail "실습·과제 ClusterPolicy 삭제 실패"; return 1; }
  kq delete clusterrole -l "$LABEL" --ignore-not-found || { rfail "실습 ClusterRole 삭제 실패"; return 1; }
  kq delete clusterrole "$LAB_CROLE" --ignore-not-found || { rfail "실습 ClusterRole 삭제 실패"; return 1; }
  if [ -n "$n" ]; then
    kq delete namespace "$LAB" --wait=true || { rfail "Namespace 삭제 실패"; return 1; }
  fi
  lab_base
}
