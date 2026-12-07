#!/usr/bin/env bash
# usage: ./verify.sh
# 실습 리소스를 초기화(reset: 정리 정책·실습 ClusterRole 삭제, Namespace kca24·kca24-other 처음 상태)한 뒤 가이드 전 단계(0~11)·과제를 자동 실행하고 단계별 PASS/FAIL 판정
# 과제 KCA-D5-118: KCA_Q118_FILE=<내 답안 YAML> ./verify.sh (없으면 exams 풀이, 학습자 패키지에는 없음 → SKIP)
# 매분 실행·TTL 대기는 명령마다 최대 150초, 시간 초과는 FAIL. 반영 대기(settle)는 판정 아님, 초과 시 WARN
set -uo pipefail
. "$(dirname "$0")/lib.sh"
mode_init "${1:-}"
( require_owned_cluster ) || exit 1
ensure_kubeconfig
owned || { echo "STOP: $(owner_hint)"; exit 1; }
export KUBECONFIG="$KCFG"
[ "$(kubectl config current-context)" = "$CTX" ] || { echo "STOP: 전용 kubeconfig context 불일치"; exit 1; }
# 답안 경로: 호출 위치 기준 → 실습 폴더 기준 순으로 찾아 절대 경로로 고정
case "${KCA_Q118_FILE:-}" in
  ''|/*) ;;
  *) if [ -f "${KCA_Q118_FILE}" ]; then KCA_Q118_FILE="${PWD}/${KCA_Q118_FILE}"; elif [ -f "${LAB_DIR}/${KCA_Q118_FILE}" ]; then KCA_Q118_FILE="${LAB_DIR}/${KCA_Q118_FILE}"; fi ;;
esac
if [ -n "${KCA_Q118_FILE:-}" ] && [ ! -f "${KCA_Q118_FILE}" ]; then echo "STOP: KCA_Q118_FILE 없음: ${KCA_Q118_FILE} (실습 판정 전 중단)"; exit 1; fi
# 답안 구조(reset 전): CleanupPolicy 문서 1개, 이름 kca24-idle, Namespace kca24 → apply·delete 대상이 과제 정책으로 한정
if [ -n "${KCA_Q118_FILE:-}" ]; then
  qa="$(grep -E '^apiVersion:' "${KCA_Q118_FILE}" | tr -d ' "\r' | tr '\n' ' ')"
  qk="$(grep -E '^kind:' "${KCA_Q118_FILE}" | tr -d ' "\r' | tr '\n' ' ')"
  qn="$(grep -E '^  name:' "${KCA_Q118_FILE}" | tr -d ' "\r' | tr '\n' ' ')"
  qs="$(grep -E '^  namespace:' "${KCA_Q118_FILE}" | tr -d ' "\r' | tr '\n' ' ')"
  [ "${qa}" = "apiVersion:kyverno.io/v2 " ] && [ "${qk}" = "kind:CleanupPolicy " ] \
    || { echo "STOP: 답안은 kyverno.io/v2 CleanupPolicy 문서 1개만(현재: ${qa:-apiVersion 없음}/${qk:-kind 없음})"; exit 1; }
  [ "${qn}" = "name:kca24-idle " ] && [ "${qs}" = "namespace:kca24 " ] \
    || { echo "STOP: 답안 정책은 Namespace kca24의 kca24-idle(현재: ${qn:-이름 없음}/${qs:-Namespace 없음})"; exit 1; }
fi
cd "${LAB_DIR}"
echo "초기화: 정리 정책·실습 ClusterRole 삭제, Namespace kca24·kca24-other 처음 상태"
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
expect_f() { grep -qF -- "$1" <<<"${out}" && ok "$1" || ng "$1"; }
rc_is()  { [ "${rc}" "$1" 0 ] && ok "exit ${rc}" || ng "exit ${rc}"; }
# rc_deny: 거부 단계·can-i no는 kubectl 종료값 1만 통과(연결 오류도 1이므로 거부 여부는 같은 단계의 문구 판정으로)
rc_deny() { [ "${rc}" -eq 1 ] && ok "exit 1(거부·no)" || ng "exit ${rc} (기대 1)"; }
# same "<기대>": 경고 줄을 뺀 출력 전체가 기대와 같음(줄 순서·개수 포함)
same() { [ "${out}" = "$1" ] && ok "출력 = $(tr '\n' '|' <<<"$1")" || ng "출력 = $(tr '\n' '|' <<<"$1") (실제: $(tr '\n' '|' <<<"${out}"))"; }
# cnt <정규식> <개수>: 일치하는 줄 수(grep -c 종료값과 무관하게 숫자만 비교)
cnt() { n="$(grep -cE -- "$1" <<<"${out}")"; [ "${n:-0}" -eq "$2" ] && ok "$1 ×$2" || ng "$1 ×$2 (실제 ${n:-0})"; }
# settle <정규식> <명령>: RBAC 집계·GC 반영까지 재시도(2초 간격 30회, 판정 아님, 초과 시 WARN), 최종 출력은 다음 step이 판정
settle() { for _ in $(seq 1 30); do o="$(eval "$2" 2>&1)"; o="$(dropw "${o}")"; grep -qE -- "$1" <<<"${o}" && return 0; sleep 2; done; echo "WARN: 반영 대기 시간 초과: $2"; return 1; }
# settle_no <정규식> <명령>: 정규식 줄이 없어질 때까지
settle_no() { for _ in $(seq 1 30); do o="$(eval "$2" 2>&1)"; o="$(dropw "${o}")"; grep -qE -- "$1" <<<"${o}" || return 0; sleep 2; done; echo "WARN: 반영 대기 시간 초과: $2"; return 1; }
# elapsed_in <최소> <최대>: 출력의 elapsed=<초>s 값 범위
elapsed_in() {
  e="$(sed -n 's/^elapsed=\([0-9][0-9]*\)s$/\1/p' <<<"${out}" | tail -1)"
  if [ -n "${e}" ] && [ "${e}" -ge "$1" ] && [ "${e}" -le "$2" ]; then ok "elapsed ${e}s ($1~$2초)"; else ng "elapsed ${e:-?}s (기대 $1~$2초)"; fi
}
# tsec <YYYY-MM-DDTHH:MM:SSZ> → 날짜 포함 초(그레고리력 일 번호 × 86400 + 하루 안 초), 형식이 다르면 빈 값
tsec() {
  case "$1" in [0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]T[0-9][0-9]:[0-9][0-9]:[0-9][0-9]Z) ;; *) return 0 ;; esac
  y=$((10#${1:0:4})); mo=$((10#${1:5:2})); d=$((10#${1:8:2}))
  if [ "${mo}" -le 2 ]; then y=$((y - 1)); mo=$((mo + 12)); fi
  echo $(( (365*y + y/4 - y/100 + y/400 + (153*(mo - 3) + 2)/5 + d) * 86400 + 10#${1:11:2}*3600 + 10#${1:14:2}*60 + 10#${1:17:2} ))
}
# gap <시각 a> <시각 b>: b - a 초(자정·월·연 경계, 역방향은 음수), 해석 못 하면 빈 값
gap() {
  a="$(tsec "$1")"; b="$(tsec "$2")"; [ -n "${a}" ] && [ -n "${b}" ] || return 0
  echo $(( b - a ))
}
# field <키>: 출력에서 키=값(공백 전까지)
field() { sed -n "s/.*$1=\\([^ ]*\\).*/\\1/p" <<<"${out}" | tail -1; }

