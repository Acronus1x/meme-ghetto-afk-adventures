param([switch]$Initialize)
$ErrorActionPreference='Stop'
$name='MemeGhetto.AFK.Release.1'
$provider=[Security.Cryptography.CngProvider]::MicrosoftSoftwareKeyStorageProvider
$pub=Join-Path $PSScriptRoot '../launcher/public.key'
if(![Security.Cryptography.CngKey]::Exists($name,$provider)){
 if(!$Initialize -or (Test-Path $pub)){throw 'Ключ владельца не найден. Не заменяйте существующий публичный ключ.'}
 $opt=[Security.Cryptography.CngKeyCreationParameters]::new()
 $opt.Provider=$provider
 $opt.ExportPolicy=[Security.Cryptography.CngExportPolicies]::None
 $opt.KeyUsage=[Security.Cryptography.CngKeyUsages]::Signing
 $k=[Security.Cryptography.CngKey]::Create([Security.Cryptography.CngAlgorithm]::ECDsaP256,$name,$opt)
 $k.Dispose()
}
$key=[Security.Cryptography.CngKey]::Open($name,$provider)
$signer=[Security.Cryptography.ECDsaCng]::new($key)
$key.Dispose()
$text=[Convert]::ToBase64String($signer.ExportSubjectPublicKeyInfo())
if($Initialize -and !(Test-Path $pub)){[IO.File]::WriteAllText($pub,$text)}
if($text -cne [IO.File]::ReadAllText($pub).Trim()){throw 'Ключ владельца не соответствует публичному ключу лаунчера.'}
$signer
