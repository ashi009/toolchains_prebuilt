#!/usr/bin/env bash
set -euo pipefail

tag="${1:-${GITHUB_REF_NAME}}"
version="${tag#v}"

module_version=$(sed -nE 's/^[[:space:]]*version = "([^"]+)",$/\1/p' MODULE.bazel | head -n1)
if [[ "${module_version}" != "${version}" ]]; then
  echo "Tag ${tag} does not match MODULE.bazel version ${module_version}" >&2
  exit 1
fi

asset="toolchains_prebuilt-${version}.tar.gz"
docs_asset="toolchains_prebuilt-${version}.docs.tar.gz"

git archive --format=tar.gz --prefix="toolchains_prebuilt-${version}/" -o "${asset}" "${tag}"

bazel build //docs:all >&2
bazel_bin=$(bazel info bazel-bin 2>/dev/null)
tar -czf "${docs_asset}" -C "${bazel_bin}" docs

cat <<EOF
## Using Bzlmod

Add to your \`MODULE.bazel\`:

\`\`\`starlark
bazel_dep(name = "toolchains_prebuilt", version = "${version}")
\`\`\`
EOF
