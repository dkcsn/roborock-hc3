#!/bin/zsh
# Runs every test offline and in parallel, as main.lua + test code. Usage: tests/run.sh [-v]
cd "${0:h}/.."
one() {
  local f=$1 name=.run_${1:t} out rc args=(--api local)
  [[ $f == *demo* ]] && args+=(--step)
  if [[ $f == *demo* ]]; then cat main.lua tests/page.lua $f > $name; else cat main.lua $f > $name; fi
  out=$(flua $args $name 2>&1); rc=$?
  rm -f $name
  print -r -- "$out" | sed $'s/\033\\[[0-9;]*m//g' | grep -E "${V:-FAIL|failures|ERROR|rror:|exited}" | sed "s/^/${f:t}: /"
  return $rc
}
[[ $1 == -v ]] && V="PASS|FAIL|failures|rror"
pids=(); for f in tests/*_test.lua; do one $f & pids+=($!); done
rc=0; for p in $pids; do wait $p || rc=1; done
exit $rc
