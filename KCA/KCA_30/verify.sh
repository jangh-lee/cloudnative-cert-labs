#!/usr/bin/env bash
# usage: ./verify.sh
# 실습 리소스 초기화(reset: 실습 정책·Pod·Namespace 삭제, Kyverno values chart 기본값) 뒤 가이드 전 단계(0~12)·과제를 자동 실행하고 단계별 PASS/FAIL 판정
# 과제 KCA-D6-027: KCA_Q027_FILE=<내 values YAML> ./verify.sh, 없으면 answer/kca30-values.yaml → exams 풀이 순, 셋 다 없으면 SKIP(학습자 패키지)
#   오프라인: KCA_Q027_CHART=<chart 경로>. 과제는 helm template만(클러스터 미변경)
# 반영 대기(settle·scrape.sh 정규식)는 판정 아님, 초과 시 WARN, 최종 판정은 다음 step
set -uo pipefail
. "$(dirname "$0")/lib.sh"
mode_init "${1:-}"
( require_owned_cluster ) || exit 1
ensure_kubeconfig
owned || { echo "STOP: $(owner_hint)"; exit 1; }
export KUBECONFIG="${KCFG}"
[ "$(kubectl config current-context)" = "${CTX}" ] || { echo "STOP: 전용 kubeconfig context 불일치"; exit 1; }
# 답안 경로: 호출 위치 기준 → 실습 폴더 기준 순으로 찾아 절대 경로로 고정
case "${KCA_Q027_FILE:-}" in
  ''|/*) ;;
  *) if [ -f "${KCA_Q027_FILE}" ]; then KCA_Q027_FILE="${PWD}/${KCA_Q027_FILE}"; elif [ -f "${LAB_DIR}/${KCA_Q027_FILE}" ]; then KCA_Q027_FILE="${LAB_DIR}/${KCA_Q027_FILE}"; fi ;;
esac
if [ -n "${KCA_Q027_FILE:-}" ] && [ ! -f "${KCA_Q027_FILE}" ]; then echo "STOP: KCA_Q027_FILE 없음: ${KCA_Q027_FILE} (실습 판정 전 중단)"; exit 1; fi
case "${KCA_Q027_CHART:-}" in ''|/*) ;; *) [ -e "${KCA_Q027_CHART}" ] && KCA_Q027_CHART="${PWD}/${KCA_Q027_CHART}" ;; esac
SOLF="${LAB_DIR}/../../exams/items/KCA-D6-027.solution.yaml"
QSRC=""
if [ -n "${KCA_Q027_FILE:-}" ]; then QSRC=learner
elif [ -f "${LAB_DIR}/answer/kca30-values.yaml" ]; then KCA_Q027_FILE="${LAB_DIR}/answer/kca30-values.yaml"; QSRC=learner
elif [ -f "${SOLF}" ]; then KCA_Q027_FILE="$(cd "${SOLF%/*}" && pwd)/${SOLF##*/}"; QSRC=solution
fi
cd "${LAB_DIR}"
echo "초기화: 실습 정책·Pod·Namespace 삭제, Kyverno values 전체 chart 기본값(사용자 values가 있으면 helm upgrade --reset-values·admission 재시작), 빈 Namespace kca30·kca30-skip"
( lab_reset ) || { echo "STOP: reset 실패"; exit 1; }

