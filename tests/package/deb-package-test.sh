#!/bin/bash
# Debian package test for ozo-znap-and-zhip: build the .deb from this tree in a
# throwaway Debian 13 container (podman) as an unprivileged user, lint it with
# lintian (no errors and no warnings allowed), install it with its
# dependencies, check modes, ownership and configuration files (conffiles),
# change it the way an operator would, run the script once, remove it (the
# operator's files stay), reinstall (they're kept), purge, then install fresh
# and purge cleanly.
#
# Debian's contrib component is turned on in the container, because the
# package depends on zfsutils-linux, which is in contrib. Recommended packages
# aren't installed (zfs-dkms would build a kernel module).
#
# Usage, from the root of this tree on a machine with podman, such as the OZO
# Linux Lab AlmaLinux VM:
#   OZO_ZZ_PACKAGE_TEST=1 [OZO_DEBBUILD_PY=/path/to/OZO-DEBBuild/ozo-debbuild.py] \
#       bash tests/package/deb-package-test.sh
# OZO_DEBBUILD_PY (optional) is the path of the central build script,
# ozo-debbuild.py, in a clone of OZO-DEBBuild; the package is then built with
# ozo-debbuild.py --no-sign --topdir. Without it, the test stages the same
# files (ozo-debbuild.json's list and debian/) and runs dpkg-buildpackage
# itself, and says so. A path that is set but isn't a file fails the test.
# Set OZO_DEB_IMAGE to use another image (default docker.io/library/debian:13).
#
# Nothing is installed on the machine running podman; inside the container
# the script is called again with --in-container, and refuses that anywhere
# but in a podman container. The pulled image is left in place.
# Exit status: 0 when every check passes, 1 otherwise.

set -uo pipefail

NAME="ozo-znap-and-zhip"
BUILDUSER="ozotest-zz-deb"
CONFDIR="/etc/${NAME}.conf.d"
CRONFILE="/etc/cron.d/${NAME}"
SCRIPTFILE="/usr/sbin/${NAME}.sh"
DOCDIR="/usr/share/doc/${NAME}"
EXAMPLE="${CONFDIR}/${NAME}-host.conf.example"
FAIL=0
PASSED=0

check() {
    # check DESCRIPTION COMMAND...: run COMMAND and report PASS or FAIL
    local DESCRIPTION="${1}"
    shift
    if "$@"; then
        echo "PASS ${DESCRIPTION}"
        PASSED=$((PASSED + 1))
    else
        echo "FAIL ${DESCRIPTION}"
        FAIL=1
    fi
}
# shellcheck disable=SC2317  # called through check
quietly() { "$@" > /tmp/ozotest-cmd.log 2>&1 || { cat /tmp/ozotest-cmd.log; return 1; }; }
# shellcheck disable=SC2317  # called through check
mode_is() { [[ "$(stat -c '%a:%U:%G' -- "${1}")" == "${2}" ]]; }
# shellcheck disable=SC2317  # called through check
is_installed() { [[ "$(dpkg-query -W -f='${db:Status-Status}' "${NAME}" 2> /dev/null)" == "${1}" ]]; }
# shellcheck disable=SC2317  # called through check
conffiles_are() { [[ "$(dpkg-query -W -f='${Conffiles}\n' "${NAME}" | awk 'NF { print $1 }' | LC_ALL=C sort | tr '\n' ' ')" == "${1}" ]]; }
# shellcheck disable=SC2317  # called through check
is_installed_pkg() { [[ "$(dpkg-query -W -f='${db:Status-Status}' "${1}" 2> /dev/null)" == "installed" ]]; }
# shellcheck disable=SC2317  # called through check
is_purged() { [[ "$(dpkg-query -W -f='${db:Status-Status}' "${NAME}" 2> /dev/null)" =~ ^(not-installed)?$ ]]; }
# shellcheck disable=SC2317  # called through check
nothing_matches() { local PATTERN; for PATTERN in "$@"; do compgen -G "${PATTERN}" > /dev/null && return 1; done; return 0; }
die() { echo "FAIL ${*}" >&2; exit 1; }