# 가이드와 같은 명령(steps.json과 같은 문자열, $·따옴표가 많아 quoted heredoc으로 그대로 보관)
C0A="$(cat <<'C'
kubectl apply -f 03-cms.yaml
C
)"
C0B="$(cat <<'C'
kubectl get configmap -A -l lecture.kca/lab=kca24 -o custom-columns='NAMESPACE:.metadata.namespace,NAME:.metadata.name,BATCH:.metadata.labels.batch,PHASE:.data.phase'
C
)"
C0C="$(cat <<'C'
kubectl get clusterrole -l rbac.kyverno.io/aggregate-to-cleanup-controller=true -o name
C
)"
CANCM="$(cat <<'C'
kubectl auth can-i delete configmaps -n kca24 --as=system:serviceaccount:kyverno:kyverno-cleanup-controller
C
)"
C1A="$(cat <<'C'
kubectl apply -f 10-cleanpol-batch-reqobj.yaml
C
)"
C1B="$(cat <<'C'
kubectl -n kca24 get cleanuppolicy
C
)"
C2A="$(cat <<'C'
kubectl apply -f 11-clusterrole-cleanup-cm.yaml
C
)"
POLT="$(cat <<'C'
kubectl -n kca24 get cleanuppolicy kca24-batch -o jsonpath='created={.metadata.creationTimestamp} last={.status.lastExecutionTime}{"\n"}'
C
)"
LOGW="$(cat <<'C'
for i in $(seq 1 30); do m=$(kubectl -n kyverno logs deploy/kyverno-cleanup-controller --since=2m 2>/dev/null | grep -o 'failed to resolve request.object.data.phase[^;]*in path' | tr -d '\\' | head -1); [ -n "$m" ] && break; sleep 5; done; echo "${m:-로그 없음}"
C
)"
CMLIST="$(cat <<'C'
kubectl get configmap -A -l batch=true -o custom-columns='NAMESPACE:.metadata.namespace,NAME:.metadata.name,PHASE:.data.phase'
C
)"
C4A="$(cat <<'C'
kubectl apply -f 12-cleanpol-batch.yaml
C
)"
C4B="$(cat <<'C'
sleep 5 && kubectl get configmap -A -l batch=true -o custom-columns='NAMESPACE:.metadata.namespace,NAME:.metadata.name,PHASE:.data.phase'
C
)"
C5A="$(cat <<'C'
kubectl apply -f 13-ccpol-6field.yaml
C
)"
C5B="$(cat <<'C'
kubectl get clustercleanuppolicy
C
)"
C6A="$(cat <<'C'
kubectl apply -f 14-ccpol-batch-other.yaml
C
)"
C6B="$(cat <<'C'
kubectl -n kca24-other wait --for=delete configmap/cm-other --timeout=150s
C
)"
C6D="$(cat <<'C'
sleep 2; kubectl get clustercleanuppolicy kca24-batch-other -o jsonpath='schedule={.spec.schedule} created={.metadata.creationTimestamp} last={.status.lastExecutionTime}{"\n"}'
C
)"
C7A="$(cat <<'C'
kubectl apply -f 20-cm-ttl.yaml
C
)"
C7B="$(cat <<'C'
s=$SECONDS; kubectl -n kca24 wait --for=delete configmap/ttl-40s --timeout=150s; echo "elapsed=$((SECONDS-s))s"
C
)"
C8A="$(cat <<'C'
kubectl -n kca24 get configmap aged -o jsonpath='created={.metadata.creationTimestamp}{"\n"}'; date -u +now=%Y-%m-%dT%H:%M:%SZ
C
)"
C8B="$(cat <<'C'
kubectl -n kca24 label configmap aged cleanup.kyverno.io/ttl=1m
C
)"
C8C="$(cat <<'C'
s=$SECONDS; kubectl -n kca24 wait --for=delete configmap/aged --timeout=150s; echo "elapsed=$((SECONDS-s))s"
C
)"
C9A="$(cat <<'C'
kubectl apply -f 21-deploy-ttl.yaml
C
)"
C9B="$(cat <<'C'
kubectl -n kca24 wait --for=condition=Available deployment/ttl-bg deployment/ttl-orphan --timeout=60s
C
)"
RS="$(cat <<'C'
kubectl -n kca24 get rs -l 'app in (ttl-bg,ttl-orphan)' -o custom-columns='APP:.metadata.labels.app,OWNER:.metadata.ownerReferences[0].kind'
C
)"
C9D="$(cat <<'C'
kubectl -n kca24 wait --for=delete deployment/ttl-bg deployment/ttl-orphan --timeout=150s
C
)"
C10A="$(cat <<'C'
kubectl apply -f 22-cm-ttl-bad.yaml
C
)"
C10B="$(cat <<'C'
kubectl -n kca24 get configmap ttl-bad -o jsonpath='{.metadata.name} ttl={.metadata.labels.cleanup\.kyverno\.io/ttl}{"\n"}'
C
)"
C11A="$(cat <<'C'
kubectl apply -f 23-secret-ttl.yaml
C
)"
C11B="$(cat <<'C'
kubectl auth can-i watch secrets --all-namespaces --as=system:serviceaccount:kyverno:kyverno-cleanup-controller
C
)"
C11C="$(cat <<'C'
sleep 30 && kubectl -n kca24 get configmap/ttl-bad secret/ttl-secret -o name
C
)"
WEB='admission webhook "kyverno-cleanup-controller\.kyverno\.svc" denied the request'

