# Journey

The Journey screen tracks how long you've been with each partner and turns
that time into a small collection of badges. It's reached from the trophy
icon in the dashboard app bar (`/journey`) or the trophy on a partner's
profile (`/partner/:id/journey`).

Everything is derived from the partner's **anniversary** date — there is no
new table. A partner with no anniversary set is prompted to add one.

## Days together

`daysTogether(anniversary, now)` counts whole days with the anniversary day
itself as day 1 (date-only, so the number doesn't wobble as the clock moves
through the day). The same helper backs the dashboard's anniversary-day line,
so the count is consistent everywhere.

## Badges

Two collections, computed live in `lib/src/models/journey.dart` (pure Dart,
unit-tested):

- **Milestones** — period badges earned once enough calendar time has passed:
  1 month, 3 months, 6 months, then 1, 3, 5, and 10 years. Each unlocks on the
  true calendar date (`addMonths`, clamping short months), not on day-30
  arithmetic. The detail screen also shows the next milestone with a progress
  bar.
- **Months Cleared · {year}** — twelve calendar-month badges (Jan–Dec) for the
  **current year**. A month clears once a full instance of it has elapsed
  within the relationship — it both started on/after the anniversary and ended
  on/before today. The grid resets each January.

## Hub vs detail

- **Hub** (`/journey`) lists every partner with an anniversary, longest
  together first, each card showing days together, milestone/month counts, and
  the next milestone. Partners without an anniversary are gathered at the
  bottom with a link to set one.
- **Detail** (`/partner/:id/journey`) is per partner: a large days counter,
  the next-milestone progress card, the month grid, then the milestone badges.
