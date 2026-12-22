#!/usr/bin/env bats
# ozo-debbuild.json and debian/: the build configuration that the central
# build script, ozo-debbuild.py in the OZO-DEBBuild repository, reads from
# this clone. The script itself and its tests live there; this file checks
# only that the configuration here parses, uses only the keys the script
# knows, and names only regular files that git tracks (in a copy with no .git,
# only that they exist), and that debian/ agrees with the RPM spec and with
# what the script requires: the changelog's top entry has the spec's name and
# version and the distribution trixie, the source format is 3.0 (native), and
# debian/rules is executable. The same file is in every package repository
# that has an ozo-debbuild.json.
# Needs python3. Run: bats tests/unit

setup() {
    ROOT="$(cd "${BATS_TEST_DIRNAME}/../.." && pwd)"
}

# Print the value of a field ("Name" or "Version") in the repository's only spec file
spec_field() {
    local specs=("${ROOT}"/*.spec)
    [ "${#specs[@]}" -eq 1 ] && [ -f "${specs[0]}" ] || { echo "expected exactly one .spec file in ${ROOT}" >&2; return 1; }
    sed -n "s/^${1}: *//p" "${specs[0]}" | head -n 1
}

# Set CL_NAME, CL_VERSION and CL_DISTRIBUTION from the top line of debian/changelog
read_changelog_top() {
    local line pattern='^([a-z0-9][a-z0-9+.-]+) \(([^)]+)\) ([^;]+);'
    line="$(head -n 1 "${ROOT}/debian/changelog")"
    [[ "${line}" =~ ${pattern} ]] || { echo "debian/changelog's first line is not 'NAME (VERSION) DISTRIBUTION; ...': ${line}" >&2; return 1; }
    CL_NAME="${BASH_REMATCH[1]}"
    CL_VERSION="${BASH_REMATCH[2]}"
    CL_DISTRIBUTION="${BASH_REMATCH[3]}"
}

@test "ozo-debbuild.json parses and names only tracked regular files outside debian/" {
    # A missing python3 fails the test rather than skipping it
    command -v python3 > /dev/null || { echo "python3 is not installed; it is required for this test" >&2; return 1; }
    run python3 -I - "${ROOT}" <<'PY'
import json, os, subprocess, sys
from pathlib import PurePosixPath

root = sys.argv[1]
with open(os.path.join(root, "ozo-debbuild.json"), encoding="utf-8") as handle:
    config = json.load(handle)
if not isinstance(config, dict):
    sys.exit("the top level must be an object")
unknown = sorted(set(config) - {"files"})
if unknown:
    sys.exit(f"unknown keys: {', '.join(unknown)}")
files = config.get("files")
if not isinstance(files, list) or not files:
    sys.exit("'files' must be a non-empty list")
if len(set(files)) != len(files):
    sys.exit("'files' names a file more than once")
inside = subprocess.run(["git", "-C", root, "rev-parse", "--is-inside-work-tree"],
                        stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, universal_newlines=True)
tracked = None
if inside.returncode == 0 and inside.stdout.strip() == "true":
    tracked = set(subprocess.run(["git", "-C", root, "ls-files", "-z"], stdout=subprocess.PIPE, check=True,
                                 universal_newlines=True).stdout.split("\0"))
bad = []
for path in files:
    if not isinstance(path, str) or not path or "\\" in path or PurePosixPath(path).is_absolute() \
            or ".." in PurePosixPath(path).parts:
        bad.append(f"{path!r}: not a relative path with forward slashes")
    elif PurePosixPath(path).parts[0] == "debian":
        bad.append(f"{path}: under debian/, which is always copied whole")
    elif os.path.islink(os.path.join(root, path)) or not os.path.isfile(os.path.join(root, path)):
        bad.append(f"{path}: not a regular file")
    elif tracked is not None and path not in tracked:
        bad.append(f"{path}: not tracked by git")
if bad:
    sys.exit("\n".join(bad))
print(f"ok: {len(files)} files")
PY
    echo "${output}"
    [ "${status}" -eq 0 ]
}

@test "debian/changelog's top entry has the spec's name and version" {
    local name version
    name="$(spec_field Name)"
    version="$(spec_field Version)"
    [ -n "${name}" ] && [ -n "${version}" ] || { echo "no Name: or Version: line in the spec" >&2; return 1; }
    read_changelog_top
    echo "spec: ${name} ${version}; debian/changelog: ${CL_NAME} ${CL_VERSION}"
    [ "${CL_NAME}" = "${name}" ]
    [ "${CL_VERSION}" = "${version}" ]
}

@test "debian/changelog's top entry is for trixie" {
    read_changelog_top
    echo "distribution: ${CL_DISTRIBUTION}"
    [ "${CL_DISTRIBUTION}" = "trixie" ]
}

@test "debian/source/format is 3.0 (native)" {
    run cat "${ROOT}/debian/source/format"
    echo "${output}"
    [ "${status}" -eq 0 ]
    [ "${output}" = "3.0 (native)" ]
    # One line only: nothing after the format
    [ "$(grep -c '' "${ROOT}/debian/source/format")" -eq 1 ]
}

@test "debian/rules is executable in git" {
    local inside entry
    inside="$(git -C "${ROOT}" rev-parse --is-inside-work-tree 2> /dev/null || true)"
    if [ "${inside}" = "true" ]
    then
        # In a clone, the mode git records is what every checkout and archive gets
        entry="$(git -C "${ROOT}" ls-files -s -- debian/rules)"
        echo "git: ${entry}"
        [ "${entry%% *}" = "100755" ]
    else
        # In a copy with no .git (for example one made by the lab's sync script, which sets modes from git), the file's own mode
        [ -f "${ROOT}/debian/rules" ] && [ -x "${ROOT}/debian/rules" ]
    fi
}
