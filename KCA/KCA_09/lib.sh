# KCA-09 실습 공통 설정·함수 (setup/verify/reset/teardown 에서 source)
# bash 3.2(macOS)·Linux 호환
LAB=kca09
# 소유 표식 주제: 같은 번호의 이전 주제 클러스터(2026-11-28 회차 재편 전 kca<NN>)를 구분
TOPIC=upgrade
LAB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
STATE_DIR="${KCA_LAB_HOME:-$HOME/.kca-lab}"
# 상대 경로는 실행 위치 기준 절대 경로로 고정(이후 cd와 무관)
case "$STATE_DIR" in /*) ;; *) STATE_DIR="$PWD/${STATE_DIR#./}" ;; esac
NODE_IMAGE='kindest/node:v1.35.8@sha256:07b2536e30b803ed61d1677a79df6115f798ce64c80f9e22f6ed45afd09323c0'
WANT_KIND=v0.33.0
LABEL='lecture.kca/lab=kca09'
# 실습 Namespace(문항 KCA-D2-048과 같은 이름)
NS=kca09-app

die()  { echo "ERROR: $*" >&2; exit 1; }
warn() { echo "WARN:  $*" >&2; }
info() { echo "==> $*"; }

# 기준: Kyverno v1.19.2 단일(레거시 ClusterPolicy 실행 최종 minor). v1.20 이상은 ClusterPolicy 미실행
# 09만 시작 버전 v1.18.2(chart 3.8.2)로 설치하고 실습에서 v1.19.2(chart 3.9.2)로 업그레이드
mode_init() {
  case "${1:-}" in ''|legacy) ;; *) die "인자 없음(기준 v1.19.2 단일): $1" ;; esac
  MODE=legacy; CLUSTER=kca09; CHART=3.9.2; APP=v1.19.2; CHART0=3.8.2; APP0=v1.18.2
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
  n="$(k get namespace "$NS" --ignore-not-found -o name)" || { rfail "Namespace 조회 실패"; return 1; }
  [ -z "$n" ] && return 0
  v="$(k get namespace "$NS" -o jsonpath='{.metadata.labels.lecture\.kca/lab}')" || { rfail "Namespace 라벨 조회 실패"; return 1; }
  [ "$v" = "$LAB" ] || { rfail "Namespace $NS 에 실습 라벨 없음, 건드리지 않음"; return 1; }
}
# 실습 라벨 워크로드의 하위 객체(ownerReferences UID 연쇄)
lab_uids() {
  u="$(k -n "$NS" get deployment -l "$LABEL" -o jsonpath='{range .items[*]}{.metadata.uid}{" "}{end}')" || { rfail "실습 워크로드 조회 실패"; return 1; }
  r="$(k -n "$NS" get replicaset -o jsonpath='{range .items[*]}{.metadata.uid}{"|"}{.metadata.ownerReferences[0].uid}{"\n"}{end}')" || { rfail "ReplicaSet 조회 실패"; return 1; }
  for line in $r; do o="${line#*|}"; case " $u " in *" $o "*) [ -n "$o" ] && u="$u ${line%%|*}" ;; esac; done
  echo "$u"
}
# 실습 외 리소스 탐지(삭제 전): 이 회차 라벨 값이 아닌 객체 중 기본 SA·root CA·이벤트·Kyverno 보고서·실습 워크로드 하위 객체 제외
foreign_left() {
  u="$(lab_uids)" || return 1; uids=" $u "
  res="$(k api-resources --verbs=list,delete --namespaced -o name 2>/dev/null)" || { rfail "api-resources 조회 실패"; return 1; }
  for r in $res; do
    case "$r" in events|events.events.k8s.io) continue ;; esac
    o="$(k -n "$NS" get "$r" -l "$(foreign_sel "$r")" \
         -o jsonpath='{range .items[*]}{.metadata.name}{"|"}{.metadata.ownerReferences[0].uid}{"\n"}{end}' 2>/dev/null)" \
      || { rfail "$r 조회 실패: $(k -n "$NS" get "$r" -o name 2>&1 | grep -v '^Warning:' | head -2)"; return 1; }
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
CHART_REPO=https://kyverno.github.io/kyverno/
# 시작 상태(문항 KCA-D2-048 전제): chart 3.8.2 + 사용자 values 3개
START_SET="--set admissionController.replicas=2 --set features.policyExceptions.enabled=true --set features.policyExceptions.namespace=kca09-exc"
START_JSON='{"admissionController":{"replicas":2},"features":{"policyExceptions":{"enabled":true,"namespace":"kca09-exc"}}}'
# 실습·과제가 실습 폴더에 만드는 백업 파일(reset이 지움). 학습자 답안 d2-048-values.yaml은 지우지 않음
BACKUPS="backup-values.yaml backup-cpol.yaml d2-048-values-before.yaml d2-048-cpol-backup.yaml"
# 실습 리포트 판정: Deployment web 리포트 한 줄
REPORT_JP='{range .items[?(@.scope.kind=="Deployment")]}{.scope.name}{" "}{.results[*].policy}={.results[*].result}{"\n"}{end}'
# kubectl 실행 후 Warning 줄(deprecated 안내)만 빼고 실패 시 메시지 반환
kq() { o="$(k "$@" 2>&1)" || { printf '%s\n' "$o" | grep -v '^Warning:' >&2; return 1; }; }
# Kyverno 시작 상태: chart 3.8.2·values 3개가 아니면 그 상태로 설치(업그레이드 뒤면 3.8.2로 되돌림)
#   CRD 저장 버전이 3.8.2·3.9.2 모두 같아(kyverno.io/v1 storage) chart 되돌리기로 CRD도 3.8.2 정의로 돌아감
kyverno_start() {
  rel="$(h list -n kyverno --filter '^kyverno$' -o json 2>&1)" || { rfail "helm list 실패: $rel"; return 1; }
  vals=""
  case "$rel" in *'"status":"deployed"'*) case "$rel" in *'"chart":"kyverno-'"$CHART0"'"'*)
    vals="$(h get values kyverno -n kyverno -o json 2>/dev/null | tr -d ' \n')" || vals="" ;; esac ;; esac
  if [ "$vals" != "$START_JSON" ]; then
    # 되돌리기 전 확인: Kyverno CRD의 storedVersions가 모두 3.8.2 CRD의 저장 버전(v1·v2·v1alpha2·v1beta1·v2beta1) 안
    #   3.8.2·3.9.2 CRD 22개는 버전 목록·저장 버전이 같음(렌더링 비교). 다르면 되돌리지 않고 클러스터 재생성 안내
    sv="$(k get crd -o jsonpath='{range .items[*]}{.metadata.name}{" "}{.status.storedVersions[*]}{"\n"}{end}' 2>&1)" \
      || { rfail "CRD storedVersions 조회 실패: $sv"; return 1; }
    bad="$(printf '%s\n' "$sv" | awk '$1 ~ /(kyverno\.io|wgpolicyk8s\.io)$/ { for (i=2;i<=NF;i++) if ($i !~ /^(v1|v2|v1alpha2|v1beta1|v2beta1)$/) print $1 "=" $i }')"
    [ -z "$bad" ] || { rfail "3.8.2 CRD에 없는 저장 버전: $bad. ./teardown.sh 후 ./setup.sh"; return 1; }
    # START_SET은 공백 분리 인자(값에 공백 없음)
    h upgrade --install kyverno kyverno --repo "$CHART_REPO" -n kyverno --create-namespace --version "$CHART0" \
      --reset-values $START_SET --wait --timeout 10m >/dev/null \
      || { rfail "Kyverno $APP0(chart $CHART0) 설치 실패: helm history kyverno -n kyverno"; return 1; }
  fi
  # 업그레이드 hook Job(실습 6단계 확인 대상)은 시작 상태에 남기지 않음
  kq -n kyverno delete job kyverno-migrate-resources --ignore-not-found || { rfail "migrate Job 삭제 실패"; return 1; }
  img="$(k -n kyverno get deploy kyverno-admission-controller -o jsonpath='{.spec.template.spec.containers[?(@.name=="kyverno")].image}')" \
    || { rfail "admission controller 조회 실패"; return 1; }
  case "$img" in *":$APP0") echo "    $img" ;; *) rfail "Kyverno 이미지 $img, 기대 $APP0"; return 1 ;; esac
}
# 서버 dry-run 전용 정책(저장 안 함): Kyverno 정책 webhook이 응답하면 성공
probe_policy() { printf '%s\n' 'apiVersion: kyverno.io/v1' 'kind: ClusterPolicy' 'metadata:' '  name: kca09-probe' 'spec:' '  rules:' \
  '    - name: probe' '      match:' '        any:' '          - resources:' '              kinds: ["ConfigMap"]' \
  '      validate:' '        failureAction: Audit' '        message: probe' '        pattern:' '          metadata:' '            name: "?*"'; }
# 정책 webhook 대기: 전체 120초 마감(SECONDS 기준), 요청마다 남은 시간(1초 이상) 안에서 최대 10초
#   정책 검증 webhook 구성이 등록된 뒤의 서버 dry-run 성공만 인정
wait_policy_webhook() {
  okp=0; last=""; end=$((SECONDS+120))
  while :; do
    rt=$((end-SECONDS)); [ "$rt" -ge 1 ] || break; [ "$rt" -le 10 ] || rt=10
    if last="$(k get validatingwebhookconfiguration kyverno-policy-validating-webhook-cfg -o name --request-timeout=${rt}s 2>&1)" \
       && last="$(probe_policy | k apply --dry-run=server --request-timeout=${rt}s -f - 2>&1)"; then okp=1; break; fi
    [ $((end-SECONDS)) -gt 3 ] || break
    sleep 3
  done
  [ "$okp" = 1 ] || { rfail "정책 webhook 120초 내 응답 없음. 마지막 오류: $last
  확인: source ./env.sh && kubectl -n kyverno get pods"; return 1; }
}
# 실습 시작 리소스: Namespace → 정책 Ready → Deployment web → Deployment 리포트 fail (최대 180초)
lab_start() {
  kq apply -f "$LAB_DIR/00-namespace.yaml" || { rfail "Namespace 생성 실패"; return 1; }
  kq apply -f "$LAB_DIR/10-cpol-require-team.yaml" || { rfail "ClusterPolicy 생성 실패"; return 1; }
  kq wait --for=condition=Ready clusterpolicy/kca09-require-team --timeout=60s || { rfail "ClusterPolicy Ready 대기 실패"; return 1; }
  kq apply -f "$LAB_DIR/11-deploy-web.yaml" || { rfail "Deployment web 생성 실패"; return 1; }
  kq -n "$NS" rollout status deploy/web --timeout=180s || { rfail "Deployment web 준비 실패"; return 1; }
  rep=""; end=$((SECONDS+180))
  while [ "$SECONDS" -lt "$end" ]; do
    rep="$(k -n "$NS" get policyreport -o jsonpath="$REPORT_JP" 2>/dev/null)" || rep=""
    [ "$rep" = "web kca09-require-team=fail" ] && { echo "    $rep"; return 0; }
    sleep 3
  done
  rfail "180초 안에 Deployment web PolicyReport 결과 없음(현재: ${rep:-없음})"
}
# 실습 리소스 삭제(소유·실습 외 리소스 확인 뒤): 라벨 정책·Namespace·백업 파일
lab_clean() {
  ns_check || return 1
  n="$(k get namespace "$NS" --ignore-not-found -o name)" || { rfail "Namespace 조회 실패"; return 1; }
  if [ -n "$n" ]; then
    left="$(foreign_left)" || { rfail "실습 외 리소스 확인 실패, 아무것도 삭제하지 않음"; return 1; }
    [ -z "$left" ] || { rfail "Namespace $NS 에 실습 외 리소스 존재, 아무것도 삭제하지 않음: $(echo $left)"; return 1; }
  fi
  # Kyverno 설치 전(setup 중단 뒤 재실행)이면 ClusterPolicy 종류 없음
  c="$(k get crd clusterpolicies.kyverno.io --ignore-not-found -o name 2>&1)" || { rfail "CRD 조회 실패: $c"; return 1; }
  if [ -n "$c" ]; then
    kq delete clusterpolicy -l "$LABEL" --ignore-not-found || { rfail "ClusterPolicy 삭제 실패"; return 1; }
  fi
  kq delete namespace -l "$LABEL" --ignore-not-found --wait=true || { rfail "실습 Namespace 삭제 실패"; return 1; }
  for f in $BACKUPS; do rm -f "${LAB_DIR:?}/$f" || { rfail "백업 파일 삭제 실패: $f"; return 1; }; done
}
# 초기화: 실습 리소스 삭제 → Kyverno 시작 상태(chart 3.8.2·values 3개) → webhook 대기 → 시작 리소스·리포트
#   단계마다 종료 상태 확인, 실패하면 다음 변경 전에 1 반환
lab_reset() {
  lab_clean || return 1
  kyverno_start || return 1
  wait_policy_webhook || return 1
  lab_start
}
