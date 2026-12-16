# ServerSaku — UI Redesign Brief for Google Stitch

**Product:** ServerSaku (Server Saku) — Android VPS control room
**Package:** `id.apps.serversaku`
**Document version:** 1.0 — for ServerSaku 1.13.0
**Purpose:** A complete, Stitch-readable design brief for redesigning the Flutter UI without losing the product's warm, friendly identity.

---

## 0. How to use this document with Google Stitch

Stitch works best when you give it **one screen at a time**, in **English**, with a **consistent master style prompt**. Use this document in this order:

1. Open a new Stitch project. Choose **Mobile app** and a **390 × 844** frame (iPhone 14 / typical Android portrait).
2. Paste **Prompt A — Master System** (Section 10.1) once, as the project style.
3. Generate the **Dashboard** first (Prompt B). This becomes the visual anchor.
4. Generate the remaining screens one by one using their prompts in Section 10.
5. After each generation, keep the layout you like and re-run only the prompt of the screen that drifted.
6. Use the **Design QA checklist** (Section 11) before handing the result to a Flutter developer.

> **Important:** Stitch produces static mockups, not production code. Treat every generated frame as a visual reference. Layout order, component names, spacing, and tokens in this document are the source of truth.

**Recommended generation order** (keeps the system consistent):

1. Dashboard → 2. Services → 3. Web Apps → 4. Files → 5. AI chat → 6. Agent chooser → 7. Ops hub → 8. App Store → 9. App Control → 10. Backup → 11. SSL → 12. Push → 13. Settings → 14. Connect → 15. secondary tools.

If your Stitch plan limits prompt length, paste **Section 13 — One-paragraph brief** first, then the per-screen prompt. The per-screen prompt already contains the essential style rules.

### What "good" looks like

- A calm, warm operations cockpit — not a generic dark admin panel.
- Cream paper background, tangerine action color, pine success color.
- Soft cards with a thin warm border and a gentle shadow.
- One hero moment per screen; everything else earns its space.
- Technical data (logs, ports, commands) sits on a dark "console" surface with monospace type.
- Destructive actions are visually separated, labeled, and confirmed.

---

## 1. Product brief

### 1.1 What ServerSaku is

ServerSaku is a **local-first Android app for managing a Linux VPS over SSH**. There is no ServerSaku backend. The phone connects directly to the server, discovers services and web apps, and exposes day-to-day operations in a friendly mobile interface.

Core capabilities:

- SSH login with host-key pinning; credentials in Android Keystore.
- Automatic server discovery: systemd services, listening ports, processes, Nginx configs, web apps.
- Multi-server profiles with health history.
- Live dashboard: CPU, memory, disk, uptime, service status.
- Service control: start, stop, restart, logs.
- SFTP file manager: browse, upload, download, edit, chmod, archive, trash.
- Web app launcher: direct URL or SSH tunnel to a local port.
- Terminal with tmux, extra keys, and adjustable font.
- Ops hub: logs, Docker, processes, security/firewall, cron, databases, Nginx, WordPress toolkit, SSL, backup, audit log, transfers.
- AI assistant: OpenCode or Hermes agent, streaming chat, command proposals with risk approval, attachments, output files.
- App Store with 33 server packages and an App Control Center ("Kelola") for each installed app.
- Backup Center (restic + rclone), SSL automation (Certbot), push alerts (ntfy / Telegram / webhook).
- Bilingual UI: Indonesian and English.

### 1.2 Primary users

| Persona | Context | What they need |
|---|---|---|
| **Solo builder** | Runs 1–3 VPS for client sites, checks the server from a phone | Fast health read, restart a service, open a site, ask AI |
| **Freelance ops** | Manages many small servers for different clients | Switch servers quickly, see what is down, act safely |
| **Learner / homelab** | Curious, less confident with Linux | Plain-language labels, visible consequences, guided actions |
| **Power user** | Knows SSH well, wants speed | Terminal, raw logs, ports, presets, no hand-holding |

### 1.3 Jobs to be done

1. "Is my server healthy right now?"
2. "Which service or site is down, and can I fix it in one tap?"
3. "Show me what is using disk / memory / a port."
4. "Let me run a command or ask an AI without opening a laptop."
5. "Change a config safely, with a confirmation and an audit trail."
6. "Set up backup, SSL, and alerts once, then trust them."

### 1.4 Product personality

Warm, competent, slightly playful. Like a knowledgeable friend who happens to run servers. Never corporate-cold, never cartoonish in operational moments. Indonesian copy is casual-professional; English copy mirrors it without being slangy.

---

## 2. Redesign direction

### 2.1 Concept: **Warm Ops Studio**

Keep the existing cream / tangerine / pine identity, but make it behave like a serious operations tool.

**Keep**

- Warm cream canvas and white cards.
- Tangerine primary, pine success, rose danger.
- Rounded corners, thin warm borders, soft shadows.
- Baloo 2 display + Plus Jakarta Sans body.
- Cat mascot as a small brand accent on onboarding and the dashboard hero only.
- Floating 5-tab dock + Settings.

**Change**

- Reduce decorative gradients to **one hero per screen**.
- Replace mixed card styles with a predictable card anatomy: icon → title → metadata → status → action.
- Give every operational screen the same top-to-bottom rhythm:
  **Context → Status → Primary action → Details → Danger zone.**
- Introduce a **console surface** for logs, commands, ports, and config paths.
- Make status legible at a glance using a 4 px left status rail on service/app rows.
- Group the Ops hub into four intent-based sections instead of a flat list.
- Move rare and dangerous actions behind a "more" menu or a bottom sheet.
- Standardize spacing on a 4 pt grid and radii on a small scale.

### 2.2 Five design rules

1. **Status before decoration.** A user should know if the server is healthy within one second of opening the app.
2. **One hero, one verb.** Each screen has one visually dominant card and one primary action.
3. **Cards are containers, not confetti.** No card inside a card unless it is a true nested object (e.g., a service row inside a panel).
4. **Technical data gets a console.** Logs, commands, YAML, SQL, ports, and config paths use the dark monospace surface.
5. **Danger is separated.** Destructive actions never sit next to the primary action. They get a labeled danger zone and a confirmation dialog that names the object.

### 2.3 Screen anatomy standard

Every primary screen follows this vertical order:

```
Safe area
├─ App bar / page header        (identity + global actions)
├─ Context strip                (server, environment, last update)
├─ Status block                 (hero or summary card)
├─ Primary action               (one filled button or action row)
├─ Content sections             (cards, lists, grids)
├─ Secondary actions            (outlined / tonal)
└─ Danger zone                  (only when relevant)
```

Scroll padding: 20 px left/right, 20 px top, 40 px bottom (above dock).
Gap between major sections: 22 px. Gap between cards: 12 px. Gap inside cards: 10–14 px.

---

## 3. Design tokens

### 3.1 Color — light theme (default preset "Saku")

| Token | Hex | Use |
|---|---|---|
| `canvas` | `#F7ECDA` | App background (warm cream) |
| `surface` | `#FDF7EC` | Sheets, dialogs, large panels |
| `surfaceAlt` | `#FFFFFF` | Cards, inputs, dock |
| `border` | `#E4D7C2` | 1 px card and input borders |
| `text` | `#26221F` | Primary text (warm ink) |
| `textSoft` | `#6B6158` | Secondary text, metadata |
| `accent` | `#F08A3C` | Primary buttons, active dock tab, focus |
| `accentDeep` | `#C96A1E` | Pressed accent, links on cream |
| `pine` | `#2F6153` | Success, healthy, online (light) |
| `rose` | `#C75D5D` | Danger, offline, destructive |
| `sky` | `#5BA8E8` | Info, logs, neutral action |
| `lavender` | `#9A8CF2` | Storage / analytics accent |
| `mint` | `#67C7A3` | App Store, backup success |
| `peach` | `#FFB38A` | Warm highlight |
| `neoYellow` | `#FFD84D` | Selected server card, user chat bubble |
| `neoPink` | `#FF97B8` | Assistant chat bubble |
| `neoGreen` | `#B9E986` | Success in dark mode |
| `console` | `#171513` | Code / log surface |
| `consoleText` | `#F7ECDA` | Text on console |

**Brand gradient:** `135°`, `#F7A34C → #C96A1E → #9E4A13`.
Use only for: dashboard hero, active dock tab, page-header icon badge, and the single primary CTA on onboarding. Never for body cards.

**Warm wash gradient (optional page background):** `135°`, `#FFE4C7 → #FDF7EC`.
Use behind onboarding and empty states only. Never behind lists.

### 3.2 Color — dark theme

| Token | Hex | Use |
|---|---|---|
| `canvas` | `#171513` | App background |
| `surface` | `#24211E` | Sheets, dialogs |
| `surfaceAlt` | `#2F2A26` | Cards, inputs, dock |
| `border` | `#3D3732` | 1 px borders |
| `text` | `#F7ECDA` | Primary text |
| `textSoft` | `#B8ADA0` | Secondary text |
| `accent` | `#F08A3C` | Primary action |
| `success` | `#B9E986` | Online, healthy |
| `danger` | `#E58A8A` | Offline, destructive |
| `info` | `#7FC0F0` | Logs, info |
| `console` | `#0F0E0D` | Code / log surface |

Dark mode is warm charcoal, not blue-black. Cards are `surfaceAlt`, not pure black. Shadows become a 30% black soft glow.

### 3.3 Semantic colors

| Meaning | Light | Dark |
|---|---|---|
| Online / active / healthy | `#2F6153` | `#B9E986` |
| Warning / pending / update available | `#F08A3C` | `#FFB36B` |
| Offline / failed / destructive | `#C75D5D` | `#E58A8A` |
| Info / neutral technical | `#5BA8E8` | `#7FC0F0` |
| Unknown / not installed | `#6B6158` | `#8E8378` |

Always pair color with **text or an icon**. Never communicate status by color alone.

### 3.4 Theme presets

Ship 12 presets; the default is **Saku**. Presets change seed, deep accent, surfaces, borders, and gradient — never typography or layout.

| ID | Name (ID / EN) | Seed |
|---|---|---|
| `saku` | Saku · oranye hangat / warm orange | `#F08A3C` |
| `ocean` | Samudra · biru / blue | `#2C7DA0` |
| `forest` | Hutan · hijau / green | `#3E7C59` |
| `sunset` | Senja · koral / coral | `#D95F59` |
| `lavender` | Lavender · ungu / purple | `#7B61C9` |
| `midnight` | Tengah malam · biru gelap / deep blue | `#4C6FBF` |
| `kali` | Kali Linux · biru baja / steel blue | `#3FA9D9` |
| `aapanel` | AA Panel · hijau / green | `#2AA84A` |
| `naruto` | Naruto · oranye & navy / orange & navy | `#F08A24` |
| `onepiece` | One Piece · merah & emas / red & gold | `#D64545` |
| `blackclover` | Black Clover · emas & hijau / gold & green | `#2E9E63` |
| `waifu` | Waifu · pink pastel / pastel pink | `#E86FA6` |

