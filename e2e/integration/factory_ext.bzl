"""Demonstrates Layer 2 custom URL derivation via make_toolchain_extension."""

load("@toolchains_prebuilt//prebuilt:factory.bzl", "make_toolchain_extension")

def _resolve_wasm_opt(tag, plat, meta):
    platform = "aarch64-linux" if plat == "linux_arm64" else "{cpu}-{os}".format(**meta.vars)
    return struct(
        urls = [
            "https://github.com/WebAssembly/binaryen/releases/download/version_{ver}/binaryen-version_{ver}-{plat}.tar.gz".format(
                ver = tag.version,
                plat = platform,
            ),
        ],
        strip_prefix = "binaryen-version_" + tag.version,
        is_archive = True,
        executable = "bin/wasm-opt" + meta.vars["ext"],
        exec_compatible_with = meta.constraints,
    )

factory_wasm_opt = make_toolchain_extension(
    hub_name = "factory_toolchains",
    resolve = _resolve_wasm_opt,
)
