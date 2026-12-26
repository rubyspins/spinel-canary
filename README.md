# Spinel canary

Tests a Spinel commit against the Ruby Spins projects on Ubuntu x64 and arm64, before the
gems see it. [matrix.yml](matrix.yml) lists every project, its checks and the Spinel it follows.
Nothing here is scheduled, and nothing here merges, tags or releases.

Run **Actions → Spinel compatibility**, or:

```sh
gh workflow run compatibility.yml -R rubyspins/spinel-canary -f spinel=COMMIT
```

| Input | Default | |
| --- | --- | --- |
| `spinel` | `edge` | A commit of [rubyspins/spinel](https://github.com/rubyspins/spinel), `edge`, or a matz/spinel release such as `2026.12.22.1` |
| `channel` | `edge` | Projects to test: `edge`, `stable`, `app`, `none` or `all` |
| `upstream` | | A matz/spinel commit to merge in first |
| `gems` | | Project commits other than the default branch: `{"spinoff":"SHA"}` |

The run's summary lists what failed. `rubyspins/spinel`'s `edge` branch moves only to a commit
whose `edge` run passed. Campfire is an app: test it with the `app` channel, which never blocks `edge`.

To repeat one project's checks in Podman, on the failed job's architecture:
`ruby local.rb SPINEL_SHA PROJECT PROJECT_SHA`. The Garage check runs only in CI.

**Historical regressions** checks that four old compiler bugs are still caught.
Check changes with `ruby test.rb` and `actionlint`.