pass=0; fail=0
ok()  { echo "PASS: $1"; pass=$((pass+1)); }
ng()  { echo "FAIL: $1"; fail=$((fail+1)); }
# kyverno.io deprecated 경고(stderr): 줄 전체면 삭제, 다른 출력 줄 끝에 붙으면 그 부분만 떼어 냄
dropw() { sed -E '/^Warning: kyverno\.io\/v[0-9a-z]+ [A-Za-z]+ is deprecated.*$/d; s/Warning: kyverno\.io\/v[0-9a-z]+ [A-Za-z]+ is deprecated.*$//' <<<"$1"; }
# step: 출력은 그대로 기록, 판정용 out에서는 deprecated 경고 제외, rc는 명령(파이프는 마지막 명령) 종료 코드
step() { echo; echo "## $1"; echo "\$ $2"; out="$(eval "$2" 2>&1)"; rc=$?; echo "${out}"; out="$(dropw "${out}")"; }
# 판정은 here-string 입력(파이프 + pipefail에서 grep -q 조기 종료 SIGPIPE 오판 방지)
expect()   { grep -qE -- "$1" <<<"${out}" && ok "$1" || ng "$1"; }
reject()   { grep -qE -- "$1" <<<"${out}" && ng "없어야 함: $1" || ok "없음: $1"; }
expect_f() { grep -qF -- "$1" <<<"${out}" && ok "$1" || ng "$1"; }
rc_is()    { [ "${rc}" "$1" 0 ] && ok "exit ${rc}" || ng "exit ${rc}"; }
same()     { [ "${out}" = "$1" ] && ok "출력 = $(tr '\n' '|' <<<"$1")" || ng "출력 = $(tr '\n' '|' <<<"$1") (실제: $(tr '\n' '|' <<<"${out}"))"; }
# cnt <정규식> <n>: 일치 줄 수가 정확히 n(grep -c는 0줄일 때 rc 1이라 awk)
cnt()      { c="$(awk -v p="$1" '$0 ~ p {n++} END {print n+0}' <<<"${out}")"; [ "${c}" -eq "$2" ] && ok "$2줄: $1" || ng "$2줄 아님(${c}): $1"; }
# val <정규식> <n>: 일치 줄의 끝 값(카운터)이 n
val()      { v="$(awk -v p="$1" '$0 ~ p {print $NF}' <<<"${out}" | head -1)"; [ "${v}" = "$2" ] && ok "값 $2: $1" || ng "값 ${v:-없음}(기대 $2): $1"; }
# scrape.sh 대기 초과·받기 실패는 FAIL
noscrapewarn() { reject '^WARN: 60초'; reject '^ERROR: kyverno/'; }
# settle <정규식> <명령>: 2초 간격 30회(판정 아님, 초과 시 WARN)
settle() { for _ in $(seq 1 30); do o="$(eval "$2" 2>&1)"; o="$(dropw "${o}")"; grep -qE -- "$1" <<<"${o}" && return 0; sleep 2; done; echo "WARN: 반영 대기 시간 초과: $2"; return 1; }
# 정책 결과 줄(pick.sh 출력) 정규식: r <정책> <결과> [추가 라벨 정규식]
r() { echo "^kyverno_policy_results_total\\{policy_name=\"$1\".*rule_result=\"$2\"$3"; }

