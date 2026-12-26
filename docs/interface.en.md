# Routing through WireGuard, AmneziaWG or OpenVPN

*[Русская версия](interface.md)*

byway can send traffic for a separate list of domains and subnets through
an existing tunnel. WireGuard, AmneziaWG, OpenVPN and OpenConnect all work
when the tunnel exposes a network interface under `/sys/class/net`.

## Setup

1. Configure and start the tunnel in OpenWrt. Run `ip link show` to find
   the network device. The device name in Linux may differ from the
   interface name in OpenWrt.
2. For WireGuard or AmneziaWG, set the peer's `AllowedIPs` to the addresses
   it should carry. Use `0.0.0.0/0` to allow any IPv4 destination. This
   setup works with “Route Allowed IPs” disabled. Enabling it with
   `0.0.0.0/0` may add a default route for the entire router.
3. Open Services → Byway → Lists. Under “Per-key routes”, add a route,
   set “Exit” to “Interface” and enter the device name, such as `wg0`
   or `awg0`. Use up to 15 letters (A–Z), digits, dots, underscores or
   hyphens.
4. Add the route's domains and subnets, then click “Save & Apply”.
   If the route fails, run `byway doctor` and check the
   [troubleshooting guide](troubleshooting.en.md#a-route-into-an-interface-does-not-work).

byway uses an Xray `freedom` outbound with `sockopt.interface` to bind
outgoing connections to the device. Placeholder DNS addresses work the
same way as with a key. If the interface is missing or down, byway warns
you and keeps the routing rule. The route can take effect as soon as the
interface is available, without rebuilding the byway configuration.
