#Requires -Version 7.4
<#
.SYNOPSIS
    Publish the release for a trusted push to main.
.DESCRIPTION
    Read the push event and confirm its target matches the workflow commit.
.EXAMPLE
    ./Publish-Release.ps1
.OUTPUTS
    None
#>
[CmdletBinding(SupportsShouldProcess)]
param()

$ErrorActionPreference = 'Stop'
if ($env:GITHUB_EVENT_NAME -cne 'push' -or $env:GITHUB_REPOSITORY -cne 'ClaweOfTheWild/Wild' -or
    $env:GITHUB_REF -cne 'refs/heads/main') {
    throw 'Publishing requires a push to ClaweOfTheWild/Wild main.'
}
Import-Module -Name (Join-Path -Path $PSScriptRoot -ChildPath 'publish-release.Helpers.psm1') -Force
$payload = [IO.File]::ReadAllText($env:GITHUB_EVENT_PATH) | ConvertFrom-Json -AsHashtable
if ($PSCmdlet.ShouldProcess('ClaweOfTheWild/Wild main', 'Publish pushed commit')) {
    $plan = Publish-MainPushRelease -WebhookEvent $payload -CommitSha $env:GITHUB_SHA -Verbose
    if ($null -ne $plan) {
        [IO.File]::AppendAllText($env:GITHUB_OUTPUT, "version=$($plan.Version)`n", [Text.UTF8Encoding]::new($false))
    }
}
