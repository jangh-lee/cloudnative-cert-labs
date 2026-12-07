#!/usr/bin/env bash
# usage: ./verify.sh
# 실습 리소스를 초기화(reset)한 뒤 가이드 전 단계(0~8)를 자동 실행하고 단계별 PASS/FAIL 판정
set -uo pipefail
. "$(dirname "$0")/lib.sh"
mode_init "${1:-}"
( require_owned_cluster ) || exit 1
ensure_kubeconfig
owned || { echo "STOP: $(owner_hint)"; exit 1; }
export KUBECONFIG="$KCFG"
[ "$(kubectl config current-context)" = "$CTX" ] || { echo "STOP: 전용 kubeconfig context 불일치"; exit 1; }
cd "$LAB_DIR"
echo "초기화: 실습 리소스 삭제 후 빈 Namespace"
( lab_reset ) || { echo "STOP: reset 실패"; exit 1; }

pass=0; fail=0
ok()  { echo "PASS: $1"; pass=$((pass+1)); }
ng()  { echo "FAIL: $1"; fail=$((fail+1)); }
step() { echo; echo "## $1"; echo "\$ $2"; out="$(eval "$2" 2>&1)"; rc=$?; echo "$out"; }
expect() { printf '%s' "$out" | grep -qE -- "$1" && ok "$1" || ng "$1"; }
reject() { printf '%s' "$out" | grep -qE -- "$1" && ng "없어야 함: $1" || ok "없음: $1"; }
rc_is()  { [ "$rc" "$1" 0 ] && ok "exit $rc" || ng "exit $rc"; }
# poll <정규식> <명령> [초]: 기본 60초 안에 출력이 정규식과 일치할 때까지 재시도
poll() { n=$(( ${3:-60} / 2 )); for _ in $(seq 1 $n); do out="$(eval "$2" 2>&1)"; rc=$?; [ "$rc" -eq 0 ] && printf '%s' "$out" | grep -qE -- "$1" && break; sleep 2; done
         echo "\$ $2"; echo "$out"; rc_is -eq; expect "$1"; }
DEP="kubectl -n kyverno get deploy -o custom-columns='NAME:.metadata.name,COMPONENT:.metadata.labels.app\\.kubernetes\\.io/component,SA:.spec.template.spec.serviceAccountName'"
SVC="kubectl -n kyverno get svc kyverno-svc kyverno-cleanup-controller -o custom-columns='SERVICE:.metadata.name,SELECTOR:.spec.selector.app\\.kubernetes\\.io/component'"
WHS="kubectl get validatingwebhookconfiguration kyverno-resource-validating-webhook-cfg kyverno-cleanup-validating-webhook-cfg -o custom-columns='WEBHOOKCONFIG:.metadata.name,SERVICE:.webhooks[0].clientConfig.service.name'"
EV="kubectl -n kca04 get events --field-selector reason=PolicyViolation -o custom-columns='POD:.involvedObject.name,COMPONENT:.reportingComponent' --no-headers | sort -u"
BGLOG="kubectl -n kyverno logs deploy/kyverno-background-controller --since=5m | tr -d '\\033' | sed -E 's/\\[[0-9;]*m//g' | grep 'policy=kca04-generate-defaults' | sed -E 's/.*T([0-9:]+)Z .* > (.*) logger=background .*/\\1 · \\2/' | tail -n 2"
IMG="kubectl -n kyverno get deploy -o custom-columns='NAME:.metadata.name,IMAGE:.spec.template.spec.containers[0].image'"

