# The completion pager: what Tab opens, after the manner of fish.
#
#   $ git add --                                  the line being typed
#   --all            (add changes from all tracked and untracked files)
#   --dry-run        (dry run)
#   --edit           (edit current diff and apply)
#   rows 1 to 12 of 23
#   the description of the selected candidate in full
#
# Every candidate has its description beside it, the list scrolls when it is
# taller than the window, and what is selected is written into the line as you
# move. A description too long for its column is cut there, and the one of
# the selected candidate is shown whole under the list: always in the same
# place, so the eye can stay there while Tab goes through the candidates. PSReadLine's own menu
# (MenuComplete, still on Ctrl+Space) can do none of the three: it shows one
# description at a time and turns a list that does not fit into a plain dump.
#
#   Tab / Shift+Tab     next / previous         Enter    take the selection
#   arrows              move in the grid        Escape   back to what was typed
#   PageUp / PageDown   a page at a time        typing   narrows the list
#
# A candidate is a CompletionResult: ListItemText is its name, optionally led
# by a color sequence of its own, and ToolTip is its description.

$script:ESC      = [string][char]27
$script:RESET    = "$ESC[0m"
$script:ERASE    = "$ESC[2K"
$script:ELLIPSIS = [string][char]0x2026
$script:ReadLine = $null   # PSReadLine's entry points; it may load after this module does

$script:Config = @{
	MaxRows = 16   # rows shown at once; the rest scroll
	ScrollMargin = 2   # rows kept in view past the selected one while the list scrolls; the selection reaches the edge only where the list ends
	FillAcross = $true   # candidates run along a row and then down, so that going through them only ever scrolls on; $false runs them down a column, as fish does
	MaxDetailRows = 3   # lines under the list for the selected description in full
	DetailAlways = $true   # show it there even when its column has it whole; $false for the cut ones only
	MaxWidth = 0   # cells the list may take; 0 for the whole window
	ResizePollMs = 100   # how often, while waiting for a key, the window is checked for a new size; 0 for never

	# Colors, as RRGGBB. A candidate that brings its own color keeps it.
	ColorText         = 'D0D0D0'
	ColorDirectory    = '698EFF'
	ColorCommand      = '87AFFF'
	ColorParameter    = '5FAFD7'
	ColorVariable     = '87D7AF'
	ColorMember       = 'BCBCBC'
	ColorKeyword      = 'AF87FF'
	ColorDescription  = 'B3A06D'
	ColorStatus       = '8A8A8A'
	ColorSelectedBack = '3A3A3A'
}

$script:ColorCache = @{}   # sequences already built, by color and plane

# The sequence that sets the text color, or the background, to an RRGGBB color.
function Get-QpColor([string]$Hex, [bool]$Background) {
	$key = "$Hex$Background"
	$hit = $script:ColorCache[$key]
	if ($hit) { return $hit }

	$red = [Convert]::ToInt32($Hex.Substring(0, 2), 16)
	$green = [Convert]::ToInt32($Hex.Substring(2, 2), 16)
	$blue = [Convert]::ToInt32($Hex.Substring(4, 2), 16)
	$plane = 38
	if ($Background) { $plane = 48 }

	$sequence = "$ESC[$plane;2;$red;$green;${blue}m"
	$script:ColorCache[$key] = $sequence
	return $sequence
}

# Terminal cells a string takes: 2 for Hangul / CJK / fullwidth, 1 otherwise.
#
# The prompt module has to stand on its own, so its function cannot be called
# from here; tests/headless.ps1 checks that the two bodies stay the same.
# @copy-of: quietline-pwsh/librender.ps1#Get-QtmWidth
function Get-QpWidth([string]$Text) {
	$width = 0

	foreach ($char in $Text.ToCharArray()) {
		$codePoint = [int]$char

		# Below the first wide block
		if ($codePoint -lt 0x1100) { $width++ }
		# Low half of a surrogate pair, counted with the high half
		elseif ($codePoint -ge 0xDC00 -and $codePoint -le 0xDFFF) { }
		# High half of a surrogate pair: emoji and CJK extensions, taken as wide
		elseif ($codePoint -ge 0xD800 -and $codePoint -le 0xDBFF) { $width += 2 }
		# Hangul, CJK and fullwidth blocks
		elseif (($codePoint -le 0x115F) -or
			($codePoint -ge 0x2E80 -and $codePoint -le 0xA4CF) -or
			($codePoint -ge 0xAC00 -and $codePoint -le 0xD7A3) -or
			($codePoint -ge 0xF900 -and $codePoint -le 0xFAFF) -or
			($codePoint -ge 0xFE30 -and $codePoint -le 0xFE4F) -or
			($codePoint -ge 0xFF00 -and $codePoint -le 0xFF60) -or
			($codePoint -ge 0xFFE0 -and $codePoint -le 0xFFE6)) { $width += 2 }
		# Anything between or above those blocks
		else { $width++ }
	}

	return $width
}

