param([Parameter(Mandatory=$true)][Security.SecureString]$Password,[switch]$Apply)
$ErrorActionPreference='Stop'
$repo=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\..'))
$settings=Get-Content (Join-Path $env:APPDATA 'Microsoft\UserSecrets\egestion360-apicorebs\secrets.json') -Raw|ConvertFrom-Json
$builder=[System.Data.SqlClient.SqlConnectionStringBuilder]::new($settings.'ConnectionStrings:GestionEmpresarialConn')
if($builder.DataSource -notin @('.','localhost','DESKTOP-B2UQJB2') -or $builder.InitialCatalog -ne 'GestionEmpresarial'){throw 'Solo desarrollo local; destino rechazado.'}
$builder['Connect Timeout']=8
# Compatibilidad con el autenticador actual; no se almacena la clave recibida.
$cryptoSource=[IO.File]::ReadAllText((Join-Path $repo 'BackEnd\EG.Common\CriptoSecurity.cs'))
$key=[regex]::Match($cryptoSource,'Key = Encoding.UTF8.GetBytes\("([^"]+)"\)').Groups[1].Value
$iv=[regex]::Match($cryptoSource,'IV = Encoding.UTF8.GetBytes\("([^"]+)"\)').Groups[1].Value
if(!$key -or !$iv){throw 'No se pudo identificar el formato de autenticacion actual.'}
$pointer=[Runtime.InteropServices.Marshal]::SecureStringToBSTR($Password)
$aes=[Security.Cryptography.Aes]::Create()
try{
 $plain=[Runtime.InteropServices.Marshal]::PtrToStringBSTR($pointer)
 $aes.Key=[Text.Encoding]::UTF8.GetBytes($key);$aes.IV=[Text.Encoding]::UTF8.GetBytes($iv)
 $encryptor=$aes.CreateEncryptor();$bytes=[Text.Encoding]::UTF8.GetBytes($plain)
 try{$encrypted=[Convert]::ToBase64String($encryptor.TransformFinalBlock($bytes,0,$bytes.Length))}finally{$encryptor.Dispose();[Array]::Clear($bytes,0,$bytes.Length)}
}finally{$aes.Dispose();[Runtime.InteropServices.Marshal]::ZeroFreeBSTR($pointer);$plain=$null;$key=$null;$iv=$null}
$connection=[System.Data.SqlClient.SqlConnection]::new($builder.ConnectionString)
try{
 $connection.Open();$command=$connection.CreateCommand();$command.CommandTimeout=45
 $command.CommandText=[IO.File]::ReadAllText((Join-Path $repo 'Scripts\20261127_AdministradoresDesarrollo.sql'))
 $null=$command.Parameters.Add('@PasswordHash',[System.Data.SqlDbType]::NVarChar,-1);$command.Parameters['@PasswordHash'].Value=$encrypted
 $null=$command.Parameters.Add('@Apply',[System.Data.SqlDbType]::Bit);$command.Parameters['@Apply'].Value=[bool]$Apply
 $adapter=[System.Data.SqlClient.SqlDataAdapter]::new($command);$table=[System.Data.DataTable]::new();$null=$adapter.Fill($table)
 $table|Format-Table -AutoSize
 if($Apply){Write-Host 'Cambios confirmados en desarrollo.'}else{Write-Host 'Simulacion validada y revertida; sin cambios persistidos.'}
}finally{$connection.Dispose();$encrypted=$null;$settings=$null}
