#!/usr/bin/env bash
# usage: ./verify.sh
# 실습 리소스를 초기화(reset: 실습·과제 정책 삭제, Namespace kca19 다시 생성, web 서명 삭제)한 뒤 가이드 전 단계(0~9)·과제를 자동 실행하고 단계별 PASS/FAIL 판정
# 과제 KCA-D5-068: KCA_Q068_FILE=<내 답안 YAML> ./verify.sh (없으면 exams 풀이, 학습자 패키지에는 없음 → SKIP)
set -uo pipefail
. "$(dirname "$0")/lib.sh"
mode_init "${1:-}"
( require_owned_cluster ) || exit 1
ensure_kubeconfig
owned || { echo "STOP: $(owner_hint)"; exit 1; }
export KUBECONFIG="$KCFG"
[ "$(kubectl config current-context)" = "$CTX" ] || { echo "STOP: 전용 kubeconfig context 불일치"; exit 1; }
[ -n "$COSIGN" ] && [ -x "$COSIGN" ] || { echo "STOP: cosign 없음. 설치: $(cosign_hint)"; exit 1; }
# 답안 경로: 호출 위치 기준 → 실습 폴더 기준 순으로 찾아 절대 경로로 고정
case "${KCA_Q068_FILE:-}" in
  ''|/*) ;;
  *) if [ -f "$KCA_Q068_FILE" ]; then KCA_Q068_FILE="$PWD/$KCA_Q068_FILE"; elif [ -f "$LAB_DIR/$KCA_Q068_FILE" ]; then KCA_Q068_FILE="$LAB_DIR/$KCA_Q068_FILE"; fi ;;
esac
if [ -n "${KCA_Q068_FILE:-}" ] && [ ! -f "$KCA_Q068_FILE" ]; then echo "STOP: KCA_Q068_FILE 없음: $KCA_Q068_FILE (실습 판정 전 중단)"; exit 1; fi
# 답안 구조(reset 전): ClusterPolicy 문서 1개, 이름 kca19-verify-app → apply·delete 대상이 과제 정책으로 한정
if [ -n "${KCA_Q068_FILE:-}" ]; then
  qa="$(grep -E '^apiVersion:' "$KCA_Q068_FILE" | tr -d ' "\r' | tr '\n' ' ')"
  qk="$(grep -E '^kind:' "$KCA_Q068_FILE" | tr -d ' "\r' | tr '\n' ' ')"
  qn="$(grep -E '^  name:' "$KCA_Q068_FILE" | tr -d ' "\r' | tr '\n' ' ')"
  [ "$qa" = "apiVersion:kyverno.io/v1 " ] && [ "$qk" = "kind:ClusterPolicy " ] \
    || { echo "STOP: 답안은 kyverno.io/v1 ClusterPolicy 문서 1개만(현재: ${qa:-apiVersion 없음}/${qk:-kind 없음})"; exit 1; }
  [ "$qn" = "name:kca19-verify-app " ] || { echo "STOP: 답안 정책 이름은 kca19-verify-app(현재: ${qn:-없음})"; exit 1; }
fi
cd "$LAB_DIR"
echo "초기화: 실습·과제 정책 삭제, Namespace kca19 다시 생성, kca19/web 서명 삭제"
( lab_reset ) || { echo "STOP: reset 실패"; exit 1; }

pass=0; fail=0
ok()  { echo "PASS: $1"; pass=$((pass+1)); }
ng()  { echo "FAIL: $1"; fail=$((fail+1)); }
# 판정용 출력에서 kyverno.io deprecated 경고 제거(줄 전체 또는 stderr가 같은 줄에 붙은 경우), 로그에는 원문 그대로
dropw() { sed -E '/^Warning: kyverno\.io\/v[0-9a-z]+ [A-Za-z]+ is deprecated.*$/d; s/Warning: kyverno\.io\/v[0-9a-z]+ [A-Za-z]+ is deprecated.*$//' <<<"$1"; }
step() { echo; echo "## $1"; echo "\$ $2"; out="$(eval "$2" 2>&1)"; rc=$?; echo "$out"; out="$(dropw "$out")"; }
# 판정은 here-string 입력(파이프 + pipefail에서 grep -q 조기 종료로 생기는 SIGPIPE 오판 방지)
expect() { grep -qE -- "$1" <<<"$out" && ok "$1" || ng "$1"; }
expectF() { grep -qF -- "$1" <<<"$out" && ok "$1" || ng "$1"; }
reject() { grep -qE -- "$1" <<<"$out" && ng "없어야 함: $1" || ok "없음: $1"; }
rc_is()  { [ "$rc" "$1" 0 ] && ok "exit $rc" || ng "exit $rc"; }
# same "<기대>": 경고 줄을 뺀 출력 전체가 기대와 같음(줄 순서·개수 포함)
same() { j="$(grep -v '^Warning:' <<<"$out")"; [ "$j" = "$1" ] && ok "출력 = $(tr '\n' '|' <<<"$1")" || ng "출력 = $(tr '\n' '|' <<<"$1") (실제: $(tr '\n' '|' <<<"$j"))"; }
# tagset "<tag 공백 구분, 정렬>": tags/list 응답의 저장소 이름이 kca19/web이고 tag 집합이 같음
tagset() { n="$(grep -oE '"name":"[^"]*"' <<<"$out")"; g="$(sed -E 's/.*"tags":\[([^]]*)\].*/\1/' <<<"$out" | tr -d '"' | tr ',' '\n' | LC_ALL=C sort | tr '\n' ' ' | sed 's/ $//')"
  [ "$n" = '"name":"kca19/web"' ] && [ "$g" = "$1" ] && ok "tag 집합 = $1" || ng "tag 집합 = $1 (실제: $n $g)"; }
