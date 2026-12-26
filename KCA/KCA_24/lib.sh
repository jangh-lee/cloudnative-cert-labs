# KCA-24 실습 공통 설정·함수 (setup/verify/reset/teardown 에서 source)
# bash 3.2(macOS)·Linux 호환
LAB=kca24
# 소유 표식 주제: 같은 번호의 이전 주제 클러스터(2026-11-28 회차 재편 전 kca<NN>)를 구분
TOPIC=cleanup
LAB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
STATE_DIR="${KCA_LAB_HOME:-$HOME/.kca-lab}"
# 상대 경로는 실행 위치 기준 절대 경로로 고정(이후 cd와 무관)
case "$STATE_DIR" in /*) ;; *) STATE_DIR="$PWD/${STATE_DIR#./}" ;; esac
NODE_IMAGE='kindest/node:v1.35.8@sha256:07b2536e30b803ed61d1677a79df6115f798ce64c80f9e22f6ed45afd09323c0'
WANT_KIND=v0.33.0
LABEL='lecture.kca/lab=kca24'

die()  { echo "ERROR: $*" >&2; exit 1; }
warn() { echo "WARN:  $*" >&2; }
info() { echo "==> $*"; }

# 기준: Kyverno v1.19.2 단일(레거시 ClusterPolicy 실행 최종 minor). v1.20 이상은 ClusterPolicy 미실행
mode_init() {
  case "${1:-}" in ''|legacy) ;; *) die "인자 없음(기준 v1.19.2 단일): $1" ;; esac
  MODE=legacy; CLUSTER=kca24; CHART=3.9.2; APP=v1.19.2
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
# 실습 외 리소스 선택자: 이 회차 라벨 값이 아닌 객체(라벨 없음·다른 회차 값 모두 포함)
foreign_sel() {
  s="lecture.kca/lab!=$LAB"
  case " $REPORT_KINDS " in *" $1 "*) s="$s,app.kubernetes.io/managed-by!=kyverno" ;; esac
  echo "$s"
}
# 실습 Namespace 2개: kca24(실습·과제), kca24-other(Namespace 범위 비교)
LAB_NS="kca24 kca24-other"
# 실습 Namespace 소유 확인: 없으면 0, 있고 라벨 맞으면 0, 라벨 없거나 다르면 1
ns_check() {
  for ns in $LAB_NS; do
    n="$(k get namespace "$ns" --ignore-not-found -o name)" || { rfail "Namespace $ns 조회 실패"; return 1; }
    [ -z "$n" ] && continue
    v="$(k get namespace "$ns" -o jsonpath='{.metadata.labels.lecture\.kca/lab}')" || { rfail "Namespace $ns 라벨 조회 실패"; return 1; }
    [ "$v" = "$LAB" ] || { rfail "Namespace $ns 에 실습 라벨 없음, 건드리지 않음"; return 1; }
  done
}
# 실습 라벨 Deployment의 하위 객체(ownerReferences UID 연쇄: Deployment → ReplicaSet → Pod), 인자 Namespace
lab_uids() {
  u="$(k -n "$1" get deployment -l "$LABEL" -o jsonpath='{range .items[*]}{.metadata.uid}{" "}{end}')" || { rfail "실습 워크로드 조회 실패"; return 1; }
  r="$(k -n "$1" get replicaset -o jsonpath='{range .items[*]}{.metadata.uid}{"|"}{.metadata.ownerReferences[0].uid}{"\n"}{end}')" || { rfail "ReplicaSet 조회 실패"; return 1; }
  for line in $r; do o="${line#*|}"; case " $u " in *" $o "*) [ -n "$o" ] && u="$u ${line%%|*}" ;; esac; done
  # 실습 라벨 ReplicaSet(전파 Orphan으로 주인이 없어진 것 포함)도 Pod 주인으로 인정
  r2="$(k -n "$1" get replicaset -l "$LABEL" -o jsonpath='{range .items[*]}{.metadata.uid}{" "}{end}')" || { rfail "ReplicaSet 조회 실패"; return 1; }
  echo "$u $r2"
}
# 실습 외 리소스 탐지(삭제 전): 이 회차 라벨 값이 아닌 객체 중 기본 SA·root CA·이벤트·Kyverno 보고서·실습 워크로드 하위 객체 제외, 인자 Namespace
foreign_left() {
  u="$(lab_uids "$1")" || return 1; uids=" $u "
  res="$(k api-resources --verbs=list,delete --namespaced -o name 2>/dev/null)" || { rfail "api-resources 조회 실패"; return 1; }
  for r in $res; do
    case "$r" in events|events.events.k8s.io) continue ;; esac
    o="$(k -n "$1" get "$r" -l "$(foreign_sel "$r")" \
         -o jsonpath='{range .items[*]}{.metadata.name}{"|"}{.metadata.ownerReferences[0].uid}{"\n"}{end}' 2>/dev/null)" \
      || { rfail "$r 조회 실패: $(k -n "$1" get "$r" -o name 2>&1 | grep -v '^Warning:' | head -2)"; return 1; }
    while IFS='|' read -r n own; do
      [ -n "$n" ] || continue
      # 실습 Namespace 안에서 실습이 정한 이름의 정리 정책(과제 답안에 라벨이 빠진 경우 포함)은 실습 소유로 간주
      case "$r/$n" in serviceaccounts/default|configmaps/kube-root-ca.crt|cleanuppolicies.kyverno.io/kca24-batch|cleanuppolicies.kyverno.io/kca24-idle) continue ;; esac
      if [ -n "$own" ]; then case "$uids" in *" $own "*) continue ;; esac; fi
      echo "$1/$r/$n"
    done <<EOF_LIST
$o
EOF_LIST
  done
}
# 클러스터 범위 실습 객체 이름: 같은 이름이 실습 라벨 없이 있으면 다른 소유로 보고 reset 중단(삭제는 라벨 선택자로만)
#   ClusterCleanupPolicy(6단계), ClusterRole 01(과제 전제, Deployment 삭제 권한)·11(실습 2단계, ConfigMap 삭제 권한)
#   CleanupPolicy(kca24-batch, 과제 kca24-idle)는 실습 Namespace째 삭제
LAB_CLUSTER_OBJS="clustercleanuppolicy/kca24-batch-other clusterrole/kca24:cleanup-deployments clusterrole/kca24:cleanup-configmaps"
# owned_names: 이름이 같은 클러스터 범위 객체가 있으면 실습 라벨인지 확인, 아니면 1
owned_names() {
  for o in $LAB_CLUSTER_OBJS; do
    n="$(k get "$o" --ignore-not-found -o name)" || { rfail "$o 조회 실패"; return 1; }
    [ -z "$n" ] && continue
    v="$(k get "$o" -o jsonpath='{.metadata.labels.lecture\.kca/lab}')" || { rfail "$o 라벨 조회 실패"; return 1; }
    [ "$v" = "$LAB" ] || { rfail "$o 가 실습 라벨 없이 존재(다른 소유), 아무것도 삭제하지 않음"; return 1; }
  done
}
# kubectl 실행 후 Warning 줄(deprecated 안내)만 빼고 실패 시 메시지 반환
kq() { o="$(k "$@" 2>&1)" || { printf '%s\n' "$o" | grep -v '^Warning:' >&2; return 1; }; }
# 실습 시작 상태: Namespace kca24·kca24-other, Deployment 삭제 집계 ClusterRole, 과제 Deployment 5개(d-run만 replicas 1), 정리 정책 없음
lab_base() {
  kq apply -f "$LAB_DIR/00-namespace.yaml" || { rfail "00-namespace.yaml 적용 실패"; return 1; }
  kq apply -f "$LAB_DIR/01-clusterrole-cleanup-deploy.yaml" || { rfail "01-clusterrole-cleanup-deploy.yaml 적용 실패"; return 1; }
  # 새 Namespace의 default ServiceAccount 생성 대기(없으면 Pod 생성 실패), 최대 30초
  for ns in $LAB_NS; do
    okd=0
    for _ in $(seq 1 15); do
      [ -n "$(k -n "$ns" get serviceaccount default --ignore-not-found -o name --request-timeout=5s 2>/dev/null)" ] && { okd=1; break; }
      sleep 2
    done
    [ "$okd" = 1 ] || { rfail "Namespace $ns 의 default ServiceAccount 30초 내 생성 안 됨"; return 1; }
  done
  kq apply -f "$LAB_DIR/02-deploy-task.yaml" || { rfail "02-deploy-task.yaml 적용 실패"; return 1; }
}
# 실습 리소스 초기화: 컨트롤러 준비 → Namespace·클러스터 범위 이름 소유 확인 → 실습 외 리소스 확인(삭제 전) → 라벨 정리 정책 → 라벨 ClusterRole → Namespace 2개 삭제 → 처음 상태 다시 생성
#   단계마다 종료 상태 확인, 실패하면 다음 변경 전에 1 반환
lab_reset() {
  k -n kyverno wait --for=condition=Available deploy --all --timeout=180s >/dev/null || { rfail "Kyverno 컨트롤러 준비 안 됨: kubectl -n kyverno get pods"; return 1; }
  ns_check || return 1
  owned_names || return 1
  have=""
  for ns in $LAB_NS; do
    n="$(k get namespace "$ns" --ignore-not-found -o name)" || { rfail "Namespace $ns 조회 실패"; return 1; }
    [ -z "$n" ] && continue
    have="$have $ns"
    left="$(foreign_left "$ns")" || { rfail "실습 외 리소스 확인 실패, 아무것도 삭제하지 않음"; return 1; }
    [ -z "$left" ] || { rfail "Namespace $ns 에 실습 외 리소스 존재, 아무것도 삭제하지 않음: $(echo $left)"; return 1; }
  done
  kq delete clustercleanuppolicy -l "$LABEL" --ignore-not-found || { rfail "ClusterCleanupPolicy 삭제 실패"; return 1; }
  for ns in $have; do
    kq -n "$ns" delete cleanuppolicy -l "$LABEL" --ignore-not-found || { rfail "CleanupPolicy 삭제 실패($ns)"; return 1; }
  done
  kq delete clusterrole -l "$LABEL" --ignore-not-found || { rfail "실습 ClusterRole 삭제 실패"; return 1; }
  for ns in $have; do
    kq delete namespace "$ns" --wait=true || { rfail "Namespace $ns 삭제 실패"; return 1; }
  done
  lab_base
}
