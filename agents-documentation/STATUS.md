# Status: resume here

Last handoff: 2026-12-21 (Debian package tests added 2026-12-22; 2.1.0 prepared 2026-12-22)

**Contesta's official pre-release run (2026-12-22): Green.** unit 81/81, RPM 37/37 (EL10), Debian 46/46 with and without OZO_DEBBUILD_PY. `dpkg-parsechangelog` and `rpmspec -P` clean; built packages report 2.1.0 and GPL-3.0-only. Commela (final wording) and Lawra (licence switch, LICENSE hash checked against a gnu.org capture) reviewed the same day: no blockers.

## 2026-12-22: 2.1.0 prepared; **released 2026-12-22** ([v2.1.0](https://github.com/onezeroone-dev/OZO-Znap-and-Zhip/releases/tag/v2.1.0), PR #4, 058dfce)

Linny prepared **2.1.0** on `development` (uncommitted; the consultant
commits, merges and tags). The human approved the version and the licence
switch. Script behaviour unchanged since 2.0.1.

- **Licence: GPL-3.0-only** from 2.1.0 (past releases keep GPL-2.0-only).
  `LICENSE` is the unmodified GPL-3.0 text (sha256 `3972dc97...6986`;
  gnu.org was unreachable from the workstation, WSL and the lab VM, so it
  came from Debian 13's `base-files` `/usr/share/common-licenses/GPL-3`,
  `dpkg -V` clean, which matches OZO-DEBBuild's LICENSE and AlmaLinux's
  GNU `COPYING` files byte for byte). Script header and SPDX line, spec
  `License: GPL-3.0-only`, `debian/copyright` `License: GPL-3`, README
  License (sections 15 and 16).
- **Version 2.1.0:** spec `Version:` and `%changelog`, script header,
  `debian/changelog` (2.1.0, trixie), CHANGELOG.md (2.1.0, 2026-12-22).
- **Tests, ozo-lab-alma10, 2026-12-22:** unit 81/81, 0 skips; RPM package
  test (1.0.0 to 2.1.0 on the EL10 host) 37/37; Debian package test 46/46
  with and without `OZO_DEBBUILD_PY`; EL9 build only (`almalinux:9`
  container, `ozo-rpmbuild.py --no-sign`): exit 0. rpmlint: EL9 (1.11)
  warns `invalid-license GPL-3.0-only` (warning only; no filter added),
  EL10 (2.8.0) accepts it.
- Still to do: commit, merge-release v2.1.0 (release notes must say the
  licence changed), then the human builds and signs the RPMs and the DEB.
  Commela's final README pass comes first.