# 가이드와 같은 명령(KCA_30_steps.json과 같은 문자열, 생성 시 복사)
C0_0="$(cat <<'C'
kubectl -n kyverno get svc -o custom-columns='NAME:.metadata.name,PORT:.spec.ports[0].port,TARGET:.spec.ports[0].targetPort' | grep -E '^NAME|-metrics '
C
)"
C0_1="$(cat <<'C'
kubectl -n kyverno get configmap kyverno-metrics -o jsonpath='{.data.namespaces}{"\n"}{.data.bucketBoundaries}{"\n"}'
C
)"
C0_2="$(cat <<'C'
kubectl -n kyverno get deploy kyverno-admission-controller -o jsonpath='{.spec.template.spec.containers[0].args}' | grep -oE -- '--(disableMetrics|otelConfig|metricsPort)=[a-z0-9]+'
C
)"
C1_0="$(cat <<'C'
kubectl apply -f 10-cpol-team.yaml
C
)"
C1_1="$(cat <<'C'
kubectl wait --for=condition=Ready clusterpolicy/kca30-team --timeout=60s
C
)"
C1_2="$(cat <<'C'
kubectl apply -f 20-pods-kca30.yaml
C
)"
C1_3="$(cat <<'C'
for i in $(seq 1 60); do [ "$(kubectl -n kca30 get polr -o jsonpath='{range .items[*]}{.scope.name}{"\n"}{end}' | grep -c .)" -ge 2 ] && break; sleep 2; done; kubectl -n kca30 get polr -o custom-columns='POD:.scope.name,PASS:.summary.pass,FAIL:.summary.fail' --sort-by=.scope.name
C
)"
C2_0="$(cat <<'C'
kubectl -n kyverno port-forward svc/kyverno-svc-metrics 18030:8000 >/dev/null 2>&1 & PF=$!
C
)"
C2_1="$(cat <<'C'
for i in $(seq 1 10); do curl -sf -o /dev/null localhost:18030/metrics && break; sleep 1; done; curl -s localhost:18030/metrics | grep -oE '^kyverno_(policy_results|admission_requests|policy_execution_duration_seconds)[a-z_]*' | sort -u
C
)"
C2_2="$(cat <<'C'
kill "$PF"
C
)"
C3_0="$(cat <<'C'
./scrape.sh kyverno-svc-metrics 'policy_name="kca30-team"' | ./pick.sh kyverno_policy_results_total policy_name policy_type policy_namespace rule_result rule_execution_cause resource_namespace
C
)"
C3_1="$(cat <<'C'
./scrape.sh kyverno-svc-metrics | ./pick.sh kyverno_admission_requests_total resource_kind resource_namespace resource_request_operation request_allowed request_webhook | grep kca30
C
)"
C4_0="$(cat <<'C'
kubectl -n kyverno get configmap kyverno-metrics -o jsonpath='{.data.metricsExposure}' | grep -oE '"kyverno_policy_(results_total|execution_duration_seconds)":\{[^}]*\}'
C
)"
C4_1="$(cat <<'C'
./scrape.sh kyverno-svc-metrics | ./pick.sh -k kyverno_policy_results_total
C
)"
C4_2="$(cat <<'C'
./scrape.sh kyverno-svc-metrics | ./pick.sh -k kyverno_policy_execution_duration_seconds_count
C
)"
C5_0="$(cat <<'C'
kubectl apply -f 11-pol-owner.yaml
C
)"
C5_1="$(cat <<'C'
kubectl -n kca30-skip wait --for=condition=Ready policies.kyverno.io/kca30-owner --timeout=60s
C
)"
C5_2="$(cat <<'C'
kubectl apply -f 21-pod-s1.yaml
C
)"
C5_3="$(cat <<'C'
./scrape.sh kyverno-svc-metrics 'policy_name="kca30-owner"' | ./pick.sh kyverno_policy_results_total policy_name policy_type policy_namespace rule_result resource_namespace | grep kca30-skip
C
)"
C6_0="$(cat <<'C'
./scrape.sh kyverno-reports-controller-metrics 'policy_name="kca30-team".*resource_namespace="kca30".*rule_execution_cause="background_scan".*rule_result="fail"' | ./pick.sh kyverno_policy_results_total policy_name rule_result rule_execution_cause resource_namespace
C
)"
C6_1="$(cat <<'C'
./scrape.sh kyverno-svc-metrics | ./pick.sh -u kyverno_policy_results_total rule_execution_cause
C
)"
C7_0="$(cat <<'C'
helm template kyverno kyverno --repo https://kyverno.github.io/kyverno/ --version 3.9.2 -n kyverno -f 01-values-metrics.yaml --show-only templates/config/metricsconfigmap.yaml | tr -d '\\' | grep -oE '^  (namespaces|bucketBoundaries): .*|"kyverno_policy_results(_total)?":\{[^}]*\}' | sed 's/^  //'
C
)"
C7_1="$(cat <<'C'
helm template kyverno kyverno --repo https://kyverno.github.io/kyverno/ --version 3.9.2 -n kyverno -f 01-values-metrics.yaml --show-only templates/config/metricsconfigmap.yaml | tr -d '\\' | grep -oE '"kyverno_[a-z_]+":\{' | awk 'END {print NR " keys"}'
C
)"
C8_0="$(cat <<'C'
helm upgrade kyverno kyverno --repo https://kyverno.github.io/kyverno/ --version 3.9.2 -n kyverno -f 01-values-metrics.yaml --wait --timeout 10m >/dev/null && kubectl -n kyverno get configmap kyverno-metrics -o jsonpath='{.data.namespaces}{"\n"}{.data.bucketBoundaries}{"\n"}'
C
)"
C8_1="$(cat <<'C'
./scrape.sh kyverno-svc-metrics | ./pick.sh -u kyverno_admission_review_duration_seconds_bucket le
C
)"
C8_2="$(cat <<'C'
sleep 5; kubectl apply -f 22-pod-s2.yaml
C
)"
C8_3="$(cat <<'C'
./scrape.sh kyverno-svc-metrics | ./pick.sh kyverno_policy_results_total policy_name policy_namespace rule_result resource_namespace | grep kca30-skip
C
)"
C8_4="$(cat <<'C'
./scrape.sh kyverno-svc-metrics | ./pick.sh kyverno_admission_requests_total resource_kind resource_namespace resource_request_operation request_webhook | grep kca30-skip
C
)"
C9_0="$(cat <<'C'
kubectl -n kyverno rollout restart deploy/kyverno-admission-controller && kubectl -n kyverno rollout status deploy/kyverno-admission-controller --timeout=180s
C
)"
C9_1="$(cat <<'C'
for i in $(seq 1 30); do kubectl apply -f 23-pod-c.yaml 2>/dev/null && break; sleep 2; done
C
)"
C9_2="$(cat <<'C'
./scrape.sh kyverno-svc-metrics 'kyverno_policy_results_total\{' | ./pick.sh -u kyverno_admission_review_duration_seconds_bucket le
C
)"
C9_3="$(cat <<'C'
./scrape.sh kyverno-svc-metrics | ./pick.sh kyverno_policy_results_total policy_name rule_result resource_kind resource_namespace
C
)"
C10_0="$(cat <<'C'
for i in $(seq 1 60); do [ "$(kubectl -n kca30 get polr -o jsonpath='{range .items[*]}{.scope.name}{"\n"}{end}' | grep -c .)" -ge 3 ] && break; sleep 2; done; kubectl -n kca30 get polr -o custom-columns='POD:.scope.name,PASS:.summary.pass,FAIL:.summary.fail' --sort-by=.scope.name
C
)"
C10_1="$(cat <<'C'
./scrape.sh kyverno-svc-metrics | ./pick.sh kyverno_policy_results_total policy_name rule_result
C
)"
C11_0="$(cat <<'C'
helm template kyverno kyverno --repo https://kyverno.github.io/kyverno/ --version 3.9.2 -n kyverno --set reportsController.metricsService.port=9100 --show-only templates/reports-controller/service.yaml --show-only templates/reports-controller/deployment.yaml | grep -E '^  - port:|^    targetPort:|--metricsPort=' | sed -E 's/^ +(- )?//'
C
)"
C11_1="$(cat <<'C'
helm template kyverno kyverno --repo https://kyverno.github.io/kyverno/ --version 3.9.2 -n kyverno --set reportsController.metering.port=9100 --show-only templates/reports-controller/service.yaml --show-only templates/reports-controller/deployment.yaml | grep -E '^  - port:|^    targetPort:|--metricsPort=' | sed -E 's/^ +(- )?//'
C
)"
C12_0="$(cat <<'C'
helm template kyverno kyverno --repo https://kyverno.github.io/kyverno/ --version 3.9.2 -n kyverno --set backgroundController.metering.config=grpc --set backgroundController.metering.collector=otel-collector.kca30.svc --set backgroundController.metering.port=4317 --show-only templates/background-controller/deployment.yaml --show-only templates/background-controller/service.yaml | grep -E -- '--(otelConfig|metricsPort|otelCollector)=|^    targetPort:' | sed -E 's/^ +(- )?//'
C
)"
CQ_0="$(cat <<'C'
export KCA_Q027_FILE=../../exams/items/KCA-D6-027.solution.yaml
C
)"
CQ_1="$(cat <<'C'
f="${KCA_Q027_FILE:-answer/kca30-values.yaml}"; if [ -n "${KCA_Q027_CHART:-}" ]; then set -- "${KCA_Q027_CHART}"; else set -- kyverno --repo https://kyverno.github.io/kyverno/ --version 3.9.2; fi
helm template kyverno "$@" -n kyverno -f "$f" --show-only templates/config/metricsconfigmap.yaml 2>&1 | tr -d '\\' | grep -oE '^  (namespaces|bucketBoundaries): .*|"[^"]+":\{[^}]*\}|^Error.*' | sed 's/^  //'
C
)"
CQ_2="$(cat <<'C'
f="${KCA_Q027_FILE:-answer/kca30-values.yaml}"; if [ -n "${KCA_Q027_CHART:-}" ]; then set -- "${KCA_Q027_CHART}"; else set -- kyverno --repo https://kyverno.github.io/kyverno/ --version 3.9.2; fi
helm template kyverno "$@" -n kyverno -f "$f" --show-only templates/admission-controller/service.yaml --show-only templates/admission-controller/deployment.yaml 2>&1 | awk '/^kind: /{k=$2} /^  name: /{n=$2} k=="Service"&&n=="kyverno-svc-metrics"&&/^  - port: |^    targetPort: /{gsub(/^ +-? */,""); print "svc " $0} /--(metricsPort|otelConfig|disableMetrics)=/{gsub(/^ +- /,""); print "arg " $0} /^Error/{print}'
C
)"