### 3.5 Custom accent

Users may override the seed with one of 12 accent dots: tangerine, ocean, pine, rose, lavender, mint, `#E86FA6`, `#F4C542`, `#4C6FBF`, `#2AA84A`, `#8E6CEF`, `#00A6A6`.
When a custom seed is set, derive buttons, focus rings, and active dock gradient from that seed. Keep semantic status colors unchanged.

### 3.6 Typography

**Display / headings:** Baloo 2 (rounded, friendly, high contrast).
**Body / UI:** Plus Jakarta Sans.
**Technical:** system monospace (`Roboto Mono` / `JetBrains Mono` fallback).

If Stitch cannot load these, use:
- Display: **Baloo 2**, fallback **Nunito** or **Outfit**.
- Body: **Plus Jakarta Sans**, fallback **Inter**.

| Role | Size | Weight | Line height | Font |
|---|---|---|---|---|
| Display XL | 44 | 800 | 1.03 | Baloo 2 |
| Display L | 34 | 800 | 1.08 | Baloo 2 |
| Display M | 27 | 800 | 1.12 | Baloo 2 |
| Headline | 22 | 800 | 1.15 | Baloo 2 |
| Title L | 20 | 700 | 1.2 | Baloo 2 |
| Title M | 16.5 | 700 | 1.25 | Baloo 2 |
| Body L | 14.5 | 600 | 1.4 | Plus Jakarta Sans |
| Body M | 13.5 | 400 | 1.45 | Plus Jakarta Sans |
| Body S | 11.5 | 400 | 1.4 | Plus Jakarta Sans |
| Label / eyebrow | 10 | 800 | 1.2 | Plus Jakarta Sans, uppercase, +1.2 tracking |
| Button | 14 | 800 | 1.2 | Plus Jakarta Sans |
| Mono / code | 11–12 | 400 | 1.45 | Monospace |

Rules:

- Page title uses Display M (27/800). Do not use Display L inside app screens; reserve it for onboarding.
- Section title uses Title L (20/700). Uppercase eyebrows are 10/800 with 1.2 tracking.
- Metadata uses Body S with `textSoft`.
- Numbers in metrics use display font, tabular where possible.
- Never use more than three type sizes in one card.

### 3.7 Spacing scale

Base unit: **4 px**.

| Token | Value | Use |
|---|---|---|
| `space-1` | 4 | Icon-to-label tight gap |
| `space-2` | 8 | Chip gaps, inline groups |
| `space-3` | 12 | Card gaps, list gaps |
| `space-4` | 16 | Card inner padding (compact) |
| `space-5` | 20 | Screen horizontal padding |
| `space-6` | 24 | Hero padding |
| `space-8` | 32 | Empty-state vertical padding |
| `space-10` | 40 | Bottom scroll padding above dock |

### 3.8 Radii

| Token | Value | Use |
|---|---|---|
| `radius-xs` | 8 | Tiny tags |
| `radius-sm` | 12 | Mini stats, chips |
| `radius-md` | 16 | Inputs, buttons |
| `radius-lg` | 20 | Standard card |
| `radius-xl` | 24 | Hero card, large panel |
| `radius-2xl` | 28 | Bottom sheet, dock |
| `radius-pill` | 999 | Status pills, filter pills |

### 3.9 Elevation and borders

- Every card: 1 px border (`border`) + soft shadow.
- Light shadow: `0 10 24 rgba(138, 106, 69, 0.12)`.
- Dark shadow: `0 10 24 rgba(0, 0, 0, 0.30)`.
- Hero shadow: `0 14 28 rgba(accentDeep, 0.30)`.
- App bar and dock: no hard elevation; use blur/tint and border instead.
- Avoid drop shadows on text, chips, and table rows.

### 3.10 Iconography

- Material Symbols Rounded / Material Icons Rounded, 20–24 px in UI, 18 px in chips, 28 px in heroes.
- Icon badge sizes: 40 (default), 42 (tool card), 48 (page header), 62 (empty state).
- Icon badge tint: 14% color in light, 20% in dark; icon at full color.
- Use filled icons for active states, outlined for inactive.
- Do not mix filled and outlined icons within the same row.
- Brand/status icons: server `dns`, service `tune`, web `language`, files `folder`, AI `auto_awesome`, ops `monitor_heart`, backup `backup`, SSL `lock`, alerts `notifications_active`.

### 3.11 Motion

| Interaction | Duration | Easing |
|---|---|---|
| Card press | 130 ms | easeOut, scale 0.975 |
| Card color/shadow | 180 ms | easeOut |
| Dock tab select | 220 ms | easeOutCubic |
| Page transition | 250–300 ms | fade + slight upward slide |
| Skeleton shimmer | 1100 ms | easeInOut, alpha 0.45→1.0 |
| Status change | 180 ms cross-fade | easeOut |
| Sheet open | 280 ms | easeOutCubic |
| Snackbar | 250 ms | easeOut |

Motion is subtle. No bouncing cards or looping decorative animation. The only continuous animation allowed is the skeleton shimmer and the live-status pulse (a 2-second soft opacity pulse on the live dot).

### 3.12 Haptics

- Dock tab, filter chip, card tap: `selectionClick`.
- Start / stop / restart service: `mediumImpact`.
- Reboot, delete, purge, factory reset: `heavyImpact`.
- Success toast: no haptic; error toast: `heavyImpact`.
- Do not haptic on scroll, typing, or every list row.

### 3.13 Voice and copy

- Indonesian is the default. English is a full mirror, not a shortened translation.
- Sentence case for labels. No ALL CAPS except 10 px eyebrows.
- Buttons use verbs: "Hubungkan", "Jalankan backup", "Terbitkan SSL", "Pasang", "Kelola".
- Errors say what happened and what to do next: "Gagal mengambil data. Periksa koneksi lalu coba lagi."
- Technical nouns stay in English: systemd, container, snapshot, restic, Certbot, journalctl.
- Never show raw stack traces in the main UI. Put them in a collapsible "Detail" console.
- Cat mascot: one per screen maximum. Use on onboarding, dashboard hero, and empty states. Never inside dialogs or danger zones.

---

## 4. Navigation and information architecture

### 4.1 Primary navigation

A floating, rounded bottom dock with 5 destinations + Settings:

| # | Icon (inactive → active) | Label ID | Label EN | Screen |
|---|---|---|---|---|
| 0 | `space_dashboard_outlined` → `space_dashboard_rounded` | Dashboard | Dashboard | Dashboard |
| 1 | `tune_rounded` | Layanan | Services | Services |
| 2 | `language_rounded` | Web | Web | Web Apps |
| 3 | `folder_outlined` → `folder_rounded` | File | Files | File Browser |
| 4 | `auto_awesome_outlined` → `auto_awesome_rounded` | AI | AI | Agent chooser → AI chat |
| — | `settings_rounded` | Setelan | Settings | Settings |

Dock specs:

- Outer padding: 14 px left/right, 12 px bottom.
- Container: white 97% (light) / `surfaceAlt` 96% (dark), 1 px border, radius 28, height 60 + 7 px vertical padding.
- Active tab: brand gradient fill, radius 18, white icon and 9.5 px 800 label, soft accent shadow.
- Inactive tab: transparent, `textSoft` icon and 9.5 px 600 label.
- Settings: 42 × 42 px rounded square, 16 px radius, 10% tangerine tint.
- Hide the dock when the IME is open.
- The AI tab does not switch a tab directly; it opens the agent chooser bottom sheet. If the user has chosen "always ask" off, it opens the remembered agent.

### 4.2 Full route map

| Route | Screen | Entry point |
|---|---|---|
| `/` | Splash | App launch |
| `/pin` | PIN lock | Launch when PIN enabled |
| `/connect` | Connect / Login | Launch when disconnected |
| `/home` | Main shell — Dashboard | After connect |
| `/services` | Services | Dock tab 1, deep link |
| `/files` | Files | Dock tab 3, deep link |
| `/ai` | AI | Dock tab 4, deep link |
| `/terminal` | Terminal | Dashboard quick action, app control presets |
| `/ops` | Ops hub | Dashboard card, Settings |
| `/ops/logs` | Logs | Ops hub |
| `/ops/docker` | Docker | Ops hub |
| `/ops/processes` | Processes | Ops hub |
| `/ops/doctor` | Doctor | Ops hub |
| `/ops/ssl` | SSL monitor | Ops hub |
| `/ops/ssl-auto` | SSL automation | Ops hub, app control |
| `/ops/backup` | Backup Center | Ops hub, app control |
| `/ops/security` | Security / Firewall | Ops hub |
| `/audit` | Audit log | Settings → Panel Control |
| `/transfers` | Transfer queue | Files app bar, notification |
| `/settings/monitoring` | Monitoring | Settings |
| `/servers` | All servers | Dashboard |
| `/notifications` | Notification history | Settings |
| `/settings` | Settings | Dock settings button |
| `/settings/notifications` | Notification settings | Settings |
| `/settings/push` | Push alerts | Settings |
| `/settings/widget` | Home-screen widget | Settings |
| `/settings/pin` | PIN settings | Settings |
| `/settings/diagnostics` | Diagnostics | Settings |
| `/about` | About & donation | Settings |

App Store, App Control, Backup, SSL, Push, Database, Cron, Nginx, WP Toolkit, Docker, Security, and Servers are pushed as full-screen routes from their parent.

### 4.3 Hierarchy principles

- **Dashboard** answers "how is it?" and routes to action.
- **Ops hub** answers "what tool do I need?" and groups tools by intent, not alphabetically.
- **Settings** is grouped by object: Server, Appearance, Security, Panel Control, AI Agents, Data & notifications, Maintenance, About.
- App-specific management lives in **App Control**, reached from an installed app in the App Store. Never duplicate it in Settings.
- The AI tab is an agent chooser, not a fixed chat. Hermes opens as a full screen; OpenCode opens in the AI tab.

### 4.4 Ops hub grouping (redesign)

Replace the flat list with four labeled sections:

1. **Pantau** — Logs, Docker, Processes, Monitoring, Audit log.
2. **Rawat** — App Store, Database, Nginx sites, WordPress Toolkit, Cron.
3. **Amankan** — Security / Firewall, SSL monitor, SSL automation, Fail2ban, ClamAV.
4. **Otomatiskan** — Backup Center, Push alerts, Transfers.

Each section has a SectionHeader and a 2-column grid of compact tool tiles. The top summary strip shows CPU / RAM / Disk / Uptime.

---

## 5. Component library

Use these names in Stitch prompts and Flutter implementation. Sizes are for a 390 px-wide frame.

### 5.1 `PageHeader`

