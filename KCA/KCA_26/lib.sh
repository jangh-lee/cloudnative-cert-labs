# KCA-26 실습 공통 설정·함수 (setup/verify/reset/teardown 에서 source)
# bash 3.2(macOS)·Linux 호환
# 0~9단계·과제: 로컬 Kyverno CLI v1.19.2만(클러스터 불필요), 10단계: kind kca26(Kyverno 미설치, kyverno apply --cluster 입력용)
LAB=kca26
# 소유 표식 주제: 같은 번호의 이전 주제 클러스터(2026-11-28 회차 재편 전 kca<NN>)를 구분
TOPIC=kyverno-cli
LAB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
STATE_DIR="${KCA_LAB_HOME:-$HOME/.kca-lab}"
# 상대 경로는 실행 위치 기준 절대 경로로 고정(이후 cd와 무관)
case "$STATE_DIR" in /*) ;; *) STATE_DIR="$PWD/${STATE_DIR#./}" ;; esac
NODE_IMAGE='kindest/node:v1.35.8@sha256:07b2536e30b803ed61d1677a79df6115f798ce64c80f9e22f6ed45afd09323c0'
WANT_KIND=v0.33.0
LABEL='lecture.kca/lab=kca26'
# Kyverno CLI 고정 버전(릴리스 바이너리, Git commit e63308f)
KYVERNO_WANT=1.19.2
# 실습 중 만드는 로컬 파일(6단계 보고서): reset이 폴더째 삭제
OUT_DIR="$LAB_DIR/out"

die()  { echo "ERROR: $*" >&2; exit 1; }
warn() { echo "WARN:  $*" >&2; }
info() { echo "==> $*"; }

# 기준: Kyverno CLI v1.19.2 단일. 클러스터에는 Kyverno를 설치하지 않음(--cluster는 Kubernetes API에서 리소스만 읽음)
mode_init() {
  case "${1:-}" in ''|legacy) ;; *) die "인자 없음(기준 v1.19.2 단일): $1" ;; esac
  MODE=legacy; CLUSTER=kca26; APP=v1.19.2
  CTX="kind-$CLUSTER"
  KCFG="$STATE_DIR/$CLUSTER.kubeconfig"
  IDF="$STATE_DIR/$CLUSTER.id"
}

# 전용 kubeconfig만 사용: ~/.kube/config·현재 context 미변경
k() { kubectl --kubeconfig "$KCFG" --context "$CTX" "$@"; }

state_dir_ok() {
  [ ! -L "$STATE_DIR" ] || die "$STATE_DIR 가 심볼릭 링크, 실제 디렉터리만 사용"
  mkdir -p "$STATE_DIR" || die "$STATE_DIR 생성 실패"
  for f in "$KCFG" "$IDF"; do [ ! -L "$f" ] || die "$f 가 심볼릭 링크"; done
}
# x.y.z 비교: ver_ge 1.35.0 1.34 → 참
ver_ge() { awk -v a="$1" -v b="$2" 'BEGIN{split(a,x,".");split(b,y,".");for(i=1;i<=3;i++){if((x[i]+0)>(y[i]+0))exit 0;if((x[i]+0)<(y[i]+0))exit 1}exit 0}'; }
tilde() { case "$1" in "$HOME"/*) echo "~/${1#"$HOME"/}" ;; *) echo "$1" ;; esac; }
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
kubectl_hint() { echo "README 'kubectl v1.35' 절차(임시 파일 → sha256 확인 성공 시에만 $(tilde "$STATE_DIR/bin")/kubectl 로 이동), 또는 KCA_KUBECTL=<v1.35 kubectl 경로>"; }
# client minor 1.34~1.36 밖이면 경고, 결과 버전은 kcv
kubectl_check() {
  [ -n "$KUBECTL" ] && [ -x "$KUBECTL" ] || die "kubectl 없음. 설치: $(kubectl_hint)"
  kcv="$("$KUBECTL" version --client -o json 2>/dev/null | awk -F'"' '/gitVersion/{print $4; exit}')"
  { ver_ge "${kcv#v}" 1.34 && ver_ge 1.36.99 "${kcv#v}"; } \
    || warn "kubectl $kcv ($(tilde "$KUBECTL")): node v1.35 지원 범위 1.34~1.36 밖. 설치: $(kubectl_hint)"
}
# 실습용 Kyverno CLI: KCA_KYVERNO → $STATE_DIR/bin/kyverno → PATH 순, 가이드 명령의 kyverno도 같은 바이너리
kyverno_pick() {
  if [ -n "${KCA_KYVERNO:-}" ]; then KYVERNO="$KCA_KYVERNO"
  elif [ -x "$STATE_DIR/bin/kyverno" ]; then KYVERNO="$STATE_DIR/bin/kyverno"
  else KYVERNO=kyverno; fi
  case "$KYVERNO" in /*) ;; */*) KYVERNO="$PWD/$KYVERNO" ;; *) KYVERNO="$(command -v "$KYVERNO" 2>/dev/null || true)" ;; esac
  export KYVERNO
  case "$KYVERNO" in
    */kyverno) PATH="${KYVERNO%/*}:$PATH"; export PATH ;;
    ?*) kyverno() { "$KYVERNO" "$@"; }; export -f kyverno ;;
  esac
}
kyverno_pick
kyverno_hint() { echo "README 'Kyverno CLI v1.19.2' 절차(릴리스 tarball → checksums.txt sha256 확인 성공 시에만 $(tilde "$STATE_DIR/bin")/kyverno 로 이동), 또는 KCA_KYVERNO=<v1.19.2 kyverno 경로>"; }
# 정확히 v1.19.2만 허용(출력·종료 코드가 버전마다 다름), 결과 버전은 kyv
kyverno_check() {
  [ -n "$KYVERNO" ] && [ -x "$KYVERNO" ] || die "kyverno 없음. 설치: $(kyverno_hint)"
  kyv="$("$KYVERNO" version 2>/dev/null | awk '/^Version:/{print $2; exit}')"
  [ "$kyv" = "$KYVERNO_WANT" ] || die "kyverno ${kyv:-버전 확인 실패} ($(tilde "$KYVERNO")), $KYVERNO_WANT 필요(v1.20 이상 사용 금지). 설치: $(kyverno_hint)"
}
docker_ok() { docker info >/dev/null 2>&1; }
require_docker() { docker_ok || die "Docker daemon 응답 없음. Docker 시작 후 재실행"; }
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
# 클러스터 상태: none(Docker·kind 없음 또는 클러스터 없음) | owned | foreign
cluster_state() {
  command -v kind >/dev/null 2>&1 && docker_ok || { echo none; return 0; }
  cluster_exists || { echo none; return 0; }
  ensure_kubeconfig
  if owned; then echo owned; else echo foreign; fi
}

