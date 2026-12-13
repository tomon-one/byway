# Why byway runs on Xray-core only

The short answer: **upstream [sing-box](https://sing-box.sagernet.org/) is a good engine, but it gives byway nothing and
costs a lot.** The `sing-box-extended` fork does have xhttp/kcp, but it is a
fork rather than a package from the feeds, and it does not remove the other
objections. Below are the numbers behind the decision, so the question does not
have to be asked again.

Decided on 7 September 2026. Re-checked on 14 November 2026: upstream
sing-box 1.14.4 still has neither xhttp nor kcp; the `sing-box-extended` fork
has both. The decision stands for now, but the reason has narrowed: it is not
that sing-box cannot, it is that only a fork can.

---

## What would have been easy

byway's plumbing genuinely does not depend on the engine. Traffic interception,
address substitution and accepting the router's own traffic are defined by three
numbers: the interception port, the address of the built-in resolver and the
pool of placeholder addresses. Both engines provide all three.

In fact three things are neater in sing-box than in Xray-core: it has dedicated
inbound types where Xray uses one universal inbound with flags, and a ready-made
auto-pick between several servers instead of two mechanisms wired together.

So "impossible" is not the issue. The trade is.

---

## What sing-box cannot do

### The xhttp and kcp transports

**Upstream sing-box 1.14.4** (2026-10-24) knows only HTTP, WebSocket, QUIC,
gRPC and HTTPUpgrade; its documentation says "No mKCP transport" explicitly,
and xhttp has never appeared. PRs #4326 (xhttp) and #3879 (xhttp+kcp) were
closed unmerged in July 2026. So the ordinary `sing-box` from the OpenWrt feeds
will not carry xhttp/kcp keys.

**The `sing-box-extended` fork** (`shtorm-7`, 1.14.3-extended-2.7.3,
2026-10-19) added `v2rayxhttp` and `v2raykcp`; release 2.7.3 includes "port
upstream Xray fixes" for xhttp. So the rumour is right: xhttp exists in the
fork, and compatibility with new Xray is maintained there. But it is a fork,
not a package from the feeds.

For byway this means the second engine would not be `apk add sing-box` but a
dependency on a third-party fork, its releases and its catch-up with Xray. The
xhttp compatibility track (broken after an Xray change, fixed in 2.7.3) is one
more thing to watch.

### Usage accounting

byway can show which sites from your list you actually use — that helps you
decide what to drop from it. The data comes from Xray-core's access log.

sing-box has no separate access log: `log` only has `disabled`, `level`,
`output` and `timestamp`. The Clash API exposes a connection list (YACD reads
it), but that is a different mechanism and a different shape; byway's usage
accounting does not work on it without separate code. So the feature would
either disappear on the second engine or require a separate parser for another
source.

### Two incompatible config dialects

Over its recent releases sing-box removed a fair amount from its configuration:
legacy DNS server forms (1.12), DNS cache and ACME (1.14), the TUN stack
(1.15), GeoIP and Geosite database support (1.8). A config written for the
version shipped in your firmware may be rejected by a newer one, and the other
way round.

byway would have to detect the engine version and branch on it — on top of
branching on the engine itself.

### And a third dimension: how the package was built

OpenWrt firmware carries two package variants, the regular one and `-tiny`. The
`-tiny` build has no gRPC support. The regular one's feature set depends on the
options chosen when that firmware was built, and you cannot tell from the
version number — only by asking the binary itself.

byway would have to work out not just "which engine" and "which version" but
"how was it built". Three dimensions where today there are none.

---

## What sing-box offers in return

Protocols Xray-core does not have: TUIC, AnyTLS, ShadowTLS, Naive, Snell, SSH
and others. Hysteria2 and WireGuard used to be on this list: WireGuard has been
in Xray for a long time, Hysteria2 appeared in 26.3.27 (release notes), and
byway parses both links since release 0.2.4. Of what remains, mostly TUIC gets
asked for.

Like Hysteria2, it runs over QUIC, that is, over UDP. In some regions of Russia UDP is the first thing to be
throttled — long and widely documented, and matching what we see on a working
router. So the gain is smaller than the length of the list suggests: a protocol
that gets throttled first is a poor replacement for one that works.

---

## The argument that did not hold up

There was one more argument, and it looked like the strongest. Xray-core is
published for MIPS **only in a hardware floating point build**, and the common
cheap routers (24Kc, 1004Kc cores) have no FPU — such a file simply does not run
there. sing-box does publish softfloat builds.

Checking it cancelled the argument. What had to be counted was not the size of
the engine but the flash of those routers: devices with 8 MB of flash often have
under a megabyte for changes, and 16 MB ones three to eight. An unpacked engine
takes about thirty megabytes, **either of them**. byway will not install on such
hardware with any engine; the only route there is moving the system onto a USB
drive.

A softfloat build solves a problem that cannot be solved on that hardware
anyway: it produces a file with nowhere to go.

---

## Sizes, for completeness

Packages from OpenWrt 25.12.5 firmware, `mipsel_24kc` architecture:

| package | size |
|---|---|
| `sing-box` 1.13.21 | 15.3 MB |
| `sing-box-tiny` 1.13.21 | 10.8 MB |
| `xray-core` 26.10.21 | 10.7 MB |

`sing-box-extended` is not in the OpenWrt feeds: it would have to be installed
as a separate build. Two engines side by side will not fit on a router with
modest flash, so it would have been a choice of one at install time, not a
switch.

---

## What would have to change for us to revisit

None of these on its own overturns the decision — the objections add up, and
removing one leaves the rest. But each removes an objection, and if two of them
come together the analysis is worth redoing:

1. **xhttp and kcp appear in upstream sing-box**, not only in a fork — then the
   second engine becomes an ordinary package rather than a third-party build.
   The `sing-box-extended` fork has already closed this point, but at the cost
   of depending on the fork.
2. **The `sing-box-extended` fork enters the OpenWrt feeds or becomes
   official** — then it can be installed as a package instead of a side build.
3. **Real demand appears for TUIC** from people for whom it genuinely works
   better — on their line, not in theory. (byway parses Hysteria2 since
   0.2.4.)
4. **sing-box configs stop drifting between versions** — then the branching
   becomes one-dimensional.

None of this is in upstream yet; the fork closes only the transports, not the
other objections. So byway stays on one engine. This is not about sing-box
being worse; it is about a second engine helping nobody here while being able
to confuse.

If your experience differs, [tell us](https://github.com/tomon-one/byway/issues).
