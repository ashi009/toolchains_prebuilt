#!/bin/bash
#
# Verifies resolved exec/target binaries, genrule $(JQ), custom toolchain rules,
# and Layer 2 factory extensions.

set -euo pipefail

main() {
  local jq_exec=$1
  local jq_target=$2
  local genrule_out=$3
  local custom_out=$4
  local factory_exec=$5
  local custom_exec=$6

  local exec_got
  exec_got=$("${jq_exec}" -n -r '.ok = true | if .ok then "exec-ok" else "fail" end')
  [[ "${exec_got}" == "exec-ok" ]]

  local target_got
  target_got=$("${jq_target}" -n -r '"target-ok"')
  [[ "${target_got}" == "target-ok" ]]

  local gen_got
  gen_got=$(< "${genrule_out}")
  [[ "${gen_got}" == "42" ]]

  local custom_got
  custom_got=$(< "${custom_out}")
  [[ "${custom_got}" == "custom-ok custom-provider-ok" ]]

  local factory_got
  factory_got=$("${factory_exec}" -n -r '"factory-ok"')
  [[ "${factory_got}" == "factory-ok" ]]

  local custom_exec_got
  custom_exec_got=$("${custom_exec}" -n -r '"custom-exec-ok"')
  [[ "${custom_exec_got}" == "custom-exec-ok" ]]
}

main "$@"