# Text cut to a number of cells, the cut marked with an ellipsis.
# Known is the width of the text, which every caller already has.
function Limit-QpText([string]$Text, [int]$Width, [int]$Known) {
	if ($Width -le 0) { return '' }
	if ($Known -le $Width) { return $Text }

	# Keep what fits beside the ellipsis
	$kept = New-Object System.Text.StringBuilder
	$keptW = 0
	foreach ($char in $Text.ToCharArray()) {
		$charW = Get-QpWidth ([string]$char)
		if ($keptW + $charW -gt $Width - 1) { break }
		[void]$kept.Append($char)
		$keptW += $charW
	}

	return $kept.ToString() + $script:ELLIPSIS
}

# Text broken into lines of a number of cells, at spaces where it can be.
# What is left after the last line allowed is cut.
function Split-QpText([string]$Text, [int]$Width, [int]$MaxLines) {
	$lines = New-Object System.Collections.Generic.List[string]
	$line = ''
	$lineW = 0

	foreach ($word in ($Text -split ' ')) {
		$wordW = Get-QpWidth $word

		while ($wordW -gt $Width) {
			# A word wider than a line fills what is left of this one and goes on.
			$room = $Width - $lineW
			if ($lineW -gt 0) { $room-- }

			$head = New-Object System.Text.StringBuilder
			$headW = 0
			$i = 0
			while ($i -lt $word.Length) {
				$charW = Get-QpWidth ([string]$word[$i])
				if ($headW + $charW -gt $room) { break }
				[void]$head.Append($word[$i])
				$headW += $charW
				$i++
			}

			if ($lineW -gt 0 -and $headW -gt 0) { $line += ' ' }
			$lines.Add($line + $head.ToString())
			$line = ''
			$lineW = 0
			$word = $word.Substring($i)
			$wordW -= $headW
		}

		# Start a new line when the word does not fit on this one
		if ($lineW -gt 0 -and $lineW + 1 + $wordW -gt $Width) {
			$lines.Add($line)
			$line = ''
			$lineW = 0
		}

		if ($lineW -gt 0) {
			$line += ' '
			$lineW++
		}
		$line += $word
		$lineW += $wordW
	}
	if ($line) { $lines.Add($line) }

	# Cut what runs past the last line allowed
	if ($lines.Count -gt $MaxLines) {
		$last = $lines[$MaxLines - 1] + ' ' + $lines[$MaxLines]
		$kept = New-Object System.Collections.Generic.List[string]
		for ($i = 0; $i -lt $MaxLines - 1; $i++) { $kept.Add($lines[$i]) }
		$kept.Add((Limit-QpText $last $Width (Get-QpWidth $last)))
		$lines = $kept
	}

	return ,$lines
}

# The configured color, as RRGGBB, for a candidate of a completion result type.
function Get-QpTypeColor([string]$Type) {
	$cfg = $script:Config

	switch ($Type) {
		'ProviderContainer' { return $cfg.ColorDirectory }
		'Command'           { return $cfg.ColorCommand }
		'ParameterName'     { return $cfg.ColorParameter }
		'Variable'          { return $cfg.ColorVariable }
		'Property'          { return $cfg.ColorMember }
		'Method'            { return $cfg.ColorMember }
		'Keyword'           { return $cfg.ColorKeyword }
		'Type'              { return $cfg.ColorKeyword }
	}

	return $cfg.ColorText
}

# Completion results as pager items: name, color, description, and the widths.
# A result with nothing to insert is left out.
#
# A tooltip is a description when it says something the name does not: not the
# name again, not the full path of a file, not the syntax of a command.
function ConvertTo-QpItems($Results) {
	$items = New-Object System.Collections.Generic.List[object]
	$ansi = "$ESC\[[0-9;]*m"

	foreach ($match in $Results) {
		if (-not $match.CompletionText) { continue }

		# Take the name and its color
		$type = [string]$match.ResultType
		$listed = $match.ListItemText
		$style = ''
		if ($listed -and $listed.StartsWith($script:ESC)) {
			# Named by its source in a color of its own.
			$lead = [regex]::Match($listed, "^(?:$ansi)+")
			$style = $lead.Value
			$listed = [regex]::Replace($listed, $ansi, '')
		}
		if (-not $listed) { $listed = $match.CompletionText }
		if (-not $style) { $style = Get-QpColor (Get-QpTypeColor $type) $false }

		# Take the tooltip as a description when it adds to the name
		$desc = ''
		$tip = $match.ToolTip
		if ($tip -and $type -ne 'ProviderItem' -and $type -ne 'ProviderContainer') {
			$tip = ([regex]::Replace($tip, '\s+', ' ')).Trim()
			$isPath = $tip -match '^([A-Za-z]:[\\/]|\\\\|/)'
			$isSyntax = $type -eq 'Command' -and $tip.StartsWith($listed, [StringComparison]::OrdinalIgnoreCase)
			if ($tip -and $tip -ne $listed -and $tip -ne $match.CompletionText.Trim() -and -not $isPath -and -not $isSyntax) {
				$desc = $tip
			}
		}

		$items.Add(@{
			Text  = $match.CompletionText
			Name  = $listed
			NameW = Get-QpWidth $listed
			Style = $style
			Desc  = $desc
			DescW = Get-QpWidth $desc
		})
	}

	return ,$items
}

