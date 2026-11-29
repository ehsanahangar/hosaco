# Install the public test-signing certificate. No private key is included in this package.
$ErrorActionPreference = 'Stop'
$admin = ([Security.Principal.WindowsPrincipal] [Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $admin) { throw 'PowerShell را با Run as Administrator اجرا کنید.' }

$certificatePath = Join-Path $PSScriptRoot 'HOSACO-HC630-TestSigning.cer'
if (-not (Test-Path -LiteralPath $certificatePath)) { throw "گواهی امضای آزمایشی پیدا نشد: $certificatePath" }
$certificate = [System.Security.Cryptography.X509Certificates.X509Certificate2]::new($certificatePath)
if ($certificate.HasPrivateKey) { throw 'بسته نباید حاوی کلید خصوصی گواهی باشد.' }

Import-Certificate -FilePath $certificatePath -CertStoreLocation 'Cert:\LocalMachine\Root' | Out-Null
Import-Certificate -FilePath $certificatePath -CertStoreLocation 'Cert:\LocalMachine\TrustedPublisher' | Out-Null
Write-Host "Public test certificate trusted: $($certificate.Subject)" -ForegroundColor Green
Write-Warning 'این گواهی فقط برای تست همین بسته است؛ گواهی تجاری یا WHQL مایکروسافت نیست.'
