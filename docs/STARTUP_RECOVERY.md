# ClassicDesk 0.11.22-preview 开机恢复指南

## 掉回默认样式时先看这三项

在发生回退的电脑上，**先不要手动切换**。在已解压的宿主升级包根目录打开 64 位 Windows PowerShell，执行以下只读检查。源码目录也可以运行同一命令。

```powershell
.\scripts\Get-StartupReport.ps1
```

报告只在控制台显示。可保留这段 JSON，手动恢复后再对比一次。无需发送个人方案、整个安装目录或原始事件日志。时间为 UTC，空值表示没有读到对应事件。事件 41 和 6008 表示 Windows 记录到异常关机，无法据此认定哪个程序引发了关机。

| 看到的状态 | 含义与下一步 |
| --- | --- |
| Service 为 absent | 没有登记 ClassicDeskShell。单独运行设置前端不会启用整机增强，宿主升级包不适用。 |
| Host 为 0.11.21-preview 或 legacy-next-boot-source | 属于本次可迁移的宿主版本。仍须通过组件、安装归属和方案校验。 |
| Service 为 Running，Startup 为 Disabled | 当前临时会话或单次冷启动试验。请勿把本次生效当作持续自启。 |
| Service 为 Stopped，LastRecord.State 仍以 running 开头 | 可能缺少完整退出记录。比较 RecordedUtc、系统事件和服务管理器日志，旧记录不能证明本次启动经过。 |
| compatibility-unavailable | 读取系统组件或方案失败。新版只在已有受保护验收记录时保留原启动类型，不会把 Disabled 改为 Auto。 |
| compatibility-changed / compatibility-unverified | 系统、组件或布局改变，或验收记录无效。保留原生桌面，核实变动后重新做冷启动验收。 |
| session-ended | 临时会话绑定的 Explorer 已退出。持续增强需要完成开机验收。 |
| runtime-scan-failed | 运行中扫描未恢复。检查 ScanFailures、startup-trace.log 和 Windows 应用程序事件。 |
| shell-crash-loop / crash-monitor-lost | 检测到连续崩溃或失去事件监测。先排查冲突，不要反复强制启用。 |
| Service 为 Running，Startup 为 Auto，效果仍不对 | 在设置页检查当前任务栏和新文件窗口。服务运行状态无法证明模块和交互都正常。 |

LastRecord 是最近一次落盘状态。FingerprintAttempts 是常规启动时的指纹检查次数，ScanFailures 是该次运行已记录的后续扫描失败总数，通常随退出状态写入，突然断电可能来不及更新。旧版可能缺少这些字段。

## 已有增强安装如何升级

**只适用于已装匹配运行时的电脑。** 前端 ZIP 单独更新设置页。宿主升级包只包含 ClassicDesk 自有宿主、脚本、文档与许可，不包含 Windhawk 引擎或模组。请保留旧前端与原安装，核对发布页 SHA256SUMS.txt。不要直接覆盖服务文件、复制其他机器的凭据或自行修改服务为自动启动。

1. 用原安装账户在升级包目录运行以下命令。它只在本地新目录准备迁移副本并核对文件，保留当前方案。副本含本机资料，请勿上传。

```powershell
$ErrorActionPreference = 'Stop'
$svc = Get-CimInstance Win32_Service -Filter "Name='ClassicDeskShell'"
if ($svc.PathName -notmatch '^"([^"]+\\ClassicDeskShell\.exe)" --service$') { throw '无法确认现有安装' }
$old = Split-Path $Matches[1] -Parent
$pin = '59A8888C2BB42391F642CFBD8FD2EEA06CA924934FED6B9A532F066A35E346D9'
$dir = Join-Path $env:LOCALAPPDATA ('ClassicDesk\Upgrade-' + [guid]::NewGuid().ToString('N'))
$bundle = .\scripts\Prepare-NextBootHost.ps1 -Installation $old -NewHost "$pwd\ClassicDeskShell.exe" -OutputDirectory $dir
.\scripts\Install-ShellService.ps1 -Action StageHost -Bundle $dir -ExpectedBundleHash $bundle.BundleSha256 -ValidateOnly
```

2. 真正切换要求服务已停止且已禁用。若当前正在工作，先用旧版的“停用下次开机增强”，保存工作后按正常计划重启。不要强停 Explorer。回到升级包目录，用原账户的管理员 PowerShell 重新执行第 1 步，然后确认校验结果为 Verified。以下命令将下次启动路径指向新的受保护目录，保留旧目录，不会启动服务。

```powershell
$stage = .\scripts\Install-ShellService.ps1 -Action StageHost -Installation $old -Bundle $dir -ExpectedBundleHash $bundle.BundleSha256 -Confirm
if (!$stage.Installation) { throw '未完成迁移' }
$root = $stage.Installation
$check = .\scripts\Prepare-ColdDiagnostic.ps1 -Installation $root -ExpectedHostSha256 $pin
$check | Format-List
```

3. 查看检查结果。已安装主机摘要和当前环境指纹都须匹配。系统内核运行至少 601 秒、前置条件通过且确认要试验后，执行一次准备命令。若遇到预加载选项提示，先在设置页按提示处理。准备失败请保留输出，不要连续重试。

```powershell
.\scripts\Prepare-ColdDiagnostic.ps1 -Action Arm -Installation $root -ExpectedHostSha256 $pin -ExpectedFingerprint $check.Fingerprint
```

4. 自行保存工作并正常重启。检查任务栏、开始菜单、Win10 文件窗口、拖动和顶部点击。重新打开管理员 PowerShell，按第 1 步查询此时的服务路径，将新的安装目录用作 [冷启动完成说明](COLD_DIAGNOSTIC_COMPLETION.md) 中的 Installation，宿主摘要仍为上面的 pin。只在实际通过后提交本次证据。完成后应返回 accepted-auto-next-boot，再运行只读报告核实 Running 和 Auto，下一次正常重启后复查效果。仅执行 Arm 或“本次启用”不会保持自启。
5. 试验未通过时保留默认桌面和原安装目录。可用前端停用下次开机增强，检查 Startup 为 Disabled。不要删除恢复记录。准备后未切换的副本对当前系统没有作用。

## 实现与验证范围

常规启动只在验收记录受保护、格式正确且当前指纹不可读时，间隔 250 ms、750 ms 再完整读取。每次重新核对记录，指纹不符立即拒绝。三次都不可读则本次不加载，保留原服务启动类型。首次扫描失败仍立刻退出。常规运行复用原有一秒轮询，遇到一两次失败不重建会话，成功清零，连续第三次失败则退出。临时会话和冷启动试验不重试扫描。60 秒内三次外壳崩溃、监测失效仍会尝试停用后续启动。

开发验证使用 scripts/Test-ColdDiagnostic.ps1、scripts/Test-Complete-ColdDiagnostic.ps1 和 scripts/Test.ps1。另可用 scripts/Test-StartupRecovery.ps1 传入 PreviousHost、NewHost 和 OutputDirectory 检查 0.11.21 到本版的离线迁移。隔离测试不证明目标电脑已经完成冷启动验收，也不诊断电源、驱动或硬件故障。