# What the candidates all start with: Tab types that much on its own.
function Get-QpCommonPrefix($Items) {
	$prefix = $Items[0].Text.TrimEnd()

	foreach ($item in $Items) {
		$text = $item.Text
		$limit = [Math]::Min($prefix.Length, $text.Length)
		$i = 0
		while ($i -lt $limit -and [char]::ToLowerInvariant($prefix[$i]) -eq [char]::ToLowerInvariant($text[$i])) { $i++ }
		$prefix = $prefix.Substring(0, $i)
		if (-not $prefix) { break }
	}

	return $prefix
}

$script:NativeCompleters = $null   # the engine's table of native completers, once found

# What a native command's completer answers for a bare "-" or "--", or nothing.
# The answer is a table of Results and the Index and Length of the word.
#
# Windows PowerShell 5.1 never asks a native command's completer about a bare
# "-" or "--": it reads the one as an operator and the other as the end of
# the parameters, and "git add --" completes to nothing. For such a word the
# completer registered for the command is found and asked directly. The table
# of completers has no public way in, hence the reflection; 5.1 is frozen, and
# where the table is not found the answer is simply nothing.
function Get-QpNativeResults([string]$Line, [int]$Cursor) {
	# Take the word before the cursor
	$start = $Cursor
	while ($start -gt 0 -and -not [char]::IsWhiteSpace($Line[$start - 1])) { $start-- }
	$word = $Line.Substring($start, $Cursor - $start)
	if ($word -notmatch '^--?$') { return $null }

	try {
		# Find the engine's table of completers
		if ($null -eq $script:NativeCompleters) {
			$flags = [Reflection.BindingFlags]'Instance, NonPublic'
			$context = $ExecutionContext.GetType().GetField('_context', $flags).GetValue($ExecutionContext)
			$script:NativeCompleters = $context.GetType().GetProperty('NativeArgumentCompleters', $flags).GetValue($context)
		}
		if (-not $script:NativeCompleters) { return $null }

		# Find the command the word belongs to
		$tokens = $null
		$errors = $null
		$ast = [System.Management.Automation.Language.Parser]::ParseInput($Line, [ref]$tokens, [ref]$errors)
		$commands = $ast.FindAll({
			param($node)
			$node -is [System.Management.Automation.Language.CommandAst] -and
				$node.Extent.StartOffset -lt $start -and $node.Extent.EndOffset -ge $start
		}, $true)
		$command = $commands | Select-Object -Last 1
		if (-not $command) { return $null }

		$name = $command.GetCommandName()
		if (-not $name) { return $null }
		$name = [IO.Path]::GetFileNameWithoutExtension($name)

		# Ask the completer registered under its name
		$completer = $null
		foreach ($key in @($script:NativeCompleters.Keys)) {
			if ($key -eq $name) {
				$completer = $script:NativeCompleters[$key]
				break
			}
		}
		if (-not $completer) { return $null }

		$results = @(& $completer $word $command $Cursor | Where-Object { $_ -is [System.Management.Automation.CompletionResult] })
		if ($results.Count -eq 0) { return $null }

		return @{ Results = $results; Index = $start; Length = $word.Length }
	} catch {
		return $null
	}
}