# settle_all <명령> <정규식...>: 정책 webhook 반영까지 재시도(2초 간격 30회 = 60초), 출력에 정규식이 모두 있으면 0, 시간 초과는 1(호출한 쪽이 판정)
settle_all() { c="$1"; shift; for _ in $(seq 1 30); do o="$(eval "$c" 2>&1)"; o="$(dropw "$o")"; a=0; for p in "$@"; do grep -qE -- "$p" <<<"$o" || { a=1; break; }; done; [ "$a" = 0 ] && return 0; sleep 2; done; echo "WARN: 반영 대기 시간 초과: $c"; return 1; }
# settle_eq <기대 전체 출력> <명령>: 종료 0 + 경고 줄을 뺀 출력 전체가 기대와 같을 때까지 재시도
settle_eq() { for _ in $(seq 1 30); do o="$(eval "$2" 2>&1)" && [ "$(dropw "$o")" = "$1" ] && return 0; sleep 2; done; echo "WARN: 반영 대기 시간 초과: $2"; return 1; }
# 서버 dry-run Pod 제출(저장 안 함, 요청당 10초): webhook 반영 확인용, probe_ia는 저장될 image·검증 주석 출력
probe() { echo "kubectl -n kca19 run kca19-probe --image=$1 --restart=Never --dry-run=server --request-timeout=10s 2>&1"; }
probe_ia() { echo "kubectl -n kca19 run kca19-probe --image=$1 --restart=Never --dry-run=server --request-timeout=10s -o jsonpath='{.spec.containers[0].image}{\"\\n\"}{.metadata.annotations.kyverno\\.io/verify-images}{\"\\n\"}'"; }
# rx <문자열>: 정규식 특수문자 이스케이프(고정 문구를 정규식 판정에 넣을 때)
rx() { sed -e 's#[][\$*.^|+?(){}]#\\&#g' <<<"$1"; }
# 거부 문구(webhook·정책·규칙 줄)
WMUT='admission webhook "mutate.kyverno.svc-fail" denied the request'
WVAL='admission webhook "validate.kyverno.svc-fail" denied the request'
WPOL='admission webhook "validate-policy.kyverno.svc" denied the request'
# 가이드와 같은 명령(steps.json과 같은 문자열, 키 경로만 \$KEY_DIR)
W=kca19-registry:5000/kca19/web
ACC="-H 'Accept: application/vnd.oci.image.index.v1+json' -H 'Accept: application/vnd.oci.image.manifest.v1+json' -H 'Accept: application/vnd.docker.distribution.manifest.v2+json'"
D1C="D1=\$(curl -sI $ACC http://localhost:5019/v2/kca19/web/manifests/v1 | tr -d '\\r' | awk 'tolower(\$1)==\"docker-content-digest:\"{print \$2}')"
TAGS="curl -s http://localhost:5019/v2/kca19/web/tags/list"
SIGN="COSIGN_PASSWORD= cosign sign --key \"\$KEY_DIR/cosign.key\" --tlog-upload=false --use-signing-config=false --new-bundle-format=false -y \"localhost:5019/kca19/web@\$D1\""
VER() { echo "cosign verify --key \"\$KEY_DIR/cosign.pub\" --insecure-ignore-tlog=true localhost:5019/kca19/web:$1 2>&1 | grep -v -e '^WARNING' -e '^\$'"; }
RUN() { echo "kubectl -n kca19 run $1 --image=$2 --restart=Never --labels=lecture.kca/lab=kca19${3:-}"; }
GETIA() { echo "kubectl -n kca19 get pod $1 -o jsonpath='{.spec.containers[0].image}{\"\\n\"}{.metadata.annotations.kyverno\\.io/verify-images}{\"\\n\"}'"; }
IMGQ="kubectl create --dry-run=server -f 01-pod-images.yaml -o jsonpath='{.metadata.annotations.kca19\\.io/frontend}{\"\\n\"}{.metadata.annotations.kca19\\.io/helper}{\"\\n\"}'"
# papply <단계> <파일> <정책> <created|configured>: 정책 적용·Ready 대기(가이드의 sleep 3 대신 settle이 반영 대기)
papply() {
  step "$1p" "kubectl apply -f $2 && kubectl wait --for=condition=Ready clusterpolicy/$3 --timeout=60s"
  rc_is -eq; expect "^clusterpolicy\\.kyverno\\.io/$3 $4\$"; expect "^clusterpolicy\\.kyverno\\.io/$3 condition met\$"
}
# 레지스트리 기준값(판정용): web:v1 digest
D1="$(reg_digest kca19/web v1)"
case "$D1" in sha256:*) ;; *) echo "STOP: kca19/web:v1 digest 확인 실패(./setup.sh 재실행)"; exit 1 ;; esac
H1="${D1#sha256:}"

