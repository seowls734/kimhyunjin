# Claude Code Stop hook: when Claude finishes a turn, commit any changes and push to GitHub.
Set-Location (Join-Path $PSScriptRoot "..\..")
if (-not (git status --porcelain)) { exit 0 }
git add -A
git commit -q -m ("auto: " + (Get-Date -Format "yyyy-MM-dd HH:mm"))
# Push as seowls734 even if this machine's active gh account has been switched to another account.
$tok = gh auth token -u seowls734 2>$null
if ($tok) {
  $b64 = [Convert]::ToBase64String([Text.Encoding]::ASCII.GetBytes("x-access-token:$tok"))
  git -c credential.helper= -c "http.https://github.com/.extraheader=AUTHORIZATION: basic $b64" push -q origin main 2>&1 | Out-Null
} else {
  git push -q 2>&1 | Out-Null
}
exit 0
