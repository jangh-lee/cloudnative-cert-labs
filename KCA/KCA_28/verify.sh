#!/usr/bin/env bash
# usage: ./verify.sh
# 로컬 out/ 삭제 후 가이드 전 단계(0~9)·과제를 자동 실행하고 단계별 PASS/FAIL 판정. 클러스터 없음(Kyverno CLI v1.19.2만)
# 과제 KCA-D3-028 답안: KCA_Q028_FILE → answer/kca28-query.jp → exams 풀이 순(학습자 패키지에 풀이 없음 → 답안이 없으면 SKIP)
set -uo pipefail
. "$(dirname "$0")/lib.sh"
mode_init "${1:-}"
kyverno_check
SOLF="$LAB_DIR/../../exams/items/KCA-D3-028.solution.yaml"
QSRC=""; QTMP=""
cleanup() { [ -z "$QTMP" ] || rm -rf "${QTMP:?}"; }
trap cleanup EXIT
# 답안 경로: 지정값은 호출 위치 기준 → 실습 폴더 기준 순으로 찾아 절대 경로로 고정
if [ -n "${KCA_Q028_FILE:-}" ]; then
  case "$KCA_Q028_FILE" in
    /*) ;;
    *) if [ -f "$KCA_Q028_FILE" ]; then KCA_Q028_FILE="$PWD/$KCA_Q028_FILE"; elif [ -f "$LAB_DIR/$KCA_Q028_FILE" ]; then KCA_Q028_FILE="$LAB_DIR/$KCA_Q028_FILE"; fi ;;
  esac
  [ -f "$KCA_Q028_FILE" ] || { echo "STOP: KCA_Q028_FILE 없음: $KCA_Q028_FILE (실습 판정 전 중단)"; exit 1; }
  # 초기화가 out/ 를 지우므로 out/ 안 답안은 받지 않음
  case "$(cd "$(dirname "$KCA_Q028_FILE")" && pwd)/" in "$OUT_DIR"/*) echo "STOP: 답안이 out/ 안에 있음(초기화로 삭제됨): answer/ 등 다른 위치로 옮긴 뒤 재실행"; exit 1 ;; esac
  QSRC="지정 파일"
elif [ -f "$LAB_DIR/answer/kca28-query.jp" ]; then
  KCA_Q028_FILE="$LAB_DIR/answer/kca28-query.jp"; QSRC="answer/kca28-query.jp"
elif [ -f "$SOLF" ]; then
  # 풀이는 YAML 한 키(answer/kca28-query.jp)에 식을 담음 → jp query로 값만 꺼냄(머리 줄 + 식 한 줄)
  QTMP="$(mktemp -d "${TMPDIR:-/tmp}/kca28-q028-XXXXXX")" || { echo "STOP: 임시 폴더 생성 실패"; exit 1; }
  raw="$("$KYVERNO" jp query -i "$SOLF" -u '"answer/kca28-query.jp"' 2>&1)"; xrc=$?
  [ "$xrc" -eq 0 ] && [ "$(printf '%s\n' "$raw" | sed -n 1p)" = '# "answer/kca28-query.jp"' ] && [ "$(printf '%s\n' "$raw" | wc -l | tr -d ' ')" = 2 ] \
    || { echo "STOP: 풀이에서 식을 꺼내지 못함(rc=$xrc): $(printf '%s' "$raw" | head -n 1)"; exit 1; }
  printf '%s\n' "$raw" | tail -n 1 > "$QTMP/sol.jp"
  KCA_Q028_FILE="$QTMP/sol.jp"; QSRC="풀이"
fi
# 답안 구조(초기화 전): 공백 아닌 내용이 있어야 함(식 오류 판정은 검증 명령의 종료 코드로)
if [ -n "$QSRC" ]; then
  grep -q '[^[:space:]]' "$KCA_Q028_FILE" || { echo "STOP: 답안 파일이 비어 있음: $(tilde "$KCA_Q028_FILE")"; exit 1; }
  export KCA_Q028_FILE
fi
cd "$LAB_DIR" || { echo "STOP: 실습 폴더 이동 실패: $LAB_DIR"; exit 1; }
echo "초기화: 로컬 out/ 삭제"
( local_reset ) || { echo "STOP: 로컬 초기화 실패"; exit 1; }
echo "kyverno $kyv ($(tilde "$KYVERNO")), 과제 답안: ${QSRC:-없음}, 클러스터: 없음(이 실습은 사용 안 함)"

pass=0; fail=0
ok()  { echo "PASS: $1"; pass=$((pass+1)); }
ng()  { echo "FAIL: $1"; fail=$((fail+1)); }
# step: 출력(stdout·stderr 터미널 순서) 그대로 기록, rc는 셸 종료 코드(kyverno 명령은 끝의 echo가 rc=<종료 코드> 줄을 출력)
step() { echo; echo "## $1"; echo "\$ $2"; out="$(eval "$2" 2>&1)"; rc=$?; echo "$out"; }
# 판정은 here-string 입력(파이프 + pipefail에서 grep -q 조기 종료로 생기는 SIGPIPE 오판 방지)
expect_f() { grep -qF -- "$1" <<<"$out" && ok "$1" || ng "$1"; }
reject_f() { grep -qF -- "$1" <<<"$out" && ng "없어야 함: $1" || ok "없음: $1"; }
line_is()  { grep -qxF -- "$1" <<<"$out" && ok "줄 = $1" || ng "줄 = $1"; }
# rcl N: 출력에서 rc= 로 시작하는 줄이 정확히 하나, 그 줄이 rc=N
rcl() { r="$(grep -E '^rc=' <<<"$out")"; [ "$r" = "rc=$1" ] && ok "kyverno 종료 코드 $1" || ng "kyverno 종료 코드 $(tr '\n' ' ' <<<"${r:-없음}")(기대 rc=$1)"; }
rc_is() { [ "$rc" "$1" 0 ] && ok "exit $rc" || ng "exit $rc"; }
# same: 출력 전체가 기대와 문자 단위로 같음(줄 순서·빈 줄 포함)
same() { [ "$out" = "$1" ] && ok "출력 = $(tr '\n' '|' <<<"$1")" || ng "출력 = $(tr '\n' '|' <<<"$1") (실제: $(tr '\n' '|' <<<"$out"))"; }
# cnt "<정규식>" N: 일치하는 줄 수가 정확히 N
cnt() { c="$(grep -cE -- "$1" <<<"$out")"; [ "$c" = "$2" ] && ok "$1 줄 $2개" || ng "$1 줄 ${c}개 (기대 $2)"; }

# 0: 머리 줄 # <식>, 문자열 JSON 따옴표 / -u
IFS= read -r -d '' C <<'QCMD' || true
kyverno jp query -i 10-pod.yaml 'metadata.name'; echo "rc=$?"
QCMD
C="${C%$'\n'}"
IFS= read -r -d '' X <<'QEXP' || true
# metadata.name
"shop-checkout-7f9c"
rc=0
QEXP
X="${X%$'\n'}"
step 0.0 "$C"; rc_is -eq; same "$X"; rcl 0
IFS= read -r -d '' C <<'QCMD' || true
kyverno jp query -u -i 10-pod.yaml 'metadata.name'; echo "rc=$?"
QCMD
C="${C%$'\n'}"
IFS= read -r -d '' X <<'QEXP' || true
# metadata.name
shop-checkout-7f9c
rc=0
QEXP
X="${X%$'\n'}"
step 0.1 "$C"; rc_is -eq; same "$X"; rcl 0

# 1: 표준 입력 안내 2줄은 표준 출력(2>/dev/null로 안 지워짐) / -i는 안내 없음 / 식 표준 입력은 머리 줄 뒤 빈 줄
IFS= read -r -d '' C <<'QCMD' || true
cat 10-pod.yaml | kyverno jp query -u 'metadata.namespace' 2>/dev/null; echo "rc=$?"
QCMD
C="${C%$'\n'}"
IFS= read -r -d '' X <<'QEXP' || true
Reading from terminal input.
Enter input object and hit Ctrl+D.
# metadata.namespace
kca28
rc=0
QEXP
X="${X%$'\n'}"
step 1.0 "$C"; rc_is -eq; same "$X"; rcl 0
IFS= read -r -d '' C <<'QCMD' || true
kyverno jp query -u -i 10-pod.yaml 'metadata.namespace' 2>/dev/null; echo "rc=$?"
QCMD
C="${C%$'\n'}"
IFS= read -r -d '' X <<'QEXP' || true
# metadata.namespace
kca28
rc=0
QEXP
X="${X%$'\n'}"
step 1.1 "$C"; rc_is -eq; same "$X"; rcl 0
IFS= read -r -d '' C <<'QCMD' || true
echo 'metadata.labels.tier' | kyverno jp query -u -i 10-pod.yaml 2>/dev/null; echo "rc=$?"
QCMD
C="${C%$'\n'}"
IFS= read -r -d '' X <<'QEXP' || true
Reading from terminal input.
Enter a jmespath expression and hit Ctrl+D.
# metadata.labels.tier

backend
rc=0
QEXP
X="${X%$'\n'}"
step 1.2 "$C"; rc_is -eq; same "$X"; rcl 0

# 2: 인자 식 먼저·-q 파일 나중, 파일 끝 줄바꿈 → 빈 줄 / 줄바꿈 없는 파일은 빈 줄 없음
IFS= read -r -d '' C <<'QCMD' || true
kyverno jp query -i 10-pod.yaml -q 20-names.jp 'metadata.name'; echo "rc=$?"
QCMD
C="${C%$'\n'}"
IFS= read -r -d '' X <<'QEXP' || true
# metadata.name
"shop-checkout-7f9c"
# spec.containers[].name

[
  "api",
  "proxy"
]
rc=0
QEXP
X="${X%$'\n'}"
step 2.0 "$C"; rc_is -eq; same "$X"; rcl 0
IFS= read -r -d '' C <<'QCMD' || true
mkdir -p out && printf '%s' 'spec.containers[].name' > out/names.jp && kyverno jp query -i 10-pod.yaml -q out/names.jp; echo "rc=$?"
QCMD
C="${C%$'\n'}"
IFS= read -r -d '' X <<'QEXP' || true
# spec.containers[].name
[
  "api",
  "proxy"
]
rc=0
QEXP
X="${X%$'\n'}"
step 2.1 "$C"; rc_is -eq; same "$X"; rcl 0

# 3: 기본 들여쓰기·키 이름순 / -c 한 줄
IFS= read -r -d '' C <<'QCMD' || true
kyverno jp query -i 10-pod.yaml 'metadata.labels'; echo "rc=$?"
QCMD
C="${C%$'\n'}"
IFS= read -r -d '' X <<'QEXP' || true
# metadata.labels
{
  "app": "shop",
  "tier": "backend"
}
rc=0
QEXP
X="${X%$'\n'}"
step 3.0 "$C"; rc_is -eq; same "$X"; rcl 0
IFS= read -r -d '' C <<'QCMD' || true
kyverno jp query -c -i 10-pod.yaml 'metadata.labels' 'spec.containers[].ports[].containerPort'; echo "rc=$?"
QCMD
C="${C%$'\n'}"
IFS= read -r -d '' X <<'QEXP' || true
# metadata.labels
{"app":"shop","tier":"backend"}
# spec.containers[].ports[].containerPort
[8000,9901,15000]
rc=0
QEXP
X="${X%$'\n'}"
step 3.1 "$C"; rc_is -eq; same "$X"; rcl 0

# 4: 2번 식 구문 오류에서 멈춤(3번 결과 없음) rc=1 / backtick 숫자는 3개 모두 rc=0
IFS= read -r -d '' C <<'QCMD' || true
kyverno jp query -i 10-pod.yaml 'metadata.name' 'truncate(metadata.name, 4)' 'spec.containers[].name'; echo "rc=$?"
QCMD
C="${C%$'\n'}"
IFS= read -r -d '' X <<'QEXP' || true
# metadata.name
"shop-checkout-7f9c"
Error: failed to compile JMESPath: truncate(metadata.name, 4), error: SyntaxError: Invalid token: tNumber
rc=1
QEXP
X="${X%$'\n'}"
step 4.0 "$C"; rc_is -eq; same "$X"; rcl 1
IFS= read -r -d '' C <<'QCMD' || true
kyverno jp query -i 10-pod.yaml 'metadata.name' 'truncate(metadata.name, `4`)' 'spec.containers[].name'; echo "rc=$?"
QCMD
C="${C%$'\n'}"
IFS= read -r -d '' X <<'QEXP' || true
# metadata.name
"shop-checkout-7f9c"
# truncate(metadata.name, `4`)
"shop"
# spec.containers[].name
[
  "api",
  "proxy"
]
rc=0
QEXP
X="${X%$'\n'}"
step 4.1 "$C"; rc_is -eq; same "$X"; rcl 0

# 5: 식 전체가 경로 → Unknown key rc=1 / 객체 안 null / 함수 인자 안 null → 기본값
IFS= read -r -d '' C <<'QCMD' || true
kyverno jp query -i 10-pod.yaml 'metadata.annotations'; echo "rc=$?"
QCMD
C="${C%$'\n'}"
IFS= read -r -d '' X <<'QEXP' || true
Error: error evaluating JMESPath expression: Unknown key "annotations" in path
rc=1
QEXP
X="${X%$'\n'}"
step 5.0 "$C"; rc_is -eq; same "$X"; rcl 1
IFS= read -r -d '' C <<'QCMD' || true
kyverno jp query -c -i 10-pod.yaml '{owner: metadata.annotations.owner, tier: metadata.labels.tier}'; echo "rc=$?"
QCMD
C="${C%$'\n'}"
IFS= read -r -d '' X <<'QEXP' || true
# {owner: metadata.annotations.owner, tier: metadata.labels.tier}
{"owner":null,"tier":"backend"}
rc=0
QEXP
X="${X%$'\n'}"
step 5.1 "$C"; rc_is -eq; same "$X"; rcl 0
IFS= read -r -d '' C <<'QCMD' || true
kyverno jp query -u -i 10-pod.yaml 'not_null(metadata.annotations.owner, `"none"`)'; echo "rc=$?"
QCMD
C="${C%$'\n'}"
IFS= read -r -d '' X <<'QEXP' || true
# not_null(metadata.annotations.owner, `"none"`)
none
rc=0
QEXP
X="${X%$'\n'}"
step 5.2 "$C"; rc_is -eq; same "$X"; rcl 0

# 6: {{ }} 구문 오류 / Pod 입력에서 request 경로 null → truncate 타입 오류 / request 입력 shop-che
IFS= read -r -d '' C <<'QCMD' || true
kyverno jp query -u -i 10-pod.yaml '{{ request.object.metadata.name | truncate(@, `8`) }}'; echo "rc=$?"
QCMD
C="${C%$'\n'}"
IFS= read -r -d '' X <<'QEXP' || true
Error: failed to compile JMESPath: {{ request.object.metadata.name | truncate(@, `8`) }}, error: SyntaxError: Expected tQuotedIdentifier or tUnquotedIdentifier
rc=1
QEXP
X="${X%$'\n'}"
step 6.0 "$C"; rc_is -eq; same "$X"; rcl 1
IFS= read -r -d '' C <<'QCMD' || true
kyverno jp query -u -i 10-pod.yaml 'request.object.metadata.name | truncate(@, `8`)'; echo "rc=$?"
QCMD
C="${C%$'\n'}"
IFS= read -r -d '' X <<'QEXP' || true
Error: error evaluating JMESPath expression: Invalid type for: <nil>, expected: []jmespath.JpType{"string"}
rc=1
QEXP
X="${X%$'\n'}"
step 6.1 "$C"; rc_is -eq; same "$X"; rcl 1
IFS= read -r -d '' C <<'QCMD' || true
kyverno jp query -u -i 11-request.yaml 'request.object.metadata.name | truncate(@, `8`)'; echo "rc=$?"
QCMD
C="${C%$'\n'}"
IFS= read -r -d '' X <<'QEXP' || true
# request.object.metadata.name | truncate(@, `8`)
shop-che
rc=0
QEXP
X="${X%$'\n'}"
step 6.2 "$C"; rc_is -eq; same "$X"; rcl 0

# 7: Kyverno 함수 51개 / 이름순 출력 / 표준 함수 빈 출력 rc=0 / image_normalize
IFS= read -r -d '' C <<'QCMD' || true
kyverno jp function | grep -c '^Name:'
QCMD
C="${C%$'\n'}"
IFS= read -r -d '' X <<'QEXP' || true
51
QEXP
X="${X%$'\n'}"
step 7.0 "$C"; rc_is -eq; same "$X"
IFS= read -r -d '' C <<'QCMD' || true
kyverno jp function truncate image_normalize; echo "rc=$?"
QCMD
C="${C%$'\n'}"
IFS= read -r -d '' X <<'QEXP' || true
Name: image_normalize
  Signature: image_normalize(string) string
  Note:      normalizes an image reference

Name: truncate
  Signature: truncate(string, number) string
  Note:      length argument must be enclosed in backticks; ex. "{{request.object.metadata.name | truncate(@, `9`)}}"

rc=0
QEXP
X="${X%$'\n'}"
step 7.1 "$C"; rc_is -eq; same "$X"; rcl 0
IFS= read -r -d '' C <<'QCMD' || true
kyverno jp function length; echo "rc=$?"
QCMD
C="${C%$'\n'}"
IFS= read -r -d '' X <<'QEXP' || true
rc=0
QEXP
X="${X%$'\n'}"
step 7.2 "$C"; rc_is -eq; same "$X"; rcl 0
IFS= read -r -d '' C <<'QCMD' || true
kyverno jp query -c -i 10-pod.yaml 'spec.containers[].image_normalize(image)'; echo "rc=$?"
QCMD
C="${C%$'\n'}"
IFS= read -r -d '' X <<'QEXP' || true
# spec.containers[].image_normalize(image)
["docker.io/python:3.12","docker.io/envoyproxy/envoy:v1.31"]
rc=0
QEXP
X="${X%$'\n'}"
step 7.3 "$C"; rc_is -eq; same "$X"; rcl 0

# 8: parse 없는 함수도 AST rc=0 / query unknown function rc=1 / -f 식 파일 / 구문 오류 위치
IFS= read -r -d '' C <<'QCMD' || true
kyverno jp parse 'to_title(metadata.name)'; echo "rc=$?"
QCMD
C="${C%$'\n'}"
IFS= read -r -d '' X <<'QEXP' || true
# to_title(metadata.name)
ASTFunctionExpression {
  value: "to_title"
  children: {
    ASTSubexpression {
      children: {
        ASTField {
          value: "metadata"
        }
        ASTField {
          value: "name"
        }
    }
}

rc=0
QEXP
X="${X%$'\n'}"
step 8.0 "$C"; rc_is -eq; same "$X"; rcl 0
IFS= read -r -d '' C <<'QCMD' || true
kyverno jp query -i 10-pod.yaml 'to_title(metadata.name)'; echo "rc=$?"
QCMD
C="${C%$'\n'}"
IFS= read -r -d '' X <<'QEXP' || true
Error: error evaluating JMESPath expression: unknown function: to_title
rc=1
QEXP
X="${X%$'\n'}"
step 8.1 "$C"; rc_is -eq; same "$X"; rcl 1
IFS= read -r -d '' C <<'QCMD' || true
kyverno jp parse -f 20-names.jp; echo "rc=$?"
QCMD
C="${C%$'\n'}"
IFS= read -r -d '' X <<'QEXP' || true
# spec.containers[].name

ASTProjection {
  children: {
    ASTFlatten {
      children: {
        ASTSubexpression {
          children: {
            ASTField {
              value: "spec"
            }
            ASTField {
              value: "containers"
            }
        }
    }
    ASTField {
      value: "name"
    }
}

rc=0
QEXP
X="${X%$'\n'}"
step 8.2 "$C"; rc_is -eq; same "$X"; rcl 0
IFS= read -r -d '' C <<'QCMD' || true
kyverno jp parse "spec.containers[?name == 'api'.image"; echo "rc=$?"
QCMD
C="${C%$'\n'}"
IFS= read -r -d '' X <<'QEXP' || true
Error: SyntaxError: Expected tRbracket, received: tEOF
spec.containers[?name == 'api'.image
                                    ^
rc=1
QEXP
X="${X%$'\n'}"
step 8.3 "$C"; rc_is -eq; same "$X"; rcl 1

# 9: 투영 안 [0] → [] / 파이프 뒤 [0] → "api", AST ASTProjection·ASTPipe
IFS= read -r -d '' C <<'QCMD' || true
kyverno jp query -c -i 10-pod.yaml 'spec.containers[].name[0]' 'spec.containers[].name | [0]'; echo "rc=$?"
QCMD
C="${C%$'\n'}"
IFS= read -r -d '' X <<'QEXP' || true
# spec.containers[].name[0]
[]
# spec.containers[].name | [0]
"api"
rc=0
QEXP
X="${X%$'\n'}"
step 9.0 "$C"; rc_is -eq; same "$X"; rcl 0
IFS= read -r -d '' C <<'QCMD' || true
kyverno jp parse 'spec.containers[].name[0]' 'spec.containers[].name | [0]' | grep -E '^(# |AST)'
QCMD
C="${C%$'\n'}"
IFS= read -r -d '' X <<'QEXP' || true
# spec.containers[].name[0]
ASTProjection {
# spec.containers[].name | [0]
ASTPipe {
QEXP
X="${X%$'\n'}"
step 9.1 "$C"; rc_is -eq; same "$X"
if [ ! -f out/names.jp ]; then ng "out/names.jp 없음"; elif [ -n "$(tail -c 1 out/names.jp)" ]; then ok "out/names.jp 끝 줄바꿈 없음"; else ng "out/names.jp 끝 줄바꿈 있음"; fi
[ -z "$(tail -c 1 20-names.jp)" ] && ok "20-names.jp 끝 줄바꿈 있음" || ng "20-names.jp 끝 줄바꿈 없음"

# 실습형 문항 KCA-D3-028: 문항 검증 명령 2개(문항 원문 그대로), 정답 상태 줄(!는 없어야 함)
IFS= read -r -d '' Q1 <<'QCMD' || true
d="$(mktemp -d)"; f="${KCA_Q028_FILE:-answer/kca28-query.jp}"
cat > "$d/a.yaml" <<'Y'
apiVersion: v1
kind: Pod
metadata:
  name: web-frontend-0001
  namespace: kca28
spec:
  containers:
    - name: app
      image: nginx:1.27
      ports:
        - containerPort: 8080
    - name: side
      image: ghcr.io/kca/side:2.0
Y
out="$(kyverno jp query -c -i "$d/a.yaml" -q "$f")"; rc=$?; printf 'a=%s\n' "$(printf '%s\n' "$out" | tail -n 1)"; echo "rc=${rc}"; rm -rf "${d:?}"
QCMD
Q1="${Q1%$'\n'}"
IFS= read -r -d '' X1 <<'QEXP' || true
a={"nondocker":["side"],"ports":1,"short":"web-front"}
rc=0
!rc=1
QEXP
X1="${X1%$'\n'}"
IFS= read -r -d '' Q2 <<'QCMD' || true
d="$(mktemp -d)"; f="${KCA_Q028_FILE:-answer/kca28-query.jp}"
cat > "$d/b.yaml" <<'Y'
apiVersion: v1
kind: Pod
metadata:
  name: db
  namespace: kca28
spec:
  initContainers:
    - name: init
      image: quay.io/kca/init:1
      ports:
        - containerPort: 9000
  containers:
    - name: api
      image: registry.k8s.io/pause:3.10
      ports:
        - containerPort: 8443
    - name: cache
      image: redis:7
      ports:
        - containerPort: 6379
        - containerPort: 6380
Y
cat > "$d/c.yaml" <<'Y'
apiVersion: v1
kind: Pod
metadata:
  name: batch-runner-42
  namespace: kca28
spec:
  containers:
    - name: job
      image: docker.io/library/busybox:1.36
    - name: tool
      image: localhost:5000/kca/tool:1
Y
for x in b c; do out="$(kyverno jp query -c -i "$d/$x.yaml" -q "$f")"; rc=$?; printf '%s=%s\n' "$x" "$(printf '%s\n' "$out" | tail -n 1)"; echo "rc=${rc}"; done; rm -rf "${d:?}"
QCMD
Q2="${Q2%$'\n'}"
IFS= read -r -d '' X2 <<'QEXP' || true
b={"nondocker":["init","api"],"ports":3,"short":"db"}
c={"nondocker":["tool"],"ports":0,"short":"batch-run"}
!rc=1
QEXP
X2="${X2%$'\n'}"
# qcheck <기대 블록>: "!문구" 없음, "rc=N"은 rc 줄 하나·값 일치, "<입력>=..." 결과 줄은 한 줄 전체, 나머지 포함
qcheck() {
  while IFS= read -r l; do
    [ -n "$l" ] || continue
    case "$l" in
      '!'*) reject_f "${l#!}" ;;
      rc=*) rcl "${l#rc=}" ;;
      [abc]=*) line_is "$l" ;;
      *) expect_f "$l" ;;
    esac
  done <<EOF_X
$1
EOF_X
}
# 결과 줄 묶음: 검증 1은 a 한 줄·rc 한 줄, 검증 2는 b·c 한 줄씩·rc=0 두 줄(rc 줄은 rc=0만)
shape1() { cnt '^a=' 1; cnt '^[bc]=' 0; }
shape2() { cnt '^b=' 1; cnt '^c=' 1; cnt '^a=' 0; cnt '^rc=' 2; cnt '^rc=0$' 2; }
# nline <입력> <정답 결과 줄>: 그 입력의 결과 줄이 정답과 다름
nline() { r="$(grep -E "^$1=" <<<"$out")"; [ -n "$r" ] && [ "$r" != "$2" ] && ok "음성: $1 결과 줄이 정답과 다름($r)" || ng "음성: $1 결과 줄이 정답과 같거나 없음(${r:-없음})"; }
A_OK='a={"nondocker":["side"],"ports":1,"short":"web-front"}'
B_OK='b={"nondocker":["init","api"],"ports":3,"short":"db"}'
if [ -n "$QSRC" ]; then
  echo; echo "과제 답안: $QSRC ($(tilde "$KCA_Q028_FILE"))"
  step Q028a "$Q1"; qcheck "$X1"; shape1
  step Q028b "$Q2"; qcheck "$X2"; shape2
  # 음성(풀이일 때만, 판정 기준 점검): 틀린 답안 4종이 정답 상태와 달라야 함
  if [ "$QSRC" = "풀이" ]; then
    SOL="$KCA_Q028_FILE"; NEG="$QTMP/negative.jp"
    # mkneg <설명> <sed 식>: 풀이 사본을 바꾸고 실제로 달라졌는지 확인
    mkneg() { sed "$2" "$SOL" > "$NEG" && ! cmp -s "$SOL" "$NEG"; }
    if mkneg "정규화 없음" 's/image_normalize(image)/image/'; then
      KCA_Q028_FILE="$NEG"; step Q028n1 "$Q1"; line_is 'a={"nondocker":["app","side"],"ports":1,"short":"web-front"}'; nline a "$A_OK"
    else ng "Q028n1 음성 사본을 만들 수 없음(풀이 구조 확인)"; fi
    if mkneg "순서 반대" 's/\[initContainers, containers\]/[containers, initContainers]/'; then
      KCA_Q028_FILE="$NEG"; step Q028n2 "$Q2"; line_is 'b={"nondocker":["api","init"],"ports":3,"short":"db"}'; nline b "$B_OK"
    else ng "Q028n2 음성 사본을 만들 수 없음(풀이 구조 확인)"; fi
    if mkneg "평탄화 없음" 's/ports\[\])/ports)/'; then
      KCA_Q028_FILE="$NEG"; step Q028n3 "$Q2"; line_is 'b={"nondocker":["init","api"],"ports":2,"short":"db"}'; nline b "$B_OK"
    else ng "Q028n3 음성 사본을 만들 수 없음(풀이 구조 확인)"; fi
    if { printf '{{ '; cat "$SOL"; printf ' }}\n'; } > "$NEG"; then
      KCA_Q028_FILE="$NEG"; step Q028n4 "$Q1"; line_is 'a='; expect_f 'SyntaxError'; rcl 1
      grep -qxF "$A_OK" <<<"$out" && ng "음성 4({{ }})가 검증 1 정답 상태와 같음" || ok "음성 4({{ }})는 검증 1 정답 상태와 다름"
    else ng "Q028n4 음성 사본을 만들 수 없음"; fi
    KCA_Q028_FILE="$SOL"
  fi
else
  echo; echo "SKIP: 과제 답안 없음(answer/kca28-query.jp 또는 KCA_Q028_FILE), KCA-D3-028 판정 생략"
fi
echo; echo "RESULT pass=$pass fail=$fail"
echo "로컬 out/는 남겨 둠. 초기화: ./reset.sh"
[ "$fail" -eq 0 ]
