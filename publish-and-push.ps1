# 一键发布：部署到服务器 + 推送 GitHub
# 快捷键：Ctrl+Alt+B（见 VS Code 用户 keybindings.json）
# 与 publish.ps1 的区别：publish.ps1 只发服务器，这个发完顺手把改动推到 GitHub。
# 部署失败会直接停住，不会推送半成品。

$ErrorActionPreference = "Stop"
$Root = Split-Path -Parent $MyInvocation.MyCommand.Path
Set-Location $Root
$OutputEncoding = New-Object System.Text.UTF8Encoding($false)
try { [Console]::OutputEncoding = [System.Text.Encoding]::UTF8 } catch { }

# ---------- 第 1 步：部署到服务器 ----------
Write-Host "=== 第 1 步 / 部署到服务器 ===" -ForegroundColor Cyan

# 用子进程跑 publish.ps1：它内部的 Fail() 会 exit，直接调用会把本脚本一起带出去。
$pub = Start-Process -FilePath "powershell" `
    -ArgumentList "-NoProfile", "-ExecutionPolicy", "Bypass", "-File", "`"$Root\publish.ps1`"" `
    -NoNewWindow -Wait -PassThru

if ($pub.ExitCode -ne 0) {
    Write-Host ""
    Write-Host ("部署失败（exit {0}），已停止，不会推送 GitHub。" -f $pub.ExitCode) -ForegroundColor Red
    exit 1
}

# ---------- 第 2 步：推送 GitHub ----------
Write-Host ""
Write-Host "=== 第 2 步 / 推送 GitHub ===" -ForegroundColor Cyan

$dirty = @(git status --porcelain)
if ($dirty.Count -eq 0) {
    Write-Host "工作区没有改动，服务器已更新，跳过提交。" -ForegroundColor Yellow
    exit 0
}

git add -A
if ($LASTEXITCODE -ne 0) {
    Write-Host "git add 失败" -ForegroundColor Red
    exit 1
}

# 先 add 再列清单：git diff HEAD 看不到未跟踪文件，新文章是 untracked，
# 用 diff --cached 才能把「真正要提交的东西」完整列出来。
Write-Host "本次将提交以下改动：" -ForegroundColor Yellow
git --no-pager -c core.quotepath=false diff --cached --name-status

# 提交信息：优先用本次新增/修改的文章名，否则退回时间戳
$posts = @(git -c core.quotepath=false diff --cached --name-only --diff-filter=A -- content/posts)
if ($posts.Count -eq 0) {
    $posts = @(git -c core.quotepath=false diff --cached --name-only --diff-filter=M -- content/posts)
}

if ($posts.Count -gt 0) {
    $names = $posts | Where-Object { $_ -and $_.Trim() } |
        ForEach-Object { [System.IO.Path]::GetFileNameWithoutExtension($_) }
    $msg = "post: " + ($names -join "、")
} else {
    $msg = "chore: 更新内容 " + (Get-Date -Format "yyyy-MM-dd HH:mm")
}

Write-Host ("提交信息：" + $msg) -ForegroundColor Yellow

git commit -m $msg
if ($LASTEXITCODE -ne 0) {
    Write-Host "git commit 失败" -ForegroundColor Red
    exit 1
}

git push
if ($LASTEXITCODE -ne 0) {
    Write-Host "git push 失败（检查网络或代理；改动已提交在本地，稍后可手动 git push）" -ForegroundColor Red
    exit 1
}

Write-Host ""
Write-Host ("完成：已上线 https://huangth.xyz/ ，并推送到 GitHub —— " + $msg) -ForegroundColor Green