# 0: chart 기본값(적용 전)
step 0a "${C0_0}"
rc_is -eq; cnt '-metrics[[:space:]]+8000[[:space:]]+8000$' 4
for s in kyverno-svc-metrics kyverno-background-controller-metrics kyverno-cleanup-controller-metrics kyverno-reports-controller-metrics; do expect "^${s}[[:space:]]"; done
reject 'kyverno-admission-controller-metrics'
step 0b "${C0_1}"
rc_is -eq; same '{"exclude":[],"include":[]}
0.005, 0.01, 0.025, 0.05, 0.1, 0.25, 0.5, 1, 2.5, 5, 10, 15, 20, 25, 30'
step 0c "${C0_2}"
same '--disableMetrics=false
--otelConfig=prometheus
--metricsPort=8000'

# 1: 리포트(14강)
step 1a "${C1_0}"; rc_is -eq; same 'clusterpolicy.kyverno.io/kca30-team created'
step 1b "${C1_1}"; rc_is -eq; same 'clusterpolicy.kyverno.io/kca30-team condition met'
step 1c "${C1_2}"; rc_is -eq; same 'pod/a created
pod/b created'
step 1d "${C1_3}"; rc_is -eq
expect '^POD[[:space:]]+PASS[[:space:]]+FAIL$'; expect '^a[[:space:]]+0[[:space:]]+1$'; expect '^b[[:space:]]+1[[:space:]]+0$'

