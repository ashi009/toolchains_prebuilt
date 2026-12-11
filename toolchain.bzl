"""Default simple ToolchainInfo rule and providers for prebuilt binaries."""

def _prebuilt_info_init(executable, files = None, runfiles = None, template_variables = None):
    return {
        "executable": executable,
        "files": files if files != None else depset([executable]),
        "runfiles": runfiles,
        "template_variables": template_variables,
    }

PrebuiltInfo, _new_prebuilt_info = provider(
    doc = "Contract exposed on `ToolchainInfo.prebuilt` for `:resolved_toolchain` / `:exec`.",
    fields = {
        "executable": "Executable File for the prebuilt tool.",
        "files": "Depset of all files shipped in the prebuilt package.",
        "runfiles": "Optional runfiles object for the executable.",
        "template_variables": "Optional TemplateVariableInfo provider.",
    },
    init = _prebuilt_info_init,
)

def _prebuilt_toolchain_impl(ctx):
    binary = ctx.file.executable
    extra_files = depset(ctx.files.files)
    all_files = depset([binary], transitive = [extra_files])
    runfiles = ctx.runfiles(files = all_files.to_list())
    default_info = DefaultInfo(
        files = depset([binary]),
        runfiles = runfiles,
    )
    template_vars = platform_common.TemplateVariableInfo({
        ctx.attr.var_name: binary.path,
    }) if ctx.attr.var_name else None

    prebuilt_info = PrebuiltInfo(
        executable = binary,
        files = all_files,
        runfiles = runfiles,
        template_variables = template_vars,
    )

    tc_kwargs = {
        "executable": binary,
        "files": all_files,
        "prebuilt": prebuilt_info,
        "default": default_info,
    }
    providers = [default_info, prebuilt_info]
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
