# Getting started with byway

*[Русская версия](beginner.md)*

byway sends traffic for selected sites through a VPN on your router.
Other sites go directly by default. You can use byway from your phones,
laptops and TVs without installing an app on them.

## What you need

- **A router running OpenWrt 22.03 or newer with firewall4.** To check the
  firmware version, open [LuCI](glossary.en.md#luci), go to *Status → Overview*
  and look for *Firmware Version*. The
  [OpenWrt Table of Hardware](https://openwrt.org/toh/start) lists supported
  router models.
- **A [key](glossary.en.md#key)** from your own server or VPN provider, such
  as a `vless://…`, `trojan://…` or `ss://…` link. An HTTPS
  [subscription](glossary.en.md#subscription) URL also works.
- **A computer on your home network.**

## Installing

1. Open PowerShell on Windows or Terminal on macOS and Linux. Connect to
   the router, substituting its address if it differs from the example:

   ```sh
   ssh root@192.168.1.1
   ```

   If prompted for a password, use the same one as for LuCI. See the
   [OpenWrt SSH guide](https://openwrt.org/docs/guide-quick-start/sshadministration)
   for details.
2. Run this command in the router's shell:

   ```sh
   (
     dir=$(mktemp -d /tmp/byway.XXXXXX) && cd "$dir" &&
     wget -O install.sh https://raw.githubusercontent.com/tomon-one/byway/v0.4.4/install.sh &&
     sh install.sh
   )
   ```

   The [Installing](../README.en.md#installing) section has a command for
   downloading from a mirror.
3. Choose the installation language. The installer offers to add Xray and
   `procd-ujail` if they are missing. If the router has LuCI, accept the
   offer to install the byway panel to set up byway from your browser.

Downloading Xray from GitHub requires about 25 MB of free space on the router.
With less space, the installer tries to install the OpenWrt package instead.

## Setting up

Open LuCI and choose *Services → Byway*.

1. On the **Overview** tab, paste your key into **Key**. If you have a
   subscription URL, choose **Loaded from a subscription**, enter the URL,
   click **Load the list of keys** and select a key.
2. Select **Enable** and click **Save & Apply**. Use **Check the key** to
   test the connection to the server.
3. Under **Lists**, add domains that should go through the VPN. Enter one
   domain per line, without `https://` or a path. An entry for `youtube.com`
   includes `m.youtube.com`. You can also select a
   [ready-made list](glossary.en.md#ready-made-list). Click **Save & Apply**
   on the **Lists** tab, then **Download now** if you selected a ready-made
   list. To tunnel all traffic, select **Everything through the VPN** and
   review the exceptions.

## Checking the connection

Wait about 30 seconds, then click **Check now** on the **Overview** tab.

| Check | What a green dot means |
|---|---|
| Service | Xray is running |
| Link to the VPN | byway can reach the VPN server |
| Traffic through the VPN | A test request went through the server |
| DNS | The byway DNS resolver responded |

A red dot comes with a message about the cause or the next step. Then try
opening a listed site on a phone or laptop connected to the router.

## Common problems

- **The server is unreachable.** Click **Check the key**. If the check
  fails, make sure you copied the whole link and ask your provider for
  a working key.
- **The checks pass, but a site does not load.** Check whether its domain is
  on the list. The site may load video and other resources from separate
  domains. In **By lists** mode, byway needs the device to use the router's
  DNS to recognise listed domains. Check for secure DNS in the browser or
  Private DNS on Android.
- **The VPN did not start on the router.** byway blocks traffic destined
  for the VPN by default. To allow direct access, go to **Overview** and set
  **If the VPN does not come up** to **Go direct**. Sites may then see your usual
  public IP address during an outage.
- **The panel shows errors after an update.** Reload the page and bypass the
  browser cache. In most browsers, press Ctrl+Shift+R, or Cmd+Shift+R on macOS.

For more help, open **Maintenance → Check the environment** or see
[troubleshooting](troubleshooting.en.md).

## Updating

Under **Maintenance → Updates**, click **Check for an update**, then
**Install the update**. Your settings and lists are kept. The tunnel is
unavailable while the service restarts. Reload the page when the update finishes.

## Removing

Run `byway-uninstall` in the router's shell. Your settings, keys and lists
are kept. For a full removal, preview the changes with
`byway-uninstall --dry-run --purge`. Running `byway-uninstall --purge` deletes
your settings, keys and lists, along with all files matching `/usr/local/bin/xray-*`.

## Further reading

- [Glossary](glossary.en.md)
- [Keys and connecting](keys.en.md)
- [byway commands](commands.en.md)
