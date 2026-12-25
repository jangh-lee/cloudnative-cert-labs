#!/usr/bin/env bash
# usage: ./scrape.sh <metrics Service> [기다릴 정규식]
#   kubectl port-forward(전용 kubeconfig, 빈 로컬 포트) → curl /metrics → port-forward 종료(시작한 PID만)
#   정규식을 주면 그 줄이 나올 때까지 2초 간격 최대 60초 다시 받음, 시간 초과면 WARN(stderr)·마지막 결과·종료값 1
#   출력의 IPv4 주소(오류 메시지는 IPv6도)는 <IP>로 바꿈
set -uo pipefail
. "$(dirname "$0")/lib.sh"
mode_init
SVC="${1:-}"; WANT="${2:-}"
case "$SVC" in kyverno-svc-metrics|kyverno-*-controller-metrics) ;; *) die "usage: ./scrape.sh <kyverno-svc-metrics | kyverno-<컨트롤러>-controller-metrics> [정규식]" ;; esac
[ -s "$KCFG" ] || die "kubeconfig 없음: ./setup.sh"
command -v curl >/dev/null 2>&1 || die "curl 없음"
[ -n "${KUBECTL:-}" ] && [ -x "${KUBECTL}" ] || die "kubectl 없음"
port="$(k -n kyverno get svc "$SVC" -o jsonpath='{.spec.ports[0].port}' 2>/dev/null)" || die "Service kyverno/$SVC 없음"
TMPD="$(mktemp -d "${TMPDIR:-/tmp}/kca30-scrape.XXXXXX")" || die "임시 폴더 생성 실패"
PF=""
stop_pf() { if [ -n "$PF" ]; then kill "$PF" 2>/dev/null; wait "$PF" 2>/dev/null; PF=""; fi; }
trap 'stop_pf; rm -rf "${TMPD:?}"' EXIT
# port-forward 1회: 로컬 포트를 kubectl이 고르게 하고(:포트) 출력에서 읽음 → /metrics 받기 → 종료
once() {
  : > "$TMPD/pf.log"
  # 셸 함수가 아닌 kubectl 바이너리를 직접 백그라운드 실행: $!가 port-forward 프로세스 PID
  "${KUBECTL}" --kubeconfig "${KCFG}" --context "${CTX}" -n kyverno port-forward "svc/${SVC}" ":${port}" >"${TMPD}/pf.log" 2>&1 &
  PF=$!
  lp=""
  for _ in $(seq 1 30); do
    lp="$(sed -n 's/^Forwarding from 127\.0\.0\.1:\([0-9][0-9]*\) .*/\1/p' "$TMPD/pf.log" | head -1)"
    [ -n "$lp" ] && break
    kill -0 "$PF" 2>/dev/null || break
    sleep 0.5
  done
  r=1
  if [ -n "$lp" ] && curl -sf --max-time 10 "http://127.0.0.1:${lp}/metrics" > "$TMPD/m.new"; then
    mv "$TMPD/m.new" "$TMPD/m"; r=0
  fi
  stop_pf
  return "$r"
}
rc=1; end=$((SECONDS+60))
while :; do
  if once; then
    if [ -z "$WANT" ] || grep -qE -- "$WANT" "$TMPD/m"; then rc=0; break; fi
  fi
  [ "$SECONDS" -lt "$end" ] || break
  sleep 2
done
if [ ! -s "$TMPD/m" ]; then
  # 오류 원문의 주소(IPv4·IPv6)는 치환
  echo "ERROR: kyverno/${SVC} /metrics 받기 실패: $(grep -v '^Forwarding' "${TMPD}/pf.log" | tail -1 | sed -E 's/[0-9]{1,3}(\.[0-9]{1,3}){3}/<IP>/g; s/\[?[0-9a-fA-F]{0,4}(:[0-9a-fA-F]{0,4}){2,7}\]?/<IP>/g')" >&2
  exit 2
fi
sed -E 's/[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}/<IP>/g' "${TMPD}/m"
[ "$rc" -eq 0 ] || echo "WARN: 60초 안에 '$WANT' 줄 없음(마지막 결과 출력)" >&2
exit "$rc"
