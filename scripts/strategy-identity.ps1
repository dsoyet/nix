$ErrorActionPreference='Stop'
$ProgressPreference='SilentlyContinue'
$payload=[Console]::In.ReadLine() | ConvertFrom-Json
$base='C:\ProgramData\StrategyIdentity'
$svc='StrategyIdentity'
$py=$payload.python
if(!(Test-Path -LiteralPath $py) -or $py -notmatch '^C:/Program Files/TradingServer/runtime/[a-f0-9]{40}/Scripts/python.exe$'){throw 'runtime'}
if($payload.issue -notmatch '^[a-f0-9]{32}$'){throw 'issue'}
function Set-IdentityAcl {
    param($p,$access)
    icacls $p /grant $access | Out-Null
    if($LASTEXITCODE){throw 'access'}
}
if($payload.mode -eq 'install'){
    if(!(Test-Path -LiteralPath $base)){
    New-Item -ItemType Directory -Path $base | Out-Null
    icacls $base /inheritance:r /grant:r 'Administrators:(OI)(CI)F' 'SYSTEM:(OI)(CI)F' | Out-Null
    if($LASTEXITCODE){throw 'acl'}
    Copy-Item -LiteralPath 'C:\Program Files\TradingServer\scripts\TradingServer.exe' -Destination "$base\$svc.exe"
    sc.exe create $svc binPath= "$base\$svc.exe" start= demand obj= "NT SERVICE\$svc" | Out-Null
    if($LASTEXITCODE){throw 'service'}
    }elseif((Get-CimInstance Win32_Service -Filter "Name='StrategyIdentity'").PathName -ne "$base\$svc.exe" -or (Test-Path "$base\$svc.xml")){throw 'use rotate for existing service'}
    $read="NT SERVICE\$svc"+':(OI)(CI)RX'
    Set-IdentityAcl $base $read
    $runtime=Split-Path (Split-Path $py)
    $pythonHome=((Get-Content "$runtime\pyvenv.cfg"|Select-String '^home = ').Line -replace '^home = ','')
    if(!$pythonHome.StartsWith('C:\Program Files\TradingServer\runtime\python\cpython-3.13.')){throw 'base python'}
    Set-IdentityAcl $pythonHome $read
    Set-IdentityAcl $runtime $read
    New-Item -ItemType Directory -Path "$base\logs"|Out-Null
    Set-IdentityAcl "$base\logs" ("NT SERVICE\$svc"+':(OI)(CI)M')
    sc.exe failure $svc reset= 86400 actions= restart/15000/restart/30000/restart/60000|Out-Null
    if($LASTEXITCODE){throw 'failure recovery'}
}elseif($payload.mode -ne 'rotate' -or !(Test-Path "$base\$svc.exe")){throw 'installation missing'}
$folder=Join-Path $base $payload.issue
New-Item -ItemType Directory -Path "$folder\trading_server"|Out-Null
foreach($item in $payload.files.psobject.Properties){
    if($item.Name -notmatch '^(trading_server/)?[A-Za-z_]+\.[a-z]+$'){throw 'name'}
    [IO.File]::WriteAllBytes((Join-Path $folder $item.Name),[Convert]::FromBase64String($item.Value))
}
$xml="<service><id>$svc</id><name>$svc</name><description>Read-only strategy peer verification</description><executable>$py</executable><arguments>-I -B -u main.py daemon server.json</arguments><workingdirectory>$folder</workingdirectory><logpath>$base\logs</logpath><log mode='roll-by-size'><sizeThreshold>1024</sizeThreshold><keepFiles>3</keepFiles></log></service>"
Stop-Service $svc
[IO.File]::WriteAllText("$base\$svc.xml",$xml)
Set-Service $svc -StartupType Automatic
Start-Service $svc
Start-Sleep -Seconds 3
if((Get-Service $svc).Status -ne 'Running'){throw 'listener failed'}
Write-Output 'service running'
