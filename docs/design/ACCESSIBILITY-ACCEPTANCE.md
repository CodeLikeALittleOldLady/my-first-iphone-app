# Accessibility acceptance criteria — agreed baseline

These are testable project criteria, not an assertion that concept images conform or a guarantee of Apple approval. Applies to main grid, calendar, viewer, group selection, Settings, onboarding, warnings, cleanup and recovery.

- [ ] At all supported Dynamic Type sizes, including largest accessibility sizes on smallest supported iPhone, no essential text truncates/overlaps and all actions remain reachable. Content scrolls clear of persistent buttons.
- [ ] Interactive hit areas are at least 44 x 44 points, including dates, arrows, gear, filmstrip actions, Close and Undo; adjacent targets do not overlap.
- [ ] Normal text meets the project's 4.5:1 contrast target. Flags, selection, progress and errors convey meaning without color alone.
- [ ] VoiceOver announces photo date, position, mode/flag state; groups announce size and none/partial/all selection; calendar dates announce month/day and relevant status/count.
- [ ] Flagging never advances photo or moves focus. Queue unflag retains visible photo and accessible Flag again until navigation. Calendar closes with predictable focus restoration.
- [ ] Browsing, zooming, panning and selection can be completed with supported assistive controls without dependence only on pinch/swipe. Verify VoiceOver, Voice Control and Switch Control.
- [ ] Partial group indicator uses minus and spoken count; full selection uses check and spoken count. Counts always represent photos. Tap partial selects rest; tap full clears.
- [ ] Bulk Undo has no countdown, survives browsing and restart, and reverses only changed flags from latest bulk operation. Verify closure, interruption, relaunch and next-action invalidation. Make Undo discoverable after return.
- [ ] Reviewed dates keep completion when additions arrive. New marker is visible and spoken. Review new photos opens additions and clears their marker on entry; further arrivals retain a new marker. No repeated Finish requirement.
- [ ] Significant progress/error/result changes are announced without focus theft or noisy per-item announcements. Failed status checks end in actionable recovery, not an indefinite spinner.
- [ ] Deletion confirmation exposes selected count, backup status and consequences, with accessible cancellation. Unknown outcome is never announced as successful deletion. No blind repeat-delete action.
- [ ] Confirm functionality with Bold Text, Increase Contrast, Differentiate Without Color and Reduce Motion. Define appearance behavior and measure contrast in supported variants.

Record tested device, OS, text size, assistive setting, scenario, result and failures. Generated screenshots are design evidence only. Official guidance links remain in USABILITY-ACCESSIBILITY-REVIEW.md; recheck current requirements before submission.
