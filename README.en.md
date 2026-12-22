<img src="logo-wide.svg" alt="byway" width="220">

<sub>A cairn — the stack of stones that marks a path where none is
visible.</sub>

# byway

**Split tunnelling for an [OpenWrt](https://openwrt.org/) router.** Part of your traffic goes through
your VPN, the rest goes direct. The engine is
[Xray-core](https://github.com/XTLS/Xray-core).

![OpenWrt 22.03+](https://img.shields.io/badge/OpenWrt-22.03%2B-00B5E2)
![engine Xray-core](https://img.shields.io/badge/engine-Xray--core-333)
![IPv6 experimental](https://img.shields.io/badge/IPv6-experimental-orange)
![GPL-2.0](https://img.shields.io/badge/license-GPL--2.0-blue)

*[Русская версия](README.md)*

---

> ### ⚠️ Read this before installing
>
> **Version 0.4.3.** What changed — [release notes](https://github.com/tomon-one/byway/releases). byway runs every day on one
> router: about 700 domains, 300 subnets, and a family that notices breakage
> immediately. But still just **one** — the author had no other hardware.
>
> | | |
> |---|---|
> | fully verified | Cudy WR3000S v1 (MT7981, aarch64), OpenWrt 25.12.5, 25.12.6 and 25.12.7 |
> | verified on a test bench | install and removal on 22.03–25.12, with opkg and with apk; install on aarch64 and mipsel; client IPv6 traffic through SOCKS |
> | never verified at all | IPv6 through an ISP, behaviour under load, everyday use on any CPU other than MT7981 |
>
> **The code was written by an AI** — Claude, to a human's tasks and with a
> human's corrections. That is said up front rather than in a footnote:
> [how the code was checked](#written-with-an-ai).
>
> **A report that it did not work for you is worth more than any code review** —
> more even than a success report:
> [issues](https://github.com/tomon-one/byway/issues).

---

## Contents

[Why this exists](#why-this-exists) · [Requirements](#requirements) · [What
byway does not do](#what-byway-does-not-do) · [Installing](#installing) ·
[First run](#first-run) · [What it can do](#what-it-can-do) · [How it
works](#how-it-works) · [The web UI](#the-web-ui) · [Commands](#commands) ·
[Updating](#updating) · [Engine version](#engine-version) ·
[Removal](#removal) · [Compatibility](#compatibility) · [Written with an
AI](#written-with-an-ai)

**New to OpenWrt or to VPNs** — start with [byway in plain
words](docs/beginner.en.md): installing and setting up step by step. Unfamiliar
words — in the [glossary](docs/glossary.en.md).

In more detail, as separate documents: [how byway
works](docs/architecture.en.md) · [keys and connection](docs/keys.en.md) ·
[the Xray-core engine](docs/engine.en.md) · [when it does not
work](docs/troubleshooting.en.md) · [why only
Xray-core](docs/why-not-sing-box.en.md)

---

## Why this exists

byway gives you access to nothing on its own: the VPN is yours, and what opens
through it depends on the VPN, not on byway. byway's job is different — to
**decide what goes through the VPN and what goes around it**, and to do it on
the router, so you don't have to run a client on every device in the house.

What usually has to bypass the tunnel is local services: banks, government
portals and marketplaces often refuse foreign addresses and simply stop working
over a VPN.

byway solves **one** problem and does not try to grow into anything more. There
is no traffic-graph screen, no private vocabulary, no subscription to someone
else's rule sets you have to learn separately. There are lists as plain files, a
key as a link, and five tabs in the web UI.

If you want the full toolbox, there are
[PassWall](https://github.com/Openwrt-Passwall/openwrt-passwall) and
[OpenClash](https://github.com/vernesong/OpenClash): they do more and weigh
accordingly.

**What it is, technically.** Neither a package nor a binary: one program file —
a POSIX sh wrapper and the main part in [ucode](https://ucode-lang.org/), the language OpenWrt has had
since 22.03 — plus a [LuCI](https://openwrt.org/docs/guide-user/luci/start) panel. Xray-core carries the traffic, while byway decides
what goes where, builds the engine's config, installs the firewall rules and
makes sure they stay in place. byway itself encrypts nothing and sends no
traffic anywhere. It goes online only for lists and updates, and once every
12–36 hours it asks GitHub whether a newer version is out (this can be turned
off, see [Updating](#updating)).

---

## Requirements

| | |
|---|---|
| **OpenWrt 22.03 or newer** | a hard boundary, see below |
| **`kmod-nft-tproxy`, `kmod-nft-socket`** | the installer fetches them |
| **`curl`** | the installer fetches it |
| **`unzip`** | the installer fetches it when the engine comes from GitHub |
| **Flash space** | byway itself is under a megabyte; the Xray-core engine takes ~18 MB on a compressing file system and 35–38 MB without compression, and a GitHub download needs 25 MB free |

Whether a router is supported — and how much flash and memory it has — is in
the [OpenWrt Table of Hardware](https://openwrt.org/toh/start).

**Why 22.03 is a boundary and not a preference.** From [22.03](https://openwrt.org/releases/22.03/notes-22.03.0) the firewall is
firewall4 on [nftables](https://wiki.nftables.org/), and byway stands entirely on it. On 21.02 and older it is
firewall3 with iptables — a different mechanism, a mark-based rule will not go
in, and neither guests nor zones with an `input REJECT` policy would get the
tunnel. On such a system the installer **refuses to run** and explains why: a
byway that half works is worse than an honest refusal.

The lower bound comes from the firewall, not the engine: Xray-core is in the
OpenWrt packages from 22.03 on, and byway installs it from GitHub on any
release. For [podkop](https://github.com/itdoginfo/podkop) the bound is one
release higher only because sing-box appears in the packages from 23.05.

The package manager is detected automatically: [`apk`](https://openwrt.org/docs/guide-user/additional-software/apk) from 25.12, [`opkg`](https://openwrt.org/docs/guide-user/additional-software/opkg) on 24.10
and older.

**Why a GitHub download needs 25 MB.** Eighteen for the engine itself, the rest
is room to unpack; the archive stays in memory, not on flash. With less free
space the chosen version is not downloaded: the installer says so and installs
Xray-core from the OpenWrt packages.

---

## What byway does not do

Worth knowing before installing, not after.

- **IPv6 — experimental, off by default.** Turn it on in the web UI
  (Network → IPv6) or with `byway set ipv6 on`. Both families are intercepted: their own nft sets,
  their own fake pool (`fc00::/18`), their own routing rule.

  > Client IPv6 traffic through SOCKS was tested on OpenWrt 25.12.5,
  > including recovery after a routing rule or route was lost. IPv6 through an
  > ISP remains untested. If you try it on your router, please
  > [report the result](https://github.com/tomon-one/byway/issues).

- **No `tuic` or first-version `hysteria` keys** — they are not in Xray-core
  itself.
- **One engine — Xray-core, and no second one is planned.** byway itself
  really does not depend on the engine, but upstream sing-box supports neither
  the `xhttp` nor the `kcp` transport (the `sing-box-extended` fork does, but
  that is a third-party build, not a package from the feeds), keeps no access
  log for byway to count usage from, and splits its configs into incompatible
  dialects. In return it offers QUIC-based protocols, which are the first thing
  throttled in some regions of Russia. The trade does not pay off; decided
  2026-09-07, re-checked 2026-11-14. In detail, with numbers and with what
  would change the decision:
  [why Xray-core only](docs/why-not-sing-box.en.md).
- **byway does not install other tunnels.** A route can send a list into an
  already-up interface (WireGuard, AmneziaWG, OpenVPN), but the tunnel itself is
  installed and configured separately — byway only routes traffic into it. See
  [exit into an interface](docs/interface.en.md).
- **A device with its own DNS goes around byway.** The route is chosen by DNS.
  A device with Private DNS or DoH (encrypted address lookups straight from
  the browser, past the router) asks someone other than the router and gets the
  real address. But byway recognises the traffic to take precisely by the
  placeholder — a made-up address it hands out itself (see [How it
  works](#how-it-works)). The exception is Firefox that turned DoH on by
  itself (the default on desktop in Russia since 2022, [Mozilla help](https://support.mozilla.org/en-US/kb/firefox-dns-over-https)): while interception is up, dnsmasq
  answers NXDOMAIN for [`use-application-dns.net`](https://support.mozilla.org/en-US/kb/canary-domain-use-application-dnsnet), and Firefox takes this
  network signal to turn DoH off. DoH turned on in Firefox by hand, Android
  Private DNS and iOS DNS profiles ignore the signal. The router cannot tell
  such devices apart, so `byway doctor` in "By lists" mode always reminds you
  of this. Either of two things helps: turn encrypted DNS off on the device,
  or add the service's **subnets** alongside its domains. A subnet works by
  address, and so works for a device that asked someone else for it; subnets
  complement domains rather than replace them. Unless IPv6 is enabled they
  cover IPv4 only, and a device that got an IPv6 address goes around them.
  Intercepting port 53 in the
  firewall only helps against a device with a plain third-party DNS server
  typed in by hand (8.8.8.8, say): encrypted lookups go to ports 853 and 443
  and never pass through it.
- **On many cheaper routers the engine can only come from the OpenWrt
  packages.** That means models with a MIPS processor — a sizeable share of
  inexpensive hardware. Their processor cannot do fractional arithmetic on its
  own, and the ready-made Xray-core builds on GitHub count on it, so they do not
  start at all. The installer recognises such hardware and installs Xray-core
  from the OpenWrt packages: it is built differently there and works. Nothing
  for you to do — but there the OpenWrt release picks the engine version, not
  you (see [Compatibility](#compatibility)).

  To check your own (the same test the installer makes):

  ```sh
  if uname -m | grep -q mips && ! grep -qi fpu /proc/cpuinfo
  then echo "engine from OpenWrt packages only"; else echo "GitHub is fine"; fi
  ```

---

## Installing

**Way 1 — one line:**

```sh
sh -c "$(wget -O - https://raw.githubusercontent.com/tomon-one/byway/v0.4.3/install.sh)"
```

**Way 2 — through a mirror,** if `raw.githubusercontent.com` is unreachable.
**The mirror is someone else's** — the public `gh-proxy`, the same one
[Zapret-Manager](https://github.com/StressOzz/Zapret-Manager) uses. byway's
author neither runs it nor checks what it serves. If you would rather not trust
a third party inside a root install, take the archive the third way and read it
first.

```sh
wget -T 10 -O /tmp/byway-install.sh \
  "https://v4.gh-proxy.org/raw.githubusercontent.com/tomon-one/byway/v0.4.3/install.sh" \
  && sh /tmp/byway-install.sh
```

The installer also switches to this mirror by itself when GitHub cannot be
reached either directly or at addresses obtained over DoH — and warns you when
it does. To forbid it, put `NO_MIRROR=1` in front of the command
(`NO_MIRROR=1 sh install.sh`). If GitHub is unreachable, installation stops.
Even with an unpacked archive, the installer needs the release's
`SHA256SUMS` manifest and signature.

**Way 3 — as an archive,** if you want to read it first:

```sh
cd /tmp
wget -O byway.tar.gz https://github.com/tomon-one/byway/archive/refs/tags/v0.4.3.tar.gz
tar xzf byway.tar.gz && cd byway-0.4.3
sh install.sh
```

**How to check the installer rather than trust it.** It runs as root — it could
not touch the network otherwise:

- the link points at a **tag**, not a branch: you install what is marked with a
  version, not what the author published a minute ago;
- it is one readable file: `wget -O - …` without `| sh` shows all of it;
- it names every step it takes and does nothing silently;
- the release archive is checked against the signature (`SHA256SUMS.sig`, the
  key is built into the installer); no [`usign`](https://openwrt.org/docs/guide-user/security/keygen) or no signature means refusal,
  the bypass is `BYWAY_NO_VERIFY=1`;
- all of it is one `{ … }` group, which the shell parses in full before running
  it: a download cut short during the one-line install gives a syntax error,
  not half a script executed.

The first two ways download `install.sh` and then the archive for the
version specified in it. Installation from an unpacked archive downloads only
the release manifest and signature. Installing by tag requires an existing tag.

**The installer asks up to four questions.** Mandatory pieces are installed
without asking.

1. **Language** — first, before any checks. Only the chosen language's
   dictionary is installed; the other can be added later with `byway lang`.
2. **The [`procd-ujail`](https://openwrt.org/docs/guide-developer/procd-init-scripts) package** — only if the firmware lacks it, yes by
   default. Without it the Xray core runs as root: this is unsafe, a bug in the
   core would give access to the whole router. With it, the core runs as a
   separate `byway` user with two narrow permissions.
3. **Xray-core version:** the one verified with byway (default), the newest
   with pre-releases, the newest stable, a number of your own, or none. Where to
   get it from, the installer decides for you — details in [Engine
   version](#engine-version). If an engine is already installed, there is no
   question.
4. **The LuCI web UI** — last, yes by default. The default is "no" only on a
   repeat run after the panel was removed; answering "no" while the panel is
   installed removes it. The panel files survive a firmware upgrade. If the
   router has no LuCI, there is no question and no panel: you manage byway from
   the console, `byway menu`.

If it has no one to ask — run from a script, say — it takes the defaults and
warns you that it did.

**The installer does not touch your key or lists;** in the settings it writes
only the chosen language and the engine path (if none was set, the file it
points to is gone, or the engine was just downloaded), and moves keys of earlier
versions to `/etc/config/byway_key`. That is why
running it again is safe, and why updates install the same way. If byway is
already configured (a key, a key list or your own outbound config), the engine
config is rebuilt and the service, if enabled, restarted — the tunnel drops for
a few seconds.

Outside its own settings the installer adds a `byway-tproxy` firewall rule for
guest zones, three cron jobs (`watch` every 5 minutes, `stat` hourly, `pulse`
every minute), lines in `/etc/sysupgrade.conf`, links in `/usr/bin` and
service autostart; the service creates the `byway` user and group on its first
start. Removal takes all of it away; without `--purge` the settings, the lists,
their lines in `/etc/sysupgrade.conf` and `byway-uninstall` itself stay.

---

## First run

**1. The key.** Web UI: *Services → Byway → Overview*, the "Enable" checkbox
and the "Key" field — the whole link from your VPN: `vless://`, `vmess://`,
`trojan://`, `ss://`, `socks://`, `http://`, `hysteria2://` (`hy2://`) or `wireguard://`
(`wg://`). Or in the console:

```sh
byway key 'vless://…'   # or vmess://, trojan://, ss://, socks://, http://, hy2://, wg://
byway on
```

**2. The list.** The "Lists" tab or the file `/etc/byway/domains.lst`, one
entry per line; an entry covers subdomains too. If everything should go through
the VPN, pick the "Everything through the VPN" mode.

**3. Start** (the installer has already enabled autostart):

```sh
/etc/init.d/byway start
```

**4. Check** — `byway health`. The engine takes about fifteen seconds to come
up; for the first 25 seconds the check answers "starting", and that is not a
failure.

**5. Ready-made lists** — on the same "Lists" tab, in "By lists" mode: pick
them in the "Ready-made lists" field, press "Save & Apply", then "Download
now" — the button applies what it downloaded by itself. Better to do this once
the tunnel is up: the lists are downloaded through it.

If something is wrong — `byway doctor`: it checks the environment and names a
cure for every fault.

---

## What it can do

### Routing

- **By domains and subnets.** Lists are plain files, one entry per line; an
  ordinary entry covers subdomains. For finer control byway understands
  [Xray-core's entry forms](https://xtls.github.io/en/config/routing.html): `full:` (that name only), `keyword:` (a match on a
  fragment), `regexp:`. `geosite:` and `ext:` are **not yet** accepted: they
  need a geodata file of a dozen megabytes, and the router's flash is only
  about forty. If it matters to you more than the free space —
  [say so](https://github.com/tomon-one/byway/issues), it is not hard to add.
  Non-Latin domains go in [punycode](https://en.wikipedia.org/wiki/Punycode) (a Latin form like `xn--…`; any online
  punycode converter produces it). A line that cannot be parsed is shown at
  build time and left out of the list.
- **Both address families.** IPv4 and IPv6: their own rule sets, their own
  fake pool, their own routing rule — all in one firewall table, not a second
  one beside it. The "no traffic outside the VPN" block covers both as well.
  ⚠️ **Experimental and off by default** — see [What byway does not
  do](#what-byway-does-not-do).
- **Two modes.** "By lists" — only what is listed goes through the VPN.
  "Everything through the VPN" — all traffic, with a separate checkbox that
  keeps `.ru`, `.su` and `.рф` domains direct.
- **Several exits.** A separate list can be sent to a separate VPN: "these
  domains go there, everything else to the main one". The exit can be another
  key, an already-up tunnel interface (WireGuard, AmneziaWG, OpenVPN),
  "direct" or "block".
- **Per-device modes.** A device can send outbound IPv4 TCP and UDP traffic
  through the VPN even in "By lists" mode. An HTTP proxy carries TCP only.
  Direct mode sends intercepted
  traffic straight out. Both modes override the lists and the direct `.ru` rule.
- **Ready-made lists** are chosen in the web UI and refreshed with a button or
  on a schedule — the interval is written as `12h`, `2h37m`, `1d` or as a
  number of minutes, no more often than every 30 minutes; by default only by
  the button. The [byway](https://github.com/tomon-one/byway-lists) and [itdoginfo-subnets](https://github.com/itdoginfo/allow-domains) lists also bring subnets, for
  services that work by address rather than by name. They do not conflict with
  your own lists: entries are merged.

  **If the subnets cover more than a million addresses** or include a `/12`
  block or wider, byway names the number when downloading, when building and in
  `byway doctor`: whole hosting ranges pull other people's traffic into the
  tunnel, and it is better to know that as a number in advance than as lost
  speed later.
- **DNS queries** go direct or through the VPN. Domains from the list are not
  affected: a built-in resolver answers those locally.
- **QUIC is not let into the VPN.** Most keys (vless, trojan, vmess and others
  over TCP) carry traffic over TCP, and QUIC (HTTP/3) inside such a tunnel
  stalls silently: an app waits for tens of seconds before it falls back to
  TCP on its own. byway rejects intercepted QUIC at once, and sites open over
  HTTP/2 without the pause. Only the start of a QUIC connection is rejected:
  other UDP on port 443 (OpenVPN, WireGuard) passes as before. Traffic byway
  does not intercept is left alone; but in "Everything through the VPN" mode
  everything is intercepted, including `.ru`, `.su` and `.рф` that go around
  the tunnel, and QUIC is rejected for them too — they open over TCP. With
  hysteria2 and wireguard keys and with the kcp transport the tunnel itself
  runs over UDP, and the setting can be turned off. It is called "Reject QUIC
  for sites through the VPN", on the Network tab, on by default.

### Connection

- **Keys:** `vless`, `vmess`, `trojan`, `shadowsocks`, `socks`, `http`
  (`http://`, an HTTP proxy), `hysteria2`
  (`hy2://`), `wireguard` (`wireguard://` and `wg://`). **Transports:**
  `tcp/raw`, `ws` (WebSocket), `grpc`, `httpupgrade`, [`xhttp`](https://xtls.github.io/en/config/transports/xhttp.html), [`kcp`](https://xtls.github.io/en/config/transports/mkcp.html) (Xray-core
  since 26.1.31 dropped the `header` and `seed` parameters from `kcp`: on such
  an engine byway does not write them to the config and warns that a server
  with mKCP masking will not answer — the replacement is finalmask; on an older
  engine the fields are written as in the link), `hysteria` (with `salamander` obfuscation). `finalmask` masking is also accepted through the `fm=` parameter (a JSON object). **Security:** `tls`
  (including certificate checks by fingerprint — `pcs=`, for hysteria2
  `pinSHA256=` — or by name — `vcn=`), [`reality`](https://github.com/XTLS/REALITY); VLESS encryption
  `mlkem768x25519plus`. Each kind needs its own Xray-core version: hysteria2,
  `finalmask` and certificate checks by fingerprint or name — 26.3.27 or newer,
  salamander — 26.7.11, VLESS encryption — 25.8.29. On an older version byway
  refuses right away and names the version it needs. xhttp needs 1.8.24 or
  newer: the OpenWrt 22.03 packages carry 1.8.3, and on it byway refuses and
  suggests updating the engine or taking a ws key.
- **Several keys at once:** pick one by hand or let Xray-core do it — it
  measures latency and routes through the fastest live one. A key byway
  refuses is skipped with the reason, the others work.
- **Subscription:** fetch a list of keys from an `https://` URL and pick one.
  byway does not accept a subscription over `http://`: anyone on the path can
  replace the keys in it.
- **Your own outbound config** — for what byway does not parse from a link.
  byway adds only the tag to it; multiplexing and the mark for redirecting the
  router's own traffic (`sockopt.mark`) you write in yourself.
- **[Multiplexing](https://xtls.github.io/en/config/outbound.html#muxobject)** — several client streams inside one connection to the VPN.
  On by default (eight streams) only for `vless` and `vmess` keys (`socks`, `trojan`
  and `shadowsocks` do not get it: it is an Xray extension, and a foreign server
  would not understand it), and not on transports that multiplex
  themselves: `xhttp` has its own `xmux` for that, `grpc` has `multiMode`, and
  `hysteria` has its own QUIC streams, and a second layer on top only gets in
  the way. With `xtls-rprx-vision` byway leaves it off too: Vision splits the
  stream itself; `wireguard` has no stream at all. byway tells you about every
  such case.

  Measured on the author's VPN (the `ws` transport, 60 simultaneous
  connections), without multiplexing and with it: median session setup
  **588 → 149 ms**, and connections to the server dropped from about fifty to
  exactly eight.

What from a link goes into the config, which parameters each kind of key
understands and why byway refuses — [keys and connection](docs/keys.en.md).

### When something goes wrong

- **An interception watchdog.** Every five minutes it checks that the rules are
  in place while the engine is running, and puts them back if something outside
  removed them — someone else's `nft flush ruleset`, a firewall4 update, a
  neighbouring service. Rules removed on purpose are left alone. If the engine
  fails to come up on two passes in a row, the watchdog removes the
  interception so the home's DNS does not go nowhere; with the "Block" setting
  the block stays. The watchdog is turned off with the "Interception
  auto-restore" setting on the "Advanced" tab; an engine that comes back while
  the block is in place is picked up even then: byway brings interception up,
  and the block is lifted. A missing engine (after a firmware upgrade) the
  watchdog installs again every 15 minutes — `byway core restore`. Every
  minute `byway pulse` checks one thing only — whether the engine is alive: a
  fall and a return are noticed within one or two minutes rather than five.
- **Failure behaviour** is a choice — see [How it works](#how-it-works).
- **Checks:** `byway doctor` for the environment, `byway health` for whether it
  works right now, `byway probe` to test a key in isolation without touching the
  working tunnel (`byway probe --all` checks every auto-select key in turn).
- **A state log** — what changed and when: engine restarts and crashes,
  interception removed and restored, dnsmasq's resolver changed. Checked every
  five minutes, written only on a change. Whether the VPN server answers is not
  logged there: `byway health` checks that.
- **A report for a bug thread** — `byway report`: state, environment and
  diagnostics as one piece of text, **without the VPN key**. It and
  `byway doctor` are in the web UI too, on the "Maintenance" tab.

Symptoms, checks and what to do — [when it does not
work](docs/troubleshooting.en.md).

### Control

- **The LuCI web UI:** key, mode, lists, state and connection check, export
  and import, the environment check and the report, checking for and
  installing byway updates, replacing the engine with the tested one or with a
  version by number, the key check; IPv6 is on the Network tab; the key check
  interval, the memory limit and running the engine as root, `allow_insecure`,
  `self_mark` and the IPv6 address pool are on the Advanced tab. Console
  only: your own engine as a file (`byway core /tmp/FILE.gz`),
  `byway update --rollback`, `byway core restore`.
- **A console menu** — `byway menu`: summary, keys, lists, mode, service, checks, log, export and import. It has no settings, update, core, routes or devices — those are `byway set`, `byway update`, `byway core` and the panel.
- **Export and import.** Settings and lists as one piece of text:
  `byway export` and `byway import`. The export leaves the key out by default
  (before 0.3.0 it included the key; without it, `--no-key`),
  `--with-key` puts it in; `byway import --no-key` keeps the current key. The
  engine path and the memory limit are not exported — each router has its
  own.
- **Usage statistics** (off by default): which list entries are actually used.
  Useful when deciding what to remove from a list. Everything stays on the
  router. In "Everything through the VPN" mode there is no collection: the web
  UI does not offer it, and the access log is not written even if collection
  was switched on earlier.

---

## How it works

A domain from the list gets an address from byway that does not exist on the
internet (from the `198.18.0.0/15` range). After that it is simple: any packet
to such an address is by definition the traffic that has to be diverted, and
that is visible without looking inside.

```
dnsmasq → Xray-core DNS inbound → placeholder address for a listed domain
                                    ↓
                  nft rules divert that traffic
                                    ↓
              Xray-core restores the domain and decides where to send it
```

Where things go:

| | |
|---|---|
| `byway` — one script, all the logic | `/usr/local/bin/byway`, link `/usr/bin/byway` |
| the procd service | `/etc/init.d/byway` |
| settings | `/etc/config/byway`; keys and subscription — `/etc/config/byway_key` |
| lists, engine config, logs | `/etc/byway/` |
| removal | `/usr/local/bin/byway-uninstall`, link `/usr/bin/byway-uninstall` |
| the web UI (installed if LuCI is present and you agreed in the installer) | `/www/luci-static/resources/byway/` and `.../view/byway/` |
| the English dictionary | `/etc/byway/lang/en.tsv`, only if English is chosen; the panel's `lang.js` always comes with the web UI, without the translation lines when Russian is chosen |
| besides files | three cron jobs, the `byway-tproxy` firewall rule, paths in `/etc/sysupgrade.conf`, the `byway` user and group |

**If Xray-core did not come up, interception is not enabled either,** and the
home's DNS goes back to the ISP rather than being left without a resolver.
What happens next is decided by the "If the VPN does not come up" setting on
the "Overview" tab (`on_failure`).

**What the engine runs as.** Xray-core starts as the `byway` system user (the
service creates it on first start) inside a `procd-ujail` cage with
`CAP_NET_RAW` (`CAP_NET_ADMIN` on kernels before 5.17) and
`CAP_NET_BIND_SERVICE`; without `procd-ujail` — as root. To return to root:
`byway set xray_root on`.

**"Block"** is the default for new installs (before 0.3.0 the default was
"Let it through directly"); updating byway leaves the
setting as it was. What went through the VPN is closed, and what exactly that
is depends on the list mode — the difference is large:

| mode | what stays closed while Xray-core is not running |
|---|---|
| by lists | the list; the rest of the internet works. Names from the list get a "no such name" answer to a query of any type. `keyword:` and `regexp:` entries and domains overridden in `/etc/hosts` cannot be closed and stay open |
| everything through the VPN | the way out from the networks listed in "Interfaces" (`byway.main.interface`). Other networks and programs on the router itself are not blocked |

**"Go direct"** leaves the home with the internet and without the tunnel. This
is easy to get wrong, so plainly: **without the tunnel the list does not stop
working — it starts working AROUND the VPN.** The domains resolve to real
addresses, connections open as usual, and from your home address. Sites open,
everything looks intact, there is no protection — and nothing tells you so.

The block switches on when Xray-core on the router is not running or
interception did not come up. If the engine is alive and the server is
unreachable, list traffic still goes into the engine and does not leave around
the VPN. The block also holds while the service restarts, updates or replaces
the engine, and a successful start of interception lifts it. At boot the
service starts right after the network, dnsmasq and the firewall, and sets the
block before the engine starts. Access to the router itself (LuCI, ssh) stays
open in both modes.

The packet path, the service and periodic tasks, the files and what happens on
a failure — [how byway works](docs/architecture.en.md).

---

## The web UI

*Services → Byway*, five tabs:

| tab | what is there |
|---|---|
| **Overview** | whether it works, through what, and how to change that: state, key, connection mode, key check, failure behaviour |
| **Lists** | what goes through the VPN: mode, your lists, ready-made lists and routes with their own exits |
| **Network** | per-device routing, DNS, Mux, QUIC rejection, VPN for programs on the router |
| **Maintenance** | four sub-tabs: status (full state, environment check, report for a support request, log), updates (byway and the Xray core — the tested one or a version by number, in the background, progress on the page; auto-update), moving settings, statistics |
| **Advanced** | language and values you change once in a lifetime; the "Addresses and ports" sub-tab holds the pool, resolver address, ports and mark |

Panel access comes in two groups: `luci-app-byway` (everything except the key)
and `luci-app-byway-key` (the key, the subscription, export with the key). Root
gets both; a separate rpcd user without the second one does not see the key.

> **After a byway update, reload the web UI page (F5).** LuCI adds a tag to a
> module's URL that changes together with the package database; byway is
> installed outside the package manager and since 0.4 updates that tag itself
> on install, update and rollback, so the browser fetches the new files. If
> the UI still stays old, it warns: "The byway panel was updated to …, but the
> browser shows the previous one (…) from its cache". Then press Ctrl+Shift+R
> (Ctrl+F5) on each tab of the web UI, or F12 → Network → "Disable cache" →
> F5.

---

## Commands

| command | what it does |
|---|---|
| `byway` | summary: four checks in colour and what to do when one is red; without a key — three steps; common commands |
| `byway help`, `byway help all` | commands by group; `all` — internal ones too |
| `byway key 'LINK'` | set the key and apply; the key is checked before it is saved; put the link in single quotes, or the shell cuts it at `&` |
| `byway key` | which key is set, and a check of it |
| `byway keys`, `byway key use N` | the numbered list of keys, the active one marked; make key N active |
| `byway key sub ADDRESS` | take keys from a subscription into the list; the active one stays if the subscription has it |
| `byway list` | what goes through the VPN: mode, number of your sites and subnets, ready-made lists; `byway list domains` and `byway list subnets` — your lists in full |
| `byway list ready [on\|off NAME]` | ready-made lists with descriptions; connect or remove one |
| `byway mode lists\|all` | mode: by lists or everything through the VPN |
| `byway set [NAME [VALUE\|default]]` | all settings with current values; change one (the value is checked) and apply; `default` — back to the default |
| `byway on`, `byway off` | turn byway on or off; when off, the internet works without the VPN |
| `byway add SITE\|SUBNET …` | add to your lists and apply: several at once, space-separated; a site may be a link (`https://…/path` — the name is taken); subnets and addresses go to the subnet list by themselves; invalid entries and repeats are named and skipped; `byway add -` reads a list from input until Ctrl+D |
| `byway del SITE\|SUBNET …` | remove from your lists and apply |
| `byway menu` | console menu |
| `byway status [--short]` | what is working right now |
| `byway health` | service, VPN link, traffic, DNS; in a terminal — in colour with advice, into a script or the panel — as `check<TAB>state<TAB>note` lines |
| `byway doctor [--fix]` | environment: modules, tools, space, conflicts; updates; `--fix` — first fix what can be fixed automatically: autostart, cron jobs, crond, a stopped service, removed interception |
| `byway gen` | rebuild the config from settings and lists; the engine picks it up after `/etc/init.d/byway reload` |
| `byway plumb on\|off` | raise or remove interception |
| `byway check [LINK]` | parse a key and verify the config, no connections |
| `byway probe [LINK\|--all]` | test a VPN in isolation without touching the working tunnel; `--all` checks every auto-select key in turn |
| `byway sub URL` | fetch a subscription and show the keys |
| `byway presets` | download the ready-made lists; they take effect after `/etc/init.d/byway reload` |
| `byway top [N]` | which list entries are actually used; needs statistics collection on (`show_usage`) |
| `byway stat` | collect statistics now, without waiting for the schedule; also only with `show_usage` |
| `byway update [--check\|--force\|--rollback\|--no-verify]` | whether a new byway version exists, and installing it; `--force` reinstalls the release with the same version number; `--rollback` restores the previous version from the backup; the 0.4.3 installer checks the signature regardless of `--no-verify` |
| `byway core [--check\|VERSION\|tested\|newest\|stable\|restore\|/tmp/FILE]` | whether an Xray-core update exists, and replacing the engine; `--check` only finds out; `VERSION` of an engine already next to it switches without a download; `restore` installs a missing engine; `/tmp/FILE` is your own build (a `.gz` with the binary or the release `.zip`); the old name `byway engine` still works |
| `byway job update\|engine [VERSION]\|probe [LINK\|--all]\|gen\|presets\|restart\|reload\|import [--no-key]\|log` | internal, for the panel: an update, a core replacement, a key check, a config build, ready-list download, restart, reload or accepting an export in the background; `log` — progress, code 3 — still running |
| `byway lang ru\|en` | output and web UI language |
| `byway report [file]` | a report for a bug thread: state and diagnostics, no key |
| `byway export [file] [--with-key]` | export settings without the VPN key; `--with-key` puts it in |
| `byway import FILE` | apply settings from an export, the service restarts; `--no-key` keeps the current key |
| `byway clear log\|stat\|all` | clear the state log, the statistics, or both |
| `byway show` | a summary of the built config: size, domain and subnet counts, addresses — without the key |
| `byway nft` | show the interception rules without applying anything |
| `byway version` | version |

**Language.** `byway lang en` downloads the English dictionary for the
installed version and checks it against the signed release sums: without
`usign` or a signature the language does not switch, and the bypass is
`BYWAY_NO_VERIFY=1 byway lang en`. `byway lang ru` removes it. In the web UI it is the same
thing — "Advanced → Language".

---

## Updating

```sh
byway update --check     # see whether a new version exists
byway update             # install it
byway update --force     # reinstall the release with the same version number
```

An update does not touch settings or lists. The installer asks about the
language and the web UI again, offering
your previous answers as defaults. At the end the service restarts if it is
enabled, and the tunnel drops for a few seconds. In the web UI the "Install
the update" button on the "Maintenance" tab does the same: the installation
runs in the background, with progress on the page. Reload the page
afterwards (F5) — see the warning in [The web UI](#the-web-ui).

⚠️ **Update this way, not with the install one-liner.** On a running router the
install line may fail — the reason is below; `byway update` works whatever your
settings are.

**If the "VPN for programs on the router" setting is off** ("Network" tab,
`router_via_vpn`), the router itself cannot reach the listed sites, and that is
not a fault: interception catches traffic from your home devices, while the
router's own traffic goes past it. `wget` on the router answers `Operation not
permitted` — the resolver handed out a placeholder address and there is no road
to it. Since 0.2.2 the setting is on by default, but older installs may still
have it off.

`byway update` goes through byway's own proxy and does not depend on this
setting. If you need the install line on a running router, take the same
route, and use `curl` rather than `wget` (busybox's wget cannot fetch https
through a proxy):

```sh
sh -c "$(curl -fsSL --proxy http://127.0.0.1:1603 \
  https://raw.githubusercontent.com/tomon-one/byway/v0.4.3/install.sh)"
```

Version checks and automatic installation have separate settings.
To stop automatic installation of a release that was already found,
turn off `auto_update`.

| | default | what it does |
|---|---|---|
| `update_check` | **on** | asks GitHub every 12–36 hours whether a newer release exists |
| `auto_update` | off | installs what the check found on its own, at a set hour |
| `auto_update_hour` | `04` | that hour, by the router's clock |

The interval between version checks is picked at random each time: a request
to GitHub at the same time every day would stand out from other traffic, and
that regularity alone would tell the ISP that byway is installed here. The
check is turned off with the "Update check" checkbox on the "Maintenance" tab
or `option update_check '0'`.

**Refreshing the ready-made lists** (`lists_update`) goes to GitHub at regular
intervals, and the ISP can notice that regularity. It is **off** by default,
and you set the interval yourself. The version check, the list refresh,
`byway update` and `byway core` go through byway's proxy inbound: into the
tunnel if GitHub is in your lists (the ready-made byway list has it) or the
mode is "Everything through the VPN", direct otherwise. If the proxy does not
answer, the request is repeated direct, and if that fails too — direct to
GitHub addresses obtained over DoH from `8.8.8.8` and `1.1.1.1`: with a broken
tunnel the router's resolver hands out a placeholder address for GitHub when
it is in the list.

**Auto-update** (`auto_update`) is off deliberately: it restarts the service,
which leaves the whole house without the tunnel for a while. By turning it on
you accept that this happens overnight, at a set hour — 04:00 by default, **by
the router's clock**. The hour is set with the `auto_update_hour` option (0–23);
there is a field on the "Maintenance" tab too.

⚠️ **The router's time zone may not be yours.** Stock firmware keeps time in
UTC, and then 04:00 on the router is 07:00 in Moscow and 14:00 in Vladivostok —
a service restart in the middle of the day. The router's time zone is shown in
LuCI: *System → System Properties* ([OpenWrt
wiki](https://openwrt.org/docs/guide-user/base-system/system_configuration)). Once auto-update is on, `byway doctor`
warns in its "Updates" section if the clock runs on UTC.

Auto-update installs a release no sooner than three days after the router
first sees it (important ones immediately), and only if the first two numbers
of the version match: `0.1.1` to `0.1.4` yes, `0.1.4` to `0.2.1` no. It leaves
a hand-edited byway file alone. If within two and a half minutes
interception does not come up, or the connection through the server that
worked before the update is gone, byway puts the whole previous version back
— program, service, web UI and dictionaries (the copy is
`/etc/byway/prev.tgz`) — and will not install that release by itself again.
A manual `byway update` checks the tunnel the same way and rolls back by
itself on failure; to go back by hand — `byway update --rollback`.

**After a [firmware upgrade](https://openwrt.org/docs/guide-user/installation/generic.sysupgrade)** byway's settings, lists, service and web UI are
kept, but the Xray-core engine is not: its 35 MB are left out of the list of
files kept across upgrades. When the service finds no engine at start, it
installs one itself, in the background: the version that was there (the
number in the file name in `xray_bin`), otherwise the tested one — and
restarts. If that fails, the watchdog retries every 15 minutes; progress and
errors are in `logread -e byway`. On a stock image the firmware upgrade also
removes the packages the installer put there (`curl`, `unzip`, `kmod-nft-tproxy`,
`kmod-nft-socket`): without them the engine cannot install itself, the reason is
in `logread -e byway` ("no unzip — install: …"), and the packages are installed with
the command `byway doctor` gives. Until there is an engine, there is no
tunnel, and with "Block" what went through the VPN is closed. By hand —
`byway core restore`.

---

## Engine version

In full, with a table of what depends on the engine version — [the Xray-core
engine](docs/engine.en.md).

byway is not tied to a version of Xray-core. The installer asks which
**version** you want and picks the source for you: GitHub first, the OpenWrt
packages if that fails; with less than 25 MB free on flash, straight to the
packages. The choices:

- **the one verified with byway** — the default; byway is fully verified on it;
- **the newest one, pre-releases included** — whatever XTLS (the team that
  makes Xray-core) released last ([releases on GitHub](https://github.com/XTLS/Xray-core/releases));
- **the newest stable one** — the last one without the pre-release mark;
- **none** — if you will point at an engine path yourself later.

A version number can also be typed by hand instead of picking from the list.

If Xray-core is already installed (from the OpenWrt packages, for example), the
installer takes it and does not ask about the version. To replace it later —
`byway core`, below.

⚠️ **"Newest" and "stable" can be months apart for Xray-core.** From
`26.4.17` to `26.9.30` XTLS marked every release as a pre-release, and "the
newest stable one" stayed `26.3.27` all that time. Since `26.10.21` releases are
stable again: the newest stable one and the one tested with byway are now the same.

⚠️ **An engine older than `26.10.31` is worth replacing.** It accepts MPTCP by
default, and a vulnerability in the Linux kernel lets MPTCP give remote root
([XTLS note](https://github.com/XTLS/Xray-core/releases/tag/v26.10.31)). Replace it with `byway core tested`.

⚠️ **On MIPS without a floating-point unit there is no GitHub engine at all** —
and that is almost every inexpensive MIPS router. XTLS publishes `mips32le` and
`mips64le` builds only for processors with such a unit. The common router
processors (24Kc on ath79, 1004Kc on mt7621) do not have one, and such a build
dies at once with `Illegal instruction`. Picking another version does not
help: the release has no builds without this requirement (soft-float). The
OpenWrt packages have the same Xray-core built soft-float, and it works. The
installer recognises such a CPU **before** downloading and takes the engine
from there straight away, without spending 35 MB of traffic and flash.
Verified on `mipsel_24kc`. `byway core` refuses on such a CPU; the engine is
updated as a package — `apk upgrade xray-core` or `opkg upgrade xray-core`.

**It is worth keeping the engine fresh.** Xray-core moves fast: transports get
fixed and added. The version is changed with one command:

```sh
byway core              # is there an engine update; below it — file, XTLS versions, space
byway core --check      # only the answer: is there an update
byway core 26.9.9       # install this version
byway core tested       # the version byway is fully verified on
byway core newest       # the newest one, pre-releases included
byway core stable       # the newest stable one
byway core restore      # no engine: version from xray_bin or tested
```

If the engine of the version you want is already next to the current one in
`/usr/local/bin/xray-VERSION`, `byway core VERSION` switches to it without a
download: config check, restart, waiting for the tunnel and a return on
failure; both files stay.

The archive is checked against the SHA2-256 sum from the release. If there is
room for a second engine, the new one goes next to it, and the previous one is
removed only after the tunnel is up on the new one. If there is not (routine
on a router with 40 MB for your own files), the replacement goes through
memory: the tunnel drops for about a minute, and an archive of the previous
version is downloaded in advance for the way back. If interception does not
come up on the new engine (the process is alive, the rules are in place, the
resolver hands out placeholder addresses) or the connection through the
server that worked before the replacement is gone, the previous one comes back
by itself. On a router where the service is off or there is no key, the
tunnel check and the config check are skipped: the engine is replaced without
them, through memory as well. Any replacement needs at least 40 MB of
free RAM, a replacement through memory about 45.

A previous engine from the OpenWrt packages is not removed — uninstall it with
the package manager. If there is no room for a second engine and the previous
one is not in `/usr/local/bin/xray-*` (a package or a path of your own), the
replacement through memory does not start: byway does not delete a file it did
not install. In that case stop the service (`/etc/init.d/byway stop` — a
running engine keeps its flash space even after the file is deleted), remove
the package and install an engine with `byway core tested` (or a version
number): with no previous engine it is simply installed, the path is recorded
and the service starts. That needs 25 MB free on flash — as at installation. Until there is an
engine, there is no tunnel.

`byway update` does not touch the engine: it updates byway only.

In the web UI, the "Xray core" block on the "Maintenance" tab: "Check for a
core update" answers whether a newer version than the installed one exists,
"Install the tested core" installs the version tested with byway in the
background, with progress on the page. Another version — the "Another version" field there, or `byway core
VERSION`; your own engine as a file — console only.

**If the config stopped building after an engine update.** byway verifies
every build with the engine itself, so an incompatibility does not pass
silently. The new config does not replace the previous one, the tunnel keeps
running on the old one until the service restarts, and `byway core` keeps
the previous engine. If the engine was updated as a package and does not
accept the old config, the service does not start after a restart and removes
interception. That already happened with the `h2` and `quic` transports: the
engine no longer accepts them and says they were "removed and migrated to
XHTTP". Since 26.7.11 Xray-core also refuses vless or trojan connections to a
public address without TLS or reality — byway says so plainly. And since
26.3.27 the engine does not let you turn off the server certificate check
(`allowInsecure=1` in the key): the key needs a certificate fingerprint
(`pcs=` or `pinSHA256=`) or a name to check (`vcn=`), or the server needs a
real certificate, and byway says so right away, without handing the config to
the engine. On an engine below these versions byway refuses both cases
itself; for your own server with a self-signed certificate,
`byway set allow_insecure on` lifts the refusal (or "Allow insecure keys" on the Advanced tab; details
in [keys](docs/keys.en.md)). If the engine was updated around
`byway core` (as a package, for example), `byway core NUMBER` can go back
to the version that worked if there is room on flash for a second engine; if
there is not, see above for an engine from a package.

And [report it](https://github.com/tomon-one/byway/issues): if the engine
changed what byway generates, that is fixed in byway rather than worked around
by every user separately.

---

## Removal

The installer puts an uninstall script in place along with the program, so
there is nothing to download:

```sh
byway-uninstall              # settings, lists and byway-uninstall itself stay
byway-uninstall --purge      # remove everything, including the key and the engine downloaded from GitHub
byway-uninstall --dry-run    # show what would be done, change nothing (DRY_RUN=1 works too)
byway-uninstall --help       # arguments
```

⚠️ **Installed a version before 0.1.4?** Then you do not have that file: only
installers from 0.1.4 on put it in place. Download it separately:

```sh
wget -O /tmp/byway-uninstall \
  https://raw.githubusercontent.com/tomon-one/byway/v0.4.3/uninstall.sh
sh /tmp/byway-uninstall
```

If `wget` answers `Operation not permitted`, run `byway plumb off` first: the
removal takes interception down anyway.

The script returns the network to its original state on its own: DNS goes back
to what it was before byway, rules are removed, the service is unregistered.
The network settings are not touched. The engine stays unless the removal is
run with `--purge`: then every `/usr/local/bin/xray-*` file is removed,
including ones put there by hand. An engine from the OpenWrt packages and an
engine at any other path always stay. The packages installed for byway (`curl`,
`unzip`, `kmod-nft-tproxy`, `kmod-nft-socket`) stay too, and the output names
them.

---

## Compatibility

**On real hardware:** Cudy WR3000S v1 (MediaTek MT7981, aarch64), OpenWrt
25.12.5, 25.12.6 and 25.12.7. Developed and used daily: about 700 domains and 300 subnets,
transports ws, xhttp, httpupgrade and tcp+reality. This is the only
combination where byway is verified end to end — with a live tunnel, real
traffic and real flash limits.

**On a test bench** (qemu, x86-64, `generic-ext4-combined` images):

| version | what was verified |
|---|---|
| 22.03.7 | full install with opkg; engine 26.10.21 from GitHub |
| 23.05.6 | install; removal, dry run and `--purge` |
| 24.10.8 | install, engine from GitHub, with opkg; removal and `--purge` |
| 25.12.5 | install with apk; settings import, clearing, list downloads; update from 0.3.0 and rollback |
| 25.12.6 | install with apk; removal and `--purge` |
| 25.12.7 | install with apk; import settings, routes and device rules |

**The engine in the [OpenWrt packages](https://github.com/openwrt/packages/tree/master/net/xray-core) depends on the release:** 22.03 — 1.8.3,
23.05 — 24.12.31, 24.10 — 25.1.30, 25.12 — 26.3.27. From GitHub any version
installs on any release; the packaged engine is used on MIPS without a
floating-point unit, with little flash, when the GitHub one did not download
or did not run, and when xray-core from the packages was there before byway.
On 22.03 that engine has no `xhttp` transport.

**Architectures** (qemu, initramfs, OpenWrt 25.12.5; for non-x86 the virtual
machine runs under full emulation):

| target | what was verified |
|---|---|
| `armsr/armv8` (`aarch64_generic`) | full install from GitHub; the GitHub engine downloaded and ran |
| `malta/le` (`mipsel_24kc`) | full install; the GitHub engine does not run, the one from the OpenWrt packages is taken |

That is installation and environment, not operation under load: no tunnel was
brought up on these virtual machines — a test bench has no key and should not
have one.

"Removal verified" here is meant literally: a snapshot of the system is taken
BEFORE the install and AFTER `uninstall.sh --purge`, and they match byte for
byte — including dnsmasq and firewall settings, cron jobs, nft tables, routing
rules and the list of files kept across firmware upgrades. On 22.03.7 and 23.05.6
that does not hold (on 23.05.6 per the audit's run-3 measurement, before the latest installer
fixes): the packages (`curl`, `unzip`, `kmod-nft-tproxy`,
`kmod-nft-socket` with their dependencies) and an empty `/etc/crontabs/root`
remain; there are no byway traces in nft, routes, dnsmasq, cron or
`sysupgrade.conf`. The dry run is
separately verified to change not a single byte.

**What the bench does not verify, and it matters.** It is x86-64, so the choice
of engine build for your architecture is never executed there — and that is
exactly where a bug already lived (on MIPS the build with the wrong byte order
was downloaded). Flash space in a virtual machine is not limited, so running
out of space at 43.7 MB cannot be reproduced there. The tunnel does not come up
on the bench at all: install and removal are verified, not operation.

There was no other hardware. The list of devices byway has been run on lives in
the [compatibility
reports](https://github.com/tomon-one/byway/issues?q=label%3Acompatibility).
If you ran it, add yours: that is the single most useful thing you can report
right now — and a failure report is worth more than a success one.

---

## Written with an AI

byway's code was written by Claude, to a human's tasks and with a human's
corrections: the link parser, the nft rules and the web UI alike. That proves
nothing by itself — so here is how the generated was told apart from the
verified.

**Code checks by independent AI agents, each with its own topic.** The topics:
data from outside, permissions and secrets, shell mistakes, failure behaviour,
cleaning up after itself, two processes touching one file at once, living
alongside other programs on the router, limits and volumes, clocks and time
zones, whether the README matches what the code actually does. Every finding
was then checked by another agent given the **opposite** task: to refute it,
not to confirm it.

There have been several such checks: of the code, of the web UI, and a second
pass over the code that ran in four rounds. Everything they found is closed.

**What reading does not catch — and what was done about it.** Two bugs were
missed by every reading pass; both were caught by the `nft -c` syntax check.

First: a rule chain was named `fwd`, which is a reserved word in nft — so the
Linux kernel rejected the **whole** table along with it, and the subnet side of
the kill switch had never loaded since the day it was written. The error was
muffled by `2>/dev/null || true`, so nothing showed up in the log either.
Second: the check compared the new rules against the previous table while it
was still loaded, and so found an error in a correct set of rules.

Three passes read those lines and saw neither. Hence three test benches —
automated checks that run **every** variant of what byway hands to other
programs: firewall rules through `nft -c`; the engine config through Xray-core
itself, the dnsmasq settings snippet through `dnsmasq --test`; UCI edits and
cron jobs against a stand-in configuration.

**Every config build is verified by the engine itself** — `xray run -test`. If
it is not accepted, the working config is not replaced and the tunnel keeps
running on the previous one.

**It runs every day on a live router** — the one this README starts with.

Day-to-day operation was tested on one router model with OpenWrt 25.12.
IPv6 through SOCKS was tested on a bench. Full removal was tested on a live
router once.

---

## License

[GPL-2.0](LICENSE) — the same one OpenWrt itself lives under.

<sub>Built long before daylight</sub>
