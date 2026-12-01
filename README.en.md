<div align="center">

# 🛰️ RemnaPilot

### A terminal control panel for [Remnawave](https://docs.rw)

Domains, certificates, updates, nodes, backups and server hardening —<br>
one `rw` command instead of a dozen guides.

[![Release](https://img.shields.io/github/v/release/Dubstep2004/RemnaPilot?style=for-the-badge&color=00bcd4)](https://github.com/Dubstep2004/RemnaPilot/releases/latest)
[![Tests](https://img.shields.io/github/actions/workflow/status/Dubstep2004/RemnaPilot/check.yml?branch=main&style=for-the-badge&label=tests)](https://github.com/Dubstep2004/RemnaPilot/actions)
[![License](https://img.shields.io/badge/license-all_rights_reserved-8a63d2?style=for-the-badge)](LICENSE)
[![Bash](https://img.shields.io/badge/bash-5+-4EAA25?style=for-the-badge&logo=gnubash&logoColor=white)](#-requirements)

[Русский](README.md) · **English** · [Changelog (RU)](CHANGELOG.md) · [Releases](https://github.com/Dubstep2004/RemnaPilot/releases)

<img src="assets/menu-en.png" width="440" alt="RemnaPilot main menu">

</div>

---

## ⚡ Install in 30 seconds

**1.** SSH into your panel (or node) server as `root`.

**2.** Paste one line:

```bash
bash <(curl -sSL https://raw.githubusercontent.com/Dubstep2004/RemnaPilot/main/remnapilot.sh) --lang en
```

**3.** Done. From now on open the menu with:

```bash
rw
```

> [!TIP]
> No GitHub access from the server? Download `remnapilot.sh` from the [latest release](https://github.com/Dubstep2004/RemnaPilot/releases/latest), copy it to the server and run `sudo bash remnapilot.sh --lang en`.

---

<!-- whats-new:start -->
## 🆕 What's new in v2.15

#### ✨ New

- Panel + node on one server: placeholder site on the node domain via the panel web server (Nginx or Caddy) on 127.0.0.1:8443, random, Reality points to it
- Node install: WARP with one question (yes/no) — ChatGPT, Gemini, Netflix via Cloudflare
- Node reinstall: web server — keep, switch to Nginx or Caddy with a random placeholder site, or remove
- Node install: Nginx or Caddy web server of your choice (selfsteal). A random placeholder site is installed — switch to another or your own: Nodes → Selfsteal for Reality → Change placeholder site

<details>
<summary><b>Previous version — v2.14</b></summary>

#### ✨ New

- New install types: Panel + node on one server (installs the panel too if missing) · Panel + subscription page · Panel only · Node on this server · Add node to panel · Subscription page
- Add node to panel: installs the node on another server over SSH (IP or domain), takes SECRET_KEY itself, adds the node to the panel with the chosen profile and waits for it to connect
- The panel administrator is created during install: a random login and password are shown at the end and saved in /root/remnawave-admin.txt (root only); the API token for RemnaPilot is created right away too
- Reinstall: Panel + node · Panel · Node · Subscription page — in the "Reinstall" group
- Reinstall panel: the web server can be changed — keep the current one or install the other (Nginx ↔ Caddy). Domains, subscription, the subscription page, closed login and brute-force protection carry over; the old web server is kept in a copy
- Selfsteal on Nginx or Caddy, your choice. Nginx: a certificate via certbot, renewal and reload on their own, the site only on 127.0.0.1

#### 🐛 Fixed

- "Where to click" hints pointed to old item names (Install panel, Node install and update → Delete node)
- Delete panel: the RemnaPilot API token and the admin password file of the removed panel were left behind
- Selfsteal: after installing a placeholder site the certificate check always said "not issued"

</details>

📜 [Full changelog (RU)](CHANGELOG.md) · 🏷️ [All releases](https://github.com/Dubstep2004/RemnaPilot/releases)

> After an update RemnaPilot shows what's new by itself. Full history in the terminal — `rw --changelog`.


<!-- whats-new:end -->

---

## ✨ Features

<table>
<tr>
<td width="50%" valign="top">

### 🌐 Domains
- Change the **panel and subscription** domains at once
- Keep the old subscription domain working — **clients don't break**
- **Change a node's domain** — in the panel and for clients at once
- Remove old domains and aliases
- Preview and **roll back** any change

</td>
<td width="50%" valign="top">

### 🔒 Certificates
- Port 80, 443, Cloudflare DNS or manual DNS
- Busy or closed port — a **clear reason** and another method
- Auto-renewal that doesn't break

</td>
</tr>
<tr>
<td valign="top">

### 🔄 Updates
- Panel, subscription page, nodes — with **backup and rollback**
- **Nightly update check** with a menu hint
- Optional fully automatic updates at night

</td>
<td valign="top">

### 💾 Backups
- Database backup and restore
- **Scheduled auto-backup**
- Archive delivered **to Telegram**, password-encrypted 🔒

</td>
</tr>
<tr>
<td valign="top">

### 🖥️ Panel and nodes
- **Install the panel** from scratch: Nginx or Caddy, certificate, secrets
- **Panel and node on one server** — the node appears in the panel right away
- **Subscription page** on its own domain
- **Reinstall the panel and nodes** keeping all data and settings, with a web server switch Nginx ↔ Caddy
- **Multi-panel** — other panel servers from one menu
- Install a node locally, via SSH or with one command — with a domain check
- **Forgot the password** — reset with guidance
- Delete the panel or a node — with a backup and confirmation
- **All nodes status** on one screen
- geoip / geosite, **WARP** for ChatGPT etc.

</td>
<td valign="top">

### 🛡️ Protection and server
- **Close panel login**: only your IPs or a secret link
- Panel **password brute-force protection** (fail2ban)
- One-click **firewall** and a clear **rules list**
- SSH hardening: port, fail2ban, key-only login
- IPv6 on/off, BBR, swap, time sync, disk cleanup
- **Move the panel** to another server

</td>
</tr>
<tr>
<td valign="top">

### 🚫 Nodes: protocols, disguise and blocking
- **Ready Xray profiles**: Reality, XHTTP, Trojan, Hysteria2 and "all in one"
- **Hysteria2 on node**: certificate, NET_ADMIN, UDP port — one button
- **Selfsteal for Reality** — your own site on the node domain, on Nginx or Caddy, 12 placeholder sites in Russian or English, or your own site
- **Torrent blocking** (Xray rule or Torrent Blocker)
- **Ad and tracker blocking** for all clients
- **Reality SNI picker** right on the node: junk filtering, best SNI and backups, set into the profile
- IP check **from Russia**

</td>
<td valign="top">

### 🎨 Comfort
- 6 themes, number style, logo
- Word **search** and compact mode
- **Clear errors**: the cause and what to do
- Log by day with filters and search
- English and Russian

</td>
</tr>
</table>

---

## 🎨 Make it yours

The menu opens as **folders**: 7 folders on the main screen, items in groups inside. Everything is in **Other → Appearance**: theme, number style (`1` `1)` `[1]` `1.` `①`), logo, status view, compact mode, menu view (folders or the full list) and **live status** — the status box refreshes by itself while the menu is open.

**Search** — instead of a number, type a word like `cert`, `backup` or `warp` and the item opens right away.

<div align="center">
<img src="assets/folder-ru.png" width="400" alt="Nodes folder">&nbsp;&nbsp;<img src="assets/sni.png" width="420" alt="Reality SNI picker">
<br><br>
<img src="assets/themes.png" width="820" alt="6 themes">
</div>

---

## ⌨️ CLI

| Command | What it does |
|---|---|
| `rw` | open the menu |
| `rw --help` | every command with examples |
| `rw new.domain.com` | change the panel domain |
| `rw --sub sub.domain.com` | change the subscription domain |
| `rw --dry-run new.domain.com` | preview without changes |
| `rw --update` / `--update-all` | update the panel / panel and nodes |
| `rw --check-updates` | check what can be updated |
| `rw --backup` | back up and send to Telegram |
| `rw --cert-status` | certificate expiry |
| `rw --decrypt file.tar.gz.enc` | decrypt a backup archive from Telegram |
| `rw --selftest` | check the server is ready (read-only) |
| `rw --self-update` | update RemnaPilot itself (authenticity-checked) |
| `rw --verify` | check that the file matches the official release |
| `rw --uninstall` | remove RemnaPilot (panel and nodes are not touched) |
| `rw --lang en` | English interface |

---

## ❓ FAQ

<details>
<summary><b>Forgot the panel password?</b></summary>

**Panel → Forgot the panel password.** The old password can't be recovered — the panel stores only its hash — but the superadmin can be reset with the official Rescue CLI. Users, nodes and settings stay. Right after the reset open the panel and register a new administrator: whoever opens it first becomes the admin.
</details>

<details>
<summary><b>Is it safe?</b></summary>

Configs and the database are backed up before every change; domain changes and updates can be rolled back. Risky actions — SSH port, firewall, key-only login — are checked so you don't lose access. Everything is logged to `/var/log/remnapilot.log`.
</details>

<details>
<summary><b>How do I know my RemnaPilot is genuine?</b></summary>

Every [release](https://github.com/Dubstep2004/RemnaPilot/releases) ships a SHA-256 checksum. Each update is verified against it and **a file with a mismatching checksum is never installed**. Check the installed file with `rw --verify` or **Other → About**.
</details>

<details>
<summary><b>How do I uninstall it?</b></summary>

**Other → Remove RemnaPilot** or `rw --uninstall`. The panel, nodes, database, certificates, backups and server settings stay. Settings and the node list can be saved before removal.
</details>

<details>
<summary><b>How do I update RemnaPilot?</b></summary>

It checks for a new version every night and shows a hint in the menu. Update via **Panel → Updates → RemnaPilot** or `rw --self-update`. Fully automatic updates: **Panel → Updates → Auto-update**.
</details>

<details>
<summary><b>How do I get backups in Telegram?</b></summary>

**Panel → Auto-backup → Telegram** → create a bot with @BotFather, paste the token and send the bot any message — the script finds your chat automatically. Then set a password in **Encryption for Telegram**: the archive contains panel secrets, so it is not sent without one. Restore: `rw --decrypt archive.tar.gz.enc`. Keep the password in a password manager.
</details>

---

## 📋 Requirements

- Debian or Ubuntu (most features work on other systemd distributions)
- Remnawave installed per the [official guide](https://docs.rw)
- `root` access

## 🧪 Tests

Two stages, both in GitHub Actions. **No release is published if any check fails.**

- **On stubs** — every change: domains, certificates, updates and rollback, nodes, backups, firewall, the whole menu in both languages and English translation completeness.
- **On a real Remnawave** — the panel is installed per [docs.rw](https://docs.rw) on a clean machine, and RemnaPilot really changes the domain and rolls it back, backs up and restores the database, updates the panel, and explains real Docker errors on a deliberately broken panel. Also weekly, to catch a new Remnawave version breaking something.

## 📄 License

© 2026 Dubstep2004. **All rights reserved.** See [LICENSE](LICENSE).

You may use RemnaPilot on your servers (including commercially), read the code and send Issues and Pull Requests. Publishing copies (modified or not), selling it or presenting it as your own requires the author's written permission.
