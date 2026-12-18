"""Unit tests for URL/archive/checksum template resolution."""

load("@bazel_skylib//lib:unittest.bzl", "analysistest", "asserts", "unittest")
load("//prebuilt/private:platforms.bzl", "DEFAULT_PLATFORMS", "resolve_platform_spec")

def _spec(**overrides):
    defaults = {
        "name": "tool",
        "version": "1.0.0",
        "url": "",
        "urls": {},
        "sha256s": {},
        "integrities": {},
        "archive_type": "",
        "archive_types": {},
        "strip_prefix": "",
        "strip_prefixes": {},
        "executable": "",
        "executables": {},
        "platform_names": {},
        "vars": {},
        "target_compatible_with": [],
    }
    defaults.update(overrides)
    return struct(**defaults)

def _raw_binary_test_impl(ctx):
    env = unittest.begin(ctx)

    spec = _spec(
        name = "jq",
        version = "1.7.1",
        url = "https://example.com/jq-{version}/jq-{os}-{goarch}{ext}",
        sha256s = {
            "darwin_arm64": "0bbe619e663e0de2c550be2fe0d240d076799d6f8a652b70fa04aea8a8362e8a",
        },
        integrities = {
            "windows_amd64": "sha256-abcdef==",
        },
    )

    mac = resolve_platform_spec(spec, "darwin_arm64", DEFAULT_PLATFORMS["darwin_arm64"])
    asserts.equals(env, ["https://example.com/jq-1.7.1/jq-macos-arm64"], mac.urls)
    asserts.equals(env, "0bbe619e663e0de2c550be2fe0d240d076799d6f8a652b70fa04aea8a8362e8a", mac.sha256)
    asserts.equals(env, "", mac.integrity)
    asserts.false(env, mac.is_archive)
    asserts.equals(env, "jq", mac.executable)
    asserts.equals(env, [str(Label("@platforms//os:macos")), str(Label("@platforms//cpu:aarch64"))], mac.exec_compatible_with)

    win = resolve_platform_spec(spec, "windows_amd64", DEFAULT_PLATFORMS["windows_amd64"])
    asserts.equals(env, ["https://example.com/jq-1.7.1/jq-windows-amd64.exe"], win.urls)
    asserts.equals(env, "", win.sha256)
    asserts.equals(env, "sha256-abcdef==", win.integrity)
    asserts.equals(env, "jq.exe", win.executable)

    return unittest.end(env)

raw_binary_test = unittest.make(_raw_binary_test_impl)

def _archive_and_fallback_test_impl(ctx):
    env = unittest.begin(ctx)

    spec = _spec(
        name = "apk",
        version = "3.0.11-r0",
        url = "https://dl-cdn.alpinelinux.org/alpine/v{alpine}/main/{arch}/apk-tools-static-{version}.apk",
        urls = {
            "windows_amd64": "https://mirror.invalid/apk-{version}.zip",
        },
        archive_type = "tar.gz",
        archive_types = {
            "windows_amd64": "zip",
        },
        strip_prefix = "",
        strip_prefixes = {
            "windows_amd64": "apk-{version}",
        },
        executable = "sbin/apk.static",
        executables = {
            "windows_amd64": "bin/apk{ext}",
        },
        vars = {"alpine": "3.23"},
        sha256s = {
            "linux_arm64": "143368f68426465c03827b0a8bda7c27af428d7815ddc4758c6345217f51a093",
            "windows_amd64": "2f09bd13af3e6c215ec26c4520b38c33013a5700a0e99a6d6625f9a1a3722a8e",
        },
    )

    arm = resolve_platform_spec(spec, "linux_arm64", DEFAULT_PLATFORMS["linux_arm64"])
    asserts.equals(env, ["https://dl-cdn.alpinelinux.org/alpine/v3.23/main/aarch64/apk-tools-static-3.0.11-r0.apk"], arm.urls)
    asserts.true(env, arm.is_archive)
    asserts.equals(env, "tar.gz", arm.archive_type)
    asserts.equals(env, "sbin/apk.static", arm.executable)

    win = resolve_platform_spec(spec, "windows_amd64", DEFAULT_PLATFORMS["windows_amd64"])
    asserts.equals(env, ["https://mirror.invalid/apk-3.0.11-r0.zip"], win.urls)
    asserts.true(env, win.is_archive)
    asserts.equals(env, "zip", win.archive_type)
    asserts.equals(env, "apk-3.0.11-r0", win.strip_prefix)
    asserts.equals(env, "bin/apk.exe", win.executable)

    return unittest.end(env)

archive_and_fallback_test = unittest.make(_archive_and_fallback_test_impl)

