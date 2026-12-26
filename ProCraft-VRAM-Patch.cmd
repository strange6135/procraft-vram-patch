@echo off
setlocal DisableDelayedExpansion
chcp 65001 >nul
title ProCraft VRAM patch
set "PV_SELF=%~f0"
set "PV_DIR=%~dp0"
set "PV_EXE=%~1"
set "PV_GB=%~2"
powershell -NoProfile -Command "$t=[IO.File]::ReadAllText($env:PV_SELF,[Text.Encoding]::UTF8); & ([ScriptBlock]::Create($t.Substring($t.LastIndexOf('#PS'+'START'))))"
set "PV_CODE=%errorlevel%"
if not defined PV_NOPAUSE pause
exit /b %PV_CODE%
#PSSTART
# ProCraft 显存优化小工具（非官方）
# 官方程序给独立显卡的图层显存上限写死为 2 GB（desktop/src/main.rs 的 LAYERS_ON_GPU），
# 图层多时放不下，要反复解压搬回显卡，于是掉帧。这里读取原程序，另存一份放宽上限的程序。
# 不改动原程序，不碰作品，不联网。
# 支持：官方 0.0.8-beta、官方 0.0.9-beta、A7 中文便携版（基于 0.0.8-beta），均为 Windows x64。
$ErrorActionPreference = 'Stop'
function Stop-Tool($text) { Write-Host ''; Write-Host $text -ForegroundColor Yellow; exit 1 }
try {
    Write-Host 'ProCraft 显存优化小工具（非官方）' -ForegroundColor Cyan
    Write-Host ''
    $exe = $env:PV_EXE
    if (-not $exe) {
        $near = Join-Path $env:PV_DIR 'ProCraft.exe'
        if (Test-Path -LiteralPath $near) { $exe = $near }
        else { $exe = "$(Read-Host '请把 ProCraft.exe 拖到这个窗口里，再按回车')".Trim().Trim('"') }
    }
    if (-not $exe -or -not (Test-Path -LiteralPath $exe -PathType Leaf)) { Stop-Tool '没找到这个文件，什么都没改。' }
    $exe = (Get-Item -LiteralPath $exe).FullName
    if ([IO.Path]::GetExtension($exe) -ne '.exe') { Stop-Tool '请选择 ProCraft.exe，不是压缩包或快捷方式。什么都没改。' }
    Write-Host "程序：$exe"

    # 显存最大的那块显卡
    $card = ''; [long]$vram = 0
    $key = 'HKLM:\SYSTEM\CurrentControlSet\Control\Class\{4d36e968-e325-11ce-bfc1-08002be10318}'
    foreach ($k in (Get-ChildItem $key -ErrorAction SilentlyContinue)) {
        $p = Get-ItemProperty $k.PSPath -ErrorAction SilentlyContinue
        $m = $p.'HardwareInformation.qwMemorySize'
        if ($m -is [byte[]] -and $m.Length -ge 8) { $m = [BitConverter]::ToInt64($m, 0) }
        if ($m -and [long]$m -gt $vram) { $vram = [long]$m; $card = $p.DriverDesc }
    }
    $size = [math]::Round($vram / 1GB)
    if ($env:PV_GB) { $gb = [double]$env:PV_GB; Write-Host "上限：按你指定的 $gb GB" }
    else {
        if ($size -lt 6) { Stop-Tool "显卡：$card，显存约 $size GB。放宽上限需要 6 GB 或以上显存的独立显卡，否则可能更卡。什么都没改。" }
        # 给画布、撤销记录和系统留出余量：至少 3 GB，且不超过显存的七成
        $gb = [math]::Floor([math]::Min($size - 3, $size * 0.7) * 4) / 4
        Write-Host "显卡：$card，显存约 $size GB -> 图层显存上限设为 $gb GB（原来 2 GB）"
    }
    $q = [int][math]::Round($gb * 4)
    if ($q -lt 9 -or $q -gt 96 -or $q -ne $gb * 4) { Stop-Tool '上限要大于 2 GB、不超过 24 GB，并且是 0.25 的倍数。什么都没改。' }

    function Hex($s) { $s = $s -replace '\s', ''; $b = New-Object byte[] ($s.Length / 2); for ($i = 0; $i -lt $b.Length; $i++) { $b[$i] = [Convert]::ToByte($s.Substring($i * 2, 2), 16) }; , $b }
    $n = [BitConverter]::ToString([BitConverter]::GetBytes([int]$q)).Replace('-', '')
    # 每个版本编译出来的机器码不同：Old 是原来的代码，New 是等长的替换，Done 用来认出已经改过的程序
    $builds = @(
        @{  # rsi = 共用内存的显卡 ? 按内存算 : 2 GB；失败分支里用不上的 GetLastError 调用腾出来放新代码
            Name = '官方 0.0.8-beta'
            Old  = 'eb0b ff15f18b4601 b800000040 84db be00000080 480f45f0'
            New  = "eb05 b800000040 be$n 48c1e61c 84db 480f45f0 6690"
            Done = '48c1e61c 84db 480f45f0 6690'
        }
        @{  # 独立显卡：min(显存的 3/4, 上限)；取不到显存时仍是 2 GB
            Name = '官方 0.0.9-beta'
            Old  = 'bb00000080 4883f801 7522 4889d0 48d1e8 b900000080 4839c8 480f43c1 4881fa00000020 bb00000010 480f43d8'
            New  = "bb00000080 4883f801 7522 488d0452 48c1e802 480d00000010 bb$n 48c1e31c 4839d8 480f42d8 0f1f4000"
            Done = '48c1e31c 4839d8 480f42d8 0f1f4000'
        }
        @{  # 独立显卡那一支：xor al,1 / movzx edi,al / shl edi,30 / add rdi,1GB
            Name = 'A7 中文便携版（0.0.8-beta）'
            Old  = '480f43f8 eb0f 3401 0fb6f8 c1e71e 4881c700000040'
            New  = "480f43f8 eb0f bf$n 48c1e71c 660f1f440000"
            Done = '48c1e71c 660f1f440000'
        }
    )
    $latin = [Text.Encoding]::GetEncoding(28591)
    foreach ($b in $builds) { $b.OldText = $latin.GetString((Hex $b.Old)); $b.DoneText = $latin.GetString((Hex $b.Done)); $b.At = @(); $b.Patched = $false }

    # 官方 0.0.9 的程序有 340 MB，分块找；相邻两块重叠一点，免得刚好切断
    Write-Host '正在查找……'
    $overlap = 64; $buffer = New-Object byte[] (32MB)
    $file = [IO.File]::Open($exe, 'Open', 'Read', 'Read')
    try {
        [long]$start = 0
        while ($start -lt $file.Length) {
            $file.Position = $start; $got = 0
            while ($got -lt $buffer.Length) { $r = $file.Read($buffer, $got, $buffer.Length - $got); if ($r -eq 0) { break }; $got += $r }
            $text = $latin.GetString($buffer, 0, $got)
            foreach ($b in $builds) {
                $i = $text.IndexOf($b.OldText, [StringComparison]::Ordinal)
                while ($i -ge 0) { if ($b.At -notcontains ($start + $i)) { $b.At += $start + $i }; $i = $text.IndexOf($b.OldText, $i + 1, [StringComparison]::Ordinal) }
                if ($text.IndexOf($b.DoneText, [StringComparison]::Ordinal) -ge 0) { $b.Patched = $true }
            }
            if ($start + $got -ge $file.Length) { break }
            $start += $got - $overlap
        }
    } finally { $file.Close() }

    $hits = @($builds | Where-Object { $_.At.Count -gt 0 })
    if ($hits.Count -eq 0) {
        if (@($builds | Where-Object { $_.Patched }).Count -gt 0) { Stop-Tool '这份程序已经优化过了，请选原来的 ProCraft.exe。什么都没改。' }
        Stop-Tool "这个版本暂不支持。支持的有：$(($builds | ForEach-Object { $_.Name }) -join '、')。什么都没改。"
    }
    if ($hits.Count -gt 1 -or $hits[0].At.Count -gt 1) { Stop-Tool '找到不止一处，无法确定该改哪里。什么都没改。' }
    $build = $hits[0]
    $new = Hex $build.New
    if ($new.Length -ne $build.OldText.Length) { Stop-Tool '内部错误：替换长度不一致。什么都没改。' }
    Write-Host "版本：$($build.Name)"

    $out = Join-Path ([IO.Path]::GetDirectoryName($exe)) 'ProCraft-显存优化版.exe'
    if (Test-Path -LiteralPath $out) { Stop-Tool "已经有「$out」了。想重新生成，请先把它删掉。什么都没改。" }
    try {
        [IO.File]::Copy($exe, $out)
        [IO.File]::SetAttributes($out, 'Normal')
        $file = [IO.File]::Open($out, 'Open', 'Write', 'None')
        try { $file.Position = $build.At[0]; $file.Write($new, 0, $new.Length) } finally { $file.Close() }
    } catch { if (Test-Path -LiteralPath $out) { Remove-Item -LiteralPath $out -Force }; throw }
    Write-Host ''
    Write-Host "完成：$out" -ForegroundColor Green
    Write-Host '以后双击它打开 ProCraft。原来的程序没有改动，想换回去直接用原来的就行。'
    Write-Host '两个版本打开的是同一份作品，不要同时开。'
    exit 0
} catch { Stop-Tool "出错了：$($_.Exception.Message)" }
