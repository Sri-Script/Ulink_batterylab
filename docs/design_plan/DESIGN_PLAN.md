# Ulink BatteryLab visual-restyle plan

## Scope and guardrails

This is an additive, visual-only planning phase. The preview renderer and PNGs use dummy data; they do not import Flutter, call a service, use a camera, access BLE, contact Firebase, or exercise navigation. The existing worktree already has user changes in `lib/main.dart`, `lib/core/theme/app_theme.dart`, and `lib/core/theme/app_tokens.dart`; they are deliberately untouched.

Protected implementation scope: `android/`, `ios/`, platform folders, `lib/config/`, `lib/models/`, `lib/services/`, `lib/providers/`, `lib/core/navigation/`, Firebase files, rules, tests, URLs/UUIDs/keys, all state/callback bodies, and `pubspec.lock`. The files below are high coupling where widget-tree-only edits will be especially narrow.

## Existing foundation

The repository already contains `UlinkThemeTokens`, dark/light `UlinkAppTheme.forBrightness`, `ThemeController`, and `AppTokens`. The checked-in `main.dart` currently supplies its own `ThemeData`, while the theme extension is consumed by dashboard code; the later implementation will reconcile only widget styling with the owner-approved existing theme wiring and will not change theme-toggle persistence or invoke any services. There are no bundled font assets. Existing UI packages include `fl_chart`, `signature`, `barcode_widget`, and `flutter_zxing`; no package is added in this phase.

## Design system — `00_design_system.png`

| Element | Proposed use |
|---|---|
| Background | Existing near-black `#080815` / existing light background; rose-to-purple radial glow begins behind each page header and fades before content. |
| Surfaces | `GlassCard`: 28 dp radius, thin token outline, modest backdrop blur only for header/hero cards (maximum 3–4 visible). Long lists use opaque/translucent token fills instead. |
| Accent tiles | GradientTile variants: rose→violet, cobalt, amber, lavender, violet. Each has 28 dp radius and a small round glass line-icon well. |
| Typography | Existing system UI face for copy. `DotMatrixText` is a local presentation widget with a semantic text label; it will render large numeric readings in a dot-grid treatment without requiring a font asset. |
| Layout | 4/8/12/16/24 spacing steps; controls at least 48 dp; 28 dp glass radii, 20 dp field radius, 22 dp action radius. |
| Components | `GradientScaffold`, `GlassCard`, `GradientTile`, `DotMatrixText`, `TickDial`, `PillChip`, `RoundIconButton`, gradient primary / glass secondary buttons, glass input, semantic switch, opaque dialog and snackbar. |
| Icons and accessibility | Thin-line `phosphor_flutter` icons, retained semantics labels, token-based success/warning/error colors, and 4.5:1 minimum text contrast. |

## Page map and proposed order

