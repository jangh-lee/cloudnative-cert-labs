#!/usr/bin/env bash
# usage: ./verify.sh
# 실습 리소스를 초기화(reset: Kyverno 릴리스·CRD 제거, 빈 Namespace)한 뒤 가이드 전 단계(0~10)·과제를 자동 실행하고 단계별 PASS/FAIL 판정
# 과제 KCA-D2-018: KCA_Q018_FILE=<내 values 파일> ./verify.sh (없으면 exams 풀이, 학습자 패키지에는 없음 → SKIP)
set -uo pipefail
. "$(dirname "$0")/lib.sh"
mode_init "${1:-}"
( require_owned_cluster ) || exit 1
ensure_kubeconfig
owned || { echo "STOP: $(owner_hint)"; exit 1; }
export KUBECONFIG="$KCFG"
[ "$(kubectl config current-context)" = "$CTX" ] || { echo "STOP: 전용 kubeconfig context 불일치"; exit 1; }
cd "$LAB_DIR"
echo "초기화: Kyverno 릴리스·CRD 삭제 후 빈 Namespace"
( lab_reset ) || { echo "STOP: reset 실패"; exit 1; }

pass=0; fail=0
ok()  { echo "PASS: $1"; pass=$((pass+1)); }
ng()  { echo "FAIL: $1"; fail=$((fail+1)); }
step() { echo; echo "## $1"; echo "\$ $2"; out="$(eval "$2" 2>&1)"; rc=$?; echo "$out"; }
expect() { printf '%s' "$out" | grep -qE -- "$1" && ok "$1" || ng "$1"; }
reject() { printf '%s' "$out" | grep -qE -- "$1" && ng "없어야 함: $1" || ok "없음: $1"; }
rc_is()  { [ "$rc" "$1" 0 ] && ok "exit $rc" || ng "exit $rc"; }
R=https://kyverno.github.io/kyverno/
GRP="-o jsonpath='{range .items[*]}{.spec.group}{\"\\n\"}{end}' | sort | uniq -c"