- Optional 48 × 48 gradient icon badge (radius 18), 14 px gap.
- Optional 10 px uppercase eyebrow in accent color.
- Title: 27/800 display.
- Subtitle: 11.5/400 with 1.45 line height, max 2 lines.
- Optional actions on the right: 40 px icon buttons.
- No back button inside the component; the app bar owns it.

### 5.2 `SectionHeader`

- Title 20/700, optional subtitle 11.5 in `textSoft`.
- Optional trailing action: text button (`Lihat semua`) or icon button.
- 16 px bottom gap to content.

### 5.3 `SoftCard`

- White `surfaceAlt`, 1 px `border`, radius 20, padding 18.
- Shadow: soft.
- Optional gradient or tinted background (used only for alerts and status banners).
- Tappable cards scale to 0.975 on press and emit a selection haptic.
- No nested `SoftCard` unless representing a separate object.

### 5.4 `GradientCard`

- Brand gradient, radius 24, padding 20–22.
- White text and icons.
- Optional grid texture at 13% white.
- Optional mascot at 20–24% opacity, bottom-right, 116 px.
- Used for dashboard hero, onboarding CTA, and primary "create" moments. One per screen.

### 5.5 `MetricCard`

- 2-column grid, 12 px gap, aspect ratio 1.12.
- Icon 22, label 11.5, value 27/800, detail 11.5, optional meter bar.
- Colors: CPU tangerine, memory pine, storage lavender, uptime accentDeep.
- Meter: height 7, radius pill, track `creamDeep` at 65% (light) / white 8% (dark).

### 5.6 `ToolCard`

- Horizontal row: 42 px icon badge, title 16.5/700, subtitle 11.5, optional badge, chevron.
- Padding 16, radius 20.
- Badge: 9 px 800, tinted pill (e.g., "LIVE", "3 container", "Tidak tersedia").

### 5.7 `StatusPill`

- Dot 6 px + label 10.5/800.
- Online/active: pine (light) / neoGreen (dark), 12–20% tint background.
- Offline: rose, 12% tint.
- Unknown: `textSoft`, label `—`.
- Radius pill, padding 10 × 5.

### 5.8 `FilterPill`

- Height 32, padding 13 × 8, radius pill.
- Active: accent fill, white text, accent border.
- Inactive: white / `surfaceAlt`, `textSoft`, 1 px border.
- Optional 14 px icon.
- Horizontal scroll with 8 px gaps; no wrapping for category filters.

### 5.9 `IconBadge`

- 40 default / 42 tool / 48 header / 62 empty.
- 13–22 px radius.
- Background: color at 14% (light) or 20% (dark).
- Icon: color at full opacity, 52% of badge size.

### 5.10 `MiniStat`

- Inline tinted chip: icon 13 + label 10/700 + value 11/800.
- Padding 11 × 8, radius 12.
- Used in summaries and card footers.

### 5.11 `SearchField`

- Height 48, radius 16, filled `surfaceAlt`, 1 px border.
- Leading search icon 20, trailing clear button when non-empty.
- Placeholder 13 px in `textSoft`.

### 5.12 Buttons

| Type | Height | Radius | Fill | Text |
|---|---|---|---|---|
| Filled | 48 | 16 | accent | white, 14/800 |
| Filled tonal | 44 | 16 | accent 16% | accentDeep, 13/700 |
| Outlined | 44 | 15 | transparent, 1.4 px border | `text`, 13/700 |
| Text | 40 | 12 | transparent | accentDeep, 13/700 |
| Danger | 48 | 16 | rose | white, 14/800 |

Only one filled button per viewport section. Destructive buttons use rose and live in the danger zone.

### 5.13 `ConsoleCard` (new)

- Background `#171513` (light) / `#0F0E0D` (dark), radius 16, padding 14.
- Text `#F7ECDA`, monospace 11–12, line height 1.45.
- Horizontal scroll for long lines; never wrap shell commands mid-token.
- Top-right copy icon and optional expand icon.
- Used for: logs, commands, SQL, YAML, config paths, terminal presets, output text.
- Add a 28 px header row: `TERMINAL` / `LOG` / `OUTPUT` in 9 px uppercase, 60% opacity, plus copy.

### 5.14 `Banner`

- Tinted card, radius 16, padding 12–14.
- Left icon 18; title 13/700; body 11.5.
- Variants: info (sky), warning (accent), danger (rose), success (pine).
- Used for: sudo note, certbot missing, rclone missing, update available, connection lost.

### 5.15 `EmptyState`

- Centered, 32 px horizontal padding, 40 px vertical.
- 62 px tinted icon badge, 16 px gap.
- Title 16.5/700, body 11.5/400 centered, optional action button.
- One short sentence of guidance, not a paragraph.

### 5.16 `LoadingState` and `SkeletonCard`

- Inline spinner 26 × 26, 2.6 px stroke, optional 11.5 label.
- Skeleton card mirrors `SoftCard`: 40 px avatar, 120 × 14 title bar, 56 × 18 pill, then 2–6 body lines.
- Shimmer 1100 ms, alpha 0.45→1.0.
- Never show a full-screen spinner when a skeleton layout is known.

### 5.17 `ConfirmDialog`

- Radius 26, surface background, 24 px padding.
- Title 21/800, body 13.5/1.5.
- Optional embedded `SoftCard` for a fingerprint or path.
- Actions: text "Batal" + filled/danger confirm.
- For dangerous actions, the confirm button repeats the verb ("Reboot", "Hapus permanen", "Copot + hapus konfigurasi").
- No mascot, no illustration.

### 5.18 `BottomSheet`

- Top radius 28, drag handle, surface background.
- 20 px horizontal padding, 28 px bottom padding.
- Title 20/700, optional subtitle 11.5.
- Used for: agent chooser, theme picker, accent picker, file properties, app details, logs, quick actions.

### 5.19 `ServerRow`

- 44 px icon/avatar, name 14.5/600, secondary line (`unit • description` or `user@host`) 11.5.
- Trailing `StatusPill` or chevron.
- Optional 4 px status rail on the left edge for lists of services/apps.
- Row height 64–72, divider 1 px `border` at 60% opacity.

### 5.20 `AppCard` (App Store)

- Header row: 40 px app icon badge, name 16.5/700, category 11.5, trailing status pill or update badge.
- Description 2 lines max, 11.5.
- Metadata row: installed version, service status, package manager chip (`apt` / `dnf`).
- Action row: primary `Pasang` / `Update`, secondary `Kelola`, overflow menu (`Copot`, `Copot + hapus konfigurasi`, `Dokumentasi`).
- Installed cards always show `Kelola`.

---

## 6. Screen blueprints

Each blueprint lists vertical order. Use the matching Stitch prompt in Section 10 for generation.

> These blueprints describe the **target redesign**, not a pixel copy of 1.13.0. Controls explicitly marked "proposed" or "redesign" are additions; everything else maps to an existing screen or route. When in doubt, keep the current function and improve its hierarchy.

### 6.1 Splash

**Purpose:** brand moment and connection gate.
**Layout:**

1. Full-bleed cream canvas with a subtle warm wash at the top.
2. Center: 88 × 88 rounded app tile (radius 26) with the cat/server mark, soft tangerine shadow.
3. Wordmark "ServerSaku" 34/800, subtitle "VPS di saku kamu." 13.5.
4. Bottom third: 160 px wide linear progress bar, 3 px tall, accent fill on `creamDeep` track.
5. Status line 11.5 `textSoft`: "Menyiapkan saku…" → "Memeriksa kunci…" → "Menghubungkan…".
6. Small version label bottom: 10 px, 40% opacity.

**Do not:** add navigation, buttons, or cards. This screen is a held breath.

### 6.2 PIN lock

**Purpose:** unlock the app without exposing server data.
**Layout:**

1. Centered 72 px lock icon badge, radius 24, accent tint.
2. Title "Buka ServerSaku" 27/800.
3. Subtitle "Masukkan PIN 6 angka." 11.5.
4. Six PIN dots, 14 px, 16 px gap; filled dots accent, empty dots bordered.
5. 3 × 4 keypad: 1–9, fingerprint/biometric placeholder only if implemented, 0, backspace.
6. Error state: dots turn rose, 8 px shake, helper text "PIN salah. Sisa 3 percobaan."
7. Text button "Lupa PIN? Keluar dari aplikasi" at the bottom (opens destructive confirm).

**Do not:** show server name, host, or notifications on this screen.

### 6.3 Connect / Login

**Purpose:** connect to a VPS or pick a saved profile.
**Layout:**

1. Top brand row: 52 px tangerine tile with server icon + "ServerSaku" 20/700.
2. Hero row: title "VPS di saku kamu." 34/800 (2 lines max) + 92 px cat mascot on the right.
3. Subtitle "Kelola server lewat SSH, langsung dari HP." 13.5/1.5.
4. SectionHeader "Server tersimpan" + "Pilih untuk mengisi form."
5. Saved server cards (stack, 12 px gap): server icon, name, `user@host:port`, group chip; selected card uses `neoYellow` tint; trailing overflow (delete).
6. Divider or 24 px gap.
7. Form card:
   - Nama server
   - Host / IP
   - Port (22)
   - Username (root)
   - Password (obscured, show/hide)
   - Grup (Umum)
   - SSH key switch + "Buat kunci" text button when none exists.
8. Primary filled button "Hubungkan" full width.
9. Helper text under button: "Host key akan diverifikasi saat koneksi pertama."
10. Host-key trust dialog on first connection: fingerprint in a `ConsoleCard`, "Percayai & hubungkan" + "Batal".

**States:** idle, connecting (button spinner + disabled fields), error banner above button, saved list empty.

### 6.4 Dashboard

**Purpose:** one-second health read + fastest route to action.
**Layout:**

1. **Greeting row:** avatar/server icon 40, "Halo, root" 16.5/700, online dot + `host:port` 11.5, theme toggle icon on the right.
2. **Hero card** (GradientCard, 24 radius):
   - Top row: "TERHUBUNG" pill with dot + server icon.
   - Hostname 28/800 white.
   - `IP • OS` 13 white 85%.
   - Grid texture 13% + cat mascot 24% bottom-right.
3. **Error banner** if metrics fail: rose tint, message, retry icon.
4. **SectionHeader "Kesehatan server"** + subtitle "Snapshot terakhir" + refresh icon.
5. **2 × 2 metric grid:** CPU (tangerine), Memori (pine), Penyimpanan (lavender), Uptime (accentDeep). Each: icon, label, value, detail, meter (uptime has no meter).
6. **SectionHeader "Aksi cepat".**
7. **Quick actions row:** Terminal (outlined) + Reboot (rose outline). Height 56, icon above label.
8. **Backup card:** "Backup database" + "Jalankan skrip backup" + chevron.
9. **Ops hub card:** sky icon badge, "Pusat Operasi", "Log • Docker • Proses • Keamanan", chevron, badge `log • docker • ps`.
10. **All servers card:** tangerine icon badge, "Semua server", "Lihat kesehatan tiap VPS", chevron.
11. **SectionHeader "Layanan"** + "4 layanan teratas".
12. **Service panel:** white card with up to 4 `ServerRow`s, status pill each. Empty: "Belum ada layanan. Tambahkan di Setelan."