# The candidates for the word at the cursor, or nothing when there are none.
# The table has Items, the Index the word starts at, and Current, the word now.
function Get-QpState {
	$line = $null
	$cursor = $null
	$script:ReadLine::GetBufferState([ref]$line, [ref]$cursor)

	# Ask the engine
	$completion = $null
	try {
		$completion = [System.Management.Automation.CommandCompletion]::CompleteInput($line, $cursor, $null)
	} catch { }

	# Take its answer, or the native completer's when it has none
	$results = $null
	$index = -1
	$length = 0
	if ($completion -and $completion.CompletionMatches.Count -gt 0) {
		$results = $completion.CompletionMatches
		$index = $completion.ReplacementIndex
		$length = $completion.ReplacementLength
	} else {
		$native = Get-QpNativeResults $line $cursor
		if ($native) {
			$results = $native.Results
			$index = $native.Index
			$length = $native.Length
		}
	}
	if (-not $results) { return $null }

	$items = ConvertTo-QpItems $results
	if ($items.Count -eq 0) { return $null }
	if ($index -lt 0 -or $index + $length -gt $line.Length) { return $null }

	return @{
		Items   = $items
		Index   = $index
		Current = $line.Substring($index, $length)
	}
}

# Puts text in place of a stretch of the line and leaves the cursor after it.
function Set-QpText([int]$Index, [int]$Length, [string]$Text) {
	if ($Length -eq 0) {
		$script:ReadLine::SetCursorPosition($Index)
		$script:ReadLine::Insert($Text)
	} else {
		$script:ReadLine::Replace($Index, $Length, $Text)
	}
	$script:ReadLine::SetCursorPosition($Index + $Text.Length)
}

# The screen rows the input starts and ends on, where its cursor is in the
# text and on which row. The rows are found by sending the cursor there.
function Get-QpInputRows {
	$line = $null
	$cursor = $null
	$script:ReadLine::GetBufferState([ref]$line, [ref]$cursor)

	$script:ReadLine::SetCursorPosition(0)
	$top = [Console]::CursorTop
	$script:ReadLine::SetCursorPosition($line.Length)
	$bottom = [Console]::CursorTop
	$script:ReadLine::SetCursorPosition($cursor)
	$cursorRow = [Console]::CursorTop

	return @{ Top = $top; Bottom = $bottom; Cursor = $cursor; CursorRow = $cursorRow }
}

# The grid for a list of items: columns, rows, rows shown, and every cell drawn.
# MaxVisible is the number of screen rows the pager may take.
#
# With descriptions there are as many columns (three at most) as leave each
# description some forty cells: a description cut to a few words explains
# nothing, and a list that is longer for it scrolls. Without descriptions, as
# many columns as fit.
#
# The candidates run along the rows (FillAcross) or down the columns. A list
# scrolls up and down only: run along the rows, going through it never comes
# back to the top before the end. Run down the columns, as fish does, the
# bottom of each column is followed by the top of the next one.
#
# The selected description gets lines under the list, as many as the longest
# description needs, to be shown in full. With DetailAlways off there are
# none unless a description is cut in its column.
function New-QpLayout($Items, [int]$MaxVisible) {
	$cfg = $script:Config

	# Take the width the list may have
	$width = 80
	try { $width = [Console]::WindowWidth - 1 } catch { }
	if ($cfg.MaxWidth -gt 0 -and $cfg.MaxWidth -lt $width) { $width = [int]$cfg.MaxWidth }

	# Find the widest name and description
	$maxName = 0
	$maxDesc = 0
	foreach ($item in $Items) {
		if ($item.NameW -gt $maxName) { $maxName = $item.NameW }
		if ($item.DescW -gt $maxDesc) { $maxDesc = $item.DescW }
	}

	# Choose the number of columns and the width of their parts
	$nameW = [Math]::Min($maxName, [Math]::Max(8, [int]($width * 0.45)))
	$descW = 0
	$columns = 1
	if ($maxDesc -gt 0) {
		$wanted = $maxDesc + 2   # the parentheses
		for ($count = 3; $count -ge 1; $count--) {
			$room = [Math]::Floor(($width + 2) / $count) - 2 - $nameW - 2
			if ($count -eq 1 -or $room -ge [Math]::Min($wanted, 42)) {
				$columns = $count
				$descW = [int][Math]::Max(0, [Math]::Min($room, $wanted))
				break
			}
		}
	} else {
		$columns = [int][Math]::Max(1, [Math]::Floor(($width + 2) / ($nameW + 2)))
	}
	if ($columns -gt $Items.Count) { $columns = $Items.Count }
	$rows = [int][Math]::Ceiling($Items.Count / $columns)

	# Reserve lines under the list for the selected description
	$detail = 0
	if ($descW -gt 0 -and ($cfg.DetailAlways -or $maxDesc -gt $descW - 2)) {
		$detail = [int][Math]::Max(1, [Math]::Min($cfg.MaxDetailRows, [Math]::Ceiling($maxDesc / [Math]::Max(1, $width - 8))))
		if ($MaxVisible - $detail -lt 4) { $detail = [Math]::Max(0, [Math]::Min($detail, $MaxVisible - 4)) }
	}
	$visible = [Math]::Max(1, [Math]::Min($rows, [Math]::Min($cfg.MaxRows, $MaxVisible - $detail)))

	# Count the candidates from one to the one beside it, the lines there are
	# of them, and the candidates a page goes through
	$across = [bool]$cfg.FillAcross
	$stride = $rows
	$lines = $columns
	$page = $visible
	if ($across) {
		$stride = $columns
		$lines = $rows
		$page = $visible * $columns
	}

	# Build each cell once, plain and selected, so drawing a page only joins them
	$descColor = Get-QpColor $cfg.ColorDescription $false
	$back = Get-QpColor $cfg.ColorSelectedBack $true
	$cells = New-Object 'object[]' $Items.Count
	for ($i = 0; $i -lt $Items.Count; $i++) {
		$item = $Items[$i]
		$name = Limit-QpText $item.Name $nameW $item.NameW
		$namePad = ' ' * ($nameW - [Math]::Min($item.NameW, $nameW))
		$tail = ''
		if ($descW -gt 0) {
			$tail = ' ' * ($descW + 2)
			if ($item.Desc) {
				$desc = Limit-QpText $item.Desc ($descW - 2) $item.DescW
				$used = [Math]::Min($item.DescW, $descW - 2) + 2
				$tail = '  ' + $descColor + '(' + $desc + ')' + (' ' * ($descW - $used))
			}
		}
		$cells[$i] = @(
			($item.Style + $name + $namePad + $tail + $script:RESET),
			($back + "$ESC[1m" + $item.Style + $name + $namePad + $tail + $script:RESET)
		)
	}

	return @{
		Columns   = $columns
		Rows      = $rows
		Visible   = $visible
		Across    = $across
		Stride    = $stride
		Lines     = $lines
		Page      = $page
		Cells     = $cells
		Detail    = $detail
		DescWidth = $descW - 2
		Width     = $width
	}
}

