# Read-only. Return only bounded, allow-listed metadata. Never launch installation files.
[CmdletBinding()]
param()
$ErrorActionPreference='Stop'
function Assert-ReportPath([string]$Path) {
    for($part=$Path;$part;$part=[IO.Path]::GetDirectoryName($part)){
        if((Get-Item -LiteralPath $part -Force).Attributes -band [IO.FileAttributes]::ReparsePoint){throw 'Linked path'}
    }
}
function Read-ClassicDeskState([string]$Path) {
    $result=[ordered]@{}
    if(!(Test-Path -LiteralPath $Path -PathType Leaf)){return $result}
    $file=Get-Item -LiteralPath $Path -Force
    if($file.Length -gt 32768){throw 'Unexpected state size'}
    Assert-ReportPath $Path
    $serviceSection=$false
    foreach($line in [IO.File]::ReadAllLines($Path)){
        if($line -match '^\['){$serviceSection=$line.Trim() -eq '[Service]';continue}
        if(!$serviceSection){continue}
        if($line -cmatch '^(Error|ScanFailures|FingerprintAttempts|AutoDisableError)=([0-9]{1,10})$'){
            $result[$Matches[1]]=[long]$Matches[2]
        } elseif($line -cmatch '^State=(running-unverified|running-current-session-unverified|running-cold-diagnostic-unverified|stopped|session-ended|failed|engine-conflict|runtime-scan-failed|shell-crash-loop|crash-monitor-lost|crash-monitor-unavailable|verification-failed|compatibility-(?:changed|unavailable|unverified)|cold-diagnostic-(?:expired|shell-already-present|verification-failed|trace-unavailable))$'){
            $result.State=$Matches[1]
        }
    }
    $result.RecordedUtc=$file.LastWriteTimeUtc.ToString('o')
    return $result
}
function Get-ClassicDeskLastEvent([string]$Provider,[int]$Id) {
    try {
        $event=Get-WinEvent -FilterHashtable @{LogName='System';ProviderName=$Provider;Id=$Id} -MaxEvents 1 -ErrorAction Stop
        return $event.TimeCreated.ToUniversalTime().ToString('o')
    } catch {return $null}
}
$report=[ordered]@{
    Schema=1; Service='unknown'; Startup='unknown'; Host='unknown'; LastRecord=$null
    LastUnexpectedBootUtc=Get-ClassicDeskLastEvent 'Microsoft-Windows-Kernel-Power' 41
    LastUnexpectedShutdownReportUtc=Get-ClassicDeskLastEvent 'EventLog' 6008
}
try {
    $svc=Get-CimInstance Win32_Service -Filter "Name='ClassicDeskShell'"
    if(!$svc){$report.Service='absent'}
    else {
        $report.Service=$svc.State
        $report.Startup=$svc.StartMode
        $base=Join-Path $env:ProgramW6432 'ClassicDesk\ShellService'
        if($svc.PathName -match ('^"('+[regex]::Escape($base)+'\\[a-f0-9]{32})\\ClassicDeskShell\.exe" --service$')){
            $root=$Matches[1]
            Assert-ReportPath $root
            $report.LastRecord=Read-ClassicDeskState (Join-Path $root 'service-state.ini')
            $exe=Get-Item -LiteralPath (Join-Path $root 'ClassicDeskShell.exe')
            if($exe.Length -gt 8MB -or ($exe.Attributes -band [IO.FileAttributes]::ReparsePoint)){throw 'Unexpected host'}
            $report.Host=switch((Get-FileHash -LiteralPath $exe.FullName -Algorithm SHA256).Hash){
                '59A8888C2BB42391F642CFBD8FD2EEA06CA924934FED6B9A532F066A35E346D9' {'0.11.22-preview'}
                '62EA4A48A3D1F44D09CBD62F2E9FD796B96DEFDBA87AC3346C40BD5696D8EEB3' {'0.11.21-preview'}
                '312445A8EACF90EC793A9B8C4640A2AF53CCA3CAE6C0EA5DE35365F17B1BC4A9' {'legacy-next-boot-source'}
                default {'unrecognized'}
            }
        }
    }
} catch {$report.Incomplete=$true}
$report | ConvertTo-Json -Depth 4
