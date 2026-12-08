#!/usr/bin/env bash
# usage: ./verify.sh
# 실습 리소스를 초기화(reset: Pod·Namespace·레지스트리 비우기)한 뒤 가이드 전 단계(0~8)를 자동 실행하고 단계별 PASS/FAIL 판정
set -uo pipefail
. "$(dirname "$0")/lib.sh"
mode_init "${1:-}"
( require_owned_cluster ) || exit 1
ensure_kubeconfig
owned || { echo "STOP: $(owner_hint)"; exit 1; }
export KUBECONFIG="$KCFG"
[ "$(kubectl config current-context)" = "$CTX" ] || { echo "STOP: 전용 kubeconfig context 불일치"; exit 1; }
cd "$LAB_DIR"
echo "초기화: 실습 리소스 삭제 후 빈 Namespace·빈 레지스트리"
( lab_reset ) || { echo "STOP: reset 실패"; exit 1; }

pass=0; fail=0
ok()  { echo "PASS: $1"; pass=$((pass+1)); }
ng()  { echo "FAIL: $1"; fail=$((fail+1)); }
step() { echo; echo "## $1"; echo "\$ $2"; out="$(eval "$2" 2>&1)"; rc=$?; echo "$out"; }
expect() { printf '%s' "$out" | grep -qE -- "$1" && ok "$1" || ng "$1"; }
reject() { printf '%s' "$out" | grep -qE -- "$1" && ng "없어야 함: $1" || ok "없음: $1"; }
rc_is()  { [ "$rc" "$1" 0 ] && ok "exit $rc" || ng "exit $rc"; }
same()   { [ -n "$2" ] && [ "$2" = "$3" ] && ok "$1 ($2)" || ng "$1 ('$2' vs '$3')"; }
IMG="kubectl -n kyverno get deploy -o custom-columns='NAME:.metadata.name,IMAGE:.spec.template.spec.containers[0].image'"
DG="curl -sI -H 'Accept: application/vnd.oci.image.manifest.v1+json' -H 'Accept: application/vnd.docker.distribution.manifest.v2+json' http://localhost:5001/v2/kca05/web/manifests/stable | grep -i '^docker-content-digest'"
OS="for p in web-tag web-digest web-tag2; do echo \"\$p \$(kubectl -n kca05 exec \$p -- grep '^NAME=' /etc/os-release)\"; done"
dg() { printf '%s' "$1" | grep -oE 'sha256:[0-9a-f]{64}' | tail -1; }

