"""Macro instantiated by generated hub BUILD.bazel files."""

def declare_prebuilt_tool(name, toolchain_type, platforms):
    """Declares toolchain_type, per-platform toolchains, and select-backed binary/file aliases."""
    if toolchain_type:
        native.alias(name = "toolchain_type", actual = toolchain_type)
        effective_type = toolchain_type
    else:
        native.toolchain_type(name = "toolchain_type")
        effective_type = ":toolchain_type"

    bin_select = {}
    file_select = {}
    for entry in platforms:
        plat = entry["platform"]
        repo = entry["repo"]
        exec_compat = entry["exec_compatible_with"]
        if exec_compat:
            cond = ":is_" + plat
            native.config_setting(
                name = "is_" + plat,
                constraint_values = exec_compat,
            )
        else:
            cond = "//conditions:default"
            if cond in bin_select:
                fail("prebuilt.toolchain(%s): multiple unconstrained platforms configured" % name)
        native.toolchain(
            name = plat + "_toolchain",
            exec_compatible_with = exec_compat,
            target_compatible_with = entry.get("target_compatible_with") or None,
            toolchain = "@{}//:_prebuilt_toolchain".format(repo),
            toolchain_type = effective_type,
        )
        bin_select[cond] = "@{}//:_prebuilt_binary".format(repo)
        file_select[cond] = "@{}//:_prebuilt_file".format(repo)

    if list(bin_select.keys()) == ["//conditions:default"]:
        native.alias(name = name, actual = bin_select["//conditions:default"])
        native.alias(name = "file", actual = file_select["//conditions:default"])
    else:
        native.alias(name = name, actual = select(bin_select))
        native.alias(name = "file", actual = select(file_select))
