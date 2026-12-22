# Spinel canary

At minute 17 each hour, compare RubySpins’ Spinel fork with a trial merge of
matz/spinel on Ubuntu x64 and arm64. Each build feeds the native checks in
[matrix.yml](matrix.yml). Unchanged completed inputs skip. Interrupted jobs retry.
A fallback at minute 47 checks for a missed run. It skips when a scheduled
run completed in the past 45 minutes. Both schedules can be delayed.

Use **Actions → Hourly compatibility** to rerun. A fork SHA alone selects the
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

Check changes with `ruby test.rb` and `actionlint`. Schedule health flags a
three-hour gap in completed runs. It rechecks after each scheduled run. Both workflows depend on GitHub Actions.
