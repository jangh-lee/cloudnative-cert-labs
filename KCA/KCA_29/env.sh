# usage: source ./env.sh   현재 셸의 kubectl을 실습용 kubectl(v1.35)·전용 kubeconfig(kind kca29)로, kyverno를 실습용 Kyverno CLI v1.19.2로(PATH 앞), 실습 폴더로 이동
# 클러스터 확인에 실패하면 셸 환경을 바꾸지 않고 1을 반환. kyverno가 없거나 1.19.2가 아니면 kyverno만 바꾸지 않음(10단계·과제 전 설치)
_kca_env() {
  _d="$(cd "$(dirname "${BASH_SOURCE[0]:-$1}")" && pwd)"
  _c=kca29
  _h="${KCA_LAB_HOME:-$HOME/.kca-lab}"
  case "$_h" in /*) ;; *) _h="$PWD/${_h#./}" ;; esac
  # 실습용 kubectl: KCA_KUBECTL → $_h/bin/kubectl → PATH 순
  if [ -n "${KCA_KUBECTL:-}" ]; then _k="$KCA_KUBECTL"; elif [ -x "$_h/bin/kubectl" ]; then _k="$_h/bin/kubectl"; else _k=kubectl; fi
  case "$_k" in /*) ;; */*) _k="$PWD/$_k" ;; *) _k="$(command -v "$_k" 2>/dev/null)" ;; esac
  case "$_k" in /*) [ -x "$_k" ] ;; *) false ;; esac || { echo "kubectl 없음: README 'kubectl v1.35' 설치 후 재실행"; return 1; }
  _f="$_h/$_c.kubeconfig"
  if [ ! -s "$_f" ]; then echo "kubeconfig 없음: ./setup.sh 먼저 실행"; return 1; fi
  _x="$(KUBECONFIG="$_f" "$_k" config current-context 2>/dev/null)"
  if [ "$_x" != "kind-$_c" ]; then echo "context 불일치($_x), ./setup.sh 재실행"; return 1; fi
  _i="$_h/$_c.id"
  _o="$(KUBECONFIG="$_f" "$_k" get --request-timeout=5s -n kube-system configmap kca-lab-owner -o jsonpath='{.data.lab}/{.data.topic}/{.data.cluster}/{.data.id}' 2>/dev/null)"
  if [ ! -s "$_i" ] || [ "$_o" != "kca29/polex/$_c/$(cat "$_i")" ]; then
    echo "클러스터 응답 없음 또는 이 실습 소유 아님: ./setup.sh"; return 1
  fi
  _v="$("$_k" version --client -o json 2>/dev/null | awk -F'"' '/gitVersion/{print $4; exit}')"
  # 실습용 Kyverno CLI: KCA_KYVERNO → $_h/bin/kyverno → PATH 순, 정확히 1.19.2일 때만 지정
  if [ -n "${KCA_KYVERNO:-}" ]; then _y="$KCA_KYVERNO"; elif [ -x "$_h/bin/kyverno" ]; then _y="$_h/bin/kyverno"; else _y=kyverno; fi
  case "$_y" in /*) ;; */*) _y="$PWD/$_y" ;; *) _y="$(command -v "$_y" 2>/dev/null)" ;; esac
  _yv=""; case "$_y" in /*) [ -x "$_y" ] && _yv="$("$_y" version 2>/dev/null | awk '/^Version:/{print $2; exit}')" ;; esac
  # 적용: 실습 폴더 이동이 성공한 뒤에만 셸 환경 변경
  cd "$_d" || { echo "실습 폴더 이동 실패: $_d"; return 1; }
  export KUBECONFIG="$_f"
  case "$_k" in
    */kubectl) [ "$(command -v kubectl 2>/dev/null)" = "$_k" ] || export PATH="${_k%/*}:$PATH" ;;
    *) export KCA_KUBECTL_BIN="$_k"; kubectl() { "$KCA_KUBECTL_BIN" "$@"; } ;;
  esac
  if [ "$_yv" = 1.19.2 ]; then
    case "$_y" in
      */kyverno) [ "$(command -v kyverno 2>/dev/null)" = "$_y" ] || export PATH="${_y%/*}:$PATH" ;;
      *) export KCA_KYVERNO_BIN="$_y"; kyverno() { "$KCA_KYVERNO_BIN" "$@"; } ;;
    esac
    _ys="kyverno=$_yv"
  else
    _ys="kyverno 미지정(${_yv:-없음}, 10단계·과제 전 README 'Kyverno CLI v1.19.2' 설치 후 다시 source ./env.sh)"
  fi
  hash -r 2>/dev/null
  echo "KUBECONFIG=$KUBECONFIG  context=kind-$_c  kubectl=$_v  $_ys  dir=$_d"
}
_kca_env "$0" "$@"
_kca_rc=$?; unset -f _kca_env; unset _d _c _f _x _i _o _h _k _v _y _yv _ys
return $_kca_rc 2>/dev/null || exit $_kca_rc
