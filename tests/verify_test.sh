#!/bin/bash
#
# Verifies resolved prebuilt binaries, genrules (toolchains and tools),
# run_binary, archive relative resource lookups, custom toolchain rules,
# and Layer 2 factory extensions.

set -euo pipefail

main() {
  local jq_bin=$1
  local genrule_out=$2
  local tools_genrule_out=$3
  local custom_out=$4
  local factory_bin=$5
  local custom_bin=$6
  local archive_bin=$7
  local archive_genrule_out=$8
  local archive_run_binary_out=$9

  local jq_got
  jq_got=$("${jq_bin}" -n -r '.ok = true | if .ok then "jq-ok" else "fail" end')
  [[ "${jq_got}" == "jq-ok" ]]

  [[ "$(< "${genrule_out}")" == "42" ]]
  [[ "$(< "${tools_genrule_out}")" == "42" ]]
  [[ "$(< "${custom_out}")" == "custom-ok custom-provider-ok" ]]

  local factory_got
  factory_got=$("${factory_bin}" -n -r '"factory-ok"')
  [[ "${factory_got}" == "factory-ok" ]]

  local custom_exec_got
  custom_exec_got=$("${custom_bin}" -n -r '"custom-exec-ok"')
  [[ "${custom_exec_got}" == "custom-exec-ok" ]]

  [[ "$("${archive_bin}")" == "relative-ok" ]]
  [[ "$(< "${archive_genrule_out}")" == "relative-ok" ]]
  [[ "$(< "${archive_run_binary_out}")" == "relative-ok" ]]
}

main "$@"