**Hierarchy note:** the hero is the only gradient. Metric cards are white. Do not add a second hero.

### 6.5 Services

**Purpose:** start/stop/restart systemd services and read logs.
**Layout:**

1. App bar "Layanan" + refresh.
2. PageHeader: eyebrow `systemd`, title "Layanan", subtitle "Kontrol service di server ini.", icon `tune`, accent accent.
3. Summary strip: 3 `MiniStat`s — "Aktif 4", "Berhenti 1", "Total 5".
4. Search field "Cari layanan…".
5. Filter pills: Semua / Aktif / Berhenti.
6. Service cards:
   - 4 px status rail on the left edge (pine/rose).
   - Row: 40 px icon avatar, name 16.5/700, `unit • description` 11.5, `StatusPill`.
   - Action row: Start / Stop / Restart / Log, each outlined compact, 8 px gap, wrap on narrow screens.
   - Busy state: the tapped button shows a 14 px spinner; all buttons disabled.
7. Empty state: `tune` badge, "Belum ada layanan", "Tambahkan layanan di Setelan atau deteksi ulang server.", action "Deteksi ulang".
8. Pull-to-refresh.

**Danger:** Stop/Restart open a confirmation only for `ssh`, `nginx`, `mariadb`, `postgres`, `docker` and units whose name contains `ssh`/`network`. The dialog names the unit.

### 6.6 Web Apps

**Purpose:** open a website or a tunneled local app.
**Layout:**

1. App bar "Web Apps" + refresh.
2. PageHeader: eyebrow `nginx • apache • caddy`, title "Web Apps", subtitle "Situs dan panel yang terdeteksi di server ini.", icon `language`, accent sky.
3. Live pill row: pulsing dot + "Realtime • otomatis tiap 15 dtk", count "6 web app", refresh icon.
4. Cards:
   - 52 px site icon/avatar with color tint.
   - Name 16.5/700, detection source 11.5 (`Nginx`, `Cloudflare Tunnel`, `Port lokal • tunnel SSH`).
   - URL or tunnel line in accentDeep 11.5/700, 1 line ellipsis.
   - Trailing arrow.
5. Empty state: `travel_explore` badge, "Belum ada web app terdeteksi.", action "Pindai ulang".
6. Tapping opens an in-app WebView with a top URL bar and reload/close actions.

**Rule:** a tunneled app must show a small `TUNNEL` pill; never pretend it is public.

### 6.7 Files

**Purpose:** browse and manage the remote filesystem.
**Layout:**

1. App bar: title "File Server"; actions: search, grid/list toggle, add menu (upload, folder, file, compress), transfers badge, select, empty trash (trash mode), refresh.
2. Path bar: up button + path field with folder icon; 12 px horizontal padding.
3. Trash banner if in trash: rose tint, "Item di sampah bisa dipulihkan atau dihapus permanen."
4. Search panel when active: field + "Cari di seluruh VPS" action; remote-search result count.
5. Selection header: "3 dipilih" + "Selesai memilih" + batch actions (download, move, copy, compress, delete).
6. Content:
   - Grid: 2 columns, 12 px gap, tile 1:1, icon 30, name 2 lines, size 10.
   - List: rows 64 px, icon 28, name 14, `size • modified` 10.5, chevron.
   - Folder rows first, then files, alphabetical.
7. Batch action bar floats above the dock: dark ink pill with icon actions and a rose delete.
8. File properties bottom sheet: icon + name, rows for Type, Location, Size, Permissions, Owner, Group, Modified, Accessed; actions Download (files only) and Close.
9. File editor: full-screen monospace editor with save, line numbers optional, unsaved-changes confirm.

**Empty states:** folder empty ("Folder ini kosong."), search empty ("Tidak ada file yang cocok."), trash empty ("Sampah kosong.").

### 6.8 AI — agent chooser

**Purpose:** choose OpenCode or Hermes without hiding the choice forever.
**Layout:** bottom sheet, radius 28.

1. Drag handle.
2. Title "Mau pakai agen apa?" 20/700.
3. Subtitle "Keduanya berjalan di VPS kamu." 11.5.
4. Two selectable cards, stacked:
   - **OpenCode** — `auto_awesome`, "Chat di dalam tab AI. Streaming, lampiran, usulan perintah."
   - **Hermes** — `smart_toy`, "Agen NousResearch. Streaming, resume sesi, mode YOLO opsional."
   - Each: 44 px icon badge, title 16.5/700, description 2 lines, trailing radio/check.
   - Installed state pill: "Terpasang" / "Belum terpasang".
5. Switch row: "Ingat pilihan saya" with helper "Bisa diubah di Setelan → AI Agents."
6. Primary filled button "Lanjut".
7. Text button "Buka Setelan AI Agents" when the selected agent is missing.

### 6.9 AI chat (OpenCode)

**Purpose:** ask, approve, execute, and keep the result.
**Layout:**

1. App bar "AI Assistant"; actions: switch agent, new chat, history, export, output folder, outputs badge.
2. Model banner: model name, health dot, effort chip, copilot toggle.
3. Optional health banner if the agent is unhealthy.
4. Attachment chip when a file is attached.
5. Message list:
   - User bubble: `neoYellow`, right-aligned, radius 18 with 4 px bottom-right, max width 82%.
   - Assistant bubble: `neoPink` (light) / `surfaceAlt` (dark), left-aligned, radius 18 with 4 px bottom-left, max width 88%.
   - Timestamp 10 px below each bubble; model name on assistant messages.
   - Streaming indicator: three dots or a thin animated cursor at the end.
   - Phase status row: "Berpikir • 4s" with a "Lihat log proses" text button.
6. **Command proposal card** inside assistant message:
   - Risk pill: Aman (pine) / Perlu perhatian (accent) / Berisiko (rose).
   - `ConsoleCard` with the command.
   - Buttons: "Salin", "Jalankan" (filled; danger if high risk).
   - High risk adds a confirmation dialog naming the command.
7. Output file card: file icon, name, size, "Unduh" / "Buka".
8. Quick prompts (only before the first user message): 3–4 chips, e.g. "Cek kesehatan server", "Kenapa Nginx error?", "Bersihkan disk".
9. Composer: `SoftCard` row with attach icon, 1–3 line text field, send/stop button. Disabled while busy.
10. Empty/welcome state: small cat, "Tanya apa saja soal server ini.", model hint.

**Do not:** render raw JSONL. Parse streaming into readable text.

### 6.10 Hermes chat

**Purpose:** same chat contract, different agent.
**Layout:**

1. App bar "Hermes" + switch agent + new chat + history.
2. Status banner: "Hermes siap • model X" or "Hermes belum terpasang" with "Pasang" action.
3. Session pill: "Sesi dilanjutkan" or "Sesi baru", with reset action.
4. Messages and composer identical to OpenCode.
5. YOLO toggle in the overflow menu only; enabling shows a rose confirmation: "Mode YOLO menjalankan perintah tanpa konfirmasi."
6. Stop button while streaming; stopping shows "Menghentikan…".

### 6.11 Hermes settings

**Purpose:** install, configure, and diagnose Hermes.
**Layout:**

1. App bar "Hermes Agent".
2. Status card: installed/missing, version, binary path, provider, model.
3. Primary action: "Pasang Hermes" (filled) or "Jalankan doctor" (tonal).
4. Config card:
   - Provider (Nous / OpenAI-compatible / custom)
   - Model
   - API key (obscured, helper "Disimpan di ~/.hermes/.env, permission 600.")
   - Base URL (only for custom)
5. Save button.
6. Doctor output in `ConsoleCard` with copy.
7. Danger zone: "Hapus konfigurasi Hermes" (outlined rose), confirmation.

### 6.12 Settings

**Purpose:** configure the app, server, security, AI, and data.
**Layout:**

1. App bar "Pengaturan".
2. Search field "Cari setelan…" pinned at top.
3. **Server hero card:** server icon, name, `user@host:port`, group chip, connection dot, "Ganti server" text button. Warm gradient tint, not full brand gradient.
4. Grouped lists, each with a SectionHeader:
   - **Server** — Setelan server ini, Catatan konteks AI, Deteksi ulang, Pusat Operasi, Putuskan & ganti server.
   - **Tampilan** — Tema warna, Warna aksen, Pasangan font, Mode gelap (switch), Warna dinamis (switch), Bahasa.
   - **Keamanan** — Kunci aplikasi (PIN), SSH Key, Pasang ke VPS, Salin public key, Ganti password SSH.
   - **Panel Control** — Izin aplikasi, Peran root, Peran sudo, SSH key, Batas PIN, Batas impor, Audit log, Cek update.
   - **AI Agents** — OpenCode (install/status), Hermes (install/status), Tanya tiap kali (switch).
   - **Data & notifikasi** — Widget, Riwayat notifikasi, Push alert, Kanal alert, Folder output AI, Jadwal backup, Ekspor, Impor.
   - **Pemeliharaan** — Update sistem, Cek update, Diagnostik.
   - **Tentang** — Tentang & donasi, versi `1.13.0+34`, build.
5. Entries: 16.5? No — title 14.5/600, subtitle 11.5, trailing chevron/switch/value.
6. Footer: "ServerSaku 1.13.0+34" 10.5, centered, 40% opacity.
7. Search filters entries live; no match shows "Tidak ada setelan yang cocok."

**Rule:** destructive server actions (disconnect, remove profile) are rose text and always confirmed.

### 6.13 Ops hub

**Purpose:** the toolbox.
**Layout:**

1. App bar "Pusat Operasi" + refresh.
2. PageHeader: eyebrow `ssh • host`, title "Pusat Operasi", subtitle "Semua alat operasional di satu tempat.", icon `monitor_heart`, accent sky.
3. Summary card: 4 equal `MiniStat`s (CPU, RAM, Disk, Uptime).
4. Section **Pantau** — 2-column grid:
   - Logs (`receipt_long`, sky) badge "LIVE"
   - Docker (`inventory_2`, pine) badge "3 container" or "Tidak tersedia"
   - Processes (`memory`, accent)
   - VPS Doctor (`health_and_safety`, pine) badge "1 tombol"
   - Audit log (`history`, textSoft)
5. Section **Rawat**:
   - App Store (`storefront`, mint)
   - Database (`storage`, sky)
   - Nginx sites (`router`, accent)
   - WordPress Toolkit (`public`, pine)
   - Cron (`schedule`, lavender)
6. Section **Amankan**:
   - Security / Firewall (`shield`, rose)
   - SSL monitor (`verified_user`, pine)
   - SSL automation (`lock`, mint)
7. Section **Otomatiskan**:
   - Backup Center (`backup`, pine)
   - Push alerts (`notifications_active`, accent)
   - Transfers (`swap_vert`, sky)