# 0: 04강 8단계와 같은 이미지 참조(tag만)
step 0 "$IMG"
rc_is -eq; expect '^kyverno-admission-controller +reg.kyverno.io/kyverno/kyverno:v1.19.2$'; reject '@sha256:'
# 1: 참조 분해
step 1 "IMG=\$(kubectl -n kyverno get deploy kyverno-admission-controller -o jsonpath='{.spec.template.spec.containers[0].image}'); R=\${IMG#*/}; echo \"registry=\${IMG%%/*}\"; echo \"repository=\${R%:*}\"; echo \"tag=\${IMG##*:}\""
rc_is -eq; expect '^registry=reg.kyverno.io$'; expect '^repository=kyverno/kyverno$'; expect '^tag=v1.19.2$'
# 2: 실행 중 컨테이너: image(tag)·imageID(digest)
step 2 "kubectl -n kyverno get pod -l app.kubernetes.io/component=admission-controller -o jsonpath='{.items[0].status.containerStatuses[?(@.name==\"kyverno\")].image}{\"\\n\"}{.items[0].status.containerStatuses[?(@.name==\"kyverno\")].imageID}{\"\\n\"}'"
rc_is -eq; expect '^reg.kyverno.io/kyverno/kyverno:v1.19.2$'; expect '^reg.kyverno.io/kyverno/kyverno@sha256:[0-9a-f]{64}$'
# 3: 로컬 레지스트리·kind 연결·빈 저장소
step 3 "docker ps --filter name=kca05-registry --format '{{.Names}} {{.Image}} {{.Ports}}'"
rc_is -eq; expect '^kca05-registry registry:2.8.3(@sha256:[0-9a-f]{64})? 127.0.0.1:5001->5000/tcp$'
step 3b "docker exec kca05-control-plane cat /etc/containerd/certs.d/localhost:5001/hosts.toml && kubectl -n kube-public get configmap local-registry-hosting -o jsonpath='{.data.localRegistryHosting\\.v1}'"
rc_is -eq; expect '^\[host."http://kca05-registry:5000"\]$'; expect 'host: "localhost:5001"'
step 3c "curl -s http://localhost:5001/v2/_catalog"
rc_is -eq; expect '^\{"repositories":\[\]\}$'
# 4: push → 레지스트리 digest
step 4 "docker pull -q nginx:1.27 && docker tag nginx:1.27 localhost:5001/kca05/web:stable && docker push -q localhost:5001/kca05/web:stable"
rc_is -eq; expect 'localhost:5001/kca05/web:stable'
step 4b "$DG && curl -s http://localhost:5001/v2/_catalog"
rc_is -eq; expect '^[Dd]ocker-[Cc]ontent-[Dd]igest: sha256:[0-9a-f]{64}'; expect '"repositories":\["kca05/web"\]'
D1="$(dg "$out")"
# 5: tag로 Pod → imageID = 레지스트리 digest
step 5 "kubectl apply -f 01-pod-tag.yaml && kubectl -n kca05 wait --for=condition=Ready pod/web-tag --timeout=120s && kubectl -n kca05 get pod web-tag -o jsonpath='{.spec.containers[0].image}{\"\\n\"}{.status.containerStatuses[0].imageID}{\"\\n\"}'"
rc_is -eq; expect 'pod/web-tag created'; expect '^localhost:5001/kca05/web:stable$'
same "web-tag imageID = push digest" "$(dg "$out")" "$D1"
# 6: 같은 tag를 다른 이미지로 → digest 변경
step 6 "docker pull -q nginx:1.27-alpine && docker tag nginx:1.27-alpine localhost:5001/kca05/web:stable && docker push -q localhost:5001/kca05/web:stable"
rc_is -eq
step 6b "$DG"
rc_is -eq; D2="$(dg "$out")"
[ -n "$D2" ] && [ "$D2" != "$D1" ] && ok "tag stable digest 변경 ($D1 → $D2)" || ng "tag stable digest 변경 ('$D1' → '$D2')"
# 7: 첫 digest로 Pod
step 7 "IMG=\$(kubectl -n kca05 get pod web-tag -o jsonpath='{.status.containerStatuses[0].imageID}') && kubectl -n kca05 run web-digest --image=\"\$IMG\" --labels=lecture.kca/lab=kca05 && kubectl -n kca05 wait --for=condition=Ready pod/web-digest --timeout=120s && kubectl -n kca05 get pod web-digest -o jsonpath='{.spec.containers[0].image}{\"\\n\"}'"
rc_is -eq; expect 'pod/web-digest created'; expect '^localhost:5001/kca05/web@sha256:[0-9a-f]{64}$'
same "web-digest spec digest = 첫 push digest" "$(dg "$out")" "$D1"
# 8: 같은 tag로 새 Pod → 옮겨진 내용
step 8 "kubectl apply -f 02-pod-tag-again.yaml && kubectl -n kca05 wait --for=condition=Ready pod/web-tag2 --timeout=120s && kubectl -n kca05 get pod web-tag2 -o jsonpath='{.status.containerStatuses[0].imageID}{\"\\n\"}'"
rc_is -eq; expect 'pod/web-tag2 created'
same "web-tag2 imageID = 옮긴 digest" "$(dg "$out")" "$D2"
step 8b "$OS"
rc_is -eq; expect '^web-tag NAME="Debian GNU/Linux"$'; expect '^web-digest NAME="Debian GNU/Linux"$'; expect '^web-tag2 NAME="Alpine Linux"$'
# 실습형 문항 KCA-D1-046: 학습자 답안(KCA_Q046_FILE) 또는 풀이 파일 판정
SOL="${KCA_Q046_FILE:-../../exams/items/KCA-D1-046.solution.yaml}"
if [ -f "$SOL" ]; then
  step Q046a "kubectl apply -f \"\$SOL\" && kubectl -n kca05 wait --for=condition=Ready pod/pinned --timeout=180s && kubectl -n kca05 get pod pinned -o jsonpath='{.spec.containers[0].image}{\"\\n\"}{.status.containerStatuses[0].imageID}{\"\\n\"}{.metadata.labels.lecture\\.kca/lab}{\"\\n\"}'"
  rc_is -eq; expect 'pod/pinned created'; expect '^kca05$'
  SPEC="$(printf '%s\n' "$out" | grep -vE '^pod/|^kca05$' | sed -n 1p)"; IID="$(printf '%s\n' "$out" | grep -vE '^pod/|^kca05$' | sed -n 2p)"
  printf '%s' "$SPEC" | grep -qE '^(docker.io/library/)?registry@sha256:[0-9a-f]{64}$' && ok "spec image tag 없이 digest ($SPEC)" || ng "spec image tag 없이 digest ('$SPEC')"
  same "pinned imageID digest = spec digest" "$(dg "$IID")" "$(dg "$SPEC")"
  step Q046b "docker image inspect registry:2.8.3 --format '{{index .RepoDigests 0}}'"
  same "spec digest = registry:2.8.3 digest" "$(dg "$SPEC")" "$(dg "$out")"
elif [ -n "${KCA_Q046_FILE:-}" ]; then
  ng "KCA_Q046_FILE 없음: $KCA_Q046_FILE"
else
  echo; echo "SKIP: 문항 풀이 파일 없음(학습자 패키지), KCA-D1-046 판정 생략"
fi
echo; echo "RESULT pass=$pass fail=$fail"
echo "실습 리소스는 남겨 둠. 초기화: ./reset.sh"
[ "$fail" -eq 0 ]
