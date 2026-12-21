# Loads the profile, then types into this console as a user would, so that
# PSReadLine, the Tab menu and the idle repaint are exercised for real.
param([string]$Root = (Split-Path $PSScriptRoot -Parent), [string]$Repo = (Join-Path $env:TEMP 'qwreey-pwsh-testrepo'), [string]$Scenario = 'basic')

Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
using System.Threading;
public static class KeyFeeder {
	[StructLayout(LayoutKind.Explicit, CharSet = CharSet.Unicode)]
	struct INPUT_RECORD {
		[FieldOffset(0)] public ushort EventType;
		[FieldOffset(4)] public int bKeyDown;
		[FieldOffset(8)] public ushort wRepeatCount;
		[FieldOffset(10)] public ushort wVirtualKeyCode;
		[FieldOffset(12)] public ushort wVirtualScanCode;
		[FieldOffset(14)] public char UnicodeChar;
		[FieldOffset(16)] public uint dwControlKeyState;
	}
	[DllImport("kernel32.dll", SetLastError = true)] static extern IntPtr GetStdHandle(int n);
	[DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
	static extern bool WriteConsoleInputW(IntPtr h, INPUT_RECORD[] buf, uint len, out uint written);
	[DllImport("user32.dll")] static extern short VkKeyScanW(char ch);
	[StructLayout(LayoutKind.Sequential)] struct RECT { public int Left, Top, Right, Bottom; }
	[DllImport("kernel32.dll")] static extern IntPtr GetConsoleWindow();
	[DllImport("user32.dll")] static extern IntPtr GetAncestor(IntPtr h, uint which);
	[DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr h, out RECT rect);
	[DllImport("user32.dll")] static extern bool SetWindowPos(IntPtr h, IntPtr after, int x, int y, int width, int height, uint flags);

	// Makes the window this console is shown in so many percent as wide and
	// as high as it is. In Windows Terminal the console has a hidden window
	// of its own, owned by the one that is seen.
	static void Resize(int widthPercent, int heightPercent) {
		IntPtr window = GetAncestor(GetConsoleWindow(), 3);
		RECT rect;
		if (!GetWindowRect(window, out rect)) return;
		int width = (rect.Right - rect.Left) * widthPercent / 100;
		int height = (rect.Bottom - rect.Top) * heightPercent / 100;
		SetWindowPos(window, IntPtr.Zero, 0, 0, width, height, 0x16);
	}

	static void Key(ushort vk, char ch, uint state) {
		var recs = new INPUT_RECORD[2];
		for (int i = 0; i < 2; i++) {
			recs[i].EventType = 1;
			recs[i].bKeyDown = i == 0 ? 1 : 0;
			recs[i].wRepeatCount = 1;
			recs[i].wVirtualKeyCode = vk;
			recs[i].UnicodeChar = ch;
			recs[i].dwControlKeyState = state;
		}
		uint written;
		WriteConsoleInputW(GetStdHandle(-10), recs, 2, out written);
	}
	static void Step(string step) {
		if (step.StartsWith("{WAIT:")) { Thread.Sleep(int.Parse(step.Substring(6, step.Length - 7))); return; }
		if (step.StartsWith("{WIDTH:")) { Resize(int.Parse(step.Substring(7, step.Length - 8)), 100); return; }
		if (step.StartsWith("{HEIGHT:")) { Resize(100, int.Parse(step.Substring(8, step.Length - 9))); return; }
		switch (step) {
			case "{ENTER}": Key(0x0D, '\r', 0); return;
			case "{TAB}":   Key(0x09, '\t', 0); return;
			case "{ESC}":   Key(0x1B, (char)27, 0); return;
			case "{UP}":    Key(0x26, '\0', 0x100); return;
			case "{DOWN}":  Key(0x28, '\0', 0x100); return;
			case "{RIGHT}": Key(0x27, '\0', 0x100); return;
			case "{CTRL+RIGHT}": Key(0x27, '\0', 0x108); return;
			case "{CTRL+C}": Key(0x43, (char)3, 0x08); return;
			case "{F9}":    Key(0x78, '\0', 0); return;
			case "{CTRL+Z}": Key(0x5A, (char)26, 0x08); return;
			case "{CTRL+Y}": Key(0x59, (char)25, 0x08); return;
		}
		foreach (char ch in step) {
			short scan = VkKeyScanW(ch);
			uint state = (scan & 0x100) != 0 ? 0x10u : 0u;
			Key((ushort)(scan & 0xFF), ch, state);
			Thread.Sleep(15);
		}
	}
	public static void Run(string[] steps, int delayMs) {
		var t = new Thread(() => {
			Thread.Sleep(1500);
			foreach (var s in steps) { Step(s); Thread.Sleep(delayMs); }
		});
		t.IsBackground = true;
		t.Start();
	}
}
'@

. (Join-Path $Root 'profile.ps1')

$steps = switch ($Scenario) {
	'basic' {
		"cd $Repo", '{ENTER}', '{WAIT:800}',
		'git nope', '{ENTER}', '{WAIT:800}',
		'nosuchcmd', '{ENTER}', '{WAIT:800}',
		'{ENTER}', '{WAIT:500}',
		'(Get-QuietlinePrompt duration).Options.ThresholdMs = 1000', '{ENTER}', '{WAIT:500}',
		'Start-Sleep 2', '{ENTER}', '{WAIT:2800}',
		'git sw', '{TAB}', '{WAIT:800}', ' ', '{TAB}', '{WAIT:1200}'
	}
	'menu' {
		"cd $Repo", '{ENTER}', '{WAIT:800}',
		'git ', '{TAB}', '{WAIT:1500}', '{DOWN}', '{WAIT:500}'
	}
	# Only the commands that start with s.
	'menu-prefix' {
		"cd $Repo", '{ENTER}', '{WAIT:800}',
		'git s', '{TAB}', '{WAIT:1500}', '{DOWN}', '{WAIT:500}'
	}
	# A command that does not exist turns red a moment after it is typed, and
	# the next line does not start out red.
	# F9 writes the color commands have at that moment into the line. Pressed
	# right after the key that ends a red line - sooner than the next look can
	# come - it shows that the key gave the color back: 135;175;255 is the
	# color of a command, 255;95;95 the red.
	'missing' {
		"Set-PSReadLineKeyHandler -Key F9 -ScriptBlock { [Microsoft.PowerShell.PSConsoleReadLine]::Insert((Get-PSReadLineOption).CommandColor.Substring(1)) }", '{ENTER}', '{WAIT:800}',
		'npmmmmm', '{WAIT:1500}', ' install', '{WAIT:1500}', '{F9}', '{WAIT:1500}', '{ESC}', '{F9}', '{WAIT:1200}', '{ESC}',
		'git status', '{WAIT:1500}', '{ESC}',
		'git status | grpe x', '{WAIT:1500}', '{CTRL+C}', '{F9}', '{WAIT:1200}', '{ESC}',
		'nosuchcmd', '{WAIT:1500}', '{ENTER}', '{F9}', '{WAIT:1500}'
	}
	'repaint' {
		"cd $Repo", '{ENTER}', '{WAIT:800}',
		'Set-Content repaint-a.txt x', '{ENTER}', '{WAIT:1500}',
		'Set-Content repaint-b.txt x', '{ENTER}', '{WAIT:1500}',
		'if (', '{WAIT:800}'
	}
	# The answer of git comes in while the completion list is open.
	'repaint-pager' {
		"cd $Repo", '{ENTER}', '{WAIT:800}',
		'Set-Content repaint-c.txt x', '{ENTER}', 'git add --', '{TAB}', '{WAIT:1500}', '{DOWN}', '{DOWN}', '{WAIT:800}',
		'{ESC}', '{WAIT:1200}'
	}
	# The pager. "git add --" lists the options with their descriptions; three
	# Downs select the third, which is written into the line; Escape puts the
	# typed word back and "d" then narrows the list to the options in --d.
	'pager' {
		"cd $Repo", '{ENTER}', '{WAIT:800}',
		'git add --', '{TAB}', '{WAIT:1500}', '{DOWN}', '{DOWN}', '{DOWN}', '{WAIT:800}'
	}
	'pager-escape' {
		"cd $Repo", '{ENTER}', '{WAIT:800}',
		'git add --', '{TAB}', '{WAIT:1200}', '{DOWN}', '{DOWN}', '{WAIT:400}', '{ESC}', '{WAIT:600}',
		'd', '{TAB}', '{WAIT:1200}'
	}
	# Typing narrows the list; Enter takes the selection without running it.
	'pager-type' {
		"cd $Repo", '{ENTER}', '{WAIT:800}',
		'git ', '{TAB}', '{WAIT:1500}', 's', '{WAIT:1200}', 't', '{WAIT:1200}', '{TAB}', '{TAB}', '{WAIT:500}', '{ENTER}', '{WAIT:800}'
	}
	# At the bottom of the screen the pager has to scroll everything up; the
	# prompt, result line included, must come through intact and only once.
	'pager-bottom' {
		"cd $Repo", '{ENTER}', '{WAIT:800}',
		'1..60', '{ENTER}', '{WAIT:1000}',
		'git nope', '{ENTER}', '{WAIT:1000}',
		'git add --', '{TAB}', '{WAIT:1500}', '{DOWN}', '{DOWN}', '{WAIT:800}'
	}
	# A long list scrolls: twenty Downs go past the first page.
	'pager-scroll' {
		"cd $Repo", '{ENTER}', '{WAIT:800}',
		'git commit --', '{TAB}', '{WAIT:1500}',
		'{DOWN}', '{DOWN}', '{DOWN}', '{DOWN}', '{DOWN}', '{DOWN}', '{DOWN}', '{DOWN}', '{DOWN}', '{DOWN}',
		'{DOWN}', '{DOWN}', '{DOWN}', '{DOWN}', '{DOWN}', '{DOWN}', '{DOWN}', '{DOWN}', '{DOWN}', '{DOWN}', '{WAIT:800}'
	}
	# In a list held to 70 cells the descriptions are cut; the fifth one is, and
	# selecting it shows it whole under the list.
	'pager-detail' {
		"cd $Repo", '{ENTER}', '{WAIT:800}',
		'(Get-QwreeyPagerConfig).MaxWidth = 70', '{ENTER}', '{WAIT:500}',
		'git add --', '{TAB}', '{WAIT:1500}', '{DOWN}', '{DOWN}', '{DOWN}', '{DOWN}', '{DOWN}', '{WAIT:800}'
	}
	# The unix tools: ls and ll (in columns and colors when they see a
	# terminal), a pipe into grep, \ls past the function, and all of it still
	# there after a few prompts (mise rewrites PATH on each).
	'unix' {
		"cd $Root", '{ENTER}', '{WAIT:800}',
		'ls', '{ENTER}', '{WAIT:1000}',
		'll lib\*.ps1', '{ENTER}', '{WAIT:1000}',
		"git -C $Repo log --oneline | head -2", '{ENTER}', '{WAIT:1000}',
		'\ls -d docs', '{ENTER}', '{WAIT:1000}',
		'winget list | grep -i clip', '{ENTER}', '{WAIT:4000}'
	}
	# Names handed to the Unix tools. sh is given to the function that runs
	# them, to ask from inside it whether a tool sees the terminal (it must, or
	# ls would not lay out columns) and, with something piped in, whether it is
	# told to color anyway. Then: a failed grep gets a result line, la lists,
	# and with the tools off ls is PowerShell's.
	'unix-names' {
		"cd $Root", '{ENTER}', '{WAIT:800}',
		'$QwreeyPwsh.Unix.Args.sh = @("-c", ''[ -t 1 ] && echo SEES-A-TERMINAL || echo SEES-A-PIPE, AND IS TOLD: $0'', "--color=auto"); Use-QwreeyUnix', '{ENTER}', '{WAIT:800}',
		'sh', '{ENTER}', '{WAIT:1200}',
		"'x' | sh", '{ENTER}', '{WAIT:1200}',
		"'x' | sh | Write-Output", '{ENTER}', '{WAIT:1200}',
		'$captured = "x" | sh; $captured', '{ENTER}', '{WAIT:1200}',
		'grep -c quietline README.md', '{ENTER}', '{WAIT:1000}',
		'grep nosuchword README.md', '{ENTER}', '{WAIT:1000}',
		'ls nosuchfile', '{ENTER}', '{WAIT:1000}',
		'la', '{ENTER}', '{WAIT:1200}',
		'Use-QwreeyUnix -Off', '{ENTER}', '{WAIT:800}',
		'ls lib', '{ENTER}', '{WAIT:1200}'
	}
	# The window gets narrower, wider again and then lower, with the list
	# open. Each time the list has to be laid out for the new size under a
	# prompt drawn once, with nothing of the old list left over; the Down
	# after it selects, and Escape leaves no list.
	'pager-resize' {
		"cd $Repo", '{ENTER}', '{WAIT:800}',
		'git ', '{TAB}', '{WAIT:1500}', '{DOWN}', '{WAIT:1500}',
		'{WIDTH:55}', '{WAIT:3000}', '{DOWN}', '{WAIT:3000}',
		'{WIDTH:170}', '{WAIT:3000}', '{DOWN}', '{WAIT:3000}',
		'{HEIGHT:60}', '{WAIT:3000}', '{DOWN}', '{WAIT:3000}',
		'{ESC}', '{WAIT:1000}'
	}
	# Folders and files of this project together; the second Down is on a folder
	# or a file, written into the line as a path.
	'pager-path' {
		"Get-Item $Root\", '{TAB}', '{WAIT:1500}', '{DOWN}', '{DOWN}', '{WAIT:500}'
	}
	# When the pager shows nothing: the error it swallowed.
	'pager-error' {
		"cd $Repo", '{ENTER}', '{WAIT:800}',
		'git add --', '{TAB}', '{WAIT:1500}', '{ESC}', '{ESC}', '{WAIT:300}',
		'Get-QwreeyPagerError | Format-List * -Force', '{ENTER}', '{WAIT:800}'
	}
	# PowerShell 7 only. The first "git st" is finished by Right and has to
	# run "git status --short"; the second by Ctrl+Right, which takes one
	# word, and has to run plain "git status". The third is left on screen
	# with its suggestion showing.
	'predict' {
		"cd $Repo", '{ENTER}', '{WAIT:800}',
		'git status --short', '{ENTER}', '{WAIT:1000}',
		'git st', '{WAIT:800}', '{RIGHT}', '{WAIT:400}', '{ENTER}', '{WAIT:1000}',
		'git st', '{WAIT:800}', '{CTRL+RIGHT}', '{WAIT:400}', '{ENTER}', '{WAIT:1000}',
		'git st', '{WAIT:800}'
	}
}
[KeyFeeder]::Run([string[]]$steps, 120)
