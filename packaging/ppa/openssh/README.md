# OpenSSH 10.6p2 backport for resolute

This package is Ubuntu's development-series (`tenacious`)
`openssh 1:10.6p2-1ubuntu2` source, re-versioned for resolute with no source or
packaging change. It replaces the distro `openssh-client`, `openssh-server`,
and `openssh-sftp-server` (resolute ships `1:10.2p1-2ubuntu3.x`) and adds the
`openssh-common` package that the newer packaging splits out.

It is not ROCK 5B-specific and carries no hardware delta. It lives in
`ppa:yi-ding/ubuntu-rock-5b-experimental`, not the normal PPA, because it
replaces a distro package family on every host that enables the archive and
because of the GSS-API boundary below.

## What changes for an installed host

- **Version rule.** `1:10.6p2-1ubuntu2~rk1` sorts above every resolute
  `1:10.2p1` update and below `tenacious`'s own `1:10.6p2-1ubuntu2`, so a later
  release upgrade still moves forward.
- **No security pocket.** Ubuntu's resolute security updates stay on `10.2p1`
  and never reach this package. Re-cut it when `tenacious` (or a later series)
  publishes a newer `openssh`; the re-cut trigger is a newer
  `getPublishedSources` entry for the primary archive, not a resolute update.
- **GSS-API is gone.** Since Debian `1:10.4p1-5` the main packages build
  without GSS-API authentication and key exchange, which moved to a separate
  `openssh-gssapi` source. Resolute has no such source, and its
  `openssh-client-gssapi`/`openssh-server-gssapi` are empty packages whose
  `>=` dependency this backport still satisfies, so they would stay installed
  and silently stop providing Kerberos logins. Do not use this backport where
  that matters.
- **New package and file moves.** `ssh-keygen`, the PKCS#11 and FIDO helpers,
  and the documentation move to `openssh-common`; `openssh-server` no longer
  depends on `openssh-client`. `Breaks`/`Replaces`/`Conflicts` against
  `<< 1:10.3p1-6~` make apt upgrade the family together.
- **New host key.** The server `postinst` generates
  `/etc/ssh/ssh_host_mldsa44_ed25519_key` when the effective configuration
  lists it, which the default does.
- **`sshd_config` prompt.** `/etc/ssh/sshd_config` is managed by `ucf`. An
  untouched file is replaced silently. An edited one gets a three-way merge
  question on an interactive upgrade; with `--force-confold` it is kept and
  the new default is left beside it as `sshd_config.ucf-dist`.
- **Leftover GSS-API options.** `GSSAPI*` keywords are now a non-fatal
  `Unsupported option` message from both `ssh` and `sshd -t`. The old default
  `/etc/ssh/ssh_config` carried an active `GSSAPIAuthentication yes`; dpkg
  replaces that conffile when it is unmodified, so only a locally kept copy
  prints the message on every `ssh` invocation.
- **Behavior changes from upstream 10.3–10.6** are listed in the package's
  `NEWS.Debian`; the ones most likely to be noticed are weaker `Compression`
  (LZ77 dictionary coding disabled), rejection of `$` and `\` in command-line
  usernames, and the `scp -R` deprecation warning.

## Source identity

[`build-source-package.sh`](build-source-package.sh) downloads the three
`tenacious` source files from Launchpad and checks them against pinned SHA-256
digests before extraction:

- orig tar: `20e8db19f30863121a539f469012711ba9333cbcbc3bf6b3fd493308d77a7d61`;
- Debian tar: `147982737adf8fa5b47328e63e5cb958ae315a115d0221c049b96e586d10a5d2`;
- `.dsc`: `52ba51cdea0a617e76ce285e98d1544f70c72ddcbaf44e20db315205ac9e91c6`.

The pins are the trust anchor, because the Ubuntu uploader's key is not in the
local keyrings and `dpkg-source` therefore extracts with `--no-check`. They
were established on 2026-12-20 as follows:

- the `.dsc`'s own `Checksums-Sha256` match both tarballs (`dscverify
  --no-sig-check`);
- upstream's `openssh-10.6p2.tar.gz` carries a good signature from release key
  `7168B983815A5EEF59A4ADFD2A3F414E736060BA` (Damien Miller), using the keyring
  shipped as `debian/upstream/signing-key.asc`; and
- the unpacked upstream tarball and the unpacked `openssh_10.6p2.orig.tar.xz`
  are identical under `diff -rq`. The orig tarball is an xz repack, so the
  upstream signature cannot be checked against it directly.

The helper then prepends [`debian/changelog.entry`](debian/changelog.entry) and
builds the source package with `-nc`, so the packaging host does not need
`dh-runit` or the other build dependencies just to run `debian/rules clean` on
a tree it extracted a moment earlier.

Every build dependency of the `tenacious` packaging is satisfiable in resolute
as published; `dh-runit` comes from `universe`, which Launchpad PPA builds
enable by default.

## Build

Drive the helper through the packaging front door:

```bash
OUT=../rock-5b/build/openssh-10.6p2 \
  bash packaging/ppa/build-source-packages.sh openssh
