# The Xray-core engine

[README](../README.en.md) · [Русский](engine.md) · [Choosing a version](#which-version-to-install) · [Rollback](#rolling-back-and-switching-by-hand) · [Compatibility](#what-depends-on-the-engine-version)

byway builds the Xray-core config and sets up traffic interception. The
protocol, transport and key parameters determine which engine version you need.

## Where byway gets the engine

| Source | Path | Updates |
|---|---|---|
| [XTLS release](https://github.com/XTLS/Xray-core/releases) | `/usr/local/bin/xray-VERSION` | `byway core` |
| [OpenWrt package](https://github.com/openwrt/packages/tree/master/net/xray-core) | `/usr/bin/xray` | `apk` or `opkg` |

`byway status` shows which engine is in use. Set the path with
`byway.main.xray_bin`. When the setting is empty, byway looks for `xray` in
`PATH`, then in `/usr/bin/xray`. The installer records the path to an XTLS
release automatically.

Use an executable named `xray*` in `/usr/bin`, `/usr/sbin`,
`/usr/local/bin`, `/bin` or `/sbin`. byway checks the path, ELF format
and output from `xray version`. For a file on a USB drive, see [Flash](#flash).

## Which version to install

The installer uses Xray if it is already present. Otherwise, choose the
tested version (`26.11.9`), the latest release including pre-releases,
the latest stable release, or enter a version number. You can also skip
this step and set the path to your own build later.

The installer tries GitHub first. If it cannot download or install the
engine, or free space is below 25 MB, it uses the OpenWrt package if
available. The package version depends on firmware and architecture.

Use `byway core tested` for the tested release. For versions before
`26.10.31`, byway warns that MPTCP is on by default
([XTLS release note](https://github.com/XTLS/Xray-core/releases/tag/v26.10.31)).
`BW_OLD_CORE=1` suppresses the warning. XTLS withdrew release
`26.10.17`, and `byway core` rejects it.

### MIPS without a floating-point unit

XTLS builds for MIPS require an FPU. On MIPS without an FPU, use the
OpenWrt package: `apk update && apk add xray-core` or
`opkg update && opkg install xray-core`. The installer checks the
architecture and `/proc/cpuinfo`.

## `byway core`: checking and replacing

```sh
byway core              # versions, engine path, free space and memory
byway core --check      # only check whether an update is available
byway core tested       # tested version
byway core newest       # latest release, including pre-releases
byway core stable       # latest stable GitHub release
byway core 26.11.9      # specific version, without v
byway core restore      # restore a missing engine
```

In LuCI, use the Maintenance tab to check for updates, install the tested
engine, or enter a different version. Use the command line to install your
own build.

### Before the swap

Downloading a release requires `unzip`, `sha256sum` and at least 40 MB of
available memory (`MemAvailable`). Only one replacement can run at a time.

byway downloads the archive into `/tmp` and compares its SHA-256 with the
`.dgst` file from the same release. For the tested version, byway also
checks the checksum shipped with byway. An invalid archive or one without
the `xray` executable is rejected.

Downloads try the local byway proxy first, then a direct connection.
If DNS returns fake addresses for GitHub, byway retries using addresses
obtained through DoH.

### Side-by-side swap

If there is space for the unpacked engine plus 5 MB, byway installs the
new file alongside the old one. It verifies the executable and config,
switches `xray_bin`, and restarts the service. Connections are interrupted
for a few seconds. If the tunnel check fails, byway switches back. After
success, a previous `/usr/local/bin/xray-*` file is removed. An engine
installed through the package manager stays in place.

### Swap through memory

If two files do not fit, the previous engine must be a regular file at
`/usr/local/bin/xray-*`. For packages and symlinks, see
[Rolling back and switching by hand](#rolling-back-and-switching-by-hand).

1. byway saves an archive in `/tmp` for rollback. For custom builds or
   releases it cannot download, it compresses the installed file.
2. It estimates whether stopping the service leaves enough memory for the
   unpacked engine plus 10 MB. If it falls short, the service stays running.
3. byway stops the service, checks memory again, and tests the new engine
   and config in `/tmp`. It then replaces the file and starts the service.
   The tunnel is interrupted for about a minute. In fail-closed mode,
   traffic stays blocked until interception is restored.
4. If the write or tunnel check fails, byway restores the old engine from
   the archive. If both writes fail, byway prints the path and the command
   for manual recovery. The copy in `/tmp` disappears on reboot.

### What "the tunnel came up" means

byway gives the Xray process and nft table about 2.5 minutes to come up.
It also checks that the resolver returns a fake address for the built-in
probe domain `example.com`. If the local proxy returned an HTTP response
from that domain before the replacement, the request must also succeed
afterwards.

### Without a key

When the service is disabled or the selected connection method has no key
yet, byway checks that the executable runs and skips config generation and
the tunnel check.

### No engine

After a firmware upgrade, Xray may need to be installed again.
`byway core restore` takes the version from the saved
`/usr/local/bin/xray-VERSION` path or installs the tested version. It
requires 25 MB of free space. `byway core VERSION`, `tested`, `newest`
and `stable` can also install a missing engine.

At startup, the service tries to restore the engine once a default route
appears. If a usable build already exists alongside it, the service prints
how to select it. If the download fails, `byway watch` retries after
15 minutes. Check `logread -e byway` for the result. Regular
`byway update` runs leave Xray unchanged.

## Rolling back and switching by hand

To return to a specific version, run a command such as `byway core 26.11.9`.
If a usable copy already exists in `/usr/local/bin`, byway switches to it
and keeps both files. Otherwise it downloads the release.

You can also select an installed file directly. Check the tunnel yourself
after switching this way:

```sh
byway set xray_bin /usr/local/bin/xray-26.11.9
```

`byway set` applies the change. If you edit UCI directly, run
`uci commit byway` and `/etc/init.d/byway reload` afterwards.

If the installed package leaves no room for a second engine, remove it
with `apk del xray-core` or `opkg remove xray-core`, then run
`byway core tested`. The VPN is unavailable until installation finishes.
`on_failure=closed` blocks its traffic, while `open` sends it directly.

## Engine built with Go 1.27

If XHTTP on Xray-core 26.9.8–26.10.10 built with Go 1.27 opens too many
TCP connections, install the tested version with `byway core tested`.
`byway doctor` and `byway status` flag builds where the `xmux` limit
may fail. The `golang.org/x/net` v0.60.0 fix reached Xray-core in
26.10.21. See [XTLS/Xray-core#6797](https://github.com/XTLS/Xray-core/issues/6797)
and [golang/go#81646](https://github.com/golang/go/issues/81646).

To keep an affected version, rebuild it with `-tags http2legacy` to use the
previous HTTP/2 client. You need Linux, macOS or [WSL](https://learn.microsoft.com/en-us/windows/wsl/), `git` and [Go 1.27](https://go.dev/doc/install) (an older Go works too: [`GOTOOLCHAIN`](https://go.dev/doc/toolchain)
downloads the right version itself).

```sh
git clone --depth 1 --branch v26.9.30 https://github.com/XTLS/Xray-core.git
cd Xray-core
export GOTOOLCHAIN=go1.27.1 CGO_ENABLED=0 GOOS=linux GOARCH=arm64
go build -o xray -trimpath -buildvcs=false -gcflags="all=-l=4" \
  -ldflags="-X github.com/xtls/xray-core/core.build=$(git rev-parse --short HEAD)+http2legacy -s -w -buildid=" \
  -tags http2legacy ./main
gzip -9 xray
scp -O xray.gz root@192.168.1.1:/tmp/
```

`GOARCH` follows the router's `uname -m`: `aarch64` → `arm64`, `armv7l` →
`arm` with `GOARM=7`, `x86_64` → `amd64`, `mips` → `mips`, `mipsel` →
`mipsle`; for MIPS without an FPU add `GOMIPS=softfloat`. The Go version is
the one `xray version` shows for the release engine. See the [XTLS build workflow](https://github.com/XTLS/Xray-core/blob/main/.github/workflows/release.yml)
for the build flags. You can also omit the tag and run
`go get golang.org/x/net@v0.60.0` before `go build`.

On the router:

```sh
byway core /tmp/xray.gz
```

Compare the displayed SHA-256 with `sha256sum xray` on the computer before
compression. byway saves the build as `/usr/local/bin/xray-local-DATE` and
uses the regular replacement checks and rollback. It removes the supplied
archive after a successful swap. A fresh install or an early refusal leaves
the archive in place. After a firmware upgrade, reinstall your custom build
if byway has restored the tested version.

## What depends on the engine version

An old engine drops an unknown field silently, and `xray run -test` accepts
such a config: checking with the engine catches nothing here. So byway asks
the engine itself for its version (`xray version`) and in these places writes
the config differently or refuses up front:

| engine version | what byway does |
|---|---|
| below 1.8.24 | `ws`: Host goes into `headers`, not into `wsSettings.host` — 1.8.3 has no such field, and without this branch a CDN would answer 404 |
| below 1.8.24 | `httpupgrade`: a warning that the engine may not know the transport; the config builds |
| below 1.8.24 | `xhttp`: refused |
| below 25.8.29 | VLESS encryption (`encryption=mlkem768x25519plus`): refused |
| below 26.3.27 | `hysteria2`: refused |
| below 26.3.27 | `fm` (finalmask): refused |
| below 26.5.9 | `IPOnDemand` routing, private addresses blocked by a routing rule; from 26.5.9 — `IPIfNonMatch` and `finalRules` on `direct` |
| below 26.3.27 | certificate check by fingerprint or name (`pcs=`, `pinSHA256=`, `vcn=`): refused |
| below 26.3.27 | `allowInsecure=1` (or `insecure=1`) without a fingerprint: refused; with `allow_insecure 1` in the settings, written to the config with a warning that the connection can be spoofed |
| 26.3.27 and newer | `allowInsecure=1` without a fingerprint: refused, the engine does not allow turning off certificate checks. With a fingerprint, only the fingerprint is written |
| below 26.7.11 | `obfs=salamander` on hysteria2: refused |
| below 26.7.11 | vless and trojan without TLS or reality to a public address: refused, as by the engine from 26.7.11; `allow_insecure 1` lifts it. Private IPv4 addresses pass |
| below 26.9.30 | hysteria2 port hopping (`mport`, a range in the port): a warning, the connection uses the main port only |
| 26.9.8 and newer | for the direct outbound, name resolution (`UseIP`) goes into `sockopt`, not `settings`: the engine declared the old field deprecated |
| 26.11.9 and newer | the block delay in the direct outbound's final rules goes into `delay`, not `blockDelay`: the engine declared the old field deprecated |

A refusal is a message naming the required version and suggesting
`byway core tested`; the working config is not changed. The refusals over
`allowInsecure` and over a key without TLS name a command for your own server
with a self-signed certificate instead:

```sh
byway set allow_insecure on
```

In the web UI it is on the Advanced tab ("Allow insecure keys"); in the
console it is `byway set allow_insecure on`. It does not override an engine from 26.3.27 on
(from 26.7.11 on for a key without TLS).

If the version cannot be determined (the second word of `xray version` output
has no digits), byway treats the engine as the newest and writes the config in
the current form. An old build with a non-standard `version` output gets
fields it will silently drop.

A few more engine changes byway does not tell apart by version. The engine
itself catches them in `xray run -test`, and byway explains the reason:

- vless and trojan without TLS or reality to a public address are refused by
  the engine since 26.7.11; a private address is the exception. This is fixed
  on the server: the key needs `security=tls` or `reality`. On an engine below
  26.7.11 byway refuses itself (see the table above).
- `h2` (`http`) and `quic` are removed from the engine. byway warns and hands
  the config to the engine, which rejects it and names the replacement —
  `xhttp`.
- `header` and `seed` on `kcp` were removed in Xray-core `26.1.31`; the
  transport itself stays. On such an engine byway does not write these fields
  and warns: a server with mKCP masking will not answer, the replacement is
  finalmask (`mkcp-original`, `mkcp-aes128gcm`) on the server and in the key.
  On an older engine the fields are written as in the link.
- byway always runs wireguard inside the engine process (`noKernelTun`).
  Recent versions bring up a network interface through `/dev/net/tun` by
  default and reject the config without `kmod-tun`. Older versions do not know
  the field and skip it.

Warnings containing `deprecated` or `will be removed` indicate settings
that may stop working in a future version. Run `byway check 'LINK'` to
test a key without changing the active connection.

## The config stopped building after an engine update

Run `byway gen` and read the last lines of the Xray output. Check
`logread -e byway` as well. The rejected file stays in
`/var/run/byway-config.new.json` and may contain private keys.

- **Xray is still running.** byway keeps the previous `/etc/byway/config.json`.
  If Xray rejected the key settings, ask your provider for an updated link.
- **The service fails to start after an OpenWrt package upgrade.** The new
  binary may also reject the previous configuration. With `on_failure=closed`,
  VPN traffic remains blocked. With `open`, it may go directly.
- **You need the previous version.** For an XTLS build, run
  `byway core VERSION`. For an OpenWrt package, see
  [rollback instructions](#rolling-back-and-switching-by-hand).

If `byway gen` reports that Xray removed `settings.vnext` or
`settings.servers`, check the selected connection method. byway chooses
the config format for links based on the engine version. For a custom
outbound, move the server and authentication fields into `settings`
and remove the old array. For example, for an authenticated SOCKS proxy,
put `address`, `port`, `user` and `pass` directly in `settings`.
Run `byway check` in Custom config mode to check the saved JSON before
restarting the service.

And [report it](https://github.com/tomon-one/byway/issues): this is fixed in
byway rather than worked around by every user separately. Attach the output
of `byway report` (it contains no key) and the last lines of `byway gen`.

---

## Flash

Size depends on the architecture and file-system compression. The download
archive takes space in `/tmp` (RAM).
[sysupgrade](https://openwrt.org/docs/guide-user/installation/generic.sysupgrade)
preserves byway settings. See [No engine](#no-engine) for restoring Xray.

If neither engine installation method fits, add storage with
[extroot](https://openwrt.org/docs/guide-user/additional-software/extroot_configuration).
For a separately mounted USB drive, use an `xray*` symlink:

```sh
ln -s /mnt/sda1/xray /usr/local/bin/xray-usb
byway set xray_bin /usr/local/bin/xray-usb
```

Mount the drive before the service starts. To switch to another engine
on USB, put the new file alongside the current one and select the new
symlink. `byway-uninstall --purge` removes `/usr/local/bin/xray-*` files and symlinks to
existing files. You manage the Xray package and files in other directories.

## Memory

`byway.main.xray_memlimit` sets a soft
[`GOMEMLIMIT`](https://go.dev/doc/gc-guide#Memory_limit) for Xray.
Go collects garbage more often as it approaches the limit. Peak memory
use can exceed it.

| Value | Meaning |
|---|---|
| Empty or invalid | 40% of `MemTotal`, at least 32 MiB |
| `0`, `off`, `no` | No limit |
| `B`, `KiB`, `MiB`, `GiB`, `TiB` | Go units, for example `96MiB` |
| `MB`, `M`, `Mi`, `GB`, `G`, `Gi` or a number | `128MB` and `128` both mean `128MiB` |

For example, run `byway set xray_memlimit 128MiB`. The change takes
effect when Xray restarts. `byway status` shows the active limit.
`byway core` with no arguments shows the memory available for an update.
