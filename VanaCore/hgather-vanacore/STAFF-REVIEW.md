# HGather 2.3.3-review — automatic missing-item valuation and gathering statistics

This is a review candidate, not a claim of CatsEyeXI staff approval. The installed addon was not replaced when this ZIP was built.

## Requested behavior

This revision adds display-only item-share percentages to gathering/fishing, and tool-break percentages to HELM.
Item share uses recorded quantities across the current activity, including unpriced items and name aliases. Split Vendor/AH
rows share the same item percentage. It does not present these as monster drop rates, and Hunt does not show them.
There are no additional requests or gameplay actions for these statistics.
Long lists use an explicit scrolling area with a visible overflow scrollbar and separate per-tab scroll positions.
This display change adds no network requests or gameplay actions.
Settings now includes a per-character Vendor cutoff slider from 0 to 10,000 gil (default 500). Changes commit on release
and recalculate existing recorded rewards from bundled/cached metadata without additional HTTP requests. Zero disables
the cutoff; normal Vendor-versus-market comparisons remain. Manual prices and one-gil item overrides are retained.

When a gathering, fishing or hunting result records an item with no configured price, queue a public website lookup by item ID. Recalculate the existing run's estimated loot value when the result arrives. Previously recorded unpriced rewards are also checked after loading. Hunt continues to require Hunt as the selected tab; minimizing its display does not stop tracking.

No farming, targeting, movement, combat, bidding, buying, selling, lotting, passing or inventory actions are added. Price lookup code does not issue game commands or send game packets. Original tracking observes incoming/outgoing events; packet-based fishing remains read-only.

## Network behavior

- Native `vana.http.get` asynchronous callbacks; no shell, external executable or blocking network operation.
- Only HTTPS GET requests to `catseyexi.com`. Redirect following is disabled; no credentials, cookies, character names, inventory contents or run records are sent. URLs contain an item ID and the single/stack selector only.
- `https://catseyexi.com/api/item/<id>/auction?stack=0`
- `https://catseyexi.com/api/item/<id>/auction?stack=1` for stackable items.
- Optional `https://catseyexi.com/item/<id>` only if VanaCore's server-derived `base_sell` is missing.
- One in-flight request per addon instance. At least five seconds after each response before another request. Normally two requests per newly priced stackable item, one for unstackable items; the optional Vendor page adds one request.
- Twenty-second operation timeout, twenty-five-second overall limit, two-MiB response limit, normal TLS certificate validation.
- Successful prices are stored per character and reused; repeated acquisitions do not refresh them. Existing configured prices are not proactively queried. No scheduled full-market scan exists.
- Errors defer the entire request queue by at least sixty seconds. HTTP 401/403 defer it for twenty-four hours. Numeric and HTTP-date `Retry-After` headers are honored. Global pause and per-item failure times survive addon reloads.
- Per-item retry delays are sixty seconds, then five minutes, then twenty-four hours from the third failure onward. A successful lookup clears that item's failure record. Lookup failures remain unpriced, rather than being treated as empty sales histories.
- Disabling cancels the active request. Character changes and unload cancel it and discard stale callbacks. Timing is per running addon instance; multiple game clients do not share one network limiter.

## Valuation rules

Use up to the latest five completed single sales and independently the latest five completed stack sales, ordered by sale timestamp; use fewer when fewer exist. Ignore current listings and the all-history displayed average.

Vendor and stack size come from VanaCore's locally bundled server item metadata; the Vendor page is the fallback when that metadata is absent. Force Vendor valuation only when the single average and stack average per item are both below the configured cutoff (500 gil by default) (single average alone for unstackable items). Otherwise use the better Vendor/single value for leftovers, and better Vendor/whole-stack value for complete stacks. Confirmed empty stack histories use a labeled single-price fallback. Existing one-gil overrides remain configured and therefore never trigger lookups.

Acquisitions are pooled by item ID, including name aliases. Cached fetched records include averages, available sale counts, selected price sources, Vendor source and a timestamp. Counts, rewards, UI state and elapsed run time are not replaced by fetching prices. Manual price values set during an active lookup remain intact.

## Controls and code map

Automatic fetching is ON by default in this review candidate. `/hgather autofetch off` disables it; `/hgather autofetch on` enables it; `/hgather autofetch` reports its setting. Existing manual `/hgather price name:gil` and `/hgather stackprice name:gil` remain available.

- `autoprice.lua`: queue, HTTP, parsing, last-five averages, valuation selection, persistence and backoff.
- `model.lua`: acquisition hook, fetched alias/price records and current-run valuation.
- `hgather-vanacore.lua`: lifecycle, character isolation, native HTTP wiring and command switch.
- `view.lua`: current UI, including minimized bar and separate saved positions; no network code.
- `tests/test_autoprice.lua`: self-contained mocked HTTP tests. Run from the addon directory with LuaJIT: `luajit tests/test_autoprice.lua`.

## Verification and limits

LuaJIT syntax checks and mocked tests passed for acquisition triggering, one-at-a-time requests, minimum spacing, latest-five selection, fewer/empty histories, Vendor HTML fallback, stack/remainder valuation, cached reloads, rate-limit backoff across reloads, malformed responses, disabling/cancellation and character isolation. Existing migration, packet tracking, UI and pricing regression tests also passed against this candidate.

HTTP responses and native game APIs were mocked in tests. This candidate has not been live-tested in game or approved by staff. Its API usage was checked against the local VanaCore addon documentation, including `17-http-and-websockets.md` and `04-game-data.md` on `main` commit `91a4116ad146d5d505119f000d8d515d721172a8`.

Policy reference: https://catseyexi.com/addon-policy . Staff classification is requested for the complete addon and its automatic public-site lookup behavior.
