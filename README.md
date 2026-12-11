# toolchains_prebuilt

Minimal, zero-dependency Bazel Bzlmod framework for turning prebuilt single binaries (or archives) into lazy, platform-resolved toolchains.

## Why `toolchains_prebuilt`?

- **One source of truth in `MODULE.bazel`**: Derive per-platform download URLs, archive extraction, and `.exe` suffixes from one template with per-platform fallbacks (`urls`, `executables`, `archive_types`, `strip_prefixes`, `platform_names`).
- **Real Bazel toolchains**: Unlike `rules_multitool` (whose `toolchain_type` is private and toolchains use `target_compatible_with` plus a separate lockfile) or `toolchain_utils` (which still leaves `http_archive` and `toolchain()` boilerplate to callers), `toolchains_prebuilt` exposes a public `toolchain_type`, lazy per-platform repos, and standard Bazel targets out of the box.
- **Exec vs. Target resolution**: Supports both host-executed tools (`resolve_for = "exec"`, default) and target-platform bundled binaries (`resolve_for = "target"`).
- **Replaceable implementation**: Bring your own `toolchain_type`, custom `ToolchainInfo` rule (`toolchain_bzl` + `toolchain_rule`), or wrap `make_toolchain_extension(resolve = ...)` in a `.bzl` file for custom URL/platform logic.

## Quick Start (`MODULE.bazel`)

```starlark
bazel_dep(name = "toolchains_prebuilt", version = "0.1.0")

prebuilt = use_extension("@toolchains_prebuilt//:extensions.bzl", "prebuilt")

prebuilt.toolchain(
    name = "apk",
    version = "3.0.11-r0",
    url = "https://dl-cdn.alpinelinux.org/alpine/v3.23/main/{arch}/apk-tools-static-{version}.apk",
    archive_type = "tar.gz",
    executable = "sbin/apk.static",
    checksums = {
        "linux_amd64": "2f09bd13af3e6c215ec26c4520b38c33013a5700a0e99a6d6625f9a1a3722a8e",
        "linux_arm64": "143368f68426465c03827b0a8bda7c27af428d7815ddc4758c6345217f51a093",
    },
)

use_repo(prebuilt, "prebuilt_toolchains")
register_toolchains("@prebuilt_toolchains//...")
```

In `BUILD.bazel` / `.bzl`:

- Toolchains contract: `@prebuilt_toolchains//<name>:toolchain_type` (`ctx.toolchains[...].executable`)
- Resolved toolchain target: `@prebuilt_toolchains//<name>:resolved_toolchain`
- Host / `exec` binary (`bazel run`, `tools`, `data`, emitted when `resolve_for = "exec"`): `@prebuilt_toolchains//<name>:exec` (alias `@prebuilt_toolchains//<name>`)
- Target-platform binary (`select()` alias): `@prebuilt_toolchains//<name>:target` (and alias `@prebuilt_toolchains//<name>` when `resolve_for = "target"`)
- Genrule make variable: `$(<VAR_NAME>)` (defaults to uppercase `<NAME>`, e.g. `$(APK)`, `$(JQ)`)

## Template Variables

Built-in placeholders per `DEFAULT_PLATFORMS` entry (`linux_amd64`, `linux_arm64`, `darwin_amd64`, `darwin_arm64`, `windows_amd64`, `windows_arm64`):

- `{name}`, `{version}`, `{platform}` (from `platform_names`, defaulting to the platform key), plus any entries in `vars = {...}`
- `{os}` (`linux`, `macos`, `windows`), `{goos}` (`linux`, `darwin`, `windows`)
- `{cpu}` (`x86_64`, `arm64`), `{goarch}` (`amd64`, `arm64`), `{arch}` (`x86_64`, `aarch64`)
- `{ext}` (`""`, `".exe"`)

Set `resolve_for = "target"` when the prebuilt binary is bundled for the target platform (constraining `target_compatible_with` instead of `exec_compatible_with`; `:exec` is intentionally omitted). Any platform can override derived defaults individually via `urls`, `executables`, `archive_types`, `strip_prefixes`, or `platform_names`. Checksums accept either 64-char hex `sha256` or SRI `integrity` strings (`sha256-...`).

## Custom Derivation & Providers (`factory.bzl`)

Use `make_toolchain_extension(...)` in your own `.bzl` to pass a custom Starlark `resolve(tag, platform_name, platform_meta)` function or custom `ToolchainInfo` rule/provider.

Custom `toolchain_rule` targets are instantiated with `(name = "toolchain", executable = <file>, files = [":files"])`.

## License

[MIT](LICENSE)