# 2: port-forward(같은 셸에서 3줄, 종료는 시작한 PID)
step 2 "${C2_0}
${C2_1}
${C2_2}"
same 'kyverno_admission_requests_total
kyverno_policy_execution_duration_seconds_bucket
kyverno_policy_execution_duration_seconds_count
kyverno_policy_execution_duration_seconds_sum
kyverno_policy_results_total'

# 3: 라벨
step 3a "${C3_0}"
noscrapewarn
expect "$(r kca30-team fail ',rule_execution_cause="admission_request",resource_namespace="kca30"\} [0-9]+$')"
expect "$(r kca30-team pass ',rule_execution_cause="admission_request",resource_namespace="kca30"\} [0-9]+$')"
expect 'policy_type="cluster",policy_namespace="-"'
reject 'rule_result="(FAIL|PASS|Fail|Pass)"'; reject '\{policy_name=[^}]*\} [^0-9]'
step 3b "${C3_1}"
noscrapewarn
expect '^kyverno_admission_requests_total\{resource_kind="Pod",resource_namespace="kca30",resource_request_operation="create",request_allowed="true",request_webhook="ValidatingWebhookConfiguration"\} [0-9]+$'

# 4: 기본 metricsExposure 키(_total 붙은 키)와 실제 라벨
step 4a "${C4_0}"
rc_is -eq; same '"kyverno_policy_execution_duration_seconds":{"disabledLabelDimensions":["resource_namespace","resource_request_operation"]}
"kyverno_policy_results_total":{"disabledLabelDimensions":["resource_namespace","policy_namespace"]}'
step 4b "${C4_1}"
noscrapewarn
# 소스 기준 예상: 키 kyverno_policy_results_total ≠ 계측기 이름 kyverno_policy_results → 두 라벨 남음(L3 실측 대상)
for l in policy_namespace resource_namespace rule_result policy_name otel_scope_name; do expect "(^| )${l}( |$)"; done
step 4c "${C4_2}"
noscrapewarn
expect '(^| )policy_namespace( |$)'; reject '(^| )resource_namespace( |$)'; reject '(^| )resource_request_operation( |$)'

