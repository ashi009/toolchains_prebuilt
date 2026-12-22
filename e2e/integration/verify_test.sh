#!/bin/bash
#
# Verifies resolved prebuilt binaries, raw :file target, genrules (toolchains and tools),
# custom toolchain rules, and Layer 2 factory extensions.

set -euo pipefail

assert_eq() {
  local label=$1
  local got=$2
  local want=$3
  if [ "${got}" != "${want}" ]; then
    echo "FAIL (${label}): expected ${want:?}, got ${got:?}" >&2
    exit 1
  fi
}

main() {
  local wasm_opt_bin=$1
  local wasm_opt_raw_file=$2
  local genrule_out=$3
  local tools_genrule_out=$4
  local custom_out=$5
  local factory_bin=$6
  local custom_bin=$7

  local want_ver="wasm-opt version 129 (version_129)"

  assert_eq "wasm_opt_bin" "$("${wasm_opt_bin}" --version | tr -d '\r')" "${want_ver}"

  # :file must point to the raw binary rather than the #!/bin/sh launcher.
  local shebang
  shebang=$(LC_ALL=C dd if="${wasm_opt_raw_file}" bs=2 count=1 2>/dev/null || true)
  if [ "${shebang}" = "#!" ]; then
    echo "FAIL (wasm_opt:file): expected raw binary, got script launcher" >&2
    exit 1
  fi

  assert_eq "genrule_out" "$(< "${genrule_out}")" "${want_ver}"
  assert_eq "tools_genrule_out" "$(< "${tools_genrule_out}")" "${want_ver}"
  assert_eq "custom_out" "$(< "${custom_out}")" "${want_ver} custom-provider-ok"
  assert_eq "factory_bin" "$("${factory_bin}" --version | tr -d '\r')" "${want_ver}"
  assert_eq "custom_bin" "$("${custom_bin}" --version | tr -d '\r')" "${want_ver}"
}

main "$@"
