# ResponsiveContent native verification

Environment: original API26 HarmonyOS emulator 127.0.0.1:5555 only. Device 5559 was not used. HDC fallback followed device-interaction skill. Synthetic evidence only; production foreground artifacts remain separately private.

## Geometry

8/8 ruler captures passed native GridRow/GridCol bounds, tolerance 2 physical pixels. Full-window 599/600/839/840vp selects span/offset 12/0,10/1,10/1,8/2 respectively. Actual HdsSideBar embeds at840/1000vp and actual AppSheet at600/840vp passed local-host centering formula (16vp grid gutter), rather than assuming full-screen centering.

50/50 caller scenes passed native column geometry and all visible native Button/TextInput/TextArea/Toggle/Checkbox/Select bounds checks (zero controlsOverflow). These comprise all21 callers at600/light/Chinese/font1 and840/dark/English/font1, plus8 representatives: compose320/font1.75/dark/English; notifications320/font1.75/light/Chinese; settings320/font1.75/dark/English; mine440/font1.3/light/Chinese; sidebar-home840/font1.3/dark/English; sidebar-home1000/font1.75/light/Chinese; replies-sheet600/font1.3/light/Chinese; replies-sheet840/font1.75/dark/English. Total58 screenshots and58 matching hierarchy JSON; exact names in final-synthetic-screenshots.json.

Manually inspected11 representative captures: ruler sidebar840; compose600; feed600; mine600; thread600; notifications320; replies-sheet840; settings840; profile-page840; sidebar-home840; compose320. Visible synthetic home post, notification card, profile actions, compose editor/attachment/toolbar, DM input and settings rows stayed inside centered columns. Other captures received native geometry/control-boundary checks rather than exhaustive pixel inspection.

## Injection and limits

9 original safe views and12 temporary presentation copies were used; pages-copy-boundaries.json records exact lifecycle stubs, VM injection and Web about:blank boundary. Real production ResponsiveContent was used throughout. Representative actual cards/rows/editor/controls were populated in memory. ERROR-state pages prove caller layout, not populated lists or business/API success. Login Web was blank; no real credentials, account switch/logout, publishing, message or network-write actions were exercised. Native HdsSideBar and AppSheet hosts were real, but entire production HdsNavigation/router stack and sidebar selection actions were not accepted by these fixtures. Continuous physical window resizing, every content/state/scroll position, screenreader, real hardware and API23 remain unverified. No exhaustive width/font/language/theme Cartesian matrix was attempted. Screenshots alone do not establish arbitrary photo-background contrast or native sidebar icon tint correctness.

## Builds and ordinary tests

Parent production assembleHap: BUILD SUCCESSFUL29.223s. Ruler testHAP5.456s; page fixture testHAP22.270s. After fresh testability restoration, ordinary testHAP BUILD SUCCESSFUL9.253s. Installed that ordinary HAP and executed full OpenHarmonyTestRunner:569 run,569 Pass,0 Failure,0 Error,0 Ignore,ResultCode0,taskconsuming8216ms. Logs are listed in copy-safe-support-files.json.

## Restoration

Both actual testability files match this task fresh backup byte-for-byte; both scripts/ui-spec-fixtures originals also match; all12 temporary view copies deleted. Production199 ETS hashes match pre-pages-build snapshot with zero drift. No production source or Git index was modified by this verifier. No persistent user setting saves were performed; fixture font/language/color/window values were runtime-only and production restart discarded them. Restored ordinary test HAP remains installed and EntryAbility was relaunched foreground; hierarchy confirms no fixture title. Private production screenshot/hierarchy live outside copy whitelist at /tmp/weibo-responsive-content-device-private/ and must not be copied into repository.
