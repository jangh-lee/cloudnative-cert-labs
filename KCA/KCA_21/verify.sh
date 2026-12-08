#!/usr/bin/env bash
# usage: ./verify.sh
# 실습 리소스를 초기화(reset: 실습·과제 정책·집계 ClusterRole 삭제, Namespace kca21 다시 생성)한 뒤 가이드 전 단계(0~14)·과제를 자동 실행하고 단계별 PASS/FAIL 판정
# 과제 KCA-D5-088: KCA_Q088_FILE=<내 답안 YAML> ./verify.sh (없으면 exams 풀이, 학습자 패키지에는 없음 → SKIP)
set -uo pipefail
. "$(dirname "$0")/lib.sh"
mode_init "${1:-}"
( require_owned_cluster ) || exit 1
ensure_kubeconfig
owned || { echo "STOP: $(owner_hint)"; exit 1; }
export KUBECONFIG="$KCFG"
[ "$(kubectl config current-context)" = "$CTX" ] || { echo "STOP: 전용 kubeconfig context 불일치"; exit 1; }
# 답안 경로: 호출 위치 기준 → 실습 폴더 기준 순으로 찾아 절대 경로로 고정
case "${KCA_Q088_FILE:-}" in
  ''|/*) ;;
  *) if [ -f "$KCA_Q088_FILE" ]; then KCA_Q088_FILE="$PWD/$KCA_Q088_FILE"; elif [ -f "$LAB_DIR/$KCA_Q088_FILE" ]; then KCA_Q088_FILE="$LAB_DIR/$KCA_Q088_FILE"; fi ;;
esac
if [ -n "${KCA_Q088_FILE:-}" ] && [ ! -f "$KCA_Q088_FILE" ]; then echo "STOP: KCA_Q088_FILE 없음: $KCA_Q088_FILE (실습 판정 전 중단)"; exit 1; fi
# 답안 구조(reset 전): ClusterPolicy 문서 1개, 이름 kca21-pod-gate → apply·delete 대상이 과제 정책으로 한정
if [ -n "${KCA_Q088_FILE:-}" ]; then
  qa="$(grep -E '^apiVersion:' "$KCA_Q088_FILE" | tr -d ' "\r' | tr '\n' ' ')"
  qk="$(grep -E '^kind:' "$KCA_Q088_FILE" | tr -d ' "\r' | tr '\n' ' ')"
  qn="$(grep -E '^  name:' "$KCA_Q088_FILE" | tr -d ' "\r' | tr '\n' ' ')"
  [ "$qa" = "apiVersion:kyverno.io/v1 " ] && [ "$qk" = "kind:ClusterPolicy " ] \
    || { echo "STOP: 답안은 kyverno.io/v1 ClusterPolicy 문서 1개만(현재: ${qa:-apiVersion 없음}/${qk:-kind 없음})"; exit 1; }
  [ "$qn" = "name:kca21-pod-gate " ] || { echo "STOP: 답안 정책 이름은 kca21-pod-gate(현재: ${qn:-없음})"; exit 1; }
fi
cd "$LAB_DIR"
echo "초기화: 실습·과제 정책·집계 ClusterRole 삭제, Namespace kca21 다시 생성"
( lab_reset ) || { echo "STOP: reset 실패"; exit 1; }

pass=0; fail=0
ok()  { echo "PASS: $1"; pass=$((pass+1)); }
ng()  { echo "FAIL: $1"; fail=$((fail+1)); }
# step: 출력은 그대로 기록, 판정용 out은 dropw 적용, rc는 명령 종료 코드(pipefail: 거부가 섞인 제출 파이프는 kubectl 종료값 1)
# dropw: kyverno.io deprecated 경고(stderr가 다른 줄 중간에 끼어든 경우 포함)를 판정용 출력에서 제거
dropw() { sed -E '/^Warning: kyverno\.io\/v[0-9a-z]+ [A-Za-z]+ is deprecated.*$/d; s/Warning: kyverno\.io\/v[0-9a-z]+ [A-Za-z]+ is deprecated.*$//' <<<"$1"; }
step() { echo; echo "## $1"; echo "\$ $2"; out="$(eval "$2" 2>&1)"; rc=$?; echo "$out"; out="$(dropw "$out")"; }
# 판정은 here-string 입력(파이프 + pipefail에서 grep -q 조기 종료로 생기는 SIGPIPE 오판 방지)
expect() { grep -qE -- "$1" <<<"$out" && ok "$1" || ng "$1"; }
reject() { grep -qE -- "$1" <<<"$out" && ng "없어야 함: $1" || ok "없음: $1"; }
rc_is()  { [ "$rc" "$1" 0 ] && ok "exit $rc" || ng "exit $rc"; }
# rc_one: 거부 기대(kubectl 종료값 1만 통과, 시간 초과·연결 오류 등 다른 값은 실패)
rc_one() { [ "$rc" -eq 1 ] && ok "exit $rc" || ng "exit $rc (기대 1)"; }
# cnt <정규식> <개수>: 일치하는 줄 수(grep -c 종료값과 무관하게 숫자만 비교)
cnt() { n="$(grep -cE -- "$1" <<<"$out")"; [ "${n:-0}" -eq "$2" ] && ok "$1 ×$2" || ng "$1 ×$2 (실제 ${n:-0})"; }
# settle_x <있어야 할 정규식> <없어야 할 정규식> <명령>: 반영될 때까지 재시도(2초 간격 30회, 판정 아님), 최종 출력은 다음 step이 다시 판정
settle_x() { for _ in $(seq 1 30); do o="$(eval "$3" 2>&1)"; o="$(dropw "$o")"; grep -qE -- "$1" <<<"$o" && ! grep -qE -- "$2" <<<"$o" && return 0; sleep 2; done; echo "WARN: 반영 대기 시간 초과: $3"; return 1; }
# 가이드와 같은 제출 명령(steps.json과 같은 문자열)
SUB="kubectl apply --dry-run=server -f 02-pods.yaml 2>&1 | grep -E 'created|blocked|^  [a-z-]+:'"
SUBI="kubectl apply --dry-run=server -f 06-pods-img.yaml 2>&1 | grep -E 'created|blocked|^  [a-z-]+:'"
RAW="kubectl apply --dry-run=server --request-timeout=10s -f 02-pods.yaml"
RAWI="kubectl apply --dry-run=server --request-timeout=10s -f 06-pods-img.yaml"
ALL="dev stage noenv"
# pods_ok "<Pod 목록>" "<거부 Pod 목록>" "<출력>": 목록 Pod 중 거부 목록은 blocked·created 없음, 나머지는 created (server dry run)·blocked 없음
pods_ok() {
  for p in $1; do
    case " $2 " in
      *" $p "*) grep -qE "^resource Pod/kca21/$p was blocked due to the following policies" <<<"$3" && ! grep -qE "^pod/$p created" <<<"$3" || return 1 ;;
      *) grep -qE "^pod/$p created \\(server dry run\\)\$" <<<"$3" && ! grep -q "Pod/kca21/$p was blocked" <<<"$3" || return 1 ;;
    esac
  done
}
pods_are() {
  for p in $1; do
    case " $2 " in
      *" $p "*) expect "^resource Pod/kca21/$p was blocked due to the following policies"; reject "^pod/$p created" ;;
      *) expect "^pod/$p created \\(server dry run\\)\$"; reject "Pod/kca21/$p was blocked" ;;
    esac
  done
}
# settle_pods "<거부 Pod 목록>" [추가 정규식]: 정책 교체가 webhook에 반영되어 3개 결과(와 거부 메시지)가 기대와 같을 때까지 재시도(판정 아님)
settle_pods() { for _ in $(seq 1 30); do o="$(eval "$RAW" 2>&1)"; pods_ok "$ALL" "$1" "$o" && { [ -z "${2:-}" ] || grep -qE -- "$2" <<<"$o"; } && return 0; sleep 2; done; echo "WARN: 반영 대기 시간 초과: $RAW"; return 1; }
# papply <단계> <파일> <created|configured>: 실습 정책 kca21-ctx 적용·Ready 대기(가이드의 sleep 3 대신 settle이 반영 대기)
papply() {
  step "$1p" "kubectl apply -f $2 && kubectl wait --for=condition=Ready clusterpolicy/kca21-ctx --timeout=60s"
  rc_is -eq; expect "^clusterpolicy.kyverno.io/kca21-ctx $3\$"; expect "^clusterpolicy.kyverno.io/kca21-ctx condition met\$"
}
# 거부 메시지 줄: 규칙 이름 + 메시지(따옴표 있어도 통과)
msg() { echo "^  $1: '?$2'?\$"; }
WEB='admission webhook "validate.kyverno.svc-fail" denied the request'
CANI="kubectl auth can-i get secret/kca21-default-env -n kca21 --as=$KSA"

# 0: 정책 없음 → 3개 생성 (적용 전)
step 0a "kubectl get clusterpolicy"
rc_is -eq; expect '^No resources found'
grep -q '^No resources found' <<<"$out" || { echo "STOP: 실습 외 ClusterPolicy 존재(reset 대상 아님), 확인 후 다시 실행"; echo "RESULT pass=$pass fail=$((fail+1))"; exit 1; }
step 0b "kubectl -n kca21 get configmap -o name"
rc_is -eq; expect '^configmap/kca21-limits$'; expect '^configmap/kube-root-ca.crt$'; reject 'kca21-env|kca21-override'
step 0c "$SUB"
rc_is -eq; pods_are "$ALL" ""; cnt 'created \(server dry run\)$' 3

# 1: configMap context → ConfigMap env=dev와 다른 stage·noenv 거부 (적용 전)
step 1a "kubectl apply -f 03-cm-env.yaml"
rc_is -eq; expect '^configmap/kca21-env created$'
papply 1 11-cpol-cm.yaml created
settle_pods "stage noenv" || ng "1단계 webhook 반영 대기 초과"
step 1b "$SUB"
rc_one; pods_are "$ALL" "stage noenv"
expect "$(msg env-from-cm 'env=stage cm=dev')"; expect "$(msg env-from-cm 'env= cm=dev')"

# 2: ConfigMap 값만 stage로 → 정책 그대로, 결과 바뀜 (적용 후, 1 ↔ 2)
step 2a "kubectl -n kca21 patch configmap kca21-env --type merge -p '{\"data\":{\"env\":\"stage\"}}'"
rc_is -eq; expect '^configmap/kca21-env patched$'
step 2b "$SUB"
rc_one; pods_are "$ALL" "dev noenv"
expect "$(msg env-from-cm 'env=dev cm=stage')"; expect "$(msg env-from-cm 'env= cm=stage')"

# 3: configMap namespace 생략 → 정책 생성 거부(v1.19.2 정책 검증), 기존 정책만 남음 (적용 후, 2 ↔ 3)
step 3a "kubectl apply -f 12-cpol-cm-nons.yaml"
rc_one; expect 'admission webhook "validate-policy.kyverno.svc" denied the request'
expect 'spec.rules\[0\]: a namespace is required for configMap context entry'
step 3b "kubectl get clusterpolicy -o name"
rc_is -eq; expect '^clusterpolicy.kyverno.io/kca21-ctx$'; reject 'kca21-ctx-nons'

# 4: 목록 값 parse_json + AnyNotIn → noenv만 거부
papply 4 13-cpol-cm-list.yaml configured
settle_pods "noenv" "env-in-list" || ng "4단계 webhook 반영 대기 초과"
step 4b "$SUB"
rc_one; pods_are "$ALL" "noenv"; expect "$(msg env-in-list 'env= not in allowed')"

# 5: apiCall → Namespace 라벨 env, ConfigMap 수
step 5a "kubectl label namespace kca21 env=dev"
rc_is -eq; expect '^namespace/kca21 labeled$'
step 5b "kubectl get --raw /api/v1/namespaces/kca21 | grep -o '\"env\":\"[a-z]*\"'"
rc_is -eq; expect '^"env":"dev"$'
step 5c "kubectl -n kca21 get configmap -o name"
rc_is -eq; cnt '^configmap/' 3
papply 5 14-cpol-api-ns.yaml configured
settle_pods "stage noenv" "env-from-ns" || ng "5단계 webhook 반영 대기 초과"
step 5d "$SUB"
rc_one; pods_are "$ALL" "stage noenv"
expect "$(msg env-from-ns 'env=stage ns=dev configmaps=3')"; expect "$(msg env-from-ns 'env= ns=dev configmaps=3')"

# 6: apiCall Secret → Kyverno SA 권한 없음, 3개 모두 오류로 거부 (적용 전)
step 6a "kubectl apply -f 04-secret-env.yaml"
rc_is -eq; expect '^secret/kca21-default-env created$'
step 6b "$CANI"
rc_one; expect '^no$'
papply 6 15-cpol-api-secret.yaml configured
settle_pods "dev stage noenv" "permission denied" || ng "6단계 webhook 반영 대기 초과"
step 6c "$SUB"
rc_one; pods_are "$ALL" "dev stage noenv"
cnt '^  env-from-secret: .*failed to GET resource with raw url: /api/v1/namespaces/kca21/secrets/kca21-default-env: permission denied' 3

# 7: 집계 ClusterRole → Kyverno SA에 Secret get 추가, dev 생성 (적용 후, 6 ↔ 7)
step 7a "kubectl apply -f 05-clusterrole-secret.yaml && sleep 3"
rc_is -eq; expect '^clusterrole.rbac.authorization.k8s.io/kca21:admission-secret created$'
settle_x '^yes$' '^no$' "$CANI" || ng "7단계 집계 반영 대기 초과"
step 7b "$CANI"
rc_is -eq; expect '^yes$'
step 7c "kubectl get clusterrole kyverno:admission-controller -o yaml | grep -B1 -A4 -- '- kca21-default-env'"
rc_is -eq; expect '^  resourceNames:$'; expect '^  - kca21-default-env$'; expect '^  - secrets$'; expect '^  - get$'
settle_pods "stage noenv" "secret=dev" || ng "7단계 반영 대기 초과"
step 7d "$SUB"
rc_one; pods_are "$ALL" "stage noenv"
expect "$(msg env-from-secret 'env=stage secret=dev')"; expect "$(msg env-from-secret 'env= secret=dev')"; reject 'permission denied'

# 8: imageRegistry → 이미지 config User 없는 img-root 거부 (tag 목록 순서는 레지스트리마다 다를 수 있어 두 순서 허용)
step 8a "kubectl -n kyverno get deploy kyverno-admission-controller -o jsonpath='{range .spec.template.spec.containers[0].args[*]}{@}{\"\\n\"}{end}' | grep -i insecure"
rc_is -eq; expect '^--allowInsecureRegistry=true$'
step 8b "curl -s http://localhost:5021/v2/kca21/app/tags/list"
rc_is -eq; expect '^\{"name":"kca21/app","tags":\[("nonroot","root"|"root","nonroot")\]\}$'
papply 8 16-cpol-img-user.yaml configured
for _ in $(seq 1 30); do o="$(eval "$RAWI" 2>&1)"; pods_ok "img-nonroot img-root" "img-root" "$o" && break; sleep 2; done
step 8c "$SUBI"
rc_one; pods_are "img-nonroot img-root" "img-root"
expect "$(msg image-user 'user= image=kca21-registry:5000/kca21/app:root')"

# 9: 없는 태그 → imageRegistry 조회 오류로 거부(default 없음)
step 9 "kubectl -n kca21 run img-missing --image=kca21-registry:5000/kca21/app:missing --restart=Never --labels=lecture.kca/lab=kca21 --dry-run=server 2>&1 | grep -E 'created|blocked|^  [a-z-]+:'"
rc_one; expect '^resource Pod/kca21/img-missing was blocked due to the following policies'
expect '^  image-user: .*failed to fetch image descriptor: kca21-registry:5000/kca21/app:missing'; reject 'created'

# 10: apiCall default → 없는 ConfigMap 조회 실패 시 dev (적용 전)
papply 10 17-cpol-api-default.yaml configured
settle_pods "stage noenv" "override=dev" || ng "10단계 webhook 반영 대기 초과"
step 10b "$SUB"
rc_one; pods_are "$ALL" "stage noenv"
expect "$(msg env-override 'env=stage override=dev')"; expect "$(msg env-override 'env= override=dev')"

# 11: default 없음 → 조회 실패가 오류, 3개 거부 (적용 후, 10 ↔ 11)
papply 11 18-cpol-api-nodefault.yaml configured
settle_pods "dev stage noenv" "kca21-override" || ng "11단계 webhook 반영 대기 초과"
step 11b "$SUB"
rc_one; pods_are "$ALL" "dev stage noenv"
cnt '^  env-override: .*failed to GET resource with raw url: /api/v1/namespaces/kca21/configmaps/kca21-override: the server could not find the requested resource' 3

# 12: kca21-override(env=stage) 생성 → 같은 정책이 stage만 생성 (적용 후, 11 ↔ 12)
step 12a "kubectl apply -f 07-cm-override.yaml"
rc_is -eq; expect '^configmap/kca21-override created$'
settle_pods "dev noenv" "override=stage" || ng "12단계 반영 대기 초과"
step 12b "$SUB"
rc_one; pods_are "$ALL" "dev noenv"
expect "$(msg env-override 'env=dev override=stage')"; expect "$(msg env-override 'env= override=stage')"

# 13: variable default → 라벨 없는 noenv는 dev로 생성 (적용 전)
papply 13 19-cpol-var-default.yaml configured
settle_pods "stage" "env-variable" || ng "13단계 webhook 반영 대기 초과"
step 13b "$SUB"
rc_one; pods_are "$ALL" "stage"; expect "$(msg env-variable 'env=stage')"

# 14: variable default 없음 → noenv는 Unknown key 오류로 거부 (적용 후, 13 ↔ 14)
papply 14 20-cpol-var-nodefault.yaml configured
settle_pods "stage noenv" "Unknown key" || ng "14단계 webhook 반영 대기 초과"
step 14b "$SUB"
rc_one; pods_are "$ALL" "stage noenv"; expect "$(msg env-variable 'env=stage')"
expect '^  env-variable: .*failed to check deny conditions: .*Unknown key \\?"env\\?" in path'
# 저장 확인: 실제 Pod 없음(제출은 모두 server dry run), 실습 정책 하나
step 14c "kubectl get pods -n kca21 -o name"
rc_is -eq; reject '^pod/'
step 14d "kubectl get clusterpolicy -l lecture.kca/lab=kca21 -o name"
rc_is -eq; expect '^clusterpolicy.kyverno.io/kca21-ctx$'

# 실습형 문항 KCA-D5-088: 학습자 답안(KCA_Q088_FILE) 또는 풀이 파일 판정, 처음 상태(reset: Namespace kca21 + ConfigMap kca21-limits, 정책 없음)에서 시작
SOL="${KCA_Q088_FILE:-$LAB_DIR/../../exams/items/KCA-D5-088.solution.yaml}"
# 문항 검증 명령 6개(문항 원문 그대로), 2~5 사이 Pod 삭제 없음(종료 중 Pod도 목록 수에 들어감)
Q1="kubectl wait clusterpolicy/kca21-pod-gate --for=condition=Ready --timeout=60s >/dev/null && kubectl get clusterpolicy kca21-pod-gate -o jsonpath='{.metadata.name} lab={.metadata.labels.lecture\\.kca/lab} bg={.spec.background}{\"\\n\"}{range .spec.rules[*]}{.name} action={.validate.failureAction} ops={.match.any[*].resources.operations}{\"\\n\"}{range .context[*]}ctx {.name} cm={.configMap.namespace}/{.configMap.name}{\"\\n\"}{end}{end}'"
Q2="kubectl -n kca21 run a1 --image=nginx:1.27 --restart=Never --labels=team=blue,lecture.kca/lab=kca21 2>&1"
Q3="kubectl -n kca21 run r1 --image=nginx:1.27 --restart=Never --labels=team=red,lecture.kca/lab=kca21 2>&1; kubectl -n kca21 run n1 --image=nginx:1.27 --restart=Never --labels=lecture.kca/lab=kca21 2>&1"
Q4="kubectl -n kca21 run a2 --image=nginx:1.27 --restart=Never --labels=team=green,lecture.kca/lab=kca21 2>&1; kubectl -n kca21 run a3 --image=nginx:1.27 --restart=Never --labels=team=blue,lecture.kca/lab=kca21 2>&1"
Q5="kubectl -n kca21 patch configmap kca21-limits --type merge -p '{\"data\":{\"maxPods\":\"3\"}}' >/dev/null && kubectl -n kca21 run a3 --image=nginx:1.27 --restart=Never --labels=team=blue,lecture.kca/lab=kca21 2>&1; kubectl -n kca21 get pods -o name | sort | tr '\\n' ' '; echo"
Q6="kubectl -n kca21 delete pod a1 a2 a3 --wait=false 2>&1; kubectl -n kca21 patch configmap kca21-limits --type merge -p '{\"data\":{\"maxPods\":\"2\"}}' 2>&1"
# webhook 반영 대기(판정 아님, 문항 명령 밖): server dry-run 탐침(저장 안 함, Pod 수 영향 없음)이 거부될 때까지
WAITQ="kubectl -n kca21 run probe --image=nginx:1.27 --restart=Never --labels=team=red,lecture.kca/lab=kca21 --dry-run=server 2>&1"
q088_apply() {
  echo; echo "초기화: 과제 시작 상태(Namespace kca21 + ConfigMap kca21-limits, 정책 없음)"
  ( lab_reset ) || { echo "STOP: 과제 전 reset 실패"; exit 1; }
  step "$1" "kubectl apply -f \"$2\""
  rc_is -eq; expect '^clusterpolicy.kyverno.io/kca21-pod-gate (created|configured|unchanged)$'
  # 반영 대기 시간 초과는 WARN만 남기고 판정은 다음 문항 명령이 함(틀린 답안은 탐침 메시지가 다를 수 있음)
  [ "$rc" -eq 0 ] && { settle_x 'team=red pods=0 max=2' 'created' "$WAITQ" >/dev/null || echo "WARN: 과제 정책 반영 대기 60초 초과(탐침 메시지 다름), 그대로 판정"; }
  return 0
}
if [ -f "$SOL" ]; then
  q088_apply Q088 "$SOL"
  if [ "$rc" -eq 0 ]; then
    step Q088a "$Q1"
    rc_is -eq
    expect '^kca21-pod-gate lab=kca21 bg=false$'
    expect '^team-and-count action=Enforce ops=\["CREATE"\]$'
    lines="$(grep '^ctx ' <<<"$out" | tr '\n' '|')"
    [ "$lines" = "ctx cfg cm=kca21/kca21-limits|ctx podCount cm=/|ctx team cm=/|" ] && ok "context 순서·이름" || ng "context 순서·이름 (실제: $lines)"
    step Q088b "$Q2"
    rc_is -eq; expect '^pod/a1 created$'; reject 'denied'
    step Q088c "$Q3"
    expect "team=red pods=1 max=2"; expect "team=none pods=1 max=2"; reject '^pod/r1 created'; reject '^pod/n1 created'
    step Q088d "$Q4"
    expect '^pod/a2 created$'; expect "team=blue pods=2 max=2"; reject '^pod/a3 created'
    step Q088e "$Q5"
    expect '^pod/a3 created$'; expect '^pod/a1 pod/a2 pod/a3 ?$'; reject 'pod/n1'; reject 'pod/r1'
    step Q088f "$Q6"
    rc_is -eq; expect '^pod "a1" deleted'; expect '^pod "a2" deleted'; expect '^pod "a3" deleted'; expect '^configmap/kca21-limits patched$'
    # 추가(문항 명령 밖): 정책 라벨로 찾기
    step Q088l "kubectl get clusterpolicy -l lecture.kca/lab=kca21 -o name"
    rc_is -eq; expect '^clusterpolicy.kyverno.io/kca21-pod-gate$'
  else
    ng "Q088 답안 적용 실패, 과제 판정 생략"
  fi
  step Q088z "kubectl delete -f \"\$SOL\" --ignore-not-found"
  rc_is -eq
  # 음성(풀이 파일일 때만, 판정 기준 점검)
  #   nodefault: team variable의 default 줄 삭제 사본 → 라벨 없는 n1이 메시지 대신 Unknown key 오류
  #   gt: GreaterThanOrEquals → GreaterThan 사본 → Pod 2개일 때 a3 생성
  if [ -z "${KCA_Q088_FILE:-}" ]; then
    for v in nodefault gt; do
      NEG="$(mktemp "${TMPDIR:-/tmp}/kca21-q088-XXXXXX")" || { ng "Q088n 임시 파일 생성 실패"; continue; }
      if [ "$v" = nodefault ]; then
        grep -vE '^ +default: none[[:space:]]*$' "$SOL" > "$NEG" && ! grep -q 'default:' "$NEG" && grep -q 'name: team' "$NEG"
      else
        sed -E 's/^( +operator: )GreaterThanOrEquals[[:space:]]*$/\1GreaterThan/' "$SOL" > "$NEG" && grep -qE '^ +operator: GreaterThan$' "$NEG" && ! grep -q 'GreaterThanOrEquals' "$NEG"
      fi
      if [ $? -eq 0 ]; then
        q088_apply "Q088n-$v" "$NEG"
        step "Q088n-$v-b" "$Q2"
        expect '^pod/a1 created$'
        step "Q088n-$v-c" "$Q3"
        if [ "$v" = nodefault ]; then
          expect "team=red pods=1 max=2"; expect 'Unknown key \\?"team\\?"'; reject 'team=none'; reject '^pod/n1 created'
        else
          step "Q088n-$v-d" "$Q4"
          expect '^pod/a2 created$'; expect '^pod/a3 created$'; reject 'team=blue pods=2 max=2'
        fi
        step "Q088n-$v-z" "kubectl delete -f \"\$NEG\""
        rc_is -eq
      else
        ng "Q088n-$v 음성 사본을 만들 수 없음(풀이 구조 확인)"
      fi
      rm -f "${NEG:?}"
    done
    echo; echo "초기화: 음성 확인 Pod 정리"
    ( lab_reset ) || ng "음성 확인 뒤 reset 실패"
  fi
elif [ -n "${KCA_Q088_FILE:-}" ]; then
  ng "KCA_Q088_FILE 없음: $KCA_Q088_FILE"
else
  echo; echo "SKIP: 문항 풀이 파일 없음(학습자 패키지), KCA-D5-088 판정 생략"
fi
echo; echo "RESULT pass=$pass fail=$fail"
echo "실습 리소스는 남겨 둠. 초기화: ./reset.sh"
[ "$fail" -eq 0 ]
