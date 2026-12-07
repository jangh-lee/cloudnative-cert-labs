#!/usr/bin/env bash
# usage: ./verify.sh
# 실습 리소스를 초기화(reset: 실습·과제 정책 삭제, Namespace kca15 다시 생성)한 뒤 가이드 전 단계(0~4)·과제를 자동 실행하고 단계별 PASS/FAIL 판정
# 과제 KCA-D5-027: KCA_Q027_FILE=<내 답안 YAML> ./verify.sh (없으면 exams 풀이, 학습자 패키지에는 없음 → SKIP)
set -uo pipefail
. "$(dirname "$0")/lib.sh"
mode_init "${1:-}"
( require_owned_cluster ) || exit 1
ensure_kubeconfig
owned || { echo "STOP: $(owner_hint)"; exit 1; }
export KUBECONFIG="$KCFG"
[ "$(kubectl config current-context)" = "$CTX" ] || { echo "STOP: 전용 kubeconfig context 불일치"; exit 1; }
# 답안 경로: 호출 위치 기준 → 실습 폴더 기준 순으로 찾아 절대 경로로 고정
case "${KCA_Q027_FILE:-}" in
  ''|/*) ;;
  *) if [ -f "$KCA_Q027_FILE" ]; then KCA_Q027_FILE="$PWD/$KCA_Q027_FILE"; elif [ -f "$LAB_DIR/$KCA_Q027_FILE" ]; then KCA_Q027_FILE="$LAB_DIR/$KCA_Q027_FILE"; fi ;;
esac
if [ -n "${KCA_Q027_FILE:-}" ] && [ ! -f "$KCA_Q027_FILE" ]; then echo "STOP: KCA_Q027_FILE 없음: $KCA_Q027_FILE (실습 판정 전 중단)"; exit 1; fi
# 답안 구조(reset 전): ClusterPolicy 문서 2개만, 다른 종류 객체를 apply·delete하지 않도록
#   최상위 apiVersion·kind 각 2줄, metadata.name(2칸 들여쓰기) = 과제 정책 이름 2개 → apply·delete 대상이 과제 정책으로 한정
if [ -n "${KCA_Q027_FILE:-}" ]; then
  qa="$(grep -E '^apiVersion:' "$KCA_Q027_FILE" | tr -d ' "\r' | tr '\n' ' ')"
  qk="$(grep -E '^kind:' "$KCA_Q027_FILE" | tr -d ' "\r' | tr '\n' ' ')"
  qn="$(grep -E '^  name:' "$KCA_Q027_FILE" | tr -d ' "\r' | LC_ALL=C sort | tr '\n' ' ')"
  [ "$qa" = "apiVersion:kyverno.io/v1 apiVersion:kyverno.io/v1 " ] && [ "$qk" = "kind:ClusterPolicy kind:ClusterPolicy " ] \
    || { echo "STOP: 답안은 kyverno.io/v1 ClusterPolicy 문서 2개만(현재: ${qa:-apiVersion 없음}/${qk:-kind 없음})"; exit 1; }
  [ "$qn" = "name:kca15-allowed-images name:kca15-app-or-owner " ] || { echo "STOP: 답안 정책 이름은 kca15-app-or-owner·kca15-allowed-images(현재: ${qn:-없음})"; exit 1; }
fi
cd "$LAB_DIR"
echo "초기화: 실습·과제 정책 삭제, Namespace kca15 다시 생성"
( lab_reset ) || { echo "STOP: reset 실패"; exit 1; }

pass=0; fail=0
ok()  { echo "PASS: $1"; pass=$((pass+1)); }
ng()  { echo "FAIL: $1"; fail=$((fail+1)); }
# step: 출력은 그대로 기록, 판정용 out에서는 kyverno.io deprecated 경고 줄(stderr) 제외, rc는 명령 종료 코드
step() { echo; echo "## $1"; echo "\$ $2"; out="$(eval "$2" 2>&1)"; rc=$?; echo "$out"; out="$(printf '%s\n' "$out" | grep -v '^Warning: kyverno\.io/')"; }
expect() { printf '%s\n' "$out" | grep -qE -- "$1" && ok "$1" || ng "$1"; }
reject() { printf '%s\n' "$out" | grep -qE -- "$1" && ng "없어야 함: $1" || ok "없음: $1"; }
rc_is()  { [ "$rc" "$1" 0 ] && ok "exit $rc" || ng "exit $rc"; }
# settle <정규식> <명령> [회수]: 정책·webhook 반영까지 재시도(2초 간격, 기본 30회 = 60초), 최종 출력은 다음 step이 다시 판정
settle() { for _ in $(seq 1 "${3:-30}"); do o="$(eval "$2" 2>&1 | grep -v '^Warning: kyverno\.io/')"; printf '%s' "$o" | grep -qE -- "$1" && return 0; sleep 2; done; echo "WARN: 반영 대기 시간 초과: $2"; return 1; }
# settle_x <있어야 할 정규식> <없어야 할 정규식> <명령>: 새 정책 반영 + 이전 정책 제거가 함께 보일 때까지 재시도(2초 간격 30회, 요청당 10초)
settle_x() { for _ in $(seq 1 30); do o="$(eval "$3" 2>&1 | grep -v '^Warning: kyverno\.io/')"; printf '%s' "$o" | grep -qE -- "$1" && ! printf '%s' "$o" | grep -qE -- "$2" && return 0; sleep 2; done; echo "WARN: 반영 대기 시간 초과: $3"; return 1; }
# 가이드와 같은 제출 명령(생성·거부 줄만), 판정은 grep 전 전체 출력으로
SUB="kubectl apply --dry-run=server -f 01-pods.yaml -f 02-pod-sidecar.yaml 2>&1 | grep -E 'created|blocked|^  [a-z-]+:'"
RAW="kubectl apply --dry-run=server --request-timeout=10s -f 01-pods.yaml -f 02-pod-sidecar.yaml"
ALL="tier-only with-app with-team empty-app latest sidecar"
# pods_are "<거부 Pod 목록>": 6개 중 목록 Pod는 blocked·created 없음, 나머지는 created (server dry run)·blocked 없음
pods_are() {
  for p in $ALL; do
    case " $1 " in
      *" $p "*) expect "^resource Pod/kca15/$p was blocked due to the following policies"; reject "^pod/$p created" ;;
      *) expect "^pod/$p created \\(server dry run\\)\$"; reject "Pod/kca15/$p was blocked" ;;
    esac
  done
}
WEB='admission webhook "validate.kyverno.svc-fail" denied the request'

# 0: 정책 없음 → 6개 모두 생성 (적용 전)
step 0a "kubectl get clusterpolicy"
rc_is -eq; expect '^No resources found'
step 0b "$RAW"
rc_is -eq; pods_are ""
step 0c "$SUB"
rc_is -eq; expect '^pod/sidecar created \(server dry run\)$'
# 1: pattern(app "?*") → app 값 없는 3개 거부 (적용 후, 0 ↔ 1)
step 1a "kubectl apply -f 11-cpol-pattern.yaml && kubectl wait --for=condition=Ready clusterpolicy/kca15-require-label --timeout=60s"
rc_is -eq; expect 'clusterpolicy.kyverno.io/kca15-require-label created'; expect 'condition met'
settle 'Pod/kca15/empty-app was blocked' "$RAW" || ng "1단계 webhook 반영 대기 초과"
step 1b "$RAW"
rc_is -ne; expect "$WEB"; pods_are "tier-only with-team empty-app"
expect "^  require-label: 'validation error: app 라벨 필요\\. rule require-label failed at path /metadata/labels/app/'\$"
reject 'require-label\[[01]\]'
# 2: anyPattern(app 또는 team) → with-team 생성, 둘 다 없는 2개 거부 (적용 후, 1 ↔ 2)
step 2a "kubectl apply -f 12-cpol-anypattern.yaml && kubectl wait --for=condition=Ready clusterpolicy/kca15-require-label --timeout=60s"
rc_is -eq; expect 'clusterpolicy.kyverno.io/kca15-require-label configured'; expect 'condition met'
settle 'require-label\[1\] failed' "$RAW" || ng "2단계 webhook 반영 대기 초과(anyPattern 메시지)"
step 2b "$RAW"
rc_is -ne; pods_are "tier-only empty-app"
expect 'rule require-label\[0\] failed at path /metadata/labels/app/ rule require-label\[1\] failed at path /metadata/labels/team/'
# 3: 라벨 정책 삭제 → deny AnyIn [nginx:latest] → latest·sidecar만 거부 (적용 후, 0 ↔ 3)
step 3a "kubectl delete -f 12-cpol-anypattern.yaml"
rc_is -eq; expect 'clusterpolicy.kyverno.io "kca15-require-label" deleted'
step 3b "kubectl apply -f 13-cpol-deny.yaml && kubectl wait --for=condition=Ready clusterpolicy/kca15-deny-latest --timeout=60s"
rc_is -eq; expect 'clusterpolicy.kyverno.io/kca15-deny-latest created'; expect 'condition met'
settle_x 'deny-latest' 'require-label' "$RAW" || ng "3단계 반영 대기 초과(deny 적용·라벨 정책 제거)"
step 3c "$RAW"
rc_is -ne; pods_are "latest sidecar"
expect '^  deny-latest: .*latest 태그 nginx 이미지 금지'; reject 'require-label'; reject 'failed at path'
# 4: deny 값에 허용 이미지(nginx:1.27) → latest만 생성 (적용 후, 3 ↔ 4)
step 4a "kubectl delete -f 13-cpol-deny.yaml && kubectl apply -f 14-cpol-deny-reversed.yaml && kubectl wait --for=condition=Ready clusterpolicy/kca15-deny-reversed --timeout=60s"
rc_is -eq; expect 'clusterpolicy.kyverno.io "kca15-deny-latest" deleted'; expect 'clusterpolicy.kyverno.io/kca15-deny-reversed created'; expect 'condition met'
settle_x 'allow-tag' 'deny-latest' "$RAW" || ng "4단계 반영 대기 초과(새 deny 적용·이전 deny 제거)"
step 4b "$RAW"
rc_is -ne; pods_are "tier-only with-app with-team empty-app sidecar"
expect '^  allow-tag: .*1\.27 태그 nginx만 허용'; reject 'deny-latest'
step 4c "kubectl get clusterpolicy -l lecture.kca/lab=kca15 -o name"
rc_is -eq; expect '^clusterpolicy.kyverno.io/kca15-deny-reversed$'; reject 'kca15-require-label|kca15-deny-latest'
# 저장 안 함: 모든 제출이 server dry run
step 4d "kubectl -n kca15 get pods -o name"
rc_is -eq; reject '^pod/'

# 실습형 문항 KCA-D5-027: 학습자 답안(KCA_Q027_FILE) 또는 풀이 파일 판정, 처음 상태(reset: Namespace kca15만, 정책 없음)에서 시작
SOL="${KCA_Q027_FILE:-../../exams/items/KCA-D5-027.solution.yaml}"
# 문항 검증 명령 5개(문항 원문 그대로)
Q1="kubectl wait clusterpolicy/kca15-app-or-owner clusterpolicy/kca15-allowed-images --for=condition=Ready --timeout=60s >/dev/null && kubectl get clusterpolicy kca15-app-or-owner -o jsonpath='{.metadata.name} rule={.spec.rules[0].name} lab={.metadata.labels.lecture\\.kca/lab} bg={.spec.background} action={.spec.rules[0].validate.failureAction} anyPattern={range .spec.rules[0].validate.anyPattern[*]}p{end}{\"\\n\"}' && kubectl get clusterpolicy kca15-allowed-images -o jsonpath='{.metadata.name} rule={.spec.rules[0].name} lab={.metadata.labels.lecture\\.kca/lab} bg={.spec.background} action={.spec.rules[0].validate.failureAction}{\"\\n\"}ops={.spec.rules[0].match.any[0].resources.operations}{\"\\n\"}denykey={.spec.rules[0].validate.deny.conditions.*[*].key}{\"\\n\"}'"
Q2="ok=0; for i in \$(seq 1 30); do out=\$(kubectl create --dry-run=server -o name -f - 2>&1 <<'Y'
apiVersion: v1
kind: Pod
metadata: {name: w-empty, namespace: kca15, labels: {owner: \"\"}}
spec: {containers: [{name: web, image: nginx:1.27}]}
Y
); if echo \"\$out\" | grep -q 'kca15-app-or-owner'; then ok=1; break; fi; sleep 2; done; echo \"\$out\"; [ \"\$ok\" = 1 ]"
Q3="kubectl create --dry-run=server -o name -f - 2>&1 <<'Y'
apiVersion: v1
kind: Pod
metadata: {name: w-owner, namespace: kca15, labels: {owner: infra}}
spec: {containers: [{name: web, image: nginx:1.27}]}
Y"
Q4="kubectl create --dry-run=server -o name -f - 2>&1 <<'Y'
apiVersion: v1
kind: Pod
metadata: {name: w-mixed, namespace: kca15, labels: {app: web}}
spec: {containers: [{name: web, image: nginx:1.27}, {name: tool, image: \"busybox:latest\"}]}
Y"
Q5="kubectl create --dry-run=server -o name -f - 2>&1 <<'Y'
apiVersion: v1
kind: Pod
metadata: {name: w-pair, namespace: kca15, labels: {app: web}}
spec: {containers: [{name: web, image: nginx:1.27}, {name: tool, image: \"busybox:1.36\"}]}
Y"
q027_check() {
  step "$1a" "$Q1"
  rc_is -eq
  expect '^kca15-app-or-owner rule=app-or-owner lab=kca15 bg=false action=Enforce anyPattern=pp$'
  expect '^kca15-allowed-images rule=allowed-images lab=kca15 bg=false action=Enforce$'
  expect '^ops=\["CREATE","UPDATE"\]$'
  expect 'request\.object\.spec\.containers'
  step "$1b" "$Q2"
  rc_is -eq; expect 'kca15-app-or-owner'; reject 'kca15-allowed-images'; reject 'pod/w-empty'
  step "$1c" "$Q3"
  rc_is -eq; expect 'pod/w-owner'; reject 'denied the request'
  step "$1d" "$Q4"
  rc_is -ne; expect 'kca15-allowed-images'; reject 'kca15-app-or-owner'; reject 'pod/w-mixed'
  step "$1e" "$Q5"
  rc_is -eq; expect 'pod/w-pair'; reject 'denied the request'
}
if [ -f "$SOL" ]; then
  echo; echo "초기화: 과제 시작 상태(Namespace kca15만, 정책 없음)"
  ( lab_reset ) || { echo "STOP: 과제 전 reset 실패"; exit 1; }
  step Q027 "kubectl apply -f \"\$SOL\""
  rc_is -eq; expect '^clusterpolicy.kyverno.io/kca15-app-or-owner (created|configured|unchanged)$'; expect '^clusterpolicy.kyverno.io/kca15-allowed-images (created|configured|unchanged)$'
  if [ "$rc" -eq 0 ]; then
    # 두 정책 webhook 반영 대기(판정 아님): w-mixed가 이미지 정책으로 거부될 때까지, 틀린 답안이면 60초 뒤 그대로 판정
    settle 'kca15-allowed-images' "$Q4" >/dev/null || true
    q027_check Q027
    # 추가(문항 명령 밖): 라벨 분기·허용 이미지 단독·목록 밖 이미지·Namespace 범위
    QX() { printf 'kubectl create --dry-run=server -o name -f - 2>&1 <<%sY%s\napiVersion: v1\nkind: Pod\nmetadata: {name: %s, namespace: %s%s}\nspec: {containers: [%s]}\nY' "'" "'" "$1" "$2" "$3" "$4"; }
    step Q027x1 "$(QX x-none kca15 '' '{name: web, image: nginx:1.27}')"
    rc_is -ne; expect 'kca15-app-or-owner'; expect 'app-or-owner\[1\] failed'; reject 'kca15-allowed-images'
    step Q027x2 "$(QX x-app-empty kca15 ', labels: {app: ""}' '{name: web, image: nginx:1.27}')"
    rc_is -ne; expect 'kca15-app-or-owner'
    step Q027x3 "$(QX x-busy kca15 ', labels: {owner: ops}' '{name: tool, image: "busybox:1.36"}')"
    rc_is -eq; expect '^pod/x-busy$'
    step Q027x4 "$(QX x-other kca15 ', labels: {app: web}' '{name: db, image: "redis:7"}')"
    rc_is -ne; expect 'kca15-allowed-images'; reject 'kca15-app-or-owner'
    step Q027x5 "$(QX x-ns default '' '{name: db, image: "redis:7"}')"
    rc_is -eq; expect '^pod/x-ns$'

    # 추가: 정책 라벨로 찾기, Pod 저장 안 함(dry-run)
    step Q027l "kubectl get clusterpolicy -l lecture.kca/lab=kca15 -o name"
    rc_is -eq; expect '^clusterpolicy.kyverno.io/kca15-app-or-owner$'; expect '^clusterpolicy.kyverno.io/kca15-allowed-images$'
    step Q027p "kubectl -n kca15 get pods -o name"
    rc_is -eq; reject '^pod/'
  else
    ng "Q027 답안 적용 실패, 과제 판정 생략"
  fi
  step Q027z "kubectl delete -f \"\$SOL\" --ignore-not-found"
  rc_is -eq
  # 음성(풀이 파일일 때만, 판정 기준 점검): AnyNotIn → AllNotIn 사본은 w-mixed 생성, AnyNotIn → AnyIn 사본은 w-pair 거부
  if [ -z "${KCA_Q027_FILE:-}" ]; then
    for op in AllNotIn AnyIn; do
      NEG="$(mktemp "${TMPDIR:-/tmp}/kca15-q027-XXXXXX")" || { ng "Q027n 임시 파일 생성 실패"; continue; }
      if sed -E "s/^( +operator: )AnyNotIn[[:space:]]*\$/\\1$op/" "$SOL" > "$NEG" && grep -qE "^ +operator: $op\$" "$NEG" && ! grep -q 'AnyNotIn' "$NEG"; then
        echo; echo "초기화: 음성 확인($op) 시작 상태"
        ( lab_reset ) || { rm -f "${NEG:?}"; echo "STOP: 음성 확인 전 reset 실패"; exit 1; }
        step "Q027n-$op" "kubectl apply -f \"\$NEG\" && kubectl wait clusterpolicy/kca15-app-or-owner clusterpolicy/kca15-allowed-images --for=condition=Ready --timeout=60s"
        rc_is -eq
        settle 'kca15-app-or-owner' "$Q2" || ng "Q027n-$op webhook 반영 대기 초과"
        if [ "$op" = AllNotIn ]; then
          step "Q027n-$op-d" "$Q4"
          rc_is -eq; expect 'pod/w-mixed'
        else
          step "Q027n-$op-e" "$Q5"
          rc_is -ne; expect 'kca15-allowed-images'; reject 'pod/w-pair'
        fi
        step "Q027n-$op-z" "kubectl delete -f \"\$NEG\""
        rc_is -eq
      else
        ng "Q027n-$op 음성 사본을 만들 수 없음(풀이 구조 확인)"
      fi
      rm -f "${NEG:?}"
    done
  fi
elif [ -n "${KCA_Q027_FILE:-}" ]; then
  ng "KCA_Q027_FILE 없음: $KCA_Q027_FILE"
else
  echo; echo "SKIP: 문항 풀이 파일 없음(학습자 패키지), KCA-D5-027 판정 생략"
fi
echo; echo "RESULT pass=$pass fail=$fail"
echo "실습 리소스는 남겨 둠. 초기화: ./reset.sh"
[ "$fail" -eq 0 ]
