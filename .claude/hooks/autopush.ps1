# Claude Code Stop hook: when Claude finishes a turn, commit any changes and push to GitHub.
Set-Location (Join-Path $PSScriptRoot "..\..")
if (-not (git status --porcelain)) { exit 0 }
git add -A
git commit -q -m ("auto: " + (Get-Date -Format "yyyy-MM-dd HH:mm"))
git push -q 2>&1 | Out-Null
exit 0