8. Each tile: 42 px icon badge, title 14.5/700, subtitle 10.5 (2 lines), optional badge, chevron. Height 96, radius 20.

### 6.14 App Store

**Purpose:** install and update 33 server packages.
**Layout:**

1. App bar "App Store"; update-all icon with count badge; overflow (refresh, refresh repo).
2. PageHeader: eyebrow `apt • dnf`, title "App Store", subtitle "33 paket server, 9 kategori.", icon `storefront`, accent mint.
3. Search field "Cari aplikasi…".
4. Category pills (horizontal scroll): Semua, Web, Database, Runtime, DevOps, Keamanan, Monitoring, Backup, Jaringan, Utilitas.
5. View pills: Semua / Terpasang (n) / Ada update (n).
6. Info banner: "Beberapa paket memerlukan sudo. Aplikasi akan meminta konfirmasi."
7. Count line "33 aplikasi".
8. App cards:
   - Installed: app icon, name, category, version, service pill; primary `Kelola` (tonal), overflow (Update, Copot, Copot + hapus konfigurasi, Dokumentasi).
   - Not installed: primary `Pasang` (filled), secondary `Detail`.
   - Update available: accent `Update` badge on the icon + `Update` primary.
   - Busy: card shows a progress line and disabled actions.
   - Unavailable on this distro: muted card, "Tidak tersedia untuk apt/dnf", disabled button.
9. Details bottom sheet: description, package names, installed version, service status, docs link, post-install note, copy package name.
10. Install log sheet: dark console streaming `apt`/`dnf` output, close disabled while running, cancel at the top.
11. Empty search: `storefront` badge, "Tidak ada aplikasi yang cocok."

**Conflict handling:** installing Nginx when Apache is present opens a dialog listing the conflict; do not silently remove.

### 6.15 App Control Center ("Kelola")

**Purpose:** operate one installed app.
**Layout:**

1. App bar: app name; docs icon; refresh.
2. PageHeader: eyebrow category, title app name, subtitle one-line description, 48 px icon badge in the app accent.
3. **Status card:** large status pill, version, package, config path with copy, installed/missing state.
4. Primary actions:
   - "Buka Web UI" (filled) when the app exposes a local web panel; opens an SSH tunnel, not a public port.
   - "Buka Database" / "Buka SSL" / "Buka Backup" (outlined) for MariaDB, PostgreSQL, Certbot, restic, rclone.
5. **Service panel:** unit name, PID, memory, uptime, start/stop/restart/reload/autostart buttons, "Lihat log".
6. SectionHeader **Aksi cepat** + list of app-specific actions with icon, title, optional description, play icon. Dangerous actions use rose.
7. SectionHeader **Info runtime** + `ConsoleCard` (version, paths, config test output).
8. SectionHeader **Port & listener** + `ConsoleCard` one line per port.
9. SectionHeader **Log** + `journalctl -u <unit>` line + refresh; `ConsoleCard` with last N lines; "Buka di Logs" text button.
10. SectionHeader **Preset Terminal** + list rows with mono command preview and chevron; tap opens Terminal pre-filled.
11. Danger zone: "Copot aplikasi" and "Copot + hapus konfigurasi" (rose outline), each with a confirm dialog.

**Rule:** never expose a local web UI by opening a firewall port. Always label it "via tunnel SSH".

### 6.16 Backup Center

**Purpose:** configure and trust encrypted backups.
**Layout:**

1. App bar "Backup Center" + refresh.
2. PageHeader: eyebrow "restic • rclone", title "Backup Center", subtitle "Backup terenkripsi, snapshot, dan restore.", icon `backup`, accent pine.
3. Status card: restic version chip, rclone chip, last backup time, repo size, snapshot count.
4. Missing dependency banner with install action when restic/rclone is absent.
5. Config card:
   - Repositori restic (`/var/backups/saku` or `rclone:backup/saku`)
   - Path yang dibackup (`/var/www /etc/nginx /home`)
   - Password repositori (obscured; helper "Disimpan di Keystore + /etc/serversaku/restic.env (600).")
   - Remote rclone (`remote:folder`)
   - Jam / Menit schedule fields
   - Switch "Aktifkan jadwal" + helper "Cron harian 02:00 di /etc/cron.d/serversaku-backup."
   - "Simpan konfigurasi" filled.
6. Action bar (wrapped): "Inisialisasi repo" outlined, "Backup sekarang" filled, "Salin ke rclone" outlined, "Bersihkan snapshot lama" outlined rose.
7. SectionHeader "Snapshot" + count; snapshot rows: short ID, time, paths, size; trailing "Restore".
8. Restore sheet: target folder field, warning that files will be overwritten, confirm.
9. SectionHeader "Log backup" + `ConsoleCard`.

### 6.17 SSL Automation

**Purpose:** issue and renew Let's Encrypt certificates.
**Layout:**

1. App bar "SSL Otomatis" + refresh.
2. PageHeader: eyebrow "certbot", title "SSL Otomatis", subtitle "Terbitkan dan perpanjang sertifikat untuk domain Nginx.", icon `lock`, accent pine.
3. Certbot missing banner + install action.
4. Timer card: timer icon badge, "Perpanjangan otomatis aktif / nonaktif", email field, "Uji renew" outlined + "Renew sekarang" tonal.
5. SectionHeader "Domain" + count.
6. Domain rows: domain name, "HTTPS aktif • berlaku sampai 12 Feb 2027" or "Belum ada sertifikat", trailing "Terbitkan" / "Perpanjang".
7. Issue sheet: email, redirect HTTPS switch, confirm; progress in `ConsoleCard`.
8. SectionHeader "Log" + `ConsoleCard`.

### 6.18 Push alerts

**Purpose:** send server alerts to an external channel.
**Layout:**

1. App bar "Push Alert" + test-send icon.
2. PageHeader: eyebrow "ntfy • telegram • webhook", title "Push Alert", subtitle "Kirim alert server ke kanal favoritmu.", icon `notifications_active`, accent accent.
3. Enable card: switch "Aktifkan push alert" with helper "Token disimpan di Android Keystore."
4. Channel selector. Current UI uses a dropdown; the redesign may use a 3-way segmented control (ntfy / Telegram / Webhook) for faster switching.
5. Config card per channel:
   - ntfy: topic or full URL.
   - Telegram: bot token (obscured) + chat ID.
   - Webhook: URL.
6. Buttons: "Simpan" filled + "Kirim pesan uji" outlined.
7. Info banner: "Token dan URL rahasia disimpan di Android Keystore; hanya dipakai saat mengirim alert."
8. Test result snackbar: "Pesan uji terkirim." or a rose failure message with the HTTP status.

**Note:** event selection (CPU, disk, memory, service down, SSL expiry) lives in **Monitoring**, not on this screen. Do not duplicate it here.

### 6.19 Logs

1. App bar "Log" + unit selector + live toggle + pause + copy + share.
2. Filter row: source (journalctl / file / container), unit dropdown, severity chips, search.
3. `ConsoleCard` full-height log stream, monospace 11, line numbers optional, severity color accents on the left edge.
4. Live mode: pulsing dot + "LIVE", auto-scroll toggle, "Pause" button.
5. Empty: "Pilih unit lalu mulai streaming."
6. Never wrap long lines; horizontal scroll.

### 6.20 Docker

1. App bar "Docker" + refresh.
2. PageHeader `docker` + subtitle.
3. Overview strip: containers running / stopped / images / volumes.
4. Filter pills: Semua / Running / Stopped.
5. Container cards: name, image, state pill, ports, uptime, CPU/RAM mini stats; actions start/stop/restart/logs/exec/remove.
6. Images section: name, tag, size, remove.
7. Compose section: project name, services count, "Edit compose" (code editor), up/down.
8. Missing Docker: empty state with "Docker belum terpasang" + "Pasang dari App Store".
9. Remove confirm requires typing the container name.

### 6.21 Processes

1. App bar "Proses" + auto-refresh switch + refresh.
2. Summary: total processes, load average, top CPU, top memory.
3. Sort chips: CPU / RAM / PID / Name.
4. Process rows: PID mono, name, command (1 line mono, ellipsis), CPU%, RAM%, user; tap opens a detail sheet with full command and kill actions.
5. Kill confirm: "Hentikan proses?" + name + PID; force kill is rose and behind a second confirm.

### 6.22 Security / Firewall

1. App bar "Keamanan".
2. PageHeader "Keamanan" + subtitle "Firewall, SSH guard, dan rekomendasi."
3. Backend status card: UFW / firewalld / not installed; active/inactive pill; enable/disable.
4. SSH guard banner: warn if port 22 is not allowed.
5. Safe presets: SSH only / Web server / Web + SMTP, each a card with the ports listed; apply opens a confirm.
6. Rules list: action (allow/deny), port, source, protocol; delete action.
7. Add rule card: action segmented, port field, source field, protocol, "Tambah aturan".
8. Recommendations section: check rows with status icons and "Perbaiki" when applicable.
9. Danger zone: "Reset firewall" rose, requires typing `RESET`.

### 6.23 Database

1. App bar "Database" + refresh + engine chip (MySQL/MariaDB/PostgreSQL).
2. Overview: engine version, databases count, users count, size.
3. SectionHeader "Database" + rows: name, size, tables, collation; actions export, import, drop.
4. SectionHeader "Users" + rows: user, host, privileges; actions create, edit, drop.
5. SQL editor route: monospace editor, run, result table, history, export CSV; destructive query warning (UPDATE/DELETE/DROP).
6. Drop confirm requires typing the database name.

### 6.24 Cron

1. App bar "Cron" + add.
2. PageHeader "Jadwal" + subtitle "Cron job di server ini."
3. Rows: schedule mono, command mono, user, enabled switch; tap opens editor.
4. Editor: 5-field schedule builder with presets (every 5 min, hourly, daily 02:00, weekly), command field, validate, save.
5. Invalid expression inline error; never save silently.

### 6.25 Nginx Sites

1. App bar "Nginx" + add + test config.
2. PageHeader "Situs Nginx".
3. Rows: domain, root path, SSL lock icon, enabled switch; tap opens detail.
4. Detail: config path, server blocks, listen ports, proxy target, cert expiry, actions edit/test/reload/disable.
5. "Test konfigurasi" shows `nginx -t` output in `ConsoleCard`; reload only enabled after a passing test.

### 6.26 WordPress Toolkit

1. App bar "WordPress" + refresh.
2. PageHeader "WordPress Toolkit".
3. Site rows: site name, URL, WP version, plugin/theme update badges, SSL status.
4. Site detail: core version, update core, plugin list with update actions, theme list, security checks, DB size, cache flush.
5. Create site: domain, path, DB name, admin user, admin email; confirmation and generated credentials with copy.
6. Bulk update: select sites, confirm, progress console.

### 6.27 Monitoring (background alerts)

**Purpose:** configure Android background monitoring and alert thresholds. This is a settings screen, not a chart screen.
**Layout:**

