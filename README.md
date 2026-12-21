# toolchains_prebuilt

Minimal Bazel 8.3+ Bzlmod framework (relying only on `@platforms`, `@bazel_skylib`, and `@package_metadata`) for turning prebuilt single binaries or archives into lazy, platform-resolved toolchains.

## Why `toolchains_prebuilt`?

- **One source of truth in `MODULE.bazel`**: Derive per-platform download URLs, archive extraction, and `.exe` suffixes from one template with per-platform fallbacks (`urls`, `executables`, `archive_types`, `strip_prefixes`, `platform_names`).
- **Real Bazel toolchains**: Unlike `rules_multitool` (whose `toolchain_type` is private and toolchains use `target_compatible_with` plus a separate lockfile) or `toolchain_utils` (which still leaves `http_archive` and `toolchain()` boilerplate to callers), `toolchains_prebuilt` exposes a public `toolchain_type`, lazy per-platform repos, and standard Bazel targets out of the box.
- **Replaceable implementation**: Bring your own `toolchain_type`, custom `ToolchainInfo` rule (`toolchain_bzl` + `toolchain_rule`), or wrap `make_toolchain_extension(resolve = ...)` in a `.bzl` file for custom URL/platform logic.

## Quick Start (`MODULE.bazel`)

```starlark
bazel_dep(name = "toolchains_prebuilt", version = "0.1.0")

prebuilt = use_extension("@toolchains_prebuilt//prebuilt:extensions.bzl", "prebuilt")

prebuilt.toolchain(
    name = "wasm_opt",
    version = "129",
    url = "https://github.com/WebAssembly/binaryen/releases/download/version_{version}/binaryen-version_{version}-{cpu}-{os}.tar.gz",
    urls = {
        "linux_arm64": "https://github.com/WebAssembly/binaryen/releases/download/version_{version}/binaryen-version_{version}-aarch64-linux.tar.gz",
    },
    strip_prefix = "binaryen-version_{version}",
    executable = "bin/wasm-opt{ext}",
    sha256s = {
        "darwin_amd64": "cc38897d3d93c968f24819fae210e04afd0146d0e2467e307207ea7e798a59b9",
        "darwin_arm64": "d1bb014775ca3002506712b81b4406d126ff6845e8b2f343bc2696a1a88b7117",
        "linux_amd64": "50b9fa62b9abea752da92ec57e0c555fee578760cd237c40107957715d2976ba",
        "linux_arm64": "81d46b86b10876ab615eec67e09fcc5615115a7b189cfe3d466725ee36c46ac2",
        "windows_amd64": "1405d2f51377859ccf5fcd2c59c0a8c5756373e691ca0eeb5219f646b743e3aa",
        "windows_arm64": "40db97baf6aa7c0d9d105a5745572a7a92ed345358b86ecf59f5410e9b2a856e",
    },
)

use_repo(prebuilt, "prebuilt_toolchains")
register_toolchains("@prebuilt_toolchains//...")
```

## Consuming Tools

Every declared tool exposes three public targets in `@prebuilt_toolchains//<name>`:

| Target | Resolution mechanism | When to use |
| --- | --- | --- |
| `@prebuilt_toolchains//<name>:toolchain_type` | Bazel toolchain resolution (`exec_compatible_with`, honors `register_toolchains()` overrides) | Starlark rules (`ctx.toolchains[...].executable` / `.files`) and Bazel 8.3+ `genrule` Make variables (`$(<VAR_NAME>)`) |
| `@prebuilt_toolchains//<name>` | `select()`-backed `prebuilt_binary` (`executable = True`) on `@platforms//os` + `@platforms//cpu` | `genrule(tools = [...])`, `run_binary(tool = ...)`, `bazel run`, and `sh_test(data = [...])` |
| `@prebuilt_toolchains//<name>:file` | `select()` alias to the raw extracted executable file | Packaging (`pkg_tar`, `oci_image`) where you need the raw binary without any runfiles launcher |

