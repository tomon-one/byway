# When byway does not work

[README](../README.en.md) · [Русский](troubleshooting.md)

Run `byway health` on the router over SSH, then find your symptom:

- [Nothing goes through the VPN](#nothing-goes-through-the-vpn) or [one site does not open](#one-site-does-not-open)
- [A device bypasses the VPN](#one-device-bypasses-the-vpn) or [the guest network cannot use the tunnel](#guest-network-without-the-tunnel)
- [Pages are slow to load](#sites-through-the-vpn-load-with-pauses-messages-leave-half-a-minute-late) or [the tunnel keeps dropping](#the-tunnel-drops-now-and-then)
- [Problems after an update](#stopped-working-after-an-update) or [internet access is blocked](#block-shut-off-the-internet)

## Where to start

### `byway status`

Check the warnings and the `nft table`, `ip rule` and `route` lines.
The `in tproxy` counter increases as byway intercepts packets. The
`dnsmasq ->` line shows where DNS queries go, and `fakeip` shows the
reply for the first listed domain. In LuCI, open Maintenance → Full status.

If the configuration was built for a different mode, run
`/etc/init.d/byway reload`. This updates the configuration and restarts
the service when necessary.

### `byway health`

| Check | What it tests |
|---|---|
| `service` | Whether Xray is running |
| `vpn` | Whether the server’s TCP port is reachable. This check is limited for UDP keys and custom configurations |
| `tunnel` | Whether a request to `example.com` succeeds through the byway proxy. It also checks for interception rules |
| `dns` | Whether the byway resolver returns a placeholder address for `example.com` |

These checks are on the Overview tab in LuCI. If the service has just
started, wait 30 seconds and run the checks again. Even if all four checks
pass, test the connection from a client device: the command opens the test
site through the local proxy.

### `byway doctor`

Checks the router, key, lists and network. Start with `[ !! ]` and
`[ ?? ]` entries. The lines below them explain the cause or the next
step. In LuCI, open Maintenance → Check the environment.

### `byway report`

Collects router details, routing options, check results and excerpts from
the logs. In LuCI, open Maintenance → Collect a report. Review the report
before [sharing it](#how-to-report-a-problem).

### `logread -e byway` and `logread -e xray`

The first filter shows service messages and state changes. The second
shows Xray errors and warnings at the default log level.

### State log

Open Maintenance → State log or read `/etc/byway/health.log`. byway adds
entries when the state changes. A different `pid` and `(restart)` indicate
that Xray restarted. `(healed)` means byway restored the interception rules,
and `(failed)` means restoration failed. `(down)` means Xray stopped, and
`(nodns)` records that interception was removed after a follow-up check.
`(pending)` means recovery will continue at the next check.
See [recovery after a crash](architecture.en.md#recovery-after-a-crash).

## Nothing goes through the VPN

Start with the first `fail` line in `byway health`.

1. **`service`.** Run `byway doctor`, then `/etc/init.d/byway restart`
   and check `logread -e byway`. If Xray is missing after a firmware
   upgrade, the service may restore it in the background. To restore it
   yourself, run `byway core restore`. If Xray rejects the configuration,
   run `byway gen` for the cause. The draft is in
   `/var/run/byway-config.new.json`. While the service uses the previous
   configuration, recent settings changes are inactive. If Xray keeps
   restarting, check `logread -e xray` and the `procd-ujail` configuration.
2. **`vpn`.** Check the server address and port. `byway check` parses the
   key without connecting, while `byway probe` makes a request with the key.
   Pass another key as an argument to test it, or run `byway probe --all`
   to test all automatic-selection keys. If there are TLS errors, check the
   router’s clock.
3. **`tunnel`.** If `vpn` shows `ok`, the server’s port responds but the
   request through the VPN failed. Check `logread -e xray | tail -30`.
   If `byway probe` succeeds, restart the service and run `byway health` again.
4. **`dns`.** Compare `dnsmasq ->` in `byway status` with the byway
   resolver address, `127.0.0.42` by default. If Xray is running but
   dnsmasq sends queries elsewhere, run `byway doctor` and `byway plumb on`.

If every check passes but client traffic goes directly, check the
`nft table`, `ip rule` and `route` lines in `byway status`.
`byway plumb on` installs missing rules. If the rules are present and
`in tproxy` does not increase when you open a site, check the
[device’s DNS](#one-device-bypasses-the-vpn) and [byway interfaces](#guest-network-without-the-tunnel).

## One site does not open

1. On the router, run `nslookup DOMAIN 127.0.0.1`. A listed domain normally
   returns an address from `198.18.0.0/15`. If you get its real address,
   check the list, `/etc/hosts` and the lines that `byway gen` reports as
   discarded. A plain entry includes subdomains. A `full:` entry matches
   only the exact name.
2. If the page opens but sign-in or videos fail, check the Network tab
   in your browser’s developer tools. Add any domains that also need to go
   through the VPN. A subnet entry may need matching domain entries too:
   if Xray uses a hostname from the connection, it can resolve to a
   different IP address.
3. After editing lists in the shell, run `/etc/init.d/byway reload`.
   In LuCI, click Save & Apply. If the device cached the old address,
   restart the browser or wait for the entry to expire.
4. Run `PROBE_URL=https://DOMAIN/ byway probe` to test a request through
   the server separately from interception. Even HTTP 403 and 302 count as
   responses. A passing check does not guarantee that the site allows access.

To see the route a connection took, temporarily set Advanced → Log detail
to “every connection”:

```sh
grep 'tproxy-in -> ' /var/run/byway/access.log | tail -20
```

`-> proxy` means traffic used the VPN, and `-> direct` means it went
directly. For a listed domain, look for the placeholder address returned
by `nslookup`. The log contains addresses that people on your network
visited. Restore the previous log level when finished. If statistics
collection is enabled, `byway top` shows which entries were used, and
`byway stat` updates the statistics immediately.

## One device bypasses the VPN

In “By lists” mode, run `nslookup example.com` on the affected device.
With the default pool, expect an address from `198.18.0.0/15`. If you get
a real address, check Private DNS on Android, DNS profiles on iOS and
macOS, and secure DNS settings in your browser.

Firefox may turn off automatically enabled DoH if
`use-application-dns.net` returns `NXDOMAIN`. Manually enabled DoH ignores
that signal. Redirecting DNS on port 53 also leaves encrypted queries
untouched. Subnet rules can still intercept traffic by destination address.
In “Everything through the VPN” mode, byway intercepts traffic from the
selected networks even when a device uses its own DNS.

## A device must go fully through the VPN or past it

Open Network → Devices in the byway panel and add a rule by IP address.
Device rules take precedence over lists and routes. In “By lists” mode,
a `vpn` rule intercepts outbound IPv4 TCP and UDP traffic from a device
on a selected network, even if the device uses its own DNS.

`byway doctor` warns when a device is outside the selected networks.
`byway gen` reports invalid IP addresses.

## A route into an interface does not work

1. Run `ip link show`. The device should exist and have the `UP` flag.
2. Under Lists → Per-key routes, check the “Interface” field. The name
   must match the device name shown by `ip link show`.
3. With WireGuard or AmneziaWG, make sure the peer’s `AllowedIPs` covers
   the intended destinations.

`byway doctor` reports missing or inactive interfaces. See the
[interface guide](interface.en.md) for setup details.

## Guest network without the tunnel

1. In the byway panel, check whether the guest bridge is listed under
   Network → Interfaces. Use `uci get network.NETWORK.device` to find
   the bridge name. If you have only `br-lan` and `br-guest`, run:

   ```sh
   byway set interface br-lan br-guest
   ```

   The command replaces the whole interface list. Include any other
   bridges you want to keep.
2. Allow guests to send DNS queries to the router. In “By lists” mode,
   guests using another resolver generally rely on subnet rules. If guests
   use the router for DNS but their bridge is outside the byway list,
   listed sites can open directly even with a placeholder address.
3. If `byway doctor` reports a missing firewall rule for marked traffic,
   run `/etc/init.d/byway restart`. The service recreates the
   `byway-tproxy` rule that restrictive guest zones need.

In “Everything through the VPN” mode, networks outside the interface list
also stay outside the protective block.

## Sites through the VPN load with pauses, messages leave half a minute late

QUIC on some tunnels can cause delays while an app waits to retry over
TCP. Check “Reject QUIC for sites through the VPN” on the Network tab and
look for a `reject` counter on the UDP 443 rule:

```sh
nft list chain inet byway input
```

The setting is on by default. If it is off, try `byway set block_quic on`.
If the counter increases and the delays persist,
[check the logs, the VPN server and WAN](#the-tunnel-drops-now-and-then).
With Hysteria2 and WireGuard keys, the tunnel itself uses UDP and you can
turn this setting off.

## The tunnel drops now and then

Running `byway health` does not restart the VPN. If a drop coincides with
a list update or a server address change, check `logread -e byway`.
See [when Xray restarts](architecture.en.md#when-xray-restarts).

| Symptom | What to check |
|---|---|
| The Xray `pid` changes | Check `logread -e xray` and `dmesg \| grep -i killed`. An OOM message means Linux stopped Xray after running out of memory |
| Frequent `(healed)` entries | Look for restarts of the firewall or another service that changes interception rules |
| The `pid` stays the same, but Xray reports `failed to dial`, `EOF` or timeouts | Run `byway probe` a few times. Check the server or try another key |
| WAN drops along with the VPN | Check `logread -e netifd \| tail -20` and `ifstatus wan` |

`byway status` shows Xray’s memory usage. The default `GOMEMLIMIT` is
40% of router memory, with a minimum of 32 MiB. To set your own limit,
run a command such as `byway set xray_memlimit 64MiB`. Use `0` to disable
the limit. This setting gives the garbage collector a target without
imposing a fixed cap.

## Stopped working after an update

- **The browser shows the old panel or errors.** Bypass the browser cache
  when you reload (Ctrl+Shift+R, or Cmd+Shift+R on macOS).
- **The service failed after updating byway.** Check `byway status` and
  `logread -e byway`. byway waits up to 150 seconds for the tunnel to
  recover and restores the old version if its checks fail.
  If automatic rollback failed, check the available flash space and
  retry `byway update --rollback`. It restores `/etc/byway/prev.tgz`.
- **Installation stopped at signature verification.** Check that
  `usign` is installed and that the release files are available.
  A verification failure stops installation.
- **The problem started with a different Xray version.** Run `byway gen`
  to see why Xray rejects the configuration. For TLS errors, check the
  server settings and certificate. Run `byway core tested` to install the
  version tested with byway. On MIPS without an FPU, use the OpenWrt
  package. For storage, memory and recovery details, see the
  [Xray guide](engine.en.md).

Automatic updates are off by default. Check `byway status` and the system
log for the result of an automatic update. After automatic rollback, byway
skips that release in future automatic updates. After resolving the issue,
you can run `byway update` again.

## Programs on the router itself hang on list sites

Check “VPN for programs on the router” on the Network tab. When the option
is off, a program may get a placeholder DNS address but its connection will
miss the tunnel. To turn it on, run:

```sh
byway set router_via_vpn on
```

This sends TCP and UDP traffic to listed domains through the VPN. It also
handles listed subnets when Xray runs as a separate user. To test a single
request, use byway’s local HTTP proxy. The default address works with
`curl --proxy http://127.0.0.1:1603 …`.

## IPv6 bypasses the tunnel

IPv6 interception is off by default. If the router has external IPv6
connectivity, a device can use an address it obtained outside the byway
resolver and connect directly. You can disable IPv6 on WAN if you do not
need it. To turn on experimental interception, run `byway set ipv6 on`.
This has been tested through SOCKS in a lab. IPv6 ISP testing is still pending.

`byway doctor` checks the rules and local route. If dnsmasq rebind protection
discards placeholder IPv6 addresses, check the warning from `byway doctor`.
In this situation, IPv6 subnet rules may work while domain rules fail.

## A setting was not saved: no room on the flash

Run `df -h /overlay`, free some space and save the setting again. If byway
reported a damaged file and named a backup such as `/var/run/byway-PACKAGE.uci`,
free the space first, then restore the file:

```sh
cp /var/run/byway-PACKAGE.uci /etc/config/PACKAGE
```

Replace `PACKAGE` with the package named in the message, then reload the
service with `/etc/init.d/byway reload`.

## Another interceptor next to byway

Start with `byway doctor`. It warns about known interception services,
ports in use, unexpected rules and DNS configuration conflicts. Check
whether another service manages the same network. To inspect the rules
yourself, run:

```sh
nft list tables
ip rule show
ip route show table 100
```

byway uses the nft table `inet byway`, plus `inet byway_block` when blocking
traffic. The expected route in table 100 is `local default dev lo`.
Check dnsmasq upstream settings and whether other files conflict with
`byway-dns.conf`. `byway presets` reports overlap with
`/opt/zapret/ipset/zapret-hosts-user.txt`. Check zapret2 lists separately.

## "Block" shut off the internet

First, run `byway status`. A blocked-access warning means Xray or the
interception rules did not start. In “By lists” mode, the block covers
listed domains and subnets, plus traffic from devices with a `vpn` rule.
In “Everything through the VPN” mode, it covers external traffic from the
selected networks. LuCI and SSH on the router remain reachable.
In “By lists” mode, `keyword:` and `regexp:` entries and domains pinned
in `/etc/hosts` may remain reachable too.

For temporary direct access, run `byway plumb off`. It removes interception
and the block. The next service start uses the saved “If the VPN does not
come up” setting. To allow direct access persistently when byway fails, run
`byway set on_failure open`. Restore blocking with
`byway set on_failure closed`.

If byway itself is unavailable, you can remove the emergency rule and the
DNS configuration manually. Find the directory in the `conf-dir=` line in
`/var/etc/dnsmasq.conf.*` and substitute it for `DIRECTORY`:

```sh
nft delete table inet byway_block
rm -f DIRECTORY/byway-block.conf /var/run/byway-blocked
/etc/init.d/dnsmasq restart
```

If you also lose access to the router, use physical access and
[OpenWrt failsafe mode](https://openwrt.org/docs/guide-user/troubleshooting/failsafe_and_factory_reset).

## How to report a problem

Include the version from `byway version`, your router model, OpenWrt version,
what you did and what happened. Generate a report:

```sh
byway report /tmp/report.txt
```

The report hides keys, server addresses and subscription URLs. It may
include the key’s label, the first domain on the list and local network names.
Review it before posting. Keep configuration files, exports with keys, raw
key-check output and access logs out of public issues.

[Report a bug](https://github.com/tomon-one/byway/issues/new?template=bug.yml) · [Report a vulnerability](../.github/SECURITY.md)
