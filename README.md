# toolchains_prebuilt

Minimal Bazel 8+ Bzlmod framework (relying only on `@platforms`) for turning prebuilt single binaries or archives into lazy, platform-resolved toolchains.

## Why `toolchains_prebuilt`?

- **One source of truth in `MODULE.bazel`**: Derive per-platform download URLs, archive extraction, and `.exe` suffixes from one template with per-platform fallbacks (`urls`, `executables`, `archive_types`, `strip_prefixes`, `platform_names`).
- **Real Bazel toolchains**: Unlike `rules_multitool` (whose `toolchain_type` is private and toolchains use `target_compatible_with` plus a separate lockfile) or `toolchain_utils` (which still leaves `http_archive` and `toolchain()` boilerplate to callers), `toolchains_prebuilt` exposes a public `toolchain_type`, lazy per-platform repos, and standard Bazel targets out of the box.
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
    sha256s = {
        "linux_amd64": "2f09bd13af3e6c215ec26c4520b38c33013a5700a0e99a6d6625f9a1a3722a8e",
        "linux_arm64": "143368f68426465c03827b0a8bda7c27af428d7815ddc4758c6345217f51a093",
    },
)

use_repo(prebuilt, "prebuilt_toolchains")
register_toolchains("@prebuilt_toolchains//...")
```

## Consuming Tools

Every declared tool exposes two public targets in `@prebuilt_toolchains//<name>`:

| Target | Resolution mechanism | When to use |
| --- | --- | --- |
| `@prebuilt_toolchains//<name>:toolchain_type` | Bazel toolchain resolution (`exec_compatible_with`, honors `register_toolchains()` overrides) | Starlark rules (`ctx.toolchains[...].executable` / `.files`) and Bazel 8+ `genrule` Make variables (`$(<VAR_NAME>)`) |
| `@prebuilt_toolchains//<name>` | `select()`-backed `prebuilt_binary` (`executable = True`) on `@platforms//os` + `@platforms//cpu` | `genrule(tools = [...])`, `run_binary(tool = ...)`, `bazel run`, `data = [...]`, and cross-platform packaging (`pkg_tar`, `oci_image`) |

```starlark
# 1. Recommended for genrule Make variables (follows toolchain registration & exec platform)
genrule(
    name = "inspect",
    outs = ["out.txt"],
    cmd = "$(JQ) -n '42' > $@",
    toolchains = ["@prebuilt_toolchains//jq:toolchain_type"],
)

# 2. Works in genrule tools = [...], run_binary(tool = ...), sh_test(data = ...), and bazel run
genrule(
    name = "inspect_tools",
    outs = ["out_tools.txt"],
    cmd = "$(execpath @prebuilt_toolchains//jq) -n '42' > $@",
    tools = ["@prebuilt_toolchains//jq"],
)

# 3. Direct executable rule consumers (e.g. @bazel_skylib//rules:run_binary.bzl)
run_binary(
    name = "run_tool",
    outs = ["result.txt"],
    args = ["$(location result.txt)"],
    tool = "@prebuilt_toolchains//my_tool",
)
```

Or run directly on the host:

```bash
bazel run @prebuilt_toolchains//jq -- --version
```

### Why two targets (and no `:resolved_toolchain`)?

In Bazel, `cfg = "exec"` attributes (`genrule.tools`, `run_binary.tool`, etc.) transition the dependency's **target platform** to match the consuming action's **execution platform**. A `:resolved_toolchain` proxy rule that resolves an `exec_compatible_with` toolchain ignores its own target platform and falls back to the workspace's default execution platform—selecting the wrong binary in mixed execution builds (such as Linux RBE + local macOS) and breaking cross-platform packaging (see [bazelbuild/bazel#19645](https://github.com/bazelbuild/bazel/issues/19645)).

Splitting the two contracts avoids that trap without registering duplicate toolchains:

- `:toolchain_type` constrains `exec_compatible_with` only, so cross-compilation works cleanly and downstream `register_toolchains()` overrides apply.
- `@prebuilt_toolchains//<name>` follows its own target platform via `select()`, so it matches the executor under `cfg = "exec"` (including mixed execution platforms) and follows `--platforms` under `cfg = "target"` (`bazel run`, `data`, packaging). Note that downstream `register_toolchains()` overrides apply only to `:toolchain_type` consumers, not `@prebuilt_toolchains//<name>`.
- Multi-file archives stage sibling files via runfiles so `$(dirname "$0")` relative lookups continue to work inside sandboxes/RBE, and Windows `.exe` extensions are preserved.

For non-root / library modules, pass `isolated = True` to `use_extension(...)` or set a distinct `hub = "..."` attribute so tool names do not collide across modules sharing the default `prebuilt_toolchains` hub.

## Template Variables

Built-in placeholders per `DEFAULT_PLATFORMS` entry (`linux_amd64`, `linux_arm64`, `darwin_amd64`, `darwin_arm64`, `windows_amd64`, `windows_arm64`):

- `{name}`, `{version}`, `{platform}` (from `platform_names`, defaulting to the platform key), plus any entries in `vars = {...}`
- `{os}` (`linux`, `macos`, `windows`), `{goos}` (`linux`, `darwin`, `windows`)
- `{cpu}` (`x86_64`, `arm64`), `{goarch}` (`amd64`, `arm64`), `{arch}` (`x86_64`, `aarch64`)
- `{ext}` (`""`, `".exe"`)

Any platform can override derived defaults individually via `urls`, `executables`, `archive_types`, `strip_prefixes`, or `platform_names`. Use `sha256s` for hex SHA-256 checksums or `integrities` for SRI strings (`sha256-...`).

## Custom Derivation & Providers (`factory.bzl`)

Use `make_toolchain_extension(...)` in your own `.bzl` to pass a custom Starlark `resolve(tag, platform_name, platform_meta)` function or custom `toolchain_rule` / `toolchain_type`.

Custom `toolchain_rule` targets are instantiated with `(name = "_prebuilt_toolchain", executable = <file>, files = [":_prebuilt_files"])`. Callers with non-standard rule signatures can wrap them in a small Starlark macro.

## License

[MIT](LICENSE)