# 초기화 단계 실패: 메시지 출력 후 1 반환. 호출부가 종료 상태를 확인(set -e·서브셸 여부와 무관)
rfail() { echo "ERROR: $*" >&2; return 1; }
# kubectl 실행 후 Warning 줄만 빼고 실패 시 메시지 반환
kq() { o="$(k "$@" 2>&1)" || { printf '%s\n' "$o" | grep -v '^Warning:' >&2; return 1; }; }
# 실습 Namespace 소유 확인: 없으면 0, 있고 라벨 맞으면 0, 라벨 없거나 다르면 1
ns_check() {
  n="$(k get namespace "$LAB" --ignore-not-found -o name)" || { rfail "Namespace 조회 실패"; return 1; }
  [ -z "$n" ] && return 0
  v="$(k get namespace "$LAB" -o jsonpath='{.metadata.labels.lecture\.kca/lab}')" || { rfail "Namespace 라벨 조회 실패"; return 1; }
  [ "$v" = "$LAB" ] || { rfail "Namespace $LAB 에 실습 라벨 없음, 건드리지 않음"; return 1; }
}
# 실습 외 리소스 탐지(삭제 전): 이 회차 라벨 값이 아닌 객체 중 기본 SA·root CA·이벤트 제외
foreign_left() {
  res="$(k api-resources --verbs=list,delete --namespaced -o name 2>/dev/null)" || { rfail "api-resources 조회 실패"; return 1; }
  for r in $res; do
    case "$r" in events|events.events.k8s.io) continue ;; esac
    o="$(k -n "$LAB" get "$r" -l "lecture.kca/lab!=$LAB" \
         -o jsonpath='{range .items[*]}{.metadata.name}{"\n"}{end}' 2>/dev/null)" \
      || { rfail "$r 조회 실패: $(k -n "$LAB" get "$r" -o name 2>&1 | grep -v '^Warning:' | head -2)"; return 1; }
    while read -r n; do
      [ -n "$n" ] || continue
      case "$r/$n" in serviceaccounts/default|configmaps/kube-root-ca.crt) continue ;; esac
      echo "$r/$n"
    done <<EOF_LIST
$o
EOF_LIST
  done
}
# 클러스터 시작 상태: Namespace kca26만(Pod 없음)
lab_base() {
  kq apply -f "$LAB_DIR/00-namespace.yaml" || { rfail "00-namespace.yaml 적용 실패"; return 1; }
  # 새 Namespace의 default ServiceAccount 생성 대기(없으면 Pod 생성이 serviceaccount not found로 실패), 최대 30초
  for _ in $(seq 1 15); do
    [ -n "$(k -n "$LAB" get serviceaccount default --ignore-not-found -o name --request-timeout=5s 2>/dev/null)" ] && return 0
    sleep 2
  done
  rfail "Namespace $LAB 의 default ServiceAccount 30초 내 생성 안 됨"
}
# 로컬 초기화: 6단계 보고서 폴더 out/ 삭제(과제 답안 answer/ 는 유지)
local_reset() {
  [ ! -L "$OUT_DIR" ] || { rfail "$OUT_DIR 가 심볼릭 링크, 건드리지 않음"; return 1; }
  rm -rf "${OUT_DIR:?}" || { rfail "$OUT_DIR 삭제 실패"; return 1; }
}
# 클러스터 초기화: 소유 확인 → 실습 외 리소스 확인(삭제 전) → Namespace 삭제(Pod 포함) → Namespace 다시 생성
#   단계마다 종료 상태 확인, 실패하면 다음 변경 전에 1 반환. 클러스터에 정책 없음(Kyverno 미설치)
lab_reset() {
  ns_check || return 1
  n="$(k get namespace "$LAB" --ignore-not-found -o name)" || { rfail "Namespace 조회 실패"; return 1; }
  if [ -n "$n" ]; then
    left="$(foreign_left)" || { rfail "실습 외 리소스 확인 실패, 아무것도 삭제하지 않음"; return 1; }
    [ -z "$left" ] || { rfail "Namespace $LAB 에 실습 외 리소스 존재, 아무것도 삭제하지 않음: $(echo $left)"; return 1; }
    kq delete namespace "$LAB" --wait=true || { rfail "Namespace 삭제 실패"; return 1; }
  fi
  lab_base
}
