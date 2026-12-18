"""Default Bzlmod extension for declaring prebuilt single-binary toolchains."""

load("//prebuilt:factory.bzl", "make_toolchain_extension")

prebuilt = make_toolchain_extension()
