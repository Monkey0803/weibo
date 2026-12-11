# Notification large-font verification

Original emulator127.0.0.1:5555/API26/PID68982. Device-interaction skill used via authorized hdc fallback. Verifier changed temporary testability only; no production source/index/account/network writes.

## Builds and final ordinary suite

Before test-only HAP22.736s; after test-only HAP5.110s; mixed-row test-only HAP18.659s. Production after HAP4.893s (parent). Final ordinary test HAP rebuilt after last fixture restoration:9.224s. Final Hypium563 run/563 pass, failure/error/ignore0; OHOS_REPORT_CODE0, ResultCode0, task8224ms. Other-thread tests added15 cases after the preceding548-pass package; actual current suite used, no old test snapshot restored. Exact validated563 HAP preserved/hash recorded, reinstalled after final visual retry without another source/build change. Opening-date fixture build21.490s; only one final runtime retry after a bounded UITest timeout.

## Before

Three synthetic captures: notifications-320-1.75-light-{zh,en}-before-target.jpeg and notifications-320-1.75-light-zh-before-missing.jpeg.
Chinese card right1216, name[352,1224][1048,1392], LIKE action orig[1064,1238][1653,1378] visibly overflows. English LIKE action orig[1064,1518][1726,1658], same overflow. Date original bounds stayed inside card and wrapped; English viewport bottom needed scroll. Body3/quote2 ellipsis was the intended existing policy, not a clipping defect. Bounds files before-zh-bounds.json and before-en-bounds.json.

## After layout/interaction

Actual production page rendering copied without layout changes, class renamed for testability, private opener changed to @Param solely to inject actual NotificationPostViewModel with local controlled repository, and test-only cardID added. Guest state avoids session/list network loads; openPost(), callbacks, list container, real common icons, resources and summary logic remain exact production code. No business callbacks replaced. Independent NavPathStack has no real destination loading. Controlled post response is synthetic.

15 main visual cases:320vp fonts1/1.3/1.75 including Chinese/light and English/dark;440 Chinese+English in light+dark (fonts1,1.3,1.75 representatives);599/600/839/840 at1.3;320/1.75 no-target/opening/missing. Two further440 controlled-click scenarios; one minimal320 after comparison; two mixed-list scenarios.

32 main structured after checks plus final opening-date check pass: all text origBounds horizontally inside textColumn; all avatar slots48vp; target arrow/no-target none/opening spinner states correct; all non-missing long ISO dates become fully visible naturally after ordinary scroll when needed. Minimal Chinese after column[352,1224][1048,2780], name[352,1224][1048,1392], action[352,1408][941,1548]. Name retains single-line ellipsis; complete action wraps below. English opening state naturally wraps 'liked your post' onto two lines without ellipsis.

44 extra geometry records pass: arrow18vp and loader32vp remain uncompressed; body height equals3 BODY lines, quote height equals2 SECONDARY lines plus original padding. Screenshot inspection confirms intended ellipses and full wrapped date, including after-320-1.75-dark-en-target-date-scroll0.jpeg.

Actual controlled openPost flow: target tap C1/O=fixture-target/N0; second tap while pending keeps C1; complete local repository response gives C1/Oempty/N1/D1 and restores arrow. No-target tap gives C0/Oempty/N0/D0. These verify real callback/state-machine behavior without a real API or destination-page claim. Evidence after-target-click-first/repeat/completed and after-no-target-click-first.jpeg/json.

Mixed list: unique synthetic LIKE-long, COMMENT-short, MENTION-long, missing fields rows; actual virtual list scrolled down/up in320/1.75 Chinese/light and English/dark. All4 rows observed, last fully reachable. No adjacency overlap, stable heights when revisited: Chinese1652/732/1292/420px, English1652/900/1292/420px; spacing32px=8vp. mixed-checks.json records frames and bounds. UITest prunes offscreen Text descendants; an initial probe incorrectly counted body as a new actor. Corrected actor identification and rerun passed; initial mixed-zh-scroll2..6 are diagnostics only.

Opening-state complete date explicitly supplemented: after-opening-retry-date.jpeg/json, active spinner preserved, full English action over two lines, date bounds=origBounds[352,2318][992,2654], full ISO in three lines. Independently captured snapshot first, then hierarchy succeeded; opening-date-result.json confirms. Earlier animated-state dumpLayout attempt hit bounded30s timeout; no spinner/production changes and no causal product conclusion.

## Evidence and boundaries

44 JPEGs total; canonical whitelist final-synthetic-screenshots.json contains37 (3 before/34 after). Five initial mixed-probe extra scroll frames and two duplicate opening setup frames are excluded from canonical pass evidence. All are synthetic and safe. Manually inspected14 canonical images: all3 before, minimal after,320dark target/date/opening,600dark,missing after,840dark,mixed zh/en lower rows,controlled completion, final opening-date screenshot. Other cases received hierarchy/event/geometry checks; not all37 manually reviewed.

Scope observation: unchanged ResponsiveContent has two thresholds600/840 but xs/sm/md/lg span mapping, so measured600 remains full width,840 enters10-column width. Card x599/600=34..1246,839=24..1256,840=133..1148. This existing global container/comment/spec discrepancy was reported, not modified; notification text stays bounded in each actual container.

First before install hit bounded30s timeout; same original emulator identity reverified and one retry installed successfully. One dumpLayout timed out after emitting saved-file result; saved JSON was recovered, missing English/missing captures then succeeded. No emulator restart, PIN/password/security or timeout-setting changes.

## Restoration

Both testability originals and both scripts fixtures compare byte-for-byte to fresh backups for all four phases; temporary NotificationFontFixture.ets deleted, relevant git status clean. Final ordinary test package rebuilt/executed after restoration, then exact same SHA256-validated package reinstalled after final read-only runtime retry; no additional build or suite was necessary. Runtime theme/font/locale/background/test state only; no persistent settings saves or credentials touched. Production EntryAbility force-stopped/relaunched, FOREGROUND and fixture-title absent in restoration.log. Production screenshot/hierarchy held separately /tmp/weibo-notification-font-device-private; MUST NOT copy into repo.

Not verified: spoken screen reader, real-device/material behavior, real API/post opening, real account/private data, physical window resizing/orientation beyond configured native-width fixture cases. Existing body3/quote2 truncation is intentionally retained.
