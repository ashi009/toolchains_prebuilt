"""Bzlmod module extension factory for prebuilt single-binary toolchains."""

load("//private:hub.bzl", "prebuilt_hub_repo")
load("//private:platforms.bzl", _DEFAULT_PLATFORMS = "DEFAULT_PLATFORMS", "resolve_platform_spec", "split_checksum")
load("//private:repo.bzl", "prebuilt_binary_repo")

DEFAULT_PLATFORMS = _DEFAULT_PLATFORMS

_TOOLCHAIN_TAG = tag_class(
    attrs = {
        "archive_type": attr.string(default = ""),
        "archive_types": attr.string_dict(default = {}),
        "checksums": attr.string_dict(default = {}),
        "executable": attr.string(default = ""),
        "executables": attr.string_dict(default = {}),
        "hub": attr.string(default = ""),
        "name": attr.string(mandatory = True),
        "platform_names": attr.string_dict(default = {}),
        "resolve_for": attr.string(default = "exec", values = ["exec", "target"]),
        "strip_prefix": attr.string(default = ""),
        "strip_prefixes": attr.string_dict(default = {}),
        "target_compatible_with": attr.string_list(default = []),
        "toolchain_bzl": attr.label(),
        "toolchain_rule": attr.string(default = ""),
        "toolchain_type": attr.label(),
        "url": attr.string(default = ""),
        "urls": attr.string_dict(default = {}),
        "var_name": attr.string(default = ""),
        "vars": attr.string_dict(default = {}),
        "version": attr.string(default = ""),
    },
)

def _sanitize_var_name(name):
    return "".join([
        ch if (ch.isalnum() or ch == "_") else "_"
        for ch in name.upper().elems()
    ])

def _default_var_name(tag):
    if tag.var_name:
        return tag.var_name
    return _sanitize_var_name(tag.name)

def _resolve_entries(tag, platforms, resolve):
    if tag.checksums:
        selected = sorted(tag.checksums.keys())
    elif tag.urls:
        selected = sorted(tag.urls.keys())
    elif resolve != None:
        selected = sorted(platforms.keys())
    else:
        fail("prebuilt.toolchain(%s): set checksums or urls" % tag.name)

    resolved = []
    for plat in selected:
        if plat not in platforms:
            fail("prebuilt.toolchain(%s): unknown platform %r (known: %s)" % (
                tag.name,
                plat,
                ", ".join(sorted(platforms.keys())),
            ))
        meta = platforms[plat]
        if resolve != None:
            entry = resolve(tag, plat, meta)
            if entry == None:
                continue
        else:
            entry = resolve_platform_spec(tag, plat, meta)
        resolved.append((plat, entry))

    if not resolved:
        fail("prebuilt.toolchain(%s): no platforms resolved" % tag.name)
    return resolved

def make_toolchain_extension(
        resolve = None,
        platforms = DEFAULT_PLATFORMS,
        hub_name = "prebuilt_toolchains",
        toolchain_type = None,
        toolchain_bzl = None,
        toolchain_rule = "",
        render_toolchain = None):
    """Creates a Bzlmod `module_extension` that provisions lazy prebuilt toolchains.

    Args:
        resolve: Optional callback `(tag, platform_name, platform_meta) -> struct | None`
            to override URL/archive/executable derivation per platform.
        platforms: Mapping of platform key to `struct(constraints = ..., vars = ...)`.
        hub_name: Default hub repository name exposed via `use_repo`.
        toolchain_type: Optional default `toolchain_type` label when tools omit one.
        toolchain_bzl: Optional default `.bzl` label providing `toolchain_rule`.
        toolchain_rule: Optional default rule name imported from `toolchain_bzl`.
        render_toolchain: Optional callback `(tag, platform_name, entry) -> str`
            emitting a custom Starlark `toolchain` target in the generated repo.

    Returns:
        A `module_extension` object with a `toolchain` tag class.
    """
    default_type_str = str(toolchain_type) if toolchain_type else ""
    default_bzl_str = str(toolchain_bzl) if toolchain_bzl else ""

    def _impl(module_ctx):
        hubs = {}
        seen_tools = {}

        for mod in module_ctx.modules:
            for tag in mod.tags.toolchain:
                target_hub = tag.hub or hub_name
                if target_hub not in hubs:
                    hubs[target_hub] = []
                    seen_tools[target_hub] = {}

                if tag.name in seen_tools[target_hub]:
                    fail("prebuilt.toolchain: duplicate tool %r in hub %r" % (tag.name, target_hub))
                seen_tools[target_hub][tag.name] = True

                tc_type = str(tag.toolchain_type) if tag.toolchain_type else default_type_str
                tc_bzl = str(tag.toolchain_bzl) if tag.toolchain_bzl else default_bzl_str
                tc_rule = tag.toolchain_rule or toolchain_rule
                var_name = _default_var_name(tag)

                if bool(tc_bzl) != bool(tc_rule):
                    fail("prebuilt.toolchain(%s): toolchain_bzl and toolchain_rule must be set together" % tag.name)

                entries = _resolve_entries(tag, platforms, resolve)
                platform_specs = []

                for plat, entry in entries:
                    repo_name = "%s.%s.%s" % (target_hub, tag.name, plat)
                    sha256 = getattr(entry, "sha256", "")
                    integrity = getattr(entry, "integrity", "")
                    if not sha256 and not integrity and hasattr(entry, "checksum"):
                        sha256, integrity = split_checksum(entry.checksum)

                    snippet = render_toolchain(tag, plat, entry) if render_toolchain != None else ""

                    prebuilt_binary_repo(
                        name = repo_name,
                        urls = list(entry.urls),
                        sha256 = sha256,
                        integrity = integrity,
                        is_archive = getattr(entry, "is_archive", False),
                        archive_type = getattr(entry, "archive_type", ""),
                        strip_prefix = getattr(entry, "strip_prefix", ""),
                        executable = entry.executable,
                        toolchain_bzl = tc_bzl,
                        toolchain_rule = tc_rule,
                        toolchain_snippet = snippet,
                        var_name = var_name,
                    )

                    platform_specs.append({
                        "platform": plat,
                        "repo": repo_name,
                        "platform_constraints": list(getattr(
                            entry,
                            "platform_constraints",
                            entry.exec_compatible_with or getattr(entry, "target_compatible_with", []),
                        )),
                        "exec_compatible_with": list(entry.exec_compatible_with),
                        "target_compatible_with": list(getattr(entry, "target_compatible_with", [])),
                    })

                hubs[target_hub].append({
                    "name": tag.name,
                    "resolve_for": tag.resolve_for,
                    "toolchain_type": tc_type,
                    "platforms": platform_specs,
                })

        for target_hub, tool_list in hubs.items():
            prebuilt_hub_repo(
                name = target_hub,
                tools_json = json.encode(tool_list),
            )

        if hasattr(module_ctx, "extension_metadata"):
            return module_ctx.extension_metadata(reproducible = True)
        return None

    return module_extension(
        implementation = _impl,
        tag_classes = {"toolchain": _TOOLCHAIN_TAG},
    )
