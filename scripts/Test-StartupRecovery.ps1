# Run in a separate PowerShell process. Never calls SCM, loads a host or changes Windows settings.
param([Parameter(Mandatory)][string]$PreviousHost,
      [Parameter(Mandatory)][string]$NewHost,
      [Parameter(Mandatory)][string]$OutputDirectory)
$Repo=Split-Path $PSScriptRoot -Parent
$Work=[IO.Path]::GetFullPath($OutputDirectory)
$ErrorActionPreference='Stop'
$dir=Join-Path $Work ('check-'+[guid]::NewGuid().ToString('N'))
$installation=Join-Path $dir ('ClassicDesk\ShellService\'+('a'*32))
New-Item -ItemType Directory $installation | Out-Null
$old=Join-Path $installation 'ClassicDeskShell.exe'
$new=[IO.Path]::GetFullPath($NewHost)
Copy-Item -LiteralPath $PreviousHost -Destination $old
1..24 | ForEach-Object {[IO.File]::WriteAllText((Join-Path $installation "$_.ini"),"synthetic-$_")}
$files=@(foreach($f in Get-ChildItem $installation -File){[ordered]@{Path=$f.Name;Sha256=(Get-FileHash $f.FullName).Hash;Bytes=$f.Length}})
$record=[ordered]@{HostSha256=(Get-FileHash $old).Hash;RuntimeManifest=(Get-FileHash (Join-Path $Repo 'runtime/windows-x64-assets.json')).Hash;OwnerSid=[Security.Principal.WindowsIdentity]::GetCurrent().User.Value;TargetProfile=@{IconSize=24};Source=@{AppliedProfile=@{IconSize=28}};Files=$files}
$record|ConvertTo-Json -Depth 10 |Set-Content (Join-Path $installation 'install-record.json') -Encoding UTF8
$prepare=Join-Path $Repo 'scripts/Prepare-NextBootHost.ps1'
$result=& $prepare -Installation $installation -NewHost $new -OutputDirectory (Join-Path $dir 'out')
$plan=Get-Content (Join-Path $result.Bundle 'service-package.json') -Raw |ConvertFrom-Json
if($result.Installed -or $result.StartupChanged -or $result.EngineStarted -or $plan.TargetProfile.IconSize -ne 24 -or $plan.Files.Count -ne 25 -or $plan.HostSha256 -ne (Get-FileHash $new).Hash -or (Get-FileHash $old).Hash -ne $record.HostSha256){throw 'migration failed'}
foreach($f in $files){if($f.Path -ne 'ClassicDeskShell.exe' -and (Get-FileHash (Join-Path $result.Bundle $f.Path)).Hash -ne $f.Sha256){throw 'configuration changed'}}
$rejected=$false
try{& $prepare -Installation $installation -NewHost $old -OutputDirectory (Join-Path $dir 'bad')}catch{$rejected=$_.Exception.Message -like '*Unreviewed host*'}
if(!$rejected){throw 'unreviewed upgrade accepted'}
'PASS host migration, original untouched, wrong replacement rejected'
# Run the real file comparison against the disposable fixture, mocking only SCM ownership.
$source=Get-Content (Join-Path $PSScriptRoot 'Install-ShellService.ps1') -Raw
$tokens=$null;$errors=$null
$ast=[Management.Automation.Language.Parser]::ParseInput($source,[ref]$tokens,[ref]$errors)
if($errors.Count){throw 'Installer syntax error'}
foreach($name in 'Assert-LayoutSource','Inside','Assert-NoLinks') {
    $functionNode=$ast.Find({param($n) $n -is [Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq $name},$true)
    . ([scriptblock]::Create($functionNode.Extent.Text))
}
function Read-OwnedInstall($Root){return $record}
$expectedRuntime=$record.RuntimeManifest
$expectedHost=$plan.HostSha256
$upgradeSources=@($record.HostSha256)
$Bundle=$result.Bundle
$Action='StageHost'
$null=Assert-LayoutSource $plan
$Action='StageLayout'
$blocked=$false
try{$null=Assert-LayoutSource $plan}catch{$blocked=$_.Exception.Message -like '*cannot replace host*'}
if(!$blocked){throw 'Layout update replaced host'}
'PASS installation separates layout and host migration'
$previousProgramFiles=$env:ProgramW6432
try {
$env:ProgramW6432=$dir
function Get-CimInstance { [pscustomobject]@{PathName=('"'+$old+'" --service');State='Stopped';StartMode='Auto'} }
function Get-WinEvent { throw 'no test events' }
$state=Join-Path $installation 'service-state.ini'
[IO.File]::WriteAllText($state,"[Service]`r`nState=runtime-scan-failed`r`nUser=PRIVATE`r`nScanFailures=3`r`n[Other]`r`nState=failed")
$script=Join-Path $Repo 'scripts/Get-StartupReport.ps1'
$json=& $script
$data=$json | ConvertFrom-Json
if($data.Host -ne '0.11.21-preview' -or $data.LastRecord.State -ne 'runtime-scan-failed' -or $data.LastRecord.ScanFailures -ne 3 -or $json -match 'PRIVATE|Program Files|Users|\.exe'){throw "invalid report $json"}
[IO.File]::WriteAllText($state,"[Service]`nState=PRIVATE`nError=PRIVATE")
if((& $script) -match 'PRIVATE'){throw 'unexpected free text'}
'PASS scoped report and privacy filter'
} finally { $env:ProgramW6432=$previousProgramFiles }
