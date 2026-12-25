#!/usr/bin/env bash
# usage: ./verify.sh
# 실습 리소스를 초기화(reset: 실습·과제 정책·생성된 VAP 삭제, Namespace kca25·kca25-other 처음 상태)한 뒤 가이드 전 단계(0~18)·과제를 자동 실행하고 단계별 PASS/FAIL 판정
# 과제 KCA-D5-128: KCA_Q128_FILE=<내 답안 YAML> ./verify.sh (없으면 exams 풀이, 학습자 패키지에는 없음 → SKIP)
# 모든 Deployment 제출은 서버 dry-run(저장 안 함). 반영 대기(settle)는 판정 아님, 초과 시 WARN
set -uo pipefail
. "$(dirname "$0")/lib.sh"
mode_init "${1:-}"
( require_owned_cluster ) || exit 1
ensure_kubeconfig
owned || { echo "STOP: $(owner_hint)"; exit 1; }
export KUBECONFIG="${KCFG}"
[ "$(kubectl config current-context)" = "${CTX}" ] || { echo "STOP: 전용 kubeconfig context 불일치"; exit 1; }
# 답안 경로: 호출 위치 기준 → 실습 폴더 기준 순으로 찾아 절대 경로로 고정
case "${KCA_Q128_FILE:-}" in
  ''|/*) ;;
  *) if [ -f "${KCA_Q128_FILE}" ]; then KCA_Q128_FILE="${PWD}/${KCA_Q128_FILE}"; elif [ -f "${LAB_DIR}/${KCA_Q128_FILE}" ]; then KCA_Q128_FILE="${LAB_DIR}/${KCA_Q128_FILE}"; fi ;;
esac
if [ -n "${KCA_Q128_FILE:-}" ] && [ ! -f "${KCA_Q128_FILE}" ]; then echo "STOP: KCA_Q128_FILE 없음: ${KCA_Q128_FILE} (실습 판정 전 중단)"; exit 1; fi
# 답안 구조(reset 전): ClusterPolicy 문서 1개, 이름 kca25-cel → apply·delete 대상이 과제 정책으로 한정
if [ -n "${KCA_Q128_FILE:-}" ]; then
  qa="$(grep -E '^apiVersion:' "${KCA_Q128_FILE}" | tr -d ' "\r' | tr '\n' ' ')"
  qk="$(grep -E '^kind:' "${KCA_Q128_FILE}" | tr -d ' "\r' | tr '\n' ' ')"
  qn="$(grep -E '^  name:' "${KCA_Q128_FILE}" | tr -d ' "\r' | tr '\n' ' ')"
  [ "${qa}" = "apiVersion:kyverno.io/v1 " ] && [ "${qk}" = "kind:ClusterPolicy " ] \
    || { echo "STOP: 답안은 kyverno.io/v1 ClusterPolicy 문서 1개만(현재: ${qa:-apiVersion 없음}/${qk:-kind 없음})"; exit 1; }
  [ "${qn}" = "name:kca25-cel " ] || { echo "STOP: 답안 정책 이름은 kca25-cel(현재: ${qn:-없음})"; exit 1; }
fi
cd "${LAB_DIR}"
echo "초기화: 실습·과제 정책·생성된 VAP 삭제, Namespace kca25·kca25-other 처음 상태"
( lab_reset ) || { echo "STOP: reset 실패"; exit 1; }

pass=0; fail=0
ok()  { echo "PASS: $1"; pass=$((pass+1)); }
ng()  { echo "FAIL: $1"; fail=$((fail+1)); }
# kyverno.io deprecated 경고(stderr): 줄 전체면 삭제, 다른 출력 줄 끝에 붙으면 그 부분만 떼어 냄
dropw() { sed -E '/^Warning: kyverno\.io\/v[0-9a-z]+ [A-Za-z]+ is deprecated.*$/d; s/Warning: kyverno\.io\/v[0-9a-z]+ [A-Za-z]+ is deprecated.*$//' <<<"$1"; }
# step: 출력은 그대로 기록, 판정용 out에서는 deprecated 경고 제외, rc는 명령(마지막 명령) 종료 코드
step() { echo; echo "## $1"; echo "\$ $2"; out="$(eval "$2" 2>&1)"; rc=$?; echo "${out}"; out="$(dropw "${out}")"; }
# 판정은 here-string 입력(파이프 + pipefail에서 grep -q 조기 종료로 생기는 SIGPIPE 오판 방지)
expect() { grep -qE -- "$1" <<<"${out}" && ok "$1" || ng "$1"; }
reject() { grep -qE -- "$1" <<<"${out}" && ng "없어야 함: $1" || ok "없음: $1"; }
# expect_f: 고정 문자열(정규식 특수문자가 많은 문구)
expect_f() { grep -qF -- "$1" <<<"${out}" && ok "$1" || ng "$1"; }
rc_is()  { [ "${rc}" "$1" 0 ] && ok "exit ${rc}" || ng "exit ${rc}"; }
# rc_deny: 거부 단계는 kubectl 종료값 1만 통과(연결 오류도 1이므로 거부 여부는 같은 단계의 거부 문구 판정으로)
rc_deny() { [ "${rc}" -eq 1 ] && ok "exit 1(거부)" || ng "exit ${rc} (기대 1)"; }
# same "<기대>": 경고 줄을 뺀 출력 전체가 기대와 같음(줄 순서·개수 포함)
same() { [ "${out}" = "$1" ] && ok "출력 = $(tr '\n' '|' <<<"$1")" || ng "출력 = $(tr '\n' '|' <<<"$1") (실제: $(tr '\n' '|' <<<"${out}"))"; }
# settle <정규식> <명령>: 정책 변경이 webhook·VAP에 반영될 때까지 재시도(2초 간격 30회, 판정 아님, 초과 시 WARN), 최종 출력은 다음 step이 판정
settle() { for _ in $(seq 1 30); do o="$(eval "$2" 2>&1)"; o="$(dropw "${o}")"; grep -qE -- "$1" <<<"${o}" && return 0; sleep 2; done; echo "WARN: 반영 대기 시간 초과: $2"; return 1; }
# settle_eq <기대 전체 출력> <명령>: 경고 줄을 뺀 출력 전체가 기대와 같을 때까지
settle_eq() { for _ in $(seq 1 30); do o="$(eval "$2" 2>&1)"; [ "$(dropw "${o}")" = "$1" ] && return 0; sleep 2; done; echo "WARN: 반영 대기 시간 초과: $2"; return 1; }
# 가이드와 같은 명령(steps.json과 같은 문자열)
IMG=registry.k8s.io/pause:3.10
# cr <replicas> [Namespace] [이미지] [이름]: 서버 dry-run Deployment 생성(CREATE)
cr() { echo "kubectl -n ${2:-kca25} create deployment ${4:-big} --image=${3:-${IMG}} --replicas=$1 --dry-run=server -o name"; }
# pr <Deployment> <replicas>: 서버 dry-run 패치(UPDATE)
pr() { echo "kubectl -n kca25 patch deployment $1 --type=merge -p '{\"spec\":{\"replicas\":$2}}' --dry-run=server -o name"; }
# lb <Deployment> <라벨>: 서버 dry-run 라벨(UPDATE)
lb() { echo "kubectl -n kca25 label deployment $1 $2 --dry-run=server -o name"; }
# pw <단계> <파일> <정책>: apply(created) + wait Ready
pw() {
  step "$1a" "kubectl apply -f $2"
  rc_is -eq; expect "^clusterpolicy\\.kyverno\\.io/$3 created\$"
  step "$1b" "kubectl wait --for=condition=Ready clusterpolicy/$3 --timeout=60s"
  rc_is -eq; same "clusterpolicy.kyverno.io/$3 condition met"
}
# pc <단계> <파일> <정책>: apply(configured)
pc() { step "$1" "kubectl apply -f $2"; rc_is -eq; expect "^clusterpolicy\\.kyverno\\.io/$3 configured\$"; }
# pd <단계> <파일> <정책>: delete
pd() { step "$1" "kubectl delete -f $2"; rc_is -eq; expect "^clusterpolicy\\.kyverno\\.io \"$3\" deleted"; }
# Kyverno webhook 거부 머리글: deny <Namespace> <이름> <정책>
deny() { expect "^resource Deployment/$1/$2 was blocked due to the following policies"; expect "^$3:\$"; }
COLS="$(cat <<'C'
kubectl -n kca25 get deploy -o custom-columns='NAME:.metadata.name,REPLICAS:.spec.replicas,TEAM:.metadata.labels.team'
C
)"
COLS_OUT='NAME    REPLICAS   TEAM
plain   1          <none>
web     1          a'
STATUS="$(cat <<'C'
kubectl get clusterpolicy kca25-gen -o jsonpath='{.status.validatingadmissionpolicy}{"\n"}'
C
)"
VAPS="kubectl get validatingadmissionpolicy,validatingadmissionpolicybinding -l app.kubernetes.io/managed-by=kyverno -o name"
FLAG="$(cat <<'C'
kubectl -n kyverno get deploy kyverno-admission-controller -o jsonpath='{.spec.template.spec.containers[0].args}' | grep -o -- '--generateValidatingAdmissionPolicy=[a-z]*'
C
)"
BIND="$(cat <<'C'
kubectl get validatingadmissionpolicybinding cpol-kca25-gen-binding -o jsonpath='{.spec.policyName} {.spec.validationActions}{"\n"}'
C
)"
GONE="$(cat <<'C'
for i in $(seq 1 30); do kubectl get validatingadmissionpolicy cpol-kca25-gen >/dev/null 2>&1 || break; sleep 2; done; kubectl get validatingadmissionpolicy,validatingadmissionpolicybinding -l app.kubernetes.io/managed-by=kyverno -o name
C
)"
VAPDENY="ValidatingAdmissionPolicy 'cpol-kca25-gen' with binding 'cpol-kca25-gen-binding' denied request: replicas 6 > 5"
GEN_OFF_RE='\{"generated":false,"message":""\}|\{"generated":false,"message":"skip generating ValidatingAdmissionPolicy: validate\.cel\.generate is not set to true\."\}'
GEN_ON='{"generated":true,"message":""}'
VAP_LIST='validatingadmissionpolicy.admissionregistration.k8s.io/cpol-kca25-gen
validatingadmissionpolicybinding.admissionregistration.k8s.io/cpol-kca25-gen-binding'

# 0: 시작 상태(정책 없음): replicas 6 서버 dry-run 통과
step 0a "${COLS}"
rc_is -eq; same "${COLS_OUT}"
step 0b "kubectl get clusterpolicy"
rc_is -eq; same "No resources found"
step 0c "$(cr 6)"
rc_is -eq; same "deployment.apps/big"

# 1: message 없는 식 → failed expression: <식>
pw 1 10-cpol-cap-nomsg.yaml kca25-cap
settle 'failed expression' "$(cr 6)" || echo "WARN: 1단계 webhook 반영 대기 초과(판정 아님, 다음 step이 판정)"
step 1c "$(cr 6)"
rc_deny; deny kca25 big kca25-cap; expect_f "cap: 'failed expression: object.spec.replicas <= 4'"; reject '^deployment\.apps/big$'

# 2: 식 message가 validate.message보다 먼저
pc 2a 11-cpol-cap-msg.yaml kca25-cap
settle 'replicas는 4 이하' "$(cr 6)" || echo "WARN: 2단계 webhook 반영 대기 초과(판정 아님, 다음 step이 판정)"
step 2b "$(cr 6)"
rc_deny; deny kca25 big kca25-cap; expect '^  cap: replicas는 4 이하$'; reject 'rule message'; reject 'failed expression'

# 3: messageExpression이 message보다 먼저
pc 3a 12-cpol-cap-msgexpr.yaml kca25-cap
settle 'replicas 6 > 4' "$(cr 6)" || echo "WARN: 3단계 webhook 반영 대기 초과(판정 아님, 다음 step이 판정)"
step 3b "$(cr 6)"
rc_deny; deny kca25 big kca25-cap; expect '^  cap: replicas 6 > 4$'; reject 'replicas는 4 이하'

# 4: 두 식 모두 실패해도 첫 실패 하나만
step 4a "$(cr 6 kca25 nginx:latest lat)"
rc_deny; deny kca25 lat kca25-cap; expect '^  cap: replicas 6 > 4$'; reject 'latest 태그 금지'
step 4b "$(cr 2 kca25 nginx:latest lat)"
rc_deny; deny kca25 lat kca25-cap; expect '^  cap: latest 태그 금지$'
pd 4c 12-cpol-cap-msgexpr.yaml kca25-cap

# 5: has() 없이 없는 키 → 평가 오류 = 거부
pw 5 13-cpol-tier-nohas.yaml kca25-tier
settle 'no such key: tier' "$(pr plain 2)" || echo "WARN: 5단계 webhook 반영 대기 초과(판정 아님, 다음 step이 판정)"
step 5c "$(pr plain 2)"
rc_deny; expect '^Error from server: admission webhook "validate\.kyverno\.svc-fail" denied the request'; deny kca25 plain kca25-tier
expect_f 'resulted in error: no such key: tier'; reject '^deployment\.apps/plain$'
step 5d "$(lb plain tier=web)"
rc_is -eq; same "deployment.apps/plain"

# 6: has()로 키 확인 → tier 없는 plain 통과, tier=db만 거부 (5 ↔ 6)
pc 6a 14-cpol-tier.yaml kca25-tier
settle '^deployment\.apps/plain$' "$(pr plain 2)" || echo "WARN: 6단계 webhook 반영 대기 초과(판정 아님, 다음 step이 판정)"
step 6b "$(pr plain 2)"
rc_is -eq; same "deployment.apps/plain"
step 6c "$(lb plain tier=db)"
rc_deny; deny kca25 plain kca25-tier; expect '^  tier: tier db not allowed$'
pd 6d 14-cpol-tier.yaml kca25-tier

# 7: oldObject · request.operation (CREATE 건너뜀, UPDATE 감소만 거부)
pw 7 15-cpol-scale.yaml kca25-scale
settle 'scale down 1 -> 0' "$(pr web 0)" || echo "WARN: 7단계 webhook 반영 대기 초과(판정 아님, 다음 step이 판정)"
step 7c "$(cr 1)"
rc_is -eq; same "deployment.apps/big"
step 7d "$(pr web 0)"
rc_deny; deny kca25 web kca25-scale; expect '^  no-scale-down: scale down 1 -> 0$'
step 7e "$(pr web 3)"
rc_is -eq; same "deployment.apps/web"
pd 7f 15-cpol-scale.yaml kca25-scale

# 8: namespaceObject(Namespace 라벨) → 같은 제출 결과가 라벨에 따라 바뀜
pw 8 16-cpol-frozen.yaml kca25-frozen
settle '^deployment\.apps/big$' "$(cr 1 kca25-other)" || echo "WARN: 8단계 webhook 반영 대기 초과(판정 아님, 다음 step이 판정)"
step 8c "$(cr 1 kca25-other)"
rc_is -eq; same "deployment.apps/big"
step 8d "kubectl label namespace kca25-other frozen=true"
rc_is -eq; same "namespace/kca25-other labeled"
settle 'is frozen' "$(cr 1 kca25-other)" || echo "WARN: 8단계 Namespace 라벨 반영 대기 초과(판정 아님, 다음 step이 판정)"
step 8e "$(cr 1 kca25-other)"
rc_deny; deny kca25-other big kca25-frozen; expect '^  frozen-ns: namespace kca25-other is frozen$'
step 8f "kubectl label namespace kca25-other frozen-"
rc_is -eq; same "namespace/kca25-other unlabeled"
pd 8g 16-cpol-frozen.yaml kca25-frozen

# 9: 뒤에 선언한 변수 참조 → 컴파일 오류 = replicas 1도 거부
pw 9 17-cpol-vars-bad.yaml kca25-vars
settle 'fails to compile' "$(cr 1)" || echo "WARN: 9단계 webhook 반영 대기 초과(판정 아님, 다음 step이 판정)"
step 9c "$(cr 1)"
rc_deny; deny kca25 big kca25-vars; expect 'composited variable \\?"limit\\?" fails to compile'; expect_f "undefined field 'base'"; reject '^deployment\.apps/big$'

# 10: 선언 순서 고침 → limit 3 (9 ↔ 10)
pc 10a 18-cpol-vars.yaml kca25-vars
settle '^deployment\.apps/big$' "$(cr 3)" || echo "WARN: 10단계 webhook 반영 대기 초과(판정 아님, 다음 step이 판정)"
step 10b "$(cr 3)"
rc_is -eq; same "deployment.apps/big"
step 10c "$(cr 4)"
rc_deny; deny kca25 big kca25-vars; expect '^  limit: replicas 4 > 3$'
pd 10d 18-cpol-vars.yaml kca25-vars

# 11: celPreconditions + pattern → 정책 생성 거부
step 11a "kubectl apply -f 19-cpol-pre-pattern.yaml"
rc_deny; expect '^Error from server: error when creating "19-cpol-pre-pattern\.yaml": admission webhook "validate-policy\.kyverno\.svc" denied the request'
expect_f 'celPrecondition can only be used with validate.cel'; reject 'kca25-pre created'
step 11b "kubectl get clusterpolicy kca25-pre"
rc_deny; expect_f 'clusterpolicies.kyverno.io "kca25-pre" not found'

# 12: celPreconditions + cel → plain skip, web만 검사 (11 ↔ 12)
pw 12 20-cpol-pre.yaml kca25-pre
settle 'team a replicas 3 > 2' "$(pr web 3)" || echo "WARN: 12단계 webhook 반영 대기 초과(판정 아님, 다음 step이 판정)"
step 12c "$(pr plain 3)"
rc_is -eq; same "deployment.apps/plain"
step 12d "$(pr web 3)"
rc_deny; deny kca25 web kca25-pre; expect '^  team-only: team a replicas 3 > 2$'
pd 12e 20-cpol-pre.yaml kca25-pre

# 13: paramRef에 parameterNotFoundAction 없음 → 정책 생성 거부
step 13a "kubectl apply -f 21-cm-limits.yaml"
rc_is -eq; same "configmap/kca25-limits created"
step 13b "kubectl apply -f 22-cpol-param-noaction.yaml"
rc_deny; expect '^Error from server: error when creating "22-cpol-param-noaction\.yaml": admission webhook "validate-policy\.kyverno\.svc" denied the request'
expect_f 'cel.paramRef.parameterNotFoundAction is required'; reject 'kca25-param created'

# 14: Deny → kca25는 파라미터로 검사, kca25-other(파라미터 없음)는 거부
pw 14 23-cpol-param-deny.yaml kca25-param
settle 'replicas 3 > 2 \(kca25-limits\)' "$(cr 3)" || echo "WARN: 14단계 webhook 반영 대기 초과(판정 아님, 다음 step이 판정)"
step 14c "$(cr 3)"
rc_deny; deny kca25 big kca25-param; expect '^  max-from-param: replicas 3 > 2 \(kca25-limits\)$'
step 14d "$(cr 2)"
rc_is -eq; same "deployment.apps/big"
step 14e "$(cr 3 kca25-other)"
rc_deny; deny kca25-other big kca25-param; expect_f 'error in parameterized resource: no params found'; reject '^deployment\.apps/big$'

# 15: Allow → kca25-other 통과, kca25는 그대로 검사 (14 ↔ 15)
pc 15a 24-cpol-param-allow.yaml kca25-param
settle '^deployment\.apps/big$' "$(cr 3 kca25-other)" || echo "WARN: 15단계 webhook 반영 대기 초과(판정 아님, 다음 step이 판정)"
step 15b "$(cr 3 kca25-other)"
rc_is -eq; same "deployment.apps/big"
step 15c "$(cr 3)"
rc_deny; deny kca25 big kca25-param; expect '^  max-from-param: replicas 3 > 2 \(kca25-limits\)$'
step 15d "kubectl delete -f 24-cpol-param-allow.yaml -f 21-cm-limits.yaml"
rc_is -eq; expect '^clusterpolicy\.kyverno\.io "kca25-param" deleted'; expect '^configmap "kca25-limits" deleted'

# 16: generate 없음 → VAP 없음, Kyverno webhook이 거부
step 16a "${FLAG}"
rc_is -eq; same "--generateValidatingAdmissionPolicy=true"
pw 16 25-cpol-gen-off.yaml kca25-gen
settle '"generated":false' "${STATUS}" || echo "WARN: 16단계 status 반영 대기 초과(판정 아님, 다음 step이 판정)"
# 실측(v1.19.2): 생략 메시지는 Ready 상태 갱신과 충돌하면 기록되지 않음(admission controller 로그 failed to update cluster policy status) → 빈 값도 통과
step 16c "${STATUS}"
rc_is -eq; expect "^(${GEN_OFF_RE})\$"
step 16d "${VAPS}"
rc_is -eq; same ""
settle 'replicas 6 > 5' "$(cr 6)" || echo "WARN: 16단계 webhook 반영 대기 초과(판정 아님, 다음 step이 판정)"
step 16e "$(cr 6)"
rc_deny; expect 'admission webhook "validate\.kyverno\.svc-fail" denied the request'; deny kca25 big kca25-gen; expect '^  max-five: replicas 6 > 5$'; reject 'ValidatingAdmissionPolicy'

# 17: generate: true → cpol-<정책명> VAP·바인딩, API 서버가 거부 (16 ↔ 17)
pc 17a 26-cpol-gen.yaml kca25-gen
settle_eq "${GEN_ON}" "${STATUS}" || echo "WARN: 17단계 status 반영 대기 초과(판정 아님, 다음 step이 판정)"
step 17b "sleep 5; ${STATUS}"
rc_is -eq; same "${GEN_ON}"
settle_eq "${VAP_LIST}" "${VAPS}" || echo "WARN: 17단계 VAP 생성 대기 초과(판정 아님, 다음 step이 판정)"
step 17c "${VAPS}"
rc_is -eq; same "${VAP_LIST}"; reject '/kca25-gen$'
step 17d "${BIND}"
rc_is -eq; same 'cpol-kca25-gen ["Deny"]'
settle 'ValidatingAdmissionPolicy' "$(cr 6)" || echo "WARN: 17단계 VAP 반영 대기 초과(판정 아님, 다음 step이 판정)"
step 17e "$(cr 6)"
rc_deny; expect_f "${VAPDENY}"; reject 'admission webhook'; reject '^deployment\.apps/big$'
# 추가(가이드 명령 밖): VAP 주인 = ClusterPolicy kca25-gen, 이름에 정책명 그대로가 아님
step 17s "kubectl get validatingadmissionpolicy cpol-kca25-gen -o jsonpath='{.metadata.ownerReferences[0].kind}/{.metadata.ownerReferences[0].name}{\"\\n\"}'"
rc_is -eq; same "ClusterPolicy/kca25-gen"
step 17t "kubectl get validatingadmissionpolicy kca25-gen --ignore-not-found -o name"
rc_is -eq; same ""

# 18: 정책 삭제 → VAP·바인딩도 삭제(ownerReferences), 같은 제출 통과
pd 18a 26-cpol-gen.yaml kca25-gen
step 18b "${GONE}"
rc_is -eq; same ""
settle '^deployment\.apps/big$' "$(cr 6)" || echo "WARN: 18단계 VAP 삭제 반영 대기 초과(판정 아님, 다음 step이 판정)"
step 18c "sleep 3; $(cr 6)"
rc_is -eq; same "deployment.apps/big"
# 저장 확인: 0~18단계 Deployment 제출은 모두 server dry run
step 18s "${COLS}"
rc_is -eq; same "${COLS_OUT}"

# 실습형 문항 KCA-D5-128: 학습자 답안(KCA_Q128_FILE) 또는 풀이 파일 판정, 처음 상태(reset)에서 시작
SOL="${KCA_Q128_FILE:-${LAB_DIR}/../../exams/items/KCA-D5-128.solution.yaml}"
# 문항 검증 명령 3개(문항 원문 그대로)
Q1="$(cat <<'Q'
kubectl wait clusterpolicy/kca25-cel --for=condition=Ready --timeout=60s >/dev/null && kubectl get clusterpolicy kca25-cel -o jsonpath='{.metadata.labels.lecture\.kca/lab} bg={.spec.background} rule={.spec.rules[0].name} action={.spec.rules[0].validate.failureAction} vars={.spec.rules[0].validate.cel.variables[*].name}{"\n"}'
Q
)"
Q2="$(cat <<'Q'
kubectl -n kca25 create deployment big --image=nginx:1.27 --replicas=5 --dry-run=server -o name 2>&1 | grep -o 'replicas 5 > 3'; kubectl -n kca25 create deployment small --image=nginx:1.27 --replicas=2 --dry-run=server -o name 2>&1; kubectl -n kca25-other create deployment big --image=nginx:1.27 --replicas=5 --dry-run=server -o name 2>&1
Q
)"
Q3="$(cat <<'Q'
kubectl -n kca25 label deployment web team=b --overwrite --dry-run=server 2>&1 | grep -o 'team a -> b'; kubectl -n kca25 patch deployment web --type=merge -p '{"spec":{"replicas":2}}' --dry-run=server -o name 2>&1; kubectl -n kca25 patch deployment plain --type=merge -p '{"spec":{"replicas":2}}' --dry-run=server -o name 2>&1
Q
)"
Q1_OUT='kca25 bg=false rule=replicas-team action=Enforce vars=newTeam oldTeam'
Q2_OUT='replicas 5 > 3
deployment.apps/small
deployment.apps/big'
Q3_OUT='team a -> b
deployment.apps/web
deployment.apps/plain'
# 반영 대기용(판정 아님): 정책 webhook이 replicas 5를 거부할 때까지
QDRY="kubectl -n kca25 create deployment big --image=nginx:1.27 --replicas=5 --dry-run=server -o name"
q128_start() {
  echo; echo "초기화: 과제 시작 상태(Namespace kca25·kca25-other, Deployment web·plain, 정책 없음)"
  ( lab_reset ) || { echo "STOP: 과제 전 reset 실패"; exit 1; }
}
q128_apply() {
  step "$1" "kubectl apply -f \"$2\""
  rc_is -eq; expect '^clusterpolicy\.kyverno\.io/kca25-cel (created|configured|unchanged)$'
  [ "${rc}" -eq 0 ] && { settle 'replicas 5 > 3' "${QDRY}" || echo "WARN: $1 webhook 반영 대기 초과(판정 아님, 다음 step이 판정)"; }
}
if [ -f "${SOL}" ]; then
  q128_start
  step Q128s "${COLS}"
  rc_is -eq; same "${COLS_OUT}"
  q128_apply Q128 "${SOL}"
  if [ "${rc}" -eq 0 ]; then
    step Q128a "${Q1}"
    rc_is -eq; same "${Q1_OUT}"
    step Q128b "${Q2}"
    rc_is -eq; same "${Q2_OUT}"
    step Q128c "${Q3}"
    rc_is -eq; same "${Q3_OUT}"
    # 추가(문항 명령 밖): 문항 명령은 grep·마지막 명령 종료값만 남으므로 거부 요청 2개의 종료값을 따로 확인
    step Q128d "${QDRY}"
    rc_deny; expect_f 'replicas 5 > 3'; reject '^deployment\.apps/big$'
    step Q128e "kubectl -n kca25 label deployment web team=b --overwrite --dry-run=server"
    rc_deny; expect_f 'team a -> b'; reject 'labeled'
  else
    ng "Q128 답안 적용 실패, 과제 판정 생략"
  fi
  step Q128z "kubectl delete -f \"\${SOL}\" --ignore-not-found"
  rc_is -eq
elif [ -n "${KCA_Q128_FILE:-}" ]; then
  ng "KCA_Q128_FILE 없음: ${KCA_Q128_FILE}"
else
  echo; echo "SKIP: 문항 풀이 파일 없음(학습자 패키지), KCA-D5-128 판정 생략"
fi
echo; echo "RESULT pass=${pass} fail=${fail}"
echo "실습 리소스는 남겨 둠. 초기화: ./reset.sh"
[ "${fail}" -eq 0 ]