1. App bar "Monitoring latar belakang".
2. Status card: 48 px monitor icon badge, "Monitoring aktif / nonaktif", explanation that alerts are checked every N minutes while the foreground service runs, trailing switch.
3. SectionHeader "Interval pemeriksaan" + subtitle about battery cost.
4. Wrapped `FilterPill` row: 1 m / 2 m / 5 m / 10 m / 15 m / 30 m / 60 m. Active pill accent.
5. SectionHeader "Ambang alert" + subtitle.
6. Threshold card with three slider rows: CPU (tangerine), Disk (lavender), Memori (pine). Each row shows label, current %, and a slider; value updates live.
7. Alerts card: "Alert sertifikat SSL" switch, "Layanan berhenti" switch, "Jam tenang" row with time range and chevron to Notification settings.
8. Filled button "Kirim notifikasi uji".
9. Info banner: explains the Android foreground service, that SSH timers keep running in the background, and that reopening the app resumes monitoring if the OS killed it.

**Note:** historical health charts belong to **Servers**, not this screen. Do not add charts here.


### 6.28 Servers

1. App bar "Semua Server" + add.
2. Aggregate cards: total servers, online, offline (three compact stat cards).
3. Health chart card: "Kesehatan server" line chart of recent probes, pine stroke on a soft cream grid; empty hint "Belum cukup data. Buka dashboard beberapa kali untuk membentuk grafik."
4. Server cards: name, host, group, connection dot, CPU/RAM/disk mini meters, last seen, "Buka" action.
5. Tap switches the active server and returns to Dashboard.
6. Remove profile: rose overflow + confirm.

### 6.29 Terminal

1. Full-screen console: `#171717` (dark) even in light theme, `#F7ECDA` text, mono 12.
2. Top bar: server chip, session name, connection dot, close.
3. Output area with selectable text, copy, clear.
4. Extra keys row above the keyboard: Esc, Tab, Ctrl, Alt, arrows, `|`, `~`, `/`, `-`.
5. Command input line with `$` prompt and send.
6. tmux session picker sheet; font-size slider in a settings sheet.
7. Disconnected banner: "Koneksi terputus" + reconnect.

### 6.30 Transfers

1. App bar "Transfer" + clear completed.
2. Active section: file name, direction icon, progress bar, speed, ETA, pause/cancel.
3. Completed section: name, size, time, open folder.
4. Failed section: rose, error, retry.
5. Empty: "Belum ada transfer."

### 6.31 Audit log

1. App bar "Audit" + filter + export.
2. Filter pills: Semua / Aman / Perlu perhatian / Berisiko.
3. Rows: action title, timestamp, server, risk pill, expandable details in `ConsoleCard`.
4. Search by action or server.

### 6.32 Theme picker / Theme preview

1. Bottom sheet "Tema warna" + subtitle.
2. 2-column grid of 12 preset tiles: gradient swatch, name, selected check.
3. Tap opens Theme Preview: full mock dashboard in that preset, light/dark toggle, "Pakai tema ini" filled.
4. Accent picker sheet: 12 circular color dots in a 6-column grid, selected ring, "Pakai warna ini".

### 6.33 Widget settings

1. App bar "Widget".
2. Live widget preview (rounded card) with server name, CPU/RAM/disk meters, last update.
3. Server selector, refresh interval (15/30/60 min), theme (light/dark/system), "Tambahkan ke layar utama".
4. Helper: "Widget diperbarui di latar belakang."

### 6.34 Diagnostics

1. App bar "Diagnostik".
2. Status rows: SSH latency, DNS, OpenCode, Hermes, disk space, Keystore, notification permission.
3. Each row: icon, label, value, status pill.
4. "Jalankan ulang" button.
5. Redacted log preview in `ConsoleCard` + "Salin log".
6. Privacy note: passwords, tokens, and keys are redacted.

### 6.35 Notifications settings / history

1. Settings: channels (local, push), quiet hours, event toggles, test notification.
2. History: grouped by day, rows with severity icon, title, body, time, server; tap opens detail; clear all with confirm.

### 6.36 About

1. App icon 72, name 27/800, version 11.5.
2. Short manifesto 2 lines.
3. Links: GitHub, changelog, privacy, licenses.
4. Donation card with QRIS / coffee link.
5. Credits: fonts, mascot, open-source packages.
6. "Cek update" tonal button.

---

## 7. Cross-cutting states

### 7.1 Loading

- First load with known layout: skeleton cards.
- Action in progress: inline spinner in the button + disable the row.
- Long stream (install, backup, SSL): bottom sheet with `ConsoleCard`, progress line, cancel if safe.
- Never block the whole screen for a single card refresh.

### 7.2 Empty

- One icon, one title, one sentence, one action.
- Examples:
  - Services: "Belum ada layanan." / "Tambahkan layanan di Setelan atau deteksi ulang server." / "Deteksi ulang".
  - Web Apps: "Belum ada web app terdeteksi." / "Pastikan Nginx/Apache berjalan, lalu pindai ulang." / "Pindai ulang".
  - Files: "Folder ini kosong." / "Unggah file dari HP untuk mulai." / "Unggah".
  - App Store search: "Tidak ada aplikasi yang cocok." / "Coba kata kunci lain atau ubah kategori."
  - Backup: "Belum ada snapshot." / "Jalankan backup pertama setelah repo diinisialisasi." / "Backup sekarang".

### 7.3 Error

- Inline banner at the top of the affected section, not a full-screen error.
- Message: what failed + next step.
- Actions: "Coba lagi", "Periksa koneksi", "Buka diagnostik".
- If SSH is disconnected, show a persistent top banner on every connected screen: rose tint, "Koneksi terputus", "Sambung ulang" text button. Do not repeatedly toast.

### 7.4 Success

- Floating snackbar, ink background, cream text, 16 radius.
- One line, max 2 lines. No confetti.
- Destructive success: "Aplikasi dicopot." + optional "Urungkan" only when the operation is reversible. Purge is never undoable.

### 7.5 Permission / sudo

- Before an operation that needs sudo, show a banner or a dialog explaining why.
- Never ask for the password twice in a row; reuse the session where safe.
- If sudo fails: "Izin ditolak. Pastikan user punya sudo." + "Buka Setelan → Panel Control".

### 7.6 Unsaved changes

- Editor screens intercept back with a dialog: "Simpan perubahan?" / "Buang" / "Batal".
- Never auto-save a command or config silently.

### 7.7 Long-running operations

- Install, update, backup, restore, SSL issue, repo refresh: open a log sheet immediately.
- Show a progress line and the current step in human language ("Mengunduh paket…", "Menulis snapshot…").
- Keep the sheet open when the user navigates away? No — keep the operation running, show a badge on the parent card, and let the user reopen the log.

### 7.8 Connection loss

- Persistent banner, disabled action buttons that require SSH, "Sambung ulang" action.
- Cached data remains visible with a "Data terakhir" timestamp.
- Do not clear the screen.

---

## 8. Accessibility

- Minimum touch target 44 × 44; icon buttons 40 visual but 44 hit area.
- Body text minimum 11.5 px; important values 13.5+.
- Contrast: primary text `#26221F` on `#F7ECDA` passes AA; `textSoft` only for metadata, not body.
- Never rely on color alone: status = dot + label; risk = icon + label + color.
- Support system text scaling up to 1.3×. Cards grow vertically; do not clip labels.
- All icon-only buttons have tooltips/semantics.
- Dock tabs have selected semantics and labels.
- Reduce motion: when the OS requests it, disable shimmer and page slide, keep opacity changes.
- Screen reader order follows visual order: header → status → primary action → details.
- Destructive dialogs must read the object name first.

---

## 9. Responsive behavior

- Design target: 360–430 px wide Android phones, 390 × 844 reference.
- Horizontal padding: 20 px at 360+, 24 px at 430+.
- Metric grid: always 2 columns; do not switch to 4 on phones.
- Ops tool grid: 2 columns; 1 column below 340 px.
- Action rows: wrap, never horizontal-scroll buttons.
- Dock: 5 equal tabs + fixed 42 px settings button; labels scale down with `FittedBox`, never truncate with ellipsis.
- Landscape: dock remains bottom; content max width 560 and centered; two-column forms allowed.
- Tablets: max content width 720, centered; keep card rhythm, do not stretch cards edge-to-edge.
- Keyboard: hide dock, keep composer/save button visible above the IME.

---

## 10. Stitch prompt library

Copy each block into Stitch as a single prompt. Keep the master prompt active for every generation. Replace `[SCREEN]` only when using the reusable template.

### 10.1 Prompt A — Master System

```text
Design a mobile Android app called ServerSaku, a warm, friendly control room for managing a Linux VPS over SSH. The visual style is "Warm Ops Studio": calm, competent, soft, and premium — not a generic dark admin dashboard.

FRAME
- Mobile portrait, 390 x 844.
- Single app screen, no browser chrome, no device frame, no status bar labels.
- Light theme by default.

COLORS
- Canvas: warm cream #F7ECDA.
- Card surface: white #FFFFFF.
- Secondary surface: #FDF7EC.
- Border: 1px solid #E4D7C2.
- Primary text: warm ink #26221F.
- Secondary text: #6B6158.
- Primary accent: tangerine #F08A3C; deep accent #C96A1E.
- Success: pine #2F6153. Danger: rose #C75D5D. Info: sky #5BA8E8.
- Brand gradient only for one hero per screen: 135deg, #F7A34C to #C96A1E to #9E4A13.
- Console surface for logs and commands: #171513 with cream #F7ECDA text.

TYPOGRAPHY
- Display and headings: Baloo 2, rounded and friendly, weights 700-800.
- Body and UI: Plus Jakarta Sans, weights 400-700.
- Technical text: monospace.
- Page title 27px extra bold. Section title 20px bold. Body 13.5px. Metadata 11.5px. Eyebrow 10px uppercase with letter spacing.

SHAPE AND DEPTH
- Cards: 20px radius, 18px padding, 1px warm border, soft shadow 0 10 24 rgba(138,106,69,0.12).
- Hero card: 24px radius, brand gradient, white text, subtle 26px grid texture at 13% white, small cat mascot at 24% opacity bottom right.
- Inputs and buttons: 16px radius. Bottom sheets: 28px top radius. Status pills: fully rounded.
- Spacing on a 4px grid. Screen padding 20px. Card gaps 12px. Section gaps 22px.

COMPONENTS
- Floating bottom dock: white, 28px radius, 1px border, soft shadow, 5 icon+label tabs (Dashboard, Layanan, Web, File, AI) plus a 42px rounded Settings button. Active tab has the brand gradient, white icon and label; inactive tabs are muted.
- Page header: optional 48px gradient icon badge, 10px uppercase eyebrow, 27px title, 11.5px subtitle.
- Section header: 20px title, optional 11.5px subtitle, optional "Lihat semua" text action.
- Soft card: white, 20px radius, thin border, soft shadow.
- Metric card: icon, small label, large 27px value, small detail, thin rounded meter bar.
- Status pill: 6px dot plus 10.5px bold label, tinted background.
- Filter pill: 32px tall, fully rounded, accent fill when selected.
- Tool tile: 42px tinted icon badge, title, two-line subtitle, chevron.
- Console card: near-black rounded panel, monospace cream text, small uppercase label and copy icon.
- Empty state: tinted 62px icon badge, title, one sentence, one action.
- Primary button: 48px tall, 16px radius, tangerine fill, white bold label. Secondary: outlined warm border. Destructive: rose.

RULES
- One hero moment per screen. No gradients on ordinary cards.
- Status before decoration: health and state must be readable in one second.
- Cards are containers, not decoration. Do not nest cards.
- Technical data always uses the dark console surface with monospace type.
- Destructive actions are separated into a danger zone and use rose.
- Use rounded Material icons, 20-24px, filled for active states.
- Subtle motion only; static mockup should feel calm.
- No emoji in the UI. One small cat mascot maximum, only on onboarding, dashboard hero, or empty states.
- All labels in Indonesian, sentence case.
```

