#Requires -Version 7.4
#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.1.0'; MaximumVersion = '6.*' }

[Diagnostics.CodeAnalysis.SuppressMessageAttribute(
    'PSUseDeclaredVarsMoreThanAssignments', '', Justification = 'Pester shares fixtures across lifecycle blocks.')]
param()

BeforeAll {
    $modulePath = Join-Path -Path $PSScriptRoot -ChildPath '../.github/actions/publish-release/publish-release.Helpers.psm1'
    Import-Module -Name $modulePath -Force

    function New-TestPush {
        [Diagnostics.CodeAnalysis.SuppressMessageAttribute(
            'PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Only returns an in-memory test fixture.')]
        [CmdletBinding()]
        param([string] $CommitSha = ('a' * 40))

        @{
            repository = @{ full_name = 'ClaweOfTheWild/Wild' }
            ref = 'refs/heads/main'
            before = 'e' * 40
            after = $CommitSha
            created = $false
            deleted = $false
            forced = $false
            commits = @(@{ id = $CommitSha; message = "A direct change`n`nCommit body." })
        }
    }

    function New-TestPullRequest {
        [Diagnostics.CodeAnalysis.SuppressMessageAttribute(
            'PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Only returns an in-memory test fixture.')]
        [CmdletBinding()]
        param(
            [string] $CommitSha = ('a' * 40),
            [int] $Number = 42,
            [string[]] $Label = @()
        )

        @{
            number = $Number
            state = 'closed'
            merged_at = '2026-10-18T14:27:45Z'
            merge_commit_sha = $CommitSha
            title = 'A useful change'
            body = "First paragraph.`n`nSecond paragraph."
            labels = @($Label | ForEach-Object { @{ name = $_ } })
            base = @{ ref = 'main'; repo = @{ full_name = 'ClaweOfTheWild/Wild' } }
            head = @{ sha = 'b' * 40; repo = @{ full_name = 'contributor/Wild' } }
        }
    }
}

