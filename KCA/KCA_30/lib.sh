# KCA-30 실습 공통 설정·함수 (setup/verify/reset/teardown 에서 source)
# bash 3.2(macOS)·Linux 호환
LAB=kca30
# 소유 표식 주제: 같은 번호의 이전 주제 클러스터(2026-11-28 회차 재편 전 kca<NN>)를 구분
TOPIC=metrics
LAB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
STATE_DIR="${KCA_LAB_HOME:-$HOME/.kca-lab}"
# 상대 경로는 실행 위치 기준 절대 경로로 고정(이후 cd와 무관)
case "$STATE_DIR" in /*) ;; *) STATE_DIR="$PWD/${STATE_DIR#./}" ;; esac
NODE_IMAGE='kindest/node:v1.35.8@sha256:07b2536e30b803ed61d1677a79df6115f798ce64c80f9e22f6ed45afd09323c0'
WANT_KIND=v0.33.0
LABEL='lecture.kca/lab=kca30'

die()  { echo "ERROR: $*" >&2; exit 1; }
warn() { echo "WARN:  $*" >&2; }
info() { echo "==> $*"; }

# 기준: Kyverno v1.19.2 단일(레거시 ClusterPolicy 실행 최종 minor). v1.20 이상은 ClusterPolicy 미실행
mode_init() {
  case "${1:-}" in ''|legacy) ;; *) die "인자 없음(기준 v1.19.2 단일): $1" ;; esac
  MODE=legacy; CLUSTER=kca30; CHART=3.9.2; APP=v1.19.2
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
# 실습 Namespace 2개: kca30(ClusterPolicy 결과), kca30-skip(Namespace 범위 Policy·메트릭 exclude 대상)
LAB_NS="kca30 kca30-skip"
# 실습 Namespace 소유 확인: 없으면 통과, 있고 라벨 맞으면 통과, 라벨 없거나 다르면 1
ns_check() {
  for ns in $LAB_NS; do
    n="$(k get namespace "$ns" --ignore-not-found -o name)" || { rfail "Namespace $ns 조회 실패"; return 1; }
    [ -z "$n" ] && continue
    v="$(k get namespace "$ns" -o jsonpath='{.metadata.labels.lecture\.kca/lab}')" || { rfail "Namespace $ns 라벨 조회 실패"; return 1; }
    [ "$v" = "$LAB" ] || { rfail "Namespace $ns 에 실습 라벨 없음, 건드리지 않음"; return 1; }
  done
}
# 실습 외 리소스 탐지(삭제 전, Namespace 하나): 이 회차 라벨 값이 아닌 객체 중 기본 SA·root CA·이벤트·Kyverno 보고서 제외
#   실습 YAML은 Pod·Policy만 만들고 모두 실습 라벨을 붙임(ownerReferences 예외 없음)
foreign_left() {
  ns="$1"
  res="$(k api-resources --verbs=list,delete --namespaced -o name 2>/dev/null)" || { rfail "api-resources 조회 실패"; return 1; }
  for r in $res; do
    case "$r" in events|events.events.k8s.io) continue ;; esac
    o="$(k -n "$ns" get "$r" -l "$(foreign_sel "$r")" -o jsonpath='{range .items[*]}{.metadata.name}{"\n"}{end}' 2>/dev/null)" \
      || { rfail "$ns $r 조회 실패: $(k -n "$ns" get "$r" -o name 2>&1 | grep -v '^Warning:' | head -2)"; return 1; }
    for n in $o; do
      case "$r/$n" in serviceaccounts/default|configmaps/kube-root-ca.crt) continue ;; esac
      echo "$ns/$r/$n"
    done
  done
}
CHART_REPO=https://kyverno.github.io/kyverno/
# kubectl 실행 후 Warning 줄(deprecated 안내)만 빼고 실패 시 메시지 반환
kq() { o="$(k "$@" 2>&1)" || { printf '%s\n' "$o" | grep -v '^Warning:' >&2; return 1; }; }
# 서버 dry-run 전용 정책(저장 안 함): Kyverno 정책 webhook이 응답하면 성공
probe_policy() { printf '%s\n' 'apiVersion: kyverno.io/v1' 'kind: ClusterPolicy' 'metadata:' '  name: kca30-probe' 'spec:' '  rules:' \
  '    - name: probe' '      match:' '        any:' '          - resources:' '              kinds: ["ConfigMap"]' \
  '      validate:' '        failureAction: Audit' '        message: probe' '        pattern:' '          metadata:' '            name: "?*"'; }
# 실습 리소스 초기화: 소유 확인 → 실습 외 리소스 확인(삭제 전) → 실습 ClusterPolicy·Namespace 2개 삭제
#   → Kyverno values 기본값(사용자 values가 있을 때만 upgrade --reset-values) → admission·reports controller 재시작(설정·카운터 초기화) → webhook 응답 대기 → 빈 Namespace 2개
#   단계마다 종료 상태 확인, 실패하면 다음 변경 전에 1 반환
lab_reset() {
  ns_check || return 1
  have=""
  for ns in $LAB_NS; do
    n="$(k get namespace "$ns" --ignore-not-found -o name)" || { rfail "Namespace $ns 조회 실패"; return 1; }
    [ -z "$n" ] && continue
    have="$have $ns"
    left="$(foreign_left "$ns")" || { rfail "실습 외 리소스 확인 실패, 아무것도 삭제하지 않음"; return 1; }
    [ -z "$left" ] || { rfail "Namespace $ns 에 실습 외 리소스 존재, 아무것도 삭제하지 않음: $(echo $left)"; return 1; }
  done
  kq delete clusterpolicy -l "$LABEL" --ignore-not-found || { rfail "실습 ClusterPolicy 삭제 실패"; return 1; }
  for ns in $have; do
    kq delete namespace "$ns" --wait=true --timeout=180s || { rfail "Namespace $ns 삭제 실패"; return 1; }
  done
  v="$(h get values kyverno -n kyverno -o json 2>/dev/null)" || { rfail "helm get values 실패: helm status kyverno -n kyverno"; return 1; }
  case "$v" in null|'{}') ;; *)
    h upgrade kyverno kyverno --repo "$CHART_REPO" -n kyverno --version "$CHART" --reset-values \
      --wait --timeout 10m >/dev/null || { rfail "Kyverno values 초기화 실패: helm history kyverno -n kyverno"; return 1; } ;;
  esac
  # metricsExposure·bucket은 프로세스 시작 때만 읽고 카운터는 프로세스 메모리에 쌓임: values와 상관없이 항상
  #   admission·reports controller를 재시작해 chart 기본 설정·빈 카운터로 시작(setup의 --reset-values 뒤에도 같은 상태)
  kq -n kyverno rollout restart deploy/kyverno-admission-controller deploy/kyverno-reports-controller || { rfail "컨트롤러 재시작 실패"; return 1; }
  for d in kyverno-admission-controller kyverno-reports-controller; do
    kq -n kyverno rollout status "deploy/$d" --timeout=180s || { rfail "$d 재시작 대기 실패"; return 1; }
  done
  k -n kyverno wait --for=condition=Available deploy --all --timeout=180s >/dev/null || { rfail "Kyverno 컨트롤러 준비 안 됨: kubectl -n kyverno get pods"; return 1; }
  # 재시작 직후 Service 엔드포인트 반영 전에는 webhook 호출 실패. 정책이 없으면 Pod 요청은 Kyverno를 거치지 않으므로
  #   정책 검증 webhook을 지나는 정책 서버 dry-run으로 확인: 2초 간격 3회 연속 성공까지 최대 120초
  okw=0; n=0; end=$((SECONDS+120))
  while [ "$SECONDS" -lt "$end" ]; do
    if probe_policy | k apply --dry-run=server --request-timeout=10s -f - >/dev/null 2>&1; then n=$((n+1)); else n=0; fi
    [ "$n" -lt 3 ] || { okw=1; break; }
    sleep 2
  done
  [ "$okw" = 1 ] || { rfail "Kyverno webhook 120초 내 응답 없음: kubectl -n kyverno get pods"; return 1; }
  kq apply -f "$LAB_DIR/00-namespace.yaml" || { rfail "00-namespace.yaml 적용 실패"; return 1; }
  # 새 Namespace의 default ServiceAccount 생성 대기(없으면 Pod 생성 실패), 최대 30초
  for ns in $LAB_NS; do
    okd=0
    for _ in $(seq 1 15); do
      [ -n "$(k -n "$ns" get serviceaccount default --ignore-not-found -o name --request-timeout=5s 2>/dev/null)" ] && { okd=1; break; }
      sleep 2
    done
    [ "$okd" = 1 ] || { rfail "Namespace $ns 의 default ServiceAccount 30초 내 생성 안 됨"; return 1; }
  done
}