# 0: 설치 전 · CRD 없음 → ClusterPolicy 종류를 API 서버가 모름
step 0a "kubectl get crd"
rc_is -eq; expect '^No resources found'
step 0b "kubectl api-resources --api-group=kyverno.io"
rc_is -eq; reject 'ClusterPolicy'
step 0c "kubectl apply -f 03-cpol-require-app.yaml"
rc_is -ne; expect 'no matches for kind "ClusterPolicy" in version "kyverno.io/v1"'; expect 'ensure CRDs are installed first'
# 1: chart 메타데이터 · 서브차트
step 1a "helm show chart kyverno --repo $R --version 3.9.2 | grep -E '^(name|version|appVersion|kubeVersion):'"
rc_is -eq; expect '^appVersion: v1.19.2$'; expect '^version: 3.9.2$'; expect "^kubeVersion: '>=1.25.0-0'$"
step 1b "helm show chart kyverno --repo $R --version 3.9.2 | grep -A1 'condition: crds.install'"
rc_is -eq; expect '^  name: crds$'; expect '^  name: kyverno-api$'
# 2: values 기본값 crds.install
step 2 "helm show values kyverno --repo $R --version 3.9.2 | grep -A3 '^crds:'"
rc_is -eq; expect '^  install: true$'
# 3: chart가 만들 리소스 종류(렌더링만)
step 3 "helm template kyverno kyverno --repo $R --version 3.9.2 -n kyverno | grep '^kind:' | sort | uniq -c"
rc_is -eq; expect '^ +22 kind: CustomResourceDefinition$'; expect '^ +4 kind: Deployment$'; reject 'WebhookConfiguration'
# 4: 설치 · release
step 4 "helm upgrade --install kyverno kyverno --repo $R --version 3.9.2 -n kyverno --create-namespace -f 01-values.yaml --wait --timeout 10m && helm list -n kyverno && kubectl -n kyverno get deploy"
rc_is -eq; expect 'STATUS: deployed'; expect '^kyverno[[:space:]]+kyverno[[:space:]]+[0-9]+[[:space:]].*deployed[[:space:]]+kyverno-3\.9\.2[[:space:]]+v1\.19\.2'
# 기준 REVISION(reset 후 1, 같은 release를 다시 쓰면 더 큼): 이후 단계는 기준 +N으로 판정
REV0="$(helm list -n kyverno -o json 2>/dev/null | grep -oE '"revision":"?[0-9]+' | grep -oE '[0-9]+' | head -1)"; REV0="${REV0:-0}"
[ "$REV0" -ge 1 ] && ok "기준 REVISION $REV0" || ng "기준 REVISION 읽기 실패"
for d in admission background cleanup reports; do expect "^kyverno-$d-controller +1/1"; done
# 5: CRD 목록 · API 그룹 · 라벨(서브차트 crds만)
step 5a "kubectl get crd $GRP"
rc_is -eq; expect '^ +7 kyverno.io$'; expect '^ +11 policies.kyverno.io$'; expect '^ +2 reports.kyverno.io$'; expect '^ +2 wgpolicyk8s.io$'
step 5b "kubectl get crd -l lecture.kca/lab=kca06 $GRP"
rc_is -eq; expect '^ +7 kyverno.io$'; reject 'policies.kyverno.io'
# 6: API 서버가 새 종류를 앎 · 스키마
step 6a "kubectl api-resources --api-group=kyverno.io"
rc_is -eq; expect '^clusterpolicies +cpol +kyverno.io/v1 +false +ClusterPolicy$'; expect '^policies +pol +kyverno.io/v1 +true +Policy$'
step 6b "kubectl explain clusterpolicy.spec.rules.validate.failureAction"
rc_is -eq; expect 'GROUP: +kyverno.io'; expect 'ENUM:'; expect 'Enforce'
# 7: Custom Resource 생성 → 정책 동작
step 7a "kubectl apply -f 03-cpol-require-app.yaml && kubectl wait --for=condition=Ready clusterpolicy/kca06-require-app --timeout=120s && kubectl get clusterpolicy kca06-require-app"
rc_is -eq; expect 'clusterpolicy.kyverno.io/kca06-require-app created'; expect '^kca06-require-app +true +false +True'
step 7b "kubectl apply -f 04-pod-no-app.yaml"
rc_is -ne; expect 'denied the request'; expect 'kca06 Namespace의 Pod에는 app 라벨이 필요하다'
step 7c "kubectl apply -f 05-pod-app.yaml"
rc_is -eq; expect 'pod/with-app created'
# 8: webhook 구성은 chart가 아니라 admission 컨트롤러가 만듦
step 8a "kubectl get validatingwebhookconfigurations -l webhook.kyverno.io/managed-by=kyverno -o name"
rc_is -eq; expect 'kyverno-resource-validating-webhook-cfg'; expect 'kyverno-policy-validating-webhook-cfg'
step 8b "helm get manifest kyverno -n kyverno | grep '^kind:' | sort | uniq -c"
rc_is -eq; expect '^ +22 kind: CustomResourceDefinition$'; reject 'WebhookConfiguration'; reject 'kind: Job'
# 9: values 바꿔 upgrade → REVISION 2, 서브차트 kyverno-api CRD에도 라벨
step 9a "helm upgrade kyverno kyverno --repo $R --version 3.9.2 -n kyverno -f 02-values.yaml --wait --timeout 10m && helm history kyverno -n kyverno"
rc_is -eq; expect "^$REV0[[:space:]].*superseded"; expect "^$((REV0+1))[[:space:]].*deployed"
step 9b "helm get values kyverno -n kyverno && kubectl get crd -l lecture.kca/lab=kca06 $GRP"
rc_is -eq; expect '^USER-SUPPLIED VALUES:'; expect '^kyverno-api:'; expect '^ +11 policies.kyverno.io$'; expect '^ +7 kyverno.io$'
# 10: uninstall → CRD와 Custom Resource도 삭제
step 10a "kubectl get cpol"
rc_is -eq; expect '^kca06-require-app'
step 10b "helm uninstall kyverno -n kyverno --wait --timeout 5m && kubectl get crd"
rc_is -eq; expect 'release "kyverno" uninstalled'; expect 'No resources found'
step 10c "kubectl get cpol"
# kubectl 탐색 캐시에 cpol이 남아 있으면 NotFound, 캐시가 갱신되면 resource type 없음
rc_is -ne; expect "(the server could not find the requested resource|the server doesn't have a resource type \"cpol\")"
# 실습형 문항 KCA-D2-018: 학습자 답안(KCA_Q018_FILE) 또는 풀이 파일 판정. values 파일 하나로 CRD 22개 모두 라벨 lecture.kca/exam=d2-018
SOL="${KCA_Q018_FILE:-../../exams/items/KCA-D2-018.solution.yaml}"
if [ -f "$SOL" ]; then
  step Q018a "helm upgrade --install kyverno kyverno --repo $R --version 3.9.2 -n kyverno --create-namespace -f \"\$SOL\" --wait --timeout 10m >/dev/null && helm list -n kyverno -o json | grep -oE '\"(chart|app_version|status)\":\"[^\"]*\"'"
  rc_is -eq; expect '^"status":"deployed"$'; expect '^"chart":"kyverno-3.9.2"$'; expect '^"app_version":"v1.19.2"$'
  step Q018b "kubectl get crd -l lecture.kca/exam=d2-018 -o jsonpath='{range .items[*]}{.spec.group}{\"\\n\"}{end}' | sort | uniq -c | awk '{print \$2\"=\"\$1}'"
  rc_is -eq; expect '^kyverno.io=7$'; expect '^policies.kyverno.io=11$'; expect '^reports.kyverno.io=2$'; expect '^wgpolicyk8s.io=2$'
  step Q018c "kubectl api-resources --api-group=kyverno.io -o name"
  rc_is -eq
  for r in cleanuppolicies clustercleanuppolicies clusterpolicies globalcontextentries policies policyexceptions updaterequests; do expect "^$r.kyverno.io$"; done
  [ "$(printf '%s\n' "$out" | grep -c .)" -eq 7 ] && ok "kyverno.io 리소스 7개" || ng "kyverno.io 리소스 7개 아님"
elif [ -n "${KCA_Q018_FILE:-}" ]; then
  ng "KCA_Q018_FILE 없음: $KCA_Q018_FILE"
else
  echo; echo "SKIP: 문항 풀이 파일 없음(학습자 패키지), KCA-D2-018 판정 생략"
fi
echo; echo "RESULT pass=$pass fail=$fail"
echo "실습 리소스는 남겨 둠. 초기화: ./reset.sh"
[ "$fail" -eq 0 ]