# 5: Namespace 범위 Policy
step 5a "${C5_0}"; rc_is -eq; same 'policy.kyverno.io/kca30-owner created'
step 5b "${C5_1}"; rc_is -eq; same 'policy.kyverno.io/kca30-owner condition met'
step 5c "${C5_2}"; rc_is -eq; same 'pod/s1 created'
step 5d "${C5_3}"
noscrapewarn
expect "$(r kca30-owner fail ',resource_namespace="kca30-skip"\} [0-9]+$')"
expect 'policy_name="kca30-owner",policy_type="namespaced",policy_namespace="kca30-skip"'
expect "$(r kca30-team fail ',resource_namespace="kca30-skip"\} [0-9]+$')"
expect 'policy_name="kca30-team",policy_type="cluster",policy_namespace="-"'
o5="$(awk '/policy_name="kca30-owner"/ {print $NF}' <<<"${out}")"
t5="$(awk '/policy_name="kca30-team"/ {print $NF}' <<<"${out}")"

# 6: reports controller metrics Service
step 6a "${C6_0}"
noscrapewarn
expect "$(r kca30-team fail ',rule_execution_cause="background_scan",resource_namespace="kca30"\} [0-9]+$')"
step 6b "${C6_1}"
noscrapewarn
same 'admission_request'

# 7: helm template(클러스터 미변경)
step 7a "${C7_0}"
same 'namespaces: "{"exclude":["kca30-skip"],"include":[]}"
"kyverno_policy_results":{"disabledLabelDimensions":["resource_kind"]}
"kyverno_policy_results_total":{"disabledLabelDimensions":["resource_namespace","policy_namespace"]}
bucketBoundaries: "0.1, 1, 10"'
step 7b "${C7_1}"
same '15 keys'

# 8: helm upgrade → ConfigMap만 변경(Pod 유지), Namespace 필터 즉시, bucket 그대로 (5 ↔ 8)
APOD="kubectl -n kyverno get pods -l app.kubernetes.io/component=admission-controller -o jsonpath='{range .items[*]}{.metadata.uid}/{.status.containerStatuses[0].restartCount}{\" \"}{end}'"
pod8="$(eval "${APOD}")" || pod8=""
step 8a "${C8_0}"
rc_is -eq; same '{"exclude":["kca30-skip"],"include":[]}
0.1, 1, 10'
pod8b="$(eval "${APOD}")" || pod8b=""
[ -n "${pod8}" ] && [ "${pod8b}" = "${pod8}" ] && ok "helm upgrade 뒤 admission Pod·재시작 횟수 그대로" || ng "helm upgrade 뒤 admission Pod 바뀜 또는 조회 실패(${pod8:-없음} → ${pod8b:-없음})"
step 8b "${C8_1}"
noscrapewarn; same '0.005 0.01 0.025 0.05 0.1 0.25 0.5 1 2.5 5 10 15 20 25 30 +Inf'
a8="$(eval "${C8_4}" 2>&1)"; a8="$(dropw "${a8}")"
echo; echo "s2 전 kca30-skip admission 요청: ${a8}"
step 8c "${C8_2}"
rc_is -eq; same 'pod/s2 created'
# team 결과 +1 반영 대기(판정 아님, 초과 시 WARN)
case "${t5}" in ''|*[!0-9]*) ;; *) settle "policy_name=\"kca30-team\".*\\} $((t5+1))\$" "${C8_3}" ;; esac
step 8d "${C8_3}"
noscrapewarn
case "${o5}" in ''|*[!0-9]*) ng "5단계 kca30-owner 값 없음" ;; *) val 'policy_name="kca30-owner"' "${o5}" ;; esac
case "${t5}" in ''|*[!0-9]*) ng "5단계 kca30-team 값 없음" ;; *) val 'policy_name="kca30-team"' "$((t5+1))" ;; esac
step 8e "${C8_4}"
noscrapewarn
expect '^kyverno_admission_requests_total\{resource_kind="Pod",resource_namespace="kca30-skip",resource_request_operation="create",request_webhook="ValidatingWebhookConfiguration"\} [0-9]+$'
[ -n "${a8}" ] && [ "${out}" = "${a8}" ] && ok "kca30-skip admission 요청 수 s2 전후 같음" || ng "kca30-skip admission 요청 수 변함(전: ${a8:-없음})"

