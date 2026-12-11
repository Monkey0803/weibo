# 29 error-icon actions — emulator verification

Device: original emulator PID 68982 / 127.0.0.1:5555 / API 26. No real-device or real-server success claim.

- Main HAP source freeze build: 9.034s (parent); identical production build during capture setup: 1.058s up-to-date.
- Temporary fixture HAP: BUILD SUCCESSFUL 21.694s.
- Restored ordinary ohosTest HAP: BUILD SUCCESSFUL 11.141s.
- Final Hypium: 542 run, 542 pass, failure/error/ignore 0, report code 0, TestFinished ResultCode 0, task 8588ms.

## Coverage and checks

29 actual post-change AppIconButton expressions extracted from all 16 files, preserving icon, resource label, tint and disabled condition; only callbacks replaced with local counter. source-controls.json maps every expression to original callback/file. Two dynamic expressions rendered as both login and retry; DM sending rendered false and true: 32 variants. These are isolated control rendering copies, not full acceptance of all 16 business pages.

32 gallery captures: audit-{320-1.75-light-zh,320-1.75-dark-en,440-1-light-zh,440-1-dark-en}-group{0..7}.jpeg/json. Four controls per group. All 128 hierarchy/pixel checks pass: transparent #00000000, centered x640, 176x176px at320 and128x128px at440 (44vp), expected light pink #B32664/dark pink #F28AB7 stroke pixels present. Video retry white; disabled DM native enabled=false. Long diagnostic filenames can truncate; these are fixture headings, not production labels.

Manual image inspection: all8 320/light/zh groups (all32 variants), dark/320/en groups0/1/5, light/440/zh group6; all9 real-container representative captures; probe-after-probe-video. Other gallery cases additionally received hierarchy/pixel checks, not full manual image review.

Real unchanged production containers with in-memory state, no business callback taps:
- feed-320-1.75-light-zh-auth.jpeg — actual HomeFeedListView, inactive independent timeline, pagination login + retry.
- feed-320-1.75-light-zh-non-auth.jpeg — pagination retry only.
- feed-440-1-dark-en-auth.jpeg — same dark English.
- profile-320-1.75-light-zh-both-errors.jpeg — actual ProfileContent, both profile/posts errors.
- replies-320-1.75-light-zh-auth.jpeg / replies-320-1.75-light-zh-non-auth.jpeg — actual CommentRepliesView auth/retry.
- replies-440-1-dark-en-non-auth.jpeg — same dark English.
- search-320-1.75-light-zh-initial.jpeg / search-320-1.75-light-zh-page.jpeg — actual SearchTabView initial/pagination failures.

Gallery taps: 31 enabled variants each increment exactly once; one disabled DM variant increments zero. Per-tap hierarchies audit-groupN-after-audit-*.json, final screenshots audit-groupN-after-taps.jpeg.
Common probe: LOGIN A1, REFRESH R1, glass G1, disabled D0, loading L0, parent P0. Video white retry V1, exclusive single/double parent gesture S0. Positive controls blank parent P1, blank video parent S1, proving parent handlers live. Metadata results.json and positive-events.json; probe-after-probe-video.jpeg and probe-video-parent-positive.jpeg.

59 synthetic JPEGs total in evidence root. All safe synthetic content; production home screenshot/hierarchy kept separately in /tmp/weibo-29-icon-actions-device-private and MUST NOT be copied into evidence/repo.

## Restoration and boundaries

scripts/ui-spec-fixtures/Index.ets byte-identical to its pre-task original. Both testability originals byte-identical to baseline; git status for fixture/testability paths clean. No temporary production copy created, production sources untouched by verifier. Ordinary final test package rebuilt after restoration. No persistent settings saved or credentials/account operations performed; overrides were runtime/in-memory only, removed by process restart. Final EntryAbility launched and aa dump confirms FOREGROUND, fixture title absent. restoration.log records this.

Not verified: spoken screen reader output (resource labels preserved/source-checked only), true hardware/material, arbitrary user-photo background contrast, real auth/retry/network/API success, entire page layouts for non-representative12 views, production video playback/fullscreen lifecycle. Video parent gesture probe uses same Exclusive TapGesture2/TapGesture1 pattern with real common control, not a playback-success claim.
