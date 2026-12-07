#!/usr/bin/env bash
# usage: ./verify.sh
# 시작 상태로 초기화(reset: 정책·Namespace·백업 파일 삭제 → Kyverno v1.18.2·values 3개 → 정책·Deployment·리포트)한 뒤 가이드 전 단계(0~8)·과제를 자동 실행하고 단계별 PASS/FAIL 판정
# 과제 KCA-D2-048: KCA_Q048_FILE=<내 values 파일> ./verify.sh (없으면 exams 풀이, 학습자 패키지에는 없음 → SKIP). 과제 전에 다시 시작 상태로 초기화
set -uo pipefail
. "$(dirname "$0")/lib.sh"
mode_init "${1:-}"
( require_owned_cluster ) || exit 1
ensure_kubeconfig
owned || { echo "STOP: $(owner_hint)"; exit 1; }
export KUBECONFIG="$KCFG"
[ "$(kubectl config current-context)" = "$CTX" ] || { echo "STOP: 전용 kubeconfig context 불일치"; exit 1; }
# 답안 경로: 호출 위치 기준 상대 경로가 있으면 절대 경로로 고정(없으면 실습 폴더 기준)
case "${KCA_Q048_FILE:-}" in ''|/*) ;; *) [ -f "$KCA_Q048_FILE" ] && KCA_Q048_FILE="$PWD/$KCA_Q048_FILE" ;; esac
cd "$LAB_DIR"
echo "초기화: 실습 리소스·백업 파일 삭제, Kyverno $APP0(chart $CHART0)·values 3개, 정책·Deployment·리포트"
( lab_reset ) || { echo "STOP: reset 실패"; exit 1; }

pass=0; fail=0
ok()  { echo "PASS: $1"; pass=$((pass+1)); }
ng()  { echo "FAIL: $1"; fail=$((fail+1)); }
step() { echo; echo "## $1"; echo "\$ $2"; out="$(eval "$2" 2>&1)"; rc=$?; echo "$out"; }
# 캡처한 문자열을 here-string으로 검사(pipefail·SIGPIPE 오판 방지)
expect() { grep -qE -- "$1" <<<"$out" && ok "$1" || ng "$1"; }
reject() { grep -qE -- "$1" <<<"$out" && ng "없어야 함: $1" || ok "없음: $1"; }
count()  { c="$(grep -cE -- "$2" <<<"$out")"; [ "$c" -eq "$1" ] && ok "$1줄: $2" || ng "$1줄 아님($c): $2"; }
rc_is()  { [ "$rc" "$1" 0 ] && ok "exit $rc" || ng "exit $rc"; }
# release revision(helm list -o json): reset의 시작 상태 설치·되돌리기로 1보다 클 수 있어 기준값에서 증가로 판정
rev() { helm list -n kyverno --filter '^kyverno$' -o json 2>/dev/null | grep -oE '"revision":"?[0-9]+' | grep -oE '[0-9]+$'; }
# settle <정규식> <명령>: 컨트롤러 재시작 뒤 상태 반영까지 재시도(2초 간격 최대 60초), 최종 출력은 다음 step이 다시 판정
settle() { for _ in $(seq 1 30); do o="$(eval "$2" 2>&1)"; grep -qE -- "$1" <<<"$o" && return 0; sleep 2; done; echo "WARN: 반영 대기 시간 초과: $2"; }
R=https://kyverno.github.io/kyverno/
# helm list 열 구분은 탭+공백 → [[:space:]]+
HL="^kyverno[[:space:]]+kyverno[[:space:]]+"
ADM="kubectl -n kyverno get deploy kyverno-admission-controller -o jsonpath='{.spec.template.spec.containers[?(@.name==\"kyverno\")].image}{\"\\n\"}ready={.status.readyReplicas}{\"\\n\"}'"
ARGS="kubectl -n kyverno get deploy kyverno-admission-controller -o jsonpath='{range .spec.template.spec.containers[?(@.name==\"kyverno\")].args[*]}{@}{\"\\n\"}{end}' | grep -iE 'exception'"
CRD="kubectl get crd clusterpolicies.kyverno.io -o jsonpath='v1-deprecated={.spec.versions[?(@.name==\"v1\")].deprecated}{\"\\n\"}'"
REP="kubectl -n kca09-app get policyreport -o jsonpath='$REPORT_JP'"
CRDT="charts/crds/templates/kyverno.io/kyverno.io_clusterpolicies.yaml"

r0="$(rev)"; case "$r0" in ''|*[!0-9]*) echo "STOP: helm release revision 확인 실패"; exit 1 ;; esac
# 0: 시작 상태 v1.18.2 · Kubernetes v1.35.8 (적용 전)
step 0a "helm list -n kyverno"
rc_is -eq; expect "${HL}${r0}[[:space:]].*deployed[[:space:]]+kyverno-3.8.2[[:space:]]+v1.18.2"
step 0b "kubectl get nodes"
rc_is -eq; expect '[[:space:]]v1.35.8$'
step 0c "$ADM"
rc_is -eq; expect ':v1.18.2$'; expect '^ready=2$'
# 1: 업그레이드 전 정책·리포트 기준값
step 1a "kubectl get -f 10-cpol-require-team.yaml"
rc_is -eq; expect '^kca09-require-team[[:space:]]+true[[:space:]]+true[[:space:]]+True'; reject 'deprecated'
step 1b "kubectl get -f 11-deploy-web.yaml"
rc_is -eq; expect '^web[[:space:]]+1/1'
step 1c "$REP"
rc_is -eq; expect '^web kca09-require-team=fail$'
# 2: 백업(사용자 values·ClusterPolicy)
step 2a "helm get values kyverno -n kyverno -o yaml > backup-values.yaml && cat backup-values.yaml"
rc_is -eq; expect '^admissionController:$'; expect '^  replicas: 2$'; expect '^    enabled: true$'; expect '^    namespace: kca09-exc$'; reject 'USER-SUPPLIED'
step 2b "kubectl get clusterpolicy -o yaml > backup-cpol.yaml && kubectl get -f backup-cpol.yaml"
rc_is -eq; expect '^kca09-require-team[[:space:]]'
# 3: CRD 변경 미리 보기: 클러스터(3.8.2) vs chart 3.9.2 렌더링
step 3a "$CRD"
rc_is -eq; expect '^v1-deprecated=$'
step 3b "helm template kyverno kyverno --repo $R --version 3.9.2 -n kyverno --show-only $CRDT | grep -E '^    (deprecated|name|storage):'"
rc_is -eq; count 2 '^    deprecated: true$'; lines_j="$(sed 's/^ *//' <<<"$out" | tr '\n' ' ' | sed 's/ *$//')"
[ "$lines_j" = "deprecated: true name: v1 storage: true deprecated: true name: v2beta1 storage: false" ] && ok "CRD 렌더링 줄 순서" || ng "CRD 렌더링 줄 순서 (실제: $lines_j)"
# 4: --reuse-values 함정: 3.8.2 values로 3.9.2 템플릿 렌더링 실패 (dry-run, 클러스터 미변경)
step 4a "helm upgrade kyverno kyverno --repo $R --version 3.9.2 -n kyverno --reuse-values --dry-run=server >/dev/null"
rc_is -ne; expect 'nil pointer evaluating interface \{\}\.extraResources'
step 4b "helm list -n kyverno"
rc_is -eq; expect "${HL}${r0}[[:space:]].*deployed[[:space:]]+kyverno-3.8.2"
# 5: 백업 values 파일로 3.9.2 업그레이드 (적용 후, 0 ↔ 5)
step 5 "helm upgrade kyverno kyverno --repo $R --version 3.9.2 -n kyverno -f backup-values.yaml --wait --timeout 10m >/dev/null && helm history kyverno -n kyverno --max 2"
rc_is -eq; expect "^${r0}[[:space:]].*superseded[[:space:]]+kyverno-3.8.2[[:space:]]+v1.18.2"
expect "^$((r0+1))[[:space:]].*deployed[[:space:]]+kyverno-3.9.2[[:space:]]+v1.19.2[[:space:]]+Upgrade complete"
# 6: 업그레이드 결과: 이미지·replica·플래그 유지, CRD 갱신, migrate Job 완료
step 6a "$ADM"
rc_is -eq; expect ':v1.19.2$'; expect '^ready=2$'
step 6b "$ARGS"
rc_is -eq; expect '^--enablePolicyException=true$'; expect '^--exceptionNamespace=kca09-exc$'; reject 'enablePolicyException=false'
step 6c "$CRD"
rc_is -eq; expect '^v1-deprecated=true$'
step 6d "kubectl -n kyverno get job kyverno-migrate-resources -o jsonpath='succeeded={.status.succeeded}{\"\\n\"}'"
rc_is -eq; expect '^succeeded=1$'
# 7: 정책·리포트 유지 (적용 후, 1 ↔ 7)
settle 'web kca09-require-team=fail' "$REP"
step 7a "kubectl wait --for=condition=Ready clusterpolicy/kca09-require-team --timeout=60s >/dev/null && kubectl get clusterpolicy kca09-require-team"
rc_is -eq; expect '^kca09-require-team[[:space:]]+true[[:space:]]+true[[:space:]]+True'; expect '^Warning: kyverno.io/v1 ClusterPolicy is deprecated'
step 7b "$REP"
rc_is -eq; expect '^web kca09-require-team=fail$'
# 8: v1.20(chart 3.10.0)은 레거시 정책이 있으면 렌더링 단계에서 차단 (dry-run, 클러스터 미변경). helm 출력 전체로 종료 코드·차단 사유 판정
step 8a "helm upgrade kyverno kyverno --repo $R --version 3.10.0 -n kyverno --dry-run=server"
rc_is -ne; expect 'Found 1 legacy kyverno.io policy resource'; expect '[-] ClusterPolicy: 1$'; expect 'kca09-require-team$'; expect 'validate-legacy-policies.yaml'
step 8b "helm list -n kyverno"
rc_is -eq; expect "${HL}$((r0+1))[[:space:]].*deployed[[:space:]]+kyverno-3.9.2[[:space:]]+v1.19.2"

