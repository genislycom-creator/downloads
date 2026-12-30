$ErrorActionPreference='Stop'
$here=Split-Path -Parent $PSCommandPath
$zip=Join-Path $here 'payload.zip'
$parts=@(Get-ChildItem $here -Filter 'payload.*' | Where-Object Name -Match '^payload\.\d{2}$' | Sort-Object Name)
if($parts.Count -ne 12){throw 'Incomplete payload'}
$stream=[IO.File]::Open($zip,[IO.FileMode]::CreateNew)
try {foreach($part in $parts){$s=[IO.File]::OpenRead($part.FullName);try{$s.CopyTo($stream)}finally{$s.Dispose()}}}finally{$stream.Dispose()}
if((Get-FileHash $zip).Hash -ne '9b4cf7e47cfa37eb3a16e4bfdcdd26456a1733dcfc6d2914bda96aa89c0b686c'){throw 'ZIP checksum mismatch'}
Expand-Archive $zip -DestinationPath $here
$cmd=Join-Path $here 'Axis-4.4.cmd'
$expected='8dd2077d9c09e2e8a8988f4d50008842d23e97d6eea4e1ba8c9e7004afe1f347'
if((Get-FileHash $cmd).Hash -ne $expected){throw 'One-click checksum mismatch'}
$drive=69..90 | ForEach-Object {([char]$_).ToString()+':'} | Where-Object {!(Test-Path "$_\")} | Select-Object -First 1
if(!$drive){throw 'No available test data drive'}
$base=New-Item -ItemType Directory -Path "$env:RUNNER_TEMP\Axis 4.4 data"
subst $drive $base.FullName
if($LASTEXITCODE){throw 'Data drive mapping failed'}
$root="$drive\Genisly\Launcher"
$path="$root\4.4-public"
$state="$root\ReleaseCenter-Public"
$ps=Join-Path $PSHOME 'powershell.exe'
function RunEngine($action) {
  & $ps -NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "$path\release-engine.ps1" -Action $action -Product battles -LauncherRoot $root
  if($LASTEXITCODE){throw "Engine action $action returned $LASTEXITCODE"}
}
try {
  # Start exact delivered file from a path containing spaces; no preinstalled launcher.
  $copy=Join-Path $base.FullName 'Axis Installer 4.4.cmd'
  Copy-Item $cmd $copy
  $empty=Join-Path $base.FullName 'empty.txt'; [IO.File]::WriteAllBytes($empty,[byte[]]@())
  $log=Join-Path $base.FullName 'setup.log'
  $proc=Start-Process -FilePath $env:ComSpec -ArgumentList @('/d','/c',('call "'+$copy+'"')) -RedirectStandardInput $empty -RedirectStandardOutput $log -RedirectStandardError (Join-Path $base.FullName 'setup.err') -PassThru
  if(!$proc.WaitForExit(45000)){throw 'Installer timeout'}
  Get-Content $log
  if($proc.ExitCode){throw "Setup exit $($proc.ExitCode)"}
  $app=@(Get-Process Axis)
  if($app.Count -ne 1 -or !$app[0].Responding -or $app[0].MainWindowTitle -notlike 'Axis by Genisly 4.4*'){throw 'Axis main window missing'}
  if((Get-FileHash "$path\Axis.exe").Hash -ne 'b4eadfc5b646a435c0f2d191306bd003aae6575a1a69f78e83a7f10ae86d1c7f'){throw 'Installed executable differs'}
  Write-Host 'Windows native launcher is responding and installed executable hash matches.'
  $errors=$null
  [void][Management.Automation.Language.Parser]::ParseFile("$path\release-engine.ps1",[ref]$null,[ref]$errors)
  if($errors){$errors|Format-List;throw 'Invalid PowerShell engine'}
  $limit=(Get-Date).AddSeconds(145)
  do {Start-Sleep -Milliseconds 500;$result=Get-ChildItem "$state\Diagnostics\job-*.ini" -ErrorAction SilentlyContinue|Select-Object -First 1} until ($result -or (Get-Date) -gt $limit)
  if(!$result -or !(Test-Path "$state\dashboard.ini")){throw 'Startup worker failed to initialize dashboard'}
  $report=Get-Content $result.FullName -Raw
  Write-Host "Catalog startup result: $report"
  if($report -match 'message=Error'){Write-Warning 'Catalog unavailable or rejected; offline preview tested independently. No claim of a working signed catalog.'}
  Stop-Process -Name Axis -Force
  RunEngine 'previewinstall'
  $preview="$drive\Genisly\Apps\Previews\BATTLES-Classic-0.6.12"
  $previewExe=Join-Path $preview 'BATTLES_0_6_12.exe'
  if((Get-FileHash $previewExe).Hash -ne '510ba67d9e00677abd7304625306132c37f98632c48edd7dba43ba0ec25097ca'){throw 'Offline preview hash mismatch'}
  $cached=@(Get-ChildItem "$state\Downloads\battles" -Filter '*Preview.zip')
  if($cached.Count -ne 1){throw 'Unexpected preview cache inventory'}
  $before=$cached[0].LastWriteTimeUtc
  RunEngine 'previewinstall'
  $cached=@(Get-ChildItem "$state\Downloads\battles" -Filter '*Preview.zip')
  if($cached.Count -ne 1 -or $cached[0].LastWriteTimeUtc -ne $before){throw 'Repeated preview install wrote a duplicate package'}
  [IO.File]::WriteAllText((Join-Path $preview 'owner-note.txt'),'preserve')
  RunEngine 'uninstall'
  if(Test-Path $preview){throw 'Uninstall did not remove active preview'}
  $saved=@(Get-ChildItem "$drive\Genisly\Apps\Previews\Uninstalled" -Recurse -Filter 'owner-note.txt')
  if($saved.Count -ne 1 -or (Get-Content $saved[0].FullName -Raw) -ne 'preserve'){throw 'Uninstall did not preserve user file'}
  Write-Host 'PASS: exact installer, Windows main window, engine parser, dashboard, offline preview install, duplicate prevention, reversible uninstall.'
  "$expected  Axis-4.4.cmd" | Set-Content (Join-Path $here 'Axis-4.4.sha256') -Encoding Ascii
} finally {
  Get-Process Axis -ErrorAction SilentlyContinue|Stop-Process -Force
  subst $drive /d
}
