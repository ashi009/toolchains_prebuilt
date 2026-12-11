"""Demonstrates Layer 2 custom URL derivation via make_toolchain_extension."""

load("//:factory.bzl", "make_toolchain_extension")

def _resolve_jq(tag, _plat, meta):
    ext = meta.vars["ext"]
    return struct(
        urls = [
            "https://github.com/jqlang/jq/releases/download/jq-{ver}/jq-{os}-{arch}{ext}".format(
                ver = tag.version,
                os = meta.vars["os"],
                arch = meta.vars["goarch"],
                ext = ext,
            ),
        ],
        checksum = tag.checksums[_plat],
        executable = "jq" + ext,
        exec_compatible_with = meta.constraints,
    )

factory_jq = make_toolchain_extension(
    hub_name = "factory_toolchains",
    resolve = _resolve_jq,
)