### 10.2 Prompt B — Dashboard

```text
Using the ServerSaku master system, design the Dashboard screen for a connected VPS.

VERTICAL ORDER
1. Greeting row: round server avatar, "Halo, root" in 16.5px bold, below it a small pine dot and "43.156.151.234 • terhubung" in 11.5px muted; a moon icon button on the right.
2. Hero gradient card, 24px radius, white text: a small translucent "TERHUBUNG" pill with a dot, a server icon on the right; hostname "vps-saku" in 28px extra bold; "43.156.151.234 • Ubuntu 24.04" in 13px white 85%; a faint grid texture and a small cat mascot at 24% opacity bottom right.
3. Section header "Kesehatan server" with subtitle "Snapshot terakhir" and a refresh icon.
4. 2x2 metric grid, 12px gaps: CPU 18% (tangerine icon and meter), Memori 42% (pine), Penyimpanan 61% (lavender), Uptime "12 hari" (deep orange, no meter). Each card has icon, small label, large value, small detail, thin meter.
5. Section header "Aksi cepat".
6. Two quick action tiles side by side: "Terminal" with a terminal icon, and "Reboot" with a restart icon in rose. White cards, icon above label.
7. Full-width card "Backup database" with pine backup icon, subtitle "Jalankan skrip backup", chevron.
8. Full-width card "Pusat Operasi" with sky monitor icon, subtitle "Log • Docker • Proses • Keamanan", small badge "log • docker • ps", chevron.
9. Full-width card "Semua server" with tangerine server icon, subtitle "Lihat kesehatan tiap VPS", chevron.
10. Section header "Layanan" with subtitle "4 layanan teratas".
11. One white panel with 4 service rows: icon, service name, unit and description in muted 11.5px, and a status pill on the right (online pine, offline rose). Thin dividers.

The screen should feel warm, breathable, and operationally clear. The gradient hero is the only colorful surface. Everything below is white cards on cream.
```

### 10.3 Prompt C — Connect / Login

```text
Using the ServerSaku master system, design the SSH connect screen.

VERTICAL ORDER
1. Brand row at top: a 52px tangerine rounded square with a white server icon, and "ServerSaku" in 20px bold.
2. Large friendly headline "VPS di saku kamu." in 34px extra bold, two lines max, with a small cat mascot illustration on the right.
3. Subtitle "Kelola server lewat SSH, langsung dari HP." in 13.5px muted.
4. Section header "Server tersimpan" with subtitle "Pilih untuk mengisi form."
5. Two saved server cards: server icon, name, user@host:port, group chip; the selected card has a soft yellow tint; a small overflow menu on the right.
6. A form card with labeled fields: Nama server, Host / IP, Port, Username, Password with show/hide, Grup. A switch row "Pakai SSH key" with helper text. A small text button "Buat kunci".
7. Full-width primary tangerine button "Hubungkan".
8. Small helper text under the button: "Host key akan diverifikasi saat koneksi pertama."

Warm cream background, white cards, one accent button. No gradient hero. The cat mascot is small and friendly, not childish.
```

### 10.4 Prompt D — Services

```text
Using the ServerSaku master system, design the Services screen.

VERTICAL ORDER
1. App bar with title "Layanan" and a refresh icon.
2. Page header: 10px uppercase eyebrow "SYSTEMD", 27px title "Layanan", subtitle "Kontrol service di server ini.", 48px tangerine gradient icon badge with a tune icon.
3. A compact summary card with three inline mini stats: "Aktif 4" in pine, "Berhenti 1" in rose, "Total 5" in neutral.
4. Search field "Cari layanan…".
5. Horizontal filter pills: Semua (selected, tangerine), Aktif, Berhenti.
6. Service cards, 12px gaps. Each card: a 4px status rail on the left edge (pine or rose), a 40px tinted icon avatar, service name in 16.5px bold, "nginx.service • High performance web server" in 11.5px muted, and a status pill on the right. Below, a wrapped row of four compact outlined buttons: Start, Stop, Restart, Log.
7. One card is busy: its Restart button shows a small spinner and all buttons are disabled.
8. Pull-to-refresh is implied; no extra footer.

The screen must feel like a calm control panel: clear status rails, consistent card anatomy, no gradients except the header badge.
```

### 10.5 Prompt E — Web Apps

```text
Using the ServerSaku master system, design the Web Apps screen.

VERTICAL ORDER
1. App bar "Web Apps" with refresh.
2. Page header: eyebrow "NGINX • APACHE • CADDY", title "Web Apps", subtitle "Situs dan panel yang terdeteksi di server ini.", sky-blue gradient icon badge with a globe icon.
3. A live status row: a pulsing pine dot, "Realtime • otomatis tiap 15 dtk" in 11.5px, a count pill "6 web app", and a refresh icon.
4. Web app cards, one per row, 12px gaps. Each: 52px rounded tinted icon, name 16.5px bold, detection source 11.5px muted ("Nginx", "Cloudflare Tunnel", "Port lokal • tunnel SSH"), a bold tangerine URL or tunnel line, and a right chevron.
5. One card is a tunneled app: show a small "TUNNEL" pill next to the source.

Warm cream background, white cards, sky and tangerine accents. No gradient hero. The live row should feel alive but subtle.
```

### 10.6 Prompt F — Files

```text
Using the ServerSaku master system, design the remote file manager screen.

VERTICAL ORDER
1. App bar "File Server" with icons: search, grid/list toggle, add, transfers, select, refresh. Keep them 40px, muted.
2. A path bar: up arrow and a rounded white field showing "/var/www/html" with a folder icon.
3. A thin trash-mode banner in rose tint: "Item di sampah bisa dipulihkan atau dihapus permanen."
4. A section header "Isi folder" with a count "12 item" and a "Pilih" text action.
5. File list rows, 64px tall, white panel with thin dividers: 28px folder/file icon, name 14px semibold, "2.4 MB • 8 Des 14:02" in 10.5px muted, chevron. Folders first.
6. A bottom batch action bar floating above the dock: a dark warm ink pill with download, move, copy, compress icons and a rose delete icon, plus "3 dipilih".

Alternative view to show: a 2-column grid of file tiles, each with a large icon, 2-line name, and size. Choose the list view as the main mockup.
```

### 10.7 Prompt G — AI chat

```text
Using the ServerSaku master system, design the AI Assistant chat screen for OpenCode.

VERTICAL ORDER
1. App bar "AI Assistant" with icons: switch agent, new chat, history, export, output folder, outputs.
2. A slim model banner: "Model: opencode/gpt-5" with a pine health dot, an "effort medium" chip, and a "Copilot" toggle.
3. Chat area on cream:
   - A user message bubble on the right, warm yellow #FFD84D, 18px radius with a 4px bottom-right corner, max width 82%.
   - An assistant message on the left, soft pink #FF97B8 at 55% opacity, 18px radius with a 4px bottom-left corner, max width 88%.
   - A command proposal card inside the assistant message: a "Perlu perhatian" amber risk pill, a dark console panel with "sudo systemctl restart nginx", and two buttons: outlined "Salin" and filled "Jalankan".
   - A small phase row: "Berpikir • 4s" with a text button "Lihat log proses".
4. Three quick prompt chips above the composer: "Cek kesehatan server", "Kenapa Nginx error?", "Bersihkan disk".
5. Composer: a white rounded card with an attach icon, a one-line text field "Tanya apa saja…", and a tangerine send button.

The chat must feel friendly but trustworthy: risk is visible, commands are monospace, and the primary action is clear. No full-screen gradient.
```

### 10.8 Prompt H — Ops hub

```text
Using the ServerSaku master system, design the Ops hub screen.

VERTICAL ORDER
1. App bar "Pusat Operasi" with refresh.
2. Page header: eyebrow "SSH • 43.156.151.234", title "Pusat Operasi", subtitle "Semua alat operasional di satu tempat.", sky gradient icon badge with a monitor-heart icon.
3. A summary card with four equal mini stats: CPU 18%, RAM 42%, Disk 61%, Uptime 12d. Each has a small tinted icon and bold value.
4. Section "Pantau" with a 2-column grid of tool tiles: Logs (sky, badge LIVE), Docker (pine, badge 3 container), Processes (tangerine), VPS Doctor (pine, badge 1 tombol), Audit log (neutral).
5. Section "Rawat": App Store (mint), Database (sky), Nginx sites (tangerine), WordPress Toolkit (pine), Cron (lavender).
6. Section "Amankan": Security / Firewall (rose), SSL monitor (pine), SSL automation (mint).
7. Section "Otomatiskan": Backup Center (pine), Push alerts (tangerine), Transfers (sky).
8. Each tile: 42px tinted icon badge, title 14.5px bold, two-line 10.5px muted subtitle, optional small pill, chevron. White cards on cream.

The grid must feel organized and scannable, not a flat dump of tools. Section headers separate intent groups clearly.
```

### 10.9 Prompt I — App Store

```text
Using the ServerSaku master system, design the App Store screen.

VERTICAL ORDER
1. App bar "App Store" with an update-all icon with a count badge and an overflow menu.
2. Page header: eyebrow "APT • DNF", title "App Store", subtitle "33 paket server dalam 9 kategori.", mint gradient icon badge with a storefront icon.
3. Search field "Cari aplikasi…".
4. Horizontal category pills: Semua (selected), Web, Database, Runtime, DevOps, Keamanan, Monitoring, Backup, Jaringan, Utilitas.
5. Second row of view pills: Semua, "Terpasang (8)", "Ada update (3)".
6. A soft info banner with a sky info icon: "Beberapa paket memerlukan sudo. Aplikasi akan meminta konfirmasi."
7. Count line "33 aplikasi".
8. App cards, 12px gaps. Each card: 40px tinted app icon, app name 16.5px bold, category 11.5px muted, a status pill or an amber "Update" badge, a 2-line description, a metadata row with installed version, service status, and an "apt" chip. Action row: primary "Kelola" tonal for installed apps, or filled "Pasang" for new apps; an overflow menu with Update, Copot, Copot + hapus konfigurasi, Dokumentasi.
9. One card is shown as "Tidak tersedia untuk dnf" with muted actions.

The screen must handle 33 items without feeling heavy: strong card anatomy, clear installed vs available states, and visible manage actions.
```