Describe 'Release automation' {
    Describe 'Release publishing transaction with a fake GitHub API' {
        BeforeAll {
            $originalToken = $env:GH_TOKEN
            $env:GH_TOKEN = 'test-token-not-a-credential'
        }

        AfterAll {
            $env:GH_TOKEN = $originalToken
        }

        BeforeEach {
            $script:state = @{
                Tags = [Collections.Generic.List[object]]::new()
                Refs = @{}
                Annotations = @{}
                Releases = @{}
                PullRequests = @{}
                AssociationDelay = 0
                Requests = [Collections.Generic.List[object]]::new()
                Failure = ''
                GetStatus = 0
                PullRequestStatus = 0
            }
            $script:state.Tags.Add(@{ name = '0.0.10'; commit = @{ sha = 'e' * 40 } })
            $payload = New-TestPush
            $pullRequest = New-TestPullRequest
            $script:state.PullRequests[$payload.after] = @($pullRequest)
            $publish = @{ WebhookEvent = $payload; CommitSha = $payload.after }

            Mock -CommandName Start-Sleep -ModuleName publish-release.Helpers -MockWith {}
            Mock -CommandName Invoke-WebRequest -ModuleName publish-release.Helpers -MockWith {
                param($Uri, $Method, $Headers, $Body)

                $path = ([uri] $Uri).PathAndQuery.Replace('/repos/ClaweOfTheWild/Wild/', '')
                $data = $null
                if ($null -ne $Body) {
                    $data = [Text.Encoding]::UTF8.GetString($Body) | ConvertFrom-Json -AsHashtable
                }
                $script:state.Requests.Add(@{ Method = $Method; Path = $path; Data = $data; Headers = $Headers })
                $status = 200
                $result = @{}
                if ($script:state.GetStatus -ne 0 -and $Method -eq 'GET') {
                    $status = $script:state.GetStatus
                } elseif ($Method -eq 'GET' -and $path -match '^commits/([0-9a-f]{40})/pulls\?per_page=100$') {
                    if ($script:state.PullRequestStatus -ne 0) {
                        $status = $script:state.PullRequestStatus
                    } elseif ($script:state.AssociationDelay -gt 0) {
                        $script:state.AssociationDelay--
                        $result = @()
                    } else {
                        $result = $script:state.PullRequests[$Matches[1]]
                        if ($null -eq $result) {
                            $result = @()
                        }
                    }
                } elseif ($Method -eq 'GET' -and $path -match '^tags\?per_page=100&page=(\d+)$') {
                    $offset = ([int] $Matches[1] - 1) * 100
                    $result = @($script:state.Tags | Select-Object -Skip $offset -First 100)
                } elseif ($Method -eq 'GET' -and $path -match '^git/ref/tags/(.+)$') {
                    $result = $script:state.Refs[$Matches[1]]
                } elseif ($Method -eq 'GET' -and $path -match '^git/tags/(.+)$') {
                    $result = $script:state.Annotations[$Matches[1]]
                } elseif ($Method -eq 'GET' -and $path -match '^releases/tags/(.+)$') {
                    $result = $script:state.Releases[$Matches[1]]
                    if ($null -eq $result) {
                        $status = 404
                    }
                } elseif ($Method -eq 'POST' -and $path -eq 'git/tags') {
                    $sha = ($script:state.Annotations.Count + 1).ToString('x40')
                    $result = @{
                        sha = $sha
                        tag = $data.tag
                        message = $data.message
                        object = @{ type = $data.type; sha = $data.object }
                    }
                    $script:state.Annotations[$sha] = $result
                    if ($script:state.Failure -eq 'after-tag') {
                        $script:state.Failure = ''
                        throw 'Simulated connection loss after tag object.'
                    }
                } elseif ($Method -eq 'POST' -and $path -eq 'git/refs') {
                    $version = $data.ref.Replace('refs/tags/', '')
                    if ($script:state.Failure -eq 'competing-ref') {
                        $script:state.Tags.Add(@{ name = $version; commit = @{ sha = 'f' * 40 } })
                        $script:state.Failure = ''
                        $status = 422
                    } elseif ($script:state.Refs.ContainsKey($version)) {
                        $status = 422
                    } else {
                        $annotation = $script:state.Annotations[$data.sha]
                        $script:state.Refs[$version] = @{ object = @{ type = 'tag'; sha = $data.sha } }
                        $script:state.Tags.Add(@{ name = $version; commit = @{ sha = $annotation.object.sha } })
                        if ($script:state.Failure -eq 'after-ref') {
                            $script:state.Failure = ''
                            throw 'Simulated connection loss after ref creation.'
                        }
                    }
                } elseif ($Method -eq 'POST' -and $path -eq 'releases') {
                    if ($script:state.Failure -eq 'before-release') {
                        $script:state.Failure = ''
                        throw 'Simulated connection loss before release creation.'
                    }
                    if ($script:state.Releases.ContainsKey($data.tag_name)) {
                        $status = 422
                    } else {
                        $script:state.Releases[$data.tag_name] = $data
                        if ($script:state.Failure -eq 'after-release') {
                            $script:state.Failure = ''
                            throw 'Simulated connection loss after release creation.'
                        }
                    }
                } else {
                    throw "Unexpected fake API request: $Method $path"
                }
                @{
                    StatusCode = $status
                    Content = ConvertTo-Json -InputObject $result -Depth 20 -Compress
                }
            }
        }

        It 'bumps <Bump> from the numeric maximum, not API order or TOC version' -ForEach @(
            @{ Bump = 'default'; Label = @(); Expected = '0.0.11' }
            @{ Bump = 'patch'; Label = @('release:patch'); Expected = '0.0.11' }
            @{ Bump = 'minor'; Label = @('release:minor'); Expected = '0.1.0' }
            @{ Bump = 'major'; Label = @('release:major'); Expected = '1.0.0' }
            @{ Bump = 'unrelated'; Label = @('bug'); Expected = '0.0.11' }
        ) {
            $script:state.PullRequests[$payload.after] = @(New-TestPullRequest -Label $Label)
            foreach ($name in '0.0.9', '0.0.3', 'v99.0.0', '99.0.0-rc.1', '01.0.0') {
                $script:state.Tags.Add(@{ name = $name; commit = @{ sha = 'e' * 40 } })
            }
            (Publish-MainPushRelease @publish).Version | Should -BeExactly $Expected
        }

        It 'publishes an exact numeric title, tag, commit, and UTF-8 body' {
            $pullRequest.title = 'Quotes "here" and $(throw "executed") ' + [char] 0x00E9
            $pullRequest.body = "Line 1`r`n`n" + '`${{ secrets.VALUE }}; $(echo test)' + "`n  "
            $result = Publish-MainPushRelease @publish
            $result.Version | Should -BeExactly '0.0.11'
            $release = $script:state.Releases['0.0.11']
            $release.name | Should -BeExactly '0.0.11'
            $release.tag_name | Should -BeExactly '0.0.11'
            $release.target_commitish | Should -BeExactly $payload.after
            $release.body | Should -BeExactly ($pullRequest.title + "`n`n" + $pullRequest.body)
            $release.draft | Should -BeFalse
            $release.prerelease | Should -BeFalse
            $release.generate_release_notes | Should -BeFalse
            $script:state.Tags[1].commit.sha | Should -BeExactly $payload.after
            @($script:state.Requests | Where-Object Method -EQ 'POST').Path |
                Should -Be @('git/tags', 'git/refs', 'releases')
        }

        It 'does no writes when a completed push is rerun' {
            $null = Publish-MainPushRelease @publish
            $script:state.Requests.Clear()
            $result = Publish-MainPushRelease @publish
            $result.Version | Should -BeExactly '0.0.11'
            @($script:state.Requests | Where-Object Method -EQ 'POST').Count | Should -Be 0
            $script:state.Releases.Count | Should -Be 1
        }

        It 'recovers without another version after <Failure>' -ForEach @(
            @{ Failure = 'after-tag' }
            @{ Failure = 'after-ref' }
            @{ Failure = 'before-release' }
            @{ Failure = 'after-release' }
        ) {
            $script:state.Failure = $Failure
            { Publish-MainPushRelease @publish } | Should -Throw '*Simulated connection loss*'
            (Publish-MainPushRelease @publish).Version | Should -BeExactly '0.0.11'
            $script:state.Tags.Count | Should -Be 2
            $script:state.Releases.Count | Should -Be 1
        }

        It 'retains every serialized push and reuses an older version on retry' {
            $first = Publish-MainPushRelease @publish
            $secondPayload = New-TestPush -CommitSha ('c' * 40)
            $script:state.PullRequests[$secondPayload.after] = @(
                New-TestPullRequest -Number 43 -CommitSha $secondPayload.after -Label 'release:minor'
            )
            $second = Publish-MainPushRelease -WebhookEvent $secondPayload -CommitSha $secondPayload.after
            $thirdPayload = New-TestPush -CommitSha ('d' * 40)
            $third = Publish-MainPushRelease -WebhookEvent $thirdPayload -CommitSha $thirdPayload.after
            @($first.Version, $second.Version, $third.Version) | Should -Be @('0.0.11', '0.1.0', '0.1.1')
            (Publish-MainPushRelease @publish).Version | Should -BeExactly '0.0.11'
            $script:state.Releases.Count | Should -Be 3
        }

        It 'resumes an interrupted older push after another push has published' {
            $script:state.Failure = 'before-release'
            { Publish-MainPushRelease @publish } | Should -Throw
            $later = New-TestPush -CommitSha ('c' * 40)
            (Publish-MainPushRelease -WebhookEvent $later -CommitSha $later.after).Version | Should -BeExactly '0.0.12'
            (Publish-MainPushRelease @publish).Version | Should -BeExactly '0.0.11'
            $script:state.Releases['0.0.11'].make_latest | Should -BeExactly 'legacy'
        }

        It 'fails an atomic reservation race without publishing the other commit' {
            $script:state.Failure = 'competing-ref'
            { Publish-MainPushRelease @publish } | Should -Throw '*HTTP 422*'
            $script:state.Releases.Count | Should -Be 0
            $script:state.Tags[1].commit.sha | Should -BeExactly ('f' * 40)
            (Publish-MainPushRelease @publish).Version | Should -BeExactly '0.0.12'
            $script:state.Releases['0.0.12'].target_commitish | Should -BeExactly ('a' * 40)
        }

        It 'refuses an existing release without a matching owned tag' {
            $script:state.Releases['0.0.11'] = @{ name = 'Other release'; target_commitish = 'f' * 40 }
            { Publish-MainPushRelease @publish } | Should -Throw '*Refusing to overwrite*'
            @($script:state.Requests | Where-Object Method -EQ 'POST').Count | Should -Be 0
        }

        It 'refuses a manual lightweight tag on the same commit' {
            $script:state.Tags.Add(@{ name = '0.0.11'; commit = @{ sha = 'a' * 40 } })
            $script:state.Refs['0.0.11'] = @{ object = @{ type = 'commit'; sha = 'a' * 40 } }
            { Publish-MainPushRelease @publish } | Should -Throw '*not owned by this push*'
            $script:state.Releases.Count | Should -Be 0
        }

        It 'refuses mismatched ownership or release content on retry' -ForEach @(
            @{ Change = { $script:state.Annotations[('1'.PadLeft(40, '0'))].message = 'Another PR owns this tag' } }
            @{ Change = { $script:state.Annotations[('1'.PadLeft(40, '0'))].object.sha = 'f' * 40 } }
            @{ Change = { $script:state.Releases['0.0.11'].body = 'Manual changes' } }
            @{ Change = { $script:state.Releases['0.0.11'].draft = $true } }
        ) {
            $null = Publish-MainPushRelease @publish
            $script:state.Requests.Clear()
            & $Change
            { Publish-MainPushRelease @publish } | Should -Throw '*Refusing to overwrite*'
            @($script:state.Requests | Where-Object Method -EQ 'POST').Count | Should -Be 0
        }

        It 'reads all tag pages before computing the numeric maximum' {
            $script:state.Tags.Clear()
            foreach ($patch in 1..101) {
                $script:state.Tags.Add(@{ name = "0.0.$patch"; commit = @{ sha = 'e' * 40 } })
            }
            (Publish-MainPushRelease @publish).Version | Should -BeExactly '0.0.102'
            @($script:state.Requests | Where-Object Path -Like 'tags?*').Count | Should -Be 2
        }

        It 'does not contact GitHub for <Scenario>' -ForEach @(
            @{ Scenario = 'another repository'; Change = { param($push) $push.repository.full_name = 'other/Wild' } }
            @{ Scenario = 'another branch'; Change = { param($push) $push.ref = 'refs/heads/develop' } }
            @{ Scenario = 'a tag'; Change = { param($push) $push.ref = 'refs/tags/0.0.11' } }
            @{ Scenario = 'ref creation'; Change = { param($push) $push.created = $true } }
            @{ Scenario = 'ref deletion'; Change = { param($push) $push.deleted = $true } }
            @{ Scenario = 'a force push'; Change = { param($push) $push.forced = $true } }
        ) {
            & $Change $payload
            Publish-MainPushRelease @publish | Should -BeNullOrEmpty
            $script:state.Requests.Count | Should -Be 0
        }

        It 'rejects a push that does not match the checked-out SHA' {
            { Publish-MainPushRelease -WebhookEvent $payload -CommitSha ('b' * 40) } |
                Should -Throw '*does not match*'
            $script:state.Requests.Count | Should -Be 0
        }

        It 'rejects an invalid or unchanged starting commit: <Name>' -ForEach @(
            @{ Name = 'missing'; Before = $null }
            @{ Name = 'not a commit'; Before = 'main' }
            @{ Name = 'not advanced'; Before = ('a' * 40) }
        ) {
            $payload.before = $Before
            { Publish-MainPushRelease @publish } | Should -Throw '*distinct previous and current commits*'
            $script:state.Requests.Count | Should -Be 0
        }

        It 'uses the exact merged PR even if the API first returns no association' {
            $script:state.AssociationDelay = 1
            $pullRequest.labels = @(@{ name = 'release:minor' })
            $unrelated = New-TestPullRequest -CommitSha ('b' * 40) -Label 'release:major'
            $script:state.PullRequests[$payload.after] = @($unrelated, $pullRequest)
            $plan = Publish-MainPushRelease @publish
            $plan.Version | Should -BeExactly '0.1.0'
            $plan.Body | Should -BeExactly ($pullRequest.title + "`n`n" + $pullRequest.body)
            @($script:state.Requests | Where-Object Path -Like 'commits/*').Count | Should -Be 2
        }

        It 'uses the patch default and pushed commit summaries when there is no matching PR' {
            $unmerged = New-TestPullRequest -Label 'release:major'
            $unmerged.merged_at = $null
            $unmerged.state = 'open'
            $otherBranch = New-TestPullRequest -Label 'release:major'
            $otherBranch.base.ref = 'develop'
            $script:state.PullRequests[$payload.after] = @($unmerged, $otherBranch)
            $payload.commits = @(
                @{ id = ('c' * 40); message = "First direct change`n`nDetails." }
                @{ id = $payload.after; message = 'Second direct change $(throw "executed")' }
            )
            $plan = Publish-MainPushRelease @publish
            $plan.Version | Should -BeExactly '0.0.11'
            $plan.CommitSha | Should -BeExactly $payload.after
            $plan.Body | Should -Match ([regex]::Escape("/compare/$($payload.before)...$($payload.after)"))
            $plan.Body | Should -Match 'First direct change'
            $plan.Body | Should -Match ([regex]::Escape('Second direct change $(throw "executed")'))
            $plan.Body | Should -Not -Match 'Details\.|A useful change'
        }

        It 'keeps the reserved version and complete release notes after PR metadata changes' {
            $pullRequest.labels = @(@{ name = 'release:minor' })
            $originalBody = $pullRequest.title + "`n`n" + $pullRequest.body
            $script:state.Failure = 'before-release'
            { Publish-MainPushRelease @publish } | Should -Throw '*Simulated connection loss*'
            $pullRequest.title = 'Later title'
            $pullRequest.body = 'Later body'
            $pullRequest.labels = @(@{ name = 'release:major' }, @{ name = 'release:patch' })
            $script:state.Requests.Clear()
            $plan = Publish-MainPushRelease @publish
            $plan.Version | Should -BeExactly '0.1.0'
            $script:state.Releases[$plan.Version].body | Should -BeExactly $originalBody
            @($script:state.Requests | Where-Object Path -Like 'commits/*').Count | Should -Be 0
        }

        It 'rejects conflicting bump labels without creating a reservation' {
            $script:state.PullRequests[$payload.after] = @(
                New-TestPullRequest -Label @('release:minor', 'release:patch')
            )
            { Publish-MainPushRelease @publish } | Should -Throw '*Multiple release labels*'
            @($script:state.Requests | Where-Object Method -EQ 'POST').Count | Should -Be 0
        }

        It 'rejects multiple exact merged associations without creating a reservation' {
            $script:state.PullRequests[$payload.after] = @($pullRequest, (New-TestPullRequest -Number 43))
            { Publish-MainPushRelease @publish } | Should -Throw '*Multiple merged pull requests*'
            @($script:state.Requests | Where-Object Method -EQ 'POST').Count | Should -Be 0
        }

        It 'does not treat a failed PR lookup as a direct push' {
            $script:state.PullRequestStatus = 403
            { Publish-MainPushRelease @publish } | Should -Throw '*HTTP 403*'
            @($script:state.Requests | Where-Object Method -EQ 'POST').Count | Should -Be 0
        }

        It 'fails rather than inventing a baseline when no version tags exist' {
            $script:state.Tags.Clear()
            { Publish-MainPushRelease @publish } | Should -Throw '*No stable*'
        }

        It 'resets the lower components for a <Label> release' -ForEach @(
            @{ Label = 'release:major'; Expected = '13.0.0' }
            @{ Label = 'release:minor'; Expected = '12.35.0' }
            @{ Label = 'release:patch'; Expected = '12.34.57' }
        ) {
            $script:state.Tags.Add(@{ name = '12.34.56'; commit = @{ sha = 'e' * 40 } })
            $script:state.PullRequests[$payload.after] = @(New-TestPullRequest -Label $Label)
            (Publish-MainPushRelease @publish).Version | Should -BeExactly $Expected
        }

        It 'uses only the PR title when the description is <Name>' -ForEach @(
            @{ Name = 'null'; Body = $null }
            @{ Name = 'empty'; Body = '' }
        ) {
            $pullRequest.body = $Body
            (Publish-MainPushRelease @publish).Body | Should -BeExactly $pullRequest.title
        }

        It 'treats HTTP <Status> as failure, not an absent tag or release' -ForEach @(
            @{ Status = 401 }
            @{ Status = 403 }
            @{ Status = 404 }
            @{ Status = 429 }
            @{ Status = 500 }
        ) {
            $script:state.GetStatus = $Status
            { Publish-MainPushRelease @publish } | Should -Throw "*HTTP $Status*"
            $script:state.Tags.Count | Should -Be 1
        }

        It 'supports read-only WhatIf without reserving or publishing' {
            Publish-MainPushRelease @publish -WhatIf | Should -BeNullOrEmpty
            @($script:state.Requests | Where-Object Method -EQ 'POST').Count | Should -Be 0
        }
    }
}
