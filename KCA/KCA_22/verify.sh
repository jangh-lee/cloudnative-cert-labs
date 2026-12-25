#!/usr/bin/env bash
# usage: ./verify.sh
# 실습 리소스를 초기화(reset: 실습·과제 정책 삭제, Namespace kca22 다시 생성)한 뒤 가이드 전 단계(0~13)·과제를 자동 실행하고 단계별 PASS/FAIL 판정
# 과제 KCA-D5-098: KCA_Q098_FILE=<내 답안 YAML> ./verify.sh (없으면 exams 풀이, 학습자 패키지에는 없음 → SKIP)
set -uo pipefail
. "$(dirname "$0")/lib.sh"
mode_init "${1:-}"
( require_owned_cluster ) || exit 1
ensure_kubeconfig
owned || { echo "STOP: $(owner_hint)"; exit 1; }
export KUBECONFIG="$KCFG"
# kyverno.io deprecated 경고(stderr): 줄 전체면 삭제, 다른 출력 줄 끝에 붙으면 그 부분만 떼어 냄
dropw() { sed -E '/^Warning: kyverno\.io\/v[0-9a-z]+ [A-Za-z]+ is deprecated.*$/d; s/Warning: kyverno\.io\/v[0-9a-z]+ [A-Za-z]+ is deprecated.*$//' <<<"$1"; }
[ "$(kubectl config current-context)" = "$CTX" ] || { echo "STOP: 전용 kubeconfig context 불일치"; exit 1; }
# 답안 경로: 호출 위치 기준 → 실습 폴더 기준 순으로 찾아 절대 경로로 고정
case "${KCA_Q098_FILE:-}" in
  ''|/*) ;;
  *) if [ -f "$KCA_Q098_FILE" ]; then KCA_Q098_FILE="$PWD/$KCA_Q098_FILE"; elif [ -f "$LAB_DIR/$KCA_Q098_FILE" ]; then KCA_Q098_FILE="$LAB_DIR/$KCA_Q098_FILE"; fi ;;
esac
if [ -n "${KCA_Q098_FILE:-}" ] && [ ! -f "$KCA_Q098_FILE" ]; then echo "STOP: KCA_Q098_FILE 없음: $KCA_Q098_FILE (실습 판정 전 중단)"; exit 1; fi
# 답안 구조(reset 전): kubectl YAML 디코더(client dry-run, 서버 저장 없음)로 객체마다 apiVersion·kind·name
#   ClusterPolicy 객체 1개, 이름 kca22-containers → apply·delete 대상이 과제 정책으로 한정
if [ -n "${KCA_Q098_FILE:-}" ]; then
  qs="$(kubectl create --dry-run=client -f "$KCA_Q098_FILE" -o jsonpath='{.apiVersion}|{.kind}|{.metadata.name}{"\n"}' 2>&1)" \
    || { echo "STOP: 답안 YAML 해석 실패: $(dropw "$qs" | head -3)"; exit 1; }
  qs="$(dropw "$qs" | sed '/^$/d')"
  [ "$qs" = "kyverno.io/v1|ClusterPolicy|kca22-containers" ] \
    || { echo "STOP: 답안은 kyverno.io/v1 ClusterPolicy kca22-containers 객체 1개만(현재: $(tr '\n' ' ' <<<"${qs:-객체 없음}"))"; exit 1; }
fi
cd "$LAB_DIR"
echo "초기화: 실습·과제 정책 삭제, Namespace kca22 다시 생성"
( lab_reset ) || { echo "STOP: reset 실패"; exit 1; }

pass=0; fail=0
ok()  { echo "PASS: $1"; pass=$((pass+1)); }
ng()  { echo "FAIL: $1"; fail=$((fail+1)); }
# step: 출력은 그대로 기록, 판정용 out에서는 deprecated 경고 제외, rc는 명령 종료 코드
step() { echo; echo "## $1"; echo "\$ $2"; out="$(eval "$2" 2>&1)"; rc=$?; echo "$out"; out="$(dropw "$out")"; }
# stepx <이름> <표시 문자열> <명령 인자...>: eval 없이 인자 그대로 실행(답안 경로 등 외부 값은 이 형태로만)
stepx() { sn="$1"; sd="$2"; shift 2; echo; echo "## $sn"; echo "\$ $sd"; out="$("$@" 2>&1)"; rc=$?; echo "$out"; out="$(dropw "$out")"; }
# 거부 Pod가 섞인 제출(apply 여러 문서 | grep)은 pipefail로 kubectl 종료값 1이 그대로 남음 → rc_deny
# 판정은 here-string 입력(파이프 + pipefail에서 grep -q 조기 종료로 생기는 SIGPIPE 오판 방지)
# grep 종료값 0(있음)·1(없음)·그 밖(오류, 패턴 오류 등)을 구분: 오류는 항상 FAIL
gx() { f="$1"; shift; grep -q"$f" -- "$1" <<<"${2-$out}"; }
expect() { gx E "$1"; case $? in 0) ok "$1" ;; 1) ng "$1" ;; *) ng "grep 오류: $1" ;; esac; }
reject() { gx E "$1"; case $? in 0) ng "없어야 함: $1" ;; 1) ok "없음: $1" ;; *) ng "grep 오류: $1" ;; esac; }
# expect_f: 고정 문자열(정규식 특수문자가 많은 오류 문구), expect_x: 고정 문자열 줄 전체 일치
expect_f() { gx F "$1"; case $? in 0) ok "$1" ;; 1) ng "$1" ;; *) ng "grep 오류: $1" ;; esac; }
expect_x() { gx Fx "$1"; case $? in 0) ok "$1" ;; 1) ng "$1" ;; *) ng "grep 오류: $1" ;; esac; }
rc_is()  { [ "$rc" "$1" 0 ] && ok "exit $rc" || ng "exit $rc"; }
# rc_deny: 거부 단계는 kubectl 종료값 1만 통과(타임아웃·연결 오류 등 다른 실패 값 제외)
rc_deny() { [ "$rc" -eq 1 ] && ok "exit 1(거부)" || ng "exit $rc (기대 1)"; }
# same "<기대>": 경고 줄을 뺀 출력 전체가 기대와 같음(줄 순서·개수 포함)
same() { [ "$out" = "$1" ] && ok "출력 = $(tr '\n' '|' <<<"$1")" || ng "출력 = $(tr '\n' '|' <<<"$1") (실제: $(tr '\n' '|' <<<"$out"))"; }
# cnt <정규식> <개수>: 일치하는 줄 수(grep -c 종료값 0·1은 정상, 그 밖은 오류 FAIL)
cnt() { n="$(grep -cE -- "$1" <<<"$out")"; g=$?; [ "$g" -le 1 ] && [ -n "$n" ] || { ng "grep 오류: $1"; return; }; [ "$n" -eq "$2" ] && ok "$1 ×$2" || ng "$1 ×$2 (실제 $n)"; }
# 반영 대기: 정책 교체가 webhook에 반영될 때까지 재시도(2초 간격 30회), 조건은 기대 종료값 + 출력, 성공은 판정 수에 넣지 않음
#   시간 초과는 FAIL 1건(마지막 종료값 기록), 최종 출력은 다음 step이 다시 판정
settle_to() { ng "반영 대기 시간 초과(60초, 마지막 exit $1): $2"; return 1; }
# settle <기대 rc> <정규식> <명령>: 종료값이 기대와 같고 출력에 정규식이 있을 때까지
settle() { for _ in $(seq 1 30); do o="$(eval "$3" 2>&1)"; r=$?; o="$(dropw "$o")"; [ "$r" -eq "$1" ] && grep -qE -- "$2" <<<"$o" && return 0; sleep 2; done; settle_to "$r" "$3"; }
# settle_eq <기대 rc> <기대 전체 출력> <명령>: 종료값이 같고 경고 줄을 뺀 출력 전체가 기대와 같을 때까지(이전 정책 결과와 일부 줄이 같아도 조기 통과 안 함)
settle_eq() { for _ in $(seq 1 30); do o="$(eval "$3" 2>&1)"; r=$?; [ "$r" -eq "$1" ] && [ "$(dropw "$o")" = "$2" ] && return 0; sleep 2; done; settle_to "$r" "$3"; }
# 가이드와 같은 명령(steps.json과 같은 문자열, $·따옴표가 많아 quoted heredoc으로 그대로 보관)
FN="$(cat <<'C'
kubectl create --dry-run=server -f 01-pod-fn.yaml -o jsonpath='std: {.metadata.annotations.kca22/std}{"\n"}ext: {.metadata.annotations.kca22/ext}{"\n"}' 2>&1
C
)"
EACH="$(cat <<'C'
kubectl apply --dry-run=server -f 02-pods-each.yaml 2>&1 | grep -E 'created|blocked|^  [a-z-]+:'
C
)"
SCOPE="$(cat <<'C'
kubectl apply --dry-run=server -f 03-pods-scope.yaml 2>&1 | grep -E 'created|blocked|^  [a-z-]+:'
C
)"
NEST="$(cat <<'C'
kubectl create --dry-run=server -f 04-pod-nest.yaml -o go-template='{{range $k, $v := .metadata.annotations}}{{$k}}={{$v}}{{"\n"}}{{end}}' 2>&1
C
)"
DBG="$(cat <<'C'
kubectl create --dry-run=server -f 05-pod-debug.yaml -o jsonpath='{.spec.containers[*].name}{"\n"}' 2>&1
C
)"
LST="kubectl get clusterpolicy -l lecture.kca/lab=kca22 -o name"
# 반영 대기용 원본 제출(grep 없이 전체 출력)
RAWE="kubectl apply --dry-run=server --request-timeout=10s -f 02-pods-each.yaml"
RAWS="kubectl apply --dry-run=server --request-timeout=10s -f 03-pods-scope.yaml"
# blk <Pod> [출력]: 그 Pod 거부 블록(「resource Pod/kca22/<Pod> was blocked」 줄부터 다음 「Error from server」·「resource Pod/」·「pod/」 줄 전까지)
blk() { awk -v p="resource Pod/kca22/$1 was blocked" '
  index($0, p) == 1 { f = 1; print; next }
  f && (/^Error from server/ || /^resource Pod\// || /^pod\//) { f = 0 }
  f { print }' <<<"${2-$out}"; }
# pods_ok "<Pod 목록>" "<거부 Pod 목록>" "<출력>": 거부 목록은 blocked·created 없음, 나머지는 created (server dry run)·blocked 없음
pods_ok() {
  for p in $1; do
    case " $2 " in
      *" $p "*) grep -qE "^resource Pod/kca22/$p was blocked due to the following policies" <<<"$3" && ! grep -qE "^pod/$p created" <<<"$3" || return 1 ;;
      *) grep -qE "^pod/$p created \\(server dry run\\)\$" <<<"$3" && ! grep -q "Pod/kca22/$p was blocked" <<<"$3" || return 1 ;;
    esac
  done
}
pods_are() {
  for p in $1; do
    case " $2 " in
      *" $p "*) expect "^resource Pod/kca22/$p was blocked due to the following policies"; reject "^pod/$p created" ;;
      *) expect "^pod/$p created \\(server dry run\\)\$"; reject "Pod/kca22/$p was blocked" ;;
    esac
  done
}
# blk_all "<거부 목록>" <정규식> "<출력>": 거부 Pod마다 자기 블록에 정규식
blk_all() { for p in $1; do grep -qE -- "$2" <<<"$(blk "$p" "$3")" || return 1; done; }
# settle_pods <원본 명령> "<Pod 목록>" "<거부 목록>" <거부 메시지 정규식>: 종료값(거부 있으면 1)·Pod별 결과·거부 Pod별 메시지가 기대와 같을 때까지
settle_pods() { er=0; [ -z "$3" ] || er=1; for _ in $(seq 1 30); do o="$(eval "$1" 2>&1)"; r=$?; [ "$r" -eq "$er" ] && pods_ok "$2" "$3" "$o" && blk_all "$3" "$4" "$o" && return 0; sleep 2; done; settle_to "$r" "$1"; }
# papply <단계> <파일> <정책> <created|configured>: 가이드와 같은 apply·wait 두 명령(가이드의 sleep 3 대신 settle이 반영 대기)
papply() {
  step "$1p" "kubectl apply -f $2"
  rc_is -eq; expect_x "clusterpolicy.kyverno.io/$3 $4"
  step "$1w" "kubectl wait --for=condition=Ready clusterpolicy/$3 --timeout=60s"
  rc_is -eq; expect_x "clusterpolicy.kyverno.io/$3 condition met"
}
# 거부 메시지 줄: 규칙 이름 + 메시지(따옴표 있어도 통과)
msg() { echo "^  $1: '?$2'?\$"; }
WEB='admission webhook "validate.kyverno.svc-fail" denied the request'
NRC='validation failure: validation error: runAsNonRoot required\. rule nonroot failed at path /securityContext/'
NRS='validation failure: validation error: runAsNonRoot required\. rule nonroot failed at path /spec/securityContext/runAsNonRoot/'
STRE='failed to process foreach: cannot use elementScope=true foreach rules for elements that are not maps, expected type=map got type=string'

# 0: 정책 없음 → fn 주석 없음, dbg 컨테이너 4개 (적용 전)
step 0a "kubectl get clusterpolicy"
rc_is -eq; expect '^No resources found'
# 실습 외 ClusterPolicy가 있으면 mutate·validate 결과가 섞여 이후 판정이 무의미
grep -q '^No resources found' <<<"$out" || { echo "STOP: 실습 외 ClusterPolicy 존재(reset 대상 아님), 확인 후 다시 실행"; echo "RESULT pass=$pass fail=$((fail+1))"; exit 1; }
step 0b "$FN"
rc_is -eq; same $'std: \next: '
step 0c "$DBG"
rc_is -eq; same "app debug-a debug-b side"

# 1: 표준·확장 함수로 주석 (적용 전)
papply 1 11-cpol-fn.yaml kca22-fn created
settle_eq 0 "std: n=2 names=web,side up=FN
ext: img=docker.io/nginx:1.27 mem=128Mi team=none" "$FN"
step 1b "$FN"
rc_is -eq; same "std: n=2 names=web,side up=FN
ext: img=docker.io/nginx:1.27 mem=128Mi team=none"

# 2: add(Quantity, 숫자) → Types mismatch, mutate 규칙 오류로 거부 (적용 후, 1 ↔ 2)
papply 2 12-cpol-fn-add.yaml kca22-fn configured
settle 1 'Types mismatch' "$FN"
step 2b "$FN"
rc_deny; expect 'admission webhook "mutate\.kyverno\.svc-fail" denied the request'; expect 'mutation policy kca22-fn error'
expect_f "JMESPath function 'add': Types mismatch"; reject '^std:'

# 3: message에 element → 정책 생성 거부 (적용 전)
step 3a "kubectl apply -f 13-cpol-each-msg.yaml"
rc_deny; expect 'admission webhook "validate-policy\.kyverno\.svc" denied the request'
expect_f "variable 'element.name' present outside of foreach at path /validate/message"; reject 'kca22-each (created|configured)'
step 3b "$LST"
rc_is -eq; same "clusterpolicy.kyverno.io/kca22-fn"

# 4: 고정 message → containers 요소마다 deny, latest-side만 거부 (적용 후, 3 ↔ 4)
papply 4 14-cpol-each.yaml kca22-each created
settle_pods "$RAWE" "tagged latest-side latest-init" "latest-side" 'image tag latest not allowed'
step 4b "$EACH"
rc_deny; pods_are "tagged latest-side latest-init" "latest-side"
expect "$(msg no-latest 'validation failure: image tag latest not allowed')"; cnt '^  no-latest:' 1

# 5: elementScope 생략(map) → 컨테이너마다 pattern, pod-nonroot 거부 (적용 전)
papply 5 15-cpol-scope.yaml kca22-scope created
settle_pods "$RAWS" "ctr-nonroot pod-nonroot" "pod-nonroot" 'at path /securityContext/'
step 5b "$SCOPE"
rc_deny; pods_are "ctr-nonroot pod-nonroot" "pod-nonroot"; expect "$(msg nonroot "$NRC")"

# 6: elementScope: false → request.object 기준, ctr-nonroot 거부 (적용 후, 5 ↔ 6)
papply 6 16-cpol-scope-false.yaml kca22-scope configured
settle_pods "$RAWS" "ctr-nonroot pod-nonroot" "ctr-nonroot" 'at path /spec/securityContext/'
step 6b "$SCOPE"
rc_deny; pods_are "ctr-nonroot pod-nonroot" "ctr-nonroot"; expect "$(msg nonroot "$NRS")"

# 7: 문자열 목록 + elementScope: true → 규칙 오류, 둘 다 거부 (적용 전)
papply 7 17-cpol-scope-str-true.yaml kca22-scope configured
settle_pods "$RAWS" "ctr-nonroot pod-nonroot" "ctr-nonroot pod-nonroot" 'expected type=map got type=string'
step 7b "$SCOPE"
rc_deny; pods_are "ctr-nonroot pod-nonroot" "ctr-nonroot pod-nonroot"; cnt "$(msg nonroot "$STRE")" 2

# 8: 문자열 목록 + elementScope 생략 → 기본 false, 6과 같은 결과 (적용 후, 7 ↔ 8)
papply 8 18-cpol-scope-str.yaml kca22-scope configured
settle_pods "$RAWS" "ctr-nonroot pod-nonroot" "ctr-nonroot" 'at path /spec/securityContext/'
step 8b "$SCOPE"
rc_deny; pods_are "ctr-nonroot pod-nonroot" "ctr-nonroot"; expect "$(msg nonroot "$NRS")"; reject 'type=string'

# 9: 중첩 foreach → element·element0·elementIndex0/1 (적용 전)
papply 9 19-cpol-nest.yaml kca22-nest created
N9="e-0-0=c=web v=MODE i=0
e-0-1=c=web v=DEBUG_SQL i=1
e-1-0=c=side v=DEBUG_NET i=0
note=nest"
settle_eq 0 "$N9" "$NEST"
step 9b "$NEST"
rc_is -eq; same "$N9"

# 10: 안쪽 preconditions → 안쪽 요소마다 평가, MODE 빠짐 (적용 후, 9 ↔ 10)
papply 10 20-cpol-nest-pre.yaml kca22-nest configured
N10="e-0-1=c=web v=DEBUG_SQL i=1
e-1-0=c=side v=DEBUG_NET i=0
note=nest"
settle_eq 0 "$N10" "$NEST"
step 10b "$NEST"
rc_is -eq; same "$N10"

# 11: foreach as → API 서버 strict 필드 검증 거부
step 11a "kubectl apply -f 21-cpol-nest-as.yaml"
rc_deny; expect 'unknown field "spec\.rules\[0\]\.mutate\.foreach\[0\]\.as"'; reject 'kca22-nest-as (created|configured)'
step 11b "$LST"
rc_is -eq; same "clusterpolicy.kyverno.io/kca22-each
clusterpolicy.kyverno.io/kca22-fn
clusterpolicy.kyverno.io/kca22-nest
clusterpolicy.kyverno.io/kca22-scope"

# 12: JSON patch remove(index) 기본 순서 → 인덱스 밀림, side가 지워짐 (적용 전)
papply 12 22-cpol-drop.yaml kca22-drop created
settle_eq 0 "app debug-b" "$DBG"
step 12b "$DBG"
rc_is -eq; same "app debug-b"

# 13: order: Descending → debug-a·debug-b만 삭제 (적용 후, 12 ↔ 13)
papply 13 23-cpol-drop-desc.yaml kca22-drop configured
settle_eq 0 "app side" "$DBG"
step 13b "$DBG"
rc_is -eq; same "app side"
# 저장 확인: 실제 Pod 없음(제출은 모두 server dry run)
step 13s "kubectl -n kca22 get pods -o name"
rc_is -eq; reject '^pod/'

# 실습형 문항 KCA-D5-098: 학습자 답안(KCA_Q098_FILE) 또는 풀이 파일 판정, 처음 상태(reset: Namespace kca22만, 정책·Pod 없음)에서 시작
SOL="${KCA_Q098_FILE:-$LAB_DIR/../../exams/items/KCA-D5-098.solution.yaml}"
# 문항 검증 명령 7개(문항 원문 그대로)
Q1="$(cat <<'Q'
kubectl wait clusterpolicy/kca22-containers --for=condition=Ready --timeout=60s >/dev/null && kubectl get clusterpolicy kca22-containers -o jsonpath='{.metadata.name} lab={.metadata.labels.lecture\.kca/lab} bg={.spec.background}{"\n"}{range .spec.rules[*]}{.name} action={.validate.failureAction} ops={.match.any[*].resources.operations} list={.mutate.foreach[0].list}{.validate.foreach[0].list} inner={.validate.foreach[0].foreach[0].list}{"\n"}{end}'
Q
)"
Q2="$(cat <<'Q'
kubectl -n kca22 run ok1 --image=nginx:1.27 --port=8080 --labels=lecture.kca/lab=kca22 2>&1; kubectl -n kca22 get pod ok1 -o jsonpath='ape={.spec.containers[0].securityContext.allowPrivilegeEscalation}{"\n"}'
Q
)"
Q3="$(cat <<'Q'
kubectl -n kca22 run low1 --image=nginx:1.27 --port=80 --labels=lecture.kca/lab=kca22 2>&1; kubectl -n kca22 run reg1 --image=ghcr.io/kca22/app:1.0 --port=8080 --labels=lecture.kca/lab=kca22 2>&1
Q
)"
Q4="$(cat <<'Q'
kubectl -n kca22 run np1 --image=registry.k8s.io/pause:3.10 --labels=lecture.kca/lab=kca22 2>&1
Q
)"
Q5="$(cat <<'Q'
kubectl apply -f - 2>&1 <<'EOF'
apiVersion: v1
kind: Pod
metadata:
  name: multi1
  namespace: kca22
  labels:
    lecture.kca/lab: kca22
spec:
  initContainers:
    - name: init
      image: quay.io/kca22/init:1.0
  containers:
    - name: web
      image: nginx:1.27
      ports:
        - containerPort: 8080
        - containerPort: 443
    - name: side
      image: registry.k8s.io/pause:3.10
      securityContext:
        allowPrivilegeEscalation: true
EOF
Q
)"
Q6="$(cat <<'Q'
kubectl apply -f - 2>&1 <<'EOF'
apiVersion: v1
kind: Pod
metadata:
  name: multi2
  namespace: kca22
  labels:
    lecture.kca/lab: kca22
spec:
  initContainers:
    - name: init
      image: busybox:1.36
  containers:
    - name: web
      image: nginx:1.27
      ports:
        - containerPort: 8080
        - containerPort: 8443
    - name: side
      image: registry.k8s.io/pause:3.10
      securityContext:
        allowPrivilegeEscalation: true
EOF
kubectl -n kca22 get pod multi2 -o jsonpath='{range .spec.containers[*]}{.name}={.securityContext.allowPrivilegeEscalation} {end}{"\n"}'
Q
)"
Q7="$(cat <<'Q'
kubectl -n kca22 delete pod ok1 np1 multi2 --wait=false 2>&1
Q
)"
# Q3 두 호출을 따로 실행해 호출마다 종료값·거부 블록 판정(두 조각을 "; "로 이으면 문항 원문과 같음)
Q3A="${Q3%%; *}"; Q3B="${Q3#*; }"
# webhook 반영 대기(문항 명령 밖): server dry-run 탐침(저장 안 함)이 종료값 1·registry로 거부될 때까지, 시간 초과는 FAIL
WAITQ="kubectl -n kca22 run probe --image=ghcr.io/kca22/probe:1.0 --labels=lecture.kca/lab=kca22 --dry-run=server --request-timeout=10s 2>&1"
# q098_apply <이름> <답안 파일>: 경로는 eval 없이 인자로만 전달
q098_apply() {
  echo; echo "초기화: 과제 시작 상태(Namespace kca22만, 정책·Pod 없음)"
  ( lab_reset ) || { echo "STOP: 과제 전 reset 실패"; exit 1; }
  stepx "$1" "kubectl apply -f $(tilde "$2")" kubectl apply -f "$2"
  rc_is -eq; expect '^clusterpolicy\.kyverno\.io/kca22-containers (created|configured|unchanged)$'
  [ "$rc" -eq 0 ] && settle 1 'registry not allowed' "$WAITQ"
  return 0
}
# q3_judge: 두 호출 종료값 모두 1, low1 블록은 port-floor만, reg1 블록은 registry만, 둘 다 생성 줄 없음(판정 5건)
q3_judge() {
  [ "$Q3A; $Q3B" = "$Q3" ] || ng "Q3 분할이 문항 원문과 다름"
  [ "$rc3a" -eq 1 ] && [ "$rc3b" -eq 1 ] && ok "exit 1·1(low1·reg1 각각 거부)" || ng "exit ${rc3a}·${rc3b} (기대 1·1)"
  b="$(blk low1 "$o3a")"
  gx E '^  port-floor: .*containerPort below 1024' "$b" && ! gx E 'registry' "$b" && ok "low1 거부 블록: port-floor만" || ng "low1 거부 블록: port-floor만 (실제: $(tr '\n' '|' <<<"$b"))"
  b="$(blk reg1 "$o3b")"
  gx E '^  registry: .*registry not allowed' "$b" && ! gx E 'port-floor' "$b" && ok "reg1 거부 블록: registry만" || ng "reg1 거부 블록: registry만 (실제: $(tr '\n' '|' <<<"$b"))"
  out="$o3a"; reject '^pod/low1 created'
  out="$o3b"; reject '^pod/reg1 created'
}
if [ -f "$SOL" ]; then
  q098_apply Q098 "$SOL"
  if [ "$rc" -eq 0 ]; then
    step Q098a "$Q1"
    rc_is -eq
    same 'kca22-containers lab=kca22 bg=false
ape-default action= ops=["CREATE"] list=request.object.spec.containers inner=
port-floor action=Enforce ops=["CREATE"] list=request.object.spec.containers inner=element.ports
registry action=Enforce ops=["CREATE"] list=request.object.spec.[initContainers, containers][] inner='
    step Q098b "$Q2"
    rc_is -eq; expect '^pod/ok1 created$'; expect '^ape=false$'; reject 'denied'
    step Q098c "$Q3A"; o3a="$out"; rc3a=$rc
    step Q098c2 "$Q3B"; o3b="$out"; rc3b=$rc
    q3_judge
    step Q098d "$Q4"
    rc_is -eq; expect '^pod/np1 created$'; reject 'denied'
    step Q098e "$Q5"
    # multi1 거부 블록 안에서 두 규칙 메시지
    b="$(blk multi1)"
    rc_deny; gx E '^  port-floor: .*containerPort below 1024' "$b" && ok "multi1 블록 port-floor" || ng "multi1 블록 port-floor"
    gx E '^  registry: .*registry not allowed' "$b" && ok "multi1 블록 registry" || ng "multi1 블록 registry"; reject '^pod/multi1 created'
    step Q098f "$Q6"
    rc_is -eq; expect '^pod/multi2 created$'; expect '^web=false side=true ?$'; reject 'denied'
    step Q098g "$Q7"
    rc_is -eq; expect '^pod "ok1" deleted'; expect '^pod "np1" deleted'; expect '^pod "multi2" deleted'
    # 추가(문항 명령 밖): 정책 라벨로 찾기, 거부된 Pod 없음
    step Q098l "kubectl get clusterpolicy -l lecture.kca/lab=kca22 -o name"
    rc_is -eq; same "clusterpolicy.kyverno.io/kca22-containers"
    step Q098p "kubectl -n kca22 get pod low1 reg1 multi1 --ignore-not-found -o name"
    rc_is -eq; reject '^pod/'
  else
    ng "Q098 답안 적용 실패, 과제 판정 생략"
  fi
  stepx Q098z "kubectl delete -f $(tilde "$SOL") --ignore-not-found" kubectl delete -f "$SOL" --ignore-not-found
  rc_is -eq
elif [ -n "${KCA_Q098_FILE:-}" ]; then
  ng "KCA_Q098_FILE 없음: $KCA_Q098_FILE"
else
  echo; echo "SKIP: 문항 풀이 파일 없음(학습자 패키지), KCA-D5-098 판정 생략"
fi
echo; echo "RESULT pass=$pass fail=$fail"
echo "실습 리소스는 남겨 둠. 초기화: ./reset.sh"
[ "$fail" -eq 0 ]
