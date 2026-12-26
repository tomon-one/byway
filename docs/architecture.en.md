# How byway works

byway makes two routing decisions. On the router, nftables selects packets for interception. Xray-core then chooses an outbound for each connection. An address in an nft set alone does not prove that the traffic went through the VPN.

[Packet path](#packet-path) · [DNS](#dnsmasq) · [Failures](#if-xray-fails-to-start) · [Restarts](#when-xray-restarts) · [Diagnostics](#where-to-look) · [Русский](architecture.md)

## Packet path

This example uses a listed site, a device on `br-lan` and the default IPv4 settings. The address `198.18.0.7` is illustrative.

```text
1. DNS    br-lan → dnsmasq → Xray (127.0.0.42:53) → FakeDNS → 198.18.0.7
2. TCP    br-lan → 198.18.0.7:443 → inet byway → TPROXY :1602
3. Linux  mark 0x100000 → ip rule → table 100 → lo
4. Xray   tproxy-in → FakeDNS → example.org → proxy
```

1. The device asks the router for the address of `example.org`. For a listed domain, [FakeDNS](https://xtls.github.io/en/config/fakedns.html) returns a synthetic address from `198.18.0.0/15`. The router does not need the site's real address at this stage.
2. When the device connects, the `prerouting` chain passes the packet to the [transparent proxy](https://docs.kernel.org/networking/tproxy.html). The original destination address and port stay intact.
3. The rule `fwmark 0x100000/0x100000 lookup 100` selects table 100. Its `local default dev lo` route delivers the packet to a local Xray socket. On shutdown, byway only removes a route it created.
4. Xray looks up the name in its FakeDNS table and evaluates routing rules in order. In this example the main list matches, so the VPN server resolves the site name when connecting.

### How nftables selects packets

[nft.uc](../src/uc/nft.uc) generates the rules. Run `byway nft` to see the expected rules and `nft list table inet byway` to compare them with the live rules.

- `prerouting` runs at priority `-99`. For networks in `interface`, byway skips private and reserved destinations before checking existing transparent sockets. Setting the routing mark preserves unrelated bits.
- In `lists` mode, byway intercepts TCP and UDP to synthetic addresses and listed subnets, plus external IPv4 TCP and UDP from devices set to `vpn`. In `all` mode it intercepts all remaining external TCP and UDP.
- If the socket cannot accept the packet, byway always drops packets to FakeDNS addresses. With `on_failure=closed` it also drops other packets selected for interception.
- The `input` chain blocks direct network access to the TPROXY ports. The `firewall.bywaytproxy` rule accepts marked packets even from a guest zone with `input REJECT`. If the mark changes or the rule is missing, `byway plumb on` updates the firewall.

Devices outside `interface` may also receive synthetic addresses from a shared dnsmasq instance. For local sources, byway sends those connections to `tproxy-direct` (normally port 1604). Xray recovers the name using FakeDNS alone and connects directly. Rules prevent connections back into private networks and the pool itself.

### How Xray evaluates rules

[gen.uc](../src/uc/gen.uc) builds the rules in the following order. The first match wins.

| Priority | Match | Action |
|---|---|---|
| 1 | `dns-in` and internal `dns-query` requests | Built-in DNS, then the outbound set by `dns_route` |
| 2 | `tproxy-direct` | Block private and synthetic destinations, then connect directly |
| 3 | Device IPv4 address | `vpn` first, then `direct` |
| 4 | Domain or subnet on a route list | Another key, an [interface](interface.en.md), direct access or blocking |
| 5 | `lists` mode | Send listed domains and subnets and the test domain `example.com` through the VPN |
| 5 | `all` mode | Connect directly to VPN servers and, with `ru_direct=1`, to `.ru`, `.рф` and `.su` domains |
| 6 | Remaining private, reserved and synthetic addresses | Block |
| 7 | Remaining TCP and UDP | Direct in `lists`, through the VPN in `all` |

**A device rule overrides even a block on a route list.** It matches the source IPv4 address. Reserve that address in DHCP. If `vpn` and `direct` overlap, `vpn` wins. IPv6 follows the general rules.

Starting with Xray 26.5.9, byway uses `IPIfNonMatch` and checks resolved IPs with `finalRules` on direct and interface outbounds. Earlier versions use `IPOnDemand`. See [keys and server selection](keys.en.md).

### When to list both a domain and a subnet

A browser using its own DNS gets the site's real IP address. In `lists` mode the connection may bypass interception unless that address is on a listed subnet. Conversely, Xray can recover the name from HTTP, TLS or QUIC and resolve it to a different CDN address. For such services, list both the domain and known service subnets. Adding an entire shared hosting network will also affect unrelated sites.

## The router's own traffic

Programs on the router can use the VPN in two ways.

- The local HTTP proxy at `127.0.0.1:1603` (`local_proxy_port`) works without transparent interception. The downloader and tunnel check use it. If a download fails, the downloader can retry directly.
- With `router_via_vpn=1`, the `output` chain marks TCP and UDP to the FakeDNS pool. Subnets also apply when Xray runs under a separate UID. Marked packets return to `prerouting` via `lo`. Selecting `all` for clients does not automatically tunnel all router traffic.

To prevent loops, byway excludes Xray sockets by UID or `self_mark`. The bits of `self_mark` (normally `0x400000`) and `mark` (`0x100000`) must not overlap. The `engine_local` chain restricts new connections from Xray to the router's own addresses except loopback and port 53.

## IPv6

With the default `ipv6=0`, the built-in DNS uses `UseIPv4`. Devices that obtain IPv6 addresses elsewhere may connect directly. If an IPv6 default route exists, `byway doctor` warns about this.

With `ipv6=1`, byway adds `fakeip6`, `privnets6` and `subnets6` sets, a policy rule and a local IPv6 route. Since `fc00::/18` falls within `fc00::/7`, the pool check precedes the private address exclusion. IPv6 remains experimental. Lab tests over SOCKS do not cover a native IPv6 ISP connection.

## QUIC

With the default `block_quic=1`, the `input` chain rejects marked UDP traffic to port 443 when the packet matches a QUIC v1 or v2 long header. Browsers can switch to TCP without waiting for UDP over a TCP tunnel to time out. Other UDP traffic is unaffected by this rule.

## dnsmasq

[byway](../src/uc/plumb.uc) checks the Xray DNS listener before enabling interception. A lookup of `example.com` must return a pool address. The local FakeDNS response is enough for this check. byway tries up to 15 times at one-second intervals and stops early if it cannot find the Xray process five times in a row.

[Directory discovery](../src/uc/dnsmasq.uc) covers all dnsmasq instances. byway writes a temporary `byway-dns.conf` into each detected `conf-dir`. With the default settings the file contains the following lines.

```ini
server=127.0.0.42
no-resolv
server=/use-application-dns.net/
```

`no-resolv` disables the system resolver list. Manually configured dnsmasq servers remain active and can receive some queries. If no configuration directories are found, byway issues a warning. Subnet rules still work, while domain routing depends on where queries actually go.

- FakeDNS covers custom and ready-made lists, active route lists and the test domain. `skipFallback` prevents unrelated domains from receiving synthetic addresses when normal resolvers fail.
- Other queries go to `dns_upstream` and `dns_upstream2`. Use `dns_bootstrap` for resolvers specified by name. With `dns_route=direct` you can use a local TCP resolver on a separate port, such as `tcp://127.0.0.1:1053`.
- With `dns_route=tunnel`, byway resolves VPN servers in advance and writes their addresses to `dns.hosts`. Otherwise reaching the server would require a working tunnel. When DNS is unavailable, byway tries the address from the previous configuration.

The FakeDNS mapping lives in Xray memory and disappears on restart. If dnsmasq has already loaded the unchanged file, byway clears its cache with `SIGHUP`. Reading a new file requires a dnsmasq restart. With less than 256 KiB free in `/tmp`, byway defers the DNS switch. During automatic recovery the next check retries it.

## If Xray fails to start

`on_failure` controls what happens when Xray fails to start or interception cannot be configured. If only the remote VPN server is unreachable and local Xray is running, this setting does not switch connections to direct access.

| Setting | Behaviour on failure |
|---|---|
| `closed` with `lists` | dnsmasq blocks plain domain names on the list. nftables restricts listed subnets and external IPv4 TCP/UDP from devices set to `vpn`. |
| `closed` with `all` | The `inet byway_block` table blocks forwarding from selected networks with local traffic exceptions. |
| `open` | Once interception is removed, devices may connect directly, including to listed destinations. |

The default is `closed`. The service enables blocking before starting Xray. Direct LuCI and SSH access uses `input`, while forwarding restrictions apply in `forward`. The router can still reach the VPN server.

Domain blocking has limits. dnsmasq cannot reproduce `keyword:` or `regexp:` rules. A device using independent DNS or a cached IP can bypass a name-based restriction. Check `byway status`. A value of `none` in `/var/run/byway-blocked` means blocking is inactive. This can indicate an empty list or a failure to apply the rules.

## When Xray restarts

**`byway health` does not restart the tunnel.** It checks the process, server connectivity, HTTPS through the local proxy and a DNS response. The traffic check also requires the nft table, policy rule and local route. Four successful checks do not confirm the route of every device.

The [procd service](../etc-init.d-byway) starts at priority 21. When the Xray process exits, procd tries to start it again after five seconds (`respawn 3600 5 0`). This can happen between health checks.

On `/etc/init.d/byway reload`, the service compares settings with the last successfully applied state in `/var/run/byway.applied`.

| Change | Service action |
|---|---|
| byway enabled or disabled | Start or stop Xray |
| Binary, process user, memory limit or Xray configuration | Restart Xray. Active connections may drop |
| Interception rules only | Reapply the rules without restarting Xray |
| No change | Leave the process and rules in place |

### Building the configuration

`byway gen` merges lists, validates UCI settings and writes a candidate JSON file to `/var/run/byway-config.new.json`. Invalid list entries go to `/var/run/byway-bad-entries`. If `xray run -test` rejects the file, the active configuration stays intact. At startup the service can use the previous configuration if it still passes validation.

If the file is unchanged, byway skips the write. Otherwise it checks free space and the size of the copy before renaming it into place. Running `byway gen` alone does not restart Xray.

With `procd-ujail`, Xray normally runs as the `byway` user. Without isolation or with `xray_root=1`, it runs as root. The default soft `GOMEMLIMIT` is 40% of RAM with a 32 MiB minimum. Check `byway status` for the active limit. See [memory and Xray versions](engine.en.md).

## Scheduled jobs

| Cron job | Schedule | Purpose |
|---|---|---|
| `byway pulse` | Every minute except when `watch` runs | Check whether Xray has stopped or recovered |
| `byway watch` | Every 5 minutes | Check interception and DNS, run scheduled updates |
| `byway stat` | At seven minutes past the hour | Refresh address mappings and process the access log |

### Recovery after a crash

1. If the service is enabled and registered in procd but Xray is missing, [watch.uc](../src/uc/watch.uc) immediately requests the blocking policy set by `on_failure`.
2. If a second consecutive check finds Xray missing and dnsmasq still points to Xray, byway removes interception. With `closed` the block remains in place.
3. When Xray returns, byway restores interception even with `guard=0`. If another operation is in progress or dnsmasq has not yet loaded its settings, byway checks again later. A `(pending)` entry means recovery is incomplete.

With `guard=1`, `watch` also restores a missing nft table, policy rule, local route or DNS forwarding while Xray is running. Running `byway plumb off` marks interception as manually disabled. Automatic recovery pauses until `byway plumb on` or a reboot.

### Updates and statistics

- When scheduled list downloads are enabled (`lists_update`), attempts are at least 30 minutes apart. After downloading, `watch` calls `reload`. A change to the resulting configuration can interrupt the VPN.
- With `dns_route=tunnel`, byway checks the server addresses in `dns.hosts` against DNS every hour. If the old address disappears from the answers and a new one is available, byway rebuilds the configuration and calls `reload`.
- Update checks and installation are configured separately. Automatic installation is off by default. Updating byway or replacing Xray can interrupt the VPN. See the [command reference](commands.en.md) and [Xray guide](engine.en.md).
- For usage statistics in `lists` mode, enable `show_usage`. The access log can contain visited addresses. Run `byway top` for a summary.

## LuCI

Long-running operations such as testing a key, importing settings and updating use [byway job](../src/service/job.sh). Only one job runs at a time. LuCI polls the log separately. The exit code of `byway job log` is `3` while running, `0` on success and `1` on failure. After a browser timeout, check the job log before retrying.

## Files

| Router path | Purpose |
|---|---|
| `/usr/local/bin/byway`, `/usr/bin/byway` | Program and symlink for SSH sessions. One file contains both the shell wrapper and ucode program |
| `/var/run/byway-cache-*.uc`, `*.ucc` | Extracted source and bytecode. The name depends on the byway build and installed ucode runtime |
| `/etc/init.d/byway` | Startup, shutdown and reload via procd |
| `/etc/config/byway` | [UCI settings](../etc-config-byway), routes and devices |
| `/etc/config/byway_key` | Keys, subscription URL and custom JSON. Mode `600` |
| `/etc/byway/domains.lst`, `subnets.lst` | Custom domains and subnets |
| `/etc/byway/presets/`, `/etc/byway/routes/` | Ready-made lists and route lists |
| `/etc/byway/config.json` | Active Xray configuration. May contain keys |
| `/etc/byway/before-import/`, `/etc/byway/prev.tgz` | Settings and key before import, and program files before an update |
| `/etc/byway/health.log`, `/etc/byway/usage.tsv` | State changes and usage statistics |
| `/var/run/byway/access.log`, `/var/run/byway-job.log` | Xray access log and LuCI background job output |

Files under `/var/run` and `/tmp` disappear on reboot. For firmware upgrades that keep settings, the installer adds byway files to `/etc/sysupgrade.conf`. The Xray binary is excluded. If it is missing and no alternative is installed alongside it, the service tries to restore it. With a valid clock and the service enabled, `watch` retries at most once every 15 minutes.

## Where to look

| What to check | Router command |
|---|---|
| Service, VPN, traffic and DNS | `byway health` |
| Settings and dependencies | `byway status`, `byway doctor` |
| Configuration summary without the key | `byway show` |
| IPv4 rules and routes | `ip rule`, `ip route show table 100` |
| IPv6 rules and routes | `ip -6 rule`, `ip -6 route show table all` |
| Xray and dnsmasq responses at the default addresses | `nslookup example.com 127.0.0.42`, `nslookup example.com 127.0.0.1` |
| Service and Xray events | `logread -e byway`, `logread -e xray` |

If checks disagree, start with [troubleshooting by symptom](troubleshooting.en.md). Remove personal data before sharing logs.
