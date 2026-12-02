param([Parameter(Mandatory=$true)][string]$PackagePath,[string]$CertificateThumbprint,[switch]$CreateUatCertificate)
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)
$root = 'C:\Desarrollo\GestionEmpresarial'
$front = Join-Path $root 'Front'
$back = Join-Path $root 'Bak'
$frontSite = 'EGestio360Front'
$backSite = 'Egestion360Back'
$publicUrl = 'https://74.208.88.178:8481'
$internalUrl = 'http://127.0.0.1:5582'
$stage = 'Prevalidacion'
$report = [Collections.Generic.List[object]]::new()
$privateSettings = $null
function Done([string]$text) {
    Write-Host "[OK] $text" -ForegroundColor Green
    $report.Add([pscustomobject]@{Etapa=$stage;Estado='OK';Detalle=$text})
}
function Grant([string]$path,[string]$permission) {
    & icacls.exe $path /grant $permission /T /Q | Out-Null
    if ($LASTEXITCODE -ne 0) { throw 'No se pudieron asignar permisos NTFS.' }
}
try {
    Write-Host "EGestion360 UAT: $publicUrl -> $internalUrl"
    Write-Host "Destino: $root (Bak y Front). No se generaran respaldos."
    Write-Host "Sitios y grupos de aplicaciones IIS: $frontSite y $backSite"
    $identity = [Security.Principal.WindowsPrincipal]::new([Security.Principal.WindowsIdentity]::GetCurrent())
    if (!$identity.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) { throw 'Ejecute el configurador como administrador.' }
    Import-Module WebAdministration
    $appcmd = Join-Path $env:windir 'System32\inetsrv\appcmd.exe'
    $modules = (& $appcmd list modules) -join "`n"
    if ($LASTEXITCODE -ne 0) { throw 'IIS no esta disponible.' }
    foreach ($module in @('AspNetCoreModuleV2','RewriteModule')) {
        if ($modules -notmatch $module) { throw "Falta $module. Instale .NET 10 Hosting Bundle o URL Rewrite segun corresponda." }
    }
    if (!(Test-Path "$env:windir\System32\inetsrv\config\schema\arr_schema.xml")) { throw 'Falta Application Request Routing (ARR) para el proxy.' }
    $runtime = Join-Path $env:ProgramFiles 'dotnet\dotnet.exe'
    if (!(Test-Path $runtime) -or !((& $runtime --list-runtimes) -match 'Microsoft.AspNetCore.App 10\.')) { throw 'Falta ASP.NET Core Runtime 10 x64 / Hosting Bundle.' }
    $manifest = Get-Content (Join-Path $PackagePath 'SHA256SUMS.json') -Raw | ConvertFrom-Json
    foreach ($entry in $manifest) {
        if ($entry.Name -notin @('Bak.zip','Front.zip','UAT.settings.json')) { throw 'Manifiesto de paquete no valido.' }
        if ((Get-FileHash -LiteralPath (Join-Path $PackagePath $entry.Name) -Algorithm SHA256).Hash -ne $entry.Hash) { throw "Paquete alterado o incompleto: $($entry.Name)" }
    }
    $privateSettings = Get-Content (Join-Path $PackagePath 'UAT.settings.json') -Raw | ConvertFrom-Json
    if (!$privateSettings.ConnectionString -or !$privateSettings.JwtKey -or !$privateSettings.Email.Password) { throw 'Falta conexion SQL, clave JWT o Gmail en UAT.settings.json.' }
    Done 'IIS, Hosting Bundle, Rewrite, ARR y archivos del paquete presentes.'

    $stage = 'Puertos y sitios'
    foreach ($pair in @(@($frontSite,$front,8481),@($backSite,$back,5582))) {
        $siteName=$pair[0]; $expected=$pair[1]; $port=$pair[2]
        if (Test-Path "IIS:\Sites\$siteName") {
            $site = Get-Item "IIS:\Sites\$siteName"
            if ([IO.Path]::GetFullPath([Environment]::ExpandEnvironmentVariables($site.physicalPath)).TrimEnd('\') -ine $expected) { throw "El sitio $siteName ya existe con otra ruta. No se modificara." }
            foreach ($binding in $site.Bindings.Collection) {
                $wanted = if($port -eq 5582){$binding.protocol -eq 'http' -and $binding.bindingInformation -eq '127.0.0.1:5582:'}else{$binding.protocol -eq 'https' -and $binding.bindingInformation -eq '*:8481:'}
                if (!$wanted) { throw "El sitio $siteName tiene enlaces adicionales. Reviselos antes de instalar." }
            }
        }
        foreach ($other in Get-Website) {
            if ($other.Name -ne $siteName -and $other.applicationPool -eq $siteName) { throw "El grupo $siteName es utilizado por otro sitio. No se modificara." }
            if ($other.Name -ne $siteName -and @($other.Bindings.Collection | Where-Object { $_.bindingInformation -match (':' + $port + ':') }).Count) { throw "El puerto $port pertenece a otro sitio: $($other.Name)." }
        }
        foreach ($application in Get-WebApplication) {
            if ($application.applicationPool -eq $siteName) { throw "El grupo $siteName es utilizado por una aplicacion adicional. No se modificara." }
        }
        foreach ($listener in @(Get-NetTCPConnection -LocalPort $port -State Listen -ErrorAction SilentlyContinue)) {
            if ($listener.OwningProcess -ne 4) { throw "El puerto $port esta ocupado por un proceso ajeno a IIS." }
        }
    }
    Done 'Puertos 5582 y 8481 sin conflictos con otros sitios o procesos.'

    $stage = 'Certificado HTTPS'
    if ($CreateUatCertificate) {
        $cert = New-SelfSignedCertificate -Type Custom -Subject 'CN=74.208.88.178' -FriendlyName 'EGestion360 UAT HTTPS' -CertStoreLocation 'Cert:\LocalMachine\My' -KeyAlgorithm RSA -KeyLength 3072 -HashAlgorithm SHA256 -KeyExportPolicy NonExportable -KeyUsage DigitalSignature,KeyEncipherment -NotAfter (Get-Date).AddYears(100) -TextExtension @('2.5.29.17={text}IPAddress=74.208.88.178','2.5.29.37={text}1.3.6.1.5.5.7.3.1','2.5.29.19={critical}{text}ca=0')
        # Trust only this newly generated public certificate; never trust an arbitrary selection.
        $store = [Security.Cryptography.X509Certificates.X509Store]::new('Root','LocalMachine')
        try {
            $store.Open([Security.Cryptography.X509Certificates.OpenFlags]::ReadWrite)
            $store.Add([Security.Cryptography.X509Certificates.X509Certificate2]::new($cert.Export([Security.Cryptography.X509Certificates.X509ContentType]::Cert)))
        } finally { $store.Dispose() }
        $publicCertPath = Join-Path $PackagePath 'EGestion360-UAT-publico.cer'
        $null = Export-Certificate -Cert $cert -FilePath $publicCertPath -Force
        $CertificateThumbprint = $cert.Thumbprint
        Done ("Certificado UAT creado hasta {0:yyyy-MM-dd}; confianza configurada en este servidor. Parte publica: {1}" -f $cert.NotAfter,$publicCertPath)
        $report.Add([pscustomobject]@{Etapa=$stage;Estado='PENDIENTE';Detalle='Los equipos clientes deben confiar en EGestion360-UAT-publico.cer tras verificar su huella. Solo contiene la parte publica; no se exporto la clave privada.'})
        Write-Host '[PENDIENTE] Instale la confianza del certificado publico en los equipos clientes tras verificar su huella.'
    }
    $certs = @(Get-ChildItem Cert:\LocalMachine\My | Where-Object { $_.HasPrivateKey -and $_.NotBefore -le (Get-Date) -and $_.NotAfter -gt (Get-Date) -and ($_.Subject -match '74\.208\.88\.178' -or (($_.Extensions | Where-Object {$_.Oid.Value -eq '2.5.29.17'} | ForEach-Object {$_.Format($false)}) -join ' ') -match '74\.208\.88\.178') })
    if (!$certs.Count) { throw 'Falta certificado HTTPS. Seleccione Crear nuevo certificado autofirmado UAT en la ventana.' }
    $thumb = ($CertificateThumbprint -replace '[\s\p{Cf}:\-]','').ToUpperInvariant()
    if ($thumb -notmatch '^[A-F0-9]{40}$') { throw 'La huella debe contener exactamente 40 caracteres hexadecimales.' }
    $cert = $certs | Where-Object Thumbprint -eq $thumb
    if (!$cert) { throw 'El certificado elegido no cumple los requisitos mostrados.' }
    $chain = [Security.Cryptography.X509Certificates.X509Chain]::new()
    try {
        if (!$chain.Build($cert)) {
            foreach ($status in $chain.ChainStatus) {
                $reason = switch ([string]$status.Status) {
                    'UntrustedRoot' { 'La autoridad raiz no es de confianza. Revise el emisor y su origen antes de instalar una raiz; para acceso publico use un certificado de una autoridad confiable.' }
                    'PartialChain' { 'Falta completar la cadena. Instale los certificados intermedios proporcionados por la autoridad emisora en el almacen correspondiente.' }
                    'NotTimeValid' { 'Un certificado de la cadena esta vencido o aun no es valido. Revise toda la cadena y la fecha del servidor.' }
                    'Revoked' { 'Un certificado fue revocado. Debe reemplazarse por uno valido.' }
                    'RevocationStatusUnknown' { 'No fue posible comprobar revocacion. Revise conectividad del servidor con los servicios de la autoridad emisora.' }
                    'OfflineRevocation' { 'El servicio de revocacion no esta accesible. Revise salida de red, proxy y disponibilidad de la autoridad emisora.' }
                    default { 'Revise la cadena con el administrador del certificado o la autoridad emisora.' }
                }
                Write-Host ("[CERTIFICADO] {0}: {1}" -f $status.Status,$reason) -ForegroundColor Yellow
                $report.Add([pscustomobject]@{Etapa=$stage;Estado='FALLO';Detalle=("{0}: {1}" -f $status.Status,$reason)})
            }
            foreach ($element in $chain.ChainElements) {
                Write-Host ("[CADENA] Sujeto: {0} | Emisor: {1} | Vence: {2:yyyy-MM-dd}" -f $element.Certificate.Subject,$element.Certificate.Issuer,$element.Certificate.NotAfter)
            }
            throw 'La cadena HTTPS no es valida. Consulte los motivos CERTIFICADO mostrados arriba y en Resultado-configuracion.json.'
        }
    } finally {$chain.Dispose()}
    Done 'Certificado vigente con clave privada y cadena de confianza valida; se verificara nombre por HTTPS al terminar.'

    $stage = 'SQL Server'
    $sql = [System.Data.SqlClient.SqlConnection]::new($privateSettings.ConnectionString)
    try { $sql.Open(); $command=$sql.CreateCommand(); $command.CommandText='SELECT 1'; $null=$command.ExecuteScalar(); Done 'Conexion SQL y consulta minima correctas (sin cambiar datos).' }
    catch { throw 'No fue posible conectar a SQL. Revise servidor, base, credenciales y acceso TCP desde UAT.' }
    finally { $sql.Dispose() }

    $stage = 'Archivos y configuracion'
    foreach ($dir in @($root,$front,$back,"$root\Logs","$root\Documentos","$root\RagTemp","$root\DataProtection")) {
        if ((Test-Path $dir) -and ((Get-Item $dir -Force).Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw "La ruta $dir es un enlace; revise el destino antes de instalar." }
        New-Item -ItemType Directory -Path $dir -Force | Out-Null
    }
    foreach ($name in @($frontSite,$backSite)) {
        if (Test-Path "IIS:\Sites\$name") { Stop-Website $name }
        if (!(Test-Path "IIS:\AppPools\$name")) { New-WebAppPool $name | Out-Null }
        if ((Get-WebAppPoolState $name).Value -ne 'Stopped') { Stop-WebAppPool $name }
        for ($wait=0; $wait -lt 15 -and (Get-WebAppPoolState $name).Value -ne 'Stopped'; $wait++) { Start-Sleep -Seconds 1 }
        if ((Get-WebAppPoolState $name).Value -ne 'Stopped') { throw "No se pudo detener el grupo $name para publicar sus archivos." }
        Set-ItemProperty "IIS:\AppPools\$name" managedRuntimeVersion ''
        Set-ItemProperty "IIS:\AppPools\$name" enable32BitAppOnWin64 $false
        Set-ItemProperty "IIS:\AppPools\$name" autoStart $true
        Set-ItemProperty "IIS:\AppPools\$name" startMode AlwaysRunning
        Set-ItemProperty "IIS:\AppPools\$name" processModel.idleTimeout ([TimeSpan]::Zero)
        Set-ItemProperty "IIS:\AppPools\$name" processModel.loadUserProfile $true
    }
    # Copy publication files; no recursive delete, no backups, no other site's path.
    Expand-Archive -LiteralPath (Join-Path $PackagePath 'Bak.zip') -DestinationPath $back -Force
    Expand-Archive -LiteralPath (Join-Path $PackagePath 'Front.zip') -DestinationPath $front -Force
    $cfgPath = Join-Path $back 'appsettings.Production.json'
    $cfg = Get-Content $cfgPath -Raw | ConvertFrom-Json
    $cfg.ConnectionStrings.GestionEmpresarialConn = $privateSettings.ConnectionString
    $cfg.JsonWebTokenKeys | Add-Member -Force NoteProperty IssuerSigningKey $privateSettings.JwtKey
    $cfg.JsonWebTokenKeys.ValidIssuer = $publicUrl
    $cfg.JsonWebTokenKeys.ValidAudience = $publicUrl
    $cfg.CorsSettings.AllowOrigins = @($publicUrl)
    $cfg.PSObject.Properties.Remove('Kestrel')
    $cfg.Hosting.UseHttpsRedirection = $false
    $cfg.DocumentStorage.BasePath = "$root\Documentos"
    $cfg.DocumentRag.TempPath = "$root\RagTemp"
    $cfg.Reporting.LogoPath = "$front\wwwroot\img\"
    $cfg | Add-Member -Force NoteProperty EmailSettings $privateSettings.Email
    $cfg | Add-Member -Force NoteProperty PasswordReset ([pscustomobject]@{FrontendUrl=$publicUrl})
    $cfg | Add-Member -Force NoteProperty DataProtection ([pscustomobject]@{KeyPath="$root\DataProtection"})
    $cfg | ConvertTo-Json -Depth 50 | Set-Content -LiteralPath $cfgPath -Encoding UTF8
    [xml]$web = Get-Content "$back\web.config" -Raw
    $asp = $web.SelectSingleNode('//aspNetCore')
    $asp.SetAttribute('stdoutLogEnabled','true');$asp.SetAttribute('stdoutLogFile',"$root\Logs\api")
    $envs=$asp.SelectSingleNode('environmentVariables')
    if (!$envs) {$envs=$web.CreateElement('environmentVariables');$null=$asp.AppendChild($envs)}
    foreach($key in @('ASPNETCORE_ENVIRONMENT')) {
        $node=$envs.SelectSingleNode("environmentVariable[@name='$key']")
        if(!$node){$node=$web.CreateElement('environmentVariable');$node.SetAttribute('name',$key);$null=$envs.AppendChild($node)}
        $node.SetAttribute('value','Production')
    }
    $web.Save("$back\web.config")
    foreach($pair in @(@($frontSite,$front),@($backSite,$back))) { Grant $pair[1] ("IIS AppPool\"+$pair[0]+':(OI)(CI)RX') }
    # Restrict the secret configuration to administrators, SYSTEM and this backend pool.
    & icacls.exe $cfgPath /inheritance:r /grant:r '*S-1-5-18:F' '*S-1-5-32-544:F' ("IIS AppPool\${backSite}:R") /Q | Out-Null
    if($LASTEXITCODE -ne 0){throw 'No fue posible proteger la configuracion privada.'}
    foreach($dir in @('Logs','Documentos','RagTemp','DataProtection')) { Grant "$root\$dir" "IIS AppPool\${backSite}:(OI)(CI)M" }
    Done 'Bak y Front publicados; SQL, JWT, Gmail, URL de recuperacion y almacenamiento configurados. No se enviaron correos.'

    $stage = 'Sitios IIS'
    if (!(Test-Path "IIS:\Sites\$backSite")) { New-Website -Name $backSite -PhysicalPath $back -ApplicationPool $backSite -Port 5582 -IPAddress '127.0.0.1' | Out-Null }
    if (!(Test-Path "IIS:\Sites\$frontSite")) { New-Website -Name $frontSite -PhysicalPath $front -ApplicationPool $frontSite -Port 8481 -IPAddress '*' -Ssl | Out-Null }
    foreach($name in @($frontSite,$backSite)) { Set-ItemProperty "IIS:\Sites\$name" applicationPool $name }
    (Get-WebBinding -Name $frontSite -Protocol https -Port 8481).AddSslCertificate($thumb,'My')
    Set-WebConfigurationProperty -PSPath 'MACHINE/WEBROOT/APPHOST' -Filter 'system.webServer/proxy' -Name enabled -Value $true
    foreach($name in @($frontSite,$backSite)) { Set-ItemProperty "IIS:\Sites\$name" serverAutoStart $true }
    if (!(Get-NetFirewallRule -DisplayName 'EGestion360 UAT HTTPS 8481' -ErrorAction SilentlyContinue)) { New-NetFirewallRule -DisplayName 'EGestion360 UAT HTTPS 8481' -Direction Inbound -Protocol TCP -LocalPort 8481 -Action Allow | Out-Null }
    Done 'Frontend HTTPS 8481 y backend privado 127.0.0.1:5582; proxy /api; regla Windows 8481. No se abrio 5582 al exterior.'
    Set-Service WAS -StartupType Automatic; Set-Service W3SVC -StartupType Automatic
    Start-Service WAS; Start-Service W3SVC
    foreach($name in @($backSite,$frontSite)) { Start-WebAppPool $name; Start-Website $name }

    $stage = 'Pruebas de arranque'
    $ready=$false
    for($i=0;$i -lt 15;$i++) {
        try {$response=Invoke-WebRequest "$internalUrl/api/Auth/login" -Method Options -UseBasicParsing -TimeoutSec 3; if($response.StatusCode -lt 500){$ready=$true;break}}
        catch {if($_.Exception.Response -and [int]$_.Exception.Response.StatusCode -in @(400,401,403,404,405)){$ready=$true;break}}
        Start-Sleep -Seconds 2
    }
    if(!$ready){throw "La API no inicio. Revise $root\Logs y Visor de eventos; Hosting Bundle, permisos y conexion SQL. Los inicializadores de la aplicacion pueden ejecutar ajustes de base al arrancar."}
    try { $null=Invoke-WebRequest "$internalUrl/api/Navigate/1" -UseBasicParsing -TimeoutSec 10; throw 'La API acepto una consulta anonima; revise seguridad.' }
    catch {if (!$_.Exception.Response -or [int]$_.Exception.Response.StatusCode -ne 401){throw 'La API no devolvio el rechazo de autenticacion esperado. Revise su arranque y logs.'}}
    Done 'API responde solicitudes HTTP; se requiere acceso funcional con usuario para validar operaciones.'
    $stage='HTTPS y proxy'
    $null=Invoke-WebRequest "$publicUrl/" -UseBasicParsing -TimeoutSec 15
    try { $null=Invoke-WebRequest "$publicUrl/api/Navigate/1" -UseBasicParsing -TimeoutSec 15; throw 'La consulta anonima fue aceptada; revise seguridad.' }
    catch {if (!$_.Exception.Response -or [int]$_.Exception.Response.StatusCode -ne 401){throw 'El proxy HTTPS no devolvio el 401 esperado. Revise ARR, certificado, firewall y logs.'}}
    Done 'Portal HTTPS y proxy /api responden con certificado validado; acceso anonimo rechazado.'
    $report.Add([pscustomobject]@{Etapa='Pendientes';Estado='PENDIENTE';Detalle='Verificar desde otro equipo TCP 8481 y politica IONOS asignada; iniciar sesion; probar recuperacion Gmail; revisar renovacion del certificado y persistencia tras reinicio. No se modifico IONOS ni se envio correo.'})
    Write-Host '[PENDIENTE] Validar IONOS, acceso externo, login, recuperacion real y reinicio del servidor.' -ForegroundColor Yellow
    $exitCode=0
}
catch {
    # Never emit exception bodies: they may include credentials or configuration.
    $detail = if($_.Exception -is [Management.Automation.RuntimeException]){$_.Exception.Message}else{'Fallo tecnico. Revise requisitos de la etapa, permisos y logs del servidor.'}
    Write-Host "[FALLO] $stage : $detail" -ForegroundColor Red
    $report.Add([pscustomobject]@{Etapa=$stage;Estado='FALLO';Detalle=$detail})
    Write-Host 'Las etapas previas pueden haber aplicado cambios; no se hizo rollback ni respaldos.'
    $exitCode=1
}
finally {
    $privateSettings=$null
    $reportPath=Join-Path $PackagePath 'Resultado-configuracion.json'
    $report | ConvertTo-Json -Depth 5 | Set-Content $reportPath -Encoding UTF8
    Write-Host "Informe: $reportPath"
}
exit $exitCode
