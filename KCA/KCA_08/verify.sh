#!/usr/bin/env bash
# usage: ./verify.sh
# 실습 리소스를 초기화(reset: 정책·Namespace 삭제, Kyverno values 기본값 = replica 1)한 뒤 가이드 전 단계(0~8)·과제를 자동 실행하고 단계별 PASS/FAIL 판정
# 과제 KCA-D2-038: KCA_Q038_FILE=<내 values YAML> ./verify.sh (없으면 exams 풀이, 학습자 패키지에는 없음 → SKIP)
set -uo pipefail
. "$(dirname "$0")/lib.sh"
mode_init "${1:-}"
( require_owned_cluster ) || exit 1
ensure_kubeconfig
owned || { echo "STOP: $(owner_hint)"; exit 1; }
export KUBECONFIG="$KCFG"
[ "$(kubectl config current-context)" = "$CTX" ] || { echo "STOP: 전용 kubeconfig context 불일치"; exit 1; }
# 답안 경로: 호출 위치 기준 상대 경로가 있으면 절대 경로로 고정(없으면 실습 폴더 기준)
case "${KCA_Q038_FILE:-}" in ''|/*) ;; *) [ -f "$KCA_Q038_FILE" ] && KCA_Q038_FILE="$PWD/$KCA_Q038_FILE" ;; esac
cd "$LAB_DIR"
echo "초기화: 실습 정책·Namespace 삭제, Kyverno values 기본값(replica 1), 빈 Namespace"
( lab_reset ) || { echo "STOP: reset 실패"; exit 1; }

pass=0; fail=0
ok()  { echo "PASS: $1"; pass=$((pass+1)); }
ng()  { echo "FAIL: $1"; fail=$((fail+1)); }
step() { echo; echo "## $1"; echo "\$ $2"; out="$(eval "$2" 2>&1)"; rc=$?; echo "$out"; }
expect() { printf '%s\n' "$out" | grep -qE -- "$1" && ok "$1" || ng "$1"; }
reject() { printf '%s\n' "$out" | grep -qE -- "$1" && ng "없어야 함: $1" || ok "없음: $1"; }
# count <n> <정규식>: 일치 줄 수(grep -c는 0줄일 때 rc 1이라 awk로 셈)
count()  { c="$(printf '%s\n' "$out" | awk -v p="$2" '$0 ~ p {n++} END {print n+0}')"; [ "$c" -eq "$1" ] && ok "$1줄: $2" || ng "$1줄 아님($c): $2"; }
rc_is()  { [ "$rc" "$1" 0 ] && ok "exit $rc" || ng "exit $rc"; }
# lines_are "<기대>": 출력 줄을 공백으로 이은 값이 기대와 같음(순서 포함, 줄 앞뒤 공백 무시)
lines_are() { j="$(printf '%s\n' "$out" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//' | tr '\n' ' ' | sed 's/ *$//')"; [ "$j" = "$1" ] && ok "줄 순서: $1" || ng "줄 순서: $1 (실제: $j)"; }
# release revision(helm list -o json): reset의 values 초기화 upgrade로 1보다 클 수 있어 기준값에서 증가로 판정
rev() { helm list -n kyverno -f '^kyverno$' -o json 2>/dev/null | grep -oE '"revision":"?[0-9]+' | grep -oE '[0-9]+$'; }
# 재시도: Lease·EndpointSlice·webhook 구성 반영까지 2초 간격, 전체 60초 마감(SECONDS 기준). 시간 초과면 WARN과 rc 1, 최종 판정은 다음 step
# settle <정규식> <명령>: 출력에 정규식 줄이 있을 때까지
settle() { end=$((SECONDS+60)); while :; do o="$(eval "$2" 2>&1)"; printf '%s\n' "$o" | grep -qE -- "$1" && return 0; [ "$SECONDS" -lt "$end" ] || break; sleep 2; done; echo "WARN: 반영 대기 시간 초과: $2"; return 1; }
# settle_n <n> <정규식> <명령>: 명령 성공 + 일치 줄이 정확히 n개
settle_n() { end=$((SECONDS+60)); while :; do o="$(eval "$3" 2>&1)" && [ "$(printf '%s\n' "$o" | awk -v p="$2" '$0 ~ p {n++} END {print n+0}')" -eq "$1" ] && return 0; [ "$SECONDS" -lt "$end" ] || break; sleep 2; done; echo "WARN: 반영 대기 시간 초과: $3"; return 1; }
# settle_eq <기대> <명령>: 명령 성공 + 출력 전체(줄 앞뒤 공백 제거, 공백으로 이음)가 기대와 같음
settle_eq() { end=$((SECONDS+60)); while :; do o="$(eval "$2" 2>&1)" && [ "$(printf '%s\n' "$o" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//' | tr '\n' ' ' | sed 's/ *$//')" = "$1" ] && return 0; [ "$SECONDS" -lt "$end" ] || break; sleep 2; done; echo "WARN: 반영 대기 시간 초과: $2"; return 1; }
R=https://kyverno.github.io/kyverno/
SEL='app.kubernetes.io/instance=kyverno,app.kubernetes.io/part-of=kyverno'
DEP="kubectl -n kyverno get deploy -l $SEL --sort-by=.metadata.name -o custom-columns=NAME:.metadata.name,REPLICAS:.spec.replicas,READY:.status.readyReplicas"
PDB="kubectl -n kyverno get pdb -l $SEL --sort-by=.metadata.name -o custom-columns=NAME:.metadata.name,MIN-AVAILABLE:.spec.minAvailable,ALLOWED:.status.disruptionsAllowed"
LEASES="kyverno kyverno-background-controller kyverno-cleanup-controller kyverno-reports-controller"
G="'^# Source: kyverno/templates/[a-z-]+/(deployment|poddisruptionbudget).yaml|^  (replicas|minAvailable):'"
HT="helm template kyverno kyverno --repo $R --version 3.9.2 -n kyverno"
MAP="for l in $LEASES; do h=\$(kubectl -n kyverno get lease \"\$l\" -o jsonpath='{.spec.holderIdentity}'); echo \"\$l -> \$(kubectl -n kyverno get pod \"\$h\" -o jsonpath='{.metadata.labels.app\\.kubernetes\\.io/component}')\"; done"
WH="kubectl get validatingwebhookconfiguration kyverno-resource-validating-webhook-cfg -o jsonpath='{range .webhooks[*]}{.name}={.failurePolicy}{\"\\n\"}{end}'"
EPS="kubectl -n kyverno get endpointslice -l kubernetes.io/service-name=kyverno-svc -o jsonpath='{range .items[*].endpoints[*]}{.targetRef.name}{\" ready=\"}{.conditions.ready}{\"\\n\"}{end}'"
HOLDER="kubectl -n kyverno get lease kyverno-reports-controller -o jsonpath='{.spec.holderIdentity}'"
# 정책 webhook 응답 대기(Pod 교체 뒤): 서버 dry-run이 정책 판정을 돌려줄 때까지
CM_DRY="kubectl apply --dry-run=server --request-timeout=10s -f 20-cm-no-team.yaml"
D_ALL='^kyverno-(admission|background|cleanup|reports)-controller[[:space:]]'

r0="$(rev)"; case "$r0" in ''|*[!0-9]*) echo "STOP: helm release revision 확인 실패"; exit 1 ;; esac
# 0: 기본 values → 컨트롤러 1개씩, PDB 없음, Lease holder = 각 컨트롤러 Pod (적용 전)
step 0a "$DEP"
rc_is -eq; count 4 "${D_ALL}+1[[:space:]]+1\$"
step 0b "kubectl -n kyverno get pdb"
expect '^No resources found in kyverno namespace\.$'
settle_eq 'kyverno -> admission-controller kyverno-background-controller -> background-controller kyverno-cleanup-controller -> cleanup-controller kyverno-reports-controller -> reports-controller' "$MAP"
step 0c "kubectl -n kyverno get lease $LEASES -o custom-columns=NAME:.metadata.name,HOLDER:.spec.holderIdentity"
rc_is -eq; expect '^kyverno[[:space:]]+kyverno-admission-controller-[a-z0-9]+-[a-z0-9]+$'
for c in background cleanup reports; do expect "^kyverno-$c-controller[[:space:]]+kyverno-$c-controller-[a-z0-9]+-[a-z0-9]+\$"; done
# 1: 렌더링만(클러스터 미변경): replicas·PDB
step 1a "$HT | grep -E $G"
rc_is -eq; count 4 '^  replicas: ?$'; reject 'poddisruptionbudget'
step 1b "$HT -f 01-values-ha.yaml | grep -E $G"
rc_is -eq
lines_are "# Source: kyverno/templates/admission-controller/poddisruptionbudget.yaml minAvailable: 1 # Source: kyverno/templates/background-controller/poddisruptionbudget.yaml minAvailable: 1 # Source: kyverno/templates/reports-controller/poddisruptionbudget.yaml minAvailable: 1 # Source: kyverno/templates/admission-controller/deployment.yaml replicas: 3 # Source: kyverno/templates/background-controller/deployment.yaml replicas: 2 # Source: kyverno/templates/cleanup-controller/deployment.yaml replicas: # Source: kyverno/templates/reports-controller/deployment.yaml replicas: 2"
# 2: helm upgrade로 HA 적용 (적용 후, 0 ↔ 2)
step 2a "helm upgrade kyverno kyverno --repo $R --version 3.9.2 -n kyverno -f 01-values-ha.yaml --wait --timeout 10m >/dev/null && helm list -n kyverno"
rc_is -eq; expect "^kyverno[[:space:]]+kyverno[[:space:]]+$((r0+1))[[:space:]].*deployed[[:space:]]+kyverno-3\.9\.2[[:space:]]+v1\.19\.2"
step 2b "$DEP"
rc_is -eq
# 공백 폭 차이 없이 비교: 열을 한 칸 공백으로 정규화
j="$(printf '%s\n' "$out" | awk '{$1=$1; print}' | tr '\n' ' ' | sed 's/ *$//')"
[ "$j" = "NAME REPLICAS READY kyverno-admission-controller 3 3 kyverno-background-controller 2 2 kyverno-cleanup-controller 1 1 kyverno-reports-controller 2 2" ] && ok "Deployment 3·2·1·2" || ng "Deployment 3·2·1·2 (실제: $j)"
settle 'kyverno-admission-controller +1 +2' "$PDB"
step 2c "$PDB"
rc_is -eq
j="$(printf '%s\n' "$out" | awk '{$1=$1; print}' | tr '\n' ' ' | sed 's/ *$//')"
[ "$j" = "NAME MIN-AVAILABLE ALLOWED kyverno-admission-controller 1 2 kyverno-background-controller 1 1 kyverno-reports-controller 1 1" ] && ok "PDB 1/2·1/1·1/1" || ng "PDB (실제: $j)"
# 3: reports controller 2개 Ready, Lease holder 1개 = 각 컨트롤러 Pod
step 3a "kubectl -n kyverno get pods -l app.kubernetes.io/component=reports-controller -o custom-columns=NAME:.metadata.name,READY:.status.containerStatuses[0].ready"
rc_is -eq; count 2 '^kyverno-reports-controller-[a-z0-9]+-[a-z0-9]+[[:space:]]+true$'
settle_eq 'kyverno -> admission-controller kyverno-background-controller -> background-controller kyverno-cleanup-controller -> cleanup-controller kyverno-reports-controller -> reports-controller' "$MAP"
step 3b "$MAP"
lines_are "kyverno -> admission-controller kyverno-background-controller -> background-controller kyverno-cleanup-controller -> cleanup-controller kyverno-reports-controller -> reports-controller"
step 3c "kubectl -n kyverno get lease kyverno-reports-controller -o jsonpath='{.spec.leaseDurationSeconds}{\"\\n\"}'"
rc_is -eq; lines_are "12"
# 4: 리더 Pod 삭제 → 다른 Pod가 holder (적용 후, 3 ↔ 4)
L="$(eval "$HOLDER")"
case "$L" in kyverno-reports-controller-*) ok "리더 기록: $L" ;; *) ng "리더 기록 실패: $L" ;; esac
step 4a "kubectl -n kyverno delete pod \"$L\""
rc_is -eq; expect "^pod \"$L\" deleted"
step 4b "for i in \$(seq 1 30); do N=\$($HOLDER); [ -n \"\$N\" ] && [ \"\$N\" != \"$L\" ] && break; sleep 2; done; echo \"after: \$N\""
expect '^after: kyverno-reports-controller-[a-z0-9]+-[a-z0-9]+$'; reject "^after: $L\$"
N="${out#after: }"
step 4c "kubectl -n kyverno get pod \"$N\" -o jsonpath='{.metadata.labels.app\\.kubernetes\\.io/component} {.status.phase}{\"\\n\"}'"
rc_is -eq; expect '^reports-controller Running$'
# 5: admission controller 3개 모두 kyverno-svc 엔드포인트 Ready, Lease kyverno holder는 그중 하나
settle_n 3 ' ready=true$' "$EPS"
step 5a "$EPS"
rc_is -eq; count 3 '^kyverno-admission-controller-[a-z0-9]+-[a-z0-9]+ ready=true$'; reject 'ready=false'
step 5b "kubectl -n kyverno get lease kyverno -o jsonpath='{.spec.holderIdentity}{\"\\n\"}'"
rc_is -eq
h5="$(printf '%s\n' "$out" | head -1)"
printf '%s\n' "$(eval "$EPS")" | grep -q "^$h5 ready=true\$" && ok "admission 리더 = 엔드포인트 중 하나" || ng "admission 리더 $h5 엔드포인트 없음"
# 6: failurePolicy 생략 → Fail webhook (적용 전), protect-generation-labels는 Kyverno 기본 webhook
settle 'created' "kubectl apply --dry-run=server --request-timeout=10s -f 10-cpol-fail.yaml"
step 6a "kubectl apply -f 10-cpol-fail.yaml && kubectl wait --for=condition=Ready clusterpolicy/kca08-require-team --timeout=60s"
rc_is -eq; expect 'clusterpolicy\.kyverno\.io/kca08-require-team created'; expect 'condition met'
settle_eq 'protect-generation-labels.kyverno.svc=Fail validate.kyverno.svc-fail=Fail' "$WH"
step 6b "$WH"
rc_is -eq; lines_are "protect-generation-labels.kyverno.svc=Fail validate.kyverno.svc-fail=Fail"
# 7: Ignore 정책 추가 → ignore webhook 추가 (적용 후, 6 ↔ 7), L3 실측 순서 fail → ignore
step 7a "kubectl apply -f 11-cpol-ignore.yaml && kubectl wait --for=condition=Ready clusterpolicy/kca08-audit-owner --timeout=60s"
rc_is -eq; expect 'clusterpolicy\.kyverno\.io/kca08-audit-owner created'; expect 'condition met'
settle_eq 'protect-generation-labels.kyverno.svc=Fail validate.kyverno.svc-fail=Fail validate.kyverno.svc-ignore=Ignore' "$WH"
step 7b "$WH"
rc_is -eq; lines_are "protect-generation-labels.kyverno.svc=Fail validate.kyverno.svc-fail=Fail validate.kyverno.svc-ignore=Ignore"
# 8: admission Pod 1개 삭제(종료 대기 없이) 직후에도 남은 Pod가 판정(거부·허용)
settle 'denied the request' "$CM_DRY"
step 8a "P=\$(kubectl -n kyverno get pod -l app.kubernetes.io/component=admission-controller -o jsonpath='{.items[0].metadata.name}'); echo \"\$P\"; kubectl -n kyverno delete pod \"\$P\" --wait=false"
rc_is -eq; expect '^pod "kyverno-admission-controller-[a-z0-9]+-[a-z0-9]+" deleted'
P8="$(printf '%s\n' "$out" | head -1)"
# 지운 Pod는 엔드포인트 ready=true에서 빠짐: 판정 시점에 Ready 엔드포인트 3개 미만
settle_n 0 "^$P8 ready=true\$" "$EPS" && ok "삭제 Pod 엔드포인트 Ready 제외" || ng "삭제 Pod가 엔드포인트 Ready에 남음: $P8"
c8="$(eval "$EPS" | awk '/ ready=true$/ {n++} END {print n+0}')"
[ "$c8" -lt 3 ] && ok "판정 시점 Ready 엔드포인트 ${c8}개(3 미만)" || ng "판정 시점 Ready 엔드포인트 ${c8}개(대체 Pod 이미 Ready)"
# 실제 apply: Pod 삭제 직후 webhook 호출 실패(connection refused·deadline exceeded, L3 실측)면 3초 뒤 최대 4회 재시도(가이드와 같음, WARN 기록)
for t in 1 2 3 4 5; do
  step 8b "kubectl apply -f 20-cm-no-team.yaml"
  printf '%s\n' "$out" | grep -q 'failed calling webhook' || break
  echo "WARN: failed calling webhook ($t회째), 3초 뒤 재시도"; sleep 3
done
rc_is -ne; expect 'admission webhook "validate\.kyverno\.svc-fail" denied the request'; expect 'kca08 ConfigMap에는 team 라벨이 필요하다'; reject 'failed calling webhook'
step 8c "kubectl apply -f 21-cm-team.yaml"
rc_is -eq; expect '^configmap/with-team created$'
step 8d "kubectl -n kyverno rollout status deploy/kyverno-admission-controller --timeout=120s"
rc_is -eq; expect 'successfully rolled out'

# 실습형 문항 KCA-D2-038: 학습자 values(KCA_Q038_FILE) 또는 풀이 파일, 문항 전제(chart 기본 values) 맞추려 reset 뒤 적용
SOL="${KCA_Q038_FILE:-../../exams/items/KCA-D2-038.solution.yaml}"
if [ -f "$SOL" ]; then
  # 렌더링 판정(클러스터 미변경): Deployment replicas 3·2·2·2, PDB 4개 minAvailable 2·1·1·1. 경로는 eval 안에서 변수로만 참조
  step Q038r "$HT -f \"\$SOL\" | grep -E $G"
  rc_is -eq
  lines_are "# Source: kyverno/templates/admission-controller/poddisruptionbudget.yaml minAvailable: 2 # Source: kyverno/templates/background-controller/poddisruptionbudget.yaml minAvailable: 1 # Source: kyverno/templates/cleanup-controller/poddisruptionbudget.yaml minAvailable: 1 # Source: kyverno/templates/reports-controller/poddisruptionbudget.yaml minAvailable: 1 # Source: kyverno/templates/admission-controller/deployment.yaml replicas: 3 # Source: kyverno/templates/background-controller/deployment.yaml replicas: 2 # Source: kyverno/templates/cleanup-controller/deployment.yaml replicas: 2 # Source: kyverno/templates/reports-controller/deployment.yaml replicas: 2"
  echo; echo "과제 전제: reset(실습 정책·Namespace 삭제, chart 기본 values)"
  q0=""
  if ( lab_reset ); then ok "과제 전제 reset"; q0="$(rev)"; else ng "과제 전제 reset 실패, 과제 적용 생략"; fi
  case "$q0" in ''|*[!0-9]*) [ -z "$q0" ] || ng "helm release revision 확인 실패: $q0" ;; *)
  step Q038a "helm upgrade --install kyverno kyverno --repo $R --version 3.9.2 -n kyverno -f \"\$SOL\" --wait"
  rc_is -eq; expect '^STATUS: deployed$'; expect "^REVISION: $((q0+1))\$"
  # rollout 실패가 다음 get 성공에 가려지지 않게 먼저 따로 판정
  step Q038b0 "for d in admission background cleanup reports; do kubectl -n kyverno rollout status deploy/kyverno-\$d-controller --timeout=180s >/dev/null || echo \"rollout 실패: \$d\"; done"
  reject 'rollout 실패'
  step Q038b "for d in admission background cleanup reports; do kubectl -n kyverno rollout status deploy/kyverno-\$d-controller --timeout=180s >/dev/null; done; kubectl -n kyverno get deploy -l $SEL --sort-by=.metadata.name -o jsonpath='{range .items[*]}{.metadata.name}={.status.readyReplicas}{\"\\n\"}{end}'"
  rc_is -eq; lines_are "kyverno-admission-controller=3 kyverno-background-controller=2 kyverno-cleanup-controller=2 kyverno-reports-controller=2"
  step Q038c "kubectl -n kyverno get pdb -l $SEL --sort-by=.metadata.name -o jsonpath='{range .items[*]}{.metadata.name}={.spec.minAvailable}{\"\\n\"}{end}'"
  rc_is -eq; lines_are "kyverno-admission-controller=2 kyverno-background-controller=1 kyverno-cleanup-controller=1 kyverno-reports-controller=1"
  step Q038d "for i in \$(seq 1 30); do h=\$($HOLDER); c=\$(kubectl -n kyverno get pod \"\$h\" -o jsonpath='{.metadata.labels.app\\.kubernetes\\.io/component}' 2>/dev/null); [ \"\$c\" = reports-controller ] && break; sleep 2; done; echo \"\$c\""
  lines_are "reports-controller"
  # values 파일 하나: helm get values에 4개 컨트롤러 키(--set 사용 여부는 판별 불가)
  step Q038e "helm get values kyverno -n kyverno -o json"
  rc_is -eq; for c in admissionController backgroundController cleanupController reportsController; do expect "\"$c\":"; done ;;
  esac
elif [ -n "${KCA_Q038_FILE:-}" ]; then
  ng "KCA_Q038_FILE 없음: $KCA_Q038_FILE"
else
  echo; echo "SKIP: 문항 풀이 파일 없음(학습자 패키지), KCA-D2-038 판정 생략"
fi
echo; echo "RESULT pass=$pass fail=$fail"
echo "실습 리소스·values는 남겨 둠. 초기화: ./reset.sh"
[ "$fail" -eq 0 ]
