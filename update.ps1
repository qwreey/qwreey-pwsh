# Brings this folder to the newest version, then brings what an older version
# wrote outside the folder in line with it: the terminal profiles that were put
# on a list with terminal-profile.ps1. A profile that was never put on a list
# is not added.
#
#   qpwsh-update          inside the shell
#   .\update.ps1          anywhere else
#   .\update.ps1 -Yes     without the questions
#
# What is new is fetched and listed first. The diff is shown when it is asked
# for, and until the second question is answered with y only git's own store
# has taken in what was fetched: the files here and the commit they are on
# stay as they were. What is applied then is the commit that was fetched and
# listed, not what the remote has by that time.
#
# The prompt is a repository of its own and comes with it. This folder is only
# ever moved forward: commits of its own beside new ones, or changes to the
# files an update touches, stop it, and nothing is changed then.
param(
	[string]$Root = $PSScriptRoot,
	[switch]$Yes,   # apply without the questions and without the diff
	[string[]]$YesAnswers = @('y', 'yes', [string][char]0x315B),   # the last is what the y key types while the Korean keyboard is on
	[string[]]$NoAnswers = @('n', 'no', [string][char]0x315C),   # and this what the n key types
	[scriptblock]$Ask = { param($question) Read-Host $question },
	[hashtable]$ProfileOptions = @{}   # passed on to terminal-profile.ps1, as in @{ FragmentRoot = <folder> }
)

$ErrorActionPreference = 'Stop'

if (-not (Get-Command git -CommandType Application -ErrorAction SilentlyContinue)) {
	throw 'git was not found: this folder is updated with git.'
}

# Runs git in this folder; what it writes is the output.
# What git says on the error stream is progress too: only its exit code counts.
function Invoke-QuGit {
	$ErrorActionPreference = 'Continue'
	& git -C $Root @args
	if ($LASTEXITCODE -ne 0) { throw "git $($args[0]) stopped with $LASTEXITCODE." }
}

# Whether a question was answered with yes. Anything that is neither a yes nor
# a no is the default, and so is no answer at all (input that has ended).
function Test-QuAnswer([string]$Question, [bool]$Default) {
	$hint = '[y/N]'
	if ($Default) { $hint = '[Y/n]' }

	$answer = "$(& $Ask "$Question $hint")".Trim().ToLowerInvariant()
	if ($YesAnswers -contains $answer) { return $true }
	if ($NoAnswers -contains $answer) { return $false }
	return $Default
}

# Fetch, and see how this folder stands to what was fetched
Invoke-QuGit fetch --recurse-submodules
$here = Invoke-QuGit rev-parse HEAD
$there = & git -C $Root rev-parse --verify --quiet '@{upstream}'
if (-not $there) { throw 'The branch of this folder follows no branch of a remote: there is nothing to update from.' }
$behind = [int](Invoke-QuGit rev-list --count "$here..$there")
$ahead = [int](Invoke-QuGit rev-list --count "$there..$here")

if ($behind -gt 0 -and $ahead -gt 0) {
	throw "This folder has commits of its own ($ahead) and the remote has new ones ($behind). Bring them together by hand (git pull), then run this again."
}

if ($behind -eq 0) {
	'Nothing new.'
} else {
	# List what is new
	"New commits: $behind"
	# A commit could name itself or a file with characters that move the cursor
	# or hide text: here they are shown as a question mark
	Invoke-QuGit log --oneline --no-decorate "$here..$there" | ForEach-Object { '  ' + ($_ -replace '\p{Cc}', '?') }
	''
	Invoke-QuGit diff --stat --submodule=log $here $there | ForEach-Object { '  ' + ($_ -replace '\p{Cc}', '?') }
	''

	# Show the diff and ask
	if (-not $Yes) {
		if (Test-QuAnswer 'Show the diff?' $true) {
			Invoke-QuGit diff --submodule=diff $here $there
			''
		}
		if (-not (Test-QuAnswer 'Apply the update?' $false)) {
			'Nothing was changed.'
			return
		}
	}

	# Move this folder to what was listed, and the prompt with it
	try { Invoke-QuGit merge --ff-only --quiet $there }
	catch { throw "$($_.Exception.Message) Nothing was changed." }
	try { Invoke-QuGit submodule update --init --recursive }
	catch { throw "$($_.Exception.Message) This folder is updated but the prompt (quietline-pwsh) is not: run git submodule update --init here, then this again for the terminal profiles." }
}

# Read from disk only now, so this is the script that was just received
& (Join-Path $Root 'terminal-profile.ps1') -Refresh @ProfileOptions

if ($behind -gt 0) { 'Updated. Shells that are open keep the old version: open a new one.' }
