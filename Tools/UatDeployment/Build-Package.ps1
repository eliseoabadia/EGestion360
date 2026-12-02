param([string]$Destination='C:\Temp\EGestion360')
$ErrorActionPreference='Stop'
$repo=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\..'))
$destinationPath=[IO.Path]::GetFullPath($Destination)
if($destinationPath -ne 'C:\Temp\EGestion360'){throw 'Este paquete esta limitado al destino solicitado C:\Temp\EGestion360.'}
New-Item -ItemType Directory -Path $destinationPath -Force | Out-Null
foreach($file in @('Bak.zip','Front.zip','Configurar-EGestion360-UAT.exe')){if(Test-Path (Join-Path $destinationPath $file)){throw 'Ya existe un paquete. No se mezclaran ni sobrescribiran publicaciones anteriores.'}}
$work=Join-Path $destinationPath ('Build-'+[Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $work | Out-Null
$dotnet=Join-Path $env:ProgramFiles 'dotnet\dotnet.exe'
$sdk=Join-Path $env:ProgramFiles 'dotnet\sdk\10.0.404\MSBuild.dll'
$env:DOTNET_HOST_PATH=$dotnet
$env:DOTNET_CLI_TELEMETRY_OPTOUT='1'
function Publish([string]$project,[string]$output,[bool]$selfContained=$false) {
    & $dotnet $sdk $project -restore -t:Publish -p:Configuration=Release -p:UseSharedCompilation=false "-p:PublishDir=$output\" -p:RuntimeIdentifier=win-x64 "-p:SelfContained=$selfContained" -m:1 -v:quiet
    if($LASTEXITCODE -ne 0){throw "Fallo publicacion: $project"}
}
Publish (Join-Path $repo 'BackEnd\EG.ApiCoreBS\EG.ApiCoreBS.csproj') (Join-Path $work 'Bak')
# WebAssembly publishes without a server RID.
& $dotnet $sdk (Join-Path $repo 'FrontEnd\EG.Web\EG.Web.csproj') -restore -t:Publish -p:Configuration=Release -p:UseSharedCompilation=false "-p:PublishDir=$work\Front\" -m:1 -v:quiet
if($LASTEXITCODE -ne 0){throw 'Fallo publicacion frontend.'}
$frontConfig=Join-Path $work 'Front\web.config'
[xml]$xml=Get-Content $frontConfig -Raw
$rules=$xml.configuration.'system.webServer'.rewrite.rules
$rule=$xml.CreateElement('rule');$rule.SetAttribute('name','EGestion360 API local');$rule.SetAttribute('stopProcessing','true')
$match=$xml.CreateElement('match');$match.SetAttribute('url','^api(?:/(.*))?$');$null=$rule.AppendChild($match)
$action=$xml.CreateElement('action');$action.SetAttribute('type','Rewrite');$action.SetAttribute('url','http://127.0.0.1:5582/api/{R:1}');$null=$rule.AppendChild($action)
$null=$rules.PrependChild($rule)
$spa=$xml.CreateElement('rule');$spa.SetAttribute('name','Blazor routes');$spa.SetAttribute('stopProcessing','true')
$match=$xml.CreateElement('match');$match.SetAttribute('url','.*');$null=$spa.AppendChild($match)
$conditions=$xml.CreateElement('conditions')
foreach($type in @('IsFile','IsDirectory')){$condition=$xml.CreateElement('add');$condition.SetAttribute('input','{REQUEST_FILENAME}');$condition.SetAttribute('matchType',$type);$condition.SetAttribute('negate','true');$null=$conditions.AppendChild($condition)}
$null=$spa.AppendChild($conditions);$action=$xml.CreateElement('action');$action.SetAttribute('type','Rewrite');$action.SetAttribute('url','/');$null=$spa.AppendChild($action);$null=$rules.AppendChild($spa)
$xml.Save($frontConfig)
if((Get-Content "$work\Front\wwwroot\appsettings.Production.json" -Raw|ConvertFrom-Json).ApiSetting.baseUrl -ne '/') {throw 'El frontend debe usar API relativa al origen.'}
foreach($pair in @(@('Bak','EG.ApiCoreBS.dll'),@('Front','wwwroot\index.html'))) {if(!(Test-Path (Join-Path (Join-Path $work $pair[0]) $pair[1]))){throw 'Publicacion incompleta.'}}
Add-Type -AssemblyName System.IO.Compression.FileSystem
foreach($folder in @('Bak','Front')) { [IO.Compression.ZipFile]::CreateFromDirectory((Join-Path $work $folder),(Join-Path $destinationPath ($folder+'.zip')),[IO.Compression.CompressionLevel]::Optimal,$false) }
Publish (Join-Path $PSScriptRoot 'Configurator.csproj') (Join-Path $work 'Installer') $true
Copy-Item -LiteralPath (Join-Path $work 'Installer\Configurar-EGestion360-UAT.exe') -Destination $destinationPath
# Private settings are prepared separately, never embedded in source or publication ZIPs.
if(!(Test-Path "$destinationPath\UAT.settings.json")){throw 'Falta configuracion privada para UAT.'}
$hashes=foreach($name in @('Bak.zip','Front.zip','UAT.settings.json')){[pscustomobject]@{Name=$name;Hash=(Get-FileHash (Join-Path $destinationPath $name) -Algorithm SHA256).Hash}}
$hashes|ConvertTo-Json|Set-Content "$destinationPath\SHA256SUMS.json" -Encoding UTF8
& "$destinationPath\Configurar-EGestion360-UAT.exe" --verify
if($LASTEXITCODE -ne 0){throw 'Fallo autoverificacion del ejecutable.'}
$tokens=$null;$errors=$null
$null=[Management.Automation.Language.Parser]::ParseFile((Join-Path $PSScriptRoot 'Configurar.ps1'),[ref]$tokens,[ref]$errors)
if($errors.Count){throw 'El script del configurador tiene errores de sintaxis.'}
# Delete only this build's staging folder after resolving its workspace boundary.
$resolved=(Get-Item -LiteralPath $work).FullName
if(!$resolved.StartsWith($destinationPath+'\Build-',[StringComparison]::OrdinalIgnoreCase)){throw 'Ruta de trabajo inesperada.'}
Remove-Item -LiteralPath $resolved -Recurse -Force
Write-Host "Paquete terminado en $destinationPath. El configurador NO fue ejecutado contra UAT."
