---
title: "SolarEdge photovoltaic system — integration plan"
description: "Plan for bringing the SolarEdge SE6000H inverter and its SE-MTR-3Y energy meter into Home Assistant over local Modbus TCP: decisions taken, evidence, research findings, a sequential comparison of the two candidate integrations, and the phases to the Energy dashboard."
---

This document briefs whoever (human or AI) implements the integration of
the photovoltaic system into Home Assistant. It records the decisions
already taken, what is proven, what research found, and what is still open.

Status on 2026-11-14: discovery done, Modbus TCP enabled and verified from a
LAN workstation, nothing deployed. Two candidate integrations remain; they
are compared one after the other on the real inverter before anything is
wired into the Energy dashboard ([Phase 2](#phase-2--compare-the-two-integrations)).

## How to use this document

1. Read [Decisions](#decisions) and [Constraints](#constraints). Do not
   re-open a decision without new evidence; record the evidence if you do.
2. Re-check every item in [Evidence](#evidence) your work depends on. The
   values were measured once, from a workstation, at night.
3. Work through the [phases](#phases) in order. Each ends with a **done
   when** clause.
4. Keep [Current status](#current-status) up to date. It is the single place
   a later reader looks to know where things stand.

## Decisions

| Id | Decision | Reason |
|---|---|---|
| D1 | **Local Modbus TCP only.** No cloud source for O1–O7 | SolarEdge retired Monitoring API V1 on 2026-11-03 (R5). V2 needs a developer account and OAuth. Local polling also gives seconds-level data (O6) |
| D2 | **Compare the core integration and `solaredge-modbus-multi` sequentially**, never both connected at once, then keep one | Both are young on their current Modbus stack, and each has open defects that may or may not hit this hardware (R1, R2). Only a run on the real inverter settles it |
| D3 | **The Energy dashboard is wired only after D2 is settled**, on integration-neutral entity IDs | Long-term statistics follow the entity ID. Switching integrations later must not lose history (R1, "no migration") |
| D4 | **Read-only.** Every write entity (power limits, export limit, storage control) stays disabled | N3. Some settings are written to flash and may be bound to the grid operator agreement (R1) |
| D5 | **The integration connects to the IP, `192.168.1.118`**, not to `solaredge.lan` | The polling path must not depend on AdGuard. `solaredge.lan` stays for humans. `solaredge.flefevre.fr` is dropped: nothing serves on it |
| D6 | **No Uptime Kuma TCP check on port 1502** | A TCP probe opens a Modbus connection and competes with Home Assistant for the inverter's limited slots (R3). Outage detection lives in Home Assistant (Phase 4) |
| D7 | **Independent grid measurement (Linky TIC) is not part of this plan** | It is already planned in the Home Assistant roadmap, phase 2 (ZLinky + Zigbee2MQTT, `docs/home-assistant.md`, "Roadmap"). Once it exists, it becomes the cross-check for the SolarEdge meter |
| D8 | **Per-panel data (O8) waits for an owner check** of the SolarEdge portal (Phase 0). Without it, O8 is declined | Only the cloud portal exposes it, through unofficial scraping (R5) |

## Objectives

| Id | Objective | Priority |
|---|---|---|
| O1 | Real-time PV production (W) | must |
| O2 | Real-time grid import and export power (W) | must |
| O3 | Cumulative energy counters for the **Energy dashboard**: solar production, grid import, grid export (kWh) | must |
| O4 | Home consumption derivable (production + import − export) | must |
| O5 | Inverter state (producing / sleeping / fault…) plus AC voltage, frequency, temperature | should |
| O6 | Refresh in seconds, fast enough for later surplus automations (the automations are **out of scope**) | should |
| O7 | A data-source outage is noticed without opening the logs | should |
| O8 | Per-optimiser production for the 16 S440 | could, see D8 |

Non-functional: **N1** reproducible from Git plus documented UI steps;
**N2** third-party code pinned by commit SHA; **N3** read-only towards the
inverter; **N4** no secrets in this public repo (vault only); **N5**
survives inverter, Wi-Fi, Livebox and LXC restarts without manual action;
**N6** final state and reasons documented in `docs/home-assistant.md`.

Out of scope: automations, any change to the inverter's grid, country or
power settings, and any work inside the inverter or the switchboard
(opening the inverter cover is electrical work, see Phase 0).

## Constraints

- **Nothing runs on the Proxmox host** (`gallium`, 192.168.1.32).
- **Ansible needs the vault.** Ask the owner how vault access is provided
  before any `ansible-playbook` / `ansible-lint` run, `--syntax-check` and
  `--check --diff` included. Never read `.vault_pass` or decrypted vault
  content. Commands handed to the owner carry `--ask-vault-pass` or
  `--vault-password-file <path>`.
- **kebab-case** for every path this repo creates, except paths dictated by
  third-party software (`custom_components/solaredge_modbus_multi`).
- Home Assistant is **HA Container** in LXC 107 `hassium` (192.168.1.66),
  Docker Compose, `network_mode: host`, no Supervisor, no HACS. Version
  pinned by `homeassistant_version` (2026.12.2 since 2026-12-14).
- Integrations configured in the UI live in `.storage/`, not in Git; YAML
  lives in the private repo `hassium-automation`.
- Community integrations follow the Cozytouch precedent: checked out at a
  pinned SHA by the `home-assistant` role, bind-mounted read-only.
- Home Assistant's Python dependencies come from the image. Both candidates
  run on `modbus-connection` / `tmodbus`, which the image ships (2026.11.1:
  4.12.7 / 1.1.0; 2026.12.2: 4.12.8 / 1.1.0). Consequence: **an HA bump
  changes the Modbus stack under a pinned community integration.** Pinning its SHA does not freeze its
  behaviour.

## Equipment

| Item | Value | Source |
|---|---|---|
| Panels | 16 × SolarEdge SPV375-R60JWMG, 375 Wc (6 kWc) | quote |
| Optimisers | 16 × SolarEdge S440 | quote |
| Inverter | SolarEdge **SE6000H-RW000BEN4**, HD-Wave, SetApp (LED bar + `1/0/P` switch), single-phase | photo, E5 |
| Inverter firmware | `0004.0023.0036` (4.23.36) | E5 |
| Energy meter | SolarEdge **SE-MTR-3Y-400V-A**, three-phase, Export+Import, RS485 to the inverter | quote, E6 |
| Protection box | Yomatec DC/AC box under the inverter. **Do not touch** | photo |
| Monitoring | SolarEdge cloud portal, owner access level **unknown** | quote |
| Grid meter | Linky, not integrated (see D7) | context |

The meter is three-phase and the inverter single-phase: the inverter feeds
one phase only. Keep it in mind when reading per-phase meter values.

## Evidence

Re-verify before relying on an entry.

| Id | Date | Observation | Method |
|---|---|---|---|
| E1 | 2026-11-11 | Inverter at **192.168.1.118**, MAC **84:D6:C5:41:15:6A**, on **Wi-Fi** | Livebox device list |
| E2 | 2026-11-11 | Blue communication LED lit | photo |
| E3 | 2026-11-11 | Before activation: TCP 1502 refused, TCP 502 timeout | `nc -zv` from a LAN workstation |
| E4 | 2026-11-11 | Modbus TCP enabled by the owner from the commissioning page (switch on `P` < 5 s → Wi-Fi `SEDG-xxxxxxxx` → `http://172.16.0.1` → Site Communication → Modbus TCP). Afterwards TCP 1502 open | owner report + `nc` |
| E5 | 2026-11-11, night | SunSpec `SunS` at 40000, unit 1. Model `SE6000H-RW000BEN4`, firmware `0004.0023.0036`, model id 101. AC power 0 W, lifetime energy 20 358.86 kWh, status 2 (sleeping), 230.9 V, 49.997 Hz, heatsink 26.96 °C | read-only Modbus script |
| E6 | 2026-11-11, night | Meter at 40121, model id 203 (three-phase wye), `SE-MTR-3Y-400V-A`, Export+Import. Power −902.7 W. Lifetime export 11 216.057 kWh, import 15 975.402 kWh | same script |
| E7 | 2026-11-11 | **Negative meter power = import**, positive = export (inverter at 0 W, meter negative at night) | deduction |
| E8 | 2026-11-11 | The inverter answers Modbus while sleeping, so "unreachable at night" is **not** normal | E5 |

### Register reference (verified subset)

0-based holding registers, unit id 1. Rows marked *verified* were read on
this inverter; the others come from SolarEdge's SunSpec technical note.

| Address | Field | Type | Status |
|---|---|---|---|
| 40000–40001 | `C_SunSpec_ID` ("SunS") | string | verified |
| 40004–40019 | Manufacturer | string(32) | verified |
| 40020–40035 | Model | string(32) | verified |
| 40044–40051 | Firmware version | string(16) | verified |
| 40052–40067 | Serial number | string(32) | verified (value kept out of this repo) |
| 40069 | Inverter model id (101) | uint16 | verified |
| 40083 / 40084 | AC power / scale factor | int16 / int16 | verified |
| 40085 / 40086 | AC frequency / SF | uint16 / int16 | verified |
| 40093–40094 / 40095 | Lifetime AC energy (Wh) / SF | acc32 / uint16 | verified |
| 40103 / 40106 | Heatsink temperature / SF | int16 / int16 | verified |
| 40107 | Operating state (2 sleeping, 4 producing, 7 fault…) | uint16 | verified |
| 40121 | Meter 1 common block | — | verified |
| 40188 | Meter 1 model id (203) | uint16 | verified |

Per-optimiser data is **not** exposed over Modbus.

## Research findings

Collected on 2026-11-14. Each item names its source in [Sources](#sources).

| Id | Finding |
|---|---|
| R1 | **Core `solaredge_modbus`** (HA ≥ 2026.10, platinum, code owner @frenck): inverter + up to 3 meters + batteries. Fixed polling (10 s measurements, 5 min settings). Meter `energy_imported` / `energy_exported` are `total_increasing`. Write entities exist (export limit, active power limit…), some enabled by default; settings go to flash. No migration from the community integration: entities must be renamed by hand. Discovers the inverter over zeroconf |
| R2 | **Open core defects matching this hardware**: setup succeeds then reads time out after the post-probe reconnect, reported on SE6000H-RW000BEN4 and on firmware 4.23.36, still present on 2026.11.1 (core #186095). After a short Modbus outage the meter can report serial `"0"`, and the integration re-creates the meter and deletes its entities, reported on an SE-MTR-3Y-400V-A (#192315). Entities unavailable twice a day around sleep transitions (#187003). Import energy missing or 1/1000 on some setups (#191321). An ignored discovery is still probed on every mDNS announcement (#185555) |
| R3 | **Connection limit**: HA's docs say an inverter accepts "a limited number of Modbus TCP connections at the same time". Community reports say one. Treat it as **one client** |
| R4 | **`solaredge-modbus-multi`** (since 2022, WillCodeForCats): v4 (2026-09) moved to `modbus-connection` / `tmodbus`, the same stack as core. Fast churn: 13 releases in two months, and v4.0.9 broke meters and batteries for some users. v4.0.13 released 2026-11-10. A Wi-Fi user on firmware 4.23.36 gets "late reply" warnings, fixed by raising the **Modbus request timeout** (default 3 s, author recommends 10 s). The domains do not collide with core, and both can be installed |
| R5 | **Cloud**: Monitoring API V1 returns HTTP 410 since 2026-11-03, and the core `solaredge` cloud integration is broken until it moves to V2 (OAuth, developer platform). Per-optimiser data is only available through unofficial portal-scraping integrations (site id + portal login). No confirmation found that they still work after the cut-over |
| R6 | **Wi-Fi**: SolarEdge supports Modbus TCP over *secured* Wi-Fi on residential SetApp inverters since the 2022-09 firmware package. HA's docs warn it may be dropped in a future firmware and recommend Ethernet |
| R7 | **Firmware**: CPU 4.24.22 broke Modbus TCP after night standby, and 4.24.25 fixed it. SolarEdge support upgrades or downgrades firmware **remotely**, so the owner does not control the version. No Modbus TCP reset on update is documented by SolarEdge, but third-party guides report it |
| R8 | **Ethernet on this model**: the RJ45 socket is on the communication board **inside** the inverter cover, with a cable gland underneath. Every wired option (cable, powerline, Wi-Fi bridge) ends in that socket |

## Current status

| Area | Status | Notes |
|---|---|---|
| Inverter reachable on LAN | ✅ | E1 |
| Modbus TCP enabled | ✅ | E4. May be reset by a firmware update or a support intervention (R7) |
| Readout inverter + meter | ✅ from a workstation | E5, E6 |
| DHCP reservation 192.168.1.118 | ❓ assume not done | Phase 0 |
| Ethernet feasibility | ❓ | Phase 0 |
| Portal access level | ❓ | Phase 0, gates O8 |
| Readout from hassium | ❌ | Phase 1 |
| Comparison core vs multi | ❌ | Phase 2 |
| Integration chosen | ❌ | Phase 2 |
| Entity IDs + Energy dashboard | ❌ | Phase 3 |
| Outage detection (O7) | ❌ | Phase 4 |
| Per-panel data (O8) | ⏸ | Phase 5, only if Phase 0 allows |
| Documentation | ❌ | Phase 6 |

## Repository state

Pull request #46 carries the code side, aligned with the decisions on
2026-12-14. It is merged only after the Phase 2 decision (Phase 3):

- `solaredge_ip` in `group_vars/all/vars.yml`, and the AdGuard rewrite
  `solaredge.lan` only (D5: no `solaredge.flefevre.fr`).
- `solaredge-modbus-multi` v4.0.13 pinned by SHA, checked out by the
  `home-assistant` role and bind-mounted read-only. It is needed for
  Phase 2 window B. **If core wins**, remove the checkout task, the mount and
  the `solaredge_modbus_*` variables. v4.0.15 is the latest stable release
  on 2026-12-14: read its release notes before window B, and bump unless
  they report a regression for this hardware.
- A "SolarEdge inverter" section in `docs/home-assistant.md`, marked under
  evaluation, with the setup of both windows (IP, 10 s timeout, write
  entities off) and the Energy dashboard deferred to Phase 3.

## Phases

### Phase 0 — owner checks (no code)

1. **DHCP**: reserve 192.168.1.118 for MAC `84:D6:C5:41:15:6A` on the
   Livebox.
2. **Vault**: say how vault access is provided for Ansible runs.
3. **Ethernet feasibility** (R8), from the outside only:
   - Look under the inverter: is a network cable already entering a gland?
   - Is there a switch or Livebox port within reach, and a route for a
     cable (≤ 100 m)? Is there a power socket nearby (powerline)?
   - Wiring means opening the inverter cover: AC and DC switched off and a
     waiting time before opening. That is a job for an electrician, not
     for this plan. Record the answer; the decision is taken after Phase 2
     (Wi-Fi behaviour measured first).
4. **Portal access** (gates O8): log in on the SolarEdge monitoring portal
   (web or mySolarEdge app) with the owner's account, then record:
   - Does the login work, and does the site appear?
   - Is there a layout view showing the 16 panels with per-panel values?
     If not, the installer never mapped the physical layout and per-panel
     data cannot be obtained this way.
   - Is there an admin area (site access, API)? It tells whether the owner
     has admin rights or viewer rights only.
   - No login at all: the account belongs to the installer. O8 is declined
     unless the owner wants to claim the site through SolarEdge support.

**Done when:** the IP is reserved, the vault method is known, and the
Ethernet and portal answers are recorded in Current status.

### Phase 1 — reachability from hassium

- From the hassium LXC: TCP 192.168.1.118:1502 answers, and a read-only
  SunSpec read returns `SunS` at 40000. Nothing else may be connected
  during the test (R3).

**Done when:** a read from hassium returns the E5 model and firmware and a
lifetime energy ≥ 20 358.86 kWh.

### Phase 2 — compare the two integrations

Two windows, one after the other. **Never two Modbus clients at once**: before
switching, delete the config entry of the window that ends. During window B,
the core integration's zeroconf discovery may still probe the inverter
(R2 #185555). Count it as a possible cause of any disconnection.

| | Window A — core `solaredge_modbus` | Window B — `solaredge-modbus-multi` |
|---|---|---|
| Deploy | Nothing: shipped with HA (2026.12.2) | Deploy the PR's `home-assistant` role (vault needed). Merge only after the decision |
| Setup | UI, host `192.168.1.118`, port 1502, device id 1. Leave every write entity disabled | UI, same host/port/id, one inverter. **Modbus request timeout 10 s** (R4), polling 10 s, power control **off** |
| Duration | 4 days, at least 3 evening and morning sleep transitions | same |
| Firmware | record the inverter firmware at start and end | same |

Order: A first, because it needs no deployment. While A runs, the PR's
mount must stay unused (no multi config entry).

Measure in each window, from the history and the logs (the `ha-mcp` server
can pull both):

| Metric | Why |
|---|---|
| Setup succeeds without manual retries | R2 #186095 |
| Number and length of `unavailable` episodes, split into "around sleep transitions" and "other" | R2 #187003, O7 |
| Count of `ERROR` / `WARNING` lines from the integration, `tmodbus` and `modbus_connection` | R4 late replies |
| Meter import/export energy present, plausible, ≥ [Validation](#validation) | R2 #191321, O3 |
| Device or entities re-created (new entity IDs with a suffix, meter device replaced) | R2 #192315, D3 |
| Counter deltas match each other: Δproduction + Δimport − Δexport > 0 and plausible | O4 |

Decision rule:

- A **blocking defect** is any of: meter energy missing or wrong, entity or
  device re-creation, setup that does not recover on its own, or outages
  outside sleep transitions totalling more than about 15 min a day.
- No blocking defect on either side: **keep core** (no vendored code, it
  moves with HA). Otherwise keep the one without one. Both blocked: the
  Wi-Fi link is the prime suspect. Go back to the Ethernet answer from
  Phase 0 before trying anything else.

**Done when:** the measurements, the decision and its reasons are written in
this plan, the owner has agreed, the losing config entry is deleted, and
the PR is amended accordingly (see [Repository state](#repository-state)).

### Phase 3 — stable entities and Energy dashboard

- Rename the kept entities to **integration-neutral IDs** before anything
  records long-term statistics on them, for example `sensor.pv_power`,
  `sensor.pv_energy`, `sensor.grid_power`, `sensor.grid_import_energy`,
  `sensor.grid_export_energy`, `sensor.inverter_status`. A later swap of
  integration then means: delete the old entities, give the new ones the
  same IDs, and keep the history.
- Energy dashboard: solar production energy and power, then a grid connection
  with import and export energy and grid power. Check E7: import counts as
  consumption, export as return.
- Record where this configuration lives (UI `.storage`) and the UI steps in
  `docs/home-assistant.md` (N1).
- Merge the PR.

**Done when:** after a sunny day, the dashboard shows production, import and
export, home consumption is plausible, and counter deltas match the
inverter and meter lifetime counters within rounding.

### Phase 4 — outage detection and recovery

- A Home Assistant automation notifies when the inverter status entity is
  `unavailable` for more than 15 min. That holds day and night (E8). The
  notification channel is the owner's choice and stays out of this repo
  if it needs a secret.
- No TCP check on port 1502 from Uptime Kuma (D6).
- Document the recovery procedure: Modbus TCP switched off by a firmware
  update or a support intervention → E4 procedure, Communication menu only.
  Record the firmware version after each recovery (R7).

**Done when:** deleting and restoring the config entry, or a real outage,
produces a notification, and the recovery procedure is in the docs.

### Phase 5 — per-panel data (optional, O8)

Only if Phase 0 found a working portal login **and** a physical layout.
Evaluate a portal-scraping integration like Phase 2, with extra weight on
fragility (R5) and credential storage (vault, N4). Keep it isolated from
O1–O4: its failure must not affect the Energy dashboard.

**Done when:** 16 per-optimiser values appear in HA and their sum matches the
inverter's production, or the owner declines and that is recorded.

### Phase 6 — documentation and close-out

- `docs/home-assistant.md`: device table row, final design and reasons,
  UI steps, entity IDs, recovery procedure, known limits.
- This plan: mark it complete, or delete it once its content lives in the
  main doc.

**Done when:** someone who never saw this work can rebuild the integration
from the repo and the docs alone.

## Validation

Counters only grow, so later readings must be **≥** these.

| Quantity | Reference (2026-11-11, night) | Check |
|---|---|---|
| Inverter lifetime energy | 20 358.86 kWh | ≥, grows only while producing |
| Meter lifetime export | 11 216.057 kWh | ≥ |
| Meter lifetime import | 15 975.402 kWh | ≥ |
| Inverter AC power | 0 W at night | > 0 in daylight, ≤ about 6 000 W |
| Inverter status | 2 (sleeping) at night | 4 (producing) in daylight |
| AC voltage | 230.9 V | 207–253 V |
| Frequency | 49.997 Hz | about 50 Hz |
| Meter power at night | −902.7 W | negative = import |

## Risks

| Risk | Effect | Mitigation |
|---|---|---|
| Two Modbus clients (manual test, both integrations, a discovery probe, a Kuma TCP check) | Data drops, reconnect loops | One client only. Delete config entries, no TCP check on 1502 (D6) |
| Core defects R2 hit this hardware | Missing meter data, history loss | Phase 2 measures it, and D3 protects history |
| Community integration regression on update | Entities break | SHA pin, read release notes before a bump, and keep the previous SHA to roll back |
| HA bump changes the Modbus stack under the pinned integration | Same as above, without touching the pin | Check both integrations' issue trackers before an HA bump |
| Firmware changed remotely by SolarEdge (R7) | Modbus off or unstable | Phase 4 detection and recovery. Record firmware versions |
| Wi-Fi instability (R6) | Gaps, late replies | 10 s timeout. Phase 2 data. Ethernet is the owner's call (Phase 0) |
| IP change | Integration loses the inverter | DHCP reservation (Phase 0) |
| Write entity enabled by mistake | Curtailment, grid non-compliance, flash wear | D4 |
| Commissioning page settings beyond Modbus TCP | Inverter non-compliant or off-grid | Only the Communication menu is touched |
| Serial numbers or credentials committed | Leak in a public repo | N4 |

## Sources

- Home Assistant, SolarEdge Modbus integration — <https://www.home-assistant.io/integrations/solaredge_modbus/>
- home-assistant/core issues #186095, #192315, #187003, #191321, #185555 — <https://github.com/home-assistant/core/issues?q=label%3A%22integration%3A+solaredge_modbus%22>
- HA community, HACS vs core SolarEdge Modbus — <https://community.home-assistant.io/t/solaredge-modbus-hacs-marketplace-vs-solaredge-modbus-core-integration/1033321>
- WillCodeForCats/solaredge-modbus-multi releases and issues #1113, #1131, #1158 — <https://github.com/WillCodeForCats/solaredge-modbus-multi>
- SolarEdge SetApp firmware release notes — <https://www.solaredge.com/es/support/setapp-inverters-firmware>
- biemond/solaredge.modbus #249 (firmware 4.24.22) — <https://github.com/biemond/solaredge.modbus/issues/249>
- SolarEdge API V1 retirement — <https://community.home-assistant.io/t/solaredge-v1-retirement-what-are-other-home-assistant-users-doing/1022749>, <https://github.com/home-assistant/core/issues/185302>
- SolarEdge communication options (RJ45 on the communication board) — <https://knowledge-center.solaredge.com/sites/kc/files/solaredge-communication_options_application_note_v2_250_and_above.pdf>
