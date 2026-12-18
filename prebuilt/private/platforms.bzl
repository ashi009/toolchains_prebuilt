"""Default platform constraint tables and URL/archive template resolution."""

_OS_DEFS = {
    "linux": struct(
        constraint = Label("@platforms//os:linux"),
        os = "linux",
        goos = "linux",
        ext = "",
    ),
    "darwin": struct(
        constraint = Label("@platforms//os:macos"),
        os = "macos",
        goos = "darwin",
        ext = "",
    ),
    "windows": struct(
        constraint = Label("@platforms//os:windows"),
        os = "windows",
        goos = "windows",
        ext = ".exe",
    ),
}

_CPU_DEFS = {
    "amd64": struct(
        constraint = Label("@platforms//cpu:x86_64"),
        cpu = "x86_64",
        arch = "x86_64",
        goarch = "amd64",
    ),
    "arm64": struct(
        constraint = Label("@platforms//cpu:aarch64"),
        cpu = "arm64",
        arch = "aarch64",
        goarch = "arm64",
    ),
}

def _build_default_platforms():
    platforms = {}
    for os_key, os_meta in _OS_DEFS.items():
        for cpu_key, cpu_meta in _CPU_DEFS.items():
            platforms["%s_%s" % (os_key, cpu_key)] = struct(
                constraints = [os_meta.constraint, cpu_meta.constraint],
                vars = {
                    "os": os_meta.os,
                    "goos": os_meta.goos,
                    "cpu": cpu_meta.cpu,
                    "arch": cpu_meta.arch,
                    "goarch": cpu_meta.goarch,
                    "ext": os_meta.ext,
                },
            )
    return platforms

DEFAULT_PLATFORMS = _build_default_platforms()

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

def _detect_archive_type(url):
    clean = url.partition("#")[0].partition("?")[0].lower()
    for ext in _ARCHIVE_EXTENSIONS:
        if clean.endswith(ext):
            return ext[1:]
    return ""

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
    url = raw_url.format(**values)

    archive_type = spec.archive_types.get(platform_name, spec.archive_type) or _detect_archive_type(url)
    is_archive = bool(archive_type)

    raw_strip = spec.strip_prefixes.get(platform_name, spec.strip_prefix)
    strip_prefix = raw_strip.format(**values) if raw_strip else ""

    raw_exec = spec.executables.get(platform_name, spec.executable) or "{name}{ext}"
    executable = raw_exec.format(**values)

    return struct(
        urls = [url],
        sha256 = spec.sha256s.get(platform_name, ""),
        integrity = spec.integrities.get(platform_name, ""),
        is_archive = is_archive,
        archive_type = archive_type,
        strip_prefix = strip_prefix,
        executable = executable,
        exec_compatible_with = [str(c) for c in platform_meta.constraints],
        target_compatible_with = [str(c) for c in spec.target_compatible_with],
    )
