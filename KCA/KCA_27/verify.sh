#!/usr/bin/env bash
# usage: ./verify.sh
# 로컬 out/ 삭제 후 가이드 전 단계(0~9)·과제를 자동 실행하고 단계별 PASS/FAIL 판정. 클러스터 없음(Kyverno CLI v1.19.2만)
# 과제 KCA-D3-018 답안: KCA_Q018_FILE → answer/kca27-test.yaml → exams 풀이 순(학습자 패키지에 풀이 없음 → 답안이 없으면 SKIP)
set -uo pipefail
. "$(dirname "$0")/lib.sh"
mode_init "${1:-}"
kyverno_check
SOLF="$LAB_DIR/../../exams/items/KCA-D3-018.solution.yaml"
# 답안 경로: 지정값은 호출 위치 기준 → 실습 폴더 기준 순으로 찾아 절대 경로로 고정
QSRC=""
if [ -n "${KCA_Q018_FILE:-}" ]; then
  case "$KCA_Q018_FILE" in
    /*) ;;
    *) if [ -f "$KCA_Q018_FILE" ]; then KCA_Q018_FILE="$PWD/$KCA_Q018_FILE"; elif [ -f "$LAB_DIR/$KCA_Q018_FILE" ]; then KCA_Q018_FILE="$LAB_DIR/$KCA_Q018_FILE"; fi ;;
  esac
  [ -f "$KCA_Q018_FILE" ] || { echo "STOP: KCA_Q018_FILE 없음: $KCA_Q018_FILE (실습 판정 전 중단)"; exit 1; }
  # 초기화가 out/ 를 지우므로 out/ 안 답안은 받지 않음
  case "$(cd "$(dirname "$KCA_Q018_FILE")" && pwd)/" in "$OUT_DIR"/*) echo "STOP: 답안이 out/ 안에 있음(초기화로 삭제됨): answer/ 등 다른 위치로 옮긴 뒤 재실행"; exit 1 ;; esac
  QSRC="지정 파일"
elif [ -f "$LAB_DIR/answer/kca27-test.yaml" ]; then
  KCA_Q018_FILE="$LAB_DIR/answer/kca27-test.yaml"; QSRC="answer/kca27-test.yaml"
elif [ -f "$SOLF" ]; then
  KCA_Q018_FILE="$(cd "$(dirname "$SOLF")" && pwd)/$(basename "$SOLF")"; QSRC="풀이"
fi
# 답안 구조(초기화 전): cli.kyverno.io/v1alpha1 Test 문서 1개
if [ -n "$QSRC" ]; then
  qa="$(grep -E '^apiVersion:' "$KCA_Q018_FILE" | tr -d ' "\r' | tr '\n' ' ')"
  qk="$(grep -E '^kind:' "$KCA_Q018_FILE" | tr -d ' "\r' | tr '\n' ' ')"
  [ "$qa" = "apiVersion:cli.kyverno.io/v1alpha1 " ] && [ "$qk" = "kind:Test " ] \
    || { echo "STOP: 답안은 cli.kyverno.io/v1alpha1 Test 문서 1개(현재: ${qa:-apiVersion 없음}/${qk:-kind 없음})"; exit 1; }
  export KCA_Q018_FILE
fi
cd "$LAB_DIR" || { echo "STOP: 실습 폴더 이동 실패: $LAB_DIR"; exit 1; }
echo "초기화: 로컬 out/ 삭제"
( local_reset ) || { echo "STOP: 로컬 초기화 실패"; exit 1; }
echo "kyverno $kyv ($(tilde "$KYVERNO")), 과제 답안: ${QSRC:-없음}, 클러스터: 없음(이 실습은 사용 안 함)"

pass=0; fail=0
ok()  { echo "PASS: $1"; pass=$((pass+1)); }
ng()  { echo "FAIL: $1"; fail=$((fail+1)); }
# kyverno.io deprecated 경고: test는 "  Warning: <파일>: kyverno.io/v1 ClusterPolicy is deprecated ..." 형식(앞 공백), 줄 전체 삭제
dropw() { sed -E '/^ *Warning: ([^ ]+: )?kyverno\.io\/v[0-9a-z]+ [A-Za-z]+ is deprecated.*$/d' <<<"$1"; }
# step: 출력은 그대로 기록, 판정용 out에서는 deprecated 경고 제외, rc는 명령 종료 코드(kyverno 명령은 끝의 echo가 rc=<종료 코드> 줄을 출력)
step() { echo; echo "## $1"; echo "\$ $2"; out="$(eval "$2" 2>&1)"; rc=$?; echo "$out"; out="$(dropw "$out")"; }
# 판정은 here-string 입력(파이프 + pipefail에서 grep -q 조기 종료로 생기는 SIGPIPE 오판 방지)
expect()   { grep -qE -- "$1" <<<"$out" && ok "$1" || ng "$1"; }
expect_f() { grep -qF -- "$1" <<<"$out" && ok "$1" || ng "$1"; }
reject_f() { grep -qF -- "$1" <<<"$out" && ng "없어야 함: $1" || ok "없음: $1"; }
# line_is: 고정 문자열이 한 줄 전체
line_is()  { grep -qxF -- "$1" <<<"$out" && ok "줄 = $1" || ng "줄 = $1"; }
# rcl N: 출력에서 rc= 로 시작하는 줄이 정확히 하나, 그 줄이 rc=N
rcl() { r="$(grep -E '^rc=' <<<"$out")"; [ "$r" = "rc=$1" ] && ok "kyverno 종료 코드 $1" || ng "kyverno 종료 코드 $(tr '\n' ' ' <<<"${r:-없음}")(기대 rc=$1)"; }
rc_is() { [ "$rc" "$1" 0 ] && ok "exit $rc" || ng "exit $rc"; }
same() { [ "$out" = "$1" ] && ok "출력 = $(tr '\n' '|' <<<"$1")" || ng "출력 = $(tr '\n' '|' <<<"$1") (실제: $(tr '\n' '|' <<<"$out"))"; }
# cnt "<정규식>" N: 일치하는 줄 수가 정확히 N
cnt() { c="$(grep -cE -- "$1" <<<"$out")"; [ "$c" = "$2" ] && ok "$1 줄 $2개" || ng "$1 줄 ${c}개 (기대 $2)"; }
# row POLICY RULE RESOURCE RESULT REASON [MESSAGE 앞부분]: 결과 표에서 정확히 한 행(열 사이 공백 폭 무관, 정규식 특수문자 없는 값만)
row() { cnt "^│ *[0-9]+ *│ $1 *│ $2 *│ $3 *│ $4 *│ $5 *│${6:+ $6}" 1; }
HDR='^│ ID *│ POLICY *│ RULE *│ RESOURCE *│ RESULT *│ REASON *│$'
HDRM='^│ ID *│ POLICY *│ RULE *│ RESOURCE *│ RESULT *│ REASON *│ MESSAGE *│$'
# sum P F: Test Summary 줄이 정확히 하나, 값 일치
sum() { r="$(grep -E '^Test Summary:' <<<"$out")"; [ "$r" = "Test Summary: $1 tests passed and $2 tests failed" ] && ok "줄 = $r" || ng "Test Summary: $1 tests passed and $2 tests failed (실제: $(tr '\n' '|' <<<"${r:-없음}"))"; }
E='; rc=$?; echo; echo "rc=${rc}"'
P=v1/Pod/kca27

# 0: 폴더 하나(기본 파일 이름 kyverno-test.yaml), 결과 표 형식
step 0a "mkdir -p out/owner && cp 10-cpol-owner.yaml 11-pods.yaml out/owner/ && cp 30-test-owner.yaml out/owner/kyverno-test.yaml && ls out/owner"
rc_is -eq; same '10-cpol-owner.yaml
11-pods.yaml
kyverno-test.yaml'
step 0b "kyverno test out/owner --remove-color$E"
line_is 'Loading test  ( out/owner/kyverno-test.yaml ) ...'
expect "$HDR"; cnt '^│ *[0-9]+ *│ kca27-owner' 5
row kca27-owner need-owner "$P/app1" Pass Ok; row kca27-owner need-owner v1/Pod/default/stray Pass Ok; row kca27-owner need-owner "$P/noowner" Pass Ok
row kca27-owner deny-default "$P/app1" Pass Ok; row kca27-owner deny-default v1/Pod/default/stray Pass Ok
sum 5 0; reject_f 'Error:'; rcl 0

# 1: -f 파일 이름, --detailed-results MESSAGE = 실제 판정
step 1 "kyverno test . -f 30-test-owner.yaml --remove-color --detailed-results$E"
line_is 'Loading test  ( 30-test-owner.yaml ) ...'
expect "$HDRM"
row kca27-owner need-owner "$P/noowner" Pass Ok 'validation error: owner label required'
row kca27-owner deny-default "$P/app1" Pass Ok "validation rule 'deny-default' passed\\."
row kca27-owner deny-default v1/Pod/default/stray Pass Ok 'Pods in default namespace not allowed'
sum 5 0; rcl 0

# 2: deny 조건 거짓 → pass(1.19 문서: deny는 pass 없음), skip 기대는 실패
step 2 "kyverno test . -f 31-test-deny-skip.yaml --remove-color --detailed-results$E"
row kca27-owner deny-default "$P/app1" Fail 'Want skip, got pass' "validation rule 'deny-default' passed\\."
sum 0 1; line_is 'Error: 1 tests failed'; rcl 1

# 3: 기대≠실제 행, --fail-only
step 3a "kyverno test . -f 32-test-regress.yaml --remove-color$E"
row kca27-owner need-owner "$P/app1" Pass Ok; row kca27-owner need-owner "$P/noowner" Fail 'Want pass, got fail'
row kca27-owner deny-default v1/Pod/default/stray Pass Ok
sum 2 1; line_is 'Error: 1 tests failed'; rcl 1
step 3b "kyverno test . -f 32-test-regress.yaml --remove-color --fail-only$E"
line_is 'Test Summary: 1 out of 3 tests failed'; expect_f 'Aggregated Failed Test Cases :'
row kca27-owner need-owner "$P/noowner" Fail 'Want pass, got fail'; cnt '^│ *[0-9]+ *│ kca27-owner' 1
line_is 'Error: 1 tests failed'; rcl 1

# 4: userinfo로 exclude → 기대값(fail)과 무관하게 Pass·Excluded
step 4a "kyverno test . -f 33-test-cm.yaml --remove-color --detailed-results$E"
row kca27-cm-guard admin-only v1/ConfigMap/kca27/app-cfg Pass Ok 'only cluster-admin may change ConfigMaps'
reject_f 'Excluded'; sum 1 0; rcl 0
step 4b "kyverno test . -f 34-test-cm-admin.yaml --remove-color --detailed-results$E"
line_is '  Loading user infos ...'
row kca27-cm-guard admin-only v1/ConfigMap/kca27/app-cfg Pass Excluded Excluded
sum 1 0; rcl 0

# 5: variables 없음 → 결과 행 없이 0/0·rc 0, variables → patchedResources 비교 통과
step 5a "kyverno test . -f 36-test-mutate-novars.yaml --remove-color$E"
reject_f '│ ID'; sum 0 0; rcl 0
step 5b "kyverno test . -f 35-test-mutate.yaml --remove-color --detailed-results$E"
row kca27-cc add-cc "$P/app1" Pass Ok 'mutated Pod/app1 in namespace kca27'
sum 1 0; rcl 0

# 6: generate clone → generatedResource·cloneSourceResource
step 6 "kyverno test . -f 37-test-gen.yaml --remove-color$E"
row kca27-ns-setup copy-cfg /shared-cfg Pass Ok
sum 1 0; rcl 0

# 7: apiCallResponses 없음 → error, 있음 → 일치
step 7a "kyverno test . -f 39-test-lb-noapi.yaml --remove-color$E"
row kca27-lb one-lb v1/Service/kca27/edge Fail 'Want fail, got error'
sum 0 1; line_is 'Error: 1 tests failed'; rcl 1
step 7b "kyverno test . -f 38-test-lb.yaml --remove-color --detailed-results$E"
row kca27-lb one-lb v1/Service/kca27/edge Pass Ok 'LoadBalancer already exists: 1'
sum 1 0; rcl 0

# 8: 하위 폴더 탐색, 요약 합산, 실패 폴더 추가 → 1
step 8a "mkdir -p out/ci/pods out/ci/team/cm && cp 10-cpol-owner.yaml 11-pods.yaml out/ci/pods/ && cp 30-test-owner.yaml out/ci/pods/kyverno-test.yaml && cp 12-cpol-cm-guard.yaml 13-cm.yaml 14-userinfo-admin.yaml out/ci/team/cm/ && cp 34-test-cm-admin.yaml out/ci/team/cm/kyverno-test.yaml"
rc_is -eq; same ''
step 8b "kyverno test out/ci --remove-color$E"
line_is 'Loading test  ( out/ci/pods/kyverno-test.yaml ) ...'; line_is 'Loading test  ( out/ci/team/cm/kyverno-test.yaml ) ...'
cnt "$HDR" 2; cnt '^│ *[0-9]+ *│ kca27-owner *│ [a-z-]+ *│ [^│]+│ Pass *│ Ok *│$' 5
row kca27-cm-guard admin-only v1/ConfigMap/kca27/app-cfg Pass Excluded
sum 6 0; reject_f 'Error:'; rcl 0
step 8c "mkdir -p out/ci/deny && cp 10-cpol-owner.yaml 11-pods.yaml out/ci/deny/ && cp 31-test-deny-skip.yaml out/ci/deny/kyverno-test.yaml"
rc_is -eq; same ''
step 8d "kyverno test out/ci --remove-color$E"
line_is 'Loading test  ( out/ci/deny/kyverno-test.yaml ) ...'; cnt "$HDR" 3
row kca27-owner deny-default "$P/app1" Fail 'Want skip, got pass'
sum 6 1; line_is 'Error: 1 tests failed'; rcl 1

# 9: 테스트 없음 → 0, --require-tests → 1
step 9a "mkdir -p out/none && kyverno test out/none$E"
line_is 'No test yamls available'; reject_f 'Error:'; rcl 0
step 9b "kyverno test out/none --require-tests$E"
line_is 'No test yamls available'; line_is 'Error: no tests found'; rcl 1

# 실습형 문항 KCA-D3-018: 문항 검증 명령 2개(문항 원문 그대로), 정답 상태 줄(!는 없어야 함)
Q1="$(cat <<'QCMD'
d="$(mktemp -d)"; cp "${KCA_Q018_FILE:-answer/kca27-test.yaml}" "$d/kyverno-test.yaml"
cat > "$d/policy.yaml" <<'Y'
apiVersion: kyverno.io/v1
kind: ClusterPolicy
metadata:
  name: kca27-team
spec:
  background: false
  rules:
    - name: need-team
      match:
        any:
          - resources:
              kinds:
                - Pod
      validate:
        failureAction: Enforce
        message: "team label required"
        pattern:
          metadata:
            labels:
              team: "?*"
---
apiVersion: kyverno.io/v1
kind: ClusterPolicy
metadata:
  name: kca27-tier
spec:
  background: false
  rules:
    - name: add-tier
      match:
        any:
          - resources:
              kinds:
                - Pod
      preconditions:
        all:
          - key: "{{ request.operation }}"
            operator: Equals
            value: CREATE
      mutate:
        patchStrategicMerge:
          metadata:
            labels:
              +(tier): "{{ request.tier }}"
Y
cat > "$d/pods.yaml" <<'Y'
apiVersion: v1
kind: Pod
metadata:
  name: web
  namespace: kca27
  labels:
    team: a
spec:
  containers:
    - name: web
      image: nginx:1.27
---
apiVersion: v1
kind: Pod
metadata:
  name: noteam
  namespace: kca27
spec:
  containers:
    - name: web
      image: nginx:1.27
---
apiVersion: v1
kind: Pod
metadata:
  name: legacy
  namespace: kca27
  labels:
    team: b
spec:
  containers:
    - name: web
      image: nginx:1.27
Y
cat > "$d/values.yaml" <<'Y'
apiVersion: cli.kyverno.io/v1alpha1
kind: Values
metadata:
  name: values
globalValues:
  request.tier: web
policies:
  - name: kca27-tier
    resources:
      - name: legacy
        values:
          request.operation: UPDATE
Y
cat > "$d/web-patched.yaml" <<'Y'
apiVersion: v1
kind: Pod
metadata:
  name: web
  namespace: kca27
  labels:
    team: a
    tier: web
spec:
  containers:
    - name: web
      image: nginx:1.27
Y
kyverno test "$d" --remove-color --detailed-results; rc=$?; echo; echo "rc=${rc}"; rm -rf "${d:?}"
QCMD
)"
X1="$(cat <<'QEXP'
Test Summary: 5 tests passed and 0 tests failed
rc=0
validation error: team label required
mutated Pod/web in namespace kca27
preconditions not met
!Excluded
!Invalid Policy
QEXP
)"
Q2="$(cat <<'QCMD'
d="$(mktemp -d)"; cp "${KCA_Q018_FILE:-answer/kca27-test.yaml}" "$d/kyverno-test.yaml"
cat > "$d/policy.yaml" <<'Y'
apiVersion: kyverno.io/v1
kind: ClusterPolicy
metadata:
  name: kca27-team
spec:
  background: false
  rules:
    - name: need-team
      match:
        any:
          - resources:
              kinds:
                - Pod
      validate:
        failureAction: Enforce
        message: "team label required"
        pattern:
          metadata:
            labels:
              team: "?*"
---
apiVersion: kyverno.io/v1
kind: ClusterPolicy
metadata:
  name: kca27-tier
spec:
  background: false
  rules:
    - name: add-tier
      match:
        any:
          - resources:
              kinds:
                - Pod
      preconditions:
        all:
          - key: "{{ request.operation }}"
            operator: Equals
            value: CREATE
      mutate:
        patchStrategicMerge:
          metadata:
            labels:
              +(tier): "{{ request.tier }}"
Y
cat > "$d/pods.yaml" <<'Y'
apiVersion: v1
kind: Pod
metadata:
  name: web
  namespace: kca27
  labels:
    team: a
spec:
  containers:
    - name: web
      image: nginx:1.27
---
apiVersion: v1
kind: Pod
metadata:
  name: noteam
  namespace: kca27
spec:
  containers:
    - name: web
      image: nginx:1.27
---
apiVersion: v1
kind: Pod
metadata:
  name: legacy
  namespace: kca27
  labels:
    team: b
spec:
  containers:
    - name: web
      image: nginx:1.27
Y
cat > "$d/values.yaml" <<'Y'
apiVersion: cli.kyverno.io/v1alpha1
kind: Values
metadata:
  name: values
globalValues:
  request.tier: web
Y
cat > "$d/web-patched.yaml" <<'Y'
apiVersion: v1
kind: Pod
metadata:
  name: web
  namespace: kca27
  labels:
    team: a
    tier: api
spec:
  containers:
    - name: web
      image: nginx:1.27
Y
kyverno test "$d" --remove-color --detailed-results; rc=$?; echo; echo "rc=${rc}"; rm -rf "${d:?}"
QCMD
)"
X2="$(cat <<'QEXP'
Resource diff
Want skip, got pass
Test Summary: 3 tests passed and 2 tests failed
rc=1
QEXP
)"
# qcheck <기대 블록>: "!문구" 없음, "rc=N"·"Test Summary: ..." 한 줄 전체, 나머지 포함
qcheck() {
  while IFS= read -r l; do
    [ -n "$l" ] || continue
    case "$l" in
      '!'*) reject_f "${l#!}" ;;
      rc=*) rcl "${l#rc=}" ;;
      'Test Summary: '*) line_is "$l" ;;
      *) expect_f "$l" ;;
    esac
  done <<EOF_X
$1
EOF_X
}
if [ -n "$QSRC" ]; then
  echo; echo "과제 답안: $QSRC ($(tilde "$KCA_Q018_FILE"))"
  step Q018a "$Q1"; qcheck "$X1"
  step Q018b "$Q2"; qcheck "$X2"
  # 음성(풀이 파일일 때만, 판정 기준 점검): 틀린 답안 2종이 정답 상태와 달라야 함
  if [ "$QSRC" = "풀이" ]; then
    SOL="$KCA_Q018_FILE"
    ND="$(mktemp -d "${TMPDIR:-/tmp}/kca27-q018-XXXXXX")" || ND=""
    if [ -n "$ND" ]; then
      NEG="$ND/negative.yaml"
      # 음성 1: variables 줄 삭제 → 검증 1이 3 passed 1 failed·Excluded(정답 상태 5 passed·Excluded 없음과 다름)
      if grep -v '^variables:' "$SOL" > "$NEG" && ! grep -q '^variables:' "$NEG"; then
        KCA_Q018_FILE="$NEG"; step Q018n1 "$Q1"
        sum 3 1; expect_f 'Excluded'; rcl 1
        grep -qxF 'Test Summary: 5 tests passed and 0 tests failed' <<<"$out" && ng "음성 1(variables 없음)이 검증 1 정답 상태와 같음" || ok "음성 1(variables 없음)은 검증 1 정답 상태와 다름"
      else ng "Q018n1 음성 사본을 만들 수 없음(풀이 구조 확인)"; fi
      # 음성 2: patchedResources 줄 삭제 → 검증 2에 Resource diff 없음(정답 상태와 다름)
      if grep -v 'patchedResources:' "$SOL" > "$NEG" && ! grep -q 'patchedResources:' "$NEG"; then
        KCA_Q018_FILE="$NEG"; step Q018n2 "$Q2"
        reject_f 'Resource diff'; expect_f 'Want skip, got pass'; sum 4 1; rcl 1
        grep -qF 'Resource diff' <<<"$out" && ng "음성 2(patchedResources 없음)가 검증 2 정답 상태와 같음" || ok "음성 2(patchedResources 없음)는 검증 2 정답 상태와 다름"
      else ng "Q018n2 음성 사본을 만들 수 없음(풀이 구조 확인)"; fi
      KCA_Q018_FILE="$SOL"
      rm -rf "${ND:?}"
    else
      ng "음성 사본 임시 폴더 생성 실패"
    fi
  fi
else
  echo; echo "SKIP: 과제 답안 없음(answer/kca27-test.yaml 또는 KCA_Q018_FILE), KCA-D3-018 판정 생략"
fi
echo; echo "RESULT pass=$pass fail=$fail"
echo "로컬 out/는 남겨 둠. 초기화: ./reset.sh"
[ "$fail" -eq 0 ]
