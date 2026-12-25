#!/usr/bin/env bash
# usage: ./verify.sh
# 로컬 out/ 삭제(클러스터 kca26이 있으면 Namespace kca26도 다시 생성)한 뒤 가이드 전 단계(0~10)·과제를 자동 실행하고 단계별 PASS/FAIL 판정
# 0~9단계·과제: Kyverno CLI v1.19.2만, 10단계: 클러스터 kca26(./setup.sh)이 없으면 SKIP
# 과제 KCA-D3-008 답안: KCA_Q008_FILE → answer/kca26-cli.yaml → exams 풀이 순(학습자 패키지에 풀이 없음 → 답안이 없으면 SKIP)
set -uo pipefail
. "$(dirname "$0")/lib.sh"
mode_init "${1:-}"
kyverno_check
SOLF="$LAB_DIR/../../exams/items/KCA-D3-008.solution.yaml"
# 답안 경로: 지정값은 호출 위치 기준 → 실습 폴더 기준 순으로 찾아 절대 경로로 고정
QSRC=""
if [ -n "${KCA_Q008_FILE:-}" ]; then
  case "$KCA_Q008_FILE" in
    /*) ;;
    *) if [ -f "$KCA_Q008_FILE" ]; then KCA_Q008_FILE="$PWD/$KCA_Q008_FILE"; elif [ -f "$LAB_DIR/$KCA_Q008_FILE" ]; then KCA_Q008_FILE="$LAB_DIR/$KCA_Q008_FILE"; fi ;;
  esac
  [ -f "$KCA_Q008_FILE" ] || { echo "STOP: KCA_Q008_FILE 없음: $KCA_Q008_FILE (실습 판정 전 중단)"; exit 1; }
  QSRC="지정 파일"
elif [ -f "$LAB_DIR/answer/kca26-cli.yaml" ]; then
  KCA_Q008_FILE="$LAB_DIR/answer/kca26-cli.yaml"; QSRC="answer/kca26-cli.yaml"
elif [ -f "$SOLF" ]; then
  KCA_Q008_FILE="$(cd "$(dirname "$SOLF")" && pwd)/$(basename "$SOLF")"; QSRC="풀이"
fi
# 답안 구조(초기화 전): kyverno.io/v1 ClusterPolicy 문서 2개, 이름 kca26-enforce·kca26-audit
if [ -n "$QSRC" ]; then
  qa="$(grep -E '^apiVersion:' "$KCA_Q008_FILE" | tr -d ' "\r' | tr '\n' ' ')"
  qk="$(grep -E '^kind:' "$KCA_Q008_FILE" | tr -d ' "\r' | tr '\n' ' ')"
  qn="$(grep -E '^  name:' "$KCA_Q008_FILE" | tr -d ' "\r' | LC_ALL=C sort | tr '\n' ' ')"
  [ "$qa" = "apiVersion:kyverno.io/v1 apiVersion:kyverno.io/v1 " ] && [ "$qk" = "kind:ClusterPolicy kind:ClusterPolicy " ] \
    || { echo "STOP: 답안은 kyverno.io/v1 ClusterPolicy 문서 2개(현재: ${qa:-apiVersion 없음}/${qk:-kind 없음})"; exit 1; }
  [ "$qn" = "name:kca26-audit name:kca26-enforce " ] || { echo "STOP: 답안 정책 이름은 kca26-enforce·kca26-audit(현재: ${qn:-없음})"; exit 1; }
  export KCA_Q008_FILE
fi
# 클러스터(10단계): 없으면 SKIP, 있고 소유 아니면 중단
st="$(cluster_state)" || st=""
case "$st" in
  none) CL=0 ;;
  owned) CL=1 ;;
  foreign) owned || true; echo "STOP: $(owner_hint)"; exit 1 ;;
  *) echo "STOP: 클러스터 상태 확인 실패"; exit 1 ;;
esac
cd "$LAB_DIR"
echo "초기화: 로컬 out/ 삭제$( [ "$CL" = 1 ] && echo ", Namespace kca26 다시 생성")"
( local_reset ) || { echo "STOP: 로컬 초기화 실패"; exit 1; }
if [ "$CL" = 1 ]; then
  ( lab_reset ) || { echo "STOP: reset 실패"; exit 1; }
  export KUBECONFIG="$KCFG" KCA26_KCFG="$KCFG"
  [ "$(kubectl config current-context)" = "$CTX" ] || { echo "STOP: 전용 kubeconfig context 불일치"; exit 1; }
fi
echo "kyverno $kyv ($(tilde "$KYVERNO")), 과제 답안: ${QSRC:-없음}, 클러스터: $( [ "$CL" = 1 ] && echo "$CLUSTER" || echo "없음(10단계 SKIP)")"

pass=0; fail=0
ok()  { echo "PASS: $1"; pass=$((pass+1)); }
ng()  { echo "FAIL: $1"; fail=$((fail+1)); }
# kyverno.io deprecated 경고: CLI는 "Warning: <파일>: kyverno.io/v1 ClusterPolicy is deprecated ..." 형식, 줄 전체 삭제
dropw() { sed -E '/^Warning: ([^ ]+: )?kyverno\.io\/v[0-9a-z]+ [A-Za-z]+ is deprecated.*$/d' <<<"$1"; }
# step: 출력은 그대로 기록, 판정용 out에서는 deprecated 경고 제외, rc는 명령 종료 코드(kyverno 명령은 끝의 echo가 rc=<종료 코드> 줄을 출력)
step() { echo; echo "## $1"; echo "\$ $2"; out="$(eval "$2" 2>&1)"; rc=$?; echo "$out"; out="$(dropw "$out")"; }
# 판정은 here-string 입력(파이프 + pipefail에서 grep -q 조기 종료로 생기는 SIGPIPE 오판 방지)
expect()   { grep -qE -- "$1" <<<"$out" && ok "$1" || ng "$1"; }
expect_f() { grep -qF -- "$1" <<<"$out" && ok "$1" || ng "$1"; }
reject_f() { grep -qF -- "$1" <<<"$out" && ng "없어야 함: $1" || ok "없음: $1"; }
# line_is: 고정 문자열이 한 줄 전체(요약 줄 끝 공백 1개 허용)
line_is()  { grep -qxF -e "$1" -e "$1 " <<<"$out" && ok "줄 = $1" || ng "줄 = $1"; }
# rcl N: 출력의 rc=<종료 코드> 줄이 정확히 하나, 값 N
rcl() { r="$(grep -E '^rc=[0-9]+$' <<<"$out")"; [ "$r" = "rc=$1" ] && ok "kyverno 종료 코드 $1" || ng "kyverno 종료 코드 ${r:-없음} (기대 rc=$1)"; }
rc_is() { [ "$rc" "$1" 0 ] && ok "exit $rc" || ng "exit $rc"; }
# same "<기대>": 경고 줄을 뺀 출력 전체가 기대와 같음
same() { [ "$out" = "$1" ] && ok "출력 = $(tr '\n' '|' <<<"$1")" || ng "출력 = $(tr '\n' '|' <<<"$1") (실제: $(tr '\n' '|' <<<"$out"))"; }
E='; rc=$?; echo; echo "rc=${rc}"'
S0='pass: 0, fail: 0, warn: 0, error: 0, skip: 0'

# 0: 파일 입력, Enforce 정책 → 실패 1건, 종료 코드 1
step 0 "kyverno apply 10-cpol-owner.yaml --resource 01-pods.yaml$E"
expect_f 'Applying 3 policy rule(s) to 3 resource(s)...'
line_is 'policy kca26-owner -> resource kca26/Pod/web-noowner failed:'
line_is '1 - need-owner validation error: owner label required. rule need-owner failed at path /metadata/labels/owner/'
reject_f 'Pod/web-ok failed'; reject_f 'Pod/web-nolimit failed'
line_is 'pass: 2, fail: 1, warn: 0, error: 0, skip: 0'; rcl 1

# 1: 표준 입력 → 0단계와 같음, 리소스 없음 → 오류
step 1a "kyverno apply 10-cpol-owner.yaml -r - < 01-pods.yaml$E"
line_is 'policy kca26-owner -> resource kca26/Pod/web-noowner failed:'
line_is 'pass: 2, fail: 1, warn: 0, error: 0, skip: 0'; rcl 1
step 1b "kyverno apply 10-cpol-owner.yaml$E"
line_is 'Error: resource file(s) or cluster required'; reject_f 'Applying'; rcl 1

# 2: Audit 규칙도 플래그 없으면 fail
step 2 "kyverno apply 11-cpol-limits.yaml -r 01-pods.yaml$E"
line_is 'policy kca26-limits -> resource kca26/Pod/web-nolimit failed:'
line_is 'pass: 2, fail: 1, warn: 0, error: 0, skip: 0'; rcl 1

# 3: --audit-warn → warn, 종료 코드 0(1.19 문서 설명과 다름) / --warn-exit-code 3 → 3
step 3a "kyverno apply 11-cpol-limits.yaml -r 01-pods.yaml --audit-warn$E"
line_is 'policy kca26-limits -> resource kca26/Pod/web-nolimit failed as audit warning:'
line_is 'pass: 2, fail: 0, warn: 1, error: 0, skip: 0'; reject_f 'warnExitCode'; rcl 0
step 3b "kyverno apply 11-cpol-limits.yaml -r 01-pods.yaml --audit-warn --warn-exit-code 3$E"
line_is 'pass: 2, fail: 0, warn: 1, error: 0, skip: 0'; line_is 'exit as warnExitCode is 3'; rcl 3

# 4: fail + warn → 1
step 4 "kyverno apply 10-cpol-owner.yaml 11-cpol-limits.yaml -r 01-pods.yaml --audit-warn --warn-exit-code 3$E"
expect_f 'Applying 6 policy rule(s) to 3 resource(s)...'
line_is 'policy kca26-limits -> resource kca26/Pod/web-nolimit failed as audit warning:'
line_is 'policy kca26-owner -> resource kca26/Pod/web-noowner failed:'
line_is 'pass: 4, fail: 1, warn: 1, error: 0, skip: 0'; reject_f 'warnExitCode'; rcl 1

# 5: 정책 단위 판정(첫 규칙 failureAction)
step 5a "kyverno apply 12-cpol-mixed-audit-first.yaml -r 01-pods.yaml --audit-warn$E"
line_is 'policy kca26-mixed-af -> resource kca26/Pod/web-nolimit failed as audit warning:'
line_is 'policy kca26-mixed-af -> resource kca26/Pod/web-noowner failed as audit warning:'
line_is 'pass: 4, fail: 0, warn: 2, error: 0, skip: 0'; rcl 0
step 5b "kyverno apply 13-cpol-mixed-enforce-first.yaml -r 01-pods.yaml --audit-warn$E"
line_is 'policy kca26-mixed-ef -> resource kca26/Pod/web-nolimit failed:'
line_is 'policy kca26-mixed-ef -> resource kca26/Pod/web-noowner failed:'
line_is 'pass: 4, fail: 2, warn: 0, error: 0, skip: 0'; rcl 1

# 6: --policy-report → openreports.io ClusterReport merged, 요약 줄 없음, 종료 코드 1
step 6a "mkdir -p out && kyverno apply 10-cpol-owner.yaml 11-cpol-limits.yaml -r 01-pods.yaml --audit-warn -p > out/report.yaml$E"
same '
rc=1'
step 6b "grep -v '^Warning:' out/report.yaml | head -4"
rc_is -eq; same 'apiVersion: openreports.io/v1alpha1
kind: ClusterReport
metadata:
  name: merged'
step 6c "grep -c '^Warning:' out/report.yaml"
rc_is -eq; same '2'
step 6d "grep '^  result:' out/report.yaml | sort | uniq -c"
rc_is -eq; expect '^ *1 +result: fail$'; expect '^ *4 +result: pass$'; expect '^ *1 +result: warn$'
step 6e "sed -n '/^summary:/,\$p' out/report.yaml"
rc_is -eq; same 'summary:
  error: 0
  fail: 1
  pass: 4
  skip: 0
  warn: 1'
# 추가(가이드 명령 밖): 요약 줄 없음, 1.19 문서 예시 형식(wgpolicyk8s.io) 아님
step 6s "grep -cE '^pass: |wgpolicyk8s' out/report.yaml"
[ "$rc" -eq 1 ] && ok "exit 1(일치 없음)" || ng "exit $rc (기대 1)"; same '0'

# 7: 변수 값 없음 → error, --set → 평가
step 7a "kyverno apply 14-cpol-tier.yaml -r 02-pods-tier.yaml$E"
line_is 'pass: 0, fail: 0, warn: 0, error: 2, skip: 0'; rcl 1
step 7b "kyverno apply 14-cpol-tier.yaml -r 02-pods-tier.yaml --set request.tier=dev$E"
line_is 'policy kca26-tier -> resource kca26/Pod/api-prod failed:'
line_is '1 - tier-match validation error: tier must be dev. rule tier-match failed at path /metadata/labels/tier/'
line_is 'pass: 1, fail: 1, warn: 0, error: 0, skip: 0'; rcl 1

# 8: 값 파일(리소스별 값 우선), -f + --set 오류
step 8a "kyverno apply 14-cpol-tier.yaml -r 02-pods-tier.yaml -f 15-values.yaml$E"
line_is 'pass: 2, fail: 0, warn: 0, error: 0, skip: 0'; reject_f 'failed'; rcl 0
step 8b "kyverno apply 14-cpol-tier.yaml -r 02-pods-tier.yaml -f 15-values.yaml --set request.tier=dev$E"
line_is 'Error: pass the values either using set flag or values_file flag'; reject_f 'Applying'; rcl 1

# 9: --userinfo(exclude clusterRoles), --warn-no-pass
step 9a "kyverno apply 16-cpol-cm-admin.yaml -r 03-cm.yaml$E"
line_is 'policy kca26-cm-admin -> resource kca26/ConfigMap/app-cfg failed:'
line_is '1 - block-cm only cluster-admin may change ConfigMaps'
line_is 'pass: 0, fail: 1, warn: 0, error: 0, skip: 0'; rcl 1
step 9b "kyverno apply 16-cpol-cm-admin.yaml -r 03-cm.yaml -u 18-userinfo-viewer.yaml$E"
line_is 'pass: 0, fail: 1, warn: 0, error: 0, skip: 0'; rcl 1
step 9c "kyverno apply 16-cpol-cm-admin.yaml -r 03-cm.yaml -u 17-userinfo-admin.yaml$E"
line_is "$S0"; reject_f 'failed'; rcl 0
step 9d "kyverno apply 16-cpol-cm-admin.yaml -r 03-cm.yaml -u 17-userinfo-admin.yaml --warn-no-pass --warn-exit-code 2$E"
line_is "$S0"; line_is 'exit as no objects satisfied policy'; rcl 2

# 10: --cluster(Kyverno 미설치 클러스터의 Pod)
if [ "$CL" = 1 ]; then
  K10='--kubeconfig "${KCA26_KCFG:?source ./env.sh}" --context kind-kca26'
  step 10a "kubectl $K10 get namespace kyverno"
  [ "$rc" -eq 1 ] && ok "exit 1(NotFound)" || ng "exit $rc (기대 1)"; expect 'namespaces "kyverno" not found'
  step 10b "kubectl $K10 apply -f 01-pods.yaml"
  rc_is -eq; line_is 'pod/web-ok created'; line_is 'pod/web-nolimit created'; line_is 'pod/web-noowner created'
  step 10c "kyverno apply 10-cpol-owner.yaml --cluster $K10 -n kca26$E"
  expect_f 'Applying 3 policy rule(s) to 3 resource(s)...'
  line_is 'policy kca26-owner -> resource kca26/Pod/web-noowner failed:'
  line_is 'pass: 2, fail: 1, warn: 0, error: 0, skip: 0'; rcl 1
else
  echo; echo "SKIP: 10단계(클러스터 kca26 없음 또는 Docker 미실행, ./setup.sh 후 다시 ./verify.sh)"
fi

# 실습형 문항 KCA-D3-008: 문항 검증 명령 4개(문항 원문 그대로), 정답 상태 줄(!는 없어야 함)
Q1="$(cat <<'QCMD'
kyverno apply "${KCA_Q008_FILE:-answer/kca26-cli.yaml}" --resource - --set request.mode=dev <<'EOF'; rc=$?; echo; echo "rc=${rc}"
apiVersion: v1
kind: Pod
metadata:
  name: ok1
  namespace: kca26
  labels:
    team: a
    env: dev
spec:
  containers:
    - name: web
      image: nginx:1.27
EOF
QCMD
)"
X1="$(cat <<'QEXP'
pass: 3, fail: 0, warn: 0, error: 0, skip: 0
rc=0
!failed
QEXP
)"
Q2="$(cat <<'QCMD'
kyverno apply "${KCA_Q008_FILE:-answer/kca26-cli.yaml}" --resource - --set request.mode=dev --audit-warn --warn-exit-code 3 <<'EOF'; rc=$?; echo; echo "rc=${rc}"
apiVersion: v1
kind: Pod
metadata:
  name: latest1
  namespace: kca26
  labels:
    team: a
    env: dev
spec:
  containers:
    - name: web
      image: nginx:latest
EOF
QCMD
)"
X2="$(cat <<'QEXP'
policy kca26-audit -> resource kca26/Pod/latest1 failed as audit warning:
pass: 2, fail: 0, warn: 1, error: 0, skip: 0
rc=3
!kca26-enforce -> resource
QEXP
)"
Q3="$(cat <<'QCMD'
kyverno apply "${KCA_Q008_FILE:-answer/kca26-cli.yaml}" --resource - --set request.mode=dev --audit-warn --warn-exit-code 3 <<'EOF'; rc=$?; echo; echo "rc=${rc}"
apiVersion: v1
kind: Pod
metadata:
  name: bad1
  namespace: kca26
  labels:
    env: prod
spec:
  containers:
    - name: web
      image: nginx:1.27
EOF
QCMD
)"
X3="$(cat <<'QEXP'
policy kca26-enforce -> resource kca26/Pod/bad1 failed:
team label required
env-match env must be dev
pass: 1, fail: 2, warn: 0, error: 0, skip: 0
rc=1
QEXP
)"
Q4="$(cat <<'QCMD'
kyverno apply "${KCA_Q008_FILE:-answer/kca26-cli.yaml}" --resource - <<'EOF'; rc=$?; echo; echo "rc=${rc}"
apiVersion: v1
kind: Pod
metadata:
  name: ok1
  namespace: kca26
  labels:
    team: a
    env: dev
spec:
  containers:
    - name: web
      image: nginx:1.27
EOF
QCMD
)"
X4="$(cat <<'QEXP'
pass: 2, fail: 0, warn: 0, error: 1, skip: 0
rc=1
QEXP
)"
# qcheck <기대 블록>: "!문구" 없음, "rc=N"·"pass: ..." 한 줄 전체, 나머지 포함
qcheck() {
  while IFS= read -r l; do
    [ -n "$l" ] || continue
    case "$l" in
      '!'*) reject_f "${l#!}" ;;
      rc=*) rcl "${l#rc=}" ;;
      'pass: '*) line_is "$l" ;;
      *) expect_f "$l" ;;
    esac
  done <<EOF_X
$1
EOF_X
}
if [ -n "$QSRC" ]; then
  echo; echo "과제 답안: $QSRC ($(tilde "$KCA_Q008_FILE"))"
  step Q008a "$Q1"; qcheck "$X1"
  step Q008b "$Q2"; qcheck "$X2"
  step Q008c "$Q3"; qcheck "$X3"
  step Q008d "$Q4"; qcheck "$X4"
else
  echo; echo "SKIP: 과제 답안 없음(answer/kca26-cli.yaml 또는 KCA_Q008_FILE), KCA-D3-008 판정 생략"
fi
echo; echo "RESULT pass=$pass fail=$fail"
echo "로컬 out/·클러스터 Pod는 남겨 둠. 초기화: ./reset.sh"
[ "$fail" -eq 0 ]
