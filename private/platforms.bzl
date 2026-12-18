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
    clean = url.partition("#")[0].partition("?")[0].lower()
    for ext in _ARCHIVE_EXTENSIONS:
        if clean.endswith(ext):
            return True
    return False

def resolve_platform_spec(spec, platform_name, platform_meta):
    """Derives download URL, archive metadata, and executable path for a platform.

    Args:
        spec: Tool tag or struct with `name`, `version`, `url`, `urls`, `sha256s`,
            `integrities`, `archive_type`, `archive_types`, `strip_prefix`,
            `strip_prefixes`, `executable`, `executables`, `platform_names`, `vars`,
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

    sha256 = spec.sha256s.get(platform_name, "")
    integrity = spec.integrities.get(platform_name, "")
    if sha256 and integrity:
        fail("prebuilt.toolchain(%s): set either sha256s[%r] or integrities[%r], not both" % (
            spec.name,
            platform_name,
            platform_name,
        ))

    return struct(
        urls = [url],
        sha256 = sha256,
        integrity = integrity,
        is_archive = is_archive,
        archive_type = archive_type,
        strip_prefix = strip_prefix,
        executable = executable,
        exec_compatible_with = [str(c) for c in platform_meta.constraints],
        target_compatible_with = [str(c) for c in spec.target_compatible_with],
    )