# 0: 시작 상태 · ConfigMap 삭제 권한 없음 (적용 전)
step 0a "${C0A}"
rc_is -eq; for n in aged cm-done cm-pinned cm-run cm-plain cm-other; do expect "^configmap/${n} created\$"; done
step 0b "${C0B}"
rc_is -eq
expect '^kca24 +aged +<none> +<none>$'; expect '^kca24 +cm-done +true +done$'; expect '^kca24 +cm-pinned +true +done$'
expect '^kca24 +cm-plain +<none> +done$'; expect '^kca24 +cm-run +true +running$'; expect '^kca24-other +cm-other +true +done$'
step 0c "${C0C}"
rc_is -eq; same "clusterrole.rbac.authorization.k8s.io/kca24:cleanup-deployments"
step 0d "${CANCM}"
rc_deny; same "no"

# 1: 권한 없이 CleanupPolicy → cleanup webhook 거부 (적용 전)
step 1a "${C1A}"
rc_deny; expect "${WEB}"; expect_f 'cleanup controller "system:serviceaccount:kyverno:kyverno-cleanup-controller" has no permission to delete kind ConfigMap'; reject 'kca24-batch created'
step 1b "${C1B}"
rc_is -eq; expect '^No resources found in kca24 namespace\.$'

# 2: ConfigMap 삭제 권한 집계 → 같은 정책 생성, lastExecutionTime 없음 (적용 후, 1 ↔ 2)
step 2a "${C2A}"
rc_is -eq; expect '^clusterrole\.rbac\.authorization\.k8s\.io/kca24:cleanup-configmaps created$'
settle '^yes$' "${CANCM}"
step 2b "sleep 3; ${CANCM}"
rc_is -eq; same "yes"
step 2c "${C1A}"
rc_is -eq; expect '^cleanuppolicy\.kyverno\.io/kca24-batch created$'
step 2d "${POLT}"
rc_is -eq; expect '^created=20[0-9-]+T[0-9:]+Z last=$'