# 실습형 문항 KCA-D2-048: 학습자 values 파일(KCA_Q048_FILE) 또는 풀이 파일, 시작 상태에서 백업 → 업그레이드 → 검증 명령 5개
SOL="${KCA_Q048_FILE:-../../exams/items/KCA-D2-048.solution.yaml}"
if [ -f "$SOL" ]; then
  echo; echo "과제 전 초기화: 시작 상태(chart ${CHART0}·values 3개·정책·Deployment·리포트)"
  ( lab_reset ) || { echo "STOP: 과제 전 reset 실패"; echo "RESULT pass=$pass fail=$((fail+1))"; exit 1; }
  q0="$(rev)"; case "$q0" in ''|*[!0-9]*) echo "STOP: 과제 전 helm release revision 확인 실패"; echo "RESULT pass=$pass fail=$((fail+1))"; exit 1 ;; esac
  # 답안 파일 형식: --reuse-values·--set 없이 values 파일 하나(재사용 옵션 금지는 명령 기준이라 판정 밖)
  step Q048 "helm template kyverno kyverno --repo $R --version 3.9.2 -n kyverno -f \"$SOL\" --show-only templates/admission-controller/deployment.yaml | grep -E '^  replicas:|--(enablePolicyException|exceptionNamespace)='"
  rc_is -eq; expect '^  replicas: 2$'; expect '- --enablePolicyException=true$'; expect '- --exceptionNamespace=kca09-exc$'
  step Q048a "helm get values kyverno -n kyverno -o yaml > d2-048-values-before.yaml && kubectl get clusterpolicy -o yaml > d2-048-cpol-backup.yaml"
  rc_is -eq
  step Q048b "helm upgrade kyverno kyverno --repo $R --version 3.9.2 -n kyverno -f \"$SOL\" --wait --timeout 10m >/dev/null"
  rc_is -eq
  step Q048c "helm list -n kyverno --filter '^kyverno\$' -o yaml"
  rc_is -eq; expect '^(- |  )chart: kyverno-3.9.2$'; expect '^(- |  )app_version: v1.19.2$'; expect '^(- |  )status: deployed$'; expect "^(- |  )revision: \"?$((q0+1))\"?$"
  step Q048d "kubectl -n kyverno rollout status deploy/kyverno-admission-controller --timeout=180s >/dev/null && kubectl -n kyverno get deploy kyverno-admission-controller -o jsonpath='ready={.status.readyReplicas}{\"\\n\"}{range .spec.template.spec.containers[?(@.name==\"kyverno\")].args[*]}{@}{\"\\n\"}{end}'"
  rc_is -eq; expect '^ready=2$'; expect '^--enablePolicyException=true$'; expect '^--exceptionNamespace=kca09-exc$'; reject '^--enablePolicyException=false$'
  step Q048e "$CRD"
  rc_is -eq; expect '^v1-deprecated=true$'
  settle 'web kca09-require-team=fail' "$REP"
  step Q048f "kubectl wait clusterpolicy/kca09-require-team --for=condition=Ready --timeout=60s >/dev/null && kubectl get clusterpolicy kca09-require-team -o jsonpath='ready={.status.conditions[?(@.type==\"Ready\")].status}{\"\\n\"}' && $REP"
  rc_is -eq; expect '^ready=True$'; expect '^web kca09-require-team=fail$'
  step Q048g "grep -l 'name: kca09-require-team' d2-048-cpol-backup.yaml; grep -l 'namespace: kca09-exc' d2-048-values-before.yaml"
  rc_is -eq; expect '^d2-048-cpol-backup.yaml$'; expect '^d2-048-values-before.yaml$'
  # 문항 해설 확인(렌더링만): values 파일에서 features·admissionController를 빼면 기본값으로 돌아감
  NOF="$(mktemp "${TMPDIR:-/tmp}/kca09-q048.XXXXXX")"
  printf '%s\n' 'admissionController:' '  replicas: 2' > "$NOF"
  step Q048n1 "helm template kyverno kyverno --repo $R --version 3.9.2 -n kyverno -f \"$NOF\" --show-only templates/admission-controller/deployment.yaml | grep -E -- '--enablePolicyException='"
  rc_is -eq; expect '- --enablePolicyException=false$'
  printf '%s\n' 'features:' '  policyExceptions:' '    enabled: true' '    namespace: kca09-exc' > "$NOF"
  step Q048n2 "helm template kyverno kyverno --repo $R --version 3.9.2 -n kyverno -f \"$NOF\" --show-only templates/admission-controller/deployment.yaml | grep -E '^  replicas:'"
  rc_is -eq; expect '^  replicas: ?$'
  rm -f "${NOF:?}"
elif [ -n "${KCA_Q048_FILE:-}" ]; then
  ng "KCA_Q048_FILE 없음: $KCA_Q048_FILE"
else
  echo; echo "SKIP: 문항 풀이 파일 없음(학습자 패키지), KCA-D2-048 판정 생략"
fi
echo; echo "RESULT pass=$pass fail=$fail"
echo "실습 리소스는 남겨 둠(Kyverno $APP). 시작 상태로 되돌리기: ./reset.sh"
[ "$fail" -eq 0 ]
