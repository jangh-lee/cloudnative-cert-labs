#!/usr/bin/env bash
# usage: ./verify.sh
# 실습 리소스를 초기화(reset: 실습 정책·예외 삭제, Namespace kca29·kca29-exceptions 빈 상태)한 뒤 가이드 전 단계(0~10)·과제를 자동 실행하고 단계별 PASS/FAIL 판정
# 과제 KCA-D6-017 답안: KCA_Q017_FILE → answer/kca29-exception.yaml → exams 풀이 순(학습자 패키지에 풀이 없음 → 답안이 없으면 SKIP)
# Pod·Deployment 제출은 7단계 tool-debug 한 개만 실제 생성, 나머지는 서버 dry-run. 반영 대기(settle)는 판정 아님, 초과 시 WARN
set -uo pipefail
. "$(dirname "$0")/lib.sh"
mode_init "${1:-}"
( require_owned_cluster ) || exit 1
ensure_kubeconfig
owned || { echo "STOP: $(owner_hint)"; exit 1; }
# 10단계·과제: Kyverno CLI v1.19.2 필요
( kyverno_check ) || { echo "STOP: Kyverno CLI v1.19.2 없음(10단계·과제 판정 불가)"; exit 1; }
kyverno_ver
export KUBECONFIG="${KCFG}"
[ "$(kubectl config current-context)" = "${CTX}" ] || { echo "STOP: 전용 kubeconfig context 불일치"; exit 1; }
SOLF="${LAB_DIR}/../../exams/items/KCA-D6-017.solution.yaml"
QSRC=""
# 답안 경로: 지정값은 호출 위치 기준 → 실습 폴더 기준 순으로 찾아 절대 경로로 고정
if [ -n "${KCA_Q017_FILE:-}" ]; then
  case "${KCA_Q017_FILE}" in
    /*) ;;
    *) if [ -f "${KCA_Q017_FILE}" ]; then KCA_Q017_FILE="${PWD}/${KCA_Q017_FILE}"; elif [ -f "${LAB_DIR}/${KCA_Q017_FILE}" ]; then KCA_Q017_FILE="${LAB_DIR}/${KCA_Q017_FILE}"; fi ;;
  esac
  [ -f "${KCA_Q017_FILE}" ] || { echo "STOP: KCA_Q017_FILE 없음: ${KCA_Q017_FILE} (실습 판정 전 중단)"; exit 1; }
  QSRC="지정 파일"
elif [ -f "${LAB_DIR}/answer/kca29-exception.yaml" ]; then
  KCA_Q017_FILE="${LAB_DIR}/answer/kca29-exception.yaml"; QSRC="answer/kca29-exception.yaml"
elif [ -f "${SOLF}" ]; then
  KCA_Q017_FILE="$(cd "$(dirname "${SOLF}")" && pwd)/$(basename "${SOLF}")"; QSRC="풀이"
fi
if [ -n "${QSRC}" ]; then
  grep -q '[^[:space:]]' "${KCA_Q017_FILE}" || { echo "STOP: 답안 파일이 비어 있음: $(tilde "${KCA_Q017_FILE}")"; exit 1; }
  export KCA_Q017_FILE
fi
cd "${LAB_DIR}" || { echo "STOP: 실습 폴더 이동 실패: ${LAB_DIR}"; exit 1; }
echo "초기화: 실습 정책·예외 삭제, Namespace kca29·kca29-exceptions 빈 상태"
( lab_reset ) || { echo "STOP: reset 실패"; exit 1; }
echo "kyverno ${kyv} ($(tilde "${KYVERNO}")), 과제 답안: ${QSRC:-없음}"

pass=0; fail=0
ok()  { echo "PASS: $1"; pass=$((pass+1)); }
ng()  { echo "FAIL: $1"; fail=$((fail+1)); }
# kyverno.io deprecated 경고(stderr): 줄 전체면 삭제, 다른 출력 줄 끝에 붙으면 그 부분만 떼어 냄
dropw() { sed -E '/^Warning: kyverno\.io\/v[0-9a-z]+ [A-Za-z]+ is deprecated.*$/d; s/Warning: kyverno\.io\/v[0-9a-z]+ [A-Za-z]+ is deprecated.*$//' <<<"$1"; }
# step: 출력은 그대로 기록, 판정용 out에서는 deprecated 경고 제외, rc는 명령(마지막 명령) 종료 코드
step() { echo; echo "## $1"; echo "\$ $2"; out="$(eval "$2" 2>&1)"; rc=$?; echo "${out}"; out="$(dropw "${out}")"; }
# 판정은 here-string 입력(파이프 + pipefail에서 grep -q 조기 종료로 생기는 SIGPIPE 오판 방지)
expect()   { grep -qE -- "$1" <<<"${out}" && ok "$1" || ng "$1"; }
reject()   { grep -qE -- "$1" <<<"${out}" && ng "없어야 함: $1" || ok "없음: $1"; }
expect_f() { grep -qF -- "$1" <<<"${out}" && ok "$1" || ng "$1"; }
reject_f() { grep -qF -- "$1" <<<"${out}" && ng "없어야 함: $1" || ok "없음: $1"; }
rc_is()  { [ "${rc}" "$1" 0 ] && ok "exit ${rc}" || ng "exit ${rc}"; }
# rc_deny: 거부 단계는 kubectl 종료값 1만 통과(연결 오류도 1이므로 거부 여부는 같은 단계의 거부 문구 판정으로)
rc_deny() { [ "${rc}" -eq 1 ] && ok "exit 1(거부)" || ng "exit ${rc} (기대 1)"; }
# same "<기대>": 경고 줄을 뺀 출력 전체가 기대와 같음(줄 순서·개수·줄 끝 공백 포함)
same() { [ "${out}" = "$1" ] && ok "출력 = $(tr '\n' '|' <<<"$1")" || ng "출력 = $(tr '\n' '|' <<<"$1") (실제: $(tr '\n' '|' <<<"${out}"))"; }
# settle <정규식> <명령>: 정책·예외 변경이 webhook에 반영될 때까지 재시도(2초 간격 30회, 판정 아님, 초과 시 WARN), 최종 출력은 다음 step이 판정
settle() { for _ in $(seq 1 30); do o="$(eval "$2" 2>&1)"; o="$(dropw "${o}")"; grep -qE -- "$1" <<<"${o}" && return 0; sleep 2; done; echo "WARN: 반영 대기 시간 초과: $2"; return 1; }
# settle_eq <기대 전체 출력> <명령>: 경고 줄을 뺀 출력 전체가 기대와 같을 때까지
settle_eq() { for _ in $(seq 1 30); do o="$(eval "$2" 2>&1)"; [ "$(dropw "${o}")" = "$1" ] && return 0; sleep 2; done; echo "WARN: 반영 대기 시간 초과: $2"; return 1; }

# 가이드와 같은 명령(steps.json과 같은 문자열)
dry() { echo "kubectl apply --dry-run=server -f $1"; }
FLAGS="$(cat <<'C'
kubectl -n kyverno get deploy kyverno-admission-controller -o jsonpath='{range .spec.template.spec.containers[?(@.name=="kyverno")].args[*]}{@}{"\n"}{end}' | grep -iE 'exception'
C
)"
GEN="$(cat <<'C'
kubectl get clusterpolicy kca29-no-privileged -o jsonpath='gen={.metadata.generation} autogen=[{.status.autogen.rules[*].name}]{"\n"}'
C
)"
PELIST="kubectl get policyexceptions -A -o custom-columns=NAMESPACE:.metadata.namespace,NAME:.metadata.name"
REP="$(cat <<'C'
for i in $(seq 1 60); do kubectl -n kca29 get polr -o jsonpath='{range .items[?(@.scope.name=="tool-debug")].results[*]}{.result}{"\n"}{end}' | grep -qx skip && break; sleep 2; done; kubectl -n kca29 get polr -o jsonpath='{range .items[?(@.scope.name=="tool-debug")].results[*]}{.policy} {.rule} {.result}{"\n"}exceptions={.properties.exceptions}{"\n"}message={.message}{"\n"}{end}'
C
)"
SUM="$(cat <<'C'
kubectl -n kca29 get polr -o jsonpath='{range .items[*]}{.scope.kind}/{.scope.name} pass={.summary.pass} fail={.summary.fail} skip={.summary.skip}{"\n"}{end}'
C
)"
CLI1="$(cat <<'C'
out="$(kyverno apply 10-cpol-no-privileged.yaml -r 20-pod-tool-debug.yaml --exceptions 30-polex-wrong-ns.yaml 2>&1)"; rc=$?; printf '%s\n' "$out" | grep -E '^(Applying|policy |pass: )'; echo "rc=${rc}"
C
)"
CLI2="$(cat <<'C'
out="$(kyverno apply 10-cpol-no-privileged.yaml -r 20-pod-tool-debug.yaml -r 21-deploy-tool.yaml --exceptions 31-polex-tool.yaml 2>&1)"; rc=$?; printf '%s\n' "$out" | grep -E '^(Applying|policy |pass: )'; echo "rc=${rc}"
C
)"
# 요약 줄 끝 공백(kyverno apply 출력 그대로)
SP=' '
GEN1='gen=1 autogen=[autogen-no-privileged autogen-cronjob-no-privileged]'
GEN3='gen=3 autogen=[autogen-no-privileged autogen-cronjob-no-privileged]'
P_MSG="no-privileged: 'validation error: privileged 컨테이너 금지. rule no-privileged failed at path /spec/containers/0/securityContext/privileged/'"
D_MSG="autogen-no-privileged: 'validation error: privileged 컨테이너 금지. rule autogen-no-privileged failed at path /spec/template/spec/containers/0/securityContext/privileged/'"
HOSTNS='(Forbidden reason: host namespaces, field error list: [spec.hostNetwork is forbidden, forbidden values found: true])'
CAPS='(Forbidden reason: non-default capabilities, field error list: [spec.containers[0].securityContext.capabilities.add is forbidden, forbidden values found: [NET_ADMIN]])'
NSW='Warning: PolicyException resource namespace must match the defined namespace.'
# 거부 판정: deny_pod <파일> <Pod 이름>, deny_dep (21-deploy-tool.yaml)
deny_head() { expect_f "Error from server: error when creating \"$1\": admission webhook \"validate.kyverno.svc-fail\" denied the request"; expect_f "resource $2/kca29/$3 was blocked due to the following policies"; }
deny_pod() { rc_deny; deny_head "$1" Pod "$2"; expect_f "kca29-no-privileged:"; expect_f "${P_MSG}"; reject 'created \(server dry run\)'; }
deny_dep() { rc_deny; deny_head 21-deploy-tool.yaml Deployment tool; expect_f "${D_MSG}"; reject_f "  no-privileged:"; reject 'created \(server dry run\)'; }
pass_dry() { rc_is -eq; same "$1 created (server dry run)"; }
# 정책 적용 + Ready
pw() {
  step "$1a" "kubectl apply -f $2"
  rc_is -eq; same "clusterpolicy.kyverno.io/$3 created"
  step "$1b" "kubectl wait --for=condition=Ready clusterpolicy/$3 --timeout=60s"
  rc_is -eq; same "clusterpolicy.kyverno.io/$3 condition met"
}
# 예외 적용: pe <단계> <파일> <이름> <created|configured>
pe() { step "$1" "kubectl apply -f $2"; rc_is -eq; same "policyexception.kyverno.io/$3 $4"; }

# 0: 플래그·values·Namespace·예외 없음
step 0a "${FLAGS}"
rc_is -eq; same "--enablePolicyException=true
--exceptionNamespace=kca29-exceptions"
step 0b "helm get values kyverno -n kyverno"
rc_is -eq; same "USER-SUPPLIED VALUES:
features:
  policyExceptions:
    enabled: true
    namespace: kca29-exceptions"
step 0c "kubectl get namespace -l lecture.kca/lab=kca29 -o name"
rc_is -eq; same "namespace/kca29
namespace/kca29-exceptions"
step 0d "kubectl get policyexceptions -A"
rc_is -eq; same "No resources found"

# 1: 정책 → Pod(no-privileged)·Deployment(autogen-no-privileged) 거부
pw 1 10-cpol-no-privileged.yaml kca29-no-privileged
settle_eq "${GEN1}" "${GEN}" || echo "WARN: 1단계 autogen status 대기 초과(판정 아님, 다음 step이 판정)"
step 1c "${GEN}"
rc_is -eq; same "${GEN1}"
settle 'was blocked' "$(dry 20-pod-tool-debug.yaml)" || echo "WARN: 1단계 webhook 반영 대기 초과(판정 아님, 다음 step이 판정)"
step 1d "$(dry 20-pod-tool-debug.yaml)"
deny_pod 20-pod-tool-debug.yaml tool-debug
step 1e "$(dry 21-deploy-tool.yaml)"
deny_dep

# 2: exclude(names) → 세대 +1, autogen 없음, Pod·Deployment 통과 → 원래 정책
step 2a "kubectl apply -f 11-cpol-no-privileged-exclude.yaml"
rc_is -eq; expect '^clusterpolicy\.kyverno\.io/kca29-no-privileged configured$'
settle_eq "gen=2 autogen=[]" "${GEN}" || echo "WARN: 2단계 autogen status 대기 초과(판정 아님, 다음 step이 판정)"
step 2b "${GEN}"
rc_is -eq; same "gen=2 autogen=[]"
settle '^deployment\.apps/tool created' "$(dry 21-deploy-tool.yaml)" || echo "WARN: 2단계 webhook 반영 대기 초과(판정 아님, 다음 step이 판정)"
step 2c "$(dry 20-pod-tool-debug.yaml)"
pass_dry pod/tool-debug
step 2d "$(dry 21-deploy-tool.yaml)"
pass_dry deployment.apps/tool
step 2e "kubectl apply -f 10-cpol-no-privileged.yaml"
rc_is -eq; expect '^clusterpolicy\.kyverno\.io/kca29-no-privileged configured$'
settle_eq "${GEN3}" "${GEN}" || echo "WARN: 2단계 autogen status 대기 초과(판정 아님, 다음 step이 판정)"
step 2f "${GEN}"
rc_is -eq; same "${GEN3}"

# 3: exceptionNamespace 밖(kca29) 예외 → 경고와 함께 생성, 적용 안 됨
step 3a "kubectl apply -f 30-polex-wrong-ns.yaml"
rc_is -eq; expect '^policyexception\.kyverno\.io/tool-wrong-ns created$'; expect_f "${NSW}"
step 3b "${PELIST}"
rc_is -eq; same "NAMESPACE   NAME
kca29       tool-wrong-ns"
settle 'was blocked' "$(dry 20-pod-tool-debug.yaml)" || echo "WARN: 3단계 정책 반영 대기 초과(판정 아님, 다음 step이 판정)"
# 예외가 색인되지 않음을 확인하려고 반영 시간(최대 10초)을 둔 뒤 제출
sleep 10
step 3c "$(dry 20-pod-tool-debug.yaml)"
deny_pod 20-pod-tool-debug.yaml tool-debug
step 3d "kubectl delete -f 30-polex-wrong-ns.yaml"
rc_is -eq; same 'policyexception.kyverno.io "tool-wrong-ns" deleted from kca29 namespace'

# 4: kca29-exceptions 예외(ruleNames no-privileged) → Pod 통과, Deployment autogen 거부 (3 ↔ 4)
pe 4a 31-polex-tool.yaml tool-privileged created
reject_f "must match the defined namespace"
settle '^pod/tool-debug created' "$(dry 20-pod-tool-debug.yaml)" || echo "WARN: 4단계 예외 반영 대기 초과(판정 아님, 다음 step이 판정)"
step 4b "$(dry 20-pod-tool-debug.yaml)"
pass_dry pod/tool-debug
step 4c "$(dry 21-deploy-tool.yaml)"
deny_dep

# 5: ruleNames + autogen-no-privileged → Deployment 통과, 정책 세대 그대로 (4 ↔ 5)
pe 5a 32-polex-tool-autogen.yaml tool-privileged configured
settle '^deployment\.apps/tool created' "$(dry 21-deploy-tool.yaml)" || echo "WARN: 5단계 예외 반영 대기 초과(판정 아님, 다음 step이 판정)"
step 5b "$(dry 21-deploy-tool.yaml)"
pass_dry deployment.apps/tool
step 5c "${GEN}"
rc_is -eq; same "${GEN3}"

# 6: conditions(purpose 라벨) → debug 통과, 라벨 없음(변수 치환 실패 → 예외 건너뜀)·batch 거부
step 6a "kubectl delete -f 32-polex-tool-autogen.yaml"
rc_is -eq; same 'policyexception.kyverno.io "tool-privileged" deleted from kca29-exceptions namespace'
pe 6b 33-polex-purpose.yaml tool-purpose created
settle 'was blocked' "$(dry 22-pod-tool-scan.yaml)" || echo "WARN: 6단계 예외 삭제 반영 대기 초과(판정 아님, 다음 step이 판정)"
settle '^pod/tool-debug created' "$(dry 20-pod-tool-debug.yaml)" || echo "WARN: 6단계 예외 반영 대기 초과(판정 아님, 다음 step이 판정)"
step 6c "$(dry 20-pod-tool-debug.yaml)"
pass_dry pod/tool-debug
step 6d "$(dry 22-pod-tool-scan.yaml)"
deny_pod 22-pod-tool-scan.yaml tool-scan; reject_f 'variable substitution failed'
step 6e "$(dry 23-pod-tool-batch.yaml)"
deny_pod 23-pod-tool-batch.yaml tool-batch

# 7: 실제 Pod 생성 → 리포트 skip·exceptions 속성
step 7a "kubectl apply -f 20-pod-tool-debug.yaml"
rc_is -eq; same "pod/tool-debug created"
step 7b "${REP}"
rc_is -eq; same "kca29-no-privileged no-privileged skip
exceptions=tool-purpose
message=rule is skipped due to policy exceptionskca29-exceptions/tool-purpose"
step 7c "${SUM}"
rc_is -eq; same "Pod/tool-debug pass=0 fail=0 skip=1"

# 8: podSecurity baseline → hostNetwork 거부
pw 8 12-cpol-psa-baseline.yaml kca29-psa-baseline
settle 'was blocked' "$(dry 24-pod-net-tool.yaml)" || echo "WARN: 8단계 webhook 반영 대기 초과(판정 아님, 다음 step이 판정)"
step 8c "$(dry 24-pod-net-tool.yaml)"
rc_deny; deny_head 24-pod-net-tool.yaml Pod net-tool; expect_f "kca29-psa-baseline:"; expect_f "${HOSTNS}"; reject 'created \(server dry run\)'

# 9: podSecurity 제어 예외(Host Namespaces) → net-tool 통과, NET_ADMIN은 capabilities만 남아 거부 (8 ↔ 9)
pe 9a 40-polex-psa.yaml net-tool-hostns created
settle '^pod/net-tool created' "$(dry 24-pod-net-tool.yaml)" || echo "WARN: 9단계 예외 반영 대기 초과(판정 아님, 다음 step이 판정)"
step 9b "$(dry 24-pod-net-tool.yaml)"
pass_dry pod/net-tool
step 9c "$(dry 25-pod-net-tool-admin.yaml)"
rc_deny; deny_head 25-pod-net-tool-admin.yaml Pod net-tool-admin; expect_f "${CAPS}"; reject_f "host namespaces"
# 남은 위반은 capabilities 하나만(Forbidden reason 1개)
nfr="$(grep -o 'Forbidden reason' <<<"${out}" | wc -l | tr -d ' ')"; [ "${nfr}" = 1 ] && ok "Forbidden reason 1개" || ng "Forbidden reason ${nfr}개 (기대 1)"

# 10: Kyverno CLI --exceptions (Namespace 제한 없음)
step 10a "${CLI1}"
rc_is -eq; same "Applying 3 policy rule(s) to 1 resource(s) with 1 exception(s)...
pass: 0, fail: 0, warn: 0, error: 0, skip: 1${SP}
rc=0"
step 10b "${CLI2}"
rc_is -eq; same "Applying 3 policy rule(s) to 2 resource(s) with 1 exception(s)...
policy kca29-no-privileged -> resource kca29/Deployment/tool failed:
pass: 0, fail: 1, warn: 0, error: 0, skip: 1${SP}
rc=1"

# 실습형 문항 KCA-D6-017: 문항 검증 명령 2개(문항 원문 그대로), 클러스터 없음(Kyverno CLI)
IFS= read -r -d '' Q1 <<'QCMD' || true
d="$(mktemp -d)"; f="${KCA_Q017_FILE:-answer/kca29-exception.yaml}"
cat > "$d/policy.yaml" <<'Y'
apiVersion: kyverno.io/v1
kind: ClusterPolicy
metadata:
  name: kca29-no-host-ns
spec:
  background: true
  rules:
    - name: host-ns
      match:
        any:
          - resources:
              kinds: [Pod]
      validate:
        failureAction: Enforce
        message: "host namespaces are not allowed"
        pattern:
          spec:
            =(hostPID): "false"
            =(hostIPC): "false"
            =(hostNetwork): "false"
    - name: require-team
      match:
        any:
          - resources:
              kinds: [Pod]
      validate:
        failureAction: Enforce
        message: "label team is required"
        pattern:
          metadata:
            labels:
              team: "?*"
Y
cat > "$d/res.yaml" <<'Y'
apiVersion: apps/v1
kind: Deployment
metadata: {name: debug-tool, namespace: ops, labels: {team: sre}}
spec:
  replicas: 1
  selector: {matchLabels: {app: debug-tool}}
  template:
    metadata: {labels: {app: debug-tool, team: sre}}
    spec: {hostPID: true, containers: [{name: c, image: busybox:1.36}]}
---
apiVersion: v1
kind: Pod
metadata: {name: debug-tool-6c9d8f7b5-q7w2m, namespace: ops, labels: {app: debug-tool, team: sre}}
spec: {hostPID: true, containers: [{name: c, image: busybox:1.36}]}
---
apiVersion: v1
kind: Pod
metadata: {name: debug-tool-dev, namespace: ops, labels: {team: dev}}
spec: {hostPID: true, containers: [{name: c, image: busybox:1.36}]}
---
apiVersion: v1
kind: Pod
metadata: {name: debug-tool, namespace: default, labels: {team: sre}}
spec: {hostPID: true, containers: [{name: c, image: busybox:1.36}]}
---
apiVersion: batch/v1
kind: CronJob
metadata: {name: debug-tool-nightly, namespace: ops, labels: {team: sre}}
spec:
  schedule: "0 3 * * *"
  jobTemplate:
    spec:
      template:
        metadata: {labels: {team: sre}}
        spec: {hostPID: true, restartPolicy: Never, containers: [{name: c, image: busybox:1.36}]}
Y
out="$(kyverno apply "$d/policy.yaml" -r "$d/res.yaml" --exceptions "$f" 2>/dev/null)"; rc=$?; printf '%s\n' "$out" | grep -E '^(policy .* -> resource .* failed:|pass: )'; echo "rc=${rc}"; rm -rf "${d:?}"
QCMD
Q1="${Q1%$'\n'}"
IFS= read -r -d '' Q2 <<'QCMD' || true
f="${KCA_Q017_FILE:-answer/kca29-exception.yaml}"; kyverno jp query -c -i "$f" '{api: apiVersion, kind: kind, ns: metadata.namespace, pol: spec.exceptions[].policyName, rules: sort(spec.exceptions[].ruleNames[])}' 2>/dev/null | tail -n 1
QCMD
Q2="${Q2%$'\n'}"
X1="policy kca29-no-host-ns -> resource ops/Pod/debug-tool-dev failed:
policy kca29-no-host-ns -> resource default/Pod/debug-tool failed:
policy kca29-no-host-ns -> resource ops/CronJob/debug-tool-nightly failed:
pass: 5, fail: 3, warn: 0, error: 0, skip: 2${SP}
rc=1"
X2='{"api":"kyverno.io/v2","kind":"PolicyException","ns":"kca29-exceptions","pol":["kca29-no-host-ns"],"rules":["autogen-host-ns","host-ns"]}'
# rcl N: 출력의 rc= 줄이 정확히 하나, 그 줄이 rc=N
rcl() { r="$(grep -E '^rc=' <<<"${out}")"; [ "${r}" = "rc=$1" ] && ok "kyverno 종료 코드 $1" || ng "kyverno 종료 코드 $(tr '\n' ' ' <<<"${r:-없음}")(기대 rc=$1)"; }
# differ <정답 상태>: 음성 사본 출력이 정답 상태와 다름
differ() { [ "${out}" != "$1" ] && ok "음성 사본은 정답 상태와 다름" || ng "음성 사본이 정답 상태와 같음"; }
if [ -n "${QSRC}" ]; then
  echo; echo "과제 답안: ${QSRC} ($(tilde "${KCA_Q017_FILE}"))"
  step Q017a "${Q1}"
  rc_is -eq; same "${X1}"; rcl 1
  step Q017b "${Q2}"
  rc_is -eq; same "${X2}"
else
  echo; echo "SKIP: 과제 답안 없음(answer/kca29-exception.yaml 또는 KCA_Q017_FILE), KCA-D6-017 판정 생략"
fi
echo; echo "RESULT pass=${pass} fail=${fail}"
echo "실습 리소스는 남겨 둠. 초기화: ./reset.sh"
[ "${fail}" -eq 0 ]
