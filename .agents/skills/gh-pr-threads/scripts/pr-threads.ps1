<#
.SYNOPSIS
    Lists, replies to, resolves, and unresolves GitHub Pull Request review threads via `gh api graphql`.
.DESCRIPTION
    Wraps GitHub's GraphQL review-thread queries and mutations using your existing `gh` CLI
    authentication (never extracts or exposes a raw token). Works in both Windows PowerShell 5.1
    and PowerShell 7 (`pwsh`).

    By default, lists unresolved review threads on the specified PR (or the current branch's PR).
.EXAMPLE
    # List unresolved review threads on the current branch's PR
    .\.agents\skills\gh-pr-threads\scripts\pr-threads.ps1

    # List all review threads (including resolved) on PR #42 as JSON
    .\.agents\skills\gh-pr-threads\scripts\pr-threads.ps1 -Pr 42 -All -Json

    # Reply to a review thread and resolve it in one command
    .\.agents\skills\gh-pr-threads\scripts\pr-threads.ps1 -Reply PRRT_kwDOExample123 -Body "Fixed in abc1234." -AndResolve

    # Resolve one or more threads by ID
    .\.agents\skills\gh-pr-threads\scripts\pr-threads.ps1 -Resolve PRRT_kwDOExample123, PRRT_kwDOExample456

    # Resolve all currently unresolved threads on PR #42 (preview first with -DryRun)
    .\.agents\skills\gh-pr-threads\scripts\pr-threads.ps1 -Pr 42 -ResolveAll -DryRun
    .\.agents\skills\gh-pr-threads\scripts\pr-threads.ps1 -Pr 42 -ResolveAll

    # Re-open (unresolve) a thread
    .\.agents\skills\gh-pr-threads\scripts\pr-threads.ps1 -Unresolve PRRT_kwDOExample123
#>
[CmdletBinding()]
param(
    [int]$Pr,

    [string]$Repo,

    [switch]$All,

    [switch]$Json,

    [string[]]$Resolve,

    [switch]$ResolveAll,

    [string[]]$Unresolve,

    [string]$Reply,

    [string]$Body,

    [string]$BodyFile,

    [switch]$AndResolve,

    [switch]$DryRun
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

function Assert-GhAvailable {
    if (-not (Get-Command gh -ErrorAction SilentlyContinue)) {
        throw "GitHub CLI ('gh') not found on PATH. Install it from https://cli.github.com/ and run 'gh auth login'."
    }
}

function Get-RepoSlug([string]$explicitRepo) {
    if ($explicitRepo) { return $explicitRepo }
    if ($env:GITHUB_REPOSITORY) { return $env:GITHUB_REPOSITORY }
    $remote = (& git remote get-url origin 2>$null)
    if ($LASTEXITCODE -eq 0 -and $remote) {
        if ($remote -match 'github\.com[:/]([^/]+/[^/]+?)(?:\.git)?/?$') {
            return $Matches[1]
        }
    }
    throw "Could not determine GitHub repository. Pass -Repo owner/name explicitly."
}

function Invoke-Gh([string[]]$ghArgs) {
    $prevPref = $ErrorActionPreference
    $errFile = Join-Path ([System.IO.Path]::GetTempPath()) ("pr-threads-err-" + [Guid]::NewGuid().ToString("N") + ".txt")
    try {
        $ErrorActionPreference = "Continue"
        $stdout = & gh @ghArgs 2> $errFile
        $exitCode = $LASTEXITCODE
        $stderr = if (Test-Path -LiteralPath $errFile) { [System.IO.File]::ReadAllText($errFile).Trim() } else { "" }
    } finally {
        $ErrorActionPreference = $prevPref
        if (Test-Path -LiteralPath $errFile) {
            Remove-Item -LiteralPath $errFile -Force -ErrorAction SilentlyContinue
        }
    }
    return [PSCustomObject]@{
        ExitCode = $exitCode
        StdOut   = ($stdout -join "`n").Trim()
        StdErr   = $stderr
    }
}

function Resolve-PrNumber([int]$explicitPr, [string]$explicitRepo) {
    if ($explicitPr -gt 0) { return $explicitPr }
    if ($explicitRepo) {
        throw "Pass -Pr <number> when specifying -Repo '$explicitRepo' explicitly."
    }
    $res = Invoke-Gh @("pr", "view", "--json", "number", "-q", ".number")
    if ($res.ExitCode -ne 0) {
        $detail = if ($res.StdErr) { $res.StdErr } else { $res.StdOut }
        throw "Could not detect PR for current branch (pass -Pr <number>): $detail"
    }
    $num = 0
    if (-not [int]::TryParse($res.StdOut, [ref]$num) -or $num -le 0) {
        throw "Unexpected PR number from 'gh pr view': $($res.StdOut)"
    }
    return $num
}

function Invoke-GhGraphQL([string]$query, [hashtable]$variables) {
    $payload = @{
        query     = $query
        variables = $variables
    }
    $jsonText = $payload | ConvertTo-Json -Depth 10 -Compress
    $tmpFile = Join-Path ([System.IO.Path]::GetTempPath()) ("pr-threads-" + [Guid]::NewGuid().ToString("N") + ".json")
    try {
        [System.IO.File]::WriteAllText($tmpFile, $jsonText, [System.Text.UTF8Encoding]::new($false))
        $res = Invoke-Gh @("api", "graphql", "--input", $tmpFile)
    } finally {
        if (Test-Path -LiteralPath $tmpFile) {
            Remove-Item -LiteralPath $tmpFile -Force -ErrorAction SilentlyContinue
        }
    }

    if ($res.ExitCode -ne 0) {
        $detail = if ($res.StdErr) { $res.StdErr } else { $res.StdOut }
        throw "gh api graphql failed (exit $($res.ExitCode)): $detail"
    }

    $parsed = $res.StdOut | ConvertFrom-Json
    if ($parsed.PSObject.Properties["errors"] -and $parsed.errors -and @($parsed.errors).Count -gt 0) {
        $msgs = @($parsed.errors | ForEach-Object { $_.message }) -join "; "
        throw "GitHub GraphQL error: $msgs"
    }
    return $parsed.data
}

function Get-ReviewThreads([string]$repoSlug, [int]$prNumber) {
    $parts = $repoSlug.Split("/")
    if ($parts.Count -ne 2 -or -not $parts[0] -or -not $parts[1]) {
        throw "Invalid -Repo '$repoSlug' (expected 'owner/name')."
    }

    $query = @'
query($owner: String!, $name: String!, $pr: Int!, $cursor: String) {
  repository(owner: $owner, name: $name) {
    pullRequest(number: $pr) {
      reviewThreads(first: 100, after: $cursor) {
        pageInfo {
          hasNextPage
          endCursor
        }
        nodes {
          id
          isResolved
          isOutdated
          path
          line
          originalLine
          firstComments: comments(first: 1) {
            totalCount
            nodes {
              id
              author {
                login
              }
              body
              createdAt
              url
            }
          }
          lastComments: comments(last: 1) {
            nodes {
              id
              author {
                login
              }
              body
              createdAt
              url
            }
          }
        }
      }
    }
  }
}
'@

    $allThreads = [System.Collections.Generic.List[object]]::new()
    $cursor = $null

    while ($true) {
        $vars = @{
            owner = $parts[0]
            name  = $parts[1]
            pr    = $prNumber
        }
        if ($null -ne $cursor) {
            $vars["cursor"] = $cursor
        }

        $data = Invoke-GhGraphQL -query $query -variables $vars
        if (-not $data.repository -or -not $data.repository.pullRequest) {
            throw "Pull request #$prNumber not found in $repoSlug."
        }

        $conn = $data.repository.pullRequest.reviewThreads
        foreach ($node in @($conn.nodes)) {
            $firstNodes = @($node.firstComments.nodes)
            $lastNodes = @($node.lastComments.nodes)
            $totalCount = [int]$node.firstComments.totalCount
            $first = if ($firstNodes.Count -gt 0) { $firstNodes[0] } else { $null }
            $last = if ($totalCount -gt 1 -and $lastNodes.Count -gt 0) { $lastNodes[0] } else { $null }

            $allThreads.Add([PSCustomObject]@{
                id           = $node.id
                isResolved   = [bool]$node.isResolved
                isOutdated   = [bool]$node.isOutdated
                path         = $node.path
                line         = if ($null -ne $node.line) { $node.line } else { $node.originalLine }
                commentCount = $totalCount
                author       = if ($first -and $first.author) { $first.author.login } else { "ghost" }
                body         = if ($first) { $first.body } else { "" }
                url          = if ($first) { $first.url } else { "" }
                latestAuthor = if ($last -and $last.author) { $last.author.login } else { $null }
                latestBody   = if ($last) { $last.body } else { $null }
            })
        }

        if ($conn.pageInfo.hasNextPage -and $conn.pageInfo.endCursor) {
            $cursor = $conn.pageInfo.endCursor
        } else {
            break
        }
    }

    return @($allThreads)
}

function Format-Snippet([string]$text, [int]$maxLen = 140) {
    if ([string]::IsNullOrWhiteSpace($text)) { return "" }
    $oneLine = ($text -replace '\r?\n', ' ' -replace '\s+', ' ').Trim()
    if ($oneLine.Length -gt $maxLen) {
        return $oneLine.Substring(0, $maxLen - 3) + "..."
    }
    return $oneLine
}

function Invoke-ReplyThread([string]$threadId, [string]$replyBody, [bool]$isDryRun) {
    if ($isDryRun) {
        Write-Host "[DryRun] Would reply to $threadId`: $(Format-Snippet $replyBody 100)"
        return
    }
    $mutation = @'
mutation($threadId: ID!, $body: String!) {
  addPullRequestReviewThreadReply(input: { pullRequestReviewThreadId: $threadId, body: $body }) {
    comment {
      id
      url
    }
  }
}
'@
    $data = Invoke-GhGraphQL -query $mutation -variables @{
        threadId = $threadId
        body     = $replyBody
    }
    $url = $data.addPullRequestReviewThreadReply.comment.url
    Write-Host "Replied to $threadId ($url)"
}

function Invoke-SetThreadResolved([string]$threadId, [bool]$resolveState, [bool]$isDryRun) {
    $verb = if ($resolveState) { "resolve" } else { "unresolve" }
    if ($isDryRun) {
        Write-Host "[DryRun] Would $verb $threadId"
        return
    }
    if ($resolveState) {
        $mutation = @'
mutation($threadId: ID!) {
  resolveReviewThread(input: { threadId: $threadId }) {
    thread {
      id
      isResolved
    }
  }
}
'@
        $data = Invoke-GhGraphQL -query $mutation -variables @{ threadId = $threadId }
        Write-Host "Resolved $($data.resolveReviewThread.thread.id)"
    } else {
        $mutation = @'
mutation($threadId: ID!) {
  unresolveReviewThread(input: { threadId: $threadId }) {
    thread {
      id
      isResolved
    }
  }
}
'@
        $data = Invoke-GhGraphQL -query $mutation -variables @{ threadId = $threadId }
        Write-Host "Unresolved $($data.unresolveReviewThread.thread.id)"
    }
}

# --- Validate arguments ---
if ($AndResolve -and -not $Reply) {
    throw "-AndResolve can only be used together with -Reply <threadId>."
}
if ($Body -and $BodyFile) {
    throw "Specify either -Body or -BodyFile, not both."
}
if ($Reply) {
    if ($BodyFile) {
        if (-not (Test-Path -LiteralPath $BodyFile)) {
            throw "BodyFile not found: $BodyFile"
        }
        $Body = [System.IO.File]::ReadAllText((Resolve-Path -LiteralPath $BodyFile).Path)
    }
    if ([string]::IsNullOrWhiteSpace($Body)) {
        throw "-Reply requires non-empty -Body or -BodyFile."
    }
}

Assert-GhAvailable

$hasMutation = [bool]($Reply -or $ResolveAll -or ($Resolve -and $Resolve.Count -gt 0) -or ($Unresolve -and $Unresolve.Count -gt 0))

if (-not $hasMutation) {
    $repoSlug = Get-RepoSlug $Repo
    $prNumber = Resolve-PrNumber $Pr $Repo
    $threads = @(Get-ReviewThreads -repoSlug $repoSlug -prNumber $prNumber)
    $filtered = @(if ($All) { $threads } else { $threads | Where-Object { -not $_.isResolved } })

    if ($Json) {
        if ($filtered.Count -eq 0) {
            Write-Output "[]"
        } else {
            ConvertTo-Json -InputObject $filtered -Depth 6
        }
        exit 0
    }

    $scopeLabel = if ($All) { "total" } else { "unresolved" }
    Write-Host "PR #$prNumber ($repoSlug): $($filtered.Count) $scopeLabel review thread(s) ($($threads.Count) total)"
    if ($filtered.Count -eq 0) {
        exit 0
    }

    foreach ($t in $filtered) {
        $state = if ($t.isResolved) { "RESOLVED" } else { "UNRESOLVED" }
        $outdated = if ($t.isOutdated) { " [outdated]" } else { "" }
        $loc = if ($t.line) { "$($t.path):$($t.line)" } else { "$($t.path)" }
        Write-Host ""
        Write-Host "[$state]$outdated $($t.id)  $loc  ($($t.commentCount) comment(s))"
        Write-Host "  @$($t.author): $(Format-Snippet $t.body)"
        if ($t.latestBody) {
            Write-Host "  Latest @$($t.latestAuthor): $(Format-Snippet $t.latestBody)"
        }
        if ($t.url) {
            Write-Host "  $($t.url)"
        }
    }
    exit 0
}

# --- Execute mutations ---
if ($Reply) {
    Invoke-ReplyThread -threadId $Reply -replyBody $Body -isDryRun ([bool]$DryRun)
}

$toResolve = [System.Collections.Generic.List[string]]::new()
if ($AndResolve -and $Reply) {
    $toResolve.Add($Reply)
}
if ($Resolve) {
    foreach ($id in $Resolve) {
        if ($id -and -not $toResolve.Contains($id)) {
            $toResolve.Add($id)
        }
    }
}
if ($ResolveAll) {
    $repoSlug = Get-RepoSlug $Repo
    $prNumber = Resolve-PrNumber $Pr $Repo
    $unresolved = @(Get-ReviewThreads -repoSlug $repoSlug -prNumber $prNumber | Where-Object { -not $_.isResolved })
    if ($unresolved.Count -eq 0) {
        Write-Host "PR #$prNumber ($repoSlug): no unresolved review threads."
    }
    foreach ($t in $unresolved) {
        if (-not $toResolve.Contains($t.id)) {
            $toResolve.Add($t.id)
        }
    }
}

foreach ($id in $toResolve) {
    Invoke-SetThreadResolved -threadId $id -resolveState $true -isDryRun ([bool]$DryRun)
}

if ($Unresolve) {
    foreach ($id in $Unresolve) {
        if ($id) {
            Invoke-SetThreadResolved -threadId $id -resolveState $false -isDryRun ([bool]$DryRun)
        }
    }
}
