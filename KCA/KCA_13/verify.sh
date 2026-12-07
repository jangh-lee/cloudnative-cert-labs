#!/usr/bin/env bash
# usage: ./verify.sh
# 실습 리소스를 초기화(reset: kyverno 프로세스·admission controller 복구, 정책 삭제, Namespace 2개·기존 Pod old-latest 다시 생성)한 뒤 가이드 전 단계(0~7)·과제를 자동 실행하고 단계별 PASS/FAIL 판정
# 과제 KCA-D4-027: KCA_Q027_FILE=<내 답안 YAML> ./verify.sh (없으면 exams 풀이, 학습자 패키지에는 없음 → SKIP)
set -uo pipefail
. "$(dirname "$0")/lib.sh"
mode_init "${1:-}"
( require_owned_cluster ) || exit 1
ensure_kubeconfig
owned || { echo "STOP: $(owner_hint)"; exit 1; }
export KUBECONFIG="$KCFG"
[ "$(kubectl config current-context)" = "$CTX" ] || { echo "STOP: 전용 kubeconfig context 불일치"; exit 1; }
# 답안 경로: 호출 위치 기준 상대 경로가 있으면 절대 경로로 고정(없으면 실습 폴더 기준)
case "${KCA_Q027_FILE:-}" in ''|/*) ;; *) [ -f "$KCA_Q027_FILE" ] && KCA_Q027_FILE="$PWD/$KCA_Q027_FILE" ;; esac
if [ -n "${KCA_Q027_FILE:-}" ] && [ ! -f "$KCA_Q027_FILE" ]; then echo "STOP: KCA_Q027_FILE 없음: $KCA_Q027_FILE (실습 판정 전 중단)"; exit 1; fi
cd "$LAB_DIR"
echo "초기화: kyverno 프로세스·admission controller 1개, 실습 정책 삭제, Namespace 2개·기존 Pod(old-latest) 다시 생성"
( lab_reset ) || { echo "STOP: reset 실패"; exit 1; }
# 중간에 끝나도 kyverno 프로세스를 멈춘 채로 남기지 않음, 복구 실패도 비정상 종료
finish() { r=$?; if ! ( admission_up ) >/dev/null 2>&1; then echo "FAIL: kyverno 프로세스·admission controller 복구 실패, ./reset.sh 실행"; [ "$r" -ne 0 ] || r=1; fi; exit "$r"; }
trap finish EXIT

pass=0; fail=0
ok()  { echo "PASS: $1"; pass=$((pass+1)); }
ng()  { echo "FAIL: $1"; fail=$((fail+1)); }
step() { echo; echo "## $1"; echo "\$ $2"; out="$(eval "$2" 2>&1)"; rc=$?; echo "$out"; }
expect() { printf '%s\n' "$out" | grep -qE -- "$1" && ok "$1" || ng "$1"; }
reject() { printf '%s\n' "$out" | grep -qE -- "$1" && ng "없어야 함: $1" || ok "없음: $1"; }
rc_is()  { [ "$rc" "$1" 0 ] && ok "exit $rc" || ng "exit $rc"; }
# lines_are "<기대>": 출력 줄을 공백으로 이은 값이 기대와 같음(순서 포함)
lines_are() { j="$(printf '%s\n' "$out" | tr '\n' ' ' | sed 's/ *$//')"; [ "$j" = "$1" ] && ok "줄 순서: $1" || ng "줄 순서: $1 (실제: $j)"; }
# settle <정규식> <명령> [회수]: 정책·webhook·리포트 반영까지 재시도(2초 간격, 기본 30회 = 60초), 최종 출력은 다음 step이 다시 판정
settle() { for _ in $(seq 1 "${3:-30}"); do o="$(eval "$2" 2>&1)"; printf '%s' "$o" | grep -qE -- "$1" && return 0; sleep 2; done; echo "WARN: 반영 대기 시간 초과: $2"; }
# settle_not <정규식> <명령> [회수]: 출력에서 정규식이 사라질 때까지 재시도
#   조회 실패(rc≠0)는 사라진 것으로 보지 않음
settle_not() { for _ in $(seq 1 "${3:-30}"); do if o="$(eval "$2" 2>&1)" && ! printf '%s' "$o" | grep -qE -- "$1"; then return 0; fi; sleep 2; done; echo "WARN: 반영 대기 시간 초과: $2"; }
DRY='--dry-run=server'
WH="kubectl get validatingwebhookconfiguration kyverno-resource-validating-webhook-cfg -o jsonpath='{range .webhooks[*]}{.name} {.failurePolicy} {.timeoutSeconds}{\"\\n\"}{end}'"
# webhook 줄 정규식: 이름 failurePolicy timeout (공백 수와 무관)
whl() { echo "^$(printf '%s' "$1" | sed 's/\./\\./g')[[:space:]]+$2[[:space:]]+$3\$"; }
PROT="$(whl protect-generation-labels.kyverno.svc Fail 10)"
# res <ns> <Pod>: 그 Pod의 PolicyReport 결과(정책 규칙 결과)
res() { echo "kubectl -n $1 get polr -o jsonpath='{range .items[?(@.scope.name==\"$2\")].results[*]}{.policy} {.rule} {.result}{\"\\n\"}{end}'"; }
# 2·4단계 응답 없음: 실습 노드 컨테이너 안 admission controller 프로세스 SIGSTOP → SIGCONT(webhook 구성 유지)
FREEZE="docker exec $NODE pkill -STOP -x kyverno"
THAW="docker exec $NODE pkill -CONT -x kyverno"
PST="docker exec $NODE ps -o pid=,stat=,comm= -C kyverno"
BLK='resource Pod/%s was blocked'
PROBE="kubectl -n kca13-prod run probe --image=nginx:1.27 $DRY -o name"

# 0: 정책 없음: old-latest, webhook 구성 protect-generation-labels만, admission controller 1개
step 0a "kubectl get pods -A -l lecture.kca/lab=kca13 -L owner"
rc_is -eq; expect '^kca13-prod +old-latest +[0-9]+/1 +[A-Za-z]+ .* ops$'
step 0b "kubectl get clusterpolicy"
rc_is -eq; expect 'No resources found'
step 0c "$WH"
rc_is -eq; lines_are 'protect-generation-labels.kyverno.svc Fail 10'
step 0d "kubectl -n kyverno get deploy kyverno-admission-controller"
rc_is -eq; expect '^kyverno-admission-controller +1/1 '
# 1: failurePolicy 생략 = Fail, webhook svc-fail Fail 10, 위반 Pod만 거부
step 1a "kubectl apply -f 11-cpol-team-fail.yaml && kubectl wait --for=condition=Ready clusterpolicy/kca13-team --timeout=60s"
rc_is -eq; expect 'clusterpolicy.kyverno.io/kca13-team created'; expect 'condition met'
step 1b "kubectl get clusterpolicy kca13-team -o jsonpath='fp={.spec.webhookConfiguration.failurePolicy} to={.spec.webhookConfiguration.timeoutSeconds}{\"\\n\"}'"
rc_is -eq; expect '^fp= to=$'
settle "$(whl validate.kyverno.svc-fail Fail 10)" "$WH"
step 1c "$WH"
rc_is -eq; expect "$PROT"; expect "$(whl validate.kyverno.svc-fail Fail 10)"; reject 'svc-ignore'
settle 'was blocked' "kubectl apply $DRY -f 03-pod-no-team.yaml"
step 1d "kubectl apply $DRY -f 02-pod-team-ok.yaml"
rc_is -eq; expect '^pod/with-team created \(server dry run\)$'
step 1e "kubectl apply $DRY -f 03-pod-no-team.yaml"
rc_is -ne; expect 'validate\.kyverno\.svc-fail" denied the request'; expect "$(printf "$BLK" kca13-prod/no-team)"; expect 'rule need-team failed at path /metadata/labels/team/'
# 2: Fail + Kyverno 응답 없음 → timeout(10초) 뒤 규칙 지킨 Pod도 거부 (적용 전)
step 2a "$FREEZE && $PST"
rc_is -eq; expect '^ *[0-9]+ +T[a-z]* +kyverno$'
step 2b "s=\$(date +%s); kubectl apply $DRY -f 02-pod-team-ok.yaml 2>&1; echo \"elapsed \$(( \$(date +%s) - s ))s\""
expect 'failed calling webhook "validate\.kyverno\.svc-fail"'; expect '/validate/fail\?timeout=10s'; expect 'context deadline exceeded'; expect '^elapsed (9|1[0-2])s$'; reject 'created'
step 2c "$THAW && $PST"
rc_is -eq; expect '^ *[0-9]+ +S[a-z]* +kyverno$'
# 재개 뒤: 위반 Pod가 호출 실패가 아니라 Kyverno 규칙으로 거부
settle 'need-team' "kubectl apply $DRY -f 03-pod-no-team.yaml"
step 2g "kubectl apply $DRY -f 03-pod-no-team.yaml"
rc_is -ne; expect 'validate\.kyverno\.svc-fail" denied the request'; expect 'rule need-team failed'; reject 'failed calling webhook'
step 2h "kubectl apply $DRY -f 02-pod-team-ok.yaml"
rc_is -eq; expect '^pod/with-team created \(server dry run\)$'
# 3: Ignore → svc-ignore로 이동, Kyverno 정상이면 위반 Pod 거부
step 3a "kubectl apply -f 12-cpol-team-ignore.yaml"
rc_is -eq; expect 'clusterpolicy.kyverno.io/kca13-team configured'
settle "$(whl validate.kyverno.svc-ignore Ignore 10)" "$WH"
settle_not 'svc-fail' "$WH"
step 3b "$WH"
rc_is -eq; expect "$(whl validate.kyverno.svc-ignore Ignore 10)"; reject 'validate\.kyverno\.svc-fail'
settle 'svc-ignore" denied' "kubectl apply $DRY -f 03-pod-no-team.yaml"
step 3c "kubectl apply $DRY -f 03-pod-no-team.yaml"
rc_is -ne; expect 'validate\.kyverno\.svc-ignore" denied the request'; expect "$(printf "$BLK" kca13-prod/no-team)"
# 4: Ignore + Kyverno 응답 없음 → timeout 뒤 위반 Pod 생성, 재개 후 거부, 리포트 fail (적용 후, 2 ↔ 4)
step 4a "$FREEZE && $PST"
rc_is -eq; expect '^ *[0-9]+ +T[a-z]* +kyverno$'
step 4d "s=\$(date +%s); kubectl apply -f 03-pod-no-team.yaml 2>&1; echo \"elapsed \$(( \$(date +%s) - s ))s\""
expect '^pod/no-team created$'; expect '^elapsed (9|1[0-2])s$'
step 4e "$THAW && $PST"
rc_is -eq; expect '^ *[0-9]+ +S[a-z]* +kyverno$'
settle 'need-team' "$PROBE 2>&1"
step 4g "$PROBE 2>&1"
rc_is -ne; expect 'validate\.kyverno\.svc-ignore" denied the request'; expect "$(printf "$BLK" kca13-prod/probe)"; reject '^pod/probe'
settle 'kca13-team need-team fail' "$(res kca13-prod no-team)" 60
step 4h "$(res kca13-prod no-team)"
rc_is -eq; expect '^kca13-team need-team fail$'
step 4i "kubectl -n kca13-prod get pod no-team -o name"
rc_is -eq; expect '^pod/no-team$'
# 5: timeoutSeconds 25 → 25, 5 → 10(기본값과 큰 값), 40·구 필드 함께 → 거부
step 5a "kubectl apply -f 13-cpol-team-to25.yaml"
rc_is -eq; expect 'clusterpolicy.kyverno.io/kca13-team configured'
settle "$(whl validate.kyverno.svc-ignore Ignore 25)" "$WH"
step 5b "$WH"
rc_is -eq; expect "$(whl validate.kyverno.svc-ignore Ignore 25)"; expect "$PROT"
step 5c "kubectl apply -f 14-cpol-team-to5.yaml"
rc_is -eq; expect 'clusterpolicy.kyverno.io/kca13-team configured'
step 5d "kubectl get clusterpolicy kca13-team -o jsonpath='{.spec.webhookConfiguration.timeoutSeconds}'"
rc_is -eq; expect '^5$'
settle "$(whl validate.kyverno.svc-ignore Ignore 10)" "$WH"
step 5e "$WH"
rc_is -eq; expect "$(whl validate.kyverno.svc-ignore Ignore 10)"; reject 'Ignore 25'
step 5f "kubectl apply -f 15-cpol-to40.yaml"
rc_is -ne; expect 'validate-policy\.kyverno\.svc'; expect 'spec\.webhookConfiguration\.timeoutSeconds: Invalid value: .*the timeout value must be between 1 and 30 seconds'; reject 'kca13-to40 created'
step 5g "kubectl apply -f 16-cpol-dup-timeout.yaml"
rc_is -ne; expect 'spec\.webhookTimeoutSeconds: Forbidden: remove the deprecated field and use spec\.webhookConfiguration\.timeoutSeconds instead'; reject 'kca13-dup created'
# 6: admission: false → webhook에 없음, 새 Pod 허용, old-latest 리포트 fail
step 6a "kubectl delete clusterpolicy kca13-team"
rc_is -eq; expect 'kca13-team" deleted'
step 6b "kubectl apply -f 17-cpol-scan-off.yaml"
rc_is -ne; expect 'disabling both admission and background processing is not allowed'; reject 'kca13-scan created'
step 6c "kubectl apply -f 18-cpol-scan.yaml && kubectl wait --for=condition=Ready clusterpolicy/kca13-scan --timeout=60s"
rc_is -eq; expect 'clusterpolicy.kyverno.io/kca13-scan created'; expect 'condition met'
step 6d "kubectl get clusterpolicy kca13-scan"
rc_is -eq; expect '^kca13-scan +false +true +True '
settle_not 'kyverno\.svc-' "$WH"
step 6e "$WH"
rc_is -eq; lines_are 'protect-generation-labels.kyverno.svc Fail 10'
step 6f "kubectl -n kca13-prod run t1 --image=nginx:1.27 $DRY -o name 2>&1"
rc_is -eq; expect '^pod/t1$'; reject 'denied the request'
settle 'kca13-scan need-team fail' "$(res kca13-prod old-latest)" 60
step 6g "$(res kca13-prod old-latest)"
rc_is -eq; expect '^kca13-scan need-team fail$'
# 7: 규칙 failureActionOverrides: kca13-dev Audit(생성·리포트 fail), kca13-prod Enforce(거부)
step 7a "kubectl apply -f 19-cpol-ns-override.yaml && kubectl wait --for=condition=Ready clusterpolicy/kca13-ns-team --timeout=60s"
rc_is -eq; expect 'clusterpolicy.kyverno.io/kca13-ns-team created'; expect 'condition met'
settle 'kca13-ns-team' "kubectl apply $DRY -f 05-pod-prod-a.yaml"
step 7b "kubectl apply -f 05-pod-prod-a.yaml"
rc_is -ne; expect 'validate\.kyverno\.svc-fail" denied the request'; expect "$(printf "$BLK" kca13-prod/prod-a)"; expect 'kca13-ns-team'
step 7c "kubectl apply -f 04-pod-dev-a.yaml"
rc_is -eq; expect '^pod/dev-a created$'
settle 'kca13-ns-team need-team fail' "$(res kca13-dev dev-a)" 60
step 7e "$(res kca13-dev dev-a)"
rc_is -eq; expect '^kca13-ns-team need-team fail$'

# 실습형 문항 KCA-D4-027: 학습자 답안(KCA_Q027_FILE) 또는 풀이 파일 판정, 처음 상태(reset)에서 시작
SOL="${KCA_Q027_FILE:-../../exams/items/KCA-D4-027.solution.yaml}"
Q1="kubectl wait clusterpolicy/kca13-require-owner clusterpolicy/kca13-no-latest --for=condition=Ready --timeout=60s >/dev/null && kubectl get clusterpolicy kca13-require-owner kca13-no-latest -o jsonpath='{range .items[*]}{.metadata.name} fp={.spec.webhookConfiguration.failurePolicy} to={.spec.webhookConfiguration.timeoutSeconds} adm={.spec.admission} ready={.status.conditions[?(@.type==\"Ready\")].status}{\"\\n\"}{end}'"
Q2="for i in \$(seq 1 30); do $WH | grep -qE '^validate\\.kyverno\\.svc-ignore[[:space:]]+Ignore[[:space:]]+15\$' && break; sleep 2; done; $WH"
Q3="kubectl -n kca13-prod run p1 --image=nginx:1.27 $DRY -o name 2>&1"
Q4="kubectl -n kca13-dev run d1 --image=nginx:1.27 $DRY -o name 2>&1"
Q5="kubectl -n kca13-prod run p2 --image=nginx:latest --labels=owner=ops $DRY -o name 2>&1"
Q6="for i in \$(seq 1 60); do $(res kca13-prod old-latest) | grep -q 'kca13-no-latest no-latest fail' && break; sleep 2; done; kubectl -n kca13-prod get pod old-latest -o jsonpath='old-latest={.metadata.name}{\"\\n\"}'; $(res kca13-prod old-latest)"
# neg <이름> <awk 프로그램> <기대 정규식>: 답안을 바꾼 사본을 서버 dry-run(저장 안 함), 거부·사유 판정
neg() {
  NEG="$(mktemp "${TMPDIR:-/tmp}/kca13-q027-XXXXXX")" || { ng "$1 임시 파일 생성 실패"; return; }
  if awk "$2" "$SOL" > "$NEG" && ! cmp -s "$SOL" "$NEG"; then
    step "$1" "kubectl apply $DRY -f \"\$NEG\""
    rc_is -ne; expect "$3"
  else
    ng "$1 음성 사본을 만들 수 없음(답안 구조 확인)"
  fi
  rm -f "${NEG:?}"
}
# doc_awk <정책 이름> <spec: 다음 줄에 넣을 awk 문> <그 문서에서 뺄 줄 정규식>: 다중 문서 답안에서 지정 정책 문서만 바꾸는 awk 프로그램
doc_awk() {
  skip=""; [ -z "$3" ] || skip="if(dn[i]==t && l ~ $3) continue; "
  printf '%s' 'BEGIN{d=0;t=-1} /^---/{d++} {a[NR]=$0; dn[NR]=d} /^  name: *"?'"$1"'"? *$/{t=d} END{for(i=1;i<=NR;i++){l=a[i]; '"$skip"'print l; if(dn[i]==t && l ~ /^spec:/) {'"$2"'}}}'
}
if [ -f "$SOL" ]; then
  echo; echo "초기화: 과제 시작 상태(정책 없음, old-latest)"
  ( lab_reset ) || { echo "STOP: 과제 전 reset 실패"; exit 1; }
  U_OLD="$(kubectl -n kca13-prod get pod old-latest -o jsonpath='{.metadata.uid}')"
  # 음성 1: kca13-require-owner에 구 필드 spec.failurePolicy: Fail 추가 → 거부
  neg Q027n1 "$(doc_awk kca13-require-owner 'print "  failurePolicy: Fail"' '')" 'remove the deprecated field and use spec\.webhookConfiguration\.failurePolicy instead'
  # 음성 2: kca13-no-latest의 background를 false로 → 거부
  neg Q027n2 "$(doc_awk kca13-no-latest 'print "  background: false"' '/^  background:/')" 'disabling both admission and background processing is not allowed'
  # 음성 3: timeoutSeconds 15 → 45 → 거부
  neg Q027n3 '{sub(/timeoutSeconds: *"?15"? *(#.*)?$/,"timeoutSeconds: 45"); print}' 'the timeout value must be between 1 and 30 seconds'
  step Q027 "kubectl apply -f \"\$SOL\""
  rc_is -eq; expect 'clusterpolicy.kyverno.io/kca13-require-owner (created|configured|unchanged)'; expect 'clusterpolicy.kyverno.io/kca13-no-latest (created|configured|unchanged)'
  step Q027a "$Q1"
  rc_is -eq; expect '^kca13-require-owner fp=Ignore to=15 adm=true ready=True$'; expect '^kca13-no-latest fp= to= adm=false ready=True$'
  step Q027l "kubectl get clusterpolicy -l lecture.kca/lab=kca13 -o name"
  rc_is -eq; expect '^clusterpolicy.kyverno.io/kca13-require-owner$'; expect '^clusterpolicy.kyverno.io/kca13-no-latest$'
  step Q027b "$Q2"
  rc_is -eq; expect "$(whl validate.kyverno.svc-ignore Ignore 15)"; reject 'validate\.kyverno\.svc-fail'
  settle 'kca13-require-owner' "$Q3"
  step Q027c "$Q3"
  rc_is -ne; expect 'kca13-require-owner'; expect 'rule owner-label failed'; reject '^pod/p1'
  step Q027d "$Q4"
  rc_is -eq; expect '^pod/d1'; reject 'denied the request'
  step Q027e "$Q5"
  rc_is -eq; expect '^pod/p2'; reject 'denied the request'
  step Q027f "$Q6"
  expect '^old-latest=old-latest$'; expect '^kca13-no-latest no-latest fail$'
  # 추가: 규칙 예외 Namespace의 위반 Pod는 생성되고 리포트에 fail, owner 있는 prod Pod는 허용
  step Q027g "kubectl -n kca13-dev run d2 --image=nginx:1.27 --labels=lecture.kca/lab=kca13 -o name 2>&1"
  rc_is -eq; expect '^pod/d2$'
  settle 'kca13-require-owner owner-label fail' "$(res kca13-dev d2)" 60
  step Q027h "$(res kca13-dev d2)"
  rc_is -eq; expect '^kca13-require-owner owner-label fail$'
  step Q027i "kubectl -n kca13-prod run p3 --image=nginx:1.27 --labels=owner=ops $DRY -o name 2>&1"
  rc_is -eq; expect '^pod/p3'
  # 기존 Pod 보존: reset 직후 UID 그대로
  step Q027u "kubectl -n kca13-prod get pod old-latest -o jsonpath='{.metadata.uid}'"
  rc_is -eq; expect "^$U_OLD\$"
  step Q027z "kubectl delete -f \"\$SOL\""
  rc_is -eq
else
  echo; echo "SKIP: 문항 풀이 파일 없음(학습자 패키지), KCA-D4-027 판정 생략"
fi
echo; echo "RESULT pass=$pass fail=$fail"
echo "실습 리소스는 남겨 둠. 초기화: ./reset.sh"
[ "$fail" -eq 0 ]