```

For a local binary build, use a clean resolute container or chroot rather than
the board's own package set; the host lacks most of the build dependencies and
installing them needs root. Building from the generated `.dsc` in
`ubuntu:26.04` with `apt-get build-dep` and `dpkg-buildpackage -b` as an
unprivileged user reproduces what Launchpad does closely enough to catch a
resolute-specific failure before upload.

## Upload

```bash
debsign -k 0FDDE6BC55FF095DF2A92BB78F3025C4AA2228E6 \
  ../rock-5b/build/openssh-10.6p2/artifacts/openssh_10.6p2-1ubuntu2~rk1_source.changes
dput ppa:yi-ding/ubuntu-rock-5b-experimental \
  ../rock-5b/build/openssh-10.6p2/artifacts/openssh_10.6p2-1ubuntu2~rk1_source.changes
```

## Install on the board

The experimental archive is already an apt source on the board, so once the
binaries are Published an ordinary `apt upgrade` selects them. Upgrade from a
session that does not depend on the new `sshd` starting — the local console, or
an SSH session kept open while a second login is tested — and answer the
`sshd_config` question deliberately if the file was edited.

To stay on the distro package instead, pin the family:

```text
Package: openssh-client openssh-server openssh-sftp-server openssh-common ssh ssh-askpass-gnome openssh-tests
Pin: release o=LP-PPA-yi-ding-ubuntu-rock-5b-experimental
Pin-Priority: -1
```

## Evidence

**2026-12-20, on the board (`~rk1`).** An ordinary `apt` upgrade from the
experimental archive moved `openssh-client`, `openssh-server` and
`openssh-sftp-server` from `1:10.2p1-2ubuntu3.8` and added `openssh-common` at
20:19 PST; `dpkg` finished configuring the server at 20:37 PST. The board
rebooted at 21:41 PST. Checked on 2026-12-21: `ssh -V` reports
`OpenSSH_10.6p2 Ubuntu-1ubuntu2~rk1`, `ssh.service` has been active since that
boot and listens on port 22 over IPv4 and IPv6, the journal shows password
logins accepted on that boot, and `dpkg -V` reports no altered file in the
four packages. Public-key login, `scp`, `sftp` and port forwarding were not
checked on the board; the guest runs below cover them.

**2026-12-20, before installation (`~rk1`, on `tenacious`
`1:10.6p2-1ubuntu2`).** Everything below is build-host and KVM-guest evidence.

- **Source.** The helper verified the pinned files. A fresh `dpkg-source -x` of
  the signed `.dsc` applies all 30 quilt patches, and its `debian/` is
  identical to the `tenacious` source apart from `changelog`.
- **Local build.** From that `.dsc` in a clean `ubuntu:26.04` arm64 container
  (`apt-get build-dep` against resolute with updates and security, then
  `dpkg-buildpackage -b` as uid 1000; GCC 15.2.0, OpenSSL 3.5.5, debhelper
  13.31): exit 0, producing `openssh-common`, `openssh-client`,
  `openssh-server`, `openssh-sftp-server`, `openssh-tests`, `ssh`, and
  `ssh-askpass-gnome`. The build-time `unit compat-tests` target ended in
  `unit tests passed`.
- **Dependency resolution on the board.** `apt-get -s install` of the four
  local `.deb` files against the board's package state: 3 upgraded, 1 newly
  installed (`openssh-common`), 0 removed.
- **Upgrade in a guest.** Three KVM guests booted from the stock resolute arm64
  cloud image (Ubuntu 26.04.1, systemd 259.9, and the same
  `1:10.2p1-2ubuntu3.8` the board runs) were upgraded with the local `.deb`
  files over a live SSH session:
  1. *Board-like* — `ssh.service` enabled, `ssh.socket` disabled, two lines
     appended to `sshd_config`, upgraded with `--force-confold`. The session
     opened against the old server survived and stayed usable, a new login
     from the host's 10.2p1 client reached a 10.6p2 server, unit enablement
     and activity were unchanged, `sshd_config` was kept with
     `sshd_config.ucf-dist` beside it, the ML-DSA host key was generated,
     `sshd -t` passed, and `scp` (SFTP and legacy `-O`), an `sftp` round trip
     compared byte for byte, a local port forward, and a 10.6p2-client login
     with a new key all worked. The guest then rebooted to `running` with
     `ssh.service` listening and no failed unit.
  2. *Default socket-activated* — `ssh.socket` enabled, as Ubuntu ships it. The
     same checks passed; systemd still held the listening sockets afterwards.
  3. *Untouched configuration, no `--force-confold`* — `ucf` reported
     `Replacing config file /etc/ssh/sshd_config with new version` without a
     question, and the next login re-triggered `ssh.service`.
- **Regression suite.** In guest 3, after the upgrade, the package's own DEP-8
  `regress` test (`debian/tests/regress`, driving `openssh-tests` with its
  declared dependencies from resolute) finished with exit code 0: 104 test
  scripts, 97 `ok`, 7 skipped for an absent prerequisite (no PKCS#11 library,
  no `gdb`, `TEST_SSH_SSHFP_DOMAIN` and `TEST_SSH_HOSTBASED_AUTH` unset, and a
  whitespace-path case). The run includes the PuTTY, Conch, and Dropbear
  interoperability tests.
- **Signing and upload.** The `.dsc`, `.buildinfo`, and source `.changes` were
  signed with `0FDDE6BC55FF095DF2A92BB78F3025C4AA2228E6` (good signatures),
  `dscverify --no-sig-check` validated every payload, and `dput --check-only`
  passed. `dput` uploaded at 02:36 UTC on 2026-12-21 (18:36 PST on
  2026-12-20). Launchpad accepted it as source publication
  [`19242709`](https://launchpad.net/~yi-ding/+archive/ubuntu/ubuntu-rock-5b-experimental/+sourcepub/19242709)
  (`Pending`). arm64 build
  [`34738517`](https://launchpad.net/~yi-ding/+archive/ubuntu/ubuntu-rock-5b-experimental/+build/34738517)
  was `Successfully built` at 02:44 UTC (299 s; its log also ends the unit
  tests in `unit tests passed`), and all seven arm64 binaries were `Published`
  at 03:10 UTC and present in the resolute `binary-arm64` index at 03:15 UTC.
  [W05](../../../status.md#watch-w05) owns later publication state.
  Signed-artifact SHA-256 values:
  - Debian tar: `ff23e0e7bfdc17ac608b9e45ae78d4bce5b19be5056e7cb8f4eed9c681494ca0`;
  - `.dsc`: `04027abe832ee6be8c8feb65090dfbe2a8bdfce09d53816e178efe0ff7bf7a3c`;
  - `.buildinfo`: `a954000dd2bfbe01cf8bb0fcf5f0d9ed2be406f66a4d39d7453128f77461a78c`;
  - source `.changes`: `fbc33f81cc76c98bef0b1592815d2e95ce842f889f0bc1f5566d79ccc8a3504f`.

Not exercised: the upgrade on the board itself, the interactive `ucf`
three-way question, the Launchpad-built binaries (the guests ran the local
build of the same source; only their publication was checked), FIDO and
PKCS#11 keys, X11 forwarding,
`ssh-askpass-gnome`, and the DEP-8 `socket-activation`,
`systemd-socket-activation`, `sshd-socket-generator`, and `xinetd` tests as
such. The next proof is the board's own upgrade from the published binaries
with a second login tested before the first session is closed.
