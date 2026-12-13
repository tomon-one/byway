# Exit into an existing interface (WireGuard, AmneziaWG, OpenVPN)

A route can send its list not into a key, but into an already-up tunnel
interface: WireGuard, AmneziaWG, OpenVPN, OpenConnect — anything whose network
node is visible in `/sys/class/net`. byway only routes traffic into the
interface; it does not install, configure or update the tunnel itself.

## What byway does

- The route list (domains and subnets) goes into a separate `freedom` outbound
  bound to the interface (`sockopt.interface`). DNS and the placeholder
  addresses work as in a normal tunnel.
- If the interface is missing or down, the build warns but still installs the
  rule: the interface may come up later, and then the route works without a
  rebuild. `byway doctor` shows the same with a hint.

## What byway does NOT do

- It does not install the tunnel packages. AmneziaWG is not in the official
  OpenWrt feeds: packages for a specific version and kernel come from a
  third-party builder (for example awg-openwrt) and are reinstalled after every
  OpenWrt upgrade.
- It does not configure WireGuard/AWG `AllowedIPs`. byway binds the socket to
  the device; which addresses the peer actually carries is up to the tunnel.
  For "everything through this route", the peer config needs `AllowedIPs = 0.0.0.0/0`.
  The "Route Allowed IPs" checkbox (a route in the main table) is not needed:
  byway works without it, and enabling it would send all router traffic into
  the tunnel.

## How to prepare the interface

1. Bring the tunnel up the usual way: for WireGuard — `proto wireguard` under
   Network → Interfaces; for AmneziaWG — the packages above and `proto amneziawg`.
2. Make sure the node is up: `ip link show wg0` and
   `ubus call network.interface.wg0 status`; in the peer — `AllowedIPs 0.0.0.0/0`.
3. On the Lists → Routes tab, choose Exit → Interface and type the node name
   (for example `wg0` or `awg0`).
4. Save & Apply, then `byway status` and `byway doctor`.

## Limits

- The interface name is Latin letters, digits, dot and hyphen, up to 15
  characters.
- byway does not know where the interface actually exits: country, server and
  reliability are up to the tunnel.
- If the interface goes down, the route stops working; the rest of the home
  traffic flows as usual.
