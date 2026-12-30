$ErrorActionPreference='Stop'
if((Get-FileHash payload.zip).Hash -ne 'a0bc0fe8e867af5dba2e85c462c55760dfdcda58947b9f46ef89655589b3bd6e'){throw 'Payload mismatch'}
Expand-Archive payload.zip -DestinationPath .
if((Get-FileHash Axis.exe).Hash -ne '94300dade20bec77869fa50d3b1b33a216f95cd12b3a44969e8ee2f3fb8dc003'){throw 'Unexpected launcher'}
$errors=$null
[void][Management.Automation.Language.Parser]::ParseFile("$pwd\release-engine.ps1",[ref]$null,[ref]$errors)
if($errors){$errors|Format-List;throw 'Invalid release engine'}
& "$env:windir\Microsoft.NET\Framework64\v4.0.30319\csc.exe" /nologo /target:winexe /platform:x64 /win32icon:genisly.ico /out:Axis-3.8.exe /resource:Axis.exe,app /resource:release-engine.ps1,engine /resource:owner-verified-public.xml,anchor Setup.cs
if($LASTEXITCODE){throw 'Compile failed'}
$drive=90..69 | ForEach-Object {([char]$_).ToString()+':'} | Where-Object {!(Test-Path "$_\")} | Select-Object -First 1
if(!$drive){throw 'No available drive'}
$base=New-Item -ItemType Directory -Path "$env:RUNNER_TEMP\Axis data"
subst $drive $base.FullName
if($LASTEXITCODE){throw 'Drive mapping failed'}
$path="$drive\Genisly\Launcher\Axis-3.8-Public"
if(Test-Path $path){throw 'Expected a clean volume'}
$copy="$env:RUNNER_TEMP\New Install\Genisly Axis (2).exe"
[void](New-Item -Type Directory (Split-Path $copy))
Copy-Item Axis-3.8.exe $copy
function RunSetup {
 $p=Start-Process -FilePath $copy -ArgumentList '/quiet' -PassThru -RedirectStandardError "$env:RUNNER_TEMP\setup-error.log"
 if(!$p.WaitForExit(35000)){throw 'Timeout'}
 if($p.ExitCode){Get-Content "$env:RUNNER_TEMP\setup-error.log";throw "Setup exit $($p.ExitCode)"}
}
RunSetup
$limit=(Get-Date).AddSeconds(65)
do {
 Start-Sleep -Milliseconds 700
 $record=Get-ChildItem "$drive\Genisly\Launcher\ReleaseCenter\Diagnostics\job-*.ini" -ErrorAction SilentlyContinue | Select-Object -First 1
} until ($record -or (Get-Date) -gt $limit)
if(!$record){throw 'Startup worker did not finish'}
$report=Get-Content $record.FullName -Raw
Write-Host $report
if($report -match 'message=Error' -or !(Test-Path "$drive\Genisly\Launcher\ReleaseCenter\dashboard-public.ini")){throw 'Dashboard did not initialize'}
RunSetup
$app=@(Get-Process Axis)
if($app.Count -ne 1 -or !$app[0].Responding -or $app[0].MainWindowTitle -notlike 'Axis 3.8*'){throw 'Missing or duplicate windows'}
if((Get-FileHash "$path\Axis.exe").Hash -ne (Get-FileHash Axis.exe).Hash){throw 'Installed hash mismatch'}
if((Get-Item 'HKCU:\Software\Classes\genisly\shell\open\command').GetValue('') -ne ('"'+$path+'\Axis.exe"')){throw 'Protocol registration mismatch'}
Get-ChildItem $path -Recurse | Select-Object Name,Length
Stop-Process -Id $app[0].Id -Force
Start-Sleep -Seconds 2
RunSetup
Get-Process Axis | Select-Object MainWindowTitle,Responding
Stop-Process -Name Axis -Force
"RELEASE SHA256=$((Get-FileHash Axis-3.8.exe).Hash) SIZE=$((Get-Item Axis-3.8.exe).Length)"
