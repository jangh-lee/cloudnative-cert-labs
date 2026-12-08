# usage: source ./env.sh   현재 셸의 kyverno를 실습용 Kyverno CLI v1.19.2로(PATH 앞), 실습 폴더로 이동
# 이 실습은 클러스터를 쓰지 않음: KUBECONFIG·kubectl·현재 context는 바꾸지 않음
# kyverno 검증에 실패하면 셸 환경(PATH·함수·현재 폴더·셸 변수)을 바꾸지 않고 1을 반환
_kca_env() {
  local _d _h _y _yv _yp
  _d="$(cd "$(dirname "${BASH_SOURCE[0]:-$1}")" && pwd)" || { echo "실습 폴더 확인 실패"; return 1; }
  _h="${KCA_LAB_HOME:-$HOME/.kca-lab}"
  case "$_h" in /*) ;; *) _h="$PWD/${_h#./}" ;; esac
  # 실습용 Kyverno CLI: KCA_KYVERNO → $_h/bin/kyverno → PATH 순, 정확히 1.19.2만
  if [ -n "${KCA_KYVERNO:-}" ]; then _y="$KCA_KYVERNO"; elif [ -x "$_h/bin/kyverno" ]; then _y="$_h/bin/kyverno"; else _y=kyverno; fi
  case "$_y" in /*) ;; */*) _y="$PWD/$_y" ;; *) _y="$(command -v "$_y" 2>/dev/null)" ;; esac
  case "$_y" in /*) [ -x "$_y" ] ;; *) false ;; esac || { echo "kyverno 없음: README 'Kyverno CLI v1.19.2' 설치 후 재실행"; return 1; }
  _yv="$("$_y" version 2>/dev/null | awk '/^Version:/{print $2; exit}')"
  if [ "$_yv" != 1.19.2 ]; then echo "kyverno ${_yv:-버전 확인 실패} ($_y): 1.19.2 필요, README 'Kyverno CLI v1.19.2' 설치 후 재실행"; return 1; fi
  case "$_y" in "$HOME"/*) _yp="~/${_y#"$HOME"/}" ;; *) _yp="$_y" ;; esac
  # 적용: 실습 폴더 이동이 성공한 뒤에만 kyverno 경로 변경
  cd "$_d" || { echo "실습 폴더 이동 실패: $_d"; return 1; }
  case "$_y" in
    */kyverno) [ "$(command -v kyverno 2>/dev/null)" = "$_y" ] || export PATH="${_y%/*}:$PATH" ;;
    *) export KCA_KYVERNO_BIN="$_y"; kyverno() { "$KCA_KYVERNO_BIN" "$@"; } ;;
  esac
  hash -r 2>/dev/null
  echo "kyverno=$_yv ($_yp)  클러스터 없음(이 실습은 로컬 파일만 사용)"
}
if _kca_env "$0" "$@"; then unset -f _kca_env; true; else unset -f _kca_env; false; fi
return $? 2>/dev/null || exit $?
