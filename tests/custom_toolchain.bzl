"""Custom ToolchainInfo rule and consumer test rule for multi-file archives."""

CustomWasmOptInfo = provider(
    doc = "Custom provider for testing external multi-file toolchain overrides.",
    fields = {
        "bin": "Executable File for wasm-opt.",
        "files": "Depset of all files shipped in the binaryen archive.",
        "tag": "Custom metadata tag attached by custom_wasm_opt_toolchain.",
    },
)

def _custom_wasm_opt_toolchain_impl(ctx):
    binary = ctx.file.executable
    all_files = depset([binary] + ctx.files.files)
    return [
        DefaultInfo(files = all_files),
        platform_common.ToolchainInfo(
            executable = binary,
            files = all_files,
            custom = CustomWasmOptInfo(
                bin = binary,
                files = all_files,
                tag = "custom-provider-ok",
            ),
        ),
    ]

custom_wasm_opt_toolchain = rule(
    implementation = _custom_wasm_opt_toolchain_impl,
    attrs = {
        "executable": attr.label(
            allow_single_file = True,
            mandatory = True,
        ),
        "files": attr.label_list(
            allow_files = True,
            default = [],
        ),
    },
)

def _custom_wasm_opt_check_impl(ctx):
    tc = ctx.toolchains["//tests:custom_wasm_opt_toolchain_type"]
    out = ctx.actions.declare_file(ctx.attr.name + ".txt")
    ctx.actions.run_shell(
        inputs = tc.custom.files,
        outputs = [out],
        arguments = [tc.custom.bin.path, tc.custom.tag, out.path],
        command = 'ver=$("$1" --version | tr -d "\\r"); printf "%s %s\\n" "$ver" "$2" > "$3"',
    )
    return [DefaultInfo(files = depset([out]))]

custom_wasm_opt_check = rule(
    implementation = _custom_wasm_opt_check_impl,
    toolchains = ["//tests:custom_wasm_opt_toolchain_type"],
)
