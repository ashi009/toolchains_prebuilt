# How to Contribute

## Formatting

Starlark files should be formatted by buildifier.
We suggest using a pre-commit hook to automate this.
First [install pre-commit](https://pre-commit.com/#installation),
then run

```shell
pre-commit install
```

Otherwise later tooling on CI will yell at you about formatting/linting violations.

## Updating BUILD files

Some targets are generated from sources.
Currently this is just the `bzl_library` targets.
Run `bazel run //:gazelle` to keep them up-to-date.

## Using this as a development dependency of other rules

You'll commonly find that you develop in another workspace, such as
some other ruleset that depends on `toolchains_prebuilt`, or in a nested
workspace in the `e2e/smoke` folder.

To always tell Bazel to use this directory rather than some release
artifact or a version fetched from the internet, include this in the
`MODULE.bazel` file.

```starlark
local_path_override(
    module_name = "toolchains_prebuilt",
    path = "path/to/toolchains_prebuilt",
)
```

This means that any usage of `@toolchains_prebuilt` on your system will point to this folder.

## Releasing

To create a release, tag the commit on `main` and push the tag matching `v*.*.*`:

```sh
git fetch
git tag v0.2.0 origin/main
git push origin v0.2.0
```

GitHub Actions (`.github/workflows/release.yml`) packages the release and docs tarballs and creates the GitHub release.
