# Keys and connection

[README](../README.en.md) · [Русский](keys.md) · [Links](#link-types) · [Transports](#transports) · [Routes](#per-key-routes) · [Testing](#checking-a-key-without-touching-the-tunnel)

Key formats, link parameters and connection checks in byway.

## How a key becomes a config

Paste the whole link, including the scheme, such as `vless://…` or
`hy2://…`. byway validates the link, builds the outbound and checks it with
`xray run -test`. If validation fails, byway reports the reason and keeps the
active config.

The Overview tab shows the result after you select “Save & Apply”.

The name after the hash (`#Germany`) becomes the connection name and does not
go into the config. If the link has no port, 443 is used; vmess always takes
the port from its JSON.

The server address is IPv4 or a name. An IPv6 literal (`[2001:db8::1]` in the
link, an address with colons in the vmess `add` field) is refused: "IPv6
address in the key is not supported: … — use IPv4 or a name".

## Link types

| type | scheme | requires |
|---|---|---|
| [VLESS](https://xtls.github.io/en/config/outbounds/vless.html) | `vless://` | — |
| [Trojan](https://xtls.github.io/en/config/outbounds/trojan.html) | `trojan://` | — |
| [VMess](https://xtls.github.io/en/config/outbounds/vmess.html) | `vmess://` | — |
| [Shadowsocks](https://xtls.github.io/en/config/outbounds/shadowsocks.html) | `ss://` | — |
| [SOCKS5](https://xtls.github.io/en/config/outbounds/socks.html) | `socks://` | — |
| [HTTP proxy](https://xtls.github.io/en/config/outbounds/http.html) | `http://` | — |
| [Hysteria2](https://xtls.github.io/en/config/outbounds/hysteria.html) | `hysteria2://`, `hy2://` | Xray-core 26.3.27 or newer |
| [WireGuard](https://xtls.github.io/en/config/outbounds/wireguard.html) | `wireguard://`, `wg://` | — |

BusyBox on OpenWrt usually has no base64; byway decodes base64 itself, no
extra package is needed.

### VLESS and Trojan

```
vless://00000000-0000-0000-0000-000000000000@example.com:443?type=xhttp&security=tls&sni=example.com&path=/x#Name
vless://00000000-0000-0000-0000-000000000000@example.com:443?type=tcp&security=reality&sni=example.com&pbk=AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA&sid=01ab&flow=xtls-rprx-vision#Name
trojan://PASSWORD@example.com:443?type=ws&security=tls&sni=example.com&path=/t#Name
```

Before the `@`: the user ID for vless, the password for trojan (fully
percent-decoded). Parameters are listed under "Link parameters". `flow` and
`encryption` exist only for vless. A `flow` on a trojan link is dropped with the
warning "Xray-core does not support flow=… for trojan — skipped".

Without `security=` the security is `none` for vless and `tls` for trojan:
trojan is meant to run over TLS, and clients often leave the parameter out.
Engines from 26.7.11 on reject vless without TLS to a public address (see
"Security").

### VMess

```
vmess://eyJhZGQiOiJleGFtcGxlLmNvbSIsInBvcnQiOiI0NDMiLCJpZCI6IjAwMDAwMDAwLTAwMDAtMDAwMC0wMDAwLTAwMDAwMDAwMDAwMCIsIm5ldCI6IndzIiwidGxzIjoidGxzIiwicGF0aCI6Ii92bWVzcyJ9
```

After `vmess://` comes a base64-encoded JSON object. Set the server in
`add` and `port` and the user ID in `id`. `net` defaults to `tcp`.
`tls=tls` enables TLS. `sni` and `host` each fall back to the other,
then to the server address. `path` defaults to `/`. For gRPC, `path`
supplies the service name and defaults to empty.

byway also reads `type`, `scy`, `alpn` and `fp`. Use `aid=0` for current
servers. `scy` accepts `auto`, `aes-128-gcm` or `chacha20-poly1305`.
Other values trigger a warning and use `auto`.

### Shadowsocks

```
ss://YWVzLTI1Ni1nY206UEFTU1dPUkQ@example.com:8388#Name
ss://aes-256-gcm:PASSWORD@example.com:8388#Name
```

The first form is base64 of `method:password`; base64url without `=` padding
is accepted. The second is the same in plain text, fully percent-decoded. The
old form, with the whole link wrapped in base64
(`ss://BASE64(method:password@address:port)#Name`), is parsed as well. The
address is split off at the last `@`, so an `@`
in the password is fine. A link with no password (just a method name) is
refused. The transport is always tcp, the security `none`.

Parameters after `?` other than `plugin` are not carried over; byway warns about
them with the same line as for other keys.

Xray-core does not run plugins (`obfs-local`, `v2ray-plugin`). A link with
`plugin=` parses, the plugin is dropped, and byway warns: a server that expects
the plugin will not answer.

### SOCKS5

```
socks://user:pass@example.com:1080#Name
```

User name and password are plain text separated by a colon, and may be absent.
Some clients encode `user:pass` as base64 (`socks://dXNlcjpwYXNz@…`). byway
decodes this form.

### HTTP proxy

```
http://user:pass@example.com:8080#Name
http://example.com:8080#Name
```

Authentication is optional. Credentials can be written as `user:pass`
or encoded in base64, as with SOCKS5. This outbound carries TCP traffic.
For a proxy that requires different settings, use a custom Xray outbound.

### Hysteria2

```
hy2://PASSWORD@example.com:8443/?sni=example.com#Name
hy2://PASSWORD@example.com:8443/?sni=example.com&obfs=salamander&obfs-password=OBFSPASS#Name
hy2://PASSWORD@example.com:8443/?sni=example.com&insecure=1&pinSHA256=e3b0c442…b855#Name
```

Before the `@`: the password, fully percent-decoded. `sni` defaults to
`host`, else the server address, `alpn` to `h3`. `obfs=salamander` turns on obfuscation and
requires `obfs-password`; any other `obfs` is rejected, since Xray-core has no
other. For `insecure` and `pinSHA256` see "Security".

Hysteria2 always runs over TLS, and `security` in the link is ignored. `fp` is
not written: QUIC has no TLS client fingerprint.

Port hopping is carried over — both a range right in the port
(`host:443,20000-30000`, `host:20000-30000`) and the `mport=20000-30000`
parameter. The server port is picked from the list at random and changes every
30 seconds, as the hysteria2 client does. It needs Xray-core 26.9.30 or newer;
on an older core byway warns and connects to the main port only.

### WireGuard

```
wireguard://AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA%3D@example.com:51820?publickey=BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB%3D&address=10.7.0.2%2F32%2Cfd00%3A%3A2%2F128&mtu=1280&reserved=1%2C2%2C3#Name
wg://example.com:51820?pk=AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA%3D&peer_pk=BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB%3D&local_address=10.7.0.2%2F32&keepalive=25#Name
```

The first form (as [v2rayN](https://github.com/2dust/v2rayN) writes it) has the private key before the `@`. The
second (as [Hiddify](https://github.com/hiddify/hiddify-app) writes it) has everything in parameters. Both are parsed.

| field | names in the link | required | format |
|---|---|---|---|
| private key | before `@`, `privatekey`, `secretkey`, `pk` | yes | 44-character base64 or 64 hex |
| server key | `publickey`, `peer_pk` | yes | same |
| pre-shared key | `presharedkey`, `pre_shared_key`, `psk` | no | same |
| tunnel address | `address`, `local_address` | yes | IPv4/IPv6, comma-separated, prefix optional |
| MTU | `mtu` | no | 3–4 digits |
| reserved | `reserved` | no | three comma-separated numbers |
| keepalive | `keepalive` | no | up to 5 digits |

A link without `address` is rejected: the engine would substitute its own
address, and the server would not recognise the client. WireGuard runs inside
the Xray-core process (`noKernelTun`), so neither the tun module nor a separate
interface is needed. It has no transport and no TLS.

### What is not supported

Xray-core has neither TUIC nor Hysteria v1. byway accepts Hysteria2 links.
It does not parse `https://` proxy, MASQUE or XDRIVE links. Use a custom
outbound if your engine supports the required settings. Shadowsocks
plug-ins are skipped with a warning.

## Link parameters

Shared by vless, trojan and socks. The hysteria2 and wireguard additions are
described above.

| parameter | what it does | if absent |
|---|---|---|
| `type` | transport | `tcp` |
| `security` | `tls`, `reality`, `none` | `tls` for Trojan, otherwise `none` |
| `sni` | server name for TLS and Reality | `host`, else server address |
| `fp` | TLS client fingerprint | `chrome` |
| `alpn` | comma-separated list | — |
| `path` | path for ws, httpupgrade, xhttp, tcp+http | `/` |
| `host` | Host header | `sni`, else server address |
| `headerType` | `http` for tcp; header type for kcp | — |
| `seed` | kcp | — |
| `serviceName` | grpc | empty |
| `mode` | grpc: `multi` turns on multiMode; xhttp: mode | — |
| `authority` | grpc | — |
| `extra` | xhttp, a JSON object | — |
| `fm` | finalmask, a JSON object (see below) | — |
| `pbk`, `sid`, `spx`, `pqv` | Reality | — |
| `flow` | vless | — |
| `encryption` | vless | `none` |
| `allowInsecure`, `insecure` | turn off certificate checks | — |
| `pcs`, `pinSHA256` | server certificate fingerprint | — |
| `vcn` | name to verify the certificate against | — |
| `quicSecurity`, `key` | the quic transport, removed from the engine | — |

Unsupported parameters are skipped with a warning. URL-encoded values
are decoded, including `extra` and `fm`. For example,
`path=%2F%3Fed%3D2048` becomes `/?ed=2048`.

## Transports

| `type` | what goes into the config | engine below 1.8.24 |
|---|---|---|
| [`tcp`, `raw`](https://xtls.github.io/en/config/transports/raw.html) | `network: tcp`; with `headerType=http`, HTTP camouflage with `path` and `host` | — |
| [`ws`](https://xtls.github.io/en/config/transports/websocket.html) | path and Host | Host written in the old form, in headers |
| [`grpc`](https://xtls.github.io/en/config/transports/grpc.html) | `serviceName`, `multiMode` with `mode=multi`, `authority` | — |
| [`httpupgrade`](https://xtls.github.io/en/config/transports/httpupgrade.html) | path and Host | warning |
| [`xhttp`](https://xtls.github.io/en/config/transports/xhttp.html) | path, Host, `mode`, `extra` | refused |
| [`kcp`](https://xtls.github.io/en/config/transports/mkcp.html) | `header` and `seed` are written on an engine older than 26.1.31; not on 26.1.31 and newer | warning |
| `hysteria` | version 2, password, salamander | — |

Any other `type` except h2, http and quic (see below) is rejected: "transport
… is not supported".

**`extra` in XHTTP.** Use a single JSON object up to 4096 characters.
If it includes `path` or `mode`, those values take precedence over the link
parameters. For version requirements, see [Engine versions](#engine-versions).

**`fm` (finalmask).** From Xray-core 26.3.27, use a single JSON object up to
4096 characters with `tcp`, `udp` or `quicParams`. byway combines it with
Hysteria2 masks from `obfs` and `mport` and warns about duplicates.

**mKCP.** Xray-core removed `header` and `seed` in 26.1.31. On newer
versions byway skips the old fields with a warning. To retain masking,
use finalmask on the server and in the key.

**h2/http and quic.** Recent Xray-core versions reject these transports.
Ask for a key with a supported transport such as XHTTP.

## Security

### tls

`sni` → `serverName`, `fp` → `fingerprint` (except hysteria2), `alpn` →
`alpn`. `pcs` or `pinSHA256` → `pinnedPeerCertSha256` (hex, `:` and `,`
allowed), `vcn` → `verifyPeerCertByName` (a host name).

Since 26.3.27 Xray-core does not allow turning off server certificate checks.
On an engine below 26.3.27 byway enforces the same rule itself, but lets you
lift it with the `allow_insecure` option (unset by default). `allowInsecure=1`
or `true` (the same for `insecure`) is handled as follows:

| engine | `pcs`/`pinSHA256` or `vcn` in the key | what byway does |
|---|---|---|
| below 26.3.27 | no, `allow_insecure` unset | refuses and says how to allow it |
| below 26.3.27 | no, `allow_insecure 1` | writes `allowInsecure` and warns that the connection can be spoofed |
| below 26.3.27 | yes | refuses: the engine understands the fingerprint and name only from 26.3.27 |
| 26.3.27 or newer | yes | drops the flag; the certificate is checked by fingerprint or name |
| 26.3.27 or newer | no | refuses: the key needs a fingerprint, or the server a real certificate |

`pcs`, `pinSHA256` and `vcn` themselves need engine 26.3.27 or newer.

`allow_insecure` is meant for your own server with a self-signed certificate.
In the panel it is on the Advanced tab ("Allow insecure keys"); in the console
use the command below. `byway export` includes it:

```sh
byway set allow_insecure on
```

On engine 26.3.27 or newer the engine decides, and the option does not
override it.

### reality

`sni` → `serverName`, `fp` → `fingerprint` (default `chrome`), `pbk` →
`publicKey`, `sid` → `shortId`. `spx` → `spiderX` and `pqv` → `mldsa65Verify`
are written only if present in the link. The protocol is described in [XTLS/REALITY](https://github.com/XTLS/REALITY).

### none

Since 26.7.11 Xray-core rejects vless and trojan without TLS or Reality when
the server is on a public address. On an engine below 26.7.11 byway refuses
the same: "a vless or trojan key without TLS to a public address: the key and
the traffic are visible to anyone on the path". Private addresses (`10/8`,
`172.16/12`, `192.168/16`, `127/8`, `169.254/16`) pass; byway treats a server
name as a public address. `allow_insecure 1` lifts byway's refusal (see
"tls"), not the recent engine's.

The key is what the server issued, and it can only be fixed there. After the
engine refuses, byway explains that a key with `security=tls` or `reality` is
needed.

### VLESS encryption

`encryption=mlkem768x25519plus.…` is post-quantum VLESS encryption and needs
engine 25.8.29 or newer ([Xray docs](https://xtls.github.io/en/config/outbounds/vless.html)). byway checks only the shape: the
`mlkem768x25519plus.` prefix and allowed characters. The engine parses the
parts. Any other value except `none` is refused, and so is `encryption` on
anything other than vless.

### flow=xtls-rprx-vision

vless only. Vision works over plain TCP (`type=tcp` or `raw`) with TLS or
Reality. With other transports the engine accepts the config and the
connection breaks in use, so byway warns. byway does not check the security
here. Any `flow` turns multiplexing off.

## Engine versions

byway asks the engine itself for its version (`xray version`). If the version
cannot be parsed, the engine is treated as recent.

| what | threshold | on an engine below it |
|---|---|---|
| XHTTP, `packet-up` or default | 1.8.24 | refused |
| XHTTP, `stream-up` and `extra` | 24.11.11 | refused |
| XHTTP, `stream-one` | 24.11.30 | refused |
| ws transport | 1.8.24 | Host in the old form |
| httpupgrade transport | 1.8.24 | warning |
| VLESS encryption | 25.8.29 | refused |
| Hysteria2 | 26.3.27 | refused |
| `fm` (finalmask) | 26.3.27 | refused |
| `pcs`, `pinSHA256`, `vcn` | 26.3.27 | refused |
| `allowInsecure`, `insecure` | 26.3.27 | refused without `allow_insecure 1`, written with it; from this version refused without `pcs`/`vcn` |
| `obfs=salamander` | 26.7.11 | refused |
| Hysteria2 port hopping | 26.9.30 | main port only, with a warning |
| vless, trojan without TLS to a public address | 26.7.11 | byway refuses without `allow_insecure 1`; from this version the engine refuses |
| kcp `header`, `seed` | 26.1.31 | kept on older versions, skipped on newer versions |
| h2/http, quic | removed | the engine refuses |

When it refuses, byway names the installed version. For VLESS encryption,
hysteria2, `fm` (finalmask), salamander and pcs/vcn it also prints the update
command, `byway core tested`; for xhttp it suggests updating Xray-core or using
a ws key.

**XHTTP with Xray 24.12.31 on the server.** If the server logs
`invalid x_padding length:0` with a newer client, update the server or ask
your provider for a compatible key. Xray 26.11.9 sends
`x_padding` in the `Referer` header by default. Server version 24.12.31
expects it in the request URL. To use the older server, add these fields to
`extra`:

```json
{"xPaddingObfsMode": true, "xPaddingPlacement": "query", "xPaddingKey": "x_padding"}
```

Keep the other fields and URL-encode the whole object. Changing only the
transport mode to `packet-up` leaves the padding location unchanged.

## Suspicious links

byway checks the server address, port and other fields before writing the
config. It rejects control characters in link values and checks the format
of structured fields, such as WireGuard keys and certificate pins.
Passwords and usernames may contain quotes and backslashes. For `extra`
and `fm`, use one JSON object per field.

## Multiplexing

[Mux](https://xtls.github.io/en/config/outbound.html#muxobject) folds many client connections into a few connections to the server. The
number of streams per connection is the "Mux" setting on the Network tab
(`mux_concurrency`). It ships as 8; `0` turns it off. Values from 0 to 999 are
accepted; an empty value means 0, an invalid one also means 0, with a warning.

byway applies mux only to VLESS and VMess over TCP/raw, WebSocket,
HTTPUpgrade and mKCP. byway skips mux for keys with `flow`, XHTTP or gRPC. Set mux manually in a custom outbound if needed.

## Several keys

The method is the "Connection method" field on the Overview tab (`conn_mode`).

| in the panel | `conn_mode` | what is in use |
|---|---|---|
| One key | `key` | the "Key" field (`node_url`) |
| Loaded from a subscription | `sub` | the key picked from the subscription (`node_url`) |
| Several, manual | `selector` | the key marked under "Active key" (`node_url`) |
| Several, automatic | `urltest` | every key in the "Keys" list (`node_urls`) |
| Custom config | `outbound` | the JSON object in "Outbound config" (`outbound_json`) |

Keys, subscription URLs and custom JSON are stored in `/etc/config/byway_key`
with permissions `0600`. In LuCI, access to these settings requires
`luci-app-byway-key`. Without it, imports and exports omit the key.

byway migrates older values from `/etc/config/byway` to empty fields in
`byway_key`. This also applies to an initial value written through LuCI
without key access. If the destination field already has a value, byway
warns about conflicting writes and removes them from the old config.
Change saved keys with `byway key` or in LuCI.

**Subscription.** Enter the provider's `https://` URL and select “Load the
list of keys”. byway keeps all supported, valid links, including from
base64 subscriptions. If none are valid, the old list is retained.
The list can also be reused in either several-key mode. Loading is manual.

byway tries its local proxy first and then connects directly. It accepts
up to 4 MB and three redirects, all to HTTPS. Addresses pointing to
private networks, the router itself, or IPv6 literals are refused.
`byway sub ADDRESS` prints the decoded list in the console.

**Several, manual.** Select the active key in LuCI or use `byway key use N`.
Other keys can still be assigned to routes.

**Several, automatic.** Xray's
[`observatory`](https://xtls.github.io/en/config/observatory.html) probes all
usable keys at `https://www.google.com/generate_204`.
[`leastPing`](https://xtls.github.io/en/config/routing.html) uses the key
with the lowest recorded latency. “Key check interval” (`probe_interval`)
on the Advanced tab defaults to `3m`. Allowed units are `s`, `m` and `h`.
byway warns and skips keys rejected during parsing or by Xray. If all
keys fail, the previous config stays active.

**Custom config.** Use this for settings that byway cannot express with a
link, such as a proxy that needs a TLS connection. Plain HTTP proxies
accept `http://` links. Paste one Xray outbound object with
`protocol`, `settings` and, where needed, `streamSettings`. byway sets
`tag` to `proxy`. Set the display name in “Connection name”.

Use the format accepted by your installed Xray-core. If it reports that
`vnext` or `servers` has been removed, [convert the custom
outbound](engine.en.md#the-config-stopped-building-after-an-engine-update).

When “VPN for programs on the router” is enabled, set the outbound socket
mark in the custom config. Add `"sockopt": { "mark": 4194304 }` inside
`streamSettings`, or use your configured `self_mark` if it differs.
In “Everything through the VPN” mode, byway reads server addresses from
`settings.address`, `vnext`, `servers` and `peers[].endpoint` to exempt
them from interception. If it cannot find the address, keep it out of
the tunnel lists.

## Per-key routes

A route sets the outbound for a separate list of domains and subnets.
On the Lists tab, select “Add a route” and choose a key, a network
interface, direct access or blocking.

Route names use Latin letters, digits, `_` and `-`. The list lives in
`/etc/byway/routes/NAME.lst`, with one entry per line. It uses the same
formats as the main lists, including `full:`, `keyword:` and `regexp:`.

For a key-based route, enter the name after `#` from the “Keys” list
(`node_urls`). If the list is empty, byway looks at the current key
(`node_url`). When several keys share a name, byway uses the first match.

Route rules take precedence over the main lists. byway skips a route with
a warning if its list is empty or its key is missing or fails validation.
To disable a route, clear “Enabled” or run `uci set byway.NAME.enabled=0`.

In the console a route is a UCI section of type `route`:

```sh
uci set byway.video=route
uci set byway.video.label='Germany'
uci commit byway
mkdir -p /etc/byway/routes
echo 'example.com' > /etc/byway/routes/video.lst
byway gen && /etc/init.d/byway restart
```

## Checking a key without touching the tunnel

These commands use a temporary config and leave the running tunnel in
place. Without a link, they use the active key or custom outbound. In automatic
mode, `byway probe` without a link checks all keys.

**`byway check 'LINK'`** validates the link and runs `xray run -test`
without making a network request. It prints the transport, security,
address and verdict. If Xray rejects the config, it prints the last error
line. The exit code is 0 for success or 1 for failure.

```
  xhttp        tls        example.com:443  ACCEPTED
```

**`byway probe 'LINK'`** starts a separate Xray process with a SOCKS
listener at `127.0.0.1:15080` and makes a request to
`https://api.ipify.org`. An HTTP response confirms that a request went
through the server. The result shows the response body (normally the exit IP from ipify)
and the request duration. Set `PROBE_PORT` or `PROBE_URL` to change the
port or target.

```
  xhttp/tls    example.com:443        WORKS     exit 203.0.113.7      0.843210 s
```

**`byway probe --all`** checks every saved key (`node_urls`) in order
and prints how many worked.
