#!/usr/bin/env bash
# usage: ./pick.sh <메트릭 이름> [라벨 ...]   stdin(/metrics 텍스트)에서 이름이 정확히 같은 줄만, 고른 라벨과 값(없는 라벨은 라벨=<없음>), 정렬
#        ./pick.sh -k <메트릭 이름>          그 이름의 줄에 나오는 라벨 이름(정렬, 한 줄)
#        ./pick.sh -u <메트릭 이름> <라벨>   그 라벨 값(처음 나온 순서, 중복 제외, 한 줄)
set -uo pipefail
mode=pick
case "${1:-}" in -k) mode=keys; shift ;; -u) mode=uniq; shift ;; esac
name="${1:-}"
case "$name" in [a-z]*) ;; *) echo "usage: ./pick.sh [-k|-u] <메트릭 이름> [라벨 ...]" >&2; exit 2 ;; esac
shift
[ "$mode" != uniq ] || [ $# -eq 1 ] || { echo "usage: ./pick.sh -u <메트릭 이름> <라벨>" >&2; exit 2; }
awk -v mode="$mode" -v name="$name" -v want="$*" '
BEGIN { nw = split(want, W, " ") }
substr($0, 1, 1) == "#" { next }
{
  if (index($0, name "{") == 1) {
    rest = substr($0, length(name) + 2); p = index(rest, "} ")
    if (p == 0) next
    lbl = substr(rest, 1, p - 1); val = substr(rest, p + 2)
  } else if (index($0, name " ") == 1) { lbl = ""; val = substr($0, length(name) + 2) }
  else next
  delete L; s = lbl
  while (length(s) > 0 && match(s, /^[a-zA-Z_][a-zA-Z0-9_]*="[^"]*"/)) {
    kv = substr(s, 1, RLENGTH); s = substr(s, RLENGTH + 1); sub(/^,/, "", s)
    eq = index(kv, "="); key = substr(kv, 1, eq - 1); v = substr(kv, eq + 2); v = substr(v, 1, length(v) - 1)
    L[key] = v
  }
  if (mode == "keys") { for (key in L) print key; next }
  if (mode == "uniq") { if ((W[1] in L) && !((L[W[1]]) in seen)) { seen[L[W[1]]] = 1; out = out (out == "" ? "" : " ") L[W[1]] }; next }
  o = ""
  for (i = 1; i <= nw; i++) o = o (i > 1 ? "," : "") ((W[i] in L) ? W[i] "=\"" L[W[i]] "\"" : W[i] "=<없음>")
  print name "{" o "} " val
}
END { if (mode == "uniq" && out != "") print out }
' | if [ "$mode" = keys ]; then LC_ALL=C sort -u | paste -sd' ' -; elif [ "$mode" = pick ]; then LC_ALL=C sort; else cat; fi
