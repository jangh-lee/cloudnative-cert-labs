#!/usr/bin/env bash
# usage: ./verify.sh
# 실습 리소스를 초기화(reset: 정책 삭제, Namespace·기존 Pod legacy·debug-old 다시 생성)한 뒤 가이드 전 단계(0~6)·과제를 자동 실행하고 단계별 PASS/FAIL 판정
# 과제 KCA-D5-017: KCA_Q017_FILE=<내 답안 YAML> ./verify.sh (없으면 exams 풀이, 학습자 패키지에는 없음 → SKIP)
set -uo pipefail
. "$(dirname "$0")/lib.sh"
mode_init "${1:-}"
( require_owned_cluster ) || exit 1
ensure_kubeconfig
owned || { echo "STOP: $(owner_hint)"; exit 1; }
export KUBECONFIG="$KCFG"
[ "$(kubectl config current-context)" = "$CTX" ] || { echo "STOP: 전용 kubeconfig context 불일치"; exit 1; }
# 답안 경로: 호출 위치 기준 상대 경로가 있으면 절대 경로로 고정(없으면 실습 폴더 기준)
case "${KCA_Q017_FILE:-}" in ''|/*) ;; *) [ -f "$KCA_Q017_FILE" ] && KCA_Q017_FILE="$PWD/$KCA_Q017_FILE" ;; esac
cd "$LAB_DIR"
echo "초기화: 실습 정책 삭제, Namespace·기존 Pod(legacy·debug-old) 다시 생성"
( lab_reset ) || { echo "STOP: reset 실패"; exit 1; }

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
SA='--as=system:serviceaccount:kca12:deployer'
BLK='resource Pod/kca12/%s was blocked'
DRY='--dry-run=server'
# res <Pod 이름>: 그 Pod의 PolicyReport 결과(정책 규칙 결과)
res() { echo "kubectl -n kca12 get polr -o jsonpath='{range .items[?(@.scope.name==\"$1\")].results[*]}{.policy} {.rule} {.result}{\"\\n\"}{end}'"; }
ARGC="for c in admission background reports; do echo \"\$c \$(kubectl -n kyverno get deploy kyverno-\$c-controller -o jsonpath='{.spec.template.spec.containers[0].args}' | tr ',' '\\n' | grep -c backgroundScan)\"; done"

# 0: 정책 없음: 기존 Pod 2개 Running, 리포트 없음, deployer Pod 생성 권한 (적용 전)
step 0a "kubectl get pods -n kca12 -L team,tier"
rc_is -eq; expect '^debug-old +1/1 +Running .* ops +debug$'; expect '^legacy +1/1 +Running '
step 0b "kubectl -n kca12 get polr"
expect 'No resources found in kca12 namespace'
step 0c "kubectl auth can-i create pods -n kca12 $SA"
rc_is -eq; expect '^yes$'
# 1: background 스캔 플래그는 reports controller에만
step 1 "kubectl -n kyverno get deploy kyverno-admission-controller kyverno-background-controller kyverno-reports-controller -o name"
rc_is -eq; lines_are 'deployment.apps/kyverno-admission-controller deployment.apps/kyverno-background-controller deployment.apps/kyverno-reports-controller'
step 1a "$ARGC"
rc_is -eq; lines_are "admission 0 background 0 reports 3"
step 1b "kubectl -n kyverno get deploy kyverno-reports-controller -o jsonpath='{.spec.template.spec.containers[0].args}' | tr ',' '\\n' | grep backgroundScan"
rc_is -eq; lines_are '"--backgroundScan=true" "--backgroundScanWorkers=2" "--backgroundScanInterval=1h"'
# 2: background: false → 기존 Pod 리포트 없음, 새 Pod는 admission에서 거부
step 2a "kubectl apply -f 11-cpol-team-nobg.yaml && kubectl wait --for=condition=Ready clusterpolicy/kca12-team --timeout=60s"
rc_is -eq; expect 'clusterpolicy.kyverno.io/kca12-team created'; expect 'condition met'
settle 'was blocked' "kubectl apply $DRY -f 04-pod-new-a.yaml"
step 2b "sleep 20; kubectl -n kca12 get polr"
expect 'No resources found in kca12 namespace'
step 2c "kubectl -n kca12 get pod legacy -o jsonpath='{.status.phase}'"
rc_is -eq; expect '^Running$'
step 2d "kubectl apply -f 04-pod-new-a.yaml"
rc_is -ne; expect "$(printf "$BLK" new-a)"; expect "require-team failed at path /metadata/labels/team/"
# 3: background: true → reports controller가 기존 Pod 스캔, legacy fail·debug-old pass, legacy는 Running (적용 후, 2 ↔ 3)
step 3a "kubectl apply -f 12-cpol-team-bg.yaml && kubectl wait --for=condition=Ready clusterpolicy/kca12-team --timeout=60s"
rc_is -eq; expect 'clusterpolicy.kyverno.io/kca12-team configured'; expect 'condition met'
for p in legacy debug-old; do
  u="$(kubectl -n kca12 get pod "$p" -o jsonpath='{.metadata.uid}' 2>/dev/null)"
  case "$u" in ''|*[!0-9a-f-]*) ng "$p UID 조회 실패: $u"; continue ;; esac
  step "3b-$p" "kubectl -n kca12 wait --for=create policyreport/$u --timeout=120s"
  rc_is -eq; expect "^policyreport\\.wgpolicyk8s\\.io/$u condition met\$"
done
settle 'kca12-team require-team fail' "$(res legacy)" 60
settle 'kca12-team require-team pass' "$(res debug-old)" 60
step 3c "kubectl -n kca12 get polr --sort-by=.scope.name"
rc_is -eq; expect '^[0-9a-f-]+ +Pod +legacy +0 +1 +0 +0 +0 '; expect '^[0-9a-f-]+ +Pod +debug-old +1 +0 +0 +0 +0 '
step 3d "$(res legacy)"
lines_are 'kca12-team require-team fail'
step 3e "$(res debug-old)"
lines_are 'kca12-team require-team pass'
step 3f "kubectl -n kca12 get pod legacy -o jsonpath='{.status.phase}'"
rc_is -eq; expect '^Running$'
step 3g "kubectl apply -f 04-pod-new-a.yaml"
rc_is -ne; expect "$(printf "$BLK" new-a)"
# 4: 요청자 정보(subjects·request.userInfo) + background true·생략 → 정책 생성 거부 (적용 전)
step 4a "kubectl apply -f 13-cpol-debug-bg.yaml"
rc_is -ne; expect 'validate-policy.kyverno.svc'; expect 'only select variables are allowed in background mode'
expect 'invalid variable used at path: spec/rules\[0\]/exclude/any\[0\]/subjects'; reject 'kca12-debug created'
step 4b "kubectl apply -f 14-cpol-userinfo-bg.yaml"
rc_is -ne; expect 'only select variables are allowed in background mode'; expect 'request\.userInfo'; reject 'kca12-debug-user created'
step 4c "kubectl apply -f 15-cpol-debug-default.yaml"
rc_is -ne; expect 'invalid variable used at path: spec/rules\[0\]/exclude/any\[0\]/subjects'; reject 'kca12-debug created'
# 5: background: false → 정책 생성, 관리자 거부·deployer 제외 (적용 후, 4 ↔ 5)
step 5a "kubectl apply -f 16-cpol-debug-nobg.yaml && kubectl wait --for=condition=Ready clusterpolicy/kca12-debug --timeout=60s"
rc_is -eq; expect 'clusterpolicy.kyverno.io/kca12-debug created'; expect 'condition met'
settle 'kca12-debug' "kubectl apply $DRY -f 05-pod-dbg-new.yaml"
step 5b "kubectl apply -f 05-pod-dbg-new.yaml"
rc_is -ne; expect "$(printf "$BLK" dbg-new)"; expect 'block-debug failed at path /metadata/labels/tier/'; reject 'require-team'
step 5c "kubectl apply -f 05-pod-dbg-new.yaml $SA"
rc_is -eq; expect '^pod/dbg-new created$'
step 5d "kubectl get clusterpolicy -l lecture.kca/lab=kca12"
rc_is -eq; expect '^kca12-debug +true +false +True '; expect '^kca12-team +true +true +True '
# 6: background: false 정책은 기존 debug-old를 스캔하지 않음
step 6a "sleep 20; $(res debug-old)"
lines_are 'kca12-team require-team pass'
step 6b "$(res legacy)"
lines_are 'kca12-team require-team fail'

# 실습형 문항 KCA-D5-017: 학습자 답안(KCA_Q017_FILE) 또는 풀이 파일 판정, 기존 Pod 처음 상태(reset)에서 시작
SOL="${KCA_Q017_FILE:-../../exams/items/KCA-D5-017.solution.yaml}"
Q1="kubectl wait clusterpolicy/kca12-require-team clusterpolicy/kca12-deny-debug --for=condition=Ready --timeout=60s >/dev/null && kubectl get clusterpolicy kca12-require-team kca12-deny-debug -o jsonpath='{range .items[*]}{.metadata.name} bg={.spec.background} ready={.status.conditions[?(@.type==\"Ready\")].status}{\"\\n\"}{end}'"
Q2="for i in \$(seq 1 60); do $(res legacy) | grep -q 'kca12-require-team team-label fail' && break; sleep 2; done; kubectl -n kca12 get pod legacy -o jsonpath='legacy={.status.phase}{\"\\n\"}'; $(res legacy)"
Q3="kubectl -n kca12 run new-a --image=nginx:1.27 --dry-run=server -o name 2>&1"
Q4="kubectl -n kca12 run dbg-a --image=nginx:1.27 --labels=tier=debug,team=ops --dry-run=server -o name 2>&1"
Q5="kubectl -n kca12 run dbg-b --image=nginx:1.27 --labels=tier=debug,team=ops --dry-run=server -o name $SA 2>&1"
Q6="for i in \$(seq 1 60); do $(res debug-old) | grep -q 'kca12-require-team team-label pass' && break; sleep 2; done; $(res debug-old)"
if [ -f "$SOL" ]; then
  echo; echo "초기화: 과제 시작 상태(정책 없음, legacy·debug-old)"
  ( lab_reset ) || { echo "STOP: 과제 전 reset 실패"; exit 1; }
  U_LEG="$(kubectl -n kca12 get pod legacy -o jsonpath='{.metadata.uid}')"; U_DBG="$(kubectl -n kca12 get pod debug-old -o jsonpath='{.metadata.uid}')"
  # 음성: kca12-deny-debug의 background: false를 지운 답안은 정책 검증에서 거부(서버 dry-run, 저장 안 함)
  if grep -qE '^  background: false[[:space:]]*$' "$SOL"; then
    NEG="$(mktemp "${TMPDIR:-/tmp}/kca12-q017-XXXXXX")" || { echo "STOP: 임시 파일 생성 실패"; exit 1; }
    sed -E '/^  background: false[[:space:]]*$/d' "$SOL" > "$NEG" || { echo "STOP: 음성 답안 생성 실패"; exit 1; }
    step Q017n "kubectl apply $DRY -f \"\$NEG\""
    rc_is -ne; expect 'invalid variable used at path: spec/rules\[0\]/exclude/any\[0\]/subjects'
    rm -f "${NEG:?}"
  else
    ng "답안에 spec.background: false 줄 없음(kca12-deny-debug는 subjects를 써서 background: false 필요)"
  fi
  step Q017 "kubectl apply -f \"\$SOL\""
  rc_is -eq; expect 'clusterpolicy.kyverno.io/kca12-require-team (created|configured|unchanged)'; expect 'clusterpolicy.kyverno.io/kca12-deny-debug (created|configured|unchanged)'
  step Q017a "$Q1"
  rc_is -eq; expect '^kca12-require-team bg=true ready=True$'; expect '^kca12-deny-debug bg=false ready=True$'
  step Q017l "kubectl get clusterpolicy -l lecture.kca/lab=kca12 -o name"
  rc_is -eq; expect '^clusterpolicy.kyverno.io/kca12-require-team$'; expect '^clusterpolicy.kyverno.io/kca12-deny-debug$'
  step Q017b "$Q2"
  expect '^legacy=Running$'; expect '^kca12-require-team team-label fail$'
  settle 'kca12-require-team' "$Q3"
  step Q017c "$Q3"
  rc_is -ne; expect 'kca12-require-team'; expect 'rule team-label failed at path /metadata/labels/team/'; reject '^pod/new-a'
  step Q017d "$Q4"
  rc_is -ne; expect 'kca12-deny-debug'; expect 'rule deny-debug failed at path /metadata/labels/tier/'; reject 'kca12-require-team'; reject '^pod/dbg-a'
  step Q017e "$Q5"
  rc_is -eq; expect '^pod/dbg-b'; reject 'denied the request'
  # 값이 빈 team 라벨도 거부(team: "?*")
  step Q017g "kubectl -n kca12 run empty-team --image=nginx:1.27 --labels=team= --dry-run=server -o name 2>&1"
  rc_is -ne; expect 'rule team-label failed'
  step Q017f "$Q6"
  expect '^kca12-require-team team-label pass$'; reject 'kca12-deny-debug'
  # 기존 Pod 보존: reset 직후 UID 그대로
  step Q017u "kubectl -n kca12 get pod legacy debug-old -o jsonpath='{range .items[*]}{.metadata.name}={.metadata.uid}{\"\\n\"}{end}'"
  rc_is -eq; expect "^legacy=$U_LEG\$"; expect "^debug-old=$U_DBG\$"
  step Q017z "kubectl delete -f \"\$SOL\""
  rc_is -eq
elif [ -n "${KCA_Q017_FILE:-}" ]; then
  ng "KCA_Q017_FILE 없음: $KCA_Q017_FILE"
else
  echo; echo "SKIP: 문항 풀이 파일 없음(학습자 패키지), KCA-D5-017 판정 생략"
fi
echo; echo "RESULT pass=$pass fail=$fail"
echo "실습 리소스는 남겨 둠. 초기화: ./reset.sh"
[ "$fail" -eq 0 ]
