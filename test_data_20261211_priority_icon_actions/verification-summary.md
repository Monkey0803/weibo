# Priority icon actions — native verification

Original emulator 127.0.0.1:5555 / API26 only. No device reboot/security-setting change. No production source edits, git index operations, real logout confirmation or real-account operations by verifier.

## Builds and ordinary suite

- Final main HAP glyph-shadow fix: BUILD SUCCESSFUL6.263s (parent). Capture setup main build up-to-date; fixture HAP12.842s.
- Restored ordinary ohosTest HAP BUILD SUCCESSFUL7.058s.
- Final native Hypium:548 run/548 pass, failure/error/ignore0, report code0, TestFinished ResultCode0, task8418ms. These548 include current other-thread tests; no old test snapshot restored.

## Controlled scope

Four configurations:320vp/1.75/light/zh;320vp/1.75/dark/en;440vp/1/light/zh;440vp/1/dark/en. Six scene groups per configuration: priority, attachments, profile, search, notifications, mine.70 final synthetic JPEGs with corresponding hierarchy evidence (before-swipe frames reuse the immediately preceding hierarchy), whitelist final-synthetic-screenshots.json. Other5 JPEGs are abandoned rectangle-shadow regression and lock/recovery diagnostics, not final passing evidence.

- Seven final control IDs:compose_remove_image,compose_account_back,dm_account_back,search_hot_topics,video_error_open_browser,profile_details_toggle,profile_logout. Previous two logout placements converge to one bottom control. Notification DM icon additionally verified.
- Compose/DM stale BACK, HOT, video OPEN_BROWSER expressions extracted exactly from final source, original icon/label/tint/IDs preserved, callbacks replaced with local probes. BACK pops real isolated NavPathStack2→1→0; HOT/browser use local counters (no browser launch or real navigation acceptance). Each callback increments once; final A4/P0/S0 in every configuration. Parent onClick and same exclusive double/single tap gesture pattern stay0.
- Private ComposeMediaThumbnail copied verbatim into TEMP testability export: local synthetic WHITE SVG preview; enabled onRemove increments1, disabled uploading increments0; parent0. Uses real new AppIconButton unchanged. Final white X has dark glyph-shaped blur and no rectangle/frame or button background. Original bad container-shadow screenshot white-first is retained only diagnostically. white-shadow-comparison.json: dark pixel bbox fell from67x68 rectangle to30x29 X neighborhood.
- Actual unchanged ProfileContent with in-memory model: click DOWN→UP reveals Fixture City/Joined, click again hides details, all4 configurations. Resource accessibility labels preserved in source; spoken output unverified.
- Actual unchanged SearchTabView in IDLE and actual NotificationCenterPageView in guest/synthetic state for visual checks. DM entry tint in all4 captures matches active pink theme (#B32664 light/#F28AB7 dark), not fixed brand color. No business callback click on these live containers.
- TEMP ProfileTabView presentation copy with ONLY aboutToAppear lifecycle no-op. In-memory synthetic logged-in identity, no credentials; no network lifecycle loads. Real production footer, confirmLogout() and platform AlertDialog remain unchanged. Native logout opens dialog and Cancel closes it in all4 configurations, preserving logout icon/presentation state. Never pressed confirmation. Header duplicate absent in source, footer measurement onAreaChange retained unchanged.
-40 automatic layout/tint records pass:36 native button occurrences origBounds44vp (176px/128px), transparent#00000000, expected enabled/disabled states;4 notification icon expected-color pixel checks.320 English footer initially partly visible at scroll boundary; one ordinary swipe proves complete44vp bounds [552,2494][728,2670], centerx640; dialog again opened/cancelled. Evidence full-footer-cancelled.jpeg and full-footer-result.json.

## Representative file names and inspection

- attachments-440-1-light-zh-white-glyph-final.jpeg: final white-background glyph shadow; attachments-320-1.75-dark-en-white.jpeg: large dark/uploading disabled.
- priority-320-1.75-light-zh-controls.jpeg and priority-440-1-dark-en-controls.jpeg: BACK/HOT/white external link.
- {configuration}-details-expanded.jpeg / -details-collapsed.jpeg: real profile disclosure states.
- search-{configuration}-hot.jpeg; notifications-{configuration}-pink.jpeg.
- {configuration}-logout-dialog.jpeg / -logout-cancelled.jpeg; full-footer-cancelled.jpeg: fake-session real confirmation, cancelled only.

12 final representative images manually inspected: white-glyph-final; priority320light; details-expanded320light; logout-dialog320light; notifications320light; attachments320dark; details-expanded320dark; search320light; priority440dark; details-expanded440dark; logout-cancelled440dark; full-footer-cancelled. Other final images received event/hierarchy or pixel checks; not claimed all70 manually reviewed.

## Restoration and limits

Both scripts/ui-spec-fixtures files and both testability originals compare byte-for-byte to newly captured current task backups; two TEMP component copies deleted. Related fixture/testability git status clean. No staged files/index touched. Runtime theme/font/locale/background and fake auth values were memory-only; no persistent settings/account writes. Production EntryAbility force-stopped/relaunched after ordinary test; restoration.log confirms FOREGROUND and no fixture title. Production screenshot/hierarchy is separate /tmp/weibo-priority-icons-device-private, MUST NOT copy into repo.

A bounded30s uitest dumpLayout timeout occurred when emulator normally locked. Read-only model/foreground checks showed same emulator/lock screen; authorized wake+passwordless swipe restored same fixture, then unfinished440 cases resumed. No PIN/password prompt, restart or security/timeout setting modification.

Unverified: real-device/material behavior, spoken screen reader, real browser launch, actual auth-stale business flow, logout credential clearing, real media upload/playback/API success, arbitrary photographs/background contrast. Existing long notification card text can truncate at320/1.75; changed DM-entry card itself remained visible, no expansion of unrelated scope. Large profile stat labels retain existing ellipsis policy.
