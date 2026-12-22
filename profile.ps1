# qwreey-pwsh - the entry point.
#
# Nothing here is installed anywhere: start PowerShell on this file and the
# session is set up, start it without and PowerShell is as it always was.
#
#   pwsh -NoLogo -NoProfile -ExecutionPolicy RemoteSigned -NoExit -File <here>\profile.ps1
#
# Delete the folder and nothing is left behind - history and caches live in
# data/. Scripts are ASCII-only so that Windows PowerShell 5.1 reads them the
# same as PowerShell 7.

$global:QwreeyPwsh = @{
	Root = $PSScriptRoot
	Data = Join-Path $PSScriptRoot 'data'
}
[void][IO.Directory]::CreateDirectory($QwreeyPwsh.Data)

# Where a program is, by walking PATH. Get-Command does the same and more -
# and takes a tenth of a second to say that something is not installed.
# A mise shim is passed over when the tool itself is on PATH too: the shim
# is the same file whatever version it stands for, which the cache of
# lib/completion.ps1 could not tell apart. Gone again when the profile is done.
function Find-QwreeyExe([string]$Name) {
	$shim = $null
	foreach ($dir in $env:PATH -split ';') {
		if (-not $dir) { continue }
		foreach ($extension in '.exe', '.cmd', '.bat') {
			try { $candidate = [IO.Path]::Combine($dir, $Name + $extension) } catch { continue }
			if ([IO.File]::Exists($candidate)) {
				if ($dir.TrimEnd('\') -notlike '*\mise\shims') { return $candidate }
				if (-not $shim) { $shim = $candidate }
			}
		}
	}
	return $shim
}
# The same for what is called after the profile is done, when the function is gone.
$QwreeyPwsh.FindExe = ${function:Find-QwreeyExe}

# git, mise and the tools it installs all speak UTF-8.
$OutputEncoding = New-Object Text.UTF8Encoding $false
try { [Console]::OutputEncoding = [Console]::InputEncoding = $OutputEncoding } catch { }

# Line editor: suggestions, the completion pager, history search.
Import-Module (Join-Path $PSScriptRoot 'lib\pager.psm1') -DisableNameChecking
& (Join-Path $PSScriptRoot 'lib\readline.ps1')

# Prompt. It goes in before mise, which wraps whatever prompt it finds.
# It is a repository of its own, here as a submodule: a clone made without
# --recurse-submodules leaves its folder empty.
if (Test-Path -LiteralPath (Join-Path $PSScriptRoot 'quietline-pwsh\quietline.psm1')) {
	Import-Module (Join-Path $PSScriptRoot 'quietline-pwsh\quietline.psm1') -DisableNameChecking
	Enable-Quietline
} else {
	Write-Warning ('qwreey-pwsh: the prompt is missing. Run this once, then open a new shell: git -C "{0}" submodule update --init' -f $PSScriptRoot)
}

# mise: tools on PATH, switched per project directory.
if (Get-Command mise -CommandType Application -ErrorAction SilentlyContinue) {
	# Windows PowerShell 5.1 cannot hook directory changes; the prompt hook covers it.
	$env:MISE_PWSH_CHPWD_WARNING = '0'
	mise activate pwsh | Out-String | Invoke-Expression
}

# Unix tools (grep and company from Git, ls by eza, cat and rm instead of
# PowerShell's) and completions - after mise, so that the tools it provides
# (eza, carapace) are found.
. (Join-Path $PSScriptRoot 'lib\unix.ps1')
. (Join-Path $PSScriptRoot 'lib\completion.ps1')

# Gets the new version of this folder. Only the way in: what it does is in
# update.ps1, which is read from disk when this is called.
function qpwsh-update { & (Join-Path $QwreeyPwsh.Root 'update.ps1') @args }

# Yours: local.ps1 is not tracked, put aliases and overrides there.
if (Test-Path -LiteralPath (Join-Path $PSScriptRoot 'local.ps1')) {
	. (Join-Path $PSScriptRoot 'local.ps1')
}

Remove-Item function:Find-QwreeyExe -ErrorAction SilentlyContinue
$global:LASTEXITCODE = 0
