"""Executable rule exposing a prebuilt binary with preserved layout and runfiles."""

def _rel_path(ctx, f):
    if f.is_source and f.owner.repo_name == ctx.label.repo_name and f.owner.package == ctx.label.package:
        return f.owner.name
    path = f.short_path
    if path.startswith("../"):
        parts = path.split("/", 2)
        if len(parts) == 3:
            path = parts[2]
    if ctx.label.package and path.startswith(ctx.label.package + "/"):
        path = path[len(ctx.label.package) + 1:]
    if not path or path.startswith(".."):
        return f.basename
    return path

def _runfiles_path(ctx, f):
    if f.short_path.startswith("../"):
        return f.short_path[3:]
    return ctx.workspace_name + "/" + f.short_path

def _prebuilt_binary_impl(ctx):
    binary = ctx.file.executable
    prefix = ctx.attr.name + "_tree"

    exec_rel = _rel_path(ctx, binary)
    out = ctx.actions.declare_file(prefix + "/" + exec_rel)

    has_siblings = False
    for f in ctx.files.files:
        if f != binary:
            has_siblings = True
            break

    exec_lower = exec_rel.lower()
    is_windows_bin = exec_lower.endswith(".exe") or exec_lower.endswith(".bat") or exec_lower.endswith(".cmd")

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

    all_files = depset([binary], transitive = [depset(ctx.files.files)])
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
