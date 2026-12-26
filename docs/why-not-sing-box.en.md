# Why byway runs on Xray-core

[README](../README.en.md) · [Русский](why-not-sing-box.md)

byway uses Xray-core for XHTTP and mKCP connections and reads its access log
to collect usage statistics. A second engine would need its own config
generation, key validation and data collection.

This comparison reflects the versions reviewed on 14 November 2026.

## Transports and packages

sing-box 1.14.4 lacks XHTTP and mKCP. The `sing-box-extended` fork has both
(`v2rayxhttp` and `v2raykcp`) and would require a separate installation
outside the OpenWrt package repositories. The fork updates its XHTTP support
to keep pace with changes in Xray. For example, 1.14.3-extended-2.7.3 includes
XHTTP fixes from Xray.

Available features depend on the build. OpenWrt's `sing-box-tiny` package
omits gRPC. The config format also varies by version. For example, the DNS
server format changed in 1.12. byway would need to account for the engine
version and the features included in the build.

## Usage and capabilities

Xray-core's access log lets byway count how often domains from the list are
used. sing-box exposes connections through the Clash API, which would
require a separate way to collect usage statistics.

OpenWrt handles traffic interception and routing by mark. Both engines have
a transparent proxy inbound and DNS with fake addresses. sing-box can select
a server automatically and supports additional protocols, including TUIC,
AnyTLS and ShadowTLS. byway already supports Hysteria2 and WireGuard through
Xray-core.

## Storage on the router

Package sizes for OpenWrt 25.12.5 on `mipsel_24kc` at the time of comparison:

| Package | Size |
|---|---|
| `sing-box` 1.13.21 | 15.3 MB |
| `sing-box-tiny` 1.13.21 | 10.8 MB |
| `xray-core` 26.10.21 | 10.7 MB |

An unpacked engine takes about 30 MB. On many routers with 8–16 MB of flash,
that already calls for an external drive. A soft-float sing-box build can
run on MIPS without an FPU, with the same storage constraints.

## When to revisit the decision

- XHTTP and mKCP become available in sing-box or in a build packaged for OpenWrt.
- An additional sing-box protocol such as TUIC solves a concrete connection
  problem for users.
- The config format stabilizes enough to support across engine versions.

If you have used sing-box on OpenWrt, share your experience on [GitHub Issues](https://github.com/tomon-one/byway/issues).