# 9: 재시작 → bucket·계측기 이름 키 반영, 카운터 0부터 (8 ↔ 9)
step 9a "${C9_0}"
rc_is -eq; expect 'deployment\.apps/kyverno-admission-controller restarted'; expect 'successfully rolled out'
# webhook 준비 확인: 실습 정책과 매칭되지 않는 default Namespace 서버 dry-run(채점 카운터 미변경)
settle 'kca30-probe' "kubectl -n default run kca30-probe --image=registry.k8s.io/pause:3.10 --dry-run=server -o name"
for t in 1 2 3 4 5; do
  step 9b "${C9_1}"
  grep -q 'failed calling webhook' <<<"${out}" || break
  echo "WARN: failed calling webhook ($t회째), 3초 뒤 재시도"; sleep 3
done
rc_is -eq; same 'pod/c created'
step 9c "${C9_2}"
noscrapewarn; same '0.1 1 10 +Inf'
step 9d "${C9_3}"
noscrapewarn
same 'kyverno_policy_results_total{policy_name="kca30-team",rule_result="fail",resource_kind=<없음>,resource_namespace="kca30"} 1'

# 10: 리포트 vs 메트릭
step 10a "${C10_0}"
rc_is -eq
expect '^a[[:space:]]+0[[:space:]]+1$'; expect '^b[[:space:]]+1[[:space:]]+0$'; expect '^c[[:space:]]+0[[:space:]]+1$'
step 10b "${C10_1}"
noscrapewarn
same 'kyverno_policy_results_total{policy_name="kca30-team",rule_result="fail"} 1'

# 11·12: helm template(클러스터 미변경)
step 11a "${C11_0}"
same 'port: 9100
targetPort: 8000
--metricsPort=8000'
step 11b "${C11_1}"
same 'port: 8000
targetPort: 9100
--metricsPort=9100'
step 12 "${C12_0}"
same '--otelConfig=grpc
--metricsPort=4317
--otelCollector=otel-collector.kca30.svc
targetPort: 4317'