# 3: 첫 실행(생성 다음 분 경계)에서 request.object 조건 오류 → 실행 실패, cm-done 남음, lastExecutionTime 없음 (적용 전)
step 3a "${LOGW}"
rc_is -eq; same 'failed to resolve request.object.data.phase at path : JMESPath query failed: Unknown key "object" in path'
step 3b "${POLT}"
rc_is -eq; expect '^created=20[0-9-]+T[0-9:]+Z last=$'
CR="$(field created)"
step 3c "${CMLIST}"
rc_is -eq
expect '^kca24 +cm-done +done$'; expect '^kca24 +cm-pinned +done$'; expect '^kca24 +cm-run +running$'; expect '^kca24-other +cm-other +done$'

# 4: key를 target으로 → 실패했던 예정 실행이 바로 다시 실행, cm-done만 삭제, lastExecutionTime = 고친 시각 (적용 후, 3 ↔ 4)
T4="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
step 4a "${C4A}"
rc_is -eq; expect '^cleanuppolicy\.kyverno\.io/kca24-batch configured$'
settle_no 'cm-done' "${CMLIST}"
step 4b "${C4B}"
rc_is -eq
reject 'cm-done'; expect '^kca24 +cm-pinned +done$'; expect '^kca24 +cm-run +running$'; expect '^kca24-other +cm-other +done$'
step 4c "${POLT}"
rc_is -eq; expect '^created=20[0-9-]+T[0-9:]+Z last=20[0-9-]+T[0-9:]+Z$'
L4="$(field last)"; g="$(gap "${T4}" "${L4}")"
# 고친 직후 실행: apply 전 시각 기준 -2~20초(다음 분 경계까지 기다리지 않음)
[ -n "${g}" ] && [ "${g}" -ge -2 ] && [ "${g}" -le 20 ] && ok "고친 직후 실행 (apply ${T4} → 실행 ${L4})" || ng "고친 직후 실행 (apply ${T4} → 실행 ${L4:-?}, 차이 ${g:-?}초, 기대 -2~20초)"

# 5: 6필드 schedule → 생성 거부 (적용 전)
step 5a "${C5A}"
rc_deny; expect "${WEB}"; expect_f 'schedule spec in the cleanupPolicy is not in proper cron format'; reject 'kca24-batch-other created'
step 5b "${C5B}"
rc_is -eq; expect '^No resources found'

