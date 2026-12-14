# HGather — native VanaCore

Version 2.3.3-review includes configurable Vendor cutoff pricing, automatic missing-price lookups, gathering statistics and scrolling lists.
See `STAFF-REVIEW.md` for the exact network behavior, controls and verification limits.
See [CHANGELOG.md](CHANGELOG.md) for release history and recent changes.

Native gathering journal using `vana.on`, `vana.game`, `vana.gamedata`, `vana.settings`, and `vana.imgui`.
The Aurora drawing kit and fonts are the ones used by the installed VanaCore Party Finder / Clawmark family.

## First switch from Ashita HGather

In the game, in this order:

```
/hgather save
/addon unload hgather
/addon load hgather-vanacore
```

Do not run both versions. The native addon refuses to start its tracker while the old `hgather` is loaded.
If that happens, unload the old addon and run `/addon reload hgather-vanacore`.

The first native load for a character reads that character's latest
`config/addons/hgather/<Name>_<ID>/settings.lua`. It imports all seven modes' saved counts and rewards,
digging skill, tool costs and configured prices. It does not modify or delete the old settings.
Import happens once per character; subsequent native reloads preserve the native run instead of reimporting old data.

Native settings and runs: `settings/addons/hgather-vanacore/<Character>/settings.json`.
The journal automatically grows and shrinks to fit each tab as rewards change, including stack-detail rows.
It moves upward when needed to remain on screen. Lists taller than the screen retain scrolling.
Use the mouse wheel over a long list or drag its visible scrollbar. Each tab keeps its own scroll position while loaded;
the header, activity buttons and total/gil-per-hour footer stay outside the scrolling area.
The header minimize button collapses the journal into a slim movable bar with the active tab, total value and gil/hour.
Use the bar's plus button to restore it, or `/hgather minimize` and `/hgather restore`.
Tracking continues while minimized, including Hunt when Hunt is the selected tab. Minimized state is saved per character.
The minimized bar and full journal remember separate screen positions; moving or expanding one does not move the other.
Runs save on results, periodically while loaded, at unload, and through VanaCore's character-store lifecycle.

## Commands

- `/hgather` or `/hgather edit`: settings panel.
- `/hgather show` / `/hgather hide`: show/hide the journal; tracking continues.
- `/hgather dig`, `harvest`, `excavate`, `log`, `mine`, `fish`, `hunt`: select a tab.
- `/hgather save`: save the current character's native run.
- `/hgather reload`: reload native settings from disk. Unsaved edits are replaced.
- `/hgather report`: print the selected mode's counts and total value.
- `/hgather price item name:gil`: change a per-item value.
- `/hgather stackprice item name:gil`: set the price of one whole stack, separately from singles.
- `/hgather prices`: load an updated price dataset without resetting the run.
- `/hgather autofetch on|off`: enable/disable automatic missing-price lookups (ON by default in this review build).
- `/hgather scale 1.2`: size from 0.65 to 2.0.
- `/hgather clear <mode>`: explicitly clear only that mode.
- `/hgather clear all`: explicitly clear all runs. Nothing resets just because the addon loads.

Settings provide scale, opacity, Aurora/Ranger/Harvest colors, and subtraction of greens/broken-tool costs.
Drag the panel's empty header/background to move it. Long item lists scroll while the header and total stay visible.

## Tracking

Gathering and fishing item rows show **Item share**: that item ID's recorded quantity divided by all recorded item quantities
for the selected activity. This includes unpriced items and pools name aliases. When one item appears under both Vendor and
Auction House, both rows show the same whole-item share. This describes the composition of your collected items, not the
chance per attempt or a server drop-table probability. Hunt does not display these percentages.

HELM's Tools broken row also shows broken tools divided by attempts, with 0% before any attempts.
Statistics use the existing run and do not reset counts or change valuation. Inspired by the gathering percentages in
https://github.com/jolting32/HGather (reviewed at commit `54dc3da900df4f12a6656f77243461696db5d1e9`).

- Digging and HELM: native outgoing action events establish the attempt; incoming result text records its outcome.
  Item-use targets are resolved with native game APIs. Results do not depend on the visible tab.
- Fishing: read-only incoming 0x027 results supply item ID and quantity; 0x036 supplies failures and 0x043 supplies
  monsters/chests. Own-character filtering, quantity checks, and packet duplicate detection prevent common miscounts.
  An inventory-full release is not counted as a kept fish. Fishing works with another tab selected or the panel hidden.
  A chat fallback exists for zones missing from the source-derived fishing-message table.
- Hunting: own-character loot, gil, kills and steals while the Hunting tab is selected.

Prices use up to the last five single sales and, independently, up to the last five whole-stack sales.
Fewer than five sales use the available sales. Stack sizes come from CatsEyeXI item IDs.
Complete stacks are valued at the stack rate; leftover singles use the better single-sale/Vendor value.
Settings includes a Vendor cutoff slider (0–10,000 gil, default 500), saved per character and applied on release.
Changing it immediately revalues recorded rewards from bundled/cached market metadata without new HTTP requests or
resetting the run. Zero disables the cutoff rule. Manual single/stack values and the four one-gil overrides remain intact.
Vendor is forced when both single and stack-per-item market averages are below the configured cutoff. Otherwise Vendor is still
used where it beats the applicable market sale price. If stack history is empty or a stack lookup is unavailable,
a clearly labeled single-price fallback is used. Failed lookups are retained separately from confirmed empty history
in the price audit. The four user-requested 1-gil item overrides remain in place.
Vendor values are verified website values where collected, with remaining values from CatsEyeXI's
`sql/item_basic.sql` BaseSell field at the source commit cited below. All collected website Vendor values matched it.
Aliases map to one item ID and share stack counts. Vendor/Auction House are separate; genuinely unpriced items get their own clearly labeled
section instead of being presented as priced auction items. This review build queues public-site GET requests for
unpriced acquired items, caches successful single/stack prices per character, and immediately recalculates recorded rewards.
It waits at least five seconds between requests, with persistent backoff on errors. Existing configured items are not
automatically refreshed. Tracking and the display continue while a lookup is pending; failed lookups remain unpriced.
An item may appear in both sections when its full stacks and leftover singles have different price sources.
Price updates are revisioned: reloading a new dataset refreshes configured values without replacing any run counts.

## Attribution and verification

Original HGather: Hastega, https://github.com/SlowedHaste/HGather.
Native drawing kit copied unchanged from the user's installed `clawmark-vanacore/ui.lua`, itself derived from Party Finder.
Bundled Inter and Rajdhani fonts retain their included license files.
Packet layout and fishing message bases were checked against CatsEyeXI `base` commit
`314deaf03465f2b24b6a1e4e73a016ca036f1084`; native API documentation checked in the local VanaCore source.
LuaJIT compilation, migration, event, packet, and renderer smoke tests passed. Live in-game visual/catch verification
still requires loading the native addon in VanaCore.
