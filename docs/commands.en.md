# Command reference

[README](../README.en.md) · [Русский](commands.md)

Run these commands over SSH on the router. Run `byway` for a summary and suggested next steps, or `byway menu` for interactive setup.

## Connection

Put links in single quotes so the shell treats `&` as part of the link. Keys and subscription URLs may remain in your shell history.

| Command | Purpose |
|---|---|
| `byway key 'URL'` | Validate and apply a [key](keys.en.md). |
| `byway key` | Check the current key. |
| `byway key sub 'URL'` | Refresh the key list from a subscription. Keep the current key if it is still listed. |
| `byway keys` · `byway key use N` | List numbered keys and select one by number. |
| `byway sub 'URL'` | Print the subscription keys. Keep the output private. |
| `byway check [URL]` | Validate the configuration without connecting to the server. |
| `byway probe [URL]` | Test a key in a separate Xray process. In automatic selection mode, omit the URL to test all keys. |
| `byway probe --all` | Test each key in the automatic selection pool. |
| `byway on` · `byway off` | Enable byway or disable it and restore direct access. |

## Lists and settings

| Command | Purpose |
|---|---|
| `byway mode lists` · `byway mode all` | Route listed destinations through the VPN or use the VPN for all traffic except exclusions. |
| `byway list` | Show the mode and list summary. |
| `byway list domains` · `byway list subnets` | Print your domains or subnets. |
| `byway add example.org 192.0.2.0/24` | Add a domain and a subnet. If you enter a full URL, byway extracts the hostname. |
| `byway add -` | Paste a list into the terminal and press Ctrl+D when done. |
| `byway del example.org` | Remove a domain. To remove several domains or subnets, separate them with spaces. |
| `byway list ready` | Show names and descriptions of ready-made lists. |
| `byway list ready on NAME` · `byway list ready off NAME` | Enable or disable a list by name. |
| `byway presets` | Download selected lists. Run `/etc/init.d/byway reload` to apply them. |
| `byway set [NAME]` | Show all settings or one value. |
| `byway set NAME VALUE` · `byway set NAME default` | Change a setting or restore its default. |
| `byway lang ru` · `byway lang en` | Choose the language for the CLI and LuCI. For English, byway downloads and verifies a translation file. |

## Diagnostics

| Command | Purpose |
|---|---|
| `byway health` | Check the service, VPN connection, traffic and DNS. [Interpret the results](troubleshooting.en.md). |
| `byway status [--short]` | Show the current state. Use `--short` for a summary. |
| `byway doctor` | Check packages, free space, conflicts and updates. |
| `byway doctor --fix` | Try to restore startup, cron jobs, the service and interception. The VPN may briefly disconnect. |
| `byway report [FILE]` | Create a report without the key. Review addresses and other network details before sharing it. |
| `byway show` · `byway nft` | Show a summary of the Xray configuration or print interception rules. |
| `byway top [N]` · `byway stat` | Show frequently used entries or collect statistics now. Both require `show_usage`. |
| `byway clear log` · `byway clear stat` · `byway clear all` | Delete the status log, usage statistics or both. |
| `byway job log` | Read the LuCI background job log. Exit code `3` means the job is running, `0` means success and `1` means failure. |
| `byway gen` | Rebuild the configuration after manual edits. Run `/etc/init.d/byway reload` to apply it. |
| `byway plumb on` · `byway plumb off` | Enable or remove interception. Removing it can allow traffic to bypass the VPN. |
| `byway version` · `byway help all` | Show the version or full command help. |

## Backup and updates

| Command | Purpose |
|---|---|
| `byway export /tmp/byway.txt` | Save settings and lists without the key. Copy the file off the router before rebooting. |
| `byway export /tmp/byway.txt --with-key` | Include the key in the backup. Protect it like a password. |
| `byway import /tmp/byway.txt --no-key` | Restore settings and keep the current key. Omit `--no-key` to restore the saved key. The service restarts. |
| `byway update --check` · `byway update` | Check for a byway update or install it. |
| `byway update --force` · `byway update --rollback` | Reinstall the same release or roll back to the previous installation. |
| `byway core --check` · `byway core tested` | Check the Xray version or install the one tested with byway. See [other options](engine.en.md), including `stable` and `newest`. The older `byway engine` alias still works. |
| `byway core restore` | Restore Xray after a firmware upgrade. If OpenWrt packages are missing too, check dependencies with `byway doctor` first. |
| `byway-uninstall --dry-run` | Preview the changes before [uninstalling](../README.en.md#removal). |

By default, byway checks for updates every 12–36 hours (`update_check`). Automatic installation (`auto_update`) is off. If enabled, byway installs updates within the same release series at the scheduled hour (04:00 router time by default). Regular releases have a three-day waiting period after detection. Important releases skip this delay.