# 0: 컨트롤러 Deployment 4개
step 0 "kubectl -n kyverno get deploy"
rc_is -eq
for d in admission background cleanup reports; do expect "^kyverno-$d-controller +1/1 "; done
step 0b "$DEP"
for d in admission background cleanup reports; do expect "^kyverno-$d-controller +$d-controller +kyverno-$d-controller$"; done
# 1: webhook → Service → Deployment
step 1 "$WHS"
rc_is -eq; expect '^kyverno-resource-validating-webhook-cfg +kyverno-svc$'; expect '^kyverno-cleanup-validating-webhook-cfg +kyverno-cleanup-controller$'
step 1b "$SVC"
expect '^kyverno-svc +admission-controller$'; expect '^kyverno-cleanup-controller +cleanup-controller$'
# 2: 정책 없이 web, 보고서 없음
step 2 "kubectl apply -f 01-pod-web.yaml && kubectl -n kca04 wait --for=condition=Ready pod/web --timeout=120s && kubectl -n kca04 get polr"
rc_is -eq; expect 'pod/web created'; expect 'condition met'; expect 'No resources found'
# 3: Audit 정책 → 기존 web을 reports controller(background scan)가 보고
step 3 "kubectl apply -f 02-cpol-require-team.yaml && kubectl wait --for=condition=Ready clusterpolicy/kca04-require-team --timeout=60s"
rc_is -eq; expect 'condition met'
echo; echo "## 3b"
poll 'Pod +web +0 +1 ' "kubectl -n kca04 get polr"
poll '^web +kyverno-scan$' "$EV"
# 4: 새 Pod api → admission controller가 판정(Audit라 생성)
step 4 "kubectl apply -f 03-pod-api.yaml"
rc_is -eq; expect 'pod/api created'
echo; echo "## 4b"
poll '^api +kyverno-admission$' "$EV"
expect '^web +kyverno-scan$'
# 5: generate → background controller
step 5 "kubectl -n kca04 get configmap"
rc_is -eq; expect '^kube-root-ca.crt'; reject 'kca04-defaults'
step 5b "kubectl apply -f 04-cpol-generate-defaults.yaml && kubectl wait --for=condition=Ready clusterpolicy/kca04-generate-defaults --timeout=60s && kubectl apply -f 05-namespace-gen.yaml"
rc_is -eq; expect 'namespace/kca04-gen created'
echo; echo "## 5c"
poll '^kca04-defaults ' "kubectl -n kca04-gen get configmap"
step 5d "kubectl -n kca04-gen get configmap kca04-defaults -o jsonpath='{.metadata.labels.app\\.kubernetes\\.io/managed-by} {.metadata.labels.generate\\.kyverno\\.io/policy-name} {.data.owner}{\"\\n\"}'"
expect '^kyverno kca04-generate-defaults platform$'
echo; echo "## 5e"
poll 'created generate target resource' "$BGLOG"
expect 'start processing UR'
# 6: 권한 없는 CleanupPolicy → cleanup controller webhook이 거부
step 6 "kubectl apply -f 07-configmap-temp.yaml && kubectl apply -f 08-cleanpol-temp.yaml"
rc_is -ne; expect 'configmap/temp created'; expect 'admission webhook "kyverno-cleanup-controller.kyverno.svc" denied the request'; expect 'has no permission to delete kind ConfigMap'
# 7: ClusterRole 추가 → 정책 생성 → 다음 실행 시각에 temp 삭제
step 7 "kubectl apply -f 06-clusterrole-cleanup.yaml && sleep 5 && kubectl apply -f 08-cleanpol-temp.yaml"
rc_is -eq; expect 'clusterrole.rbac.authorization.k8s.io/kca04-cleanup-configmaps created'; expect 'cleanuppolicy.kyverno.io/kca04-cleanup-temp created'
step 7b "kubectl -n kca04 wait --for=delete configmap/temp --timeout=90s"
rc_is -eq; expect 'condition met'
step 7c "kubectl -n kca04 get cleanpol kca04-cleanup-temp -o jsonpath='{.status.lastExecutionTime}{\"\\n\"}'"
expect '^20[0-9-]+T[0-9:]+Z$'
# 8: 컨트롤러 이미지 참조(05강 준비): tag만, digest 없음
step 8 "$IMG"
rc_is -eq
for d in admission-controller:kyverno background-controller:background-controller cleanup-controller:cleanup-controller reports-controller:reports-controller; do
  expect "^kyverno-${d%%:*} +reg.kyverno.io/kyverno/${d#*:}:v1.19.2$"; done
reject '@sha256:'
# 실습형 문항 KCA-D1-036: 학습자 답안(KCA_Q036_FILE) 또는 풀이 파일 판정
SOL="${KCA_Q036_FILE:-../../exams/items/KCA-D1-036.solution.yaml}"
if [ -f "$SOL" ]; then
  step Q036a "kubectl apply -f 09-pod-expire.yaml && kubectl -n kca04 wait --for=condition=Ready pod/batch --timeout=120s"
  rc_is -eq; expect 'pod/batch created'
  echo; echo "## Q036b"
  poll 'cleanuppolicy.kyverno.io/kca04-cleanup-expired (created|unchanged|configured)' "kubectl apply -f \"\$SOL\"" 30
  expect 'kca04-cleanup-pods'
  step Q036c "kubectl get cleanuppolicy -n kca04 kca04-cleanup-expired -o jsonpath='{.spec.schedule} {.spec.match.any[0].resources.kinds[0]} {.spec.match.any[0].resources.selector.matchLabels.expire} {.metadata.labels.lecture\\.kca/lab}{\"\\n\"}'"
  expect '^\*/1 \* \* \* \* Pod true kca04$'
  step Q036d "kubectl -n kca04 wait --for=delete pod/batch --timeout=120s && kubectl -n kca04 get pod web api -o name"
  rc_is -eq; expect 'condition met'; expect '^pod/web$'; expect '^pod/api$'
elif [ -n "${KCA_Q036_FILE:-}" ]; then
  ng "KCA_Q036_FILE 없음: $KCA_Q036_FILE"
else
  echo; echo "SKIP: 문항 풀이 파일 없음(학습자 패키지), KCA-D1-036 판정 생략"
fi
echo; echo "RESULT pass=$pass fail=$fail"
echo "실습 리소스는 남겨 둠. 초기화: ./reset.sh"
[ "$fail" -eq 0 ]
