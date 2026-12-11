"""Default Bzlmod extension for declaring prebuilt single-binary toolchains."""

load("//:factory.bzl", "make_toolchain_extension")

prebuilt = make_toolchain_extension()
