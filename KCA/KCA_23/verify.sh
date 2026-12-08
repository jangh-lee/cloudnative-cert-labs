#!/usr/bin/env bash
# usage: ./verify.sh
# 실습 리소스를 초기화(reset: 실습·과제 정책 삭제, Namespace kca23 다시 생성)한 뒤 가이드 전 단계(0~13)·과제를 자동 실행하고 단계별 PASS/FAIL 판정
# 과제 KCA-D5-009: KCA_Q009_FILE=<내 답안 YAML> ./verify.sh (없으면 exams 풀이, 학습자 패키지에는 없음 → SKIP)
set -uo pipefail
. "$(dirname "$0")/lib.sh"
mode_init "${1:-}"
( require_owned_cluster ) || exit 1
ensure_kubeconfig
owned || { echo "STOP: $(owner_hint)"; exit 1; }
export KUBECONFIG="$KCFG"
[ "$(kubectl config current-context)" = "$CTX" ] || { echo "STOP: 전용 kubeconfig context 불일치"; exit 1; }
# 답안 경로: 호출 위치 기준 → 실습 폴더 기준 순으로 찾아 절대 경로로 고정
case "${KCA_Q009_FILE:-}" in
  ''|/*) ;;
  *) if [ -f "$KCA_Q009_FILE" ]; then KCA_Q009_FILE="$PWD/$KCA_Q009_FILE"; elif [ -f "$LAB_DIR/$KCA_Q009_FILE" ]; then KCA_Q009_FILE="$LAB_DIR/$KCA_Q009_FILE"; fi ;;
esac
if [ -n "${KCA_Q009_FILE:-}" ] && [ ! -f "$KCA_Q009_FILE" ]; then echo "STOP: KCA_Q009_FILE 없음: $KCA_Q009_FILE (실습 판정 전 중단)"; exit 1; fi
# 답안 구조(reset 전): ClusterPolicy 문서 1개, 이름 kca23-deploy-only → apply 대상이 과제 정책으로 한정
if [ -n "${KCA_Q009_FILE:-}" ]; then
  qa="$(grep -E '^apiVersion:' "$KCA_Q009_FILE" | tr -d ' "\r' | tr '\n' ' ')"
  qk="$(grep -E '^kind:' "$KCA_Q009_FILE" | tr -d ' "\r' | tr '\n' ' ')"
  qn="$(grep -E '^  name:' "$KCA_Q009_FILE" | tr -d ' "\r' | tr '\n' ' ')"
  [ "$qa" = "apiVersion:kyverno.io/v1 " ] && [ "$qk" = "kind:ClusterPolicy " ] \
    || { echo "STOP: 답안은 kyverno.io/v1 ClusterPolicy 문서 1개만(현재: ${qa:-apiVersion 없음}/${qk:-kind 없음})"; exit 1; }
  [ "$qn" = "name:kca23-deploy-only " ] || { echo "STOP: 답안 정책 이름은 kca23-deploy-only(현재: ${qn:-없음})"; exit 1; }
fi
cd "$LAB_DIR"
echo "초기화: 실습·과제 정책 삭제, Namespace kca23 다시 생성"
( lab_reset ) || { echo "STOP: reset 실패"; exit 1; }

pass=0; fail=0
ok()  { echo "PASS: $1"; pass=$((pass+1)); }
ng()  { echo "FAIL: $1"; fail=$((fail+1)); }
# kyverno.io deprecated 경고(stderr): 줄 전체면 삭제, 다른 출력 줄 끝에 붙으면 그 부분만 떼어 냄
dropw() { sed -E '/^Warning: kyverno\.io\/v[0-9a-z]+ [A-Za-z]+ is deprecated.*$/d; s/Warning: kyverno\.io\/v[0-9a-z]+ [A-Za-z]+ is deprecated.*$//' <<<"$1"; }
# step: 출력은 그대로 기록, 판정용 out에서는 deprecated 경고 제외, rc는 명령 종료 코드(파이프 없이 실행)
step() { echo; echo "## $1"; echo "\$ $2"; out="$(eval "$2" 2>&1)"; rc=$?; echo "$out"; out="$(dropw "$out")"; }
# 판정은 here-string 입력(파이프 + pipefail에서 grep -q 조기 종료로 생기는 SIGPIPE 오판 방지)
expect() { grep -qE -- "$1" <<<"$out" && ok "$1" || ng "$1"; }
reject() { grep -qE -- "$1" <<<"$out" && ng "없어야 함: $1" || ok "없음: $1"; }
# expect_f: 고정 문자열(정규식 특수문자가 많은 문구)
expect_f() { grep -qF -- "$1" <<<"$out" && ok "$1" || ng "$1"; }
rc_is()  { [ "$rc" "$1" 0 ] && ok "exit $rc" || ng "exit $rc"; }
# rc_deny: 거부 단계는 kubectl 종료값 1만 통과(연결 오류도 1이므로 거부 여부는 같은 단계의 거부 문구 expect로 판정)
rc_deny() { [ "$rc" -eq 1 ] && ok "exit 1(거부)" || ng "exit $rc (기대 1)"; }
# same "<기대>": 경고 줄을 뺀 출력 전체가 기대와 같음(줄 순서·개수 포함)
same() { [ "$out" = "$1" ] && ok "출력 = $(tr '\n' '|' <<<"$1")" || ng "출력 = $(tr '\n' '|' <<<"$1") (실제: $(tr '\n' '|' <<<"$out"))"; }
# settle <정규식> <명령>: 정책 변경이 webhook·status에 반영될 때까지 재시도(2초 간격 30회, 판정 아님, 초과 시 WARN), 최종 출력은 다음 step이 다시 판정
settle() { for _ in $(seq 1 30); do o="$(eval "$2" 2>&1)"; o="$(dropw "$o")"; grep -qE -- "$1" <<<"$o" && return 0; sleep 2; done; echo "WARN: 반영 대기 시간 초과: $2"; return 1; }
# settle_eq <기대 전체 출력> <명령>: 경고 줄을 뺀 출력 전체가 기대와 같을 때까지(일부 줄만 먼저 나와도 조기 통과 안 함)
settle_eq() { for _ in $(seq 1 30); do o="$(eval "$2" 2>&1)"; [ "$(dropw "$o")" = "$1" ] && return 0; sleep 2; done; echo "WARN: 반영 대기 시간 초과: $2"; return 1; }
# papply <단계> <파일들> <정책들> <created|configured>: 가이드와 같은 apply·wait 두 명령, apply 출력은 pout에 보관
papply() {
  step "$1p" "kubectl apply $2"
  rc_is -eq; pout="$out"
  for p in $3; do expect "^clusterpolicy.kyverno.io/$p $4\$"; done
  w=""; for p in $3; do w="$w clusterpolicy/$p"; done
  step "$1w" "kubectl wait --for=condition=Ready$w --timeout=60s"
  rc_is -eq
  for p in $3; do expect "^clusterpolicy.kyverno.io/$p condition met\$"; done
}
# 가이드와 같은 명령(steps.json과 같은 문자열, $·따옴표가 많아 quoted heredoc으로 그대로 보관)
RJ="$(cat <<'C'
-o jsonpath='{range .status.autogen.rules[*]}{.name}{"  "}{.match.any[0].resources.kinds}{"\n"}{end}'
C
)"
rules() { echo "kubectl get clusterpolicy $1 $RJ"; }
status() { echo "kubectl get clusterpolicy $1 -o jsonpath='{.status.autogen}{\"\\n\"}'"; }
EVT="kubectl -n kca23 get events --field-selector reason=FailedCreate,involvedObject.kind=ReplicaSet"
EVM="$(cat <<'C'
kubectl -n kca23 get events --field-selector reason=FailedCreate,involvedObject.kind=ReplicaSet -o jsonpath='{.items[0].message}{"\n"}'
C
)"
PAT0="$(cat <<'C'
kubectl get clusterpolicy kca23-no-default-ns -o jsonpath='{.spec.rules[0].validate.pattern}{"\n"}'
C
)"
PAT1="$(cat <<'C'
kubectl get clusterpolicy kca23-no-default-ns -o jsonpath='{.status.autogen.rules[0].validate.pattern}{"\n"}'
C
)"
PATC="$(cat <<'C'
kubectl get clusterpolicy kca23-ann-dcj -o jsonpath='{.status.autogen.rules[1].validate.pattern}{"\n"}'
C
)"
KEYS="$(cat <<'C'
kubectl get clusterpolicy kca23-team -o jsonpath='{range .status.autogen.rules[*]}{.name}  {.validate.deny.conditions.any[0].key}{"\n"}{end}'
C
)"
R6='autogen-image-tag  ["apps/v1/DaemonSet","apps/v1/Deployment","batch/v1/Job","apps/v1/ReplicaSet","v1/ReplicationController","apps/v1/StatefulSet"]'
RCJ='autogen-cronjob-image-tag  ["batch/v1/CronJob"]'
RDP='autogen-image-tag  ["apps/v1/Deployment"]'
AW='Policies that match Pods apply to all Pods including those created and managed by controllers excluded from autogen'
# 반영 대기용 서버 dry-run(저장 안 함, 판정 아님)
DRY="kubectl apply --dry-run=server --request-timeout=10s"

# 0: 적용 전 기준선(정책 없음): 이후 단계와 같은 파일 02·08·07이 그대로 만들어짐
step 0a "kubectl apply -f 02-deploy-latest.yaml"
rc_is -eq; expect '^deployment.apps/web-latest created$'
step 0b "kubectl -n kca23 rollout status deploy/web-latest --timeout=180s"
rc_is -eq; expect 'successfully rolled out'
step 0c "kubectl -n kca23 get deploy web-latest"
rc_is -eq; expect '^web-latest +1/1 '
step 0d "kubectl apply -f 08-pod-latest.yaml"
rc_is -eq; expect '^pod/bare-latest created$'
step 0e "kubectl -n kca23 wait --for=condition=Ready pod/bare-latest --timeout=120s"
rc_is -eq; expect '^pod/bare-latest condition met$'
step 0f "kubectl apply -f 07-deploy-ns.yaml"
rc_is -eq; expect '^deployment.apps/web-ns created$'
step 0g "kubectl delete -f 02-deploy-latest.yaml -f 08-pod-latest.yaml -f 07-deploy-ns.yaml --cascade=foreground --wait=true"
rc_is -eq; expect '^deployment.apps "web-latest" deleted'; expect '^pod "bare-latest" deleted'; expect '^deployment.apps "web-ns" deleted'

# 1: 정책 적용 → 같은 08 Pod 거부(원래 규칙 image-tag)
papply 1 "-f 01-cpol-disallow-latest.yaml" kca23-disallow-latest created
settle 'Pod/kca23/bare-latest was blocked' "$DRY -f 08-pod-latest.yaml" || echo "WARN: 1단계 webhook 반영 대기 초과(판정 아님, 다음 step이 판정)"
step 1c "kubectl apply -f 08-pod-latest.yaml"
rc_deny; expect '^resource Pod/kca23/bare-latest was blocked due to the following policies'
expect_f "image-tag: 'validation error: latest 태그 금지. rule image-tag failed at path /spec/containers/0/image/'"; reject '^pod/bare-latest created'

# 2: 자동 규칙 이름·대상(기본 6종 + CronJob)
settle_eq "$R6
$RCJ" "$(rules kca23-disallow-latest)" || echo "WARN: 2단계 status.autogen 반영 대기 초과(판정 아님, 다음 step이 판정)"
step 2 "$(rules kca23-disallow-latest)"
rc_is -eq; same "$R6
$RCJ"

# 3: 기본값 → Deployment 생성 요청부터 거부(autogen-image-tag)
step 3 "kubectl apply -f 02-deploy-latest.yaml"
rc_deny; expect '^resource Deployment/kca23/web-latest was blocked due to the following policies'
expect_f "autogen-image-tag: 'validation error: latest 태그 금지. rule autogen-image-tag failed at path /spec/template/spec/containers/0/image/'"
reject '^deployment.apps/web-latest created'

# 4: 고정 태그 Deployment 허용
step 4 "kubectl apply -f 03-deploy-pinned.yaml"
rc_is -eq; expect '^deployment.apps/web-pinned created$'

# 5: 주석 none → status.autogen {} (Autogen 적용 전)
step 5a "kubectl apply -f 04-cpol-autogen-none.yaml"
rc_is -eq; expect '^clusterpolicy.kyverno.io/kca23-disallow-latest configured$'
settle_eq '{}' "$(status kca23-disallow-latest)" || echo "WARN: 5단계 status.autogen 반영 대기 초과(판정 아님, 다음 step이 판정)"
step 5b "$(status kca23-disallow-latest)"
rc_is -eq; same '{}'
# 6단계 전: webhook에서 자동 규칙이 빠질 때까지(Deployment 서버 dry-run이 통과)
settle '^deployment.apps/web-latest created \(server dry run\)$' "$DRY -f 02-deploy-latest.yaml" || echo "WARN: 6단계 webhook 반영 대기 초과(판정 아님, 다음 step이 판정)"

# 6: none → Deployment 생성, ReplicaSet의 Pod 생성 요청만 거부
step 6a "kubectl apply -f 02-deploy-latest.yaml"
rc_is -eq; expect '^deployment.apps/web-latest created$'
settle 'rule image-tag failed' "$EVM" || echo "WARN: 6단계 FailedCreate 이벤트 대기 초과(판정 아님, 다음 step이 판정)"
step 6b "$EVT"
rc_is -eq; expect 'FailedCreate +replicaset/web-latest-[a-z0-9]+ '
step 6c "$EVM"
rc_is -eq; expect '^resource Pod/kca23/web-latest-[a-z0-9]+-[a-z0-9]+ was blocked due to the following policies'
expect_f "image-tag: 'validation error: latest 태그 금지. rule image-tag failed at path /spec/containers/0/image/'"; reject 'autogen-'
# 추가(가이드 명령 밖): 거부 주체 = replicaset-controller
step 6s "kubectl -n kca23 get events --field-selector reason=FailedCreate,involvedObject.kind=ReplicaSet -o jsonpath='{.items[0].source.component}{\"\\n\"}'"
rc_is -eq; same 'replicaset-controller'

# 7: Pod 0개 준비
step 7 "kubectl -n kca23 get deploy web-latest"
rc_is -eq; expect '^web-latest +0/1 '

# 8: selector → 자동 규칙 0개
step 8a "kubectl apply -f 05-cpol-selector.yaml"
rc_is -eq; expect '^clusterpolicy.kyverno.io/kca23-selector created$'
settle_eq '{}' "$(status kca23-selector)" || echo "WARN: 8단계 status.autogen 반영 대기 초과(판정 아님, 다음 step이 판정)"
step 8b "$(status kca23-selector)"
rc_is -eq; same '{}'
step 8c "$(rules kca23-selector)"
rc_is -eq; same ''

# 9: metadata.namespace 패턴 → spec.template.metadata로 이동
step 9a "kubectl apply -f 06-cpol-namespace.yaml"
rc_is -eq; expect '^clusterpolicy.kyverno.io/kca23-no-default-ns created$'
step 9b "$PAT0"
rc_is -eq; same '{"metadata":{"namespace":"!default"}}'
settle_eq '{"spec":{"template":{"metadata":{"namespace":"!default"}}}}' "$PAT1" || echo "WARN: 9단계 status.autogen 반영 대기 초과(판정 아님, 다음 step이 판정)"
step 9c "$PAT1"
rc_is -eq; same '{"spec":{"template":{"metadata":{"namespace":"!default"}}}}'
settle 'Deployment/kca23/web-ns was blocked' "$DRY -f 07-deploy-ns.yaml" || echo "WARN: 10단계 webhook 반영 대기 초과(판정 아님, 다음 step이 판정)"

# 10: Pod 템플릿에 namespace 없음 → 거부
step 10 "kubectl apply -f 07-deploy-ns.yaml"
rc_deny; expect '^resource Deployment/kca23/web-ns was blocked due to the following policies'
expect_f "autogen-no-default: 'validation error: default Namespace 금지. rule autogen-no-default failed at path /spec/template/metadata/namespace/'"
reject '^deployment.apps/web-ns created'

# 11: 주석 값별 자동 규칙(Deployment,CronJob · CronJob), CronJob 규칙 패턴 경로
step 11a "kubectl delete clusterpolicy kca23-no-default-ns"
rc_is -eq; expect '^clusterpolicy.kyverno.io "kca23-no-default-ns" deleted'
papply 11 "-f 09-cpol-ann-dcj.yaml -f 10-cpol-ann-cj.yaml" "kca23-ann-dcj kca23-ann-cj" created
out="$pout"; expect_f "$AW"
settle_eq "$RDP
$RCJ" "$(rules kca23-ann-dcj)" || echo "WARN: 11단계 status.autogen 반영 대기 초과(판정 아님, 다음 step이 판정)"
step 11c "$(rules kca23-ann-dcj)"
rc_is -eq; same "$RDP
$RCJ"
settle_eq "$RCJ" "$(rules kca23-ann-cj)" || echo "WARN: 11단계 status.autogen 반영 대기 초과(판정 아님, 다음 step이 판정)"
step 11d "$(rules kca23-ann-cj)"
rc_is -eq; same "$RCJ"; reject '^autogen-image-tag'
step 11e "$PATC"
rc_is -eq; same '{"spec":{"jobTemplate":{"spec":{"template":{"spec":{"containers":[{"image":"!*:latest"}]}}}}}}'
step 11f "kubectl delete clusterpolicy kca23-ann-dcj kca23-ann-cj"
rc_is -eq; expect '^clusterpolicy.kyverno.io "kca23-ann-dcj" deleted'; expect '^clusterpolicy.kyverno.io "kca23-ann-cj" deleted'

# 12: 규칙 하나만 selector + 주석 Deployment → 정책 전체 자동 생성 생략, latest Deployment 통과
papply 12 "-f 11-cpol-sel2-ann.yaml" kca23-sel2 created
out="$pout"; expect_f "$AW"
settle_eq '{}' "$(status kca23-sel2)" || echo "WARN: 12단계 status.autogen 반영 대기 초과(판정 아님, 다음 step이 판정)"
step 12c "$(status kca23-sel2)"
rc_is -eq; same '{}'
step 12d "$(rules kca23-sel2)"
rc_is -eq; same ''
# 11단계 정책 삭제가 webhook에 반영될 때까지(판정 아님)
settle '^deployment.apps/web-sel created \(server dry run\)$' "$DRY -f 12-deploy-web-sel.yaml" || echo "WARN: 12단계 webhook 반영 대기 초과(판정 아님, 다음 step이 판정)"
step 12e "kubectl apply --dry-run=server -f 12-deploy-web-sel.yaml"
rc_is -eq; same 'deployment.apps/web-sel created (server dry run)'

# 13: deny 변수 request.object.metadata → 템플릿 metadata
papply 13 "-f 13-cpol-team-deny.yaml" kca23-team created
K13="autogen-team-label  {{ request.object.spec.template.metadata.labels.team || '' }}
autogen-cronjob-team-label  {{ request.object.spec.jobTemplate.spec.template.metadata.labels.team || '' }}"
settle_eq "$K13" "$KEYS" || echo "WARN: 13단계 status.autogen 반영 대기 초과(판정 아님, 다음 step이 판정)"
step 13c "$KEYS"
rc_is -eq; same "$K13"
settle 'CronJob/kca23/cj-top was blocked' "$DRY -f 14-team-workloads.yaml" || echo "WARN: 13단계 webhook 반영 대기 초과(판정 아님, 다음 step이 판정)"
step 13d "kubectl apply --dry-run=server -f 14-team-workloads.yaml"
rc_deny
expect '^deployment.apps/d-tpl created \(server dry run\)$'; reject 'Deployment/kca23/d-tpl was blocked'
expect '^resource Deployment/kca23/d-top was blocked due to the following policies'; expect '^  autogen-team-label: team label required$'; reject '^deployment.apps/d-top created'
expect '^resource CronJob/kca23/cj-top was blocked due to the following policies'; expect '^  autogen-cronjob-team-label: team label required$'; reject '^cronjob.batch/cj-top created'
# 저장 확인: 12·13단계 제출은 server dry run
step 13s "kubectl -n kca23 get deploy,cronjob -o name"
rc_is -eq; reject 'web-sel|d-top|d-tpl|cj-top'

# 실습형 문항 KCA-D5-009: 학습자 답안(KCA_Q009_FILE) 또는 풀이 파일 판정, 문항 검증 명령 3개(문항 원문 그대로)
SOL="${KCA_Q009_FILE:-$LAB_DIR/../../exams/items/KCA-D5-009.solution.yaml}"
Q1="kubectl wait --for=condition=Ready clusterpolicy/kca23-deploy-only --timeout=60s"
Q2="$(rules kca23-deploy-only)"
Q3="$(cat <<'Q'
kubectl get clusterpolicy kca23-deploy-only -o jsonpath='{.spec.rules[0].validate.failureAction} {.spec.rules[0].match.any[0].resources.namespaces[0]} {.spec.rules[0].validate.pattern.spec.containers[0].image} {.spec.background} {.metadata.labels.lecture\.kca/lab}{"\n"}'
Q
)"
q009() {  # q009 <단계> <파일>: 적용 → 검증 명령 3개
  step "$1" "kubectl apply -f \"$2\""
  rc_is -eq; expect '^clusterpolicy.kyverno.io/kca23-deploy-only (created|configured|unchanged)$'
  [ "$rc" -eq 0 ] || return 1
  step "$1a" "$Q1"
  rc_is -eq; same 'clusterpolicy.kyverno.io/kca23-deploy-only condition met'
  # status.autogen 반영 대기(판정 아님): 기대 한 줄이 나올 때까지
  settle "^autogen-image-tag  " "$Q2" || echo "WARN: $1 status.autogen 반영 대기 초과(판정 아님, 다음 step이 판정)"
  step "$1b" "$Q2"
  rc_is -eq
}
if [ -f "$SOL" ]; then
  if q009 Q009 "$SOL"; then
    same "$RDP"; reject '^autogen-cronjob'
    step Q009c "$Q3"
    rc_is -eq; same 'Enforce kca23 !*:latest false kca23'
  else
    ng "Q009 답안 적용 실패, 과제 판정 생략"
  fi
  # 음성(풀이 파일일 때만, 판정 기준 점검): 주석 Deployment → Deployment,CronJob 이면 autogen-cronjob 줄이 생겨 판정이 잡아야 함
  if [ -z "${KCA_Q009_FILE:-}" ]; then
    NEG="$(mktemp "${TMPDIR:-/tmp}/kca23-q009-XXXXXX")" || NEG=""
    if [ -n "$NEG" ] && sed -E 's/^( +pod-policies\.kyverno\.io\/autogen-controllers:) Deployment$/\1 Deployment,CronJob/' "$SOL" > "$NEG" && grep -q 'autogen-controllers: Deployment,CronJob$' "$NEG"; then
      step Q009n "kubectl apply -f \"\$NEG\""
      rc_is -eq
      settle '^autogen-cronjob-image-tag' "$Q2" || echo "WARN: Q009n status.autogen 반영 대기 초과(판정 아님, 다음 step이 판정)"
      step Q009nb "$Q2"
      rc_is -eq; expect '^autogen-cronjob-image-tag  \["batch/v1/CronJob"\]$'
      [ "$out" != "$RDP" ] && ok "음성 사본은 정답 상태와 다름" || ng "음성 사본이 정답 상태와 같음"
      step Q009nr "kubectl apply -f \"\$SOL\""
      rc_is -eq
    else
      ng "Q009n 음성 사본을 만들 수 없음(풀이 구조 확인)"
    fi
    [ -n "$NEG" ] && rm -f "${NEG:?}"
  fi
elif [ -n "${KCA_Q009_FILE:-}" ]; then
  ng "KCA_Q009_FILE 없음: $KCA_Q009_FILE"
else
  echo; echo "SKIP: 문항 풀이 파일 없음(학습자 패키지), KCA-D5-009 판정 생략"
fi
echo; echo "RESULT pass=$pass fail=$fail"
echo "실습 리소스는 남겨 둠. 초기화: ./reset.sh"
[ "$fail" -eq 0 ]
