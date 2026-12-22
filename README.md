# Spinel canary

At minute 17 of every even UTC hour, compare RubySpins’ Spinel fork with a trial merge of
matz/spinel on Ubuntu x64 and arm64. Each build feeds the native checks in
[matrix.yml](matrix.yml). Unchanged completed inputs skip. Interrupted jobs retry.

Use **Actions → Spinel compatibility** to rerun. A fork SHA alone selects the
three historical downstream projects. An upstream SHA selects a trial merge
against current projects. Both modes are read-only. Historical regressions
checks four fixed revisions separately. Issues contain reproduction commands
for Podman. Use the same architecture as the failed job. The Garage check
requires Podman on the host and runs in CI, outside the local container.

## Rollout

The default is report-only. To enable proposals, install a private GitHub App
on rubyspins/spinel and the eleven projects with a pin in the matrix. Grant
Contents, Pull requests and Workflows write access. Set repository variable
`CANARY_APP_ID` and secret `CANARY_PRIVATE_KEY` here. The App is used only by
the publisher. The workflow token manages issues and the `canary-state` branch.

Proposals require 48 hours of observation, two distinct passing candidate
matrices with green baselines and a passing historical replay on main.
Review the rolling fork PR first. Daily pin PRs use the actual tested fork
commit. The manual repin option bypasses only the daily interval.
All merges and releases stay manual.

Check changes with `ruby test.rb` and `actionlint`.
Schedule health checks hourly at minute 47 and after scheduled runs. It alerts
after five hours without a completed scheduled comparison. Manual runs do not
clear the alert. GitHub can delay both schedules.

## External scheduling

The optional [Cloudflare Worker](scheduler/worker.mjs) dispatches the comparison
every two hours and the watchdog hourly. It has no HTTP route. GitHub still
runs the checks and its hourly watchdog remains a backup.

1. Merge the workflow changes first. From `scheduler/`, run
   `node --test worker.test.mjs` and confirm the target with `wrangler whoami`.
2. Use a dedicated GitHub identity with a fine-grained token for this repository
   only, with Actions write access. This permits dispatching other workflows in
   this repository too. Set an expiry reminder. Keep it separate from the PR App.
3. Run `wrangler deploy` and immediately run `wrangler secret put DISPATCH_TOKEN`
   using the interactive prompt. Check the first watchdog dispatch in Actions.
4. Set repository variable `CANARY_TIMER_ACTOR` to the exact GitHub login of the
   token owner. This switches comparisons and alert tracking to the Worker.
   Verify an **External compatibility timer** run on main and the next
   **Schedule health** result. Allow for Cron Trigger propagation.

To roll back, remove the variable to restore GitHub scheduling, then remove the
Worker and revoke its token. Ordinary manual runs never count as timer runs.
