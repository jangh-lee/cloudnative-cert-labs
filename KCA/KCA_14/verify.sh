#!/usr/bin/env bash
# usage: ./verify.sh
# 실습 리소스를 초기화(reset: reports controller 1개 복구, 정책 삭제, Namespace kca14·기존 Pod old-nolabel·sys-agent 다시 생성)한 뒤 가이드 전 단계(0~7)·과제를 자동 실행하고 단계별 PASS/FAIL 판정
# 과제 KCA-D6-007: KCA_Q007_FILE=<내 답안 YAML> ./verify.sh (없으면 exams 풀이, 학습자 패키지에는 없음 → SKIP)
set -uo pipefail
. "$(dirname "$0")/lib.sh"
mode_init "${1:-}"
( require_owned_cluster ) || exit 1
ensure_kubeconfig
owned || { echo "STOP: $(owner_hint)"; exit 1; }
export KUBECONFIG="$KCFG"
[ "$(kubectl config current-context)" = "$CTX" ] || { echo "STOP: 전용 kubeconfig context 불일치"; exit 1; }
# 답안 경로: 호출 위치 기준 상대 경로가 있으면 절대 경로로 고정(없으면 실습 폴더 기준)
case "${KCA_Q007_FILE:-}" in
  ''|/*) ;;
  *) if [ -f "$KCA_Q007_FILE" ]; then KCA_Q007_FILE="$PWD/$KCA_Q007_FILE"; elif [ -f "$LAB_DIR/$KCA_Q007_FILE" ]; then KCA_Q007_FILE="$LAB_DIR/$KCA_Q007_FILE"; fi ;;
esac
if [ -n "${KCA_Q007_FILE:-}" ] && [ ! -f "$KCA_Q007_FILE" ]; then echo "STOP: KCA_Q007_FILE 없음: $KCA_Q007_FILE (실습 판정 전 중단)"; exit 1; fi
# 답안 구조(reset 전): 문서 1개 = ClusterPolicy kca14-report-check, exclude 금지(과제 조건), 그 외 객체를 apply·delete하지 않도록
if [ -n "${KCA_Q007_FILE:-}" ]; then
  qk="$(grep -E '^kind:' "$KCA_Q007_FILE" | tr -d ' \r' | tr '\n' ' ')"
  [ "$qk" = "kind:ClusterPolicy " ] || { echo "STOP: 답안은 ClusterPolicy 문서 1개만(현재: ${qk:-kind 없음})"; exit 1; }
  grep -qE '^  name: *"?kca14-report-check"? *$' "$KCA_Q007_FILE" || { echo "STOP: 답안 정책 이름이 kca14-report-check 아님"; exit 1; }
  if grep -qE '^ *exclude:' "$KCA_Q007_FILE"; then echo "STOP: 과제 조건 위반: exclude 사용(preconditions로 건너뛰기)"; exit 1; fi
fi
cd "$LAB_DIR"
echo "초기화: reports controller 1개, 실습 정책 삭제, Namespace kca14·기존 Pod(old-nolabel·sys-agent) 다시 생성"
( lab_reset ) || { echo "STOP: reset 실패"; exit 1; }
# 중간에 끝나도 reports controller를 0개로 남기지 않음, 복구 실패도 비정상 종료
finish() { r=$?; if ! ( reports_up ) >/dev/null 2>&1; then echo "FAIL: reports controller 복구 실패, ./reset.sh 실행"; [ "$r" -ne 0 ] || r=1; fi; exit "$r"; }
trap finish EXIT

pass=0; fail=0
ok()  { echo "PASS: $1"; pass=$((pass+1)); }
ng()  { echo "FAIL: $1"; fail=$((fail+1)); }
step() { echo; echo "## $1"; echo "\$ $2"; out="$(eval "$2" 2>&1)"; rc=$?; echo "$out"; }
expect() { printf '%s\n' "$out" | grep -qE -- "$1" && ok "$1" || ng "$1"; }
reject() { printf '%s\n' "$out" | grep -qE -- "$1" && ng "없어야 함: $1" || ok "없음: $1"; }
rc_is()  { [ "$rc" "$1" 0 ] && ok "exit $rc" || ng "exit $rc"; }
# lines_are "<기대>": 출력 줄을 공백으로 이은 값이 기대와 같음(순서 포함)
#   kyverno.io/v1 deprecated 경고 줄(stderr)은 제외
lines_are() { j="$(printf '%s\n' "$out" | grep -v '^Warning: kyverno\.io/' | tr '\n' ' ' | sed 's/ *$//')"; [ "$j" = "$1" ] && ok "줄 순서: $1" || ng "줄 순서: $1 (실제: $j)"; }
# settle <정규식> <명령> [회수]: 정책·webhook·리포트 반영까지 재시도(2초 간격, 기본 30회 = 60초), 최종 출력은 다음 step이 다시 판정
settle() { for _ in $(seq 1 "${3:-30}"); do o="$(eval "$2" 2>&1)"; printf '%s' "$o" | grep -qE -- "$1" && return 0; sleep 2; done; echo "WARN: 반영 대기 시간 초과: $2"; return 1; }
# settle_not <정규식> <명령> [회수]: 출력에서 정규식이 사라질 때까지 재시도, 조회 실패(rc≠0)는 사라진 것으로 보지 않음
settle_not() { for _ in $(seq 1 "${3:-30}"); do if o="$(eval "$2" 2>&1)" && ! printf '%s' "$o" | grep -qE -- "$1"; then return 0; fi; sleep 2; done; echo "WARN: 반영 대기 시간 초과: $2"; return 1; }
# settle_n <최소 줄 수> <명령> [회수]: 출력 줄 수가 최소 줄 수 이상이 될 때까지 재시도
settle_n() { for _ in $(seq 1 "${3:-30}"); do o="$(eval "$2" 2>/dev/null)" && [ "$(printf '%s\n' "$o" | grep -c .)" -ge "$1" ] && return 0; sleep 2; done; echo "WARN: 반영 대기 시간 초과: $2"; return 1; }
DRY='--dry-run=server'
# res <Pod>: 그 Pod의 PolicyReport 결과(정책 규칙 결과)
res() { echo "kubectl -n kca14 get polr -o jsonpath='{range .items[?(@.scope.name==\"$1\")].results[*]}{.policy} {.rule} {.result}{\"\\n\"}{end}'"; }
CRES="kubectl get cpolr -o jsonpath='{range .items[?(@.scope.name==\"kca14\")].results[*]}{.policy} {.rule} {.result}{\"\\n\"}{end}'"
SCOPES="kubectl -n kca14 get polr -o jsonpath='{range .items[*]}{.scope.name}{\"\\n\"}{end}'"
KINDS="kubectl -n kca14 get polr -o jsonpath='{range .items[*]}{.scope.kind}{\"\\n\"}{end}' | sort -u"
EPHR="kubectl -n kca14 get ephr -l audit.kyverno.io/source=admission"
RC=kyverno-reports-controller
# 요약 칸 줄: <Pod> PASS FAIL WARN ERROR SKIP (공백 수와 무관)
sumrow() { echo "^[0-9a-f-]{36}[[:space:]]+Pod[[:space:]]+$1[[:space:]]+$2[[:space:]]+$3[[:space:]]+$4[[:space:]]+$5[[:space:]]+$6[[:space:]]"; }
FIVE='kca14-app need-app pass kca14-mix api-only skip kca14-mix app-annot error kca14-mix has-version fail kca14-soft has-tier warn'
LATE='kca14-app need-app fail kca14-mix api-only skip kca14-mix app-annot error kca14-mix has-version fail kca14-soft has-tier warn'

# 0: 정책 없음, 기존 Pod 2개, 리포트 없음, 리포트 종류별 범위
step 0a "kubectl -n kca14 get pods --show-labels"
rc_is -eq; expect '^old-nolabel +1/1 +Running .*<none>$'; expect '^sys-agent +1/1 +Running .* tier=system$'
step 0b "kubectl get clusterpolicy"
rc_is -eq; expect 'No resources found'
step 0c "kubectl -n kca14 get polr"
rc_is -eq; expect 'No resources found'
step 0d "kubectl api-resources --api-group=wgpolicyk8s.io"
rc_is -eq; expect '^clusterpolicyreports +cpolr +wgpolicyk8s\.io/v1alpha2 +false +ClusterPolicyReport$'; expect '^policyreports +polr +wgpolicyk8s\.io/v1alpha2 +true +PolicyReport$'
step 0e "kubectl api-resources --api-group=reports.kyverno.io"
rc_is -eq; expect '^clusterephemeralreports +cephr +reports\.kyverno\.io/v1 +false +ClusterEphemeralReport$'; expect '^ephemeralreports +ephr +reports\.kyverno\.io/v1 +true +EphemeralReport$'
# 1: background 스캔 → Pod마다 PolicyReport, 이름 = Pod UID
step 1a "kubectl apply -f 11-cpol-app.yaml && kubectl wait --for=condition=Ready clusterpolicy/kca14-app --timeout=60s"
rc_is -eq; expect 'clusterpolicy.kyverno.io/kca14-app created'; expect 'condition met'
settle 'kca14-app need-app fail' "$(res old-nolabel)" 60
settle 'kca14-app need-app fail' "$(res sys-agent)" 60
step 1b "kubectl -n kca14 get polr"
rc_is -eq; expect "$(sumrow old-nolabel 0 1 0 0 0)"; expect "$(sumrow sys-agent 0 1 0 0 0)"
U_OLD="$(kubectl -n kca14 get pod old-nolabel -o jsonpath='{.metadata.uid}')"
step 1c "kubectl -n kca14 get polr -o jsonpath='{range .items[?(@.scope.name==\"old-nolabel\")]}name={.metadata.name}{\"\\n\"}scope={.scope.kind}/{.scope.name}{\"\\n\"}summary=pass:{.summary.pass} fail:{.summary.fail}{\"\\n\"}{range .results[*]}{.policy} {.rule} {.result} | {.message}{\"\\n\"}{end}{end}'"
rc_is -eq; expect "^name=$U_OLD\$"; expect '^scope=Pod/old-nolabel$'; expect '^summary=pass:0 fail:1$'; expect '^kca14-app need-app fail \| validation error: app 라벨 필요\. rule need-app failed at path /metadata/labels/'
# 2: Namespace 결과 → ClusterPolicyReport, kca14 PolicyReport는 Pod만
step 2a "kubectl apply -f 12-cpol-ns-env.yaml && kubectl wait --for=condition=Ready clusterpolicy/kca14-ns-env --timeout=60s"
rc_is -eq; expect 'clusterpolicy.kyverno.io/kca14-ns-env created'; expect 'condition met'
settle 'kca14-ns-env need-env fail' "$CRES" 60
step 2b "kubectl get cpolr"
rc_is -eq; expect '^[0-9a-f-]{36}[[:space:]]+Namespace[[:space:]]+kca14[[:space:]]+0[[:space:]]+1[[:space:]]+0[[:space:]]+0[[:space:]]+0[[:space:]]'
step 2c "$CRES"
rc_is -eq; lines_are 'kca14-ns-env need-env fail'
step 2d "$KINDS"
rc_is -eq; lines_are 'Pod'
# 3: 결과 5종 (admission 경로 Pod probe)
step 3a "kubectl apply -f 13-cpol-mix.yaml -f 14-cpol-soft.yaml && kubectl wait --for=condition=Ready clusterpolicy/kca14-mix clusterpolicy/kca14-soft --timeout=60s"
rc_is -eq; expect 'kca14-mix created'; expect 'kca14-soft created'; expect 'kca14-soft condition met'
step 3b "kubectl apply -f 03-pod-probe.yaml"
rc_is -eq; expect '^pod/probe created$'
settle_n 5 "$(res probe)" 60
step 3c "$(res probe)"
rc_is -eq; lines_are "$FIVE"
step 3d "kubectl -n kca14 get polr"
rc_is -eq; expect "$(sumrow probe 1 1 1 1 1)"
step 3e "kubectl -n kca14 get polr -o jsonpath='{range .items[?(@.scope.name==\"probe\")].results[*]}{.rule} {.result} | {.message}{\"\\n\"}{end}'"
rc_is -eq; expect '^api-only skip \| preconditions not met'; expect '^app-annot error \| variable substitution failed'
# 4: reports controller 0개 → admission EphemeralReport만, PolicyReport 없음 (적용 전)
step 4a "kubectl -n kyverno scale deploy $RC --replicas=0"
rc_is -eq; expect "$RC scaled"
step 4b "kubectl -n kyverno wait --for=delete pod -l app.kubernetes.io/component=reports-controller --timeout=120s"
rc_is -eq
step 4c "kubectl apply -f 04-pod-late.yaml"
rc_is -eq; expect '^pod/late created$'
# late 중간 리포트 한 줄: 대상 이름·출처·요약 5칸·ownerReferences
ELATE="$EPHR -o jsonpath='{range .items[*]}{.metadata.annotations.audit\\.kyverno\\.io/resource\\.name} {.metadata.labels.audit\\.kyverno\\.io/source} {.spec.summary.pass} {.spec.summary.fail} {.spec.summary.warn} {.spec.summary.error} {.spec.summary.skip} owner=[{.metadata.ownerReferences[*].name}]{\"\\n\"}{end}'"
settle '^late admission ' "$ELATE" 30
step 4d "$EPHR"
rc_is -eq; expect '[[:space:]]admission[[:space:]]+(<none>[[:space:]]+)?Pod[[:space:]]+late[[:space:]]+0[[:space:]]+2[[:space:]]+1[[:space:]]+1[[:space:]]+1[[:space:]]'
step 4e "$ELATE"
rc_is -eq; expect '^late admission 0 2 1 1 1 owner=\[\]$'
step 4f "$SCOPES"
rc_is -eq; reject '^late$'
# 5: 다시 시작 → 병합, EphemeralReport 삭제 (적용 후, 4 ↔ 5)
step 5a "kubectl -n kyverno scale deploy $RC --replicas=1"
rc_is -eq; expect "$RC scaled"
step 5b "kubectl -n kyverno rollout status deploy/$RC --timeout=180s"
rc_is -eq; expect 'successfully rolled out'
settle 'kca14-app need-app fail' "$(res late)" 60
settle_n 5 "$(res late)" 30
step 5c "$(res late)"
rc_is -eq; lines_are "$LATE"
settle_not '.' "$EPHR -o name" 30
step 5d "$EPHR -o name"
rc_is -eq; reject '.'
# 6: Pod 삭제 → 그 PolicyReport 삭제
step 6a "kubectl -n kca14 delete pod late"
rc_is -eq; expect 'pod "late" deleted'
settle_not '^late$' "$SCOPES" 30
step 6b "$SCOPES | sort"
rc_is -eq; lines_are 'old-nolabel probe sys-agent'
step 6c "kubectl -n kca14 get polr"
rc_is -eq; expect "$(sumrow old-nolabel 0 2 1 1 1)"; expect "$(sumrow sys-agent 1 2 0 1 1)"; expect "$(sumrow probe 1 1 1 1 1)"; reject '[[:space:]]late[[:space:]]'
# 7: Enforce → 같은 Pod 거부·리포트 없음, old-nolabel fail 유지
step 7a "kubectl apply -f 15-cpol-app-enforce.yaml"
rc_is -eq; expect 'clusterpolicy.kyverno.io/kca14-app configured'
if settle 'rule need-app failed' "kubectl apply $DRY -f 04-pod-late.yaml"; then
  step 7b "kubectl apply -f 04-pod-late.yaml"
  rc_is -ne; expect 'admission webhook "validate\.kyverno\.svc-fail" denied the request'; expect 'resource Pod/kca14/late was blocked'; expect '^kca14-app:$'; expect 'rule need-app failed at path /metadata/labels/app/'; reject '^pod/late created'
else
  ng "7b Enforce 거부가 dry-run에서 확인되지 않아 실제 요청 생략"
fi
step 7b2 "kubectl -n kca14 get pod late --ignore-not-found -o name"
rc_is -eq; reject '.'
step 7c "$SCOPES | sort"
rc_is -eq; lines_are 'old-nolabel probe sys-agent'
settle 'kca14-app need-app fail' "$(res old-nolabel)" 30
step 7d "$(res old-nolabel) | grep kca14-app"
rc_is -eq; lines_are 'kca14-app need-app fail'

# 실습형 문항 KCA-D6-007: 학습자 답안(KCA_Q007_FILE) 또는 풀이 파일 판정, 처음 상태(reset)에서 시작
SOL="${KCA_Q007_FILE:-../../exams/items/KCA-D6-007.solution.yaml}"
Q1="kubectl wait clusterpolicy/kca14-report-check --for=condition=Ready --timeout=60s >/dev/null && kubectl get clusterpolicy kca14-report-check -o jsonpath='bg={.spec.background} actions={.spec.rules[*].validate.failureAction} lab={.metadata.labels.lecture\\.kca/lab}{\"\\n\"}'"
Q2="for i in \$(seq 1 60); do $(res old-nolabel) | grep -q 'kca14-report-check team-label fail' && break; sleep 2; done; kubectl -n kca14 get pod old-nolabel -o jsonpath='old-nolabel={.status.phase}{\"\\n\"}'; $(res old-nolabel)"
Q3="for i in \$(seq 1 60); do $(res sys-agent) | grep -q 'kca14-report-check team-label skip' && break; sleep 2; done; $(res sys-agent)"
Q4="for i in \$(seq 1 60); do $(res new-team) | grep -q 'kca14-report-check team-label pass' && break; sleep 2; done; $(res new-team)"
Q5="for i in \$(seq 1 60); do $CRES | grep -q 'kca14-report-check ns-owner fail' && break; sleep 2; done; $CRES; kubectl get ns kca14 -o jsonpath='ns-owner=[{.metadata.labels.owner}]{\"\\n\"}'"
Q6="$KINDS"
if [ -f "$SOL" ]; then
  echo; echo "초기화: 과제 시작 상태(정책 없음, old-nolabel·sys-agent)"
  ( lab_reset ) || { echo "STOP: 과제 전 reset 실패"; exit 1; }
  U_OLD="$(kubectl -n kca14 get pod old-nolabel -o jsonpath='{.metadata.uid}')"
  U_SYS="$(kubectl -n kca14 get pod sys-agent -o jsonpath='{.metadata.uid}')"
  U_NS="$(kubectl get ns kca14 -o jsonpath='{.metadata.uid}')"
  step Q007 "kubectl apply -f \"\$SOL\""
  rc_is -eq; expect '^clusterpolicy.kyverno.io/kca14-report-check (created|configured|unchanged)$'
  if [ "$rc" -eq 0 ]; then
    step Q007r "kubectl -n kca14 run new-team --image=nginx:1.27 --labels=team=dev"
    rc_is -eq; expect '^pod/new-team created$'
    step Q007a "$Q1"
    rc_is -eq; lines_are 'bg=true actions=Audit Audit lab=kca14'
    step Q007b "$Q2"
    rc_is -eq; expect '^old-nolabel=Running$'; expect '^kca14-report-check team-label fail$'
    step Q007c "$Q3"
    rc_is -eq; expect '^kca14-report-check team-label skip$'; reject 'team-label (fail|pass)'
    step Q007d "$Q4"
    rc_is -eq; expect '^kca14-report-check team-label pass$'; reject 'team-label fail'
    step Q007e "$Q5"
    rc_is -eq; expect '^kca14-report-check ns-owner fail$'; expect '^ns-owner=\[\]$'; reject 'team-label'
    step Q007f "$Q6"
    rc_is -eq; lines_are 'Pod'
    # 추가: 정책 라벨로 찾기, 기존 리소스 보존(UID·라벨), Namespace 결과가 PolicyReport에 없음
    step Q007l "kubectl get clusterpolicy -l lecture.kca/lab=kca14 -o name"
    rc_is -eq; expect '^clusterpolicy.kyverno.io/kca14-report-check$'
    step Q007u "kubectl -n kca14 get pod old-nolabel sys-agent -o jsonpath='{range .items[*]}{.metadata.uid}{\"\\n\"}{end}' && kubectl get ns kca14 -o jsonpath='{.metadata.uid}{\"\\n\"}'"
    rc_is -eq; lines_are "$U_OLD $U_SYS $U_NS"
    step Q007v "kubectl -n kca14 get pod old-nolabel sys-agent -o jsonpath='{range .items[*]}{.metadata.name}={.metadata.labels}{\"\\n\"}{end}'"
    rc_is -eq; lines_are 'old-nolabel= sys-agent={"tier":"system"}'
    step Q007k "$SCOPES | sort"
    rc_is -eq; reject '^kca14$'
  else
    ng "Q007 답안 적용 실패, 과제 판정 생략"
  fi
  step Q007z "kubectl -n kca14 delete pod new-team --ignore-not-found && kubectl delete clusterpolicy kca14-report-check --ignore-not-found"
  rc_is -eq
  # 음성(풀이 파일일 때만, 판정 기준 점검): preconditions를 exclude(tier: system)로 바꾼 사본을 처음 상태에서 적용하면 sys-agent에 결과가 없음
  #   같은 정책·규칙 이름을 수정만 하면 이전 skip 행이 병합으로 남으므로 reset 뒤 새로 적용
  if [ -z "${KCA_Q007_FILE:-}" ]; then
    NEG="$(mktemp "${TMPDIR:-/tmp}/kca14-q007-XXXXXX")" || { ng "Q007n 임시 파일 생성 실패"; NEG=""; }
    if [ -n "$NEG" ] && awk '
      /^      preconditions:/ {skip=1; print "      exclude:"; print "        any:"; print "          - resources:"; print "              kinds:"; print "                - Pod"; print "              selector:"; print "                matchLabels:"; print "                  tier: system"; next}
      skip && /^      [a-z]/ {skip=0}
      !skip {print}' "$SOL" > "$NEG" && grep -q '^      exclude:' "$NEG" && ! grep -q 'preconditions' "$NEG"; then
      echo; echo "초기화: 음성 확인 시작 상태"
      ( lab_reset ) || { rm -f "${NEG:?}"; echo "STOP: 음성 확인 전 reset 실패"; exit 1; }
      step Q007n "kubectl apply -f \"\$NEG\""
      rc_is -eq; expect 'kca14-report-check created'
      # 같은 정책의 다른 대상(old-nolabel fail)이 생긴 뒤 sys-agent 조회
      settle 'kca14-report-check team-label fail' "$(res old-nolabel)" 60 || ng "Q007n old-nolabel 결과 없음(스캔 미완료)"
      step Q007n2 "$(res sys-agent)"
      rc_is -eq; reject 'kca14-report-check team-label'
      step Q007n3 "kubectl -n kca14 get pod sys-agent -o name"
      rc_is -eq; expect '^pod/sys-agent$'
      step Q007nz "kubectl delete clusterpolicy kca14-report-check"
      rc_is -eq
    else
      ng "Q007n 음성 사본을 만들 수 없음(풀이 구조 확인)"
    fi
    [ -z "$NEG" ] || rm -f "${NEG:?}"
  fi
else
  echo; echo "SKIP: 문항 풀이 파일 없음(학습자 패키지), KCA-D6-007 판정 생략"
fi
echo; echo "RESULT pass=$pass fail=$fail"
echo "실습 리소스는 남겨 둠. 초기화: ./reset.sh"
[ "$fail" -eq 0 ]
