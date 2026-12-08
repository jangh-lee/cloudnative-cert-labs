#!/usr/bin/env bash
# usage: ./verify.sh
# 실습 리소스를 초기화(reset: 실습·과제 정책·실습 ClusterRole 삭제, Namespace kca17 다시 생성)한 뒤 가이드 전 단계(0~13)·과제를 자동 실행하고 단계별 PASS/FAIL 판정
# 과제 KCA-D5-047: KCA_Q047_FILE=<내 답안 YAML> ./verify.sh (없으면 exams 풀이, 학습자 패키지에는 없음 → SKIP)
set -uo pipefail
. "$(dirname "$0")/lib.sh"
mode_init "${1:-}"
( require_owned_cluster ) || exit 1
ensure_kubeconfig
owned || { echo "STOP: $(owner_hint)"; exit 1; }
export KUBECONFIG="$KCFG"
[ "$(kubectl config current-context)" = "$CTX" ] || { echo "STOP: 전용 kubeconfig context 불일치"; exit 1; }
# 답안 경로: 호출 위치 기준 → 실습 폴더 기준 순으로 찾아 절대 경로로 고정
case "${KCA_Q047_FILE:-}" in
  ''|/*) ;;
  *) if [ -f "$KCA_Q047_FILE" ]; then KCA_Q047_FILE="$PWD/$KCA_Q047_FILE"; elif [ -f "$LAB_DIR/$KCA_Q047_FILE" ]; then KCA_Q047_FILE="$LAB_DIR/$KCA_Q047_FILE"; fi ;;
esac
if [ -n "${KCA_Q047_FILE:-}" ] && [ ! -f "$KCA_Q047_FILE" ]; then echo "STOP: KCA_Q047_FILE 없음: $KCA_Q047_FILE (실습 판정 전 중단)"; exit 1; fi
# 답안 구조(reset 전): ClusterPolicy 문서 1개, 이름 kca17-defaults → apply·delete 대상이 과제 정책으로 한정
if [ -n "${KCA_Q047_FILE:-}" ]; then
  qa="$(grep -E '^apiVersion:' "$KCA_Q047_FILE" | tr -d ' "\r' | tr '\n' ' ')"
  qk="$(grep -E '^kind:' "$KCA_Q047_FILE" | tr -d ' "\r' | tr '\n' ' ')"
  qn="$(grep -E '^  name:' "$KCA_Q047_FILE" | tr -d ' "\r' | tr '\n' ' ')"
  [ "$qa" = "apiVersion:kyverno.io/v1 " ] && [ "$qk" = "kind:ClusterPolicy " ] \
    || { echo "STOP: 답안은 kyverno.io/v1 ClusterPolicy 문서 1개만(현재: ${qa:-apiVersion 없음}/${qk:-kind 없음})"; exit 1; }
  [ "$qn" = "name:kca17-defaults " ] || { echo "STOP: 답안 정책 이름은 kca17-defaults(현재: ${qn:-없음})"; exit 1; }
fi
cd "$LAB_DIR"
echo "초기화: 실습·과제 정책·실습 ClusterRole 삭제, Namespace kca17 다시 생성"
( lab_reset ) || { echo "STOP: reset 실패"; exit 1; }

pass=0; fail=0
ok()  { echo "PASS: $1"; pass=$((pass+1)); }
ng()  { echo "FAIL: $1"; fail=$((fail+1)); }
# kyverno.io deprecated 경고(stderr): 줄 전체면 삭제, 다른 출력 줄 끝에 붙으면 그 부분만 떼어 냄
dropw() { sed -E '/^Warning: kyverno\.io\/v[0-9a-z]+ [A-Za-z]+ is deprecated.*$/d; s/Warning: kyverno\.io\/v[0-9a-z]+ [A-Za-z]+ is deprecated.*$//' <<<"$1"; }
# step: 출력은 그대로 기록, 판정용 out에서는 deprecated 경고 제외, rc는 명령 종료 코드
step() { echo; echo "## $1"; echo "\$ $2"; out="$(eval "$2" 2>&1)"; rc=$?; echo "$out"; out="$(dropw "$out")"; }
# 판정은 here-string 입력(파이프 + pipefail에서 grep -q 조기 종료로 생기는 SIGPIPE 오판 방지)
expect() { grep -qE -- "$1" <<<"$out" && ok "$1" || ng "$1"; }
reject() { grep -qE -- "$1" <<<"$out" && ng "없어야 함: $1" || ok "없음: $1"; }
rc_is()  { [ "$rc" "$1" 0 ] && ok "exit $rc" || ng "exit $rc"; }
# same "<기대>": 경고 줄을 뺀 출력 전체가 기대와 같음(줄 순서·개수 포함)
same() { j="$out"; [ "$j" = "$1" ] && ok "출력 = $(tr '\n' '|' <<<"$1")" || ng "출력 = $(tr '\n' '|' <<<"$1") (실제: $(tr '\n' '|' <<<"$j"))"; }
# settle <정규식> <명령> [회수]: 정책·webhook·RBAC 집계 반영까지 재시도(2초 간격, 기본 30회 = 60초), 최종 출력은 다음 step이 다시 판정
settle() { for _ in $(seq 1 "${3:-30}"); do o="$(eval "$2" 2>&1)"; o="$(dropw "$o")"; grep -qE -- "$1" <<<"$o" && return 0; sleep 2; done; echo "WARN: 반영 대기 시간 초과: $2"; return 1; }
# settle_eq <기대 전체 출력> <명령>: 종료 0 + 경고 줄을 뺀 출력 전체가 기대와 같을 때까지 재시도(이전 정책 결과와 일부 줄이 같아도 조기 통과 안 함)
settle_eq() { for _ in $(seq 1 30); do o="$(eval "$2" 2>&1)" && [ "$(dropw "$o")" = "$1" ] && return 0; sleep 2; done; echo "WARN: 반영 대기 시간 초과: $2"; return 1; }
# expect_nw: 경고 줄을 뺀 출력에서 검색
expect_nw() { expect "$1"; }
# 가이드와 같은 명령(steps.json과 같은 문자열)
TEAM="kubectl create --dry-run=server -f 01-pod-no-team.yaml -f 02-pod-has-team.yaml -o jsonpath='{.metadata.name} team={.metadata.labels.team}{\"\\n\"}'"
CTR="kubectl create --dry-run=server -f 03-pod-two-containers.yaml -o jsonpath='{range .spec.containers[*]}{.name}={.imagePullPolicy}{\"\\n\"}{end}' 2>&1"
JSN="kubectl create --dry-run=server -f 04-pod-json-demo.yaml -o jsonpath='managed={.metadata.labels.managed} demo={.metadata.annotations.demo} patched={.metadata.labels.kca17\\.io/patched}{\"\\n\"}' 2>&1"
CM="kubectl get configmap target -n kca17 -o jsonpath='synced={.metadata.labels.synced}{\"\\n\"}'"
SEC="kubectl get secret target-secret -n kca17 -o jsonpath='synced={.metadata.labels.synced}{\"\\n\"}'"
BG=system:serviceaccount:kyverno:kyverno-background-controller
CANI="kubectl auth can-i update secrets -n kca17 --as=$BG"
WL() { echo "kubectl wait --for=jsonpath='{.metadata.labels.synced}'=true $1/$2 -n kca17 --timeout=60s"; }
# papply <단계> <파일> <정책> <created|configured>: 정책 적용·Ready 대기(가이드의 sleep 3 대신 settle이 반영 대기)
papply() {
  step "$1p" "kubectl apply -f $2 && kubectl wait --for=condition=Ready clusterpolicy/$3 --timeout=60s"
  rc_is -eq; expect "^clusterpolicy.kyverno.io/$3 $4\$"; expect "^clusterpolicy.kyverno.io/$3 condition met\$"
}

# 0: 정책 없음 → 파일 그대로 (적용 전)
step 0a "kubectl get clusterpolicy"
rc_is -eq; expect '^No resources found'
# 실습 외 ClusterPolicy가 있으면 mutate 결과가 섞여 이후 판정이 무의미
grep -q '^No resources found' <<<"$out" || { echo "STOP: 실습 외 ClusterPolicy 존재(reset 대상 아님), 확인 후 다시 실행"; echo "RESULT pass=$pass fail=$((fail+1))"; exit 1; }
step 0b "$TEAM"
rc_is -eq; same "no-team team=
has-team team=payments"
step 0c "$CTR"
rc_is -eq; same "web=IfNotPresent
log=IfNotPresent"
step 0d "$JSN"
rc_is -eq; same "managed= demo=before patched="

# 1: 앵커 없는 병합 → has-team도 common (적용 후, 0 ↔ 1)
papply 1 11-cpol-team-merge.yaml kca17-default-team created
settle_eq "no-team team=common
has-team team=common" "$TEAM" || ng "1단계 webhook 반영 대기 초과"
step 1b "$TEAM"
rc_is -eq; same "no-team team=common
has-team team=common"
# 2: +(team) → has-team은 payments 유지 (적용 후, 1 ↔ 2)
papply 2 12-cpol-team-add.yaml kca17-default-team configured
settle_eq "no-team team=common
has-team team=payments" "$TEAM" || ng "2단계 webhook 반영 대기 초과"
step 2b "$TEAM"
rc_is -eq; same "no-team team=common
has-team team=payments"

# 3: containers 목록 name: "*" → 이름 * 컨테이너 추가, API 서버 검증 거부 (적용 전)
papply 3 13-cpol-containers-plain.yaml kca17-containers created
settle 'Invalid value: "\*"' "$CTR" || ng "3단계 webhook 반영 대기 초과"
step 3b "$CTR"
rc_is -ne; expect 'Pod "two-containers" is invalid'; expect 'spec\.containers\[[0-9]+\]\.name: Invalid value: "\*"'; reject '^web='
# 4: (name): "*" → 모든 컨테이너 Always (적용 후, 3 ↔ 4)
papply 4 14-cpol-containers-anchor.yaml kca17-containers configured
settle_eq "web=Always
log=Always" "$CTR" || ng "4단계 webhook 반영 대기 초과"
step 4b "$CTR"
rc_is -eq; same "web=Always
log=Always"

# 5: JSON Patch 경로의 / 그대로 → labels 아래 객체, 생성 실패 (적용 전)
papply 5 15-cpol-json-slash.yaml kca17-json-patch created
settle '^Error from server' "$JSN" || ng "5단계 webhook 반영 대기 초과"
step 5b "$JSN"
rc_is -ne; expect '^Error from server'; expect_nw 'json-demo.*[Ll]abels|[Ll]abels.*json-demo|metadata\.labels'; reject '^managed='
# 6: ~1 · add · replace (적용 후, 5 ↔ 6)
papply 6 16-cpol-json-patch.yaml kca17-json-patch configured
settle_eq "managed=kyverno demo=after patched=true" "$JSN" || ng "6단계 webhook 반영 대기 초과"
step 6b "$JSN"
rc_is -eq; same "managed=kyverno demo=after patched=true"
# 7: 없는 경로 replace → 규칙 오류 → failurePolicy Fail로 거부
step 7 "kubectl create --dry-run=server -f 05-pod-no-annot.yaml -o name"
rc_is -ne; expect 'admission webhook "mutate\.kyverno\.svc-fail" denied the request'
expect 'mutation policy kca17-json-patch error'; expect 'doc is missing path: /metadata/annotations/demo'; reject '^pod/no-annot'
# 저장 안 함: Pod 제출은 모두 server dry run
step 7p "kubectl -n kca17 get pods -o name"
rc_is -eq; reject '^pod/'

# 8: mutateExisting 정책 없음 → target 그대로 (적용 전)
step 8a "kubectl apply -f 06-cm-target.yaml -f 07-cm-trigger.yaml"
rc_is -eq; expect '^configmap/target created$'; expect '^configmap/trigger created$'
sleep 5
step 8b "$CM"
rc_is -eq; same "synced="
# 9: OnPolicyUpdate false → 정책 생성만으로는 target 그대로 (적용 전)
papply 9 17-cpol-sync-target.yaml kca17-sync-target created
sleep 5
step 9b "$CM"
rc_is -eq; same "synced="
# 10: trigger CREATE → background controller가 target 수정 (적용 후, 9 ↔ 10)
step 10a "kubectl delete -f 07-cm-trigger.yaml && kubectl apply -f 07-cm-trigger.yaml"
rc_is -eq; expect '^configmap "trigger" deleted'; expect '^configmap/trigger created$'
step 10b "$(WL configmap target) && $CM"
rc_is -eq; expect '^configmap/target condition met$'; expect '^synced=true$'
# 11: OnPolicyUpdate true → 정책 UPDATE만으로 target 수정 (적용 후, 9 ↔ 11)
step 11r "kubectl label configmap target -n kca17 synced- && $CM"
rc_is -eq; expect '^configmap/target unlabeled$'; expect '^synced=$'
papply 11 18-cpol-sync-onupdate.yaml kca17-sync-target configured
step 11b "$(WL configmap target) && $CM"
rc_is -eq; expect '^configmap/target condition met$'; expect '^synced=true$'

# 12: background controller Secret 권한 없음 → 정책 설치 거부 (적용 전)
step 12a "kubectl apply -f 08-secret-target.yaml"
rc_is -eq; expect '^secret/target-secret created$'
# 전제: 실습 ClusterRole·정책 없음, background controller가 target Secret을 get·update 못 함(chart 기본)
step 12x "kubectl get clusterrole -l lecture.kca/lab=kca17 -o name; kubectl get clusterrole kca17:bg-secrets --ignore-not-found -o name; kubectl get clusterpolicy kca17-sync-secret --ignore-not-found -o name"
reject 'kca17'
settle '^no$' "$CANI" || ng "12단계 전제: background controller Secret update 권한이 남아 있음"
step 12b "$CANI"
rc_is -ne; same "no"
step 12g "kubectl auth can-i get secrets/target-secret -n kca17 --as=$BG"
rc_is -ne; same "no"
step 12c "kubectl apply -f 19-cpol-sync-secret.yaml"
rc_is -ne; expect 'admission webhook "validate-policy\.kyverno\.svc" denied the request'
expect 'spec\.rules\[0\]\.mutate\.targets'; expect 'auth check fails'
expect 'kyverno-background-controller requires permissions get,update for resource v1/Secret'
reject 'kca17-sync-secret (created|configured)'
# 13: aggregate ClusterRole → 같은 정책 생성 → trigger CREATE → Secret 수정 (적용 후, 12 ↔ 13)
step 13r "kubectl apply -f 09-clusterrole-bg-secret.yaml"
rc_is -eq; expect '^clusterrole.rbac.authorization.k8s.io/kca17:bg-secrets created$'
settle '^yes$' "$CANI" || ng "13단계 ClusterRole 집계 반영 대기 초과"
step 13b "$CANI"
rc_is -eq; same "yes"
settle '^clusterpolicy\.kyverno\.io/kca17-sync-secret created \(server dry run\)$' "kubectl apply --dry-run=server --request-timeout=10s -f 19-cpol-sync-secret.yaml" || ng "13단계 정책 검증 반영 대기 초과"
papply 13 19-cpol-sync-secret.yaml kca17-sync-secret created
step 13c "kubectl delete -f 07-cm-trigger.yaml && kubectl apply -f 07-cm-trigger.yaml"
rc_is -eq; expect '^configmap/trigger created$'
step 13d "$(WL secret target-secret) && $SEC"
rc_is -eq; expect '^secret/target-secret condition met$'; expect '^synced=true$'
step 13e "kubectl get clusterpolicy -l lecture.kca/lab=kca17 -o name | LC_ALL=C sort"
rc_is -eq; same "clusterpolicy.kyverno.io/kca17-containers
clusterpolicy.kyverno.io/kca17-default-team
clusterpolicy.kyverno.io/kca17-json-patch
clusterpolicy.kyverno.io/kca17-sync-secret
clusterpolicy.kyverno.io/kca17-sync-target"

# 실습형 문항 KCA-D5-047: 학습자 답안(KCA_Q047_FILE) 또는 풀이 파일 판정, 처음 상태(reset: Namespace kca17만, 정책 없음)에서 시작
SOL="${KCA_Q047_FILE:-../../exams/items/KCA-D5-047.solution.yaml}"
# 문항 검증 명령 4개(문항 원문 그대로)
QJ="-o jsonpath='env={.metadata.labels.environment} owner={.metadata.annotations.kca17\\.io/owner}{\"\\n\"}'"
Q1="kubectl wait clusterpolicy/kca17-defaults --for=condition=Ready --timeout=60s >/dev/null && kubectl get clusterpolicy kca17-defaults -o jsonpath='{.metadata.name} lab={.metadata.labels.lecture\\.kca/lab} bg={.spec.background}{\"\\n\"}{range .spec.rules[*]}{.name} kinds={.match.any[0].resources.kinds} ns={.match.any[0].resources.namespaces}{\"\\n\"}{end}psm={.spec.rules[0].mutate.patchStrategicMerge}{\"\\n\"}json={.spec.rules[1].mutate.patchesJson6902}{\"\\n\"}'"
Q2="ok=0; for i in \$(seq 1 30); do out=\$(kubectl create --dry-run=server $QJ -f - 2>&1 <<'Y'
apiVersion: v1
kind: Pod
metadata: {name: m-bare, namespace: kca17}
spec: {containers: [{name: web, image: nginx:1.27}]}
Y
); if echo \"\$out\" | grep -q 'env=dev owner=platform'; then ok=1; break; fi; sleep 2; done; echo \"\$out\"; [ \"\$ok\" = 1 ]"
Q3="kubectl create --dry-run=server $QJ -f - 2>&1 <<'Y'
apiVersion: v1
kind: Pod
metadata: {name: m-prod, namespace: kca17, labels: {environment: prod}, annotations: {kca17.io/owner: team-a}}
spec: {containers: [{name: web, image: nginx:1.27}]}
Y"
Q4="kubectl create --dry-run=server $QJ -f - 2>&1 <<'Y'
apiVersion: v1
kind: Pod
metadata: {name: m-outside, namespace: default}
spec: {containers: [{name: web, image: nginx:1.27}]}
Y"
q047_check() {
  step "$1a" "$Q1"
  rc_is -eq
  expect '^kca17-defaults lab=kca17 bg=false$'
  expect '^default-env kinds=\["Pod"\] ns=\["kca17"\]$'
  expect '^owner-annotation kinds=\["Pod"\] ns=\["kca17"\]$'
  expect '"\+\(environment\)":"dev"'; expect 'kca17\.io~1owner'
  step "$1b" "$Q2"
  rc_is -eq; expect 'env=dev owner=platform'; reject 'denied the request'
  step "$1c" "$Q3"
  rc_is -eq; expect '^env=prod owner=platform$'; reject 'denied the request'
  step "$1d" "$Q4"
  rc_is -eq; expect '^env= owner=$'; reject 'dev'; reject 'platform'
}
if [ -f "$SOL" ]; then
  echo; echo "초기화: 과제 시작 상태(Namespace kca17만, 정책 없음)"
  ( lab_reset ) || { echo "STOP: 과제 전 reset 실패"; exit 1; }
  step Q047 "kubectl apply -f \"\$SOL\""
  rc_is -eq; expect '^clusterpolicy.kyverno.io/kca17-defaults (created|configured|unchanged)$'
  if [ "$rc" -eq 0 ]; then
    q047_check Q047
    # 추가(문항 명령 밖): 정책 라벨, Pod 저장 없음
    step Q047l "kubectl get clusterpolicy -l lecture.kca/lab=kca17 -o name"
    rc_is -eq; same "clusterpolicy.kyverno.io/kca17-defaults"
    step Q047p "kubectl -n kca17 get pods -o name"
    rc_is -eq; reject '^pod/'
  else
    ng "Q047 답안 적용 실패, 과제 판정 생략"
  fi
  step Q047z "kubectl delete -f \"\$SOL\" --ignore-not-found"
  rc_is -eq
  # 음성(풀이 파일일 때만, 판정 기준 점검): 앵커 없는 사본은 m-prod env=dev, namespaces 없는 사본은 m-outside env=dev
  if [ -z "${KCA_Q047_FILE:-}" ]; then
    for v in plain nons; do
      case "$v" in
        plain) SED='s/^( +)\+\(environment\):/\1environment:/'; CHK='^ +environment: dev'; CMD="$Q3"; WANT='^env=dev owner=platform$' ;;
        nons) SED='/^ +(namespaces:|- kca17)$/d'; CHK=''; CMD="$Q4"; WANT='^env=dev owner=platform$' ;;
      esac
      NEG="$(mktemp "${TMPDIR:-/tmp}/kca17-q047-XXXXXX")" || { ng "Q047n 임시 파일 생성 실패"; continue; }
      if sed -E "$SED" "$SOL" > "$NEG" && { [ -z "$CHK" ] || grep -qE "$CHK" "$NEG"; } && ! cmp -s "$SOL" "$NEG"; then
        echo; echo "초기화: 음성 확인($v) 시작 상태"
        ( lab_reset ) || { rm -f "${NEG:?}"; echo "STOP: 음성 확인 전 reset 실패"; exit 1; }
        step "Q047n-$v" "kubectl apply -f \"\$NEG\""
        rc_is -eq
        # 반영 대기: m-bare env=dev owner=platform(두 사본 모두 같은 결과)
        step "Q047n-$v-b" "$Q2"
        rc_is -eq
        step "Q047n-$v-c" "$CMD"
        rc_is -eq; expect "$WANT"
        step "Q047n-$v-z" "kubectl delete -f \"\$NEG\""
        rc_is -eq
      else
        ng "Q047n-$v 음성 사본을 만들 수 없음(풀이 구조 확인)"
      fi
      rm -f "${NEG:?}"
    done
  fi
elif [ -n "${KCA_Q047_FILE:-}" ]; then
  ng "KCA_Q047_FILE 없음: $KCA_Q047_FILE"
else
  echo; echo "SKIP: 문항 풀이 파일 없음(학습자 패키지), KCA-D5-047 판정 생략"
fi
echo; echo "RESULT pass=$pass fail=$fail"
echo "실습 리소스는 남겨 둠. 초기화: ./reset.sh"
[ "$fail" -eq 0 ]
