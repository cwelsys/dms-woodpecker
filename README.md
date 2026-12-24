# Woodpecker

Live [Woodpecker CI](https://woodpecker-ci.org) pipeline runs in the [dux-shell](https://github.com/duxlabs-dev/dux-shell) bar.

![screenshot](assets/screenshot.png)

- The pill is hidden while nothing runs. During a run it can show a pecking woodpecker with the repo, current step and elapsed time.
- A failed run stays in the bar, across restarts, until you middle-click the pill or use the dismiss button in the popout.
- The popout lists active runs with their steps, grouped by workflow when a pipeline has several (matrix builds show their matrix value). It also shows the latest run of each kind per repo. Click a run to open it in Woodpecker.

Updates come from Woodpecker's own event stream (`/api/stream/events`), so there is no polling and no webhook to set up. Recent runs are fetched once per connection to catch up on anything missed.

## Install

```sh
git clone https://github.com/cwelsys/dms-woodpecker ~/.config/dms/plugins/woodpecker
```

Then enable it in the shell's plugin settings and add it to your bar.

## Setup

Needs `bash`, `curl` and `jq`. In the plugin settings, set:

- **Server URL**, for example `https://ci.example.com`
- **Token Command**, a shell command that prints your personal access token, for example `gopass show -o tokens/woodpecker`

The bird, repo name, step and elapsed time can each be turned off, down to just the bird.

Only the command is saved. The token is never written to disk or passed as a process argument.

## Contributing

PRs are open.

## Credits

The woodpecker and its pecking animation come from [Woodpecker CI](https://github.com/woodpecker-ci/woodpecker), licensed under Apache 2.0 (see `assets/LICENSE.woodpecker`).