### 10.10 Prompt J — App Control Center

```text
Using the ServerSaku master system, design the App Control Center for an installed Nginx app.

VERTICAL ORDER
1. App bar with title "Nginx", a docs icon, and refresh.
2. Page header: eyebrow "WEB", title "Nginx", subtitle "High performance web server and reverse proxy.", tangerine gradient icon badge.
3. Status card: large pine "Aktif" pill, version "1.24.0", package "nginx", config path "/etc/nginx/nginx.conf" with a copy icon.
4. Primary actions: a full-width filled "Buka Web UI" button (opens via SSH tunnel), and a wrapped row with "Buka Database", "Buka SSL", "Buka Backup" outlined buttons where relevant. For this Nginx mockup, show "Uji konfigurasi" as the secondary action.
5. Service panel: unit "nginx.service", PID, memory, uptime, and a wrapped row of Start / Stop / Restart / Reload / Autostart buttons.
6. Section "Aksi cepat": a white list with rows for "Tes konfigurasi Nginx", "Analitik trafik", "Lihat port 80/443", each with a tinted icon, title, optional description, and a play icon.
7. Section "Info runtime": dark console card with version, paths, and config test output; copy icon.
8. Section "Port & listener": dark console card with one line per port.
9. Section "Log": subtitle "journalctl -u nginx", refresh action, dark console card with the last lines.
10. Section "Preset Terminal": rows with a mono command preview and chevron.
11. Danger zone at the bottom: "Copot aplikasi" and "Copot + hapus konfigurasi" in rose outline, clearly separated.

This screen is the deepest operational view in the app. It must feel powerful but safe: status first, actions second, raw data third, danger last.
```

### 10.11 Prompt K — Backup Center

```text
Using the ServerSaku master system, design the Backup Center screen.

VERTICAL ORDER
1. App bar "Backup Center" with refresh.
2. Page header: eyebrow "RESTIC • RCLONE", title "Backup Center", subtitle "Backup terenkripsi, snapshot, dan restore.", pine gradient icon badge with a backup icon.
3. Status card: restic version chip, rclone chip, last backup "Hari ini 02:00", repo size "1.8 GB", snapshot count "14".
4. Config card with labeled fields: Repositori restic, Path yang dibackup, Password repositori (obscured, helper text about Keystore and 600 permissions), Remote rclone, Jam and Menit in one row, a switch "Aktifkan jadwal" with helper text, and a filled "Simpan konfigurasi" button.
5. Action row, wrapped: outlined "Inisialisasi repo", filled "Backup sekarang", outlined "Salin ke rclone", outlined rose "Bersihkan snapshot lama".
6. Section "Snapshot" with count 14. Rows: short snapshot ID in mono, date and time, paths, size, and a "Restore" text button.
7. Section "Log backup" with a dark console card.

Warm cream, white cards, pine accents. The screen should communicate trust and safety, not urgency.
```

### 10.12 Prompt L — Settings

```text
Using the ServerSaku master system, design the Settings screen.

VERTICAL ORDER
1. App bar "Pengaturan".
2. Search field "Cari setelan…".
3. A server identity card with a warm cream-to-white tint: 44px tangerine server icon, server name "VPS Saku" 16.5px bold, "root@43.156.151.234:22" 11.5px muted, a group chip "Umum", a pine connection dot, and a "Ganti server" text button.
4. Grouped setting lists with 20px section titles:
   - Server: Setelan server ini, Catatan konteks AI, Deteksi ulang, Pusat Operasi, Putuskan & ganti server.
   - Tampilan: Tema warna (value "Saku · oranye hangat"), Warna aksen, Pasangan font (value "Baloo 2 · Plus Jakarta Sans"), Mode gelap switch, Warna dinamis switch, Bahasa.
   - Keamanan: Kunci aplikasi (PIN), SSH Key, Pasang ke VPS, Salin public key, Ganti password SSH.
   - Panel Control: Izin aplikasi, Peran root, Peran sudo, SSH key, Batas PIN, Batas impor, Audit log, Cek update.
   - AI Agents: OpenCode, Hermes, "Tanya tiap kali" switch.
   - Data & notifikasi: Widget, Riwayat notifikasi, Push alert, Kanal alert, Folder output AI, Jadwal backup, Ekspor, Impor.
   - Pemeliharaan: Update sistem, Cek update, Diagnostik.
   - Tentang: Tentang & donasi, version 1.13.0+34.
5. Entries are white rows inside a rounded white panel: title 14.5px semibold, subtitle 11.5px muted, trailing chevron, switch, or value text. Thin dividers.
6. A centered footer "ServerSaku 1.13.0+34" in 10.5px at 40% opacity.

The screen should feel organized and calm. Use rose only for "Putuskan & ganti server". No gradients except the small server icon.
```

### 10.13 Reusable prompt template for remaining screens

```text
Using the ServerSaku master system, design the [SCREEN NAME] screen.

PURPOSE
[One sentence: what the user accomplishes here.]

ENTRY POINT
[Where the user comes from and where they go back to.]

VERTICAL ORDER
1. App bar: title "[TITLE]" and actions: [ACTIONS].
2. Page header: eyebrow "[EYEBROW]", title "[TITLE]", subtitle "[SUBTITLE]", 48px [ACCENT] gradient icon badge with a [ICON] icon.
3. [STATUS BLOCK: summary card / metric strip / status card.]
4. [PRIMARY ACTION: one filled button or one action row.]
5. [SECTION 1: header + component.]
6. [SECTION 2: header + component.]
7. [SECTION 3: optional details.]
8. [DANGER ZONE: only if relevant.]

COMPONENTS
[List the exact components: SoftCard, ToolCard, MetricCard, ConsoleCard, StatusPill, FilterPill, EmptyState, etc.]

STATES TO SHOW
- Loading: skeleton card.
- Empty: tinted icon badge, one sentence, one action.
- Error: inline rose banner with retry.

RULES
- One hero maximum.
- Use the dark console surface for technical data.
- Destructive actions are rose and separated.
- Indonesian labels, sentence case.
```

---

## 11. Design QA checklist

Before handing a Stitch output to the Flutter developer:

### Visual system

- [ ] Cream `#F7ECDA` background and white cards are consistent on every screen.
- [ ] Only one brand-gradient hero per screen.
- [ ] Card radius is 20; hero 24; sheet 28; inputs 16; pills 999.
- [ ] 1 px `#E4D7C2` border and soft shadow on all cards.
- [ ] Display font is Baloo 2; body is Plus Jakarta Sans; code is monospace.
- [ ] Page title 27/800; section title 20/700; body 13.5; metadata 11.5.
- [ ] Spacing is on a 4 pt grid; screen padding 20; card gap 12; section gap 22.

### Information architecture

- [ ] Health/status is visible before any decorative element.
- [ ] The primary action is unique and obvious.
- [ ] Installed apps always show "Kelola".
- [ ] Ops tools are grouped by intent, not dumped flat.
- [ ] Settings groups match: Server, Tampilan, Keamanan, Panel Control, AI Agents, Data & notifikasi, Pemeliharaan, Tentang.
- [ ] The dock has exactly 5 tabs + Settings; labels are Indonesian.

### Safety and trust

- [ ] Reboot, delete, purge, reset, and YOLO are rose and confirmed.
- [ ] Destructive dialogs name the object and repeat the verb.
- [ ] Technical output uses the console surface, not body text.
- [ ] Tunneled web UIs are labeled "via tunnel SSH"; no public-port implication.
- [ ] Empty and error states give a next step, not just a shrug.

### Accessibility

- [ ] Touch targets ≥ 44 px.
- [ ] Status uses dot + label, not color alone.
- [ ] Text remains readable at 1.3× scaling.
- [ ] Icon-only buttons have labels/tooltips.
- [ ] Contrast is AA for primary text.

### Stitch hygiene

- [ ] No lorem ipsum; all copy is real Indonesian product copy.
- [ ] No generic dashboard charts that the product does not have.
- [ ] No unrelated screens or invented features.
- [ ] No dark admin-panel styling; dark mode is warm charcoal.
- [ ] No more than one cat mascot per screen.

---

## 12. Flutter handoff notes

These notes keep the redesign implementation aligned with the current codebase.

- **Theme source of truth:** `lib/core/theme.dart` (`Palette`, `AppThemes`, `buildTheme`).
- **Reusable widgets:** `lib/core/widgets.dart` (`SoftCard`, `GradientCard`, `PageHeader`, `SectionHeader`, `IconBadge`, `StatusPill`, `MeterBar`, `EmptyState`, `LoadingState`, `FilterPill`, `MiniStat`, `SkeletonCard`).
- **Dock:** `lib/core/app_dock.dart` — 5 tabs + Settings, 28 radius, 60 px height.
- **Routes:** `lib/main.dart`.
- **Copy:** `lib/core/l10n.dart` — add both `id` and `en` strings for every new label.
- **Screens:** `lib/screens/`.
- **New shared widgets to add:** `ConsoleCard`, `ServerRow`, `RiskPill`, `Banner`, `SectionGridTile`, `DangerZone`.
- **Do not change** the local-first SSH architecture, credential storage, or the route names without a separate migration plan.
- **When implementing:** run `flutter analyze`, `flutter test`, and release builds. Do not rely on emulator screenshots for QA.

### Suggested implementation order

1. Tokens and shared components (`theme.dart`, `widgets.dart`).
2. Dock and page-header rhythm.
3. Dashboard, Services, Web Apps, Files.
4. AI chooser, AI chat, Hermes.
5. Ops hub, App Store, App Control.
6. Backup, SSL, Push.
7. Settings and secondary tools.
8. Accessibility pass and dark-mode pass.

---

## 13. One-paragraph brief (for quick paste)

```text
ServerSaku is a warm, local-first Android control room for a Linux VPS over SSH. Redesign it as "Warm Ops Studio": cream #F7ECDA canvas, white 20px-radius cards with 1px #E4D7C2 borders and soft shadows, tangerine #F08A3C as the single action color, pine #2F6153 for success, rose #C75D5D for danger, Baloo 2 display with Plus Jakarta Sans body, one brand-gradient hero per screen, dark monospace console cards for logs and commands, and a floating 5-tab dock plus Settings. Every screen follows Context → Status → Primary action → Details → Danger zone. Installed apps always expose "Kelola". Destructive actions are separated and confirmed. Indonesian labels, sentence case, calm and competent tone.
```