# Build the package as BUILDUSER from a copy of /src/new; print the work folder holding the results
build_package() {
    local HOME_DIR="/home/${BUILDUSER}" VERSION WORK FILE FILES
    useradd --create-home --shell /bin/bash "${BUILDUSER}" || die "creating the build user"
    cp -a /src/new "${HOME_DIR}/src" || die "copying the tree"
    chown -R "${BUILDUSER}:" "${HOME_DIR}/src" || die "giving the tree to the build user"
    VERSION="$(dpkg-parsechangelog -l "${HOME_DIR}/src/debian/changelog" -S Version)" || die "reading debian/changelog"
    WORK="${HOME_DIR}/top/build/${NAME}_${VERSION}"
    if [[ -f /src/ozo-debbuild.py ]]; then
        # The central build script, unsigned, into a scratch build tree
        runuser -u "${BUILDUSER}" -- python3 -I /src/ozo-debbuild.py --clone-dir "${HOME_DIR}/src" \
            --topdir "${HOME_DIR}/top" --no-sign > /tmp/build.log 2>&1 \
            || { cat /tmp/build.log >&2; die "ozo-debbuild.py builds the package"; }
        echo "PASS ozo-debbuild.py builds the package" >&2
    else
        # No build script given: stage what ozo-debbuild.py stages (the listed files and debian/) and build the same way
        echo "NOTE OZO_DEBBUILD_PY not set: building with dpkg-buildpackage directly, not ozo-debbuild.py" >&2
        FILES="$(python3 -I -c 'import json, sys; print("\n".join(json.load(open(sys.argv[1]))["files"]))' \
            "${HOME_DIR}/src/ozo-debbuild.json")" || die "reading ozo-debbuild.json"
        runuser -u "${BUILDUSER}" -- mkdir -p "${WORK}/${NAME}-${VERSION}" || die "creating the work folder"
        while IFS= read -r FILE; do
            (cd "${HOME_DIR}/src" && runuser -u "${BUILDUSER}" -- cp --parents -p -- "${FILE}" "${WORK}/${NAME}-${VERSION}/") \
                || die "staging ${FILE}"
        done <<< "${FILES}"
        runuser -u "${BUILDUSER}" -- cp -a "${HOME_DIR}/src/debian" "${WORK}/${NAME}-${VERSION}/" || die "staging debian/"
        (cd "${WORK}/${NAME}-${VERSION}" && runuser -u "${BUILDUSER}" -- env LC_ALL=C.UTF-8 \
            dpkg-buildpackage --build=source,all --no-sign) > /tmp/build.log 2>&1 \
            || { cat /tmp/build.log >&2; die "dpkg-buildpackage builds the package"; }
        echo "PASS dpkg-buildpackage builds the package" >&2
    fi
    echo "${WORK}"
}

