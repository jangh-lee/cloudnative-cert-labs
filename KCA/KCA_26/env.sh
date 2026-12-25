# usage: source ./env.sh   현재 셸의 kyverno를 실습용 Kyverno CLI v1.19.2로(PATH 앞), 실습 폴더로 이동
#   클러스터 kca26(10단계, ./setup.sh 후)이 있고 소유 확인이 맞으면 KUBECONFIG·kubectl도 실습용으로 지정
# kyverno 검증에 실패하면 셸 환경을 바꾸지 않고 1을 반환, 클러스터 확인 실패 시 KUBECONFIG·kubectl은 바꾸지 않음
_kca_env() {
  _d="$(cd "$(dirname "${BASH_SOURCE[0]:-$1}")" && pwd)"
  _c=kca26
  _h="${KCA_LAB_HOME:-$HOME/.kca-lab}"
  case "$_h" in /*) ;; *) _h="$PWD/${_h#./}" ;; esac
  # 실습용 Kyverno CLI: KCA_KYVERNO → $_h/bin/kyverno → PATH 순, 정확히 1.19.2만
  if [ -n "${KCA_KYVERNO:-}" ]; then _y="$KCA_KYVERNO"; elif [ -x "$_h/bin/kyverno" ]; then _y="$_h/bin/kyverno"; else _y=kyverno; fi
  case "$_y" in /*) ;; */*) _y="$PWD/$_y" ;; *) _y="$(command -v "$_y" 2>/dev/null)" ;; esac
  case "$_y" in /*) [ -x "$_y" ] ;; *) false ;; esac || { echo "kyverno 없음: README 'Kyverno CLI v1.19.2' 설치 후 재실행"; return 1; }
  _yv="$("$_y" version 2>/dev/null | awk '/^Version:/{print $2; exit}')"
  if [ "$_yv" != 1.19.2 ]; then echo "kyverno ${_yv:-버전 확인 실패} ($_y): 1.19.2 필요, README 'Kyverno CLI v1.19.2' 설치 후 재실행"; return 1; fi
  case "$_y" in "$HOME"/*) _yp="~/${_y#"$HOME"/}" ;; *) _yp="$_y" ;; esac
  # 클러스터: 전용 kubeconfig가 있을 때만 확인, 맞으면 _k(kubectl)·_f 지정
  _f="$_h/$_c.kubeconfig"; _k=""
  _cs="클러스터 미연결(10단계 전 ./setup.sh 후 다시 source ./env.sh)"
  if [ -s "$_f" ]; then
    if [ -n "${KCA_KUBECTL:-}" ]; then _kk="$KCA_KUBECTL"; elif [ -x "$_h/bin/kubectl" ]; then _kk="$_h/bin/kubectl"; else _kk=kubectl; fi
    case "$_kk" in /*) ;; */*) _kk="$PWD/$_kk" ;; *) _kk="$(command -v "$_kk" 2>/dev/null)" ;; esac
    _i="$_h/$_c.id"
    if ! { case "$_kk" in /*) [ -x "$_kk" ] ;; *) false ;; esac; }; then
      _cs="kubectl 없음: README 'kubectl v1.35' 설치 후 다시 source ./env.sh (KUBECONFIG 미변경)"
    elif [ "$(KUBECONFIG="$_f" "$_kk" config current-context 2>/dev/null)" != "kind-$_c" ]; then
      _cs="context 불일치: ./setup.sh 재실행 (KUBECONFIG 미변경)"
    elif [ ! -s "$_i" ] || [ "$(KUBECONFIG="$_f" "$_kk" get --request-timeout=5s -n kube-system configmap kca-lab-owner -o jsonpath='{.data.lab}/{.data.topic}/{.data.cluster}/{.data.id}' 2>/dev/null)" != "kca26/kyverno-cli/$_c/$(cat "$_i")" ]; then
      _cs="클러스터 응답 없음 또는 이 실습 소유 아님: ./setup.sh (KUBECONFIG 미변경)"
    else
      _k="$_kk"
    fi
  fi
  # 적용: kyverno
  case "$_y" in
    */kyverno) [ "$(command -v kyverno 2>/dev/null)" = "$_y" ] || export PATH="${_y%/*}:$PATH" ;;
    *) export KCA_KYVERNO_BIN="$_y"; kyverno() { "$KCA_KYVERNO_BIN" "$@"; } ;;
  esac
  # 적용: 클러스터(확인 성공 시만), 실패하면 이전에 지정한 10단계 경로도 해제
  [ -n "$_k" ] || unset KCA26_KCFG
  if [ -n "$_k" ]; then
    export KUBECONFIG="$_f"
    # 10단계 명령의 --kubeconfig: 소유 확인에 성공한 전용 kubeconfig만
    export KCA26_KCFG="$_f"
    case "$_k" in
      */kubectl) [ "$(command -v kubectl 2>/dev/null)" = "$_k" ] || export PATH="${_k%/*}:$PATH" ;;
      *) export KCA_KUBECTL_BIN="$_k"; kubectl() { "$KCA_KUBECTL_BIN" "$@"; } ;;
    esac
    _cs="KUBECONFIG=~/${_f#"$HOME"/}  context=kind-$_c"
    case "$_f" in "$HOME"/*) ;; *) _cs="KUBECONFIG=$_f  context=kind-$_c" ;; esac
  fi
  hash -r 2>/dev/null
  cd "$_d" && echo "kyverno=$_yv ($_yp)  $_cs"
}
_kca_env "$0" "$@"
_kca_rc=$?; unset -f _kca_env; unset _d _c _f _i _h _k _kk _y _yv _yp _cs
return $_kca_rc 2>/dev/null || exit $_kca_rc
