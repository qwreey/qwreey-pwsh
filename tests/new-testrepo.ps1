# Builds the repository the tests run in: one staged file, one changed file,
# one untracked file, one stash, a second branch and a tag. The prompt there
# reads [main +1 !1 ?1 *1].
param([string]$Path = (Join-Path $env:TEMP 'qwreey-pwsh-testrepo'))

$marker = Join-Path $Path '.git\qwreey-pwsh-testrepo'
if (Test-Path -LiteralPath $Path) {
	# Only a folder this script made is ever removed.
	if (-not (Test-Path -LiteralPath $marker)) {
		Write-Error "$Path exists and was not made by this script; not touching it."
		exit 1
	}
	Remove-Item -LiteralPath $Path -Recurse -Force
}
[void](New-Item -ItemType Directory -Force $Path)

Push-Location $Path
try {
	$id = @('-c', 'user.name=test', '-c', 'user.email=test@example.invalid')
	git init -q -b main .
	git config core.autocrlf false
	Set-Content (Join-Path $Path '.git\qwreey-pwsh-testrepo') 'fixture'
	Set-Content a.txt a
	Set-Content b.txt b
	git add .
	git @id commit -q -m 'first commit'
	git branch feature/login
	git tag v0.1.0
	Set-Content a.txt stash
	git @id stash -q
	Add-Content a.txt changed
	Add-Content b.txt staged
	git add b.txt
	Set-Content untracked.txt new
} finally {
	Pop-Location
}
"test repository: $Path"
"expected prompt: [main +1 !1 ?1 *1]"