| # | Page / PNG | Current file | Reached from | Coupling | Old → new widget direction | Performance / risk |
|---:|---|---|---|---|---|---|
| 01 | `01_architecture_choice.png` | `lib/screens/architecture_choice_screen.dart` | App home | LOW | default centered Column → workspace hero + gradient/glass actions | Safe first implementation. |
| 02 | `02_scanner.png` | `lib/screens/scanner_screen.dart` | Battery Monitor choice / root nav | HIGH | camera preview/status cards → unobscured preview + thin overlay + bottom glass status | Never blur camera or animate scan-frame refresh. |
| 03 | `03_scan_result.png` | `lib/features/battery_gateway/presentation/scan_result_screen.dart` | Scanner callback | MEDIUM | cards/actions → glass payload panels + semantic action row | Preserve content callbacks. |
| 04 | `04_programmer_home.png` | `lib/screens/programmer_home_screen.dart` | Scanner | HIGH | radio device list → glass scan state + solid device rows | BLE refresh rows do not animate. |
| 05 | `05_vtm_demo_dashboard.png` | `lib/screens/vtm_demo_calibration_screen.dart` | Programmer Home | MEDIUM | stats/chart/nav → dot metrics + glass chart + tiles | Motion only on first mount. |
| 06 | `06_vtm_test_calibration.png` | `lib/screens/vtm_demo_calibration_screen.dart` | VTM dashboard | MEDIUM | form/cards → grouped glass calibration form | Controllers/validation unchanged. |
| 07 | `07_vtm_terminal.png` | `lib/screens/vtm_terminal_screen.dart` | Programmer Home | HIGH | log/composer → dense opaque console + glass composer | No blur or insertion motion in log. |
| 08 | `08_calibration.png` | `lib/screens/calibration_screen.dart` | Scanner / Programmer Home | HIGH | tabs/lists/dialogs → live status hero + action tiles | Timed readings have static composition. |
| 09 | `09_calibration_history.png` | `lib/screens/calibration_history_screen.dart` | Root nav / calibration | HIGH | separated log list → translucent timeline rows | No blur in scroll list. |
| 10 | `10_calibration_certificate.png` | `lib/screens/calibration_certificate_screen.dart` | History | HIGH | fields/signature action → glass form + authorization tile | PDF/share calls untouched. |
| 11 | `11_design_mode.png` | `lib/screens/design_mode_screen.dart` | Root nav | HIGH | battery grid/sheets → solid gradient slot grid | No animation on slot/BLE refresh. |
| 12 | `12_wifi_provisioning.png` | `lib/screens/wifi_provisioning_screen.dart` | Drawer | HIGH | Wi-Fi form → glass credentials panel | Form callbacks untouched. |
| 13 | `13_emulate_ulink.png` | `lib/screens/emulate_ulink_screen.dart` | Drawer | HIGH | switches/JSON panel → grouped control cards / console | Timer values do not animate. |
| 14 | `14_firebase_login.png` | `lib/screens/login_screen.dart` | Root nav/scanner | HIGH | auth form → compact glass auth screen | Firebase callbacks untouched. |
| 15 | `15_live_data.png` | `lib/screens/live_data_viewer_screen.dart` | Login / root nav | HIGH | stream list → status tiles + opaque list | No blur or animation in stream list. |
| 16 | `16_ulink_login.png` | `lib/screens/ulink_login_screen.dart` | U-Link choice | HIGH | sign-in form → U-Link auth hero | Repository wiring untouched. |
| 17 | `17_api_dashboard.png` | `lib/screens/api_ulink_dashboard_screen.dart` | U-Link login | HIGH | overview/list → dashboard tiles + recent rows | Future reload is static. |
| 18 | `18_dashboard_home.png` | `lib/features/ulink_dashboard/presentation/home/home_screen.dart` | API dashboard shell | HIGH | AppCard/stat cards → shared design cards | Search sheet opaque. |
| 19 | `19_dashboard_provision.png` | `lib/features/ulink_dashboard/presentation/provision/provision_screen.dart` | Dashboard shell | HIGH | step cards/pickers → numbered glass steps | No async layout jump. |
| 20 | `20_dashboard_attach_detach.png` | `lib/features/ulink_dashboard/presentation/attach_detach/attach_detach_screen.dart` | Dashboard shell | HIGH | assignment lists/actions → status tiles + opaque rows | Destructive confirmations opaque. |
| 21 | `21_ulink_device_picker.png` | `lib/screens/ulink_device_picker_screen.dart` | Dashboard / legacy flow | HIGH | BLE list → scan-state hero + signal rows | No row motion during scans. |
| 22 | `22_ulink_wifi_settings.png` | `lib/screens/ulink_wifi_provisioning_screen.dart` | Device picker/dashboard | HIGH | settings form/dialogs → glass field blocks | Timers/dialog callbacks untouched. |
| 23 | `23_api_company_ulinks.png` | `lib/screens/api_ulink_dashboard_screen.dart` | API dashboard | HIGH | FutureBuilder inventory → company header + opaque rows | Preserve retry/refresh. |
| 24 | `24_api_devices.png` | `lib/screens/api_ulink_dashboard_screen.dart` | Company U-Link | HIGH | FutureBuilder device list → semantic relationship rows | Preserve unflash workflow. |
| 25 | `25_company_admin.png` | `lib/screens/api_ulink_dashboard_screen.dart` | API dashboard | HIGH | cards/list → status dashboard | Logout/API calls untouched. |
| 26 | `26_legacy_company_selection.png` | `lib/screens/si_company_selection_screen.dart` | Legacy provisioning path | HIGH | FutureBuilder list → company tiles | No blurred long lists. |
| 27 | `27_legacy_company_dashboard.png` | `lib/screens/si_company_dashboard_screen.dart` | Legacy company selection | HIGH | buttons → two gradient action tiles | Protocol wiring untouched. |
| 28 | `28_legacy_available_ucodes.png` | `lib/screens/si_company_dashboard_screen.dart` | Legacy company hub | HIGH | separated U-Code rows → semantic code tiles | Confirmation remains opaque. |
| 29 | `29_legacy_assigned_ulinks.png` | `lib/screens/si_company_dashboard_screen.dart` | Legacy company hub | HIGH | separated assignment rows → semantic rows | Selection callback unchanged. |
| 30 | `30_launch_states.png` | `lib/main.dart` | Launch gate | HIGH | default splash/disclaimer/drawer/nav → restrained launch/shell visuals | Do not change Firebase, BLE, preferences, or toggle logic. |

Shared widgets currently used across those pages include `ScannerOverlay`, gateway action/connection cards, scan-result cards, `ConnectionStatusPill`, `CalibrationActionCard`, signature dialog, and dashboard `AppCard`, `StatusChip`, `StatCard`, picker, step, action, error, empty and skeleton widgets. They will be restyled or wrapped only after approval, retaining each existing value and callback.

## Motion and special-state policy

- Initial-only: 250–350 ms opacity + 8 dp rise for static hero/card groups, never driven by stream, timer, FutureBuilder completion, BLE scans, or camera frames.
- Live data: `scanner_screen.dart`, `calibration_screen.dart`, `design_mode_screen.dart`, `emulate_ulink_screen.dart`, `live_data_viewer_screen.dart`, `programmer_home_screen.dart`, `ulink_device_picker_screen.dart`, and `vtm_terminal_screen.dart` get stable layouts, no list blur, and no entrance animation on refresh.
- Camera: scanner overlays are line-art only and do not cover the active preview with a blurred surface.
- Forms: Wi-Fi/auth/settings/calibration retain controllers, keyboard behavior, validation and dialog callbacks; the plan changes decoration/wrappers only.
- Dialogs/bottom sheets/drawer: one glass layer maximum for small non-destructive sheets; destructive/confirmation dialogs use opaque surfaces for legibility.

## Proposed package addition after approval

`phosphor_flutter` (thin line icons) is the only proposed new package. No font package or font asset is proposed; the dot-matrix reading treatment will be local UI code, avoiding an external font license/download. `pubspec.yaml` and `pubspec.lock` remain unchanged until approval.