# 0: 준비 상태
step 0a "curl -s http://localhost:5019/v2/_catalog"
rc_is -eq; same '{"repositories":["kca19/app","kca19/tools","kca19/web"]}'
step 0b "kubectl -n kyverno get deploy kyverno-admission-controller -o jsonpath='{range .spec.template.spec.containers[0].args[*]}{@}{\"\\n\"}{end}' | grep -i insecure"
rc_is -eq; same "--allowInsecureRegistry=true"
step 0c "kubectl -n kyverno get secret kca19-cosign -o jsonpath='{.data.cosign\\.pub}' | base64 -d | head -1"
rc_is -eq; same "-----BEGIN PUBLIC KEY-----"
step 0d "ls \"\$KEY_DIR\""
rc_is -eq; same "cosign.key
cosign.pub"
step 0e "kubectl get clusterpolicy"
rc_is -eq; expect '^No resources found'
# 실습 외 ClusterPolicy가 있으면 verifyImages·mutate 결과가 섞여 이후 판정이 무의미
grep -q '^No resources found' <<<"$out" || { echo "STOP: 실습 외 ClusterPolicy 존재(reset 대상 아님), 확인 후 다시 실행"; echo "RESULT pass=$pass fail=$((fail+1))"; exit 1; }

# 1: 서명 전 (적용 전)
step 1a "$D1C; echo \"D1=\$D1\""
rc_is -eq; same "D1=$D1"
step 1b "$TAGS"
# registry 2.8.3 tags/list 순서는 정렬되지 않음: tag 집합으로 비교
rc_is -eq; tagset "v1 v2"
# 2: 서명 → sha256-<hex>.sig tag (적용 후, 1 ↔ 2)
step 2a "$D1C
$SIGN"
rc_is -eq; expectF 'Pushing signature to: localhost:5019/kca19/web'
step 2b "$TAGS"
rc_is -eq; tagset "sha256-$H1.sig v1 v2"
# 3: 호스트 cosign verify
step 3a "$(VER v1)"
rc_is -eq; expectF 'The signatures were verified against the specified public key'; expectF "\"docker-manifest-digest\":\"$D1\""
step 3b "$(VER v2)"
# pipefail: cosign 비영 종료값이 그대로(L3 실측 10), 가이드 복사 실행(pipefail 없음)은 마지막 grep 종료 0
rc_is -ne; expectF 'no signatures found'; reject 'verified against'