def _auto_archive_detection_test_impl(ctx):
    env = unittest.begin(ctx)

    spec = _spec(
        name = "demo",
        version = "2.0.0",
        url = "https://example.com/demo-{os}-{arch}.TAR.GZ?download=1#frag",
        executable = "bin/demo{ext}",
        sha256s = {"linux_amd64": "deadbeef"},
        target_compatible_with = ["@platforms//os:linux"],
    )

    lin = resolve_platform_spec(spec, "linux_amd64", DEFAULT_PLATFORMS["linux_amd64"])
    asserts.true(env, lin.is_archive)
    asserts.equals(env, "tar.gz", lin.archive_type)
    asserts.equals(env, "bin/demo", lin.executable)
    asserts.equals(env, ["@platforms//os:linux"], lin.target_compatible_with)

    return unittest.end(env)

auto_archive_detection_test = unittest.make(_auto_archive_detection_test_impl)

def _platform_names_test_impl(ctx):
    env = unittest.begin(ctx)

    binaryen_spec = _spec(
        name = "wasm_opt",
        version = "129",
        url = "https://github.com/WebAssembly/binaryen/releases/download/version_{version}/binaryen-version_{version}-{platform}.tar.gz",
        strip_prefix = "binaryen-version_{version}",
        executable = "bin/wasm-opt{ext}",
        platform_names = {
            "darwin_arm64": "arm64-macos",
            "linux_arm64": "aarch64-linux",
        },
        sha256s = {
            "darwin_arm64": "d1bb014775ca3002506712b81b4406d126ff6845e8b2f343bc2696a1a88b7117",
            "linux_arm64": "81d46b86b10876ab615eec67e09fcc5615115a7b189cfe3d466725ee36c46ac2",
        },
    )

    mac = resolve_platform_spec(binaryen_spec, "darwin_arm64", DEFAULT_PLATFORMS["darwin_arm64"])
    asserts.equals(
        env,
        ["https://github.com/WebAssembly/binaryen/releases/download/version_129/binaryen-version_129-arm64-macos.tar.gz"],
        mac.urls,
    )
    asserts.equals(env, "binaryen-version_129", mac.strip_prefix)
    asserts.equals(env, "bin/wasm-opt", mac.executable)
    asserts.equals(env, [str(Label("@platforms//os:macos")), str(Label("@platforms//cpu:aarch64"))], mac.exec_compatible_with)

    arm = resolve_platform_spec(binaryen_spec, "linux_arm64", DEFAULT_PLATFORMS["linux_arm64"])
    asserts.equals(
        env,
        ["https://github.com/WebAssembly/binaryen/releases/download/version_129/binaryen-version_129-aarch64-linux.tar.gz"],
        arm.urls,
    )

    return unittest.end(env)

platform_names_test = unittest.make(_platform_names_test_impl)

def _target_compatible_labels_test_impl(ctx):
    env = unittest.begin(ctx)

    spec = _spec(
        name = "demo",
        version = "1.0.0",
        url = "https://example.com/demo-{os}-{arch}",
        sha256s = {"linux_amd64": "deadbeef"},
        target_compatible_with = [Label("//tests:custom_target_constraint")],
    )

    lin = resolve_platform_spec(spec, "linux_amd64", DEFAULT_PLATFORMS["linux_amd64"])
    asserts.equals(
        env,
        [str(Label("//tests:custom_target_constraint"))],
        lin.target_compatible_with,
    )
    asserts.equals(
        env,
        [str(Label("@platforms//os:linux")), str(Label("@platforms//cpu:x86_64"))],
        lin.exec_compatible_with,
    )

    return unittest.end(env)

target_compatible_labels_test = unittest.make(_target_compatible_labels_test_impl)

def _prebuilt_toolchain_files_test_impl(ctx):
    env = analysistest.begin(ctx)
    target = analysistest.target_under_test(env)

    file_basenames = sorted([f.basename for f in target[DefaultInfo].files.to_list()])
    asserts.equals(env, ["custom_toolchain.bzl", "verify_test.sh"], file_basenames)

    runfile_basenames = sorted([f.basename for f in target[DefaultInfo].default_runfiles.files.to_list()])
    asserts.equals(env, ["custom_toolchain.bzl", "verify_test.sh"], runfile_basenames)

    return analysistest.end(env)

prebuilt_toolchain_files_test = analysistest.make(_prebuilt_toolchain_files_test_impl)

def _prebuilt_binary_exe_test_impl(ctx):
    env = analysistest.begin(ctx)
    target = analysistest.target_under_test(env)

    asserts.equals(env, "dummy.exe", target[DefaultInfo].files_to_run.executable.basename)
    asserts.equals(env, 1, len(target[DefaultInfo].files.to_list()))

    return analysistest.end(env)

prebuilt_binary_exe_test = analysistest.make(_prebuilt_binary_exe_test_impl)

def resolver_test_suite(name):
    unittest.suite(
        name,
        raw_binary_test,
        archive_and_fallback_test,
        auto_archive_detection_test,
        platform_names_test,
        target_compatible_labels_test,
    )
