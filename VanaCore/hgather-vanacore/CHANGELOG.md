# Changelog

All dates below are December 14, 2026 (America/Chicago). These are addon releases and development history, not statements of CatsEyeXI staff approval.

## 2.3.3-review — Configurable Vendor cutoff

- Added a per-character Vendor cutoff slider to Settings: 0–10,000 gil, default 500. Changes apply and save on release.
- Zero disables the cutoff rule; Vendor still applies when it pays better than the relevant market sale value.
- Changing the cutoff immediately revalues recorded rewards from bundled/cached single and stack averages, without fetching prices again or resetting the run.
- Preserved explicit manual single/stack values and the four one-gil item overrides.
- Added bundled Vendor metadata and shared the pricing policy between stored values and automatic lookups.
- Added regression tests for threshold changes, boundaries, manual overrides, stacks, singles and settings commit behavior.

## 2.3.2-review — Scrollable lists

- Made long lists explicitly scrollable with mouse-wheel support and a visible scrollbar when content exceeds the available height.
- Gave each activity its own scroll position while loaded.
- Kept the header, activity tabs and total/gil-per-hour footer outside the scrolling area.
- Preserved automatic sizing for short lists and added overflow/sizing regression checks.

## 2.3.1-review — Gathering statistics

- Added item-share percentages to digging, HELM and fishing: an item ID's quantity divided by all recorded item quantities for that activity.
- Included unpriced items and pooled aliases. Vendor/Auction House splits show the same whole-item share.
- Added tool-break percentages to HELM, with safe handling before any attempts.
- Kept these percentages off Hunt: they describe collected-item composition, not monster drop probabilities.
- Added statistics tests. Inspired by the gathering percentages in [jolting32/HGather](https://github.com/jolting32/HGather), reviewed at commit `54dc3da900df4f12a6656f77243461696db5d1e9`.

## 2.3.0-review — Automatic missing-item prices

- Added queued public CatsEyeXI website lookups when an acquired item has no configured price, including unpriced rewards already recorded in a saved run.
- Averaged up to the latest five completed single sales and independently up to the latest five completed stack sales.
- Cached successful price records per character and immediately revalued existing rewards.
- Used asynchronous, sequential HTTPS GETs, at least five seconds between requests, bounded response sizes/timeouts, and persistent failure/rate-limit backoff with Retry-After support.
- Added cancellation and stale-response protection for disabling, unloading and character changes.
- Added `/hgather autofetch on|off`, automated mocked tests and staff review documentation.

## Native development before 2.3.0

These changes were implemented locally before the first published GitHub release:

- Ported the original Ashita HGather to native VanaCore APIs and UI, preserving per-character settings and recorded runs during migration.
- Added distinct Vendor, Auction House and unpriced sections, plus separate single/whole-stack valuation for complete stacks and leftovers.
- Added packet-based fishing result tracking, retaining catch quantities and rejecting duplicate results.
- Made window sizing follow each activity's content and committed scale-slider changes only on release.
- Added a slim minimized bar with total value, gil/hour and Hunt kills; Hunt continues tracking while minimized when selected.
- Improved minimized-bar text and spacing, and stored separate positions for the bar and expanded journal.
- Fixed Hunt gil parsing and retained reload-safe run persistence.

Original HGather attribution: Hastega. See README.md and the bundled font license files for attribution details.
