# KCA-18 실습 공통 설정·함수 (setup/verify/reset/teardown 에서 source)
# bash 3.2(macOS)·Linux 호환
LAB=kca18
# 소유 표식 주제: 같은 번호의 이전 주제 클러스터(2026-11-28 회차 재편 전 kca<NN>)를 구분
TOPIC=generate
LAB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
STATE_DIR="${KCA_LAB_HOME:-$HOME/.kca-lab}"
# 상대 경로는 실행 위치 기준 절대 경로로 고정(이후 cd와 무관)
case "$STATE_DIR" in /*) ;; *) STATE_DIR="$PWD/${STATE_DIR#./}" ;; esac
NODE_IMAGE='kindest/node:v1.35.8@sha256:07b2536e30b803ed61d1677a79df6115f798ce64c80f9e22f6ed45afd09323c0'
WANT_KIND=v0.33.0
LABEL='lecture.kca/lab=kca18'

die()  { echo "ERROR: $*" >&2; exit 1; }
warn() { echo "WARN:  $*" >&2; }
info() { echo "==> $*"; }

# 기준: Kyverno v1.19.2 단일(레거시 ClusterPolicy 실행 최종 minor). v1.20 이상은 ClusterPolicy 미실행
mode_init() {
  case "${1:-}" in ''|legacy) ;; *) die "인자 없음(기준 v1.19.2 단일): $1" ;; esac
  MODE=legacy; CLUSTER=kca18; CHART=3.9.2; APP=v1.19.2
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
owner_hint() { echo "소유 확인 실패: $CLUSTER 의 kube-system/kca-lab-owner 와 $IDF 불일치(기대 $LAB/$TOPIC/$CLUSTER, 현재 ${got:-확인 못 함}). 다른 주제·이전 번호 실습의 클러스터일 수 있음. 동명 클러스터의 소유와 Docker context를 먼저 확인하고 삭제 대상이 확실할 때만 실행: kind delete cluster --name $CLUSTER --kubeconfig $(printf '%q' "$KCFG")"; }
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
# 실습 정책·과제 정책 이름(라벨 누락 답안도 정리), Kyverno가 만든 리소스는 generate.kyverno.io/policy-name 라벨로 찾음
LAB_POLICIES="kca18-gen-data kca18-gen-sync kca18-gen-clone kca18-gen-secret"
Q057_CPOL="kca18-clone-settings"
GEN_SEL="generate.kyverno.io/policy-name in (kca18-gen-data,kca18-gen-sync,kca18-gen-clone,kca18-gen-secret,kca18-clone-settings)"
# 10단계 ClusterRole 이름(라벨이 지워진 경우도 정리)
LAB_CR="kca18:bg-secrets"
# 실습 YAML의 Namespace(시작 상태 3개 + 단계별 트리거 7개), 과제 문항이 만드는 Namespace
LAB_NS="kca18-src kca18-old kca18-plain kca18-team-a kca18-team-b kca18-sync-a kca18-sync-b kca18-clone-a kca18-clone-b kca18-app-a"
Q057_NS="kca18-new"
# 실습 외 리소스 선택자: 이 회차 라벨 값이 아니고 이 회차 정책이 만든 것도 아닌 객체
foreign_sel() {
  s="lecture.kca/lab!=$LAB,generate.kyverno.io/policy-name notin (kca18-gen-data,kca18-gen-sync,kca18-gen-clone,kca18-gen-secret,kca18-clone-settings)"
  case " $REPORT_KINDS " in *" $1 "*) s="$s,app.kubernetes.io/managed-by!=kyverno" ;; esac
  echo "$s"
}
# 실습 Namespace 소유 확인: 이름 목록 중 있는데 실습 라벨이 없거나 다르면 1, 과제 Namespace는 라벨 lecture.kca/clone=true 필요
ns_check() {
  for ns in $LAB_NS $Q057_NS; do
    n="$(k get namespace "$ns" --ignore-not-found -o name)" || { rfail "Namespace 조회 실패"; return 1; }
    [ -n "$n" ] || continue
    if [ "$ns" = "$Q057_NS" ]; then
      v="$(k get namespace "$ns" -o jsonpath='{.metadata.labels.lecture\.kca/clone}')" || { rfail "Namespace 라벨 조회 실패"; return 1; }
      [ "$v" = "true" ] || { rfail "Namespace $ns 에 과제 라벨 lecture.kca/clone=true 없음, 건드리지 않음"; return 1; }
    else
      v="$(k get namespace "$ns" -o jsonpath='{.metadata.labels.lecture\.kca/lab}')" || { rfail "Namespace 라벨 조회 실패"; return 1; }
      [ "$v" = "$LAB" ] || { rfail "Namespace $ns 에 실습 라벨 없음, 건드리지 않음"; return 1; }
    fi
  done
}
# 지울 Namespace: 실습 라벨 Namespace 전체 + 과제 Namespace(있으면)
lab_ns_now() {
  a="$(k get namespace -l "$LABEL" -o jsonpath='{range .items[*]}{.metadata.name}{" "}{end}')" || { rfail "실습 Namespace 조회 실패"; return 1; }
  q="$(k get namespace "$Q057_NS" --ignore-not-found -o jsonpath='{.metadata.name}')" || { rfail "과제 Namespace 조회 실패"; return 1; }
  echo "$a $q"
}
# 실습 외 리소스 탐지(삭제 전): 기본 SA·root CA·이벤트·Kyverno 보고서·실습 정책이 만든 리소스 제외
foreign_left() {
  nss=" $(echo $1) "
  [ "$nss" != "  " ] || return 0
  res="$(k api-resources --verbs=list,delete --namespaced -o name 2>/dev/null)" || { rfail "api-resources 조회 실패"; return 1; }
  for r in $res; do
    case "$r" in events|events.events.k8s.io) continue ;; esac
    # 전 Namespace를 한 번에 조회한 뒤 실습 Namespace만 남김(Namespace마다 조회하지 않음)
    o="$(k get "$r" -A -l "$(foreign_sel "$r")" -o jsonpath='{range .items[*]}{.metadata.namespace}{"/"}{.metadata.name}{"\n"}{end}' 2>/dev/null)" \
      || { rfail "$r 조회 실패: $(k get "$r" -A -o name 2>&1 | grep -v '^Warning:' | head -2)"; return 1; }
    for x in $o; do
      case "$nss" in *" ${x%%/*} "*) ;; *) continue ;; esac
      case "$r/${x#*/}" in serviceaccounts/default|configmaps/kube-root-ca.crt) continue ;; esac
      echo "${x%%/*}/$r/${x#*/}"
    done
  done
}
# kubectl 실행 후 Warning 줄(deprecated 안내)만 빼고 실패 시 메시지 반환
kq() { o="$(k "$@" 2>&1)" || { printf '%s\n' "$o" | grep -v '^Warning:' >&2; return 1; }; }
# 실습 시작 상태: Namespace kca18-src(ConfigMap base-settings profile=safe owner=platform)·kca18-old(clone 라벨)·kca18-plain, 정책 없음
lab_base() {
  kq apply -f "$LAB_DIR/00-namespace.yaml" -f "$LAB_DIR/01-cm-source.yaml" || { rfail "00-namespace.yaml·01-cm-source.yaml 적용 실패"; return 1; }
}
# 실습 리소스 초기화: 소유 확인 → 실습 외 리소스 확인(삭제 전) → 정책 → Kyverno가 만든 리소스(전 Namespace) → ClusterRole → Namespace 삭제 → 시작 상태 다시 생성
#   orphanDownstreamOnPolicyDelete: true·synchronize 없는 정책의 생성 리소스는 정책 삭제 뒤에도 남고, 나머지도 비동기 삭제라 policy-name 라벨로 전 Namespace에서 바로 삭제
#   단계마다 종료 상태 확인, 실패하면 다음 변경 전에 1 반환
lab_reset() {
  k -n kyverno wait --for=condition=Available deploy --all --timeout=180s >/dev/null || { rfail "Kyverno 컨트롤러 준비 안 됨: kubectl -n kyverno get pods"; return 1; }
  ns_check || return 1
  nss="$(lab_ns_now)" || return 1
  left="$(foreign_left "$nss")" || { rfail "실습 외 리소스 확인 실패, 아무것도 삭제하지 않음"; return 1; }
  [ -z "$left" ] || { rfail "실습 Namespace에 실습 외 리소스 존재, 아무것도 삭제하지 않음: $(echo $left)"; return 1; }
  kq delete clusterpolicy -l "$LABEL" --ignore-not-found || { rfail "ClusterPolicy 삭제 실패"; return 1; }
  # shellcheck disable=SC2086
  kq delete clusterpolicy $LAB_POLICIES $Q057_CPOL --ignore-not-found || { rfail "실습·과제 ClusterPolicy 삭제 실패"; return 1; }
  kq delete configmap,secret -A -l "$GEN_SEL" --ignore-not-found || { rfail "생성 리소스 삭제 실패"; return 1; }
  kq delete clusterrole -l "$LABEL" --ignore-not-found || { rfail "실습 ClusterRole 삭제 실패"; return 1; }
  kq delete clusterrole "$LAB_CR" --ignore-not-found || { rfail "ClusterRole $LAB_CR 삭제 실패"; return 1; }
  # shellcheck disable=SC2086
  if [ -n "$(echo $nss)" ]; then
    kq delete namespace $nss --ignore-not-found --wait=true || { rfail "Namespace 삭제 실패"; return 1; }
  fi
  lab_base
}
