# GitHub releases

Each ordinary push to `ClaweOfTheWild/Wild` `main` publishes one GitHub release
for the pushed tip. This includes direct pushes and pushes from PR merges.
Closing an unmerged PR does nothing. Other branches, tag pushes, ref creation
and deletion, and force pushes do not publish. There is no historical
backfill, manual dispatch, addon packaging, or `Wild.toc` update.

## Version and notes

For a PR merge, use zero or one of these labels:

| Label | Color | Bump from `0.0.10` |
| --- | --- | --- |
| `release:major` | Purple (`8957E5`) | `1.0.0` |
| `release:minor` | Blue (`0075CA`) | `0.1.0` |
| `release:patch` | Green (`2DA44E`) | `0.0.11` |
| No bump label | Not applicable | `0.0.11` |

Multiple bump labels fail before a version is reserved. Other labels do not
change the default patch bump. Direct pushes use the patch default. Major and
minor reset lower components; there is no pre-1.0 downgrade.

The baseline is the highest existing canonical `X.Y.Z` tag, compared numerically
across every API page. It is not the latest release, tag creation date, or TOC
version. Tags with a `v` prefix, prerelease/build suffix, or leading zero are
ignored. No valid tags is an error, not permission to start over at zero.

The release title and tag are exactly `X.Y.Z`, without `v`. The publisher looks
up the pushed commit in GitHub. It uses a PR only if GitHub reports that it
merged into this repository's `main` at that exact commit.

For a matched PR, the release body contains the title and complete
description. An absent or empty description leaves only the title. For a direct
push, it contains the commit summaries GitHub supplied and a link to the full
push comparison. Text remains data. The tag points to the push's commit SHA.
It does not follow a later `main` tip or use the contributor's PR head.

## Trust and permissions

The publisher runs only after a push to the owning repository's `main`.
Checkout uses the exact push SHA (`github.sha`), not a mutable branch name,
fork branch, or PR test ref. The publisher checks that the push payload
matches this SHA. It reads notes from JSON and does not execute them.

Only the publishing job has `contents: write` for tags and releases and
`pull-requests: read` for the metadata lookup. Its token is passed only to
the publishing step; checkout does not persist credentials. PR checks use
`contents: read`, no publishing token, and a fake HTTP API.

This is a scoped exception to the MSX GitHub App-token default: this single-repo
publisher uses the built-in `GITHUB_TOKEN`, needs no App secrets or PAT, and does
not need downstream release/tag workflows. Events created with that token do
not start ordinary downstream Actions workflows. Revisit an installation token
if that requirement changes. Repository rules must allow Actions to create
numeric tags and releases; the workflow never bypasses rules or changes access.

## Queue and recovery

All release runs share `wild-github-release` with `queue: max` and
`cancel-in-progress: false`. GitHub retains up to 100 pending runs instead of
replacing the pending run on each push. Processing order follows entry into the
queue, not necessarily push time. Versions follow processing order, while
every version still targets its own pushed commit.

GitHub cancels arrivals beyond that queue limit. Monitor failed/canceled runs
and use **Re-run all jobs** on the original run after the backlog drains.
There is no scheduled recovery or silent historical sweep. A failed run does
not stop later queued pushes from publishing.

The first successful reservation creates a numeric annotated tag with the exact
commit and release notes. The workflow then creates the release. Ref creation
is atomic. A competing writer causes an explicit failure instead of replacing
a tag.

For network, rate-limit, permission, or service failures, resolve the cause and
rerun the original run. The publisher reuses a reserved version and its notes
after a lost API response, an edit to the PR, or a later release. An already
matching release makes no changes. An older retry uses GitHub's `legacy`
latest-selection behavior rather than forcing itself to become the latest release.

Do not move or delete reservation tags. A foreign tag, mismatched release
content, or ambiguous ownership fails without changing existing data.
Investigate these conflicts before retrying. If conflicting labels stop a run
before reservation, correct the labels on the PR and rerun. After reservation,
edits do not change the publication. Never delete tags to bypass an ownership error.

## Developer checks

PowerShell 7.4+, Python, and Go are needed only for development, not the addon.
Install the test tools, then run the same check command as CI:

```powershell
Install-PSResource -Name Pester -Version '[6.1.0,7.0.0)' -TrustRepository
Install-PSResource -Name PSScriptAnalyzer -Version '[1.25.0,2.0.0)' -TrustRepository
python -m pip install -r .github/requirements-release-tests.txt
./.github/scripts/Test-Release.ps1
```

The tests mock every publishing HTTP request. They do not create live tags or
releases. Checks include Pester, parsed workflow contracts, PSScriptAnalyzer,
yamllint, actionlint, and offline zizmor.

Actionlint 1.7.12 does not recognize the `queue` key in `release.yml`. The
Python workflow test validates the complete concurrency mapping. All other
actionlint checks remain enabled.

External actions use verified commit pins. Dependabot proposes weekly updates
with a deliberate seven-day cooldown.

## References

- [GitHub concurrency and its queue limit](https://docs.github.com/en/actions/how-tos/write-workflows/choose-when-workflows-run/control-workflow-concurrency)
- [Pull requests associated with a commit](https://docs.github.com/en/rest/commits/commits#list-pull-requests-associated-with-a-commit)
- [Token-triggered workflow behavior](https://docs.github.com/en/actions/how-tos/write-workflows/choose-when-workflows-run/trigger-a-workflow#triggering-a-workflow-from-a-workflow)
- [Scoped implementation and token exception](https://github.com/ClaweOfTheWild/Wild/issues/21)
