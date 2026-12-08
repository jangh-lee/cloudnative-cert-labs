#!/usr/bin/env bash
# usage: ./verify.sh
# 실습 리소스를 초기화(reset: 실습·과제 정책 삭제, Namespace kca16 다시 생성)한 뒤 가이드 전 단계(0~13)·과제를 자동 실행하고 단계별 PASS/FAIL 판정
# 과제 KCA-D5-038: KCA_Q038_FILE=<내 답안 YAML> ./verify.sh (없으면 exams 풀이, 학습자 패키지에는 없음 → SKIP), 판정 뒤 과제 정책은 다시 적용해 남김
set -uo pipefail
. "$(dirname "$0")/lib.sh"
mode_init "${1:-}"
( require_owned_cluster ) || exit 1
ensure_kubeconfig
owned || { echo "STOP: $(owner_hint)"; exit 1; }
export KUBECONFIG="$KCFG"
[ "$(kubectl config current-context)" = "$CTX" ] || { echo "STOP: 전용 kubeconfig context 불일치"; exit 1; }
# 답안 경로: 호출 위치 기준 → 실습 폴더 기준 순으로 찾아 절대 경로로 고정
case "${KCA_Q038_FILE:-}" in
  ''|/*) ;;
  *) if [ -f "$KCA_Q038_FILE" ]; then KCA_Q038_FILE="$PWD/$KCA_Q038_FILE"; elif [ -f "$LAB_DIR/$KCA_Q038_FILE" ]; then KCA_Q038_FILE="$LAB_DIR/$KCA_Q038_FILE"; fi ;;
esac
if [ -n "${KCA_Q038_FILE:-}" ] && [ ! -f "$KCA_Q038_FILE" ]; then echo "STOP: KCA_Q038_FILE 없음: $KCA_Q038_FILE (실습 판정 전 중단)"; exit 1; fi
# 답안 구조(reset 전): ClusterPolicy 문서 1개, 이름 kca16-host-guard → apply·delete 대상이 과제 정책으로 한정
if [ -n "${KCA_Q038_FILE:-}" ]; then
  qa="$(grep -E '^apiVersion:' "$KCA_Q038_FILE" | tr -d ' "\r' | tr '\n' ' ')"
  qk="$(grep -E '^kind:' "$KCA_Q038_FILE" | tr -d ' "\r' | tr '\n' ' ')"
  qn="$(grep -E '^  name:' "$KCA_Q038_FILE" | tr -d ' "\r' | tr '\n' ' ')"
  [ "$qa" = "apiVersion:kyverno.io/v1 " ] && [ "$qk" = "kind:ClusterPolicy " ] \
    || { echo "STOP: 답안은 kyverno.io/v1 ClusterPolicy 문서 1개만(현재: ${qa:-apiVersion 없음}/${qk:-kind 없음})"; exit 1; }
  [ "$qn" = "name:kca16-host-guard " ] || { echo "STOP: 답안 정책 이름은 kca16-host-guard(현재: ${qn:-없음})"; exit 1; }
fi
cd "$LAB_DIR"
echo "초기화: 실습·과제 정책 삭제, Namespace kca16 다시 생성"
( lab_reset ) || { echo "STOP: reset 실패"; exit 1; }

pass=0; fail=0
ok()  { echo "PASS: $1"; pass=$((pass+1)); }
ng()  { echo "FAIL: $1"; fail=$((fail+1)); }
# kyverno.io deprecated 경고(stderr, 줄 끝에 붙어 나오기도 함)를 떼어 냄
dropw() { sed -E 's/Warning: kyverno\.io\/v[0-9a-z]+ [A-Za-z]+ is deprecated.*$//' <<<"$1"; }
# step: 출력은 그대로 기록, 판정용 out에서는 deprecated 경고 제외, rc는 명령 종료 코드
step() { echo; echo "## $1"; echo "\$ $2"; out="$(eval "$2" 2>&1)"; rc=$?; echo "$out"; out="$(dropw "$out")"; }
# 판정은 here-string 입력(파이프 + pipefail에서 grep -q 조기 종료로 생기는 SIGPIPE 오판 방지)
expect() { grep -qE -- "$1" <<<"$out" && ok "$1" || ng "$1"; }
reject() { grep -qE -- "$1" <<<"$out" && ng "없어야 함: $1" || ok "없음: $1"; }
rc_is()  { [ "$rc" "$1" 0 ] && ok "exit $rc" || ng "exit $rc"; }
# settle <정규식> <명령> [회수]: 정책·webhook 반영까지 재시도(2초 간격, 기본 30회 = 60초), 최종 출력은 다음 step이 다시 판정
settle() { for _ in $(seq 1 "${3:-30}"); do o="$(eval "$2" 2>&1)"; o="$(dropw "$o")"; grep -qF -- "$1" <<<"$o" && return 0; sleep 2; done; echo "WARN: 반영 대기 시간 초과: $2"; return 1; }
# Pod 파일 번호 → 파일 이름, 이름 → Pod 이름
pf() { ls "$1"-pod-*.yaml 2>/dev/null | head -1; }
pn() { f="$(pf "$1")"; f="${f#*-pod-}"; echo "${f%.yaml}"; }
# raw <번호...>: 판정용 제출(요청당 10초), sub <번호...>: 가이드와 같은 제출(생성·거부 줄만)
raw() { c="kubectl apply --dry-run=server --request-timeout=10s"; for n in "$@"; do c="$c -f $(pf "$n")"; done; echo "$c"; }
sub() { c="kubectl apply --dry-run=server"; for n in "$@"; do c="$c -f $(pf "$n")"; done; echo "$c 2>&1 | grep -E 'created|blocked|^  [a-z-]+:'"; }
# pods_are "<제출 번호>" "<거부 번호>": 거부 Pod는 blocked·created 없음, 나머지는 created (server dry run)·blocked 없음
pods_are() {
  for n in $1; do
    p="$(pn "$n")"
    case " $2 " in
      *" $n "*) expect "^resource Pod/kca16/$p was blocked due to the following policies"; reject "^pod/$p created" ;;
      *) expect "^pod/$p created \\(server dry run\\)\$"; reject "Pod/kca16/$p was blocked" ;;
    esac
  done
}
WEB='admission webhook "validate.kyverno.svc-fail" denied the request'
# blk <Pod 이름>: 출력에서 그 Pod의 거부 블록만(resource Pod/kca16/<이름> 줄부터 다음 Error from server 줄 전까지)
blk() { awk -v p="resource Pod/kca16/$1 was blocked" 'index($0,p)==1{on=1;print;next} /^Error from server/{on=0} on' <<<"$out"; }
# pstep <단계> <정책 파일> <message> "<제출 번호>" "<거부 번호:path ...>"
#   같은 이름 kca16-check를 교체 → Ready 대기 → 새 message가 보일 때까지 반영 대기 → 제출·판정
#   거부 Pod마다 자기 블록 안에 정책 kca16-check·규칙 줄 1개(이 단계 message + path)
pstep() {
  s="$1"; f="$2"; m="$3"; sb="$4"; bp="$5"
  bl=""; for x in $bp; do bl="$bl ${x%%:*}"; done
  step "${s}a" "kubectl apply -f $f && kubectl wait --for=condition=Ready clusterpolicy/kca16-check --timeout=60s"
  rc_is -eq; expect '^clusterpolicy.kyverno.io/kca16-check (created|configured)$'; expect 'condition met'
  # shellcheck disable=SC2086
  settle "validation error: $m." "$(raw $sb)" || ng "${s}단계 webhook 반영 대기 초과($m)"
  # shellcheck disable=SC2086
  step "${s}b" "$(raw $sb)"
  if [ -n "$bl" ]; then rc_is -ne; expect "$WEB"; else rc_is -eq; fi
  pods_are "$sb" "$bl"
  for x in $bp; do
    p="$(pn "${x%%:*}")"; b="$(blk "$p")"
    want="  check: 'validation error: $m. rule check failed at path ${x#*:}'"
    n_rule="$(grep -c "^  check: " <<<"$b")"
    if grep -qx 'kca16-check:' <<<"$b" && grep -qxF -- "$want" <<<"$b" && [ "$n_rule" = 1 ]; then ok "$p 블록: $m · ${x#*:}"; else ng "$p 블록: $m · ${x#*:} (규칙 줄 $n_rule 개)"; fi
  done
  # 전체 규칙 줄 수 = 거부 Pod 수(이전 정책 반영분·다른 정책 섞임 없음)
  n_all="$(grep -c "^  [a-z-]*: 'validation error: " <<<"$out")"; n_bl="$(echo $bl | wc -w | tr -d ' ')"
  [ "$n_all" = "$n_bl" ] && ok "${s}단계 규칙 줄 $n_all 개 = 거부 Pod $n_bl 개" || ng "${s}단계 규칙 줄 $n_all 개, 거부 Pod $n_bl 개"
}
ALL="01 02 03 04 05 06 07 08 09 10 11 12"

# 0: 정책 없음 → 12개 모두 생성 (적용 전)
step 0a "kubectl get clusterpolicy"
rc_is -eq; expect '^No resources found'
# shellcheck disable=SC2086
step 0b "$(raw $ALL)"
rc_is -eq; pods_are "$ALL" ""
# shellcheck disable=SC2086
step 0c "$(sub $ALL)"
rc_is -eq; expect '^pod/reg-secret created \(server dry run\)$'
# 1·2: 와일드카드 * → ?* (app-empty 결과가 바뀜)
pstep 1 21-cpol-star.yaml "app 라벨 키 필요" "01 02 03" "01:/metadata/labels/"
pstep 2 22-cpol-qstar.yaml "app 라벨 값 필요" "01 02 03" "01:/metadata/labels/app/ 02:/metadata/labels/app/"
# 3·4: tier 앵커 없음 → 조건 앵커 (backend-noowner 결과가 바뀜, 첫 실패 위치는 키 정렬상 owner)
pstep 3 23-cpol-tier-plain.yaml "tier frontend와 owner 필요" "04 05" "04:/metadata/labels/owner/ 05:/metadata/labels/owner/"
pstep 4 24-cpol-conditional.yaml "frontend면 owner 필요" "04 05" "04:/metadata/labels/owner/"
# 5·6: hostPID 앵커 없음 → 동등 앵커 (app-valid 결과가 바뀜)
pstep 5 25-cpol-hostpid-plain.yaml "hostPID false 필요" "03 06" "03:/spec/hostPID/ 06:/spec/hostPID/"
pstep 6 26-cpol-equality.yaml "hostPID 쓰면 false" "03 06" "06:/spec/hostPID/"
# 7·8: containers 앵커 없음 → 존재 앵커 (nginx-mixed 결과가 바뀜)
pstep 7 27-cpol-containers-plain.yaml "모든 컨테이너 nginx" "03 07 08" "07:/spec/containers/0/image/ 08:/spec/containers/0/image/"
pstep 8 28-cpol-existence.yaml "nginx 컨테이너 하나 이상" "03 07 08" "08:/spec/containers/"
# 9·10: 값 부정 ! → 부정 앵커 X() (debug-off 결과가 바뀜)
pstep 9 29-cpol-debug-value.yaml "debug 라벨 true 금지" "03 09 10" "09:/metadata/labels/debug/"
pstep 10 30-cpol-negation.yaml "debug 라벨 금지" "03 09 10" "09:/metadata/labels/debug/ 10:/metadata/labels/debug/"
# 11·12: image 앵커 없음 → 전역 앵커 (app-valid 결과가 바뀜)
pstep 11 31-cpol-image-plain.yaml "사내 이미지와 pull secret 필요" "03 11 12" "03:/spec/containers/0/image/ 11:/spec/imagePullSecrets/"
pstep 12 32-cpol-global.yaml "사내 이미지면 pull secret 필요" "03 11 12" "11:/spec/imagePullSecrets/"
# 13: validate 패턴의 +() → 정책 생성 거부(17강 mutate 미리보기)
step 13a "kubectl apply -f 33-cpol-plus.yaml"
rc_is -ne; expect 'denied the request'; expect 'unsupported anchor \+\(hostPID\)'; reject 'kca16-plus (created|configured)'
step 13b "kubectl get clusterpolicy -l lecture.kca/lab=kca16 -o name"
rc_is -eq; expect '^clusterpolicy.kyverno.io/kca16-check$'; reject 'kca16-plus'
# 저장 안 함: 모든 제출이 server dry run
step 13c "kubectl -n kca16 get pods -o name"
rc_is -eq; reject '^pod/'

# 실습형 문항 KCA-D5-038: 학습자 답안(KCA_Q038_FILE) 또는 풀이 파일 판정, 처음 상태(reset: Namespace kca16만, 정책 없음)에서 시작
SOL="${KCA_Q038_FILE:-../../exams/items/KCA-D5-038.solution.yaml}"
# 문항 검증 명령 6개(문항 원문 그대로)
Q1="kubectl wait clusterpolicy/kca16-host-guard --for=condition=Ready --timeout=60s >/dev/null && kubectl get clusterpolicy kca16-host-guard -o jsonpath='{.metadata.name} rule={.spec.rules[0].name} lab={.metadata.labels.lecture\\.kca/lab} bg={.spec.background} action={.spec.rules[0].validate.failureAction}{\"\\n\"}kinds={.spec.rules[0].match.any[0].resources.kinds} ns={.spec.rules[0].match.any[0].resources.namespaces}{\"\\n\"}{.spec.rules[0].validate.pattern}{\"\\n\"}'"
Q2="ok=0; for i in \$(seq 1 30); do out=\$(kubectl create --dry-run=server -o name -f - 2>&1 <<'Y'
apiVersion: v1
kind: Pod
metadata: {name: g-hostnet, namespace: kca16}
spec: {hostNetwork: true, containers: [{name: web, image: nginx:1.27}]}
Y
); if echo \"\$out\" | grep -q 'kca16-host-guard'; then ok=1; break; fi; sleep 2; done; echo \"\$out\"; [ \"\$ok\" = 1 ]"
Q3="kubectl create --dry-run=server -o name -f - 2>&1 <<'Y'
apiVersion: v1
kind: Pod
metadata: {name: g-plain, namespace: kca16}
spec: {automountServiceAccountToken: false, containers: [{name: web, image: nginx:1.27}]}
Y"
Q4="kubectl create --dry-run=server -o name -f - 2>&1 <<'Y'
apiVersion: v1
kind: Pod
metadata: {name: g-hostpath, namespace: kca16}
spec: {containers: [{name: web, image: nginx:1.27}], volumes: [{name: d, hostPath: {path: /tmp/kca16}}, {name: e, emptyDir: {}}]}
Y"
Q5="kubectl create --dry-run=server -o name -f - 2>&1 <<'Y'
apiVersion: v1
kind: Pod
metadata: {name: g-emptydir, namespace: kca16}
spec: {containers: [{name: web, image: nginx:1.27}], volumes: [{name: d, emptyDir: {}}]}
Y"
Q6="kubectl create --dry-run=server -o name -f - 2>&1 <<'Y'
apiVersion: v1
kind: Pod
metadata: {name: g-outside, namespace: default}
spec: {hostNetwork: true, containers: [{name: web, image: nginx:1.27}]}
Y"
q038_check() {
  step "$1a" "$Q1"
  rc_is -eq
  expect '^kca16-host-guard rule=host-guard lab=kca16 bg=false action=Enforce$'
  expect '^kinds=\["Pod"\] ns=\["kca16"\]$'
  expect '=\(hostNetwork\)'; expect '=\(volumes\)'; expect 'X\(hostPath\)'
  step "$1b" "$Q2"
  rc_is -eq; expect 'kca16-host-guard'; expect '/spec/hostNetwork/'; reject 'pod/g-hostnet'
  step "$1c" "$Q3"
  rc_is -eq; expect '^pod/g-plain$'; reject 'denied the request'
  step "$1d" "$Q4"
  rc_is -ne; expect 'kca16-host-guard'; expect '/spec/volumes/0/hostPath/'; reject 'pod/g-hostpath'
  step "$1e" "$Q5"
  rc_is -eq; expect '^pod/g-emptydir$'; reject 'denied the request'
  step "$1f" "$Q6"
  rc_is -eq; expect '^pod/g-outside$'; reject 'denied the request'
}
if [ -f "$SOL" ]; then
  echo; echo "초기화: 과제 시작 상태(Namespace kca16만, 정책 없음)"
  ( lab_reset ) || { echo "STOP: 과제 전 reset 실패"; exit 1; }
  step Q038 "kubectl apply -f \"\$SOL\""
  rc_is -eq; expect '^clusterpolicy.kyverno.io/kca16-host-guard (created|configured|unchanged)$'
  q038_rc=$rc
  if [ "$rc" -eq 0 ]; then
    q038_check Q038
    # 추가(문항 명령 밖): hostPath만 있는 Pod 거부, 볼륨 없는 hostNetwork false Pod 생성, 정책 라벨, Pod 저장 없음
    QX() { printf 'kubectl create --dry-run=server -o name -f - 2>&1 <<%sY%s\napiVersion: v1\nkind: Pod\nmetadata: {name: %s, namespace: kca16}\nspec: {%s}\nY' "'" "'" "$1" "$2"; }
    step Q038x1 "$(QX x-hostpath-only 'automountServiceAccountToken: false, containers: [{name: web, image: nginx:1.27}], volumes: [{name: d, hostPath: {path: /var/log}}]')"
    rc_is -ne; expect 'kca16-host-guard'; expect '/spec/volumes/0/hostPath/'
    step Q038x2 "$(QX x-hostnet-false 'hostNetwork: false, containers: [{name: web, image: nginx:1.27}]')"
    rc_is -eq; expect '^pod/x-hostnet-false$'
    step Q038l "kubectl get clusterpolicy -l lecture.kca/lab=kca16 -o name"
    rc_is -eq; expect '^clusterpolicy.kyverno.io/kca16-host-guard$'
    step Q038p "kubectl -n kca16 get pods -o name"
    rc_is -eq; reject '^pod/'
  else
    ng "Q038 답안 적용 실패, 과제 판정 생략"
  fi
  step Q038z "kubectl delete -f \"\$SOL\" --ignore-not-found"
  rc_is -eq
  # 음성(풀이 파일일 때만, 판정 기준 점검): 앵커 없는 hostNetwork 사본은 g-plain 거부, ^(volumes) 사본은 g-hostpath 생성
  if [ -z "${KCA_Q038_FILE:-}" ]; then
    for v in plain exist; do
      case "$v" in
        plain) SED='s/^( +)=\(hostNetwork\):/\1hostNetwork:/'; CHK='^ +hostNetwork: false' ;;
        exist) SED='s/^( +)=\(volumes\):/\1^(volumes):/'; CHK='^ +\^\(volumes\):' ;;
      esac
      NEG="$(mktemp "${TMPDIR:-/tmp}/kca16-q038-XXXXXX")" || { ng "Q038n 임시 파일 생성 실패"; continue; }
      if sed -E "$SED" "$SOL" > "$NEG" && grep -qE "$CHK" "$NEG" && ! cmp -s "$SOL" "$NEG"; then
        echo; echo "초기화: 음성 확인($v) 시작 상태"
        ( lab_reset ) || { rm -f "${NEG:?}"; echo "STOP: 음성 확인 전 reset 실패"; exit 1; }
        step "Q038n-$v" "kubectl apply -f \"\$NEG\""
        rc_is -eq
        # 반영 대기: g-hostnet 거부가 보일 때까지(두 사본 모두 hostNetwork true 거부)
        step "Q038n-$v-b" "$Q2"
        rc_is -eq
        if [ "$v" = plain ]; then
          step "Q038n-$v-c" "$Q3"
          rc_is -ne; expect 'kca16-host-guard'; expect '/spec/hostNetwork/'
        else
          step "Q038n-$v-d" "$Q4"
          rc_is -eq; expect '^pod/g-hostpath$'
        fi
        step "Q038n-$v-z" "kubectl delete -f \"\$NEG\""
        rc_is -eq
      else
        ng "Q038n-$v 음성 사본을 만들 수 없음(풀이 구조 확인)"
      fi
      rm -f "${NEG:?}"
    done
  fi
  # 끝 상태: 과제 정책을 다시 적용해 남김(verify 뒤 문항 검증 명령을 이어서 실행해도 kubectl wait 대상 있음, 정리는 ./reset.sh)
  if [ "$q038_rc" -eq 0 ]; then
    step Q038r "kubectl apply -f \"\$SOL\" && kubectl wait clusterpolicy/kca16-host-guard --for=condition=Ready --timeout=60s"
    rc_is -eq; expect '^clusterpolicy\.kyverno\.io/kca16-host-guard (created|configured|unchanged)$'; expect '^clusterpolicy\.kyverno\.io/kca16-host-guard condition met$'
    echo "과제 정책 kca16-host-guard는 적용 상태로 남겨 둠"
  fi
elif [ -n "${KCA_Q038_FILE:-}" ]; then
  ng "KCA_Q038_FILE 없음: $KCA_Q038_FILE"
else
  echo; echo "SKIP: 문항 풀이 파일 없음(학습자 패키지), KCA-D5-038 판정 생략"
fi
echo; echo "RESULT pass=$pass fail=$fail"
echo "실습 리소스는 남겨 둠. 초기화: ./reset.sh"
[ "$fail" -eq 0 ]