```starlark
# 1. Recommended for genrule Make variables (follows toolchain registration & exec platform)
genrule(
    name = "inspect",
    outs = ["version.txt"],
    cmd = "$(WASM_OPT) --version > $@",
    toolchains = ["@prebuilt_toolchains//wasm_opt:toolchain_type"],
)

# 2. Works in genrule tools = [...], run_binary(tool = ...), sh_test(data = ...), and bazel run
genrule(
    name = "inspect_tools",
    outs = ["version_tools.txt"],
    cmd = "$(execpath @prebuilt_toolchains//wasm_opt) --version > $@",
    tools = ["@prebuilt_toolchains//wasm_opt"],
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
bazel run @prebuilt_toolchains//wasm_opt -- --version
```

### Why separate `:toolchain_type`, `@prebuilt_toolchains//<name>`, and `:file`?

In Bazel, `cfg = "exec"` attributes (`genrule.tools`, `run_binary.tool`, etc.) transition the dependency's **target platform** to match the consuming action's **execution platform**. A `:resolved_toolchain` proxy rule that resolves an `exec_compatible_with` toolchain ignores its own target platform and falls back to the workspace's default execution platform—selecting the wrong binary in mixed execution builds (such as Linux RBE + local macOS) and breaking cross-platform packaging (see [bazelbuild/bazel#19645](https://github.com/bazelbuild/bazel/issues/19645)).

Keeping these contracts separate avoids that trap without registering duplicate toolchains:

- `:toolchain_type` constrains `exec_compatible_with` only, so cross-compilation works cleanly and downstream `register_toolchains()` overrides apply.
- `@prebuilt_toolchains//<name>` follows its own target platform via `select()`, so it matches the executor under `cfg = "exec"` (including mixed execution platforms) and follows `--platforms` under `cfg = "target"` (`bazel run`, `data`). Note that downstream `register_toolchains()` overrides apply only to `:toolchain_type` consumers, not `@prebuilt_toolchains//<name>` or `:file`.
- For multi-file non-Windows archives, `@prebuilt_toolchains//<name>` uses a small POSIX launcher into `.runfiles` so `$(dirname "$0")` relative lookups (adjacent libraries/data) work inside sandboxes and RBE, while `:file` exposes the raw binary directly for container/tar packaging (`pkg_tar`, `oci_image`). On Windows, `.exe` extensions are preserved via direct symlinks; archives containing standalone executables work out of the box, whereas archives that rely on sibling DLLs next to `.exe` should be consumed via `:toolchain_type` (or wait for native support).

For non-root / library modules, set a distinct `hub = "..."` attribute on `prebuilt.toolchain(...)` so tool names do not collide across modules sharing the default `prebuilt_toolchains` hub.

## Template Variables

Built-in placeholders per `DEFAULT_PLATFORMS` entry (`linux_amd64`, `linux_arm64`, `darwin_amd64`, `darwin_arm64`, `windows_amd64`, `windows_arm64`):

- `{name}`, `{version}`, `{platform}` (from `platform_names`, defaulting to the platform key), plus any entries in `vars = {...}`
- `{os}` (`linux`, `macos`, `windows`), `{goos}` (`linux`, `darwin`, `windows`)
- `{cpu}` (`x86_64`, `arm64`), `{goarch}` (`amd64`, `arm64`), `{arch}` (`x86_64`, `aarch64`)
- `{ext}` (`""`, `".exe"`)

Any platform can override derived defaults individually via `urls`, `executables`, `archive_types`, `strip_prefixes`, or `platform_names`. Use `sha256s` for hex SHA-256 checksums or `integrities` for SRI strings (`sha256-...`).

## Custom Derivation & Providers (`prebuilt/factory.bzl`)

Use `make_toolchain_extension(...)` in your own `.bzl` to pass a custom Starlark `resolve(tag, platform_name, platform_meta)` function or custom `toolchain_rule` / `toolchain_type`. Callback pins (`sha256`/`integrity`) and `target_compatible_with` automatically inherit values declared on the `toolchain` tag when omitted by `resolve`.

Custom `toolchain_rule` targets are instantiated with `(name = "_prebuilt_toolchain", executable = <file>, files = [":_prebuilt_files"])`, where `<file>` is the original extracted executable in the per-platform repo and `:_prebuilt_files` contains the entire archive tree (so multi-file tools with adjacent shared libraries or data work natively when consumers pass `files` to `inputs`/`tools`). Callers with non-standard rule signatures can wrap them in a small Starlark macro.

## License

[MIT](LICENSE)
