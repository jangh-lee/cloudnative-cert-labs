# KCA-28 실습 공통 설정·함수 (setup/verify/reset/teardown 에서 source)
# bash 3.2(macOS)·Linux 호환
# 전 단계·과제: 로컬 Kyverno CLI v1.19.2만(kyverno jp는 로컬 파일·표준 입력만 읽음), kind 클러스터·kubeconfig 없음
LAB=kca28
LAB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
STATE_DIR="${KCA_LAB_HOME:-$HOME/.kca-lab}"
# 상대 경로는 실행 위치 기준 절대 경로로 고정(이후 cd와 무관)
case "$STATE_DIR" in /*) ;; *) STATE_DIR="$PWD/${STATE_DIR#./}" ;; esac
# Kyverno CLI 고정 버전(릴리스 바이너리, Git commit e63308f)
KYVERNO_WANT=1.19.2
# 실습 중 만드는 파일 폴더(2단계 out/names.jp): reset·teardown이 폴더째 삭제
OUT_DIR="$LAB_DIR/out"

die()  { echo "ERROR: $*" >&2; exit 1; }
warn() { echo "WARN:  $*" >&2; }
info() { echo "==> $*"; }

# 기준: Kyverno CLI v1.19.2 단일, 모드 인자 없음
mode_init() {
  case "${1:-}" in ''|legacy) ;; *) die "인자 없음(기준 v1.19.2 단일): $1" ;; esac
  MODE=legacy; APP=v1.19.2
}
tilde() { case "$1" in "$HOME"/*) echo "~/${1#"$HOME"/}" ;; *) echo "$1" ;; esac; }
# 실습용 Kyverno CLI: KCA_KYVERNO → $STATE_DIR/bin/kyverno → PATH 순, 가이드 명령의 kyverno도 같은 바이너리
kyverno_pick() {
  if [ -n "${KCA_KYVERNO:-}" ]; then KYVERNO="$KCA_KYVERNO"
  elif [ -x "$STATE_DIR/bin/kyverno" ]; then KYVERNO="$STATE_DIR/bin/kyverno"
  else KYVERNO=kyverno; fi
  case "$KYVERNO" in /*) ;; */*) KYVERNO="$PWD/$KYVERNO" ;; *) KYVERNO="$(command -v "$KYVERNO" 2>/dev/null || true)" ;; esac
  export KYVERNO
  case "$KYVERNO" in
    */kyverno) PATH="${KYVERNO%/*}:$PATH"; export PATH ;;
    ?*) kyverno() { "$KYVERNO" "$@"; }; export -f kyverno ;;
  esac
}
kyverno_pick
kyverno_hint() { echo "README 'Kyverno CLI v1.19.2' 절차(릴리스 tarball → checksums.txt sha256 확인 성공 시에만 $(tilde "$STATE_DIR/bin")/kyverno 로 이동), 또는 KCA_KYVERNO=<v1.19.2 kyverno 경로>"; }
# 정확히 v1.19.2만 허용(출력·종료 코드가 버전마다 다를 수 있음, v1.20 이상 사용 금지), 결과 버전은 kyv
kyverno_check() {
  [ -n "$KYVERNO" ] && [ -x "$KYVERNO" ] || die "kyverno 없음. 설치: $(kyverno_hint)"
  kyv="$("$KYVERNO" version 2>/dev/null | awk '/^Version:/{print $2; exit}')"
  [ "$kyv" = "$KYVERNO_WANT" ] || die "kyverno ${kyv:-버전 확인 실패} ($(tilde "$KYVERNO")), $KYVERNO_WANT 필요(v1.20 이상 사용 금지). 설치: $(kyverno_hint)"
}
# 초기화 단계 실패: 메시지 출력 후 1 반환. 호출부가 종료 상태를 확인
rfail() { echo "ERROR: $*" >&2; return 1; }
# 로컬 초기화: out/ 삭제(과제 답안 answer/ 는 유지)
local_reset() {
  [ ! -L "$OUT_DIR" ] || { rfail "$OUT_DIR 가 심볼릭 링크, 건드리지 않음"; return 1; }
  rm -rf "${OUT_DIR:?}" || { rfail "$OUT_DIR 삭제 실패"; return 1; }
}