# 실습형 문항 KCA-D6-027: helm template 검증 명령 2개(문항 원문) 출력 = 정답 상태 전체
Q027_1='namespaces: "{"exclude":["kube-system","kyverno"],"include":[]}"
"kyverno_admission_requests_total":{"disabledLabelDimensions":["resource_namespace"]}
"kyverno_admission_review_duration_seconds":{"disabledLabelDimensions":["resource_namespace"],"enabled":false}
"kyverno_cleanup_controller_deletedobjects_total":{"disabledLabelDimensions":["resource_namespace","policy_namespace"]}
"kyverno_generating_policy_execution_duration_seconds":{"disabledLabelDimensions":["resource_namespace","resource_request_operation"]}
"kyverno_generating_policy_results_total":{"disabledLabelDimensions":["resource_namespace","policy_namespace"]}
"kyverno_image_validating_policy_execution_duration_seconds":{"disabledLabelDimensions":["resource_namespace","resource_request_operation"]}
"kyverno_image_validating_policy_results_total":{"disabledLabelDimensions":["resource_namespace","policy_namespace"]}
"kyverno_mutating_policy_execution_duration_seconds":{"disabledLabelDimensions":["resource_namespace","resource_request_operation"]}
"kyverno_mutating_policy_results_total":{"disabledLabelDimensions":["resource_namespace","policy_namespace"]}
"kyverno_policy_execution_duration_seconds":{"disabledLabelDimensions":["resource_namespace"]}
"kyverno_policy_results_total":{"disabledLabelDimensions":["resource_namespace","policy_namespace"]}
"kyverno_policy_rule_info_total":{"disabledLabelDimensions":["resource_namespace","policy_namespace"]}
"kyverno_validating_policy_execution_duration_seconds":{"disabledLabelDimensions":["resource_namespace","resource_request_operation"]}
"kyverno_validating_policy_results_total":{"disabledLabelDimensions":["resource_namespace","policy_namespace"]}
bucketBoundaries: "0.01, 0.05, 0.1, 0.5, 1, 5"'
Q027_2='svc port: 8080
svc targetPort: 8000
arg --disableMetrics=false
arg --otelConfig=prometheus
arg --metricsPort=8000'
Q027_X='  metricsExposure: "{\"kyverno_admission_requests_total\":{\"disabledLabelDimensions\":[\"resource_namespace\"]},\"kyverno_admission_review_duration_seconds\":{\"disabledLabelDimensions\":[\"resource_namespace\"],\"enabled\":false},\"kyverno_cleanup_controller_deletedobjects_total\":{\"disabledLabelDimensions\":[\"resource_namespace\",\"policy_namespace\"]},\"kyverno_generating_policy_execution_duration_seconds\":{\"disabledLabelDimensions\":[\"resource_namespace\",\"resource_request_operation\"]},\"kyverno_generating_policy_results_total\":{\"disabledLabelDimensions\":[\"resource_namespace\",\"policy_namespace\"]},\"kyverno_image_validating_policy_execution_duration_seconds\":{\"disabledLabelDimensions\":[\"resource_namespace\",\"resource_request_operation\"]},\"kyverno_image_validating_policy_results_total\":{\"disabledLabelDimensions\":[\"resource_namespace\",\"policy_namespace\"]},\"kyverno_mutating_policy_execution_duration_seconds\":{\"disabledLabelDimensions\":[\"resource_namespace\",\"resource_request_operation\"]},\"kyverno_mutating_policy_results_total\":{\"disabledLabelDimensions\":[\"resource_namespace\",\"policy_namespace\"]},\"kyverno_policy_execution_duration_seconds\":{\"disabledLabelDimensions\":[\"resource_namespace\"]},\"kyverno_policy_results_total\":{\"disabledLabelDimensions\":[\"resource_namespace\",\"policy_namespace\"]},\"kyverno_policy_rule_info_total\":{\"disabledLabelDimensions\":[\"resource_namespace\",\"policy_namespace\"]},\"kyverno_validating_policy_execution_duration_seconds\":{\"disabledLabelDimensions\":[\"resource_namespace\",\"resource_request_operation\"]},\"kyverno_validating_policy_results_total\":{\"disabledLabelDimensions\":[\"resource_namespace\",\"policy_namespace\"]}}"'
if [ -n "${QSRC}" ]; then
  export KCA_Q027_FILE
  echo; echo "과제 답안: ${KCA_Q027_FILE##*/} (${QSRC})"
  step Q027a "${CQ_1}"; same "${Q027_1}"
  step Q027b "${CQ_2}"; same "${Q027_2}"
  # 문항 명령 밖: 렌더 종료값 0, metricsExposure 전체(「다른 기본 설정 유지」) = 정답 렌더
  if [ -n "${KCA_Q027_CHART:-}" ]; then QCH="\"\${KCA_Q027_CHART}\""; else QCH="kyverno --repo https://kyverno.github.io/kyverno/ --version 3.9.2"; fi
  step Q027c "helm template kyverno ${QCH} -n kyverno -f \"\${KCA_Q027_FILE}\" --show-only templates/config/metricsconfigmap.yaml >/dev/null"
  rc_is -eq
  step Q027d "helm template kyverno ${QCH} -n kyverno -f \"\${KCA_Q027_FILE}\" --show-only templates/config/metricsconfigmap.yaml | grep '^  metricsExposure:'"
  [ "${out}" = "${Q027_X}" ] && ok "metricsExposure 전체 = 정답 렌더" || ng "metricsExposure 전체가 정답 렌더와 다름(기본 항목 변경·삭제 확인)"
else
  echo; echo "SKIP: 답안 파일 없음(answer/kca30-values.yaml·KCA_Q027_FILE), KCA-D6-027 판정 생략"
fi
echo; echo "RESULT pass=${pass} fail=${fail}"
echo "실습 리소스·values는 남겨 둠. 초기화: ./reset.sh"
[ "${fail}" -eq 0 ]
