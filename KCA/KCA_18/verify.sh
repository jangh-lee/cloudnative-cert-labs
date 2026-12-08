#!/usr/bin/env bash
# usage: ./verify.sh
# 실습 리소스를 초기화(reset: 실습·과제 정책, 정책이 만든 ConfigMap·Secret, 실습 ClusterRole·Namespace 삭제 후 시작 상태)한 뒤 가이드 전 단계(0~10)·과제를 자동 실행하고 단계별 PASS/FAIL 판정
# 과제 KCA-D5-057: KCA_Q057_FILE=<내 답안 YAML> ./verify.sh (없으면 exams 풀이, 학습자 패키지에는 없음 → SKIP)
set -uo pipefail
. "$(dirname "$0")/lib.sh"
mode_init "${1:-}"
( require_owned_cluster ) || exit 1
ensure_kubeconfig
owned || { echo "STOP: $(owner_hint)"; exit 1; }
export KUBECONFIG="$KCFG"
[ "$(kubectl config current-context)" = "$CTX" ] || { echo "STOP: 전용 kubeconfig context 불일치"; exit 1; }
# 답안 경로: 호출 위치 기준 → 실습 폴더 기준 순으로 찾아 절대 경로로 고정
case "${KCA_Q057_FILE:-}" in
  ''|/*) ;;
  *) if [ -f "$KCA_Q057_FILE" ]; then KCA_Q057_FILE="$PWD/$KCA_Q057_FILE"; elif [ -f "$LAB_DIR/$KCA_Q057_FILE" ]; then KCA_Q057_FILE="$LAB_DIR/$KCA_Q057_FILE"; fi ;;
esac
if [ -n "${KCA_Q057_FILE:-}" ] && [ ! -f "$KCA_Q057_FILE" ]; then echo "STOP: KCA_Q057_FILE 없음: $KCA_Q057_FILE (실습 판정 전 중단)"; exit 1; fi
# 답안 구조(reset 전): ClusterPolicy 문서 1개, 이름 kca18-clone-settings → apply·delete 대상이 과제 정책으로 한정
if [ -n "${KCA_Q057_FILE:-}" ]; then
  qa="$(grep -E '^apiVersion:' "$KCA_Q057_FILE" | tr -d ' "\r' | tr '\n' ' ')"
  qk="$(grep -E '^kind:' "$KCA_Q057_FILE" | tr -d ' "\r' | tr '\n' ' ')"
  qn="$(grep -E '^  name:' "$KCA_Q057_FILE" | tr -d ' "\r' | tr '\n' ' ')"
  [ "$qa" = "apiVersion:kyverno.io/v1 " ] && [ "$qk" = "kind:ClusterPolicy " ] \
    || { echo "STOP: 답안은 kyverno.io/v1 ClusterPolicy 문서 1개만(현재: ${qa:-apiVersion 없음}/${qk:-kind 없음})"; exit 1; }
  [ "$qn" = "name:kca18-clone-settings " ] || { echo "STOP: 답안 정책 이름은 kca18-clone-settings(현재: ${qn:-없음})"; exit 1; }
fi
cd "$LAB_DIR"
echo "초기화: 실습·과제 정책, 생성 리소스, 실습 ClusterRole·Namespace 삭제 → 시작 상태"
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
# same "<기대>": deprecated 경고를 뺀 출력 전체가 기대와 같음(줄 순서·개수 포함, 다른 경고는 판정에 남김)
same() { j="$out"; [ "$j" = "$1" ] && ok "출력 = $(tr '\n' '|' <<<"$1")" || ng "출력 = $(tr '\n' '|' <<<"$1") (실제: $(tr '\n' '|' <<<"$j"))"; }
# settle_eq <기대 전체 출력> <명령>: 명령이 성공(종료 0)하고 deprecated 경고를 뺀 출력 전체가 기대와 같을 때까지 재시도(2초 간격 30회 = 60초), 시간 초과면 마지막 응답 기록
#   세 번째 인자 any: 종료 코드와 무관(NotFound를 기다릴 때)
settle_eq() { for _ in $(seq 1 30); do o="$(eval "$2" 2>&1)"; r=$?; { [ "$r" -eq 0 ] || [ "${3:-}" = any ]; } && [ "$(dropw "$o")" = "$1" ] && return 0; sleep 2; done; echo "WARN: 반영 대기 시간 초과: $2"; echo "WARN: 마지막 응답: $(dropw "$o" | tr '\n' '|')"; return 1; }
# 가이드와 같은 명령(steps.json과 같은 문자열)
TS() { echo "kubectl get configmap team-settings -n $1 -o jsonpath='mode={.data.mode} policy={.metadata.labels.generate\\.kyverno\\.io/policy-name}{\"\\n\"}'"; }
MODE() { echo "kubectl get configmap $1 -n $2 -o jsonpath='mode={.data.mode}{\"\\n\"}'"; }
PROF() {
  if [ -n "${2:-}" ]; then echo "kubectl get configmap base-settings -n $1 -o jsonpath='profile={.data.profile} owner={.data.owner}{\"\\n\"}'"
  else echo "kubectl get configmap base-settings -n $1 -o jsonpath='profile={.data.profile}{\"\\n\"}'"; fi
}
WC() { echo "kubectl wait --for=create $1/$2 -n $3 --timeout=60s"; }
PATCH() { echo "kubectl patch configmap $1 -n $2 --type merge -p '{\"data\":{\"$3\":\"$4\"}}'"; }
NSLIST="kubectl get namespace -l lecture.kca/lab=kca18 -o jsonpath='{range .items[*]}{.metadata.name} clone={.metadata.labels.lecture\\.kca/clone}{\"\\n\"}{end}'"
BG=system:serviceaccount:kyverno:kyverno-background-controller
CANI_CM="kubectl auth can-i create configmaps -A --as=$BG"
CANI_S="kubectl auth can-i get secrets -A --as=$BG"
SECJ="kubectl get secret app-token -n kca18-app-a -o jsonpath='{.metadata.name} type={.type} policy={.metadata.labels.generate\\.kyverno\\.io/policy-name}{\"\\n\"}'"
# papply <단계> <파일> <정책> <created|configured>: 정책 적용 → Ready 대기(가이드와 같은 두 명령)
papply() {
  step "$1p" "kubectl apply -f $2"
  rc_is -eq; same "clusterpolicy.kyverno.io/$3 $4"
  step "$1w" "kubectl wait --for=condition=Ready clusterpolicy/$3 --timeout=60s"
  rc_is -eq; same "clusterpolicy.kyverno.io/$3 condition met"
}
nf() { rc_is -ne; expect "^Error from server \\(NotFound\\): configmaps \"$1\" not found\$"; }

# 0: 정책 없음 → 새 Namespace에 ConfigMap 없음 (적용 전)
step 0a "kubectl get clusterpolicy"
rc_is -eq; expect '^No resources found'
# 실습 외 ClusterPolicy가 있으면 generate 결과가 섞여 이후 판정이 무의미
grep -q '^No resources found' <<<"$out" || { echo "STOP: 실습 외 ClusterPolicy 존재(reset 대상 아님), 확인 후 다시 실행"; echo "RESULT pass=$pass fail=$((fail+1))"; exit 1; }
step 0b "$NSLIST"
rc_is -eq; same "kca18-old clone=true
kca18-plain clone=
kca18-src clone="
step 0c "kubectl apply -f 02-ns-team-a.yaml && sleep 5"
rc_is -eq; same "namespace/kca18-team-a created"
step 0d "kubectl get configmap team-settings -n kca18-team-a"
nf team-settings

# 1: data 정책 → 새 Namespace만 생성 (적용 후, 0 ↔ 1)
papply 1 11-cpol-data.yaml kca18-gen-data created
step 1b "kubectl apply -f 03-ns-team-b.yaml && $(WC configmap team-settings kca18-team-b)"
rc_is -eq; same "namespace/kca18-team-b created
configmap/team-settings condition met"
step 1c "$(TS kca18-team-b)"
rc_is -eq; same "mode=standard policy=kca18-gen-data"
step 1d "kubectl get configmap team-settings -n kca18-team-a"
nf team-settings
# 2: generateExisting → 기존 Namespace에도 생성 (적용 후, 1 ↔ 2)
papply 2 12-cpol-data-existing.yaml kca18-gen-data configured
step 2b "$(WC configmap team-settings kca18-team-a)"
rc_is -eq; same "configmap/team-settings condition met"
step 2c "$(TS kca18-team-a)"
rc_is -eq; same "mode=standard policy=kca18-gen-data"

# 3: synchronize false → 직접 수정 유지 (적용 전)
step 3a "$(PATCH team-settings kca18-team-b mode changed) && sleep 5"
rc_is -eq; same "configmap/team-settings patched"
step 3b "$(MODE team-settings kca18-team-b)"
rc_is -eq; same "mode=changed"
# 4: synchronize true → 직접 수정 되돌림 (적용 후, 3 ↔ 4)
papply 4 13-cpol-data-sync.yaml kca18-gen-sync created
step 4b "kubectl apply -f 04-ns-sync-a.yaml && $(WC configmap sync-settings kca18-sync-a)"
rc_is -eq; same "namespace/kca18-sync-a created
configmap/sync-settings condition met"
step 4c "$(PATCH sync-settings kca18-sync-a mode changed)"
rc_is -eq; same "configmap/sync-settings patched"
step 4d "kubectl wait --for=jsonpath='{.data.mode}'=standard configmap/sync-settings -n kca18-sync-a --timeout=60s"
rc_is -eq; same "configmap/sync-settings condition met"
step 4e "$(MODE sync-settings kca18-sync-a)"
rc_is -eq; same "mode=standard"
# 5: 정책 삭제(orphan 기본 false) → downstream 삭제 (적용 전)
step 5a "kubectl delete -f 13-cpol-data-sync.yaml && sleep 5"
rc_is -eq; same 'clusterpolicy.kyverno.io "kca18-gen-sync" deleted'
settle_eq 'Error from server (NotFound): configmaps "sync-settings" not found' "kubectl get configmap sync-settings -n kca18-sync-a" any || ng "5단계 downstream 삭제 대기 초과"
step 5b "kubectl get configmap sync-settings -n kca18-sync-a"
nf sync-settings
# 6: orphanDownstreamOnPolicyDelete true → 정책 삭제 뒤에도 유지 (적용 후, 5 ↔ 6)
papply 6 14-cpol-data-sync-orphan.yaml kca18-gen-sync created
step 6b "kubectl apply -f 05-ns-sync-b.yaml && $(WC configmap sync-settings kca18-sync-b)"
rc_is -eq; same "namespace/kca18-sync-b created
configmap/sync-settings condition met"
step 6c "kubectl delete -f 14-cpol-data-sync-orphan.yaml && sleep 5"
rc_is -eq; same 'clusterpolicy.kyverno.io "kca18-gen-sync" deleted'
# 5단계 대기 시간만큼 더 기다린 뒤에도 남는지
sleep 10
step 6d "$(MODE sync-settings kca18-sync-b)"
rc_is -eq; same "mode=standard"

# 7: clone, synchronize false → 원본 변경 미전파 (적용 전)
papply 7 15-cpol-clone.yaml kca18-gen-clone created
step 7b "kubectl apply -f 06-ns-clone-a.yaml && $(WC configmap base-settings kca18-clone-a)"
rc_is -eq; same "namespace/kca18-clone-a created
configmap/base-settings condition met"
step 7c "$(PROF kca18-clone-a owner)"
rc_is -eq; same "profile=safe owner=platform"
step 7d "$(PATCH base-settings kca18-src profile strict) && sleep 5"
rc_is -eq; same "configmap/base-settings patched"
step 7e "$(PROF kca18-clone-a)"
rc_is -eq; same "profile=safe"
# 8: clone, synchronize true → 원본 변경 전파 (적용 후, 7 ↔ 8)
papply 8 16-cpol-clone-sync.yaml kca18-gen-clone configured
step 8b "kubectl apply -f 07-ns-clone-b.yaml && $(WC configmap base-settings kca18-clone-b)"
rc_is -eq; same "namespace/kca18-clone-b created
configmap/base-settings condition met"
step 8c "$(PROF kca18-clone-b)"
rc_is -eq; same "profile=strict"
step 8d "$(PATCH base-settings kca18-src profile locked)"
rc_is -eq; same "configmap/base-settings patched"
step 8e "kubectl wait --for=jsonpath='{.data.profile}'=locked configmap/base-settings -n kca18-clone-b --timeout=60s"
rc_is -eq; same "configmap/base-settings condition met"
step 8f "$(PROF kca18-clone-b)"
rc_is -eq; same "profile=locked"

# 9: background controller Secret 권한 없음 → 정책 생성 거부 (적용 전)
step 9a "kubectl apply -f 08-secret-source.yaml"
rc_is -eq; same "secret/app-token created"
# 전제: 실습 ClusterRole·Secret 정책 없음
step 9x "kubectl get clusterrole -l lecture.kca/lab=kca18 -o name; kubectl get clusterrole kca18:bg-secrets --ignore-not-found -o name; kubectl get clusterpolicy kca18-gen-secret --ignore-not-found -o name"
reject 'kca18'
step 9b "$CANI_CM"
rc_is -eq; same "yes"
step 9c "$CANI_S"
rc_is -ne; same "no"
step 9d "kubectl apply -f 17-cpol-clone-secret.yaml"
rc_is -ne; expect 'admission webhook "validate-policy\.kyverno\.svc" denied the request'
expect 'path: spec\.rules\[0\]\.generate'
expect 'kyverno-background-controller requires permissions get,create,patch for resource v1/Secret'
reject 'kca18-gen-secret (created|configured)'
# 10: aggregate ClusterRole → 같은 정책 생성 → 새 Namespace에 Secret 복제 (적용 후, 9 ↔ 10)
step 10r "kubectl apply -f 09-clusterrole-bg-secrets.yaml && sleep 3"
rc_is -eq; same "clusterrole.rbac.authorization.k8s.io/kca18:bg-secrets created"
settle_eq "yes" "$CANI_S" || ng "10단계 ClusterRole 집계 반영 대기 초과"
step 10b "$CANI_S"
rc_is -eq; same "yes"
settle_eq "clusterpolicy.kyverno.io/kca18-gen-secret created (server dry run)" "kubectl apply --dry-run=server --request-timeout=10s -f 17-cpol-clone-secret.yaml" || ng "10단계 정책 검증 반영 대기 초과"
papply 10 17-cpol-clone-secret.yaml kca18-gen-secret created
step 10c "kubectl apply -f 10-ns-app-a.yaml && $(WC secret app-token kca18-app-a)"
rc_is -eq; same "namespace/kca18-app-a created
secret/app-token condition met"
step 10d "$SECJ"
rc_is -eq; same "app-token type=Opaque policy=kca18-gen-secret"
step 10e "kubectl get clusterpolicy -l lecture.kca/lab=kca18 -o name | LC_ALL=C sort"
rc_is -eq; same "clusterpolicy.kyverno.io/kca18-gen-clone
clusterpolicy.kyverno.io/kca18-gen-data
clusterpolicy.kyverno.io/kca18-gen-secret"

# 실습형 문항 KCA-D5-057: 학습자 답안(KCA_Q057_FILE) 또는 풀이 파일 판정, 시작 상태(reset)에서 시작
SOL="${KCA_Q057_FILE:-../../exams/items/KCA-D5-057.solution.yaml}"
# 문항 검증 명령 5개(문항 원문 그대로, $·따옴표가 많아 quoted heredoc으로 보관)
Q1="$(cat <<'C'
kubectl wait clusterpolicy/kca18-clone-settings --for=condition=Ready --timeout=60s >/dev/null && kubectl get clusterpolicy kca18-clone-settings -o jsonpath='{.metadata.name} lab={.metadata.labels.lecture\.kca/lab}{"\n"}{range .spec.rules[*]}{.name} kinds={.match.any[0].resources.kinds} sel={.match.any[0].resources.selector.matchLabels} existing={.generate.generateExisting} sync={.generate.synchronize} target={.generate.kind}/{.generate.name} ns={.generate.namespace} src={.generate.clone.namespace}/{.generate.clone.name}{"\n"}{end}'
C
)"
Q2="$(cat <<'C'
ok=0; for i in $(seq 1 30); do out=$(kubectl -n kca18-old get configmap base-settings -o jsonpath='{.data.profile} {.metadata.labels.generate\.kyverno\.io/policy-name}' 2>&1); if [ "$out" = "safe kca18-clone-settings" ]; then ok=1; break; fi; sleep 2; done; echo "old=$out"; [ "$ok" = 1 ]
C
)"
Q3="$(cat <<'C'
kubectl apply -f - >/dev/null <<'Y' && kubectl -n kca18-new wait --for=create configmap/base-settings --timeout=60s >/dev/null && kubectl -n kca18-new get configmap base-settings -o jsonpath='new={.data.profile} {.data.owner}{"\n"}'
apiVersion: v1
kind: Namespace
metadata:
  name: kca18-new
  labels:
    lecture.kca/clone: "true"
Y
C
)"
Q4="$(cat <<'C'
if kubectl -n kca18-src patch configmap base-settings --type merge -p '{"data":{"profile":"strict"}}' >/dev/null; then ok=0; for i in $(seq 1 30); do out=$(kubectl -n kca18-new get configmap base-settings -o jsonpath='{.data.profile}' 2>&1); if [ "$out" = strict ]; then ok=1; break; fi; sleep 2; done; echo "synced=$out"; [ "$ok" = 1 ]; else echo "patch-failed"; false; fi
C
)"
Q5="$(cat <<'C'
echo "plain=[$(kubectl -n kca18-plain get configmap base-settings --ignore-not-found -o name 2>&1)]"; echo "gen=[$(kubectl get configmap -A -l generate.kyverno.io/policy-name=kca18-clone-settings --no-headers -o custom-columns=NS:.metadata.namespace 2>&1 | paste -sd, -)]"
C
)"
q057_check() {
  step "$1a" "$Q1"
  rc_is -eq
  same 'kca18-clone-settings lab=kca18
clone-base kinds=["Namespace"] sel={"lecture.kca/clone":"true"} existing=true sync=true target=ConfigMap/base-settings ns={{request.object.metadata.name}} src=kca18-src/base-settings'
  step "$1b" "$Q2"
  rc_is -eq; same "old=safe kca18-clone-settings"
  step "$1c" "$Q3"
  rc_is -eq; same "new=safe platform"
  step "$1d" "$Q4"
  rc_is -eq; same "synced=strict"; reject 'patch-failed'
  step "$1e" "$Q5"
  rc_is -eq; same "plain=[]
gen=[kca18-new,kca18-old]"
}
# 과제 뒤 정리(문항 해설): 정책 삭제, kca18-new 삭제, 원본 profile safe 복구, 남은 복제본 전 Namespace 삭제(clone+sync는 정책 삭제 뒤 background controller가 비동기로 지움: 처리 전 잔여·음성 사본 정리 포함)
q057_clean() {
  step "$1z" "kubectl delete -f \"$2\" --ignore-not-found && kubectl delete namespace kca18-new --ignore-not-found --wait=true && $(PATCH base-settings kca18-src profile safe) && kubectl delete configmap -A -l generate.kyverno.io/policy-name=kca18-clone-settings"
  rc_is -eq
}
if [ -f "$SOL" ]; then
  echo; echo "초기화: 과제 시작 상태(Namespace kca18-src·kca18-old·kca18-plain, 정책 없음)"
  ( lab_reset ) || { echo "STOP: 과제 전 reset 실패"; exit 1; }
  step Q057 "kubectl apply -f \"\$SOL\""
  rc_is -eq; expect '^clusterpolicy.kyverno.io/kca18-clone-settings (created|configured|unchanged)$'
  qrc=$rc
  if [ "$qrc" -eq 0 ]; then
    q057_check Q057
  else
    ng "Q057 답안 적용 실패, 과제 판정 생략"
  fi
  if [ "$qrc" -eq 0 ]; then
    # 추가(문항 명령 밖): 정책 라벨
    step Q057l "kubectl get clusterpolicy -l lecture.kca/lab=kca18 -o name"
    rc_is -eq; same "clusterpolicy.kyverno.io/kca18-clone-settings"
  fi
  # 추가(풀이 파일일 때만, KCA-D5-052 B 실측): clone + synchronize, orphan 생략 정책 삭제 → 복제본 삭제(비동기, 최대 60초)
  #   학습자 답안은 orphanDownstreamOnPolicyDelete: true여도 과제 조건을 만족하므로 판정하지 않음
  if [ "$qrc" -eq 0 ] && [ -z "${KCA_Q057_FILE:-}" ]; then
    step Q057x "kubectl delete -f \"\$SOL\""
    rc_is -eq; same 'clusterpolicy.kyverno.io "kca18-clone-settings" deleted'
    # -o name은 결과가 없으면 빈 출력("No resources found" 안내 없음)
    t0=$SECONDS
    if settle_eq "" "kubectl get configmap -A -l generate.kyverno.io/policy-name=kca18-clone-settings -o name"; then echo "복제본 삭제 확인: 정책 삭제 후 약 $((SECONDS-t0))초"; else ng "Q057x 정책 삭제 뒤 복제본 삭제 대기 초과"; fi
    step Q057y "kubectl get configmap -A -l generate.kyverno.io/policy-name=kca18-clone-settings -o name"
    rc_is -eq; same ""
    step Q057y2 "kubectl -n kca18-old get configmap base-settings; kubectl -n kca18-new get configmap base-settings"
    rc_is -ne; same 'Error from server (NotFound): configmaps "base-settings" not found
Error from server (NotFound): configmaps "base-settings" not found'
  fi
  q057_clean Q057 "$SOL"
  step Q057c "kubectl get configmap -A -l generate.kyverno.io/policy-name=kca18-clone-settings -o name"
  rc_is -eq; reject '^configmap/'
  # 음성(풀이 파일일 때만, 판정 기준 점검): generateExisting 없음 → 2번 실패, synchronize 없음 → 4번 실패, selector 없음 → 5번 실패
  if [ -z "${KCA_Q057_FILE:-}" ]; then
    for v in noexist nosync nosel; do
      case "$v" in
        noexist) SED='/^ +generateExisting: true$/d' ;;
        nosync)  SED='/^ +synchronize: true$/d' ;;
        nosel)   SED='/^ +(selector:|matchLabels:|lecture\.kca\/clone: "true")$/d' ;;
      esac
      NEG="$(mktemp "${TMPDIR:-/tmp}/kca18-q057-XXXXXX")" || { ng "Q057n 임시 파일 생성 실패"; continue; }
      if sed -E "$SED" "$SOL" > "$NEG" && ! cmp -s "$SOL" "$NEG"; then
        echo; echo "초기화: 음성 확인($v) 시작 상태"
        ( lab_reset ) || { rm -f "${NEG:?}"; echo "STOP: 음성 확인 전 reset 실패"; exit 1; }
        step "Q057n-$v" "kubectl apply -f \"\$NEG\" && kubectl wait --for=condition=Ready clusterpolicy/kca18-clone-settings --timeout=60s"
        rc_is -eq
        case "$v" in
          noexist)
            step "Q057n-$v-b" "$Q2"
            rc_is -ne; same 'old=Error from server (NotFound): configmaps "base-settings" not found' ;;
          nosync)
            step "Q057n-$v-c" "$Q3"
            rc_is -eq; same "new=safe platform"
            step "Q057n-$v-d" "$Q4"
            rc_is -ne; same "synced=safe" ;;
          nosel)
            step "Q057n-$v-w" "$(WC configmap base-settings kca18-plain)"
            rc_is -eq
            step "Q057n-$v-e" "$Q5"
            rc_is -eq; expect '^plain=\[configmap/base-settings\]$'; reject '^gen=\[kca18-new,kca18-old\]$' ;;
        esac
        q057_clean "Q057n-$v" "$NEG"
      else
        ng "Q057n-$v 음성 사본을 만들 수 없음(풀이 구조 확인)"
      fi
      rm -f "${NEG:?}"
    done
  fi
elif [ -n "${KCA_Q057_FILE:-}" ]; then
  ng "KCA_Q057_FILE 없음: $KCA_Q057_FILE"
else
  echo; echo "SKIP: 문항 풀이 파일 없음(학습자 패키지), KCA-D5-057 판정 생략"
fi
echo; echo "RESULT pass=$pass fail=$fail"
echo "실습 리소스는 남겨 둠. 초기화: ./reset.sh"
[ "$fail" -eq 0 ]
