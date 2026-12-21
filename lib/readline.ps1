# Line editing in the manner of fish: a grey suggestion from history as you
# type, a pager on Tab, arrows that search history by what is already typed.
#
# Everything here is PSReadLine, which ships with PowerShell. The version
# decides how much of it there is: Windows PowerShell 5.1 comes with 2.0,
# which has the menu but no suggestions; PowerShell 7 comes with 2.2 or newer.

if (-not (Get-Module PSReadLine)) { Import-Module PSReadLine -ErrorAction SilentlyContinue }
$readLine = Get-Module PSReadLine
if (-not $readLine) { return }
$readLineVersion = $readLine.Version
$esc = [string][char]27

Set-PSReadLineOption -EditMode Windows -BellStyle None
Set-PSReadLineOption -HistoryNoDuplicates -HistorySearchCursorMovesToEnd -MaximumHistoryCount 10000
Set-PSReadLineOption -ShowToolTips
# History stays in this folder, apart from the one plain PowerShell keeps.
Set-PSReadLineOption -HistorySavePath (Join-Path $QwreeyPwsh.Data 'history.txt')

# Tab opens the pager (lib/pager.psm1): candidates with their descriptions
# beside them, scrolling when there are many. PSReadLine's own menu stays on
# Ctrl+Space; it is also what Tab falls back to without the pager.
if (Get-Command Invoke-QwreeyPager -ErrorAction SilentlyContinue) {
	$pager = { param($key, $arg) Invoke-QwreeyPager $key $arg }
	Set-PSReadLineKeyHandler -Key Tab -ScriptBlock $pager -BriefDescription QwreeyPager -Description 'Complete the word, listing the candidates in a pager'
	Set-PSReadLineKeyHandler -Key Shift+Tab -ScriptBlock $pager -BriefDescription QwreeyPager -Description 'Complete the word, listing the candidates in a pager'
} else {
	Set-PSReadLineKeyHandler -Key Tab -Function MenuComplete
}
Set-PSReadLineKeyHandler -Chord Ctrl+Spacebar -Function MenuComplete
Set-PSReadLineOption -CompletionQueryItems 256
# Up and Down walk only the history that starts with what is typed.
Set-PSReadLineKeyHandler -Key UpArrow -Function HistorySearchBackward
Set-PSReadLineKeyHandler -Key DownArrow -Function HistorySearchForward
# A command that does not exist is red while it is typed (lib/highlight.psm1).
# The keys that end a line go through it, so that the next line does not
# start out red.
if (Get-Command Invoke-QwreeyLineEnd -ErrorAction SilentlyContinue) {
	Set-PSReadLineKeyHandler -Key Enter -BriefDescription AcceptLine -Description 'Accept the line' -ScriptBlock { param($key, $arg) Invoke-QwreeyLineEnd AcceptLine $key $arg }
	Set-PSReadLineKeyHandler -Chord Ctrl+c -BriefDescription CopyOrCancelLine -Description 'Copy the selection, or cancel the line' -ScriptBlock { param($key, $arg) Invoke-QwreeyLineEnd CopyOrCancelLine $key $arg }
	Set-PSReadLineKeyHandler -Key Escape -BriefDescription RevertLine -Description 'Take back all that was typed' -ScriptBlock { param($key, $arg) Invoke-QwreeyLineEnd RevertLine $key $arg }
}
# Ctrl+D on an empty line leaves, Ctrl+W takes back a word.
Set-PSReadLineKeyHandler -Chord Ctrl+d -Function DeleteCharOrExit
Set-PSReadLineKeyHandler -Chord Ctrl+w -Function BackwardKillWord

if ($readLineVersion -ge [version]'2.1.0') {
	# The suggestion: Right or End takes all of it, Ctrl+Right the next word.
	$source = 'History'
	if ($readLineVersion -ge [version]'2.2.0' -and $PSVersionTable.PSVersion -ge [version]'7.2') { $source = 'HistoryAndPlugin' }
	# PSReadLine refuses predictions when output is not a terminal (redirected,
	# or a host without VT); the rest of the setup still applies there.
	try {
		Set-PSReadLineOption -PredictionSource $source -ErrorAction Stop
		if ($readLineVersion -ge [version]'2.2.0') { Set-PSReadLineOption -PredictionViewStyle InlineView -ErrorAction Stop }
	} catch { }
	Set-PSReadLineKeyHandler -Chord Ctrl+RightArrow -ScriptBlock {
		$line = $null
		$cursor = $null
		[Microsoft.PowerShell.PSConsoleReadLine]::GetBufferState([ref]$line, [ref]$cursor)
		if ($cursor -lt $line.Length) {
			[Microsoft.PowerShell.PSConsoleReadLine]::NextWord()
		} else {
			[Microsoft.PowerShell.PSConsoleReadLine]::AcceptNextSuggestionWord()
		}
	}
}

# The escape sequence that sets the text color to RRGGBB.
function script:Get-QwreeyColor([string]$Hex) {
	$red = [Convert]::ToInt32($Hex.Substring(0, 2), 16)
	$green = [Convert]::ToInt32($Hex.Substring(2, 2), 16)
	$blue = [Convert]::ToInt32($Hex.Substring(4, 2), 16)
	return "$esc[38;2;$red;$green;${blue}m"
}

# Colors, close to what fish paints by default.
$colors = @{
	Command   = Get-QwreeyColor '87AFFF'
	Parameter = Get-QwreeyColor '5FAFD7'
	Operator  = Get-QwreeyColor '87AFAF'
	Variable  = Get-QwreeyColor '87D7AF'
	String    = Get-QwreeyColor 'D7AF5F'
	Number    = Get-QwreeyColor 'D7875F'
	Keyword   = Get-QwreeyColor 'AF87FF'
	Type      = Get-QwreeyColor '87AFAF'
	Member    = Get-QwreeyColor 'BCBCBC'
	Comment   = Get-QwreeyColor '6F6F6F'
	Error     = Get-QwreeyColor 'FF5F5F'
}
if ($readLineVersion -ge [version]'2.1.0') { $colors.InlinePrediction = Get-QwreeyColor '585858' }
try { Set-PSReadLineOption -Colors $colors } catch { }
