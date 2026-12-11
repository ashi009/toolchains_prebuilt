"""Default simple ToolchainInfo rule and providers for prebuilt binaries."""

PrebuiltInfo = provider(
    doc = "Metadata for a prebuilt executable tool and its accompanying files.",
    fields = {
        "executable": "Executable File for the prebuilt tool.",
        "files": "Depset of all files shipped in the prebuilt package.",
    },
)

def _prebuilt_toolchain_impl(ctx):
    binary = ctx.file.executable
    extra_files = depset(ctx.files.files)
    all_files = depset([binary], transitive = [extra_files])
    default_info = DefaultInfo(
        files = depset([binary]),
        runfiles = ctx.runfiles(files = all_files.to_list()),
    )
    prebuilt_info = PrebuiltInfo(
        executable = binary,
        files = all_files,
    )
    providers = [default_info]

    var_name = ctx.attr.var_name
    if var_name:
        template_vars = platform_common.TemplateVariableInfo({
            var_name: binary.path,
        })
        providers.append(template_vars)
        toolchain_info = platform_common.ToolchainInfo(
            executable = binary,
            files = all_files,
            prebuilt = prebuilt_info,
            default = default_info,
            template_variables = template_vars,
        )
    else:
        toolchain_info = platform_common.ToolchainInfo(
            executable = binary,
            files = all_files,
            prebuilt = prebuilt_info,
            default = default_info,
        )

    providers.append(toolchain_info)
    return providers

prebuilt_toolchain = rule(
    implementation = _prebuilt_toolchain_impl,
    attrs = {
        "executable": attr.label(
            allow_single_file = True,
            mandatory = True,
        ),
        "files": attr.label_list(
            allow_files = True,
            default = [],
        ),
        "var_name": attr.string(default = ""),
    },
)
