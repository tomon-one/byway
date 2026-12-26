<img src="logo/logo-wide.svg" alt="byway" width="220">

[Русский](README.md) · [Version 0.4.4](https://github.com/tomon-one/byway/releases/tag/v0.4.4) · [Install](#installing) · [Commands](docs/commands.en.md) · [Troubleshooting](docs/troubleshooting.en.md)

# byway

**Split tunneling for [OpenWrt](https://openwrt.org/).** Choose which sites, subnets or devices use your VPN. Everything else connects directly. Configure the whole network in LuCI or over SSH.

For example, you can route GitHub through your VPN, keep games on a direct connection and send all traffic from your TV through the VPN. You can also assign a different key or an [existing tunnel](docs/interface.en.md) to a list, or block the destinations on it.

## Requirements

- A router running **OpenWrt 22.03 or later** with firewall4 and SSH access as `root`. [Check your model and firmware](docs/beginner.en.md).
- A key or subscription URL from your VPN provider. Supported [key formats](docs/keys.en.md) include VLESS, VMess, Trojan, Shadowsocks, SOCKS, HTTP, Hysteria2 and WireGuard.
- Space for [Xray-core](https://github.com/XTLS/Xray-core). Installing from GitHub requires at least 25 MB free on `/overlay`. On an uncompressed filesystem the binary may take up 35–38 MB.

The installer uses `opkg` or `apk` to install `curl`, `kmod-nft-tproxy`, `kmod-nft-socket` and `unzip` as needed. If Xray is already installed, byway uses it.

> **Before you install.** Devices should use the router’s DNS for domain rules to work. A browser or phone that uses its own DNS may bypass these rules. IPv6 interception is experimental and off by default.

## Installing

Connect to your router over SSH and run the command below. If you already have byway, follow the [update instructions](#updating).

```sh
(
  dir=$(mktemp -d /tmp/byway.XXXXXX) && cd "$dir" &&
  wget -O install.sh https://raw.githubusercontent.com/tomon-one/byway/v0.4.4/install.sh &&
  sh install.sh
)
```

Select a language. If offered, install `procd-ujail` so Xray runs under a separate account. Choose the recommended Xray release. If your router has LuCI, install the byway panel too.

<details>
<summary>If GitHub is unreachable or you prefer an archive</summary>

**Using the third-party service gh-proxy.** Only use this option if you trust the service. The downloaded script runs as `root` and verifies the release signature. This check does not protect the script itself.

```sh
(
  dir=$(mktemp -d /tmp/byway.XXXXXX) && cd "$dir" &&
  wget -O install.sh https://v4.gh-proxy.org/raw.githubusercontent.com/tomon-one/byway/v0.4.4/install.sh &&
  sh install.sh
)
```

**Using the GitHub archive.** The command stops if the download or extraction fails. You can [read the installer](https://github.com/tomon-one/byway/blob/v0.4.4/install.sh) before running it.

```sh
(
  dir=$(mktemp -d /tmp/byway.XXXXXX) && cd "$dir" &&
  wget -O byway.tar.gz https://github.com/tomon-one/byway/archive/refs/tags/v0.4.4.tar.gz &&
  tar -xzf byway.tar.gz && cd byway-0.4.4 &&
  sh install.sh
)
```

If GitHub fails to serve a release file, the installer and `byway update` try `dl.getbyway.ru` and then `cf.getbyway.ru`. The installer uses `gh-proxy` as a last resort. To disable mirrors, run `NO_MIRROR=1 sh install.sh` or `NO_MIRROR=1 byway update`.

Even when you use an archive, the installer needs access to the signed checksums. It verifies `SHA256SUMS.sig` and checks the archive contents. [Project public key](byway-release.pub).

</details>

## First run

1. Open **Services → Byway → Overview** in LuCI. Choose **One key** and paste the full link. For a subscription, choose **Loaded from a subscription**, enter the URL, click **Load the list of keys** and select a key.
2. Check **Enable** and click **Save & Apply**.
3. Under **Lists**, choose **By lists** and enter one domain or subnet per line. For example, `github.com` also covers `api.github.com`. Click **Save & Apply** again. If you selected any ready-made lists, click **Download now** once the VPN is up.
4. Wait about 30 seconds, then click **Check now** on **Overview** to check the service, VPN connection, traffic and DNS.

Without LuCI, run `byway menu` or use the following commands over SSH. Replace the sample key and domain with your own. The command containing your key may appear in your shell history.

```sh
byway key 'vless://…'
byway add github.com
byway on
```

Once the service starts, run `byway health`. If a check fails, run `byway doctor` and see [Troubleshooting](docs/troubleshooting.en.md).

## Routing

Rules apply to TCP and UDP traffic from the networks you select. By default, byway only handles IPv4.

| Mode | Through the VPN | Direct |
|---|---|---|
| By lists | Domains and subnets on the selected lists | Other traffic |
| Everything through the VPN | All external traffic except exclusions | By default, `.ru`, `.рф` and `.su` domains |

Device rules take priority over lists for external traffic. By default, if Xray fails to start, byway blocks traffic assigned to the VPN. In **Everything through the VPN** mode, this can leave the entire network offline. Run `byway off` to disable byway and restore direct access. Run `byway on` to enable it again.

## Updating

Run `byway update --check` to check for a release and `byway update` to install it. Your settings and lists are preserved. The VPN disconnects briefly while the service restarts. To restore the previous installation, run `byway update --rollback`.

### Engine version

Xray updates separately. Run `byway core --check` to check for updates or `byway core tested` to install the version tested with byway. On MIPS without an FPU, use the OpenWrt package. [Choosing, restoring and rolling back Xray](docs/engine.en.md).

## Removal

Preview the changes with `byway-uninstall --dry-run`. Run `byway-uninstall` to keep settings, keys and lists. **`byway-uninstall --purge` deletes them** along with all files matching `/usr/local/bin/xray-*`, including those you installed manually.

## What byway does not do

byway uses Xray-core exclusively. It does not support TUIC or Hysteria v1. To route traffic through a WireGuard, AmneziaWG or OpenVPN interface, set up the tunnel first. [Why Xray-core](docs/why-not-sing-box.en.md).

## Documentation

- [Getting started](docs/beginner.en.md) · [Glossary](docs/glossary.en.md) · [Command reference](docs/commands.en.md)
- [Keys and protocols](docs/keys.en.md) · [Routing through an interface](docs/interface.en.md)
- [How byway works](docs/architecture.en.md) · [Xray-core](docs/engine.en.md) · [Troubleshooting](docs/troubleshooting.en.md)

## Compatibility

Daily use has been tested on a Cudy WR3000S v1 (MT7981) running OpenWrt 25.12.5 through 25.12.7. Installation tests in virtual machines covered OpenWrt 22.03 through 25.12, including aarch64 and mipsel targets. IPv6 has been tested through SOCKS in a lab. Testing with an IPv6 ISP is still pending.

AI tools helped write the code. Tests cover installation, routing traffic, updates and rollback. If you use another router, [share your results](https://github.com/tomon-one/byway/issues/new?template=compatibility.yml).

[Report a bug](https://github.com/tomon-one/byway/issues/new?template=bug.yml) · [Report a vulnerability](.github/SECURITY.md) · [Contribute](.github/CONTRIBUTING.md) · [GPL-2.0](LICENSE)

<sub>Built long before daylight</sub>
