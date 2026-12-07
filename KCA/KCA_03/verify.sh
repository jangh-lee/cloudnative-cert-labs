#!/usr/bin/env bash
# usage: ./verify.sh
# 실습 리소스를 초기화(reset)한 뒤 가이드 전 단계(0~7)를 자동 실행하고 단계별 PASS/FAIL 판정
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
# poll <정규식> <명령>: 60초 안에 출력이 정규식과 일치할 때까지 재시도
poll() { for _ in $(seq 1 30); do out="$(eval "$2" 2>&1)"; rc=$?; [ "$rc" -eq 0 ] && printf '%s' "$out" | grep -qE -- "$1" && break; sleep 2; done
         echo "\$ $2"; echo "$out"; rc_is -eq; expect "$1"; }
WH="kubectl get mutatingwebhookconfiguration kyverno-resource-mutating-webhook-cfg && kubectl get validatingwebhookconfiguration kyverno-resource-validating-webhook-cfg"
VW="kubectl get validatingwebhookconfiguration kyverno-resource-validating-webhook-cfg -o jsonpath='{range .webhooks[*]}{.name}{\" \"}{.rules[0].resources}{\"\\n\"}{end}'"
MW="kubectl get mutatingwebhookconfiguration kyverno-resource-mutating-webhook-cfg -o jsonpath='{range .webhooks[*]}{.name}{\" \"}{.rules[0].resources}{\"\\n\"}{end}'"
LOG="kubectl -n kyverno logs deploy/kyverno-admission-controller -c kyverno --since=5m | tr -d '\\033' | sed -E 's/\\[[0-9;]*m//g' | grep 'name=web namespace=kca03' | sed -E 's/.*T([0-9:]+)Z .* > (.*) URLParams=.*logger=webhooks\\/resource\\/([a-z]+) .* policy=([a-z0-9-]+) .*/\\1 \\3 \\4 · \\2/' | tail -n 4"

