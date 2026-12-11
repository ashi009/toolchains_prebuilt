"""Default platform constraint tables and URL/archive template resolution."""

DEFAULT_PLATFORMS = {
    "linux_amd64": struct(
        constraints = ["@platforms//os:linux", "@platforms//cpu:x86_64"],
        vars = {
            "os": "linux",
            "goos": "linux",
            "cpu": "x86_64",
            "arch": "x86_64",
            "goarch": "amd64",
            "ext": "",
        },
    ),
    "linux_arm64": struct(
        constraints = ["@platforms//os:linux", "@platforms//cpu:aarch64"],
        vars = {
            "os": "linux",
            "goos": "linux",
            "cpu": "arm64",
            "arch": "aarch64",
            "goarch": "arm64",
            "ext": "",
        },
    ),
    "darwin_amd64": struct(
        constraints = ["@platforms//os:macos", "@platforms//cpu:x86_64"],
        vars = {
            "os": "macos",
            "goos": "darwin",
            "cpu": "x86_64",
            "arch": "x86_64",
            "goarch": "amd64",
            "ext": "",
        },
    ),
    "darwin_arm64": struct(
        constraints = ["@platforms//os:macos", "@platforms//cpu:aarch64"],
        vars = {
            "os": "macos",
            "goos": "darwin",
            "cpu": "arm64",
            "arch": "aarch64",
            "goarch": "arm64",
            "ext": "",
        },
    ),
    "windows_amd64": struct(
        constraints = ["@platforms//os:windows", "@platforms//cpu:x86_64"],
        vars = {
            "os": "windows",
            "goos": "windows",
            "cpu": "x86_64",
            "arch": "x86_64",
            "goarch": "amd64",
            "ext": ".exe",
        },
    ),
    "windows_arm64": struct(
        constraints = ["@platforms//os:windows", "@platforms//cpu:aarch64"],
        vars = {
            "os": "windows",
            "goos": "windows",
            "cpu": "arm64",
            "arch": "aarch64",
            "goarch": "arm64",
            "ext": ".exe",
        },
    ),
}

_ARCHIVE_EXTENSIONS = (
    ".tar.gz",
    ".tgz",
    ".tar.xz",
    ".txz",
    ".tar.bz2",
    ".tbz",
    ".tar.zst",
    ".tzst",
    ".tar",
    ".zip",
)

def expand_template(template, values):
    """Expands `{key}` placeholders in `template` using `values`."""
    if not template:
        return template
    result = template
    for key, value in values.items():
        result = result.replace("{" + key + "}", value)
    return result

def _is_archive_url(url):
    clean = url.split("?")[0].split("#")[0].lower()
    for ext in _ARCHIVE_EXTENSIONS:
        if clean.endswith(ext):
            return True
    return False

def split_checksum(checksum):
    """Returns `(sha256, integrity)` for either hex SHA-256 or SRI strings."""
    if not checksum:
        return ("", "")
    if "-" in checksum:
        return ("", checksum)
    return (checksum, "")

def resolve_platform_spec(spec, platform_name, platform_meta):
    """Derives download URL, archive metadata, and executable path for a platform.

    Args:
        spec: Tool tag or struct with `name`, `version`, `url`, `urls`, `checksums`,
            `archive_type`, `archive_types`, `strip_prefix`, `strip_prefixes`,
            `executable`, `executables`, `platform_names`, `resolve_for`, `vars`,
            and `target_compatible_with`.
        platform_name: Key in the platform map (for example `linux_arm64`).
        platform_meta: Platform descriptor `struct(constraints = ..., vars = ...)`.

    Returns:
        A `struct` describing the resolved artifact and toolchain constraints.
    """
    values = {}
    values.update(platform_meta.vars)
    values["name"] = spec.name
    values["version"] = spec.version
    values["platform"] = getattr(spec, "platform_names", {}).get(platform_name, platform_name)
    values.update(spec.vars)

    raw_url = spec.urls.get(platform_name, spec.url)
    if not raw_url:
        fail("prebuilt.toolchain(%s): missing url or urls[%s]" % (spec.name, platform_name))
    url = expand_template(raw_url, values)

    archive_type = spec.archive_types.get(platform_name, spec.archive_type)
    is_archive = bool(archive_type) or _is_archive_url(url)

    strip_prefix = expand_template(
        spec.strip_prefixes.get(platform_name, spec.strip_prefix),
        values,
    )

    raw_exec = spec.executables.get(platform_name, spec.executable)
    if not raw_exec:
        raw_exec = "{name}{ext}"
    executable = expand_template(raw_exec, values)

    checksum = spec.checksums.get(platform_name, "")
    sha256, integrity = split_checksum(checksum)

    platform_constraints = list(platform_meta.constraints)
    resolve_for = getattr(spec, "resolve_for", "exec")
    if resolve_for == "target":
        exec_compatible_with = []
        target_compatible_with = list(platform_constraints)
        for constraint in spec.target_compatible_with:
            if constraint not in target_compatible_with:
                target_compatible_with.append(constraint)
    else:
        exec_compatible_with = list(platform_constraints)
        target_compatible_with = list(spec.target_compatible_with)

    return struct(
        urls = [url],
        sha256 = sha256,
        integrity = integrity,
        is_archive = is_archive,
        archive_type = archive_type,
        strip_prefix = strip_prefix,
        executable = executable,
        platform_constraints = platform_constraints,
        exec_compatible_with = exec_compatible_with,
        target_compatible_with = target_compatible_with,
    )