# 6: 5필드 ClusterCleanupPolicy → kca24-other의 cm-other 삭제 (적용 후, 5 ↔ 6)
step 6a "${C6A}"
rc_is -eq; expect '^clustercleanuppolicy\.kyverno\.io/kca24-batch-other created$'
step 6b "${C6B}"
rc_is -eq; same "configmap/cm-other condition met"
step 6c "${CMLIST}"
rc_is -eq; reject 'cm-other'; expect '^kca24 +cm-pinned +done$'; expect '^kca24 +cm-run +running$'; cnt '^kca24' 2
step 6d "${C6D}"
rc_is -eq; expect '^schedule=\* \* \* \* \* created=20[0-9-]+T[0-9:]+Z last=20[0-9-]+T[0-9:]+Z$'
CR="$(field created)"; L6="$(field last)"
g="$(gap "${CR}" "${L6}")"; sec0="$(tsec "${CR}")"
if [ -n "${g}" ] && [ -n "${sec0}" ]; then
  first=$((60 - sec0 % 60))
  # 첫 실행 = creationTimestamp 다음 분 경계(:00) + 처리 시간(15초 이하)
  [ "${g}" -ge "${first}" ] && [ "${g}" -le $((first + 15)) ] && ok "첫 실행 = 생성 다음 분 경계 (생성 ${CR} → 실행 ${L6})" \
    || ng "첫 실행 시각 (생성 ${CR} → 실행 ${L6}, 차이 ${g}초, 기대 ${first}~$((first + 15))초)"
else
  ng "첫 실행 시각 해석 실패 (생성 ${CR:-?} 실행 ${L6:-?})"
fi

# 7: TTL 40s → 정책 없이 생성 후 약 40초에 삭제(1분 경계 아님)
step 7a "${C7A}"
rc_is -eq; same "configmap/ttl-40s created"
step 7b "${C7B}"
# 명령 종료값은 echo 것이라 wait 시간 초과·오류는 문구와 elapsed로 판정
rc_is -eq; expect '^configmap/ttl-40s condition met$'; reject 'timed out|[Ee]rror'; elapsed_in 35 60

# 8: 만든 지 1분 지난 aged에 TTL 1m → creationTimestamp 기준이라 바로 삭제
step 8a "${C8A}"
rc_is -eq; expect '^created=20[0-9-]+T[0-9:]+Z$'; expect '^now=20[0-9-]+T[0-9:]+Z$'
g="$(gap "$(field created)" "$(field now)")"
[ -n "${g}" ] && [ "${g}" -ge 65 ] && ok "aged 나이 ${g}초 ≥ 65초" || ng "aged 나이 ${g:-?}초 (기대 65초 이상, 앞 단계 대기 부족)"
step 8b "${C8B}"
rc_is -eq; same "configmap/aged labeled"
# 라벨 직후 삭제가 wait 시작보다 빠르면 wait는 출력 없이 성공 → condition met 줄은 판정하지 않고 elapsed·삭제 여부로
step 8c "${C8C}"
rc_is -eq; reject 'timed out|[Ee]rror'; elapsed_in 0 15
step 8d "kubectl -n kca24 get configmap aged --ignore-not-found -o name"
rc_is -eq; same ""

# 9: propagation-policy 주석 → Orphan만 ReplicaSet 남음
step 9a "${C9A}"
rc_is -eq; expect '^deployment\.apps/ttl-bg created$'; expect '^deployment\.apps/ttl-orphan created$'
step 9b "${C9B}"
rc_is -eq; expect '^deployment\.apps/ttl-bg condition met$'; expect '^deployment\.apps/ttl-orphan condition met$'
settle '^ttl-orphan +Deployment$' "${RS}"
step 9c "${RS}"
rc_is -eq; expect '^ttl-bg +Deployment$'; expect '^ttl-orphan +Deployment$'
step 9d "${C9D}"
rc_is -eq; expect '^deployment\.apps/ttl-bg condition met$'; expect '^deployment\.apps/ttl-orphan condition met$'
settle_no '^ttl-bg' "${RS}"
step 9e "sleep 5; ${RS}"
rc_is -eq; expect '^ttl-orphan +<none>$'; reject '^ttl-bg'

