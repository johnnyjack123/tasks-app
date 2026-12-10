<#
.SYNOPSIS
Releases the version in pubspec.yaml: pushes the commit and a tag, and
GitHub Actions builds and publishes the rest.

.DESCRIPTION
Bump `version:` in pubspec.yaml and commit first: the release is tagged on
the current commit, so the tree must be clean. The script pushes, then tags
the commit v<version> with the release notes as the tag's message and pushes
the tag. That starts .github/workflows/release.yml, which tests and builds
Windows arm64 and x64, Linux x64 and arm64 and the Android APK in parallel on
GitHub's runners and publishes the release with all of them. Nothing is
built here, so the build does not compete with the rest of the machine for
memory.
Release notes default to the commit subjects since the previous tag.

.EXAMPLE
powershell -ExecutionPolicy Bypass -File tool\release.ps1 -NotesFile notes.md
#>
param(
    # Markdown for the release page instead of the commit subjects.
    [string]$Notes,
    # A file with that Markdown.
    [string]$NotesFile
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
Set-Location $root

# Native tools do not stop the script on failure by themselves.
function Invoke-Checked {
    param([string]$Tool, [string[]]$Arguments)
    & $Tool @Arguments
    if ($LASTEXITCODE -ne 0) { throw "$Tool $($Arguments -join ' ') failed ($LASTEXITCODE)." }
}

$version = (Select-String -Path 'pubspec.yaml' -Pattern '^version:\s*([^+\s]+)').Matches[0].Groups[1].Value
$tag = "v$version"
if (git status --porcelain) { throw 'Commit everything first: the release is tagged on the current commit.' }
if (git tag --list $tag) { throw "$tag exists already. Bump the version in pubspec.yaml." }

if ($NotesFile) { $Notes = Get-Content -Raw -Encoding UTF8 $NotesFile }
if (-not $Notes) {
    # Windows PowerShell turns a native tool's stderr into a terminating
    # error under 'Stop'; the first release has no previous tag to find.
    $ErrorActionPreference = 'Continue'
    $previous = git describe --tags --abbrev=0 2>$null
    $ErrorActionPreference = 'Stop'
    $range = if ($previous) { "$previous..HEAD" } else { 'HEAD' }
    $Notes = (git log --pretty='- %s' $range) -join "`n"
}
$message = Join-Path ([IO.Path]::GetTempPath()) "tasks-$tag-notes.md"
[IO.File]::WriteAllText($message, $Notes, (New-Object Text.UTF8Encoding $false))

Invoke-Checked git @('push')
# --cleanup=verbatim keeps Markdown headings, which git would otherwise take
# for comments and drop.
Invoke-Checked git @('tag', '--annotate', '--cleanup=verbatim', '--file', $message, $tag)
Invoke-Checked git @('push', 'origin', $tag)
Remove-Item $message
Write-Output "Pushed $tag; GitHub Actions builds and publishes it in a few minutes (gh run watch)."