# The place in the list of the candidate at a row and a column of the grid.
# It is past the last candidate where the grid has none.
function Get-QpIndex($Layout, [int]$Row, [int]$Column) {
	if ($Layout.Across) { return $Row * $Layout.Columns + $Column }
	return $Column * $Layout.Rows + $Row
}

# The row of the grid a candidate is on.
function Get-QpRow($Layout, [int]$Index) {
	if ($Layout.Across) { return [int][Math]::Floor($Index / $Layout.Columns) }
	return $Index % $Layout.Rows
}

# The first row to show so that the selected candidate is in view, given the
# first row shown now.
#
# The list scrolls before the selection is at the edge: ScrollMargin rows past
# it stay in view. At the first and the last row there are none to show, and
# the selection at the edge says that the list ends there.
function Get-QpScroll($Layout, [int]$Selected, [int]$Scroll) {
	if ($Selected -lt 0) { return $Scroll }

	$row = Get-QpRow $Layout $Selected
	$margin = [int][Math]::Max(0, [Math]::Min([double]$script:Config.ScrollMargin, [Math]::Floor(($Layout.Visible - 1) / 2)))
	if ($row - $margin -lt $Scroll) { $Scroll = $row - $margin }
	elseif ($row + $margin -ge $Scroll + $Layout.Visible) { $Scroll = $row + $margin - $Layout.Visible + 1 }

	return [Math]::Max(0, [Math]::Min($Scroll, $Layout.Rows - $Layout.Visible))
}

# The candidate a key moves to from the selected one (-1 for none), or
# nothing for a key that does not move.
#
# Tab goes to the next candidate, and so do the arrows of the direction the
# candidates run in: at the end of a row or a column they go on to the next.
# The other two arrows stay in their row or column and wrap around in it.
function Get-QpMove($Layout, [int]$Count, [int]$Selected, [string]$Key, [bool]$Shift) {
	# Name what the key does in this grid
	$step = $Key
	$steps = @{ DownArrow = 'Next'; UpArrow = 'Previous'; RightArrow = 'Beside'; LeftArrow = 'BesideBack' }
	if ($Layout.Across) { $steps = @{ RightArrow = 'Next'; LeftArrow = 'Previous'; DownArrow = 'Beside'; UpArrow = 'BesideBack' } }
	if ($steps.ContainsKey($Key)) { $step = $steps[$Key] }
	if ($Key -eq 'Tab') {
		$step = 'Next'
		if ($Shift) { $step = 'Previous' }
	}

	switch ($step) {
		# Next candidate, wrapping to the first
		'Next' { return ($Selected + 1) % $Count }
		# Previous candidate, wrapping to the last
		'Previous' {
			if ($Selected -le 0) { return $Count - 1 }
			return $Selected - 1
		}
		# The one beside it, wrapping to the first of its row or column
		'Beside' {
			if ($Selected -lt 0) { return 0 }
			$move = $Selected + $Layout.Stride
			if ($move -ge $Count) { $move = $Selected % $Layout.Stride }
			return $move
		}
		# The one beside it the other way, wrapping to the last of its row or column
		'BesideBack' {
			# With nothing selected Up starts from the last candidate, as it always has
			if ($Selected -lt 0 -and $Layout.Across) { return $Count - 1 }
			if ($Selected -lt 0) { return 0 }
			$move = $Selected - $Layout.Stride
			if ($move -lt 0) {
				$move = ($Layout.Lines - 1) * $Layout.Stride + ($Selected % $Layout.Stride)
				while ($move -ge $Count) { $move -= $Layout.Stride }
			}
			return $move
		}
		# A page on, no further than the last candidate
		'PageDown' { return [Math]::Min($Count - 1, [Math]::Max(0, $Selected) + $Layout.Page) }
		# A page back, no further than the first candidate
		'PageUp' { return [Math]::Max(0, $Selected - $Layout.Page) }
	}

	return $null
}

