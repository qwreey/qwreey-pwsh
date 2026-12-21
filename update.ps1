# Brings this folder to the newest version, then brings what an older version
# wrote outside the folder in line with it: the terminal profiles that were put
# on a list with terminal-profile.ps1. A profile that was never put on a list
# is not added.
#
#   .\update.ps1
#
# The prompt is a repository of its own and comes with it. Changes made to
# tracked files of this folder stop git, and nothing is changed then.
param(
	[string]$Root = $PSScriptRoot,
	[string[]]$PullArguments = @('pull', '--recurse-submodules'),
	[hashtable]$ProfileOptions = @{}   # passed on to terminal-profile.ps1, as in @{ FragmentRoot = <folder> }
)

$ErrorActionPreference = 'Stop'

if (-not (Get-Command git -CommandType Application -ErrorAction SilentlyContinue)) {
	throw 'git was not found: this folder is updated with git.'
}

# What git says on the error stream is progress too: only its exit code counts
$ErrorActionPreference = 'Continue'
& git -C $Root @PullArguments
$ErrorActionPreference = 'Stop'
if ($LASTEXITCODE -ne 0) { throw "git stopped with $LASTEXITCODE. Nothing else was changed." }

# Read from disk only now, so this is the script that was just pulled
& (Join-Path $Root 'terminal-profile.ps1') -Refresh @ProfileOptions

'Updated. Shells that are open keep the old version: open a new one.'
