"""Default simple ToolchainInfo rule for prebuilt binaries."""

def _prebuilt_toolchain_impl(ctx):
    binary = ctx.file.executable
    extra_files = depset(ctx.files.files)
    all_files = depset([binary], transitive = [extra_files])
    runfiles = ctx.runfiles(transitive_files = all_files)
    default_info = DefaultInfo(
        files = all_files,
        runfiles = runfiles,
    )
    template_vars = platform_common.TemplateVariableInfo({
        ctx.attr.var_name: binary.path,
    }) if ctx.attr.var_name else None

    tc_kwargs = {
        "executable": binary,
        "files": all_files,
        "default": default_info,
    }
    providers = [default_info]
    if template_vars:
        providers.append(template_vars)
        tc_kwargs["template_variables"] = template_vars
    providers.append(platform_common.ToolchainInfo(**tc_kwargs))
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
