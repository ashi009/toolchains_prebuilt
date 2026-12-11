"""Custom ToolchainInfo rule and consumer test rule."""

load("//:toolchain.bzl", "PrebuiltInfo")

CustomJqInfo = provider(
    doc = "Custom provider for testing external toolchain overrides.",
    fields = {
        "bin": "Executable File for jq.",
        "tag": "Custom metadata tag attached by custom_jq_toolchain.",
    },
)

def _custom_jq_toolchain_impl(ctx):
    binary = ctx.file.executable
    return [
        DefaultInfo(files = depset([binary])),
        platform_common.ToolchainInfo(
            executable = binary,
            prebuilt = PrebuiltInfo(executable = binary),
            custom = CustomJqInfo(
                bin = binary,
                tag = "custom-provider-ok",
            ),
        ),
    ]

custom_jq_toolchain = rule(
    implementation = _custom_jq_toolchain_impl,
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

def _custom_jq_check_impl(ctx):
    tc = ctx.toolchains["//tests:custom_jq_toolchain_type"]
    out = ctx.actions.declare_file(ctx.attr.name + ".txt")
    ctx.actions.run_shell(
        inputs = [tc.custom.bin],
        outputs = [out],
        arguments = [tc.custom.bin.path, tc.custom.tag, out.path],
        command = 'res=$("$1" -n -r \'"custom-ok"\'); printf "%s %s\\n" "$res" "$2" > "$3"',
    )
    return [DefaultInfo(files = depset([out]))]

custom_jq_check = rule(
    implementation = _custom_jq_check_impl,
    toolchains = ["//tests:custom_jq_toolchain_type"],
)
