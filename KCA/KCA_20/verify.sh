#!/usr/bin/env bash
# usage: ./verify.sh
# 실습 리소스를 초기화(reset: 실습·과제 정책 삭제, Namespace kca20 다시 생성)한 뒤 가이드 전 단계(0~12)·과제를 자동 실행하고 단계별 PASS/FAIL 판정
# 과제 KCA-D5-077: KCA_Q077_FILE=<내 답안 YAML> ./verify.sh (없으면 exams 풀이, 학습자 패키지에는 없음 → SKIP)
set -uo pipefail
. "$(dirname "$0")/lib.sh"
mode_init "${1:-}"
( require_owned_cluster ) || exit 1
ensure_kubeconfig
owned || { echo "STOP: $(owner_hint)"; exit 1; }
export KUBECONFIG="$KCFG"
[ "$(kubectl config current-context)" = "$CTX" ] || { echo "STOP: 전용 kubeconfig context 불일치"; exit 1; }
# 답안 경로: 호출 위치 기준 → 실습 폴더 기준 순으로 찾아 절대 경로로 고정
case "${KCA_Q077_FILE:-}" in
  ''|/*) ;;
  *) if [ -f "$KCA_Q077_FILE" ]; then KCA_Q077_FILE="$PWD/$KCA_Q077_FILE"; elif [ -f "$LAB_DIR/$KCA_Q077_FILE" ]; then KCA_Q077_FILE="$LAB_DIR/$KCA_Q077_FILE"; fi ;;
esac
if [ -n "${KCA_Q077_FILE:-}" ] && [ ! -f "$KCA_Q077_FILE" ]; then echo "STOP: KCA_Q077_FILE 없음: $KCA_Q077_FILE (실습 판정 전 중단)"; exit 1; fi
# 답안 구조(reset 전): kubectl이 YAML을 파싱한 객체 목록(client dry-run, 클러스터 변경 없음)이 ClusterPolicy kca20-team-lock 하나
#   → 문서 수·flow 표기·다른 위치의 name과 무관하게 apply·delete 대상이 과제 정책으로 한정
if [ -n "${KCA_Q077_FILE:-}" ]; then
  qo="$(kubectl apply --dry-run=client -o name -f "$KCA_Q077_FILE" 2>&1)"; qrc=$?
  qo="$(sed -E '/^Warning: /d' <<<"$qo")"
  [ "$qrc" -eq 0 ] && [ "$qo" = "clusterpolicy.kyverno.io/kca20-team-lock" ] \
    || { echo "STOP: 답안은 kyverno.io/v1 ClusterPolicy kca20-team-lock 객체 하나만(현재: $(tr '\n' ' ' <<<"${qo:-객체 없음}"))"; exit 1; }
fi
cd "$LAB_DIR"
echo "초기화: 실습·과제 정책 삭제, Namespace kca20 다시 생성"
( lab_reset ) || { echo "STOP: reset 실패"; exit 1; }

pass=0; fail=0
ok()  { echo "PASS: $1"; pass=$((pass+1)); }
ng()  { echo "FAIL: $1"; fail=$((fail+1)); }
# dropw: 판정용 출력에서 kyverno.io deprecated 경고 줄(v1.19.2 정상 출력) 제외, 원문은 그대로 로그에 출력
dropw() { sed -E '/^Warning: kyverno\.io\/v[0-9a-z]+ [A-Za-z]+ is deprecated.*$/d; s/Warning: kyverno\.io\/v[0-9a-z]+ [A-Za-z]+ is deprecated.*$//' <<<"$1"; }
step() { echo; echo "## $1"; echo "\$ $2"; out="$(eval "$2" 2>&1)"; rc=$?; echo "$out"; out="$(dropw "$out")"; }
# 판정은 here-string 입력(파이프 + pipefail에서 grep -q 조기 종료로 생기는 SIGPIPE 오판 방지)
expect() { grep -qE -- "$1" <<<"$out" && ok "$1" || ng "$1"; }
reject() { grep -qE -- "$1" <<<"$out" && ng "없어야 함: $1" || ok "없음: $1"; }
rc_is()  { [ "$rc" "$1" 0 ] && ok "exit $rc" || ng "exit $rc"; }
# cnt <정규식> <개수>: 일치하는 줄 수(grep -c 종료값과 무관하게 숫자만 비교)
cnt() { n="$(grep -cE -- "$1" <<<"$out")"; [ "${n:-0}" -eq "$2" ] && ok "$1 ×$2" || ng "$1 ×$2 (실제 ${n:-0})"; }
# settle_x <있어야 할 정규식> <없어야 할 정규식> <명령>: 새 정책 반영 + 이전 정책 제거가 함께 보일 때까지 재시도(2초 간격 30회), 최종 출력은 다음 step이 다시 판정
settle_x() { for _ in $(seq 1 30); do o="$(eval "$3" 2>&1)"; o="$(dropw "$o")"; grep -qE -- "$1" <<<"$o" && ! grep -qE -- "$2" <<<"$o" && return 0; sleep 2; done; echo "WARN: 반영 대기 시간 초과: $3"; return 1; }
# settle1 <정규식> <명령>: 출력에 정규식이 보일 때까지 재시도(2초 간격 30회, 판정 아님)
settle1() { for _ in $(seq 1 30); do o="$(eval "$2" 2>&1)"; o="$(dropw "$o")"; grep -qE -- "$1" <<<"$o" && return 0; sleep 2; done; echo "WARN: 대기 시간 초과: $2"; return 1; }
# 가이드와 같은 제출 명령(steps.json과 같은 문자열), 판정은 grep 전 전체 출력으로
SUB="kubectl apply --dry-run=server -f 01-pods.yaml 2>&1 | grep -E 'created|blocked|^  [a-z-]+:'"
SUB2="kubectl apply --dry-run=server -f 01-pods.yaml 2>&1 | grep -E 'created|blocked'"
# pipefail: 거부가 있으면 kubectl 종료 1이 파이프 종료값(거부 단계 rc ≠ 0, 모두 생성이면 0)
RAW="kubectl apply --dry-run=server --request-timeout=10s -f 01-pods.yaml"
ALL="dev prod prod-owner stage notier"
# pods_ok "<거부 Pod 목록>" "<출력>": 5개 중 목록 Pod는 blocked·created 없음, 나머지는 created (server dry run)·blocked 없음
pods_ok() {
  for p in $ALL; do
    case " $1 " in
      *" $p "*) grep -qE "^resource Pod/kca20/$p was blocked due to the following policies" <<<"$2" && ! grep -qE "^pod/$p created" <<<"$2" || return 1 ;;
      *) grep -qE "^pod/$p created \\(server dry run\\)\$" <<<"$2" && ! grep -q "Pod/kca20/$p was blocked" <<<"$2" || return 1 ;;
    esac
  done
}
pods_are() {
  for p in $ALL; do
    case " $1 " in
      *" $p "*) expect "^resource Pod/kca20/$p was blocked due to the following policies"; reject "^pod/$p created" ;;
      *) expect "^pod/$p created \\(server dry run\\)\$"; reject "Pod/kca20/$p was blocked" ;;
    esac
  done
}
# settle_pods "<거부 Pod 목록>": 정책 교체가 webhook에 반영되어 5개 결과가 기대와 같을 때까지 재시도(판정 아님)
settle_pods() { for _ in $(seq 1 30); do o="$(eval "$RAW" 2>&1)"; o="$(dropw "$o")"; pods_ok "$1" "$o" && return 0; sleep 2; done; echo "WARN: 반영 대기 시간 초과: $RAW"; return 1; }
# papply <단계> <파일> <정책> <created|configured>: 정책 적용·Ready 대기(가이드의 sleep 3 대신 settle이 반영 대기)
papply() {
  step "$1p" "kubectl apply -f $2 && kubectl wait --for=condition=Ready clusterpolicy/$3 --timeout=60s"
  rc_is -eq; expect "^clusterpolicy.kyverno.io/$3 $4\$"; expect "^clusterpolicy.kyverno.io/$3 condition met\$"
}
OWN="^  require-owner: 'validation error: owner 라벨 필요\\. rule require-owner failed at path /metadata/labels/owner/'\$"
WEB='admission webhook "validate.kyverno.svc-fail" denied the request'
AS="--as=system:serviceaccount:kca20:deployer"
LBL="kubectl label pod ops -n kca20 show=yes tier=prod --overwrite --dry-run=server"

# 0: 정책 없음 → 5개 모두 생성 (적용 전)
step 0a "kubectl get clusterpolicy"
rc_is -eq; expect '^No resources found'
grep -q '^No resources found' <<<"$out" || { echo "STOP: 실습 외 ClusterPolicy 존재(reset 대상 아님), 확인 후 다시 실행"; echo "RESULT pass=$pass fail=$((fail+1))"; exit 1; }
# reset 뒤 이전 실행 정책이 webhook에 남아 있지 않을 때까지(5개 모두 생성) 대기
settle_pods "" || ng "0단계 webhook 반영 대기 초과(이전 정책 잔존)"
step 0b "$RAW"
rc_is -eq; pods_are ""
step 0c "$SUB"
rc_is -eq; cnt 'created \(server dry run\)$' 5

# 1: 조건 없음 → owner 없는 4개 거부 (적용 전)
papply 1 11-cpol-owner.yaml kca20-require-owner created
settle_pods "dev prod stage notier" || ng "1단계 webhook 반영 대기 초과"
step 1b "$SUB"
rc_is -ne; pods_are "dev prod stage notier"; cnt "$OWN" 4
# 2: preconditions tier=prod → prod만 거부 (적용 후, 1 ↔ 2)
papply 2 12-cpol-owner-prod.yaml kca20-require-owner configured
settle_pods "prod" || ng "2단계 webhook 반영 대기 초과"
step 2b "$SUB"
rc_is -ne; pods_are "prod"; cnt "$OWN" 1
# 3: || '' 없음 → notier 조건 오류로 거부 (적용 후, 2 ↔ 3)
papply 3 13-cpol-owner-noguard.yaml kca20-require-owner configured
settle_pods "prod notier" || ng "3단계 webhook 반영 대기 초과"
step 3b "$SUB"
rc_is -ne; pods_are "prod notier"; cnt "$OWN" 1
expect "^  require-owner: 'failed to evaluate preconditions: failed to substitute variables in condition key: .*Unknown key \"tier\""
# 4: all 두 줄 → 동시에 참일 수 없어 모두 생성 (적용 전)
#    반영 근거: 같은 이름 정책 교체라 미등록 상태는 없음, 3단계 결과(prod·notier 거부)가 사라질 때까지 settle_pods가 대기
papply 4 14-cpol-owner-all2.yaml kca20-require-owner configured
settle_pods "" || ng "4단계 webhook 반영 대기 초과"
step 4b "$SUB"
rc_is -eq; pods_are ""
# 5: any 두 줄 → prod·stage 거부 (적용 후, 4 ↔ 5)
papply 5 15-cpol-owner-any2.yaml kca20-require-owner configured
settle_pods "prod stage" || ng "5단계 webhook 반영 대기 초과"
step 5b "$SUB"
rc_is -ne; pods_are "prod stage"; cnt "$OWN" 2
# 6: AnyIn 한 줄 → 5단계와 같은 결과(이 입력 5개로는 any·AnyIn 결과가 같아 admission으로 교체 반영 구분 불가: API spec 확인 + 결과 기록)
papply 6 16-cpol-owner-anyin.yaml kca20-require-owner configured
step 6x "kubectl get clusterpolicy kca20-require-owner -o jsonpath='{.spec.rules[0].preconditions.all[0].operator}'"
rc_is -eq; expect '^AnyIn$'
settle_pods "prod stage" || ng "6단계 webhook 반영 대기 초과"
step 6b "$SUB"
rc_is -ne; pods_are "prod stage"; cnt "$OWN" 2

# 7: 정책 없음 → ops 생성·라벨 수정 그대로
step 7a "kubectl delete -f 16-cpol-owner-anyin.yaml"
rc_is -eq; expect 'clusterpolicy\.kyverno\.io "kca20-require-owner" deleted'
# 삭제가 webhook에 반영될 때까지(ops 서버 dry-run CREATE 성공) 대기 후 실제 생성
settle_x '^pod/ops created \(server dry run\)$' 'denied|blocked' "kubectl apply --dry-run=server --request-timeout=10s -f 02-pod-ops.yaml" || ng "7단계 정책 삭제 반영 대기 초과"
step 7b "kubectl apply -f 02-pod-ops.yaml"
rc_is -eq; expect '^pod/ops created$'
step 7c "kubectl label pod ops -n kca20 trace=1"
rc_is -eq; expect '^pod/ops labeled$'
step 7d "kubectl label pod ops -n kca20 trace-"
rc_is -eq; expect '^pod/ops unlabeled$'
# 스케줄러가 PodScheduled 조건을 기록할 때까지 대기(판정 아님)
settle1 '^SchedulingGated$' "kubectl get pod ops -n kca20 -o jsonpath='{.status.conditions[?(@.type==\"PodScheduled\")].reason}'" || ng "7단계 SchedulingGated 기록 대기 초과"
step 7e "kubectl get pod ops -n kca20 -o jsonpath='{.status.phase} tier={.metadata.labels.tier} owner={.metadata.labels.owner}{\"\\n\"}'"
rc_is -eq; expect '^Pending tier=test owner=$'
step 7f "kubectl get pod ops -n kca20 -o jsonpath='{.status.conditions[?(@.type==\"PodScheduled\")].reason}'"
rc_is -eq; expect '^SchedulingGated$'

# 8: 조건 없는 owner 정책 → 새 Pod 4개 거부, ops 라벨 수정은 기존 위반이라 통과 (적용 전)
papply 8 11-cpol-owner.yaml kca20-require-owner created
settle_pods "dev prod stage notier" || ng "8단계 webhook 반영 대기 초과"
step 8b "$SUB2"
rc_is -ne; pods_are "dev prod stage notier"
step 8c "kubectl label pod ops -n kca20 trace=1"
rc_is -eq; expect '^pod/ops labeled$'; reject 'denied'
step 8d "kubectl label pod ops -n kca20 trace-"
rc_is -eq; expect '^pod/ops unlabeled$'; reject 'denied'

# 9: request.operation = UPDATE → 같은 라벨 수정 거부, CREATE는 검사 안 함 (적용 후, 8 ↔ 9)
step 9a "kubectl delete -f 11-cpol-owner.yaml"
rc_is -eq; expect 'clusterpolicy.kyverno.io "kca20-require-owner" deleted'
papply 9 17-cpol-update-owner.yaml kca20-update-owner created
# 반영 대기(판정 아님): 라벨 수정 server dry-run이 거부되고, 새 Pod 제출에 8단계 거부가 없을 때까지
settle9() { for _ in $(seq 1 30); do o="$(kubectl label pod ops -n kca20 trace=1 --dry-run=server --request-timeout=10s 2>&1)"; r="$(eval "$RAW" 2>&1)"; r="$(dropw "$r")"
  grep -q 'owner-on-update' <<<"$o" && ! grep -q 'pod/ops labeled' <<<"$o" && pods_ok "" "$r" && return 0; sleep 2; done; echo "WARN: 반영 대기 시간 초과(9단계)"; return 1; }
settle9 || ng "9단계 반영 대기 초과(UPDATE 정책 적용·8단계 정책 제거, 새 Pod 5개 CREATE 성공)"
step 9b "kubectl label pod ops -n kca20 trace=1"
rc_is -ne; expect "$WEB"; expect '^resource Pod/kca20/ops was blocked due to the following policies'
expect "^  owner-on-update: 'validation error: UPDATE에는 owner 라벨 필요\\. rule owner-on-update failed at path /metadata/labels/owner/'\$"
reject '^pod/ops labeled'
step 9c "$SUB2"
rc_is -eq; pods_are ""
step 9d "kubectl get pod ops -n kca20 -o jsonpath='trace={.metadata.labels.trace}{\"\\n\"}'"
rc_is -eq; expect '^trace=$'

# 10: 변수 표시 정책, 관리자 UPDATE → op·ns·user·sa·old·new
step 10a "kubectl delete -f 17-cpol-update-owner.yaml"
rc_is -eq; expect 'clusterpolicy.kyverno.io "kca20-update-owner" deleted'
papply 10 18-cpol-show-request.yaml kca20-show-request created
settle_x 'show-request' 'owner-on-update' "$LBL" || ng "10단계 반영 대기 초과(변수 표시 정책 적용·9단계 정책 제거)"
step 10b "$LBL"
rc_is -ne; expect "$WEB"; expect '^kca20-show-request:$'
expect "^  show-request: '?op=UPDATE ns=kca20 user=kubernetes-admin sa= old=test new=prod'?\$"
reject 'owner-on-update'; reject 'labeled'

# 11: deployer → userInfo·serviceAccountName, CREATE는 old=- (적용 후, 10 ↔ 11)
step 11a "kubectl apply -f 04-rbac.yaml"
rc_is -eq; expect '^serviceaccount/deployer created$'; expect '^role.rbac.authorization.k8s.io/pods created$'; expect '^rolebinding.rbac.authorization.k8s.io/deployer-pods created$'
step 11b "kubectl auth can-i patch pods -n kca20 $AS"
rc_is -eq; expect '^yes$'
step 11c "$LBL $AS"
rc_is -ne; expect "$WEB"
expect "^  show-request: '?op=UPDATE ns=kca20 user=system:serviceaccount:kca20:deployer sa=deployer old=test new=prod'?\$"
reject 'Forbidden'
step 11d "kubectl apply --dry-run=server -f 03-pod-show.yaml $AS"
rc_is -ne; expect "$WEB"; expect '^resource Pod/kca20/show was blocked'
expect "^  show-request: '?op=CREATE ns=kca20 user=system:serviceaccount:kca20:deployer sa=deployer old=- new=dev'?\$"
reject 'Forbidden'

# 12: background true + request.userInfo → 정책 생성 거부
step 12a "kubectl apply -f 19-cpol-show-bg.yaml"
rc_is -ne; expect 'admission webhook "validate-policy.kyverno.svc" denied the request'
expect 'only select variables are allowed in background mode'; expect 'variable \{\{ ?request\.userInfo\.username ?\}\} is not allowed'
step 12b "kubectl get clusterpolicy kca20-show-bg"
rc_is -ne; expect 'NotFound'
# 저장 확인: 실제 Pod는 ops 하나(나머지 제출은 server dry run), 실습 정책은 변수 표시 정책 하나
step 12c "kubectl get pods -n kca20 -o name"
rc_is -eq; expect '^pod/ops$'; reject '^pod/(dev|prod|prod-owner|stage|notier|show)$'
step 12d "kubectl get clusterpolicy -l lecture.kca/lab=kca20 -o name"
rc_is -eq; expect '^clusterpolicy.kyverno.io/kca20-show-request$'; reject 'kca20-show-bg|kca20-require-owner|kca20-update-owner'

# 실습형 문항 KCA-D5-077: 학습자 답안(KCA_Q077_FILE) 또는 풀이 파일 판정, 처음 상태(reset: Namespace kca20만, 정책 없음)에서 시작
SOL="${KCA_Q077_FILE:-../../exams/items/KCA-D5-077.solution.yaml}"
# 문항 검증 명령 7개(문항 원문 그대로, $·따옴표가 많아 quoted heredoc으로 보관)
Q1="$(cat <<'Q'
kubectl wait clusterpolicy/kca20-team-lock --for=condition=Ready --timeout=60s >/dev/null && kubectl get clusterpolicy kca20-team-lock -o jsonpath='{.metadata.name} lab={.metadata.labels.lecture\.kca/lab} bg={.spec.background}{"\n"}{range .spec.rules[*]}{.name} action={.validate.failureAction} ops=[{.match.any[*].resources.operations}]{"\n"}pre={.preconditions.all[*].key} {.preconditions.all[*].operator} {.preconditions.all[*].value}{"\n"}{end}'
Q
)"
Q2="$(cat <<'Q'
kubectl -n kca20 run web --image=nginx:1.27 --restart=Never --labels=team=a,lecture.kca/lab=kca20 2>&1
Q
)"
Q3="$(cat <<'Q'
kubectl -n kca20 label pod web team=b --overwrite 2>&1; kubectl -n kca20 get pod web -o jsonpath='team={.metadata.labels.team}{"\n"}'
Q
)"
Q4="$(cat <<'Q'
kubectl -n kca20 label pod web env=dev 2>&1; kubectl -n kca20 label pod web team- 2>&1; kubectl -n kca20 get pod web -o jsonpath='team={.metadata.labels.team} env={.metadata.labels.env}{"\n"}'
Q
)"
Q5="$(cat <<'Q'
kubectl -n kca20 run noteam --image=nginx:1.27 --restart=Never --labels=lecture.kca/lab=kca20 >/dev/null && kubectl -n kca20 label pod noteam team=x 2>&1; kubectl -n kca20 label pod noteam team= 2>&1; kubectl -n kca20 get pod noteam -o jsonpath='noteam labels={.metadata.labels}{"\n"}'
Q
)"
Q6="$(cat <<'Q'
kubectl apply -f - >/dev/null <<'Y' && kubectl -n kca20 label pod emptyteam team- 2>&1; kubectl -n kca20 get pod emptyteam -o jsonpath='emptyteam labels={.metadata.labels}{"\n"}'
apiVersion: v1
kind: Pod
metadata:
  name: emptyteam
  namespace: kca20
  labels:
    team: ""
    lecture.kca/lab: kca20
spec:
  containers:
    - name: app
      image: nginx:1.27
Y
Q
)"
Q7="$(cat <<'Q'
kubectl -n kca20 delete pod web noteam emptyteam --wait=false 2>&1
Q
)"
IMM='team label is immutable: kubernetes-admin'
# imm <Pod> <개수>: 그 Pod 거부 블록·정책 kca20-team-lock·규칙 team-lock 메시지 줄이 개수만큼(다른 Pod·다른 정책 거부 섞임 없음)
imm() {
  cnt "^resource Pod/kca20/$1 was blocked due to the following policies" "$2"
  cnt '^resource Pod/kca20/' "$2"
  cnt '^kca20-team-lock:$' "$2"
  cnt "^  team-lock: '$IMM'\$" "$2"
}
# 정책 구조(문항 명령 밖): 규칙 1개, match.any 대상, match에 operations 없음, preconditions는 request.operation UPDATE 조건 하나뿐, deny와 메시지
#   (UPDATE를 match로 제한하고 항상 참인 조건을 any로 묶는 식의 답안을 구조로 거름)
QS="kubectl get clusterpolicy kca20-team-lock -o jsonpath='rules={range .spec.rules[*]}{.name} {end}{\"\\n\"}kinds={.spec.rules[0].match.any[*].resources.kinds} ns={.spec.rules[0].match.any[*].resources.namespaces}{\"\\n\"}ops=[{.spec.rules[0].match.any[*].resources.operations}{.spec.rules[0].match.all[*].resources.operations}]{\"\\n\"}{range .spec.rules[0].preconditions.all[*]}pre all {.key} {.operator} {.value}{\"\\n\"}{end}{range .spec.rules[0].preconditions.any[*]}pre any {.key} {.operator} {.value}{\"\\n\"}{end}deny={.spec.rules[0].validate.deny.conditions}{\"\\n\"}msg={.spec.rules[0].validate.message}{\"\\n\"}'"
# webhook 반영 대기(판정 아님, 문항 명령 밖): web의 team 변경 server dry-run이 거부될 때까지, 틀린 답안이면 60초 뒤 그대로 판정
WAITQ="kubectl -n kca20 label pod web team=zz --overwrite --dry-run=server --request-timeout=10s 2>&1"
q077_check() {
  step "$1a" "$Q1"
  rc_is -eq
  expect '^kca20-team-lock lab=kca20 bg=false$'
  expect '^team-lock action=Enforce ops=\[\]$'
  expect '^pre=\{\{ ?request\.operation ?\}\} Equals UPDATE$'
  step "$1s" "$QS"
  rc_is -eq
  expect '^rules=team-lock $'; expect '^kinds=\["Pod"\] ns=\["kca20"\]$'; expect '^ops=\[\]$'
  cnt '^pre ' 1; expect '^pre (all|any) \{\{ ?request\.operation ?\}\} (Equals|AnyIn|In) (UPDATE|\["UPDATE"\])$'
  expect '^deny=.+'; expect '^msg=team label is immutable: \{\{ ?request\.userInfo\.username ?\}\}$'
  step "$1b" "$Q2"
  rc_is -eq; expect '^pod/web created$'; reject 'denied'
  settle_x "$IMM" '^pod/web labeled' "$WAITQ" >/dev/null || true
  step "$1c" "$Q3"
  imm web 1; expect '^team=a$'; reject '^pod/web labeled'
  step "$1d" "$Q4"
  expect '^pod/web labeled$'; imm web 1; expect '^team=a env=dev$'; reject 'pod/web unlabeled'
  step "$1e" "$Q5"
  imm noteam 2; expect '^noteam labels=\{"lecture\.kca/lab":"kca20"\}$'; reject 'pod/noteam labeled'
  step "$1f" "$Q6"
  imm emptyteam 1; expect '^emptyteam labels=\{"lecture\.kca/lab":"kca20","team":""\}$'; reject 'pod/emptyteam unlabeled'
  step "$1g" "$Q7"
  rc_is -eq; expect '^pod "web" deleted'; expect '^pod "noteam" deleted'; expect '^pod "emptyteam" deleted'; reject 'denied'
}
if [ -f "$SOL" ]; then
  echo; echo "초기화: 과제 시작 상태(Namespace kca20만, 정책 없음)"
  ( lab_reset ) || { echo "STOP: 과제 전 reset 실패"; exit 1; }
  step Q077 "kubectl apply -f \"\$SOL\""
  rc_is -eq; expect '^clusterpolicy\.kyverno\.io/kca20-team-lock (created|configured|unchanged)$'; cnt '^[a-z.]+/[a-z0-9.-]+ (created|configured|unchanged)$' 1
  if [ "$rc" -eq 0 ]; then
    q077_check Q077
    # 추가(문항 명령 밖): 정책 라벨로 찾기
    step Q077l "kubectl get clusterpolicy -l lecture.kca/lab=kca20 -o name"
    rc_is -eq; expect '^clusterpolicy\.kyverno\.io/kca20-team-lock$'
  else
    ng "Q077 답안 적용 실패, 과제 판정 생략"
  fi
  step Q077z "kubectl delete -f \"\$SOL\" --ignore-not-found"
  rc_is -eq
  # 음성(풀이 파일일 때만, 판정 기준 점검)
  #   nopre: preconditions 블록 삭제 사본 → CREATE에서 oldObject 없음('' ≠ a)이라 web 생성 거부
  #   equals: 첫 조건 NotEquals → Equals 사본 → team=b 변경 통과(a≠b라 첫 조건 거짓, 라벨 유무 같아 둘째 조건 거짓)
  #   nonull: 둘째 조건(== null 비교) 삭제 사본 → 빈 team 라벨 추가 통과(문항 개정 전 풀이)
  if [ -z "${KCA_Q077_FILE:-}" ]; then
    for v in nopre equals nonull; do
      NEG="$(mktemp "${TMPDIR:-/tmp}/kca20-q077-XXXXXX")" || { ng "Q077n 임시 파일 생성 실패"; continue; }
      case "$v" in
        nopre)  awk '/^      preconditions:/{skip=1; next} skip && /^      [a-z]/{skip=0} !skip' "$SOL" > "$NEG" && ! grep -q 'preconditions' "$NEG" && grep -q '^      validate:' "$NEG" ;;
        equals) awk '!d && /^ +operator: NotEquals[[:space:]]*$/{sub(/NotEquals/,"Equals"); d=1} {print}' "$SOL" > "$NEG" && [ "$(grep -cE '^ +operator: NotEquals' "$NEG")" = 1 ] && grep -qE '^ +operator: Equals$' "$NEG" ;;
        nonull) awk '/^ +- key: .*== null/{skip=3} skip>0{skip--; next} {print}' "$SOL" > "$NEG" && ! grep -q '== null' "$NEG" && [ "$(grep -cE '^ +operator: NotEquals' "$NEG")" = 1 ] ;;
      esac
      if [ $? -eq 0 ]; then
        echo; echo "초기화: 음성 확인($v) 시작 상태"
        ( lab_reset ) || { rm -f "${NEG:?}"; echo "STOP: 음성 확인 전 reset 실패"; exit 1; }
        step "Q077n-$v" "kubectl apply -f \"\$NEG\" && kubectl wait clusterpolicy/kca20-team-lock --for=condition=Ready --timeout=60s"
        rc_is -eq
        case "$v" in
          nopre)
            settle_x "$IMM" 'created' "kubectl -n kca20 run probe --image=nginx:1.27 --restart=Never --labels=team=a,lecture.kca/lab=kca20 --dry-run=server --request-timeout=10s 2>&1" || ng "Q077n-$v webhook 반영 대기 초과"
            step "Q077n-$v-b" "$Q2"
            rc_is -ne; expect "$IMM"; reject '^pod/web created' ;;
          equals)
            step "Q077n-$v-b" "$Q2"
            rc_is -eq; expect '^pod/web created$'
            settle_x "$IMM" 'labeled' "kubectl -n kca20 label pod web env=zz --dry-run=server --request-timeout=10s 2>&1" || ng "Q077n-$v webhook 반영 대기 초과"
            step "Q077n-$v-c" "$Q3"
            expect '^pod/web labeled$'; expect '^team=b$' ;;
          nonull)
            step "Q077n-$v-b" "$Q2"
            rc_is -eq; expect '^pod/web created$'
            settle_x "$IMM" '^pod/web labeled' "$WAITQ" || ng "Q077n-$v webhook 반영 대기 초과"
            step "Q077n-$v-e" "$Q5"
            imm noteam 1; expect '^pod/noteam labeled$'; expect '^noteam labels=\{"lecture\.kca/lab":"kca20","team":""\}$' ;;
        esac
        step "Q077n-$v-z" "kubectl delete -f \"\$NEG\""
        rc_is -eq
      else
        ng "Q077n-$v 음성 사본을 만들 수 없음(풀이 구조 확인)"
      fi
      rm -f "${NEG:?}"
    done
  fi
elif [ -n "${KCA_Q077_FILE:-}" ]; then
  ng "KCA_Q077_FILE 없음: $KCA_Q077_FILE"
else
  echo; echo "SKIP: 문항 풀이 파일 없음(학습자 패키지), KCA-D5-077 판정 생략"
fi
echo; echo "RESULT pass=$pass fail=$fail"
echo "실습 리소스는 남겨 둠. 초기화: ./reset.sh"
[ "$fail" -eq 0 ]
