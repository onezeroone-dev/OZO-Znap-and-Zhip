#!/usr/bin/env bats
# ozo-rpmbuild.json: the build configuration that the central build script,
# ozo-rpmbuild.py in the OZO-RPMBuild repository, reads from this clone. The
# script itself and its tests live there; this file checks only that the
# configuration here parses, uses only the keys the script knows, and names
# only regular files that git tracks (in a copy with no .git, only that they
# exist). The same file is in every package repository that has an
# ozo-rpmbuild.json.
# Needs python3. Run: bats tests/unit

setup() {
    ROOT="$(cd "${BATS_TEST_DIRNAME}/../.." && pwd)"
}

@test "ozo-rpmbuild.json parses and names only tracked regular files" {
    # A missing python3 fails the test rather than skipping it
    command -v python3 > /dev/null || { echo "python3 is not installed; it is required for this test" >&2; return 1; }
    run python3 -I - "${ROOT}" <<'PY'
import json, os, subprocess, sys
from pathlib import PurePosixPath

root = sys.argv[1]
with open(os.path.join(root, "ozo-rpmbuild.json"), encoding="utf-8") as handle:
    config = json.load(handle)
if not isinstance(config, dict):
    sys.exit("the top level must be an object")
unknown = sorted(set(config) - {"files", "rpmlintrc"})
if unknown:
    sys.exit(f"unknown keys: {', '.join(unknown)}")
files = config.get("files")
if not isinstance(files, list) or not files:
    sys.exit("'files' must be a non-empty list")
if len(set(files)) != len(files):
    sys.exit("'files' names a file more than once")
paths = list(files) + ([config["rpmlintrc"]] if "rpmlintrc" in config else [])
inside = subprocess.run(["git", "-C", root, "rev-parse", "--is-inside-work-tree"],
                        stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, universal_newlines=True)
tracked = None
if inside.returncode == 0 and inside.stdout.strip() == "true":
    tracked = set(subprocess.run(["git", "-C", root, "ls-files", "-z"], stdout=subprocess.PIPE, check=True,
                                 universal_newlines=True).stdout.split("\0"))
bad = []
for path in paths:
    if not isinstance(path, str) or not path or "\\" in path or PurePosixPath(path).is_absolute() \
            or ".." in PurePosixPath(path).parts:
        bad.append(f"{path!r}: not a relative path with forward slashes")
    elif os.path.islink(os.path.join(root, path)) or not os.path.isfile(os.path.join(root, path)):
        bad.append(f"{path}: not a regular file")
    elif tracked is not None and path not in tracked:
        bad.append(f"{path}: not tracked by git")
if bad:
    sys.exit("\n".join(bad))
print(f"ok: {len(paths)} files")
PY
    echo "${output}"
    [ "${status}" -eq 0 ]
}