Version **2.0.0** was released on 2026-12-07 ([v2.0.0](https://github.com/onezeroone-dev/OZO-Znap-and-Zhip/releases/tag/v2.0.0); PR #2, 966b4c8). It
was prepared as 1.0.1; the human renumbered it 2.0.0 on 2026-12-07 (D7) to
mark the size of the rework. Existing configurations keep working.

## 2026-12-21: RPM builds moved to the central ozo-rpmbuild.py

The human decided (OZO-RPMBuild DECISIONS.md D3) that one script,
`ozo-rpmbuild.py` in the private OZO-RPMBuild repository, builds every OZO
package. This repo's `ozo-rpmbuild.sh` and its build-script bats tests are
gone; `ozo-rpmbuild.json` (tarball files and rpmlintrc) is all that is left
here, checked by `tests/unit/ozo-rpmbuild-json.bats` (needs python3). The
package test now needs `OZO_RPMBUILD_PY` set to the path of
`ozo-rpmbuild.py`, and fails without it. Build on a host:
`./ozo-rpmbuild.py --clone-dir ~/Git/OZO-Znap-and-Zhip` from the OZO-RPMBuild clone,
on a clean `main` level with `origin/main`. **Merge order:** `main` must
carry `ozo-rpmbuild.json` before the central script can build it; no
release is needed for that, so it can ride along with the next one.

**2026-12-22, Debian 13 package (Linny):** `debian/` and `ozo-debbuild.json`
(committed 2026-12-21) now have tests: `tests/unit/ozo-debbuild-json.bats`
(unit suite 81/81 on ozo-lab-alma10) and the opt-in Debian package test
`OZO_ZZ_PACKAGE_TEST=1 bash tests/package/deb-package-test.sh` (46/46 in a `debian:13` container, with and without
`OZO_DEBBUILD_PY`). README has a Debian 13 install section (marked "coming":
the APT repository at `https://repositories.onezeroone.dev/deb` isn't live
yet) and the new test commands; CHANGELOG has an Unreleased line. Needs Debian's `contrib` (zfsutils-linux). Details:
KNOWLEDGE.md, "Building the DEB". **Merge order:** `main` needs `debian/`
and `ozo-debbuild.json` before `ozo-debbuild.py` can build a signed package.

- **2026-12-06 cycle (D2, D3):** review, first test suite, every confirmed
  bug and PaulBlart's security items fixed; pruning works as documented
  (upgrade warning first in CHANGELOG.md and the README). Reviews:
  [CODE](REVIEW-2026-12-06-CODE.md), [SECURITY](REVIEW-2026-12-06-SECURITY.md),
  [LICENCE](REVIEW-2026-12-06-LICENCE.md), [TESTS](REVIEW-2026-12-06-TESTS.md).
- **2026-12-07, the human's decisions:** log tag `ozo-znap-and-zhip` (D4);
  behaviour confirmed: zvols only, own snapshots only, received copies
  read-only and never mounted (D5); ZZ-2, an unprivileged source user with
  `zfs allow`, `snapshot_limit` and a forced-command guard that lives in the
  README (D6; script unchanged, nothing new shipped). PaulBlart reviewed ZZ-2:
  **fit to release**, no way past the guard; his Z1-Z3 follow-ups are done.
  Commela did the docs pass.

**Contesta's official run (2026-12-07): Green and sound.** Unit 87/87 on
AlmaLinux 10, Debian 13 and a clean non-root `debian:13` container; ZFS
integration 11/11 in both directions (Alma target and Debian source, and
the reverse with SELinux enforcing); package test 33/33 (1.0.0 to the new
build). Guard mutation checks: 11 of 12 killed (the survivor, `eval` in
place of `"$@"`, is harmless while the character filter holds). After the
renumbering the consultant reran the package test (33/33) and Linny the
units (87/87, both VMs); the build test now reads the version from the
spec. Commands: README "Testing" and KNOWLEDGE.md.

## Blocker

None. The RPM build waits on the human (step 1).

## Next steps

- **Linny, next cycle (Contesta's gaps, 2026-12-22):** a licence-agreement unit test (spec `License:` equals each script's SPDX line; `debian/copyright` says `GPL-3` and names common-licenses/GPL-3; LICENSE is version 3). Optional: the RPM lifecycle test checks the installed version.
0. **2.0.1 released 2026-12-07** ([v2.0.1](https://github.com/onezeroone-dev/OZO-Znap-and-Zhip/releases/tag/v2.0.1), PR #3). Built and published by the human on 2026-12-07; the 2.0.0 RPMs were removed from the public server as superseded. The human builds by pulling `main` and running `./ozo-rpmbuild.sh`.
   **2.0.1 (2026-12-07, D8):** the published 2.0.0 RPM had 0775
   `/usr/share/doc/ozo-znap-and-zhip` and `/usr/share/licenses/ozo-znap-and-zhip`, caused by the build
   hosts' deliberate default ACL on `/srv/rpmbuild`. Fixed with
   `%defattr(-,root,root,0755)`; `ozo-rpmbuild.sh` now also lints the built
   RPM (filters in `ozo-znap-and-zhip.rpmlintrc`, each deliberate); the package test
   applies a default ACL as a regression test. **Contesta 2026-12-07: Green
   and sound**: unit 91/91 on ozo-lab-alma10 and ozo-lab-debian13,
   package test 37/37 on EL10 (needs ZFS on the host, so EL10 only); the tests fail on 2.0.0 and on 2.0.1 without `%defattr`;
   the built-RPM lint stops the build before signing.
0b. **Done 2026-12-22 (2.1.0):** licence moved to GPL-3.0-only. EL10's rpmlint 2.8.0 accepts `GPL-3.0-only` (no warning); EL9's rpmlint 1.11, which predates SPDX names, warns `W: invalid-license GPL-3.0-only`, a warning that doesn't stop `ozo-rpmbuild.py`; no rpmlintrc filter added. See the 2.1.0 section above.
1. **Done 2026-12-07:** the human built the 2.0.0 RPMs on both RPMBuild VMs (pull `main`, `./ozo-rpmbuild.sh`; not from a release tarball) and published them.
2. Later, optional: a GitHub security advisory for 1.0.0's weaknesses after
   the release (Lawra's L-5; ozo-mariadb-backup's draft is a template).

## Done but unverified

- (Closed 2026-12-22: the 2026-12-12 repo-rename commits are now covered by the bats unit suite, run on ozo-lab-alma10 for 2.1.0.)
- The central `ozo-rpmbuild.py` on the real EL9 and EL10 build hosts,
  including signing (tested with a throwaway key only).
- RPM upgrade on EL9 (no EL9 machine with ZFS; EL10 only).
- The unprivileged-source setup on EL9 and on ZFS older than 2.2. The
  README's reserve-dataset advice is standard ZFS, not tested here.

## Open questions

None.
