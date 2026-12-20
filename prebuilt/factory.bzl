"""Bzlmod module extension factory for prebuilt single-binary toolchains."""

load("//prebuilt/private:hub.bzl", "prebuilt_hub_repo")
load("//prebuilt/private:platforms.bzl", _DEFAULT_PLATFORMS = "DEFAULT_PLATFORMS", "resolve_platform_spec")
load("//prebuilt/private:repo.bzl", "prebuilt_binary_repo")

DEFAULT_PLATFORMS = _DEFAULT_PLATFORMS

_RESERVED_HUB_NAMES = (
    "build",
    "build.bazel",
    "repo.bazel",
    "workspace",
    "workspace.bazel",
    "workspace.bzlmod",
    "toolchain_type",
    "file",
)

_TOOLCHAIN_TAG = tag_class(
    attrs = {
        "archive_type": attr.string(default = ""),
        "archive_types": attr.string_dict(default = {}),
        "executable": attr.string(default = ""),
        "executables": attr.string_dict(default = {}),
        "hub": attr.string(default = ""),
        "integrities": attr.string_dict(default = {}),
        "name": attr.string(mandatory = True),
        "platform_names": attr.string_dict(default = {}),
        "sha256s": attr.string_dict(default = {}),
        "strip_prefix": attr.string(default = ""),
        "strip_prefixes": attr.string_dict(default = {}),
        "target_compatible_with": attr.label_list(default = []),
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

def _default_var_name(tag):
    raw = tag.var_name or tag.name
    return "".join([
        ch if (ch.isalnum() or ch == "_") else "_"
        for ch in raw.upper().elems()
    ])

def _validate_tool_name(name, platforms):
    if not name:
        fail("prebuilt.toolchain: name must be non-empty")
    chars = name.elems()
    if not chars[0].isalnum():
        fail("prebuilt.toolchain(%s): name must start with a letter or digit" % name)
    if chars[-1] == ".":
        fail("prebuilt.toolchain(%s): name must not end with '.'" % name)
    for ch in chars:
        if not (ch.isalnum() or ch in (".", "_", "-")):
            fail("prebuilt.toolchain(%s): name may only contain alphanumeric characters, '.', '_', and '-'" % name)

    reserved = {k: True for k in _RESERVED_HUB_NAMES}
    for plat in platforms:
        reserved["is_" + plat.lower()] = True
        reserved[plat.lower() + "_toolchain"] = True
    if name.lower() in reserved:
        fail("prebuilt.toolchain(%s): name collides with generated hub file or target %r" % (name, name))

def _resolve_entries(tag, platforms, resolve):
    known_platforms = ", ".join(sorted(platforms.keys()))
    for attr_name, mapping in (
        ("sha256s", tag.sha256s),
        ("integrities", tag.integrities),
        ("urls", tag.urls),
        ("executables", tag.executables),
        ("archive_types", tag.archive_types),
        ("strip_prefixes", tag.strip_prefixes),
        ("platform_names", tag.platform_names),
    ):
        for plat in mapping:
            if plat not in platforms:
                fail("prebuilt.toolchain(%s): unknown platform %r in %s (known: %s)" % (
                    tag.name,
                    plat,
                    attr_name,
                    known_platforms,
                ))

    for attr_name, mapping in (("sha256s", tag.sha256s), ("integrities", tag.integrities)):
        for plat, digest in mapping.items():
            if not digest:
                fail("prebuilt.toolchain(%s): %s[%r] must be non-empty" % (tag.name, attr_name, plat))

    for plat in tag.sha256s:
        if plat in tag.integrities:
            fail("prebuilt.toolchain(%s): set either sha256s[%r] or integrities[%r], not both" % (
                tag.name,
                plat,
                plat,
            ))

    pins = tag.sha256s | tag.integrities
    if pins:
        for plat in tag.urls:
            if plat not in pins:
                fail("prebuilt.toolchain(%s): urls[%r] has no matching entry in sha256s or integrities" % (
                    tag.name,
                    plat,
                ))

    selected = sorted(pins or tag.urls or (platforms if resolve != None else {}))
    if not selected:
        fail("prebuilt.toolchain(%s): set sha256s, integrities, or urls" % tag.name)

    resolved = []
    for plat in selected:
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

def _reconcile_pins(tag, plat, entry):
    tag_sha = tag.sha256s.get(plat, "")
    tag_int = tag.integrities.get(plat, "")
    sha256 = getattr(entry, "sha256", "")
    integrity = getattr(entry, "integrity", "")

    if sha256 and integrity:
        fail("prebuilt.toolchain(%s): set either sha256 or integrity for %r, not both" % (tag.name, plat))
    if not sha256 and not integrity:
        return tag_sha, tag_int
    if (tag_sha and sha256 != tag_sha) or (tag_int and integrity != tag_int):
        fail("prebuilt.toolchain(%s): resolver pin for %r conflicts with tag sha256s/integrities" % (
            tag.name,
            plat,
        ))
    return sha256, integrity

def make_toolchain_extension(
        resolve = None,
        platforms = DEFAULT_PLATFORMS,
        hub_name = "prebuilt_toolchains",
        toolchain_type = None,
        toolchain_bzl = None,
        toolchain_rule = ""):
    """Creates a Bzlmod `module_extension` that provisions lazy prebuilt toolchains.

    Args:
        resolve: Optional callback `(tag, platform_name, platform_meta) -> struct | None`
            to override URL/archive/executable derivation per platform.
        platforms: Mapping of platform key to `struct(constraints = ..., vars = ...)`.
        hub_name: Default hub repository name exposed via `use_repo`.
        toolchain_type: Optional default `toolchain_type` label when tools omit one.
        toolchain_bzl: Optional default `.bzl` label providing `toolchain_rule`.
        toolchain_rule: Optional default rule name imported from `toolchain_bzl`.

    Returns:
        A `module_extension` object with a `toolchain` tag class.
    """
    for arg_name, label_val in (
        ("toolchain_type", toolchain_type),
        ("toolchain_bzl", toolchain_bzl),
    ):
        if label_val != None and type(label_val) != "Label":
            fail("make_toolchain_extension: %s must be a Label (for example, Label(%r))" % (
                arg_name,
                str(label_val),
            ))

    default_type_str = str(toolchain_type) if toolchain_type else ""
    default_bzl_str = str(toolchain_bzl) if toolchain_bzl else ""

    def _impl(module_ctx):
        hubs = {}
        seen_repos = {}

        for mod in module_ctx.modules:
            for tag in mod.tags.toolchain:
                _validate_tool_name(tag.name, platforms)
                target_hub = tag.hub or hub_name
                hub_key = target_hub.lower()
                if hub_key in seen_repos and target_hub not in hubs:
                    fail("prebuilt.toolchain: repository name %r collides with %r" % (
                        target_hub,
                        seen_repos[hub_key],
                    ))
                seen_repos[hub_key] = target_hub
                tools = hubs.setdefault(target_hub, {})
                key = tag.name.lower()
                if key in tools:
                    fail("prebuilt.toolchain: duplicate tool %r in hub %r" % (tag.name, target_hub))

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
                    repo_key = repo_name.lower()
                    if repo_key in seen_repos:
                        fail("prebuilt.toolchain: repository name %r collides with %r" % (
                            repo_name,
                            seen_repos[repo_key],
                        ))
                    seen_repos[repo_key] = repo_name

                    sha256, integrity = _reconcile_pins(tag, plat, entry)
                    target_compat = getattr(entry, "target_compatible_with", None)
                    if target_compat == None:
                        target_compat = tag.target_compatible_with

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
                        var_name = var_name,
                    )

                    platform_specs.append({
                        "platform": plat,
                        "repo": repo_name,
                        "exec_compatible_with": [str(c) for c in entry.exec_compatible_with],
                        "target_compatible_with": [str(c) for c in target_compat],
                    })

                tools[key] = {
                    "name": tag.name,
                    "toolchain_type": tc_type,
                    "platforms": platform_specs,
                }

        for target_hub, tools in hubs.items():
            prebuilt_hub_repo(
                name = target_hub,
                tools_json = json.encode(tools.values()),
            )

        return module_ctx.extension_metadata(reproducible = True)

    return module_extension(
        implementation = _impl,
        tag_classes = {"toolchain": _TOOLCHAIN_TAG},
    )
