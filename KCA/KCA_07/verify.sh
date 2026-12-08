#!/usr/bin/env bash
# usage: ./verify.sh
# 실습 리소스를 초기화(reset: 정책·ClusterRole·Namespace 삭제, Kyverno values 기본값)한 뒤 가이드 전 단계(0~9)·과제를 자동 실행하고 단계별 PASS/FAIL 판정
# 과제 KCA-D2-028: KCA_Q028_FILE=<내 답안 YAML> ./verify.sh (없으면 exams 풀이, 학습자 패키지에는 없음 → SKIP)
set -uo pipefail
. "$(dirname "$0")/lib.sh"
mode_init "${1:-}"
( require_owned_cluster ) || exit 1
ensure_kubeconfig
owned || { echo "STOP: $(owner_hint)"; exit 1; }
export KUBECONFIG="$KCFG"
[ "$(kubectl config current-context)" = "$CTX" ] || { echo "STOP: 전용 kubeconfig context 불일치"; exit 1; }
# 답안 경로: 호출 위치 기준 상대 경로가 있으면 절대 경로로 고정(없으면 실습 폴더 기준)
case "${KCA_Q028_FILE:-}" in ''|/*) ;; *) [ -f "$KCA_Q028_FILE" ] && KCA_Q028_FILE="$PWD/$KCA_Q028_FILE" ;; esac
cd "$LAB_DIR"
echo "초기화: 실습 정책·ClusterRole·Namespace 삭제, Kyverno values 기본값, 빈 Namespace"
( lab_reset ) || { echo "STOP: reset 실패"; exit 1; }

pass=0; fail=0
ok()  { echo "PASS: $1"; pass=$((pass+1)); }
ng()  { echo "FAIL: $1"; fail=$((fail+1)); }
step() { echo; echo "## $1"; echo "\$ $2"; out="$(eval "$2" 2>&1)"; rc=$?; echo "$out"; }
expect() { printf '%s\n' "$out" | grep -qE -- "$1" && ok "$1" || ng "$1"; }
reject() { printf '%s\n' "$out" | grep -qE -- "$1" && ng "없어야 함: $1" || ok "없음: $1"; }
count()  { c="$(printf '%s\n' "$out" | grep -cE -- "$2")"; [ "$c" -eq "$1" ] && ok "$1줄: $2" || ng "$1줄 아님($c): $2"; }
rc_is()  { [ "$rc" "$1" 0 ] && ok "exit $rc" || ng "exit $rc"; }
# lines_are "<기대>": 출력 줄을 공백으로 이은 값이 기대와 같음(순서 포함)
lines_are() { j="$(printf '%s\n' "$out" | tr '\n' ' ' | sed 's/ *$//')"; [ "$j" = "$1" ] && ok "줄 순서: $1" || ng "줄 순서: $1 (실제: $j)"; }
# release revision(helm list -o json): reset의 values 초기화 upgrade로 1보다 클 수 있어 기준값에서 증가로 판정
rev() { helm list -n kyverno -o json 2>/dev/null | grep -oE '"revision":"?[0-9]+' | grep -oE '[0-9]+$'; }
# settle <정규식> <명령>: RBAC 집계·webhook 재기동 반영까지 재시도(2초 간격 최대 60초), 최종 출력은 다음 step이 다시 판정
settle() { for _ in $(seq 1 30); do o="$(eval "$2" 2>&1)"; printf '%s' "$o" | grep -qE -- "$1" && return 0; sleep 2; done; echo "WARN: 반영 대기 시간 초과: $2"; }
R=https://kyverno.github.io/kyverno/
SRC="'^# Source: kyverno/templates/[a-z-]+/deployment.yaml|--(enablePolicyException|exceptionNamespace)'"
ARGS() { echo "kubectl -n kyverno get deploy kyverno-$1-controller -o jsonpath='{.spec.template.spec.containers[0].args}' | tr ',' '\\n' | grep -E 'enablePolicyException|exceptionNamespace|webhookTimeout'"; }
BG=system:serviceaccount:kyverno:kyverno-background-controller
CL=system:serviceaccount:kyverno:kyverno-cleanup-controller
CANI_SA="for v in get create patch; do kubectl auth can-i \"\$v\" serviceaccounts --all-namespaces --as=$BG; done"

r0="$(rev)"; case "$r0" in ''|*[!0-9]*) echo "STOP: helm release revision 확인 실패"; exit 1 ;; esac
# 0: 기본 values → admission controller args (적용 전)
step 0a "helm get values kyverno -n kyverno"
rc_is -eq; expect '^USER-SUPPLIED VALUES:'; expect '^null$'
step 0b "$(ARGS admission)"
rc_is -eq; expect '"--enablePolicyException=false"'; reject 'exceptionNamespace'; reject 'webhookTimeout'
# 1: values 바꿔 렌더링만(클러스터 미변경): 어떤 Deployment args가 바뀌나
step 1a "helm template kyverno kyverno --repo $R --version 3.9.2 -n kyverno | grep -E -- $SRC"
rc_is -eq; count 3 '^ +- --enablePolicyException=false$'; reject 'exceptionNamespace'
step 1b "helm template kyverno kyverno --repo $R --version 3.9.2 -n kyverno -f 01-values-pe.yaml | grep -E -- $SRC"
rc_is -eq; count 3 '^ +- --enablePolicyException=true$'; count 3 '^ +- --exceptionNamespace=kca07-exceptions$'
c="$(printf '%s\n' "$out" | grep -A1 'cleanup-controller/deployment.yaml' | tail -1)"
case "$c" in *reports-controller/deployment.yaml) ok "cleanup-controller args 없음" ;; *) ng "cleanup-controller 다음 줄: $c" ;; esac
# 2: helm upgrade로 적용 → Deployment args 변경 (적용 후, 0 ↔ 2)
step 2a "helm upgrade kyverno kyverno --repo $R --version 3.9.2 -n kyverno -f 01-values-pe.yaml --wait --timeout 10m >/dev/null && helm get values kyverno -n kyverno && helm list -n kyverno"
rc_is -eq; expect '^    enabled: true$'; expect '^    namespace: kca07-exceptions$'; expect "^kyverno[[:space:]]+kyverno[[:space:]]+$((r0+1))[[:space:]].*deployed[[:space:]]+kyverno-3.9.2[[:space:]]+v1.19.2"
step 2b "$(ARGS admission)"
rc_is -eq; expect '"--enablePolicyException=true"'; expect '"--exceptionNamespace=kca07-exceptions"'
step 2c "kubectl -n kyverno get deploy kyverno-cleanup-controller -o jsonpath='{.spec.template.spec.containers[0].args}' | tr ',' '\\n' | grep -c Exception"
expect '^0$'; reject '[Ee]rror'
# 3: values 전용 키가 없는 플래그는 extraArgs로: 메인 컨테이너만 (init 컨테이너 그대로)
step 3a "helm upgrade kyverno kyverno --repo $R --version 3.9.2 -n kyverno -f 02-values-extraargs.yaml --wait --timeout 10m >/dev/null && helm list -n kyverno"
rc_is -eq; expect "^kyverno[[:space:]]+kyverno[[:space:]]+$((r0+2))[[:space:]].*deployed"
step 3b "$(ARGS admission)"
rc_is -eq; expect '"--webhookTimeout=15"'; expect '"--enablePolicyException=true"'
step 3c "kubectl -n kyverno get deploy kyverno-admission-controller -o jsonpath='{.spec.template.spec.initContainers[0].name}{\" \"}{.spec.template.spec.initContainers[0].args}'"
rc_is -eq; expect '^kyverno-pre \['; reject 'webhookTimeout'
# 4: aggregationRule · background controller 기본 ServiceAccount 권한(view 바인딩 get만)
step 4a "kubectl get clusterrole kyverno:background-controller -o jsonpath='{.aggregationRule.clusterRoleSelectors[0].matchLabels}'"
rc_is -eq; expect 'rbac.kyverno.io/aggregate-to-background-controller":"true"'
step 4b "$CANI_SA"
lines_are "yes no no"
# 5: 권한 없이 generate 정책 → 정책 검증 webhook이 생성 거부 (적용 전)
settle 'requires permissions|created' "kubectl apply --dry-run=server --request-timeout=10s -f 11-cpol-gen-sa.yaml"
step 5 "kubectl apply -f 11-cpol-gen-sa.yaml"
rc_is -ne; expect 'kyverno-background-controller requires permissions create,patch for resource v1/ServiceAccount'; reject 'kca07-gen-sa created'
# 6: 라벨 단 ClusterRole → kyverno:background-controller에 집계
step 6a "kubectl apply -f 10-clusterrole-bg-sa.yaml"
rc_is -eq; expect 'clusterrole.rbac.authorization.k8s.io/kca07:bg-serviceaccounts created'
settle '^yes yes yes $' "$CANI_SA | tr '\\n' ' '"
step 6b "$CANI_SA"
lines_are "yes yes yes"
step 6c "kubectl get clusterrole kyverno:background-controller -o yaml | grep -A4 -- '- serviceaccounts'"
rc_is -eq; expect '^ *- serviceaccounts$'; expect '^ *- create$'; expect '^ *- patch$'
# 7: 같은 정책 다시 → 생성·Ready, 라벨 Namespace 생성 → ServiceAccount 생성 (적용 후, 5 ↔ 7)
settle 'created' "kubectl apply --dry-run=server --request-timeout=10s -f 11-cpol-gen-sa.yaml"
step 7a "kubectl apply -f 11-cpol-gen-sa.yaml && kubectl wait --for=condition=Ready clusterpolicy/kca07-gen-sa --timeout=60s"
rc_is -eq; expect 'clusterpolicy.kyverno.io/kca07-gen-sa created'; expect 'condition met'
step 7b "kubectl apply -f 12-ns-team.yaml && kubectl -n kca07-team-a wait --for=create serviceaccount/kca07-bot --timeout=60s && kubectl -n kca07-team-a get serviceaccount"
rc_is -eq; expect 'namespace/kca07-team-a created'; expect '^kca07-bot '; expect '^default '
# 8: cleanup controller 권한 없이 ClusterCleanupPolicy → 생성 거부 (적용 전)
step 8a "kubectl apply -f 20-cm-tmp.yaml && kubectl auth can-i delete configmaps --all-namespaces --as=$CL"
expect 'configmap/tmp-cm created'; expect '^no$'
step 8b "kubectl apply -f 22-ccpol-cm.yaml"
rc_is -ne; expect 'has no permission to delete kind ConfigMap'; reject 'kca07-clean-tmp created'
# 9: cleanup ClusterRole 집계 → 정책 생성 → 스케줄(매분)에 ConfigMap 삭제 (적용 후, 8 ↔ 9)
step 9a "kubectl apply -f 21-clusterrole-cleanup-cm.yaml"
rc_is -eq; expect 'clusterrole.rbac.authorization.k8s.io/kca07:cleanup-configmaps created'
settle '^yes$' "kubectl auth can-i delete configmaps --all-namespaces --as=$CL"
settle 'created' "kubectl apply --dry-run=server --request-timeout=10s -f 22-ccpol-cm.yaml"
step 9b "kubectl auth can-i delete configmaps --all-namespaces --as=$CL && kubectl apply -f 22-ccpol-cm.yaml"
rc_is -eq; expect '^yes$'; expect 'clustercleanuppolicy.kyverno.io/kca07-clean-tmp created'
step 9c "kubectl -n kca07 wait --for=delete configmap/tmp-cm --timeout=150s && kubectl -n kca07 get configmap -l lecture.kca/tmp=true"
rc_is -eq; expect 'No resources found in kca07 namespace'

# 실습형 문항 KCA-D2-028: 학습자 답안(KCA_Q028_FILE) 또는 풀이 파일 판정, 문서를 종류별로 나눠 ClusterRole → ClusterPolicy → Namespace 순서
SOL="${KCA_Q028_FILE:-../../exams/items/KCA-D2-028.solution.yaml}"
# doc <kind>: 여러 문서 YAML에서 그 종류 문서만 출력
doc() { awk -v k="kind: $1" '
  /^---[[:space:]]*$/ { if (hit) printf "%s", buf; buf=""; hit=0; next }
  { buf = buf $0 "\n"; if ($0 == k) hit=1 }
  END { if (hit) printf "%s", buf }' "$SOL"; }
CANI_SEC="for v in get create patch; do kubectl auth can-i \"\$v\" secrets --all-namespaces --as=$BG; done"
if [ -f "$SOL" ]; then
  # 문항 전제(chart 기본 RBAC): 실습 6·9단계 ClusterRole 삭제
  for kd in ClusterRole ClusterPolicy Namespace; do
    c="$(doc "$kd" | grep -c "^kind: $kd$")"; [ "$c" -eq 1 ] && ok "답안 $kd 문서 1개" || ng "답안 $kd 문서 $c개(1개 필요)"
  done
  step Q028 "kubectl delete clusterrole -l $LABEL"
  rc_is -eq; expect 'kca07:bg-serviceaccounts" deleted'; expect 'kca07:cleanup-configmaps" deleted'
  # 음성: ClusterRole 전 정책 → 거부
  step Q028a "doc ClusterPolicy | kubectl apply -f -"
  rc_is -ne; expect 'kyverno-background-controller requires permissions get,create,patch for resource'
  step Q028b "doc ClusterRole | kubectl apply -f -"
  rc_is -eq; expect "clusterrole.rbac.authorization.k8s.io/$Q028_CR created"
  settle '^yes yes yes $' "$CANI_SEC | tr '\\n' ' '"
  step Q028c "$CANI_SEC"
  lines_are "yes yes yes"
  step Q028d "kubectl get clusterrole -l rbac.kyverno.io/aggregate-to-background-controller=true -o name"
  rc_is -eq; expect "^clusterrole.rbac.authorization.k8s.io/$Q028_CR$"; count 1 '^clusterrole'
  settle 'created' "doc ClusterPolicy | kubectl apply --dry-run=server --request-timeout=10s -f -"
  step Q028e "doc ClusterPolicy | kubectl apply -f - && kubectl wait --for=condition=Ready clusterpolicy/$Q028_CPOL --timeout=60s"
  rc_is -eq; expect 'condition met'
  step Q028f "kubectl get clusterpolicy $Q028_CPOL -o jsonpath='{.status.conditions[?(@.type==\"Ready\")].status}'"
  rc_is -eq; expect '^True$'
  step Q028g "doc Namespace | kubectl apply -f - && kubectl -n d2-028-a wait --for=create secret/exam-token --timeout=60s >/dev/null && kubectl -n d2-028-a get secret exam-token -o jsonpath='{.data.token}'"
  rc_is -eq; expect 'ZDItMDI4$'
  # Kyverno ClusterRole 미수정: 기본 core 규칙에 secrets 없음
  step Q028h "kubectl get clusterrole kyverno:background-controller:core -o jsonpath='{.rules[*].resources}'"
  rc_is -eq; reject 'secrets'
elif [ -n "${KCA_Q028_FILE:-}" ]; then
  ng "KCA_Q028_FILE 없음: $KCA_Q028_FILE"
else
  echo; echo "SKIP: 문항 풀이 파일 없음(학습자 패키지), KCA-D2-028 판정 생략"
fi
echo; echo "RESULT pass=$pass fail=$fail"
echo "실습 리소스는 남겨 둠. 초기화: ./reset.sh"
[ "$fail" -eq 0 ]
