"""Executable rule exposing a prebuilt binary with preserved runfiles."""

def _runfiles_path(ctx, f):
    if f.short_path.startswith("../"):
        return f.short_path[3:]
    return ctx.workspace_name + "/" + f.short_path

def _prebuilt_binary_impl(ctx):
    binary = ctx.file.executable
    out = ctx.actions.declare_file(ctx.attr.name + "/" + binary.basename)
    has_siblings = any([f != binary for f in ctx.files.files])
    is_windows_bin = binary.extension.lower() in ("exe", "bat", "cmd")

    if has_siblings and not is_windows_bin:
        escaped_rf = _runfiles_path(ctx, binary).replace("'", "'\"'\"'")
        ctx.actions.write(
            output = out,
            content = """#!/bin/sh
set -eu
rel='{rel}'
if [ -e "$0.runfiles/$rel" ]; then
  exec "$0.runfiles/$rel" "$@"
elif [ -n "${{RUNFILES_DIR:-}}" ] && [ -e "${{RUNFILES_DIR}}/$rel" ]; then
  exec "${{RUNFILES_DIR}}/$rel" "$@"
elif [ -n "${{TEST_SRCDIR:-}}" ] && [ -e "${{TEST_SRCDIR}}/$rel" ]; then
  exec "${{TEST_SRCDIR}}/$rel" "$@"
else
  echo "prebuilt_binary: cannot locate runfile $rel" >&2
  exit 1
fi
""".format(rel = escaped_rf),
            is_executable = True,
        )
    else:
        ctx.actions.symlink(
            output = out,
            target_file = binary,
            is_executable = True,
        )

    all_files = depset([binary] + ctx.files.files)
    return [
        DefaultInfo(
            executable = out,
            files = depset([out]),
            runfiles = ctx.runfiles(transitive_files = all_files),
        ),
    ]

prebuilt_binary = rule(
    implementation = _prebuilt_binary_impl,
    attrs = {
        "executable": attr.label(
            allow_single_file = True,
            mandatory = True,
        ),
        "files": attr.label_list(
            allow_files = True,
            default = [],
        ),
    },
    executable = True,
)