# 4: Rekor 확인 켜짐 → 서명한 v1도 거부 (적용 전)
papply 4 11-cpol-web-rekor.yaml kca19-verify-web created
# 거부 사유: 서명에 Rekor 기록 없음(L3), 클러스터가 Rekor에 접속 못 하면 rekor.sigstore.dev 접속 오류(둘 다 Rekor 확인이 켜진 상태)
R4="^  verify-web: '$(rx "failed to verify image $W:v1: ").*(signature not found in transparency log|rekor\\.sigstore\\.dev)"
settle_all "$(probe $W:v1)" "$(rx "$WMUT")" '^kca19-verify-web:$' "$R4" || ng "4단계 webhook 반영 대기 초과"
step 4b "$(RUN w-rekor $W:v1 ' 2>&1')"
rc_is -ne; expectF "$WMUT"; expect '^resource Pod/kca19/w-rekor was blocked due to the following policies'; expect '^kca19-verify-web:$'
expect "$R4"; reject '^pod/w-rekor created'
# 5: ignoreTlog → v1 통과·digest 추가, v2 거부 (적용 후, 4 ↔ 5)
papply 5 12-cpol-web.yaml kca19-verify-web configured
# 반영 대기: 서버 dry-run 결과의 image에 digest, 검증 주석 pass(정책 미반영·미매치면 image 그대로·주석 없음)
settle_eq "$W:v1@$D1
{\"$W@$D1\":\"pass\"}" "$(probe_ia $W:v1)" || ng "5단계 webhook 반영 대기 초과"
step 5b "$(RUN w-v1 $W:v1)"
rc_is -eq; same "pod/w-v1 created"
step 5c "$(GETIA w-v1)"
rc_is -eq; same "$W:v1@$D1
{\"$W@$D1\":\"pass\"}"
step 5d "$(RUN w-v2 $W:v2 ' 2>&1')"
rc_is -ne; expectF "$WMUT"; expect '^kca19-verify-web:$'
expectF "  verify-web: 'failed to verify image $W:v2: .attestors[0].entries[0].keys: no signatures found'"; reject '^pod/w-v2 created'
# 6: mutateDigest false → tag 참조 missing digest, digest 참조 통과 (적용 전)
papply 6 13-cpol-web-nomutate.yaml kca19-verify-web configured
settle_all "$(probe $W:v1)" "$(rx "$WVAL")" "^  verify-web: $(rx "missing digest for $W:v1")\$" || ng "6단계 webhook 반영 대기 초과"
step 6b "$(RUN w-nomut $W:v1 ' 2>&1')"
rc_is -ne; expectF "$WVAL"; expect '^kca19-verify-web:$'; expect "^  verify-web: $(rx "missing digest for $W:v1")\$"; reject '^pod/w-nomut created'
step 6c "$D1C
$(RUN w-digest "\"$W@\$D1\"")"
rc_is -eq; same "pod/w-digest created"
step 6d "kubectl -n kca19 get pod w-digest -o jsonpath='{.spec.containers[0].image}{\"\\n\"}'"
rc_is -eq; same "$W@$D1"
# 7: verifyDigest false → tag 그대로 (적용 후, 6 ↔ 7)
papply 7 14-cpol-web-tagok.yaml kca19-verify-web configured
# 반영 대기: image는 tag 그대로, 검증 주석 키도 tag(6단계 정책이면 missing digest 거부, 5단계 정책이면 digest 붙음)
settle_eq "$W:v1
{\"$W:v1\":\"pass\"}" "$(probe_ia $W:v1)" || ng "7단계 webhook 반영 대기 초과"
step 7b "$(RUN w-tag $W:v1)"
rc_is -eq; same "pod/w-tag created"
step 7c "$(GETIA w-tag)"
rc_is -eq; same "$W:v1
{\"$W:v1\":\"pass\"}"
# 8: Audit + mutateDigest 기본 → 정책 거부
step 8 "kubectl apply --dry-run=server -f 15-cpol-web-audit.yaml 2>&1"
rc_is -ne; expectF "$WPOL"; expectF 'spec.rules[0].verifyImages[0].mutateDigest: Invalid value: true: mutateDigest must be set to false'
reject '^clusterpolicy\.kyverno\.io/kca19-audit-web (created|configured)'
step 8b "kubectl get clusterpolicy kca19-audit-web --ignore-not-found -o name"
rc_is -eq; reject 'kca19-audit-web'
# 9: images 변수
step 9a "kubectl delete -f 14-cpol-web-tagok.yaml"
rc_is -eq; expectF 'clusterpolicy.kyverno.io "kca19-verify-web" deleted'
papply 9 16-cpol-images.yaml kca19-images created
settle_eq "registry=kca19-registry:5000 path=kca19/web name=web tag=v2
registry=kca19-registry:5000 path=kca19/tools name=tools tag=1.0" "$IMGQ" || ng "9단계 webhook 반영 대기 초과"
step 9b "$IMGQ"
rc_is -eq; same "registry=kca19-registry:5000 path=kca19/web name=web tag=v2
registry=kca19-registry:5000 path=kca19/tools name=tools tag=1.0"
# 저장된 Pod: 통과한 3개만(거부 3개·dry-run 미저장)
step 9p "kubectl -n kca19 get pods -o name | LC_ALL=C sort"
rc_is -eq; same "pod/w-digest
pod/w-tag
pod/w-v1"

# 실습형 문항 KCA-D5-068: 학습자 답안(KCA_Q068_FILE) 또는 풀이 파일 판정, 처음 상태(reset: Namespace kca19만, 정책 없음)에서 시작
SOL="${KCA_Q068_FILE:-../../exams/items/KCA-D5-068.solution.yaml}"
A="kca19-registry:5000/kca19"
# 문항 검증 명령 6개(문항 원문 그대로)
Q1="kubectl wait clusterpolicy/kca19-verify-app --for=condition=Ready --timeout=60s >/dev/null && kubectl get clusterpolicy kca19-verify-app -o jsonpath='{.metadata.name} lab={.metadata.labels.lecture\\.kca/lab}{\"\\n\"}{range .spec.rules[*]}{.name} action={.verifyImages[0].failureAction} key={.verifyImages[0].attestors[0].entries[0].keys.publicKeys} tlog={.verifyImages[0].attestors[0].entries[0].keys.rekor.ignoreTlog}{\"\\n\"}{end}'"
Q2="kubectl -n kca19 run app-signed --image=kca19-registry:5000/kca19/app:signed --restart=Never --labels=lecture.kca/lab=kca19 >/dev/null && kubectl -n kca19 get pod app-signed -o jsonpath='{.spec.containers[0].image}{\"\\n\"}{.metadata.annotations.kyverno\\.io/verify-images}{\"\\n\"}' | sed -E 's/sha256:[0-9a-f]{64}/sha256:<d>/g'"
Q3="kubectl -n kca19 run app-unsigned --image=kca19-registry:5000/kca19/app:unsigned --restart=Never --labels=lecture.kca/lab=kca19 2>&1"
Q4="kubectl -n kca19 run app-other --image=kca19-registry:5000/kca19/app:other --restart=Never --labels=lecture.kca/lab=kca19 2>&1"
Q5="kubectl -n kca19 run tools --image=kca19-registry:5000/kca19/tools:1.0 --restart=Never --labels=lecture.kca/lab=kca19 >/dev/null && kubectl -n kca19 get pod tools -o jsonpath='tools={.spec.containers[0].image}{\"\\n\"}'"
Q6="kubectl -n kca19 run app-extra --image=kca19-registry:5000/kca19/app-extra:1.0 --restart=Never --labels=lecture.kca/lab=kca19 2>&1"
q068_check() {
  step "$1a" "$Q1"
  rc_is -eq; same "kca19-verify-app lab=kca19
verify-app action=Enforce key=k8s://kyverno/kca19-cosign tlog=true"
  # 문항 명령 밖: webhook 반영 대기(서명 없는 app 서버 dry-run이 과제 정책으로 거부), 틀린 답안이면 60초 뒤 그대로 판정
  settle_all "$(probe $A/app:unsigned)" "$(rx "$WMUT")" '^kca19-verify-app:$' >/dev/null || echo "WARN: 과제 정책 반영 대기 60초 초과, 그대로 판정"
  step "$1b" "$Q2"
  rc_is -eq; same "$A/app:signed@sha256:<d>
{\"$A/app@sha256:<d>\":\"pass\"}"
  step "$1c" "$Q3"
  rc_is -ne; vblock app-unsigned "$A/app:unsigned" 'no signatures found'
  step "$1d" "$Q4"
  rc_is -ne; vblock app-other "$A/app:other" 'no matching signatures: invalid signature when validating ASN.1 encoded signature'
  step "$1e" "$Q5"
  rc_is -eq; same "tools=$A/tools:1.0"; reject '@sha256'
  # app으로 시작하는 다른 저장소(app-extra, 레지스트리에 없음)는 검증 대상 아님: admission 통과
  step "$1f" "$Q6"
  rc_is -eq; same "pod/app-extra created"
}
# vblock <Pod> <image> <사유>: mutate webhook 거부, 그 Pod 블록·정책 kca19-verify-app·규칙 verify-app 줄에 이미지와 사유, 생성 줄 없음
vblock() {
  expectF "$WMUT"; expect "^resource Pod/kca19/$1 was blocked due to the following policies"; expect '^kca19-verify-app:$'
  expect "^  verify-app: '$(rx "failed to verify image $2: ").*$(rx "$3")'\$"; reject "^pod/$1 created"
}
if [ -f "$SOL" ]; then
  echo; echo "초기화: 과제 시작 상태(Namespace kca19만, 정책 없음)"
  ( lab_reset ) || { echo "STOP: 과제 전 reset 실패"; exit 1; }
  step Q068 "kubectl apply -f \"\$SOL\""
  rc_is -eq; expect '^clusterpolicy\.kyverno\.io/kca19-verify-app (created|configured|unchanged)$'
  if [ "$rc" -eq 0 ]; then
    q068_check Q068
    # 추가(문항 명령 밖): 적용 범위가 Pod 이름·라벨로 좁혀지지 않음(이름·라벨이 다른 서버 dry-run도 거부)
    step Q068x "kubectl -n kca19 run x-other-name --image=$A/app:unsigned --restart=Never --dry-run=server 2>&1"
    rc_is -ne; vblock x-other-name "$A/app:unsigned" 'no signatures found'
    # 추가(문항 명령 밖): 붙은 digest = 레지스트리의 app:signed digest, 정책 라벨
    A1="$(reg_digest kca19/app signed)"
    step Q068g "kubectl -n kca19 get pod app-signed -o jsonpath='{.spec.containers[0].image}{\"\\n\"}'"
    rc_is -eq; same "$A/app:signed@$A1"
    step Q068l "kubectl get clusterpolicy -l lecture.kca/lab=kca19 -o name"
    rc_is -eq; same "clusterpolicy.kyverno.io/kca19-verify-app"
  else
    ng "Q068 답안 적용 실패, 과제 판정 생략"
  fi
  step Q068z "kubectl delete -f \"\$SOL\" --ignore-not-found && kubectl -n kca19 delete pod -l lecture.kca/lab=kca19 --ignore-not-found"
  rc_is -eq
  # 음성(풀이 파일일 때만, 판정 기준 점검): 오답 사본 6개가 각각 문항 명령 하나에서 걸리는지
  #   wild: kca19/* 한 줄 → tools 거부, exact: kca19/app 한 줄 → app:unsigned 생성, appstar: app:* → app* → app-extra 거부
  #   notlog: Rekor 두 줄 삭제 → app:signed 거부, nomut: mutateDigest false → missing digest, audit: Audit → 정책 거부
  if [ -z "${KCA_Q068_FILE:-}" ]; then
    for v in wild exact appstar notlog nomut audit; do
      NEG="$(mktemp "${TMPDIR:-/tmp}/kca19-q068-XXXXXX")" || { ng "Q068n 임시 파일 생성 실패"; continue; }
      case "$v" in
        wild)   sed -E 's#/kca19/app:\*"#/kca19/*"#; /\/kca19\/app@\*"/d' "$SOL" > "$NEG"; CHK='/kca19/\*"' ;;
        exact)  sed -E 's#/kca19/app:\*"#/kca19/app"#; /\/kca19\/app@\*"/d' "$SOL" > "$NEG"; CHK='/kca19/app"' ;;
        appstar) sed -E 's#/kca19/app:\*"#/kca19/app*"#' "$SOL" > "$NEG"; CHK='/kca19/app\*"' ;;
        notlog) sed -E '/^ +(rekor:|ignoreTlog: true)$/d' "$SOL" > "$NEG"; CHK='' ;;
        nomut)  awk '{print} /^ +failureAction: Enforce$/{sub(/failureAction: Enforce/,"mutateDigest: false"); print}' "$SOL" > "$NEG"; CHK='^ +mutateDigest: false$' ;;
        audit)  sed -E 's/failureAction: Enforce$/failureAction: Audit/' "$SOL" > "$NEG"; CHK='failureAction: Audit$' ;;
      esac
      if { [ -z "$CHK" ] || grep -qE "$CHK" "$NEG"; } && ! cmp -s "$SOL" "$NEG"; then
        echo; echo "초기화: 음성 확인($v) 시작 상태"
        ( lab_reset ) || { rm -f "${NEG:?}"; echo "STOP: 음성 확인 전 reset 실패"; exit 1; }
        if [ "$v" = exact ]; then
          # 반영 근거용 시작 상태: 풀이 정책으로 app:unsigned 거부 확인 → 같은 이름 정책을 사본으로 교체
          step "Q068n-$v-0" "kubectl apply -f \"\$SOL\""
          rc_is -eq; settle_all "$(probe $A/app:unsigned)" "$(rx "$WMUT")" '^kca19-verify-app:$' || ng "Q068n-$v 시작 상태 반영 대기 초과"
        fi
        step "Q068n-$v" "kubectl apply -f \"\$NEG\" 2>&1"
        case "$v" in
          audit)
            rc_is -ne; expectF "$WPOL"; expectF 'mutateDigest must be set to false' ;;
          wild)
            rc_is -eq; settle_all "$(probe $A/tools:1.0)" "$(rx "$WMUT")" '^kca19-verify-app:$' || ng "Q068n-$v 반영 대기 초과"
            step "Q068n-$v-e" "$Q5"; rc_is -ne; vblock tools "$A/tools:1.0" 'no signatures found'; reject '^tools=' ;;
          appstar)
            rc_is -eq; settle_all "$(probe $A/app-extra:1.0)" "$(rx "$WMUT")" '^kca19-verify-app:$' || ng "Q068n-$v 반영 대기 초과"
            step "Q068n-$v-f" "$Q6"; rc_is -ne; expectF "$WMUT"; expect '^kca19-verify-app:$'
            # 사유 문구(레지스트리 조회 실패)는 L3 미확인: 규칙 줄에 app-extra 이미지가 있는지만
            expect "^  verify-app: .*$(rx "$A/app-extra:1.0")"; reject '^pod/app-extra created' ;;
          exact)
            # 반영 근거: 풀이 정책의 app:unsigned 거부가 사본 교체 뒤 사라질 때까지 대기
            rc_is -eq; settle_all "$(probe $A/app:unsigned)" '^pod/kca19-probe created \(server dry run\)$' || ng "Q068n-$v 반영 대기 초과"
            step "Q068n-$v-c" "$Q3"; rc_is -eq; expect '^pod/app-unsigned created$' ;;
          notlog)
            rc_is -eq; settle_all "$(probe $A/app:signed)" "$(rx "$WMUT")" '^kca19-verify-app:$' || ng "Q068n-$v 반영 대기 초과"
            step "Q068n-$v-b" "$Q2"; rc_is -ne; vblock app-signed "$A/app:signed" ''; expect '(signature not found in transparency log|rekor\.sigstore\.dev)'; reject 'pass' ;;
          nomut)
            rc_is -eq; settle_all "$(probe $A/app:signed)" "$(rx "$WVAL")" "^  verify-app: $(rx "missing digest for $A/app:signed")\$" || ng "Q068n-$v 반영 대기 초과"
            step "Q068n-$v-b" "$Q2"; rc_is -ne; expectF "$WVAL"; expect "^  verify-app: $(rx "missing digest for $A/app:signed")\$"; reject 'pass' ;;
        esac
        step "Q068n-$v-z" "kubectl delete -f \"\$NEG\" --ignore-not-found && kubectl -n kca19 delete pod -l lecture.kca/lab=kca19 --ignore-not-found"
        rc_is -eq
      else
        ng "Q068n-$v 음성 사본을 만들 수 없음(풀이 구조 확인)"
      fi
      rm -f "${NEG:?}"
    done
  fi
elif [ -n "${KCA_Q068_FILE:-}" ]; then
  ng "KCA_Q068_FILE 없음: $KCA_Q068_FILE"
else
  echo; echo "SKIP: 문항 풀이 파일 없음(학습자 패키지), KCA-D5-068 판정 생략"
fi
echo; echo "RESULT pass=$pass fail=$fail"
echo "실습 리소스는 남겨 둠. 초기화: ./reset.sh"
[ "$fail" -eq 0 ]
