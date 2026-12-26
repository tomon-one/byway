# Glossary

*[Русская версия](glossary.md)*

Terms used in the byway interface and documentation. See
[Getting started](beginner.en.md) for the first setup.

## Connecting

### VPN

In the byway interface, this means a connection through a remote server.
Sites see the exit IP address of that server. Encryption between your router
and the server depends on the protocol and key settings.

### VPN server

The remote server that carries traffic sent by byway. Its address is
usually part of the key.

### Key

A link with the server address and connection settings, such as `vless://…`
or `ss://…`. Copy the whole link. The text after `#` usually names the connection.
Treat it like a password. See [supported formats](keys.en.md).

### Subscription

An HTTPS link to a list of keys maintained by your VPN provider. To refresh
the list, choose “Loaded from a subscription” and click “Load the list of keys”.
Keep this link private because it grants access to the keys.

### Tunnel

A channel between the router and a remote server that carries traffic.

### Transport

The method used to carry data between byway and the server. It is specified
in the key and shown in the “Connection” line. Examples include XHTTP,
WebSocket, gRPC and mKCP. See the [Xray documentation](https://xtls.github.io/en/config/transport.html).

### Mux

Sending multiple streams over one connection to the server. byway supports
it for VLESS and VMess with compatible transports. It disables Mux for
XHTTP, gRPC and VLESS with Vision, among others.

### The Xray-core engine

The software that connects to the VPN server and carries traffic. See the
[Xray-core guide](engine.en.md) for installation and updates.

## Lists

### List

Domains and subnets that byway routes according to your settings. In “By lists”
mode, traffic outside the lists generally goes directly. Edit lists on the “Lists” tab.

### Domain

A site name: `youtube.com`. On a list, a domain also covers its subdomains —
`m.youtube.com`, `music.youtube.com`. Non-Latin domains (such as `.рф`) are
written in [punycode](https://en.wikipedia.org/wiki/Punycode), a Latin form like `xn--…`.
More on domains — on [Wikipedia](https://en.wikipedia.org/wiki/Domain_name).

### Subnet

A range of IP addresses such as `91.108.4.0/22`. Use a subnet when an app
connects directly to an IP address. A broad range can route unrelated services
through the VPN. See [CIDR notation](https://en.wikipedia.org/wiki/Classless_Inter-Domain_Routing).

### Ready-made list

A list maintained by someone else. Add it on the “Lists” tab and refresh it manually
or on a schedule. Examples include [itdoginfo/allow-domains](https://github.com/itdoginfo/allow-domains)
and [byway-lists](https://github.com/tomon-one/byway-lists).

### Route

A separate list whose traffic can use another key, use an existing tunnel,
go directly or be blocked.

### Interface

A network device where byway can send a route’s traffic, such as `wg0`,
`awg0` or `tun0`. Set up the tunnel [in OpenWrt](interface.en.md).

### By lists / Everything through the VPN

“By lists” routes selected domains and subnets through the VPN. “Everything
through the VPN” routes external TCP and UDP from selected networks through
the VPN, except for exclusions. The defaults include `.ru`, `.su` and `.рф`.
[Device and route rules](architecture.en.md#how-xray-evaluates-rules) take priority in both modes.

## How byway recognises its traffic

### DNS

The system that maps domain names to IP addresses. A DNS resolver answers
queries from devices. In a typical setup, dnsmasq on the router forwards
those queries to the byway resolver.

### DoH

DNS over HTTPS, a protocol for encrypting DNS queries. byway uses DoH by
default to reach its upstream DNS server. A browser with its own DoH
setting or an Android device using Private DNS may use a different resolver.
In “By lists” mode, byway can still route traffic from those devices by subnet.

### Placeholder address

An address from a special range, `198.18.0.0/15` by default for IPv4. The router
returns it in place of a site’s real address. byway uses it to identify the
domain and choose a route. Xray calls this [FakeDNS](https://xtls.github.io/en/config/fakedns.html).

### Interception

Router rules that pass selected traffic to Xray-core.

### QUIC

A transport protocol over UDP. By default, byway rejects intercepted QUIC v1
and v2 packets with long headers on port 443. Browsers usually retry over TCP.

## The router

### OpenWrt

[Open-source router firmware](https://openwrt.org/). byway requires OpenWrt
22.03 or later with firewall4. Look up your model in the
[Table of Hardware](https://openwrt.org/toh/start).

### LuCI

The [OpenWrt web interface](https://openwrt.org/docs/guide-user/luci/start).
Open the router address in a browser and select **Services → Byway**.

### SSH and the console

SSH lets you run commands on the router. For example, to connect to a router
at `192.168.1.1`, run `ssh root@192.168.1.1` in PowerShell or a terminal.
See the [OpenWrt SSH guide](https://openwrt.org/docs/guide-quick-start/sshadministration).

### Service

A background process on the router. If byway is enabled and set to launch
at boot, the service starts with the router.