$script:PageBottom = $null   # last screen row taken for the pager, while it is open
$script:ExtraLines = 0   # ExtraPromptLineCount of PSReadLine, read when the pager opens
$script:PromptWidths = @()   # cells taken on each row of the prompt above the input, read when a page is drawn

# The cells taken on each row of the prompt above the input, or nothing when
# the screen cannot be read. Blank cells at the end of a row are not counted.
function Get-QpPromptWidths([int]$InputTop) {
	$widths = @()
	$first = $InputTop - $script:ExtraLines
	if ($script:ExtraLines -le 0 -or $first -lt 0) { return ,$widths }

	try {
		$last = [Console]::BufferWidth - 1
		$rect = New-Object System.Management.Automation.Host.Rectangle 0, $first, $last, ($InputTop - 1)
		$cells = $Host.UI.RawUI.GetBufferContents($rect)
		for ($row = 0; $row -lt $script:ExtraLines; $row++) {
			$used = $last + 1
			while ($used -gt 0 -and $cells.GetValue($row, $used - 1).Character -eq ' ') { $used-- }
			$widths += $used
		}
	} catch { $widths = @() }
	return ,$widths
}

# The room the pager can have: the window, less the prompt and the input.
function Get-QpRoom {
	$inputRows = Get-QpInputRows
	$height = 24
	try { $height = [Console]::WindowHeight } catch { }
	return [Math]::Max(1, $height - ($inputRows.Bottom - $inputRows.Top + 1) - $script:ExtraLines - 2)
}

# Draws the page under the input: the rows in view, the status, the detail.
# Room is taken for it first, and the cursor ends where it was in the input.
function Show-QpPage($Items, $Layout, [int]$Selected, [int]$Scroll) {
	$status = $Layout.Rows -gt $Layout.Visible
	$height = $Layout.Visible + $Layout.Detail
	if ($status) { $height++ }
	$inputRows = Get-QpInputRows

	# Make room under the input
	if ($null -eq $script:PageBottom -or $inputRows.Bottom + $height -gt $script:PageBottom) {
		[Console]::SetCursorPosition(0, $inputRows.Bottom)
		[Console]::Write("`n" * $height)

		# At the bottom of the screen this scrolls everything up: PSReadLine has to be told where its prompt went
		$scrolled = $inputRows.Bottom + $height - [Console]::CursorTop
		if ($scrolled -gt 0) {
			$promptTop = [Math]::Max(0, $inputRows.Top - $script:ExtraLines - $scrolled)
			$script:ReadLine::InvokePrompt($null, $promptTop)
			$inputRows = Get-QpInputRows
		}
		$script:PageBottom = $inputRows.Bottom + $height
	}

	[Console]::CursorVisible = $false
	$top = $inputRows.Bottom + 1

	# Draw the rows in view
	for ($r = 0; $r -lt $Layout.Visible; $r++) {
		$rowText = New-Object System.Text.StringBuilder
		for ($c = 0; $c -lt $Layout.Columns; $c++) {
			$i = Get-QpIndex $Layout ($Scroll + $r) $c
			if ($i -ge $Items.Count) { break }
			if ($c -gt 0) { [void]$rowText.Append('  ') }
			$variant = 0
			if ($i -eq $Selected) { $variant = 1 }
			[void]$rowText.Append($Layout.Cells[$i][$variant])
		}
		[Console]::SetCursorPosition(0, $top + $r)
		[Console]::Write($script:ERASE + $rowText.ToString())
	}

	# Say which rows are in view when there are more
	$next = $top + $Layout.Visible
	if ($status) {
		$last = [Math]::Min($Layout.Rows, $Scroll + $Layout.Visible)
		[Console]::SetCursorPosition(0, $next)
		[Console]::Write($script:ERASE + (Get-QpColor $script:Config.ColorStatus $false) + "rows $($Scroll + 1) to $last of $($Layout.Rows)" + $script:RESET)
		$next++
	}

	# Show the selected description in full
	$shown = $Layout.Detail -gt 0 -and $Selected -ge 0 -and $Items[$Selected].Desc
	if ($shown -and -not $script:Config.DetailAlways) { $shown = $Items[$Selected].DescW -gt $Layout.DescWidth }
	if ($shown) {
		$color = Get-QpColor $script:Config.ColorDescription $false
		foreach ($text in (Split-QpText $Items[$Selected].Desc $Layout.Width $Layout.Detail)) {
			[Console]::SetCursorPosition(0, $next)
			[Console]::Write($script:ERASE + $color + $text + $script:RESET)
			$next++
		}
	}

	# Blank the rows left over
	for ($r = $next; $r -le $script:PageBottom; $r++) {
		[Console]::SetCursorPosition(0, $r)
		[Console]::Write($script:ERASE)
	}

	$script:ReadLine::SetCursorPosition($inputRows.Cursor)
	$script:PromptWidths = Get-QpPromptWidths $inputRows.Top
	[Console]::CursorVisible = $true
}