in_container() {
    local WORK VERSION DEB LINT RC
    [[ -f /run/.containerenv ]] || die "--in-container is only for a podman container; run this script without it"
    export DEBIAN_FRONTEND=noninteractive
    # zfsutils-linux is in Debian's contrib component
    sed -i 's/^Components: main$/Components: main contrib/' /etc/apt/sources.list.d/debian.sources \
        || die "turning on contrib"
    apt-get -qq update > /dev/null || die "apt-get update"
    apt-get -qq install -y --no-install-recommends build-essential dpkg-dev debhelper lintian python3 git > /dev/null \
        || die "installing the build tools"

    # --- Build and lint ---
    WORK="$(build_package)" || exit 1
    PASSED=$((PASSED + 1))
    VERSION="$(dpkg-parsechangelog -l "/home/${BUILDUSER}/src/debian/changelog" -S Version)"
    DEB="${WORK}/${NAME}_${VERSION}_all.deb"
    check "the .deb, .dsc and .changes were built" test -f "${DEB}" -a -f "${WORK}/${NAME}_${VERSION}.dsc" \
        -a -f "${WORK}/${NAME}_${VERSION}_all.changes"
    LINT="$(runuser -u "${BUILDUSER}" -- lintian --fail-on error,warning "${WORK}/${NAME}_${VERSION}_all.changes" 2>&1)"
    RC=$?
    while IFS= read -r LINE; do [[ -n "${LINE}" ]] && echo "lintian: ${LINE}"; done <<< "${LINT}"
    check "lintian exits 0 with --fail-on error,warning" test "${RC}" -eq 0
    check "lintian reports no E: or W: tags" test -z "$(grep -E '^(E|W): ' <<< "${LINT}")"
    install -d -m 0755 /tmp/ozotest-zz-pkgs || die "creating the package folder"
    install -m 0644 "${DEB}" /tmp/ozotest-zz-pkgs/new.deb || die "copying the .deb"
    DEB=/tmp/ozotest-zz-pkgs/new.deb

    # --- Install with its dependencies ---
    check "the package installs with its dependencies" quietly apt-get -qq install -y --no-install-recommends "${DEB}"
    check "the package is installed" is_installed installed
    check "the installed version is ${VERSION}" test "$(dpkg-query -W -f='${Version}' "${NAME}")" = "${VERSION}"
    check "zfsutils-linux came in as a dependency" is_installed_pkg zfsutils-linux
    check "script is 0700 root:root" mode_is "${SCRIPTFILE}" 700:root:root
    check "the new script is installed" grep -qx "# Version    : ${VERSION}" "${SCRIPTFILE}"
    check "conf.d is 0750 root:root" mode_is "${CONFDIR}" 750:root:root
    check "cron file is 0644 root:root" mode_is "${CRONFILE}" 644:root:root
    check "example is 0644 root:root" mode_is "${EXAMPLE}" 644:root:root
    check "documentation directory is 0755 root:root" mode_is "${DOCDIR}" 755:root:root
    check "copyright file installed" mode_is "${DOCDIR}/copyright" 644:root:root
    check "the changelog is debian/changelog, not CHANGELOG.md" sh -c "zcat ${DOCDIR}/changelog.gz | head -n 1 | grep -q '^${NAME} (${VERSION}) '"
    check "README.md and CHANGELOG.md installed as documentation" sh -c "ls ${DOCDIR}/README.md* ${DOCDIR}/CHANGELOG.md* > /dev/null"
    check "conffiles are exactly the cron file and the example" conffiles_are "${CRONFILE} ${EXAMPLE} "
    check "dpkg --verify is clean" test -z "$(dpkg --verify "${NAME}")"

    # --- Change it as an operator would, and run it once ---
    sed -i 's/^00 05/30 02/' "${CRONFILE}"
    # The .invalid domain never resolves, so the job stops at the SSH check
    printf 'SSHPORT=22\nSUSER="root"\nSHOSTFQDN="ozotest-zz-nohost.invalid"\nSZPOOL="ozotest-zz-nopool"\nSZVOL="vol"\nSCOMPRESSION="on"\nSDEDUP="off"\nSVOLBLOCKSIZE="64k"\nSSIZE="64M"\nSHISTORY=2\nDZPOOL="ozotest-zz-nopool"\nDHISTORY=2\n' > "${CONFDIR}/host.conf"
    chmod 0644 "${CONFDIR}/host.conf"
    "${SCRIPTFILE}" < /dev/null > /dev/null 2>&1
    RC=$?
    check "the installed script exits 1 when the source can't be reached" test "${RC}" -eq 1
    check "dpkg --verify shows only the operator's cron change" \
        test "$(dpkg --verify "${NAME}" | awk '{ print $NF }')" = "${CRONFILE}"

    # --- Remove (not purge): configuration stays ---
    check "the package removes" quietly apt-get -qq remove -y "${NAME}"
    check "removed, configuration kept (dpkg status config-files)" is_installed config-files
    check "script removed" test ! -e "${SCRIPTFILE}"
    check "the operator's cron schedule stays" grep -q '^30 02 ' "${CRONFILE}"
    check "the example stays" test -f "${EXAMPLE}"
    check "the operator's job file stays" test -f "${CONFDIR}/host.conf"

    # --- Reinstall: the operator's changes are kept ---
    check "the package reinstalls" quietly apt-get -qq install -y --no-install-recommends "${DEB}"
    check "the operator's cron schedule is kept" grep -q '^30 02 ' "${CRONFILE}"
    check "no .dpkg-dist or .dpkg-new files" nothing_matches "/etc/cron.d/*.dpkg-*" "${CONFDIR}/*.dpkg-*"
    check "conf.d is still 0750 root:root" mode_is "${CONFDIR}" 750:root:root

    # --- Purge: the package's files go, the operator's own file stays ---
    check "the package purges" quietly apt-get -qq purge -y "${NAME}"
    check "purged (dpkg keeps no record of it)" is_purged
    check "the cron file is removed" nothing_matches "${CRONFILE}*"
    check "the example is removed" test ! -e "${EXAMPLE}"
    check "the operator's job file is left in place" test -f "${CONFDIR}/host.conf"
    rm -rf -- "${CONFDIR}"

    # --- Fresh install, verify, clean purge ---
    check "fresh install" quietly apt-get -qq install -y --no-install-recommends "${DEB}"
    check "fresh conf.d is 0750 root:root" mode_is "${CONFDIR}" 750:root:root
    check "fresh script is 0700 root:root" mode_is "${SCRIPTFILE}" 700:root:root
    check "fresh dpkg --verify is clean" test -z "$(dpkg --verify "${NAME}")"
    check "the cron schedule is the shipped 05:00" grep -q '^00 05 ' "${CRONFILE}"
    check "clean purge" quietly apt-get -qq purge -y "${NAME}"
    check "purge leaves no conf.d" test ! -e "${CONFDIR}"
    check "purge leaves no cron file" nothing_matches "${CRONFILE}*"
    check "purge leaves no script" test ! -e "${SCRIPTFILE}"
    check "purge leaves no documentation directory" test ! -e "${DOCDIR}"

    if [[ "${FAIL}" -eq 0 ]]; then
        echo "All ${PASSED} Debian package checks passed."
    else
        echo "Some Debian package checks failed (${PASSED} passed)."
    fi
    exit "${FAIL}"
}