# 0: 정책 없음: 01 Pod 생성, 라벨에 injected 없음
step 0 "kubectl apply -f 01-pod-web.yaml && kubectl -n kca03 wait --for=condition=Ready pod/web --timeout=120s && kubectl -n kca03 get pod web --show-labels"
rc_is -eq; expect 'pod/web created'; expect 'condition met'; expect 'lecture.kca/lab=kca03,team=platform'; reject 'injected='
step 0b "kubectl delete -f 01-pod-web.yaml --wait=true"
rc_is -eq; expect 'pod "web" deleted'
# 1: webhook 기준선: 리소스 mutating 0개, validating 1개(protect-generation-labels). reset 직후 webhook 규칙 갱신 대기(최대 60초)
for _ in $(seq 1 30); do [ -z "$(eval "$MW" 2>&1)" ] && [ "$(eval "$VW" 2>&1 | wc -l | tr -d ' ')" = 1 ] && break; sleep 2; done
step 1 "kubectl get mutatingwebhookconfigurations,validatingwebhookconfigurations -o name"
rc_is -eq; expect '^mutatingwebhookconfiguration.admissionregistration.k8s.io/kyverno-resource-mutating-webhook-cfg$'; expect '^validatingwebhookconfiguration.admissionregistration.k8s.io/kyverno-resource-validating-webhook-cfg$'
step 1a "$WH"
rc_is -eq; expect 'kyverno-resource-mutating-webhook-cfg +0 '; expect 'kyverno-resource-validating-webhook-cfg +1 '
step 1b "$VW"
expect '^protect-generation-labels.kyverno.svc'; reject 'validate.kyverno.svc'
# 2: validate만: 같은 Pod 거부
step 2 "kubectl apply -f 02-cpol-require-injected.yaml && kubectl wait --for=condition=Ready clusterpolicy/kca03-require-injected --timeout=60s"
rc_is -eq; expect 'condition met'
step 2b "kubectl apply -f 01-pod-web.yaml"
rc_is -ne; expect 'admission webhook "validate.kyverno.svc-fail" denied the request'; expect 'resource Pod/kca03/web was blocked'; expect 'injected=kyverno 라벨 필요'
step 2c "kubectl -n kca03 get pod web"
rc_is -ne; expect 'NotFound|not found'
# 3: validating webhook에 Pod 규칙 추가
echo; echo "## 3"
poll 'validate.kyverno.svc-fail \["pods"' "$VW"
step 3b "$WH"
expect 'kyverno-resource-mutating-webhook-cfg +0 '; expect 'kyverno-resource-validating-webhook-cfg +2 '
# 4: mutate 추가: 같은 Pod 생성, injected=kyverno
step 4 "kubectl apply -f 03-cpol-add-injected.yaml && kubectl wait --for=condition=Ready clusterpolicy/kca03-add-injected --timeout=60s"
rc_is -eq; expect 'condition met'
step 4b "kubectl apply -f 01-pod-web.yaml && kubectl -n kca03 get pod web -o jsonpath='{.metadata.labels}{\"\\n\"}'"
rc_is -eq; expect 'pod/web created'; expect '"injected":"kyverno"'; reject 'blocked'
step 4c "grep -c injected 01-pod-web.yaml"
expect '^0$'
# 5: mutating webhook에 Pod 규칙 추가
echo; echo "## 5"
poll 'mutate.kyverno.svc-fail \["pods"' "$MW"
step 5b "$WH"
expect 'kyverno-resource-mutating-webhook-cfg +1 '
# 6: 로그 순서: 2단계 validate 실패 → 4단계 mutate → validate 통과
step 6 "$LOG"
rc_is -eq
printf '%s\n' "$out" | sed -n 1p | grep -q 'validate kca03-require-injected · validation failed' && ok "1줄 validation failed" || ng "1줄 validation failed"
printf '%s\n' "$out" | sed -n 3p | grep -q 'mutate kca03-add-injected · mutation rules from policy applied successfully' && ok "3줄 mutate" || ng "3줄 mutate"
printf '%s\n' "$out" | sed -n 4p | grep -q 'validate kca03-require-injected · validation passed' && ok "4줄 validation passed" || ng "4줄 validation passed"
# 7: server dry-run: 변경 결과만 보이고 저장 안 됨
step 7 "kubectl apply --dry-run=server -f 04-pod-preview.yaml -o jsonpath='{.metadata.labels}{\"\\n\"}'"
rc_is -eq; expect '"injected":"kyverno"'
step 7b "kubectl -n kca03 get pod preview"
rc_is -ne; expect 'NotFound|not found'
# 실습형 문항 KCA-D1-026: 학습자 답안(KCA_Q026_FILE) 또는 풀이 파일 판정
SOL="${KCA_Q026_FILE:-../../exams/items/KCA-D1-026.solution.yaml}"
if [ -f "$SOL" ]; then
  step Q026a "kubectl apply -f 05-cpol-require-owner.yaml && kubectl wait --for=condition=Ready clusterpolicy/kca03-require-owner --timeout=60s && kubectl apply -f 06-pod-api.yaml"
  rc_is -ne; expect 'resource Pod/kca03/api was blocked'; expect 'owner 라벨 필요'
  step Q026b "kubectl apply -f \"\$SOL\" && kubectl wait --for=condition=Ready clusterpolicy/kca03-add-owner --timeout=60s && kubectl apply -f 06-pod-api.yaml"
  rc_is -eq; expect 'pod/api created'
  step Q026c "kubectl get clusterpolicy kca03-add-owner -o jsonpath='{.spec.rules[0].mutate.patchStrategicMerge.metadata.labels.owner} {.metadata.labels.lecture\\.kca/lab}{\"\\n\"}' && kubectl -n kca03 get pod api -o jsonpath='{.metadata.labels.owner} {.metadata.labels.injected}{\"\\n\"}'"
  expect '^platform kca03$'; expect '^platform kyverno$'
elif [ -n "${KCA_Q026_FILE:-}" ]; then
  ng "KCA_Q026_FILE 없음: $KCA_Q026_FILE"
else
  echo; echo "SKIP: 문항 풀이 파일 없음(학습자 패키지), KCA-D1-026 판정 생략"
fi
echo; echo "RESULT pass=$pass fail=$fail"
echo "실습 리소스는 남겨 둠. 초기화: ./reset.sh"
[ "$fail" -eq 0 ]