# Blanks the rows the pager took and gives them up.
function Clear-QpPage {
	if ($null -eq $script:PageBottom) { return }
	$inputRows = Get-QpInputRows
	for ($r = $inputRows.Bottom + 1; $r -le $script:PageBottom; $r++) {
		[Console]::SetCursorPosition(0, $r)
		[Console]::Write($script:ERASE)
	}
	$script:PageBottom = $null
	$script:ReadLine::SetCursorPosition($inputRows.Cursor)
}

# Finds the prompt again in a window that got another size, blanks it and
# everything under it, draws it and the input for that size and gives up the
# rows the pager took.
#
# A terminal folds the lines that do not fit a narrower window and moves what
# is under them: the rows drawn are no longer the rows remembered, here or in
# PSReadLine, which goes on drawing where the input was. What the terminal
# does carry along is the cursor, and it was left in the input. The prompt
# starts as many rows above it as its lines take now that they are folded.
function Reset-QpPage {
	$cursorTop = [Console]::CursorTop
	$width = 0
	try { $width = [Console]::BufferWidth } catch { }
	[Console]::CursorVisible = $false

	# Count the rows of the prompt above the input
	$above = $script:ExtraLines
	if ($width -gt 0 -and $script:PromptWidths.Count -eq $script:ExtraLines) {
		$above = 0
		foreach ($used in $script:PromptWidths) { $above += [Math]::Max(1, [int][Math]::Ceiling($used / $width)) }
	}

	# Blank everything from there on and draw the prompt, taking the cursor to
	# be on the first row of the input. When it is on a later one the prompt
	# starts that much higher: begun too low it is begun again, begun too high
	# it would be over the lines before it.
	$promptTop = [Math]::Max(0, $cursorTop - $above)
	foreach ($pass in 1, 2) {
		[Console]::SetCursorPosition(0, $promptTop)
		[Console]::Write("$ESC[J")
		$script:ReadLine::InvokePrompt($null, $promptTop)

		$inputRows = Get-QpInputRows
		$later = $inputRows.CursorRow - $inputRows.Top
		if ($later -eq 0 -or $promptTop -eq 0) { break }
		$promptTop = [Math]::Max(0, $promptTop - $later)
	}

	$script:PageBottom = $null
	[Console]::CursorVisible = $true
}

# The size of the window, as one value to compare.
function Get-QpWindowSize {
	try { return "$([Console]::WindowWidth)x$([Console]::WindowHeight)" } catch { return '' }
}

# The next key, or $null as soon as the window is not of the size given.
function Read-QpKey([string]$Size) {
	$pause = [int]$script:Config.ResizePollMs
	if ($pause -le 0) { return [Console]::ReadKey($true) }

	while ($true) {
		if ((Get-QpWindowSize) -ne $Size) { return $null }
		if ([Console]::KeyAvailable) { return [Console]::ReadKey($true) }
		[Threading.Thread]::Sleep($pause)
	}
}