main() {
    local HERE IMAGE="${OZO_DEB_IMAGE:-docker.io/library/debian:13}"
    local -a MOUNTS
    if [[ "${1:-}" == "--in-container" ]]; then
        in_container
    fi
    [[ "${OZO_ZZ_PACKAGE_TEST:-}" == "1" ]] || die "set OZO_ZZ_PACKAGE_TEST=1 to run the package test (it builds and installs a package in a container)"
    command -v podman > /dev/null || die "podman is required"
    HERE="$(cd "$(dirname -- "${0}")/../.." && pwd)"
    MOUNTS=(-v "${HERE}:/src/new:ro,Z")
    if [[ -n "${OZO_DEBBUILD_PY:-}" ]]; then
        [[ -f "${OZO_DEBBUILD_PY}" ]] || die "OZO_DEBBUILD_PY is set but isn't a file: '${OZO_DEBBUILD_PY}'"
        MOUNTS+=(-v "$(cd "$(dirname -- "${OZO_DEBBUILD_PY}")" && pwd)/$(basename -- "${OZO_DEBBUILD_PY}"):/src/ozo-debbuild.py:ro,Z")
    else
        echo "NOTE OZO_DEBBUILD_PY not set: the package is built with dpkg-buildpackage directly"
    fi
    echo "== ${IMAGE}"
    podman run --rm "${MOUNTS[@]}" "${IMAGE}" bash /src/new/tests/package/deb-package-test.sh --in-container
}

main "$@"