# 10: 해석할 수 없는 TTL 값 → 경고와 함께 생성
step 10a "${C10A}"
rc_is -eq; expect_f 'cleanup.kyverno.io/ttl label value cannot be parsed as any recognizable format'; expect '^configmap/ttl-bad created$'
step 10b "${C10B}"
rc_is -eq; same "ttl-bad ttl=soon"

# 11: 감시 권한 없는 종류(Secret)의 TTL → 생성 허용, 30초 뒤에도 남음
step 11a "${C11A}"
rc_is -eq; same "secret/ttl-secret created"
step 11b "${C11B}"
rc_deny; same "no"
step 11c "${C11C}"
rc_is -eq; same "configmap/ttl-bad
secret/ttl-secret"

# 실습형 문항 KCA-D5-118: 학습자 답안(KCA_Q118_FILE) 또는 풀이 파일 판정, 처음 상태(reset)에서 시작
SOL="${KCA_Q118_FILE:-${LAB_DIR}/../../exams/items/KCA-D5-118.solution.yaml}"
# 과제 시작 상태 확인(문항 명령 밖)
QS="$(cat <<'Q'
kubectl get deployment -A -l lecture.kca/lab=kca24 -o custom-columns='NAMESPACE:.metadata.namespace,NAME:.metadata.name,TMP:.metadata.labels.tmp,KEEP:.metadata.labels.keep,REPLICAS:.spec.replicas'
Q
)"
# 문항 검증 명령 3개(문항 원문 그대로)
Q1="$(cat <<'Q'
kubectl -n kca24 get cleanuppolicy kca24-idle -o jsonpath='{.metadata.labels.lecture\.kca/lab} schedule={.spec.schedule} kind={.spec.match.any[0].resources.kinds[0]}{"\n"}'
Q
)"
Q2="$(cat <<'Q'
kubectl -n kca24 wait --for=delete deployment/d-zero --timeout=150s >/dev/null && echo "d-zero=deleted"; kubectl -n kca24 get deployment -o name; kubectl -n kca24-other get deployment -o name
Q
)"
Q3="$(cat <<'Q'
kubectl -n kca24 wait --for=jsonpath='{.status.lastExecutionTime}' cleanuppolicy/kca24-idle --timeout=30s >/dev/null && kubectl -n kca24 get cleanuppolicy kca24-idle -o jsonpath='{.status.lastExecutionTime}{"\n"}' | sed -E 's/^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$/last=<t>/'
Q
)"
# 답안 구조(문항 명령 밖): match 라벨 tmp, exclude 라벨 keep, conditions가 target.spec.replicas
QX="$(cat <<'Q'
kubectl -n kca24 get cleanuppolicy kca24-idle -o jsonpath='{.spec}{"\n"}'
Q
)"
# 판정 모드: NEGM=1이면 음성 사본 판정(결과는 neg-PASS/neg-FAIL로 따로 세고 전체 pass·fail에 넣지 않음)
NEGM=0; npass=0; nfail=0
ok()  { if [ "${NEGM}" = 1 ]; then echo "neg-PASS: $1"; npass=$((npass+1)); else echo "PASS: $1"; pass=$((pass+1)); fi; }
ng()  { if [ "${NEGM}" = 1 ]; then echo "neg-FAIL: $1"; nfail=$((nfail+1)); else echo "FAIL: $1"; fail=$((fail+1)); fi; }
# q118_judge <단계 접두>: 풀이·학습자 답안·음성 사본 공통 채점(문항 명령 3개 + 정책 라벨 + 답안 구조)
q118_judge() {
  step "$1a" "${Q1}"
  rc_is -eq; same 'kca24 schedule=* * * * * kind=Deployment'
  # Q2 종료값은 마지막 get 것: wait 시간 초과(150초)·오류는 d-zero=deleted 줄이 없고 목록에 d-zero가 남아 전체 일치 실패로 판정
  step "$1b" "${Q2}"
  rc_is -eq; same 'd-zero=deleted
deployment.apps/d-keep
deployment.apps/d-plain
deployment.apps/d-run
deployment.apps/d-other'
  step "$1c" "${Q3}"
  rc_is -eq; same 'last=<t>'
  step "$1l" "kubectl -n kca24 get cleanuppolicy -l lecture.kca/lab=kca24 -o name"
  rc_is -eq; same "cleanuppolicy.kyverno.io/kca24-idle"
  step "$1x" "${QX}"
  rc_is -eq; expect_f '"tmp":"true"'; expect_f '"exclude":'; expect_f '"keep":"yes"'; expect_f 'target.spec.replicas'; reject 'request\.object'
}
q118_apply() {
  echo; echo "초기화: 과제 시작 상태(Namespace kca24·kca24-other, Deployment 5개, 정리 정책 없음)"
  ( lab_reset ) || { echo "STOP: 과제 전 reset 실패"; exit 1; }
  step "$1" "kubectl apply -f \"$2\""
  rc_is -eq; expect '^cleanuppolicy\.kyverno\.io/kca24-idle (created|configured|unchanged)$'
}
if [ -f "${SOL}" ]; then
  echo; echo "초기화: 과제 시작 상태(Namespace kca24·kca24-other, Deployment 5개, 정리 정책 없음)"
  ( lab_reset ) || { echo "STOP: 과제 전 reset 실패"; exit 1; }
  step Q118s "${QS}"
  rc_is -eq
  expect '^kca24 +d-keep +true +yes +0$'; expect '^kca24 +d-plain +<none> +<none> +0$'; expect '^kca24 +d-run +true +<none> +1$'
  expect '^kca24 +d-zero +true +<none> +0$'; expect '^kca24-other +d-other +true +<none> +0$'
  step Q118 "kubectl apply -f \"\${SOL}\""
  rc_is -eq; expect '^cleanuppolicy\.kyverno\.io/kca24-idle (created|configured|unchanged)$'
  if [ "${rc}" -eq 0 ]; then
    q118_judge Q118
  else
    ng "Q118 답안 적용 실패, 과제 판정 생략"
  fi
  step Q118z "kubectl delete -f \"\${SOL}\" --ignore-not-found"
  rc_is -eq
  # 음성(풀이 파일일 때만): 같은 채점(q118_judge)이 FAIL을 1건 이상 내야 통과
  #   noexclude: exclude 블록 삭제 → d-keep도 삭제, 구조 검사 exclude·keep 없음
  #   reqobj: target.spec.replicas → request.object.spec.replicas → 실행 오류, d-zero 남음(150초), lastExecutionTime 없음
  if [ -z "${KCA_Q118_FILE:-}" ]; then
    for v in noexclude reqobj; do
      NEG="$(mktemp "${TMPDIR:-/tmp}/kca24-q118-XXXXXX")" || { ng "Q118n 임시 파일 생성 실패"; continue; }
      if [ "${v}" = noexclude ]; then
        awk '/^  exclude:/{skip=1; next} skip && /^  [a-z]/{skip=0} !skip' "${SOL}" > "${NEG}" && ! grep -q 'exclude:' "${NEG}" && grep -q '^  conditions:' "${NEG}"
      else
        sed 's/target\.spec\.replicas/request.object.spec.replicas/' "${SOL}" > "${NEG}" && grep -q 'request\.object\.spec\.replicas' "${NEG}" && ! grep -q 'target\.' "${NEG}"
      fi
      if [ $? -eq 0 ]; then
        q118_apply "Q118n-${v}" "${NEG}"
        NEGM=1; npass=0; nfail=0
        q118_judge "Q118n-${v}-"
        NEGM=0
        [ "${nfail}" -gt 0 ] && ok "음성 ${v}: 같은 채점에서 FAIL ${nfail}건 검출" || ng "음성 ${v}: 같은 채점이 FAIL을 내지 않음"
        step "Q118n-${v}-z" "kubectl delete -f \"\${NEG}\""
        rc_is -eq
      else
        ng "Q118n-${v} 음성 사본을 만들 수 없음(풀이 구조 확인)"
      fi
      rm -f "${NEG:?}"
    done
    echo; echo "초기화: 음성 확인 뒤 처음 상태"
    ( lab_reset ) || ng "음성 확인 뒤 reset 실패"
  fi
elif [ -n "${KCA_Q118_FILE:-}" ]; then
  ng "KCA_Q118_FILE 없음: ${KCA_Q118_FILE}"
else
  echo; echo "SKIP: 문항 풀이 파일 없음(학습자 패키지), KCA-D5-118 판정 생략"
fi
echo; echo "RESULT pass=${pass} fail=${fail}"
echo "실습 리소스는 남겨 둠. 초기화: ./reset.sh"
[ "${fail}" -eq 0 ]