# Completes the word at the cursor, running the list until a key closes it.
function Invoke-QpPager {
	$state = Get-QpState
	if (-not $state) { return }
	$items = $state.Items
	$index = $state.Index
	$current = $state.Current

	# A single candidate is typed without a list
	if ($items.Count -eq 1) {
		Set-QpText $index $current.Length $items[0].Text
		return
	}

	# The first Tab types what is not in doubt, then opens the list.
	$prefix = Get-QpCommonPrefix $items
	if ($prefix.Length -gt $current.Length -and $prefix.StartsWith($current, [StringComparison]::OrdinalIgnoreCase)) {
		Set-QpText $index $current.Length $prefix
		$current = $prefix
	}

	$typed = $current   # the word as the user left it
	$length = $current.Length
	$selected = -1
	$scroll = 0
	$layout = $null
	$accept = $false
	$size = Get-QpWindowSize
	$script:ExtraLines = 0
	try { $script:ExtraLines = (Get-PSReadLineOption).ExtraPromptLineCount } catch { }

	try {
		while ($true) {
			if (-not $layout) { $layout = New-QpLayout $items (Get-QpRoom) }

			# Scroll to keep the selection in view
			$scroll = Get-QpScroll $layout $selected $scroll
			Show-QpPage $items $layout $selected $scroll

			$key = Read-QpKey $size
			if (-not $key) {
				# The window has another size: lay the list out again for it
				$size = Get-QpWindowSize
				Reset-QpPage
				$scroll = 0
				$layout = $null
				continue
			}
			$shift = [bool]($key.Modifiers -band [ConsoleModifiers]::Shift)
			$control = [bool]($key.Modifiers -band ([ConsoleModifiers]::Control -bor [ConsoleModifiers]::Alt))
			$count = $items.Count
			$move = Get-QpMove $layout $count $selected ([string]$key.Key) $shift

			switch ($key.Key) {
				# A key that moves is dealt with after the switch: matched here, it is kept from the default
				{ $null -ne $move } { }
				# Take the selection, or run the line without one
				'Enter' {
					# With a selection Enter only takes it; the line is run by the next Enter.
					if ($selected -lt 0) { $accept = $true }
					return
				}
				# Close the list and put back what was typed
				'Escape' {
					if ($selected -ge 0) { Set-QpText $index $length $typed }
					return
				}
				# Leave the selection, or delete a character and list again
				'Backspace' {
					if ($selected -ge 0) {
						# Out of the selection, back to the typed word.
						Set-QpText $index $length $typed
						$length = $typed.Length
						$selected = -1
						continue
					}

					$script:ReadLine::BackwardDeleteChar()
					$state = Get-QpState
					if (-not $state) { return }

					$items = $state.Items
					$index = $state.Index
					$typed = $state.Current
					$length = $typed.Length
					$selected = -1
					$scroll = 0
					$layout = $null
					continue
				}
				# A control key closes the list, a character narrows it
				default {
					$char = $key.KeyChar
					if ($control -and $key.Key -eq 'C') {
						if ($selected -ge 0) { Set-QpText $index $length $typed }
						return
					}
					if ($control -or [char]::IsControl($char)) { return }

					# Typing goes into the line and narrows the list; a space ends the word.
					$script:ReadLine::Insert([string]$char)
					if ($char -eq ' ') { return }
					$state = Get-QpState
					if (-not $state) { return }

					$items = $state.Items
					$index = $state.Index
					$typed = $state.Current
					$length = $typed.Length
					$selected = -1
					$scroll = 0
					$layout = $null
					continue
				}
			}

			# Write the candidate moved to into the line
			if ($null -ne $move) {
				$selected = $move
				$text = $items[$selected].Text
				Set-QpText $index $length $text
				$length = $text.Length
			}
		}
	} finally {
		Clear-QpPage
		[Console]::CursorVisible = $true
		if ($accept) { $script:ReadLine::AcceptLine() }
	}
}

function Invoke-QwreeyPager {
	<# .SYNOPSIS Completes the word at the cursor, listing the candidates in a pager. Bound to Tab. #>
	param($key, $arg)
	try {
		if (-not $script:ReadLine) { $script:ReadLine = 'Microsoft.PowerShell.PSConsoleReadLine' -as [type] }
		if (-not $script:ReadLine) { return }
		Invoke-QpPager
	} catch {
		# A completion that went wrong must not take the line editor with it.
		$script:LastError = $_
		try { Clear-QpPage; [Console]::CursorVisible = $true } catch { }
	}
}

function Get-QwreeyPagerConfig {
	<# .SYNOPSIS The live configuration table of the pager: MaxRows and colors. #>
	return $script:Config
}

function Get-QwreeyPagerError {
	<# .SYNOPSIS The last error the pager swallowed, if any. #>
	return $script:LastError
}

Export-ModuleMember -Function Invoke-QwreeyPager, Get-QwreeyPagerConfig, Get-QwreeyPagerError
