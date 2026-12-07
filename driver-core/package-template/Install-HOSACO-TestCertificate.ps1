# Manual fallback only. Prefer HOSACO-ControlCenter.exe.
$ErrorActionPreference = 'Stop'
$admin = ([Security.Principal.WindowsPrincipal] [Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $admin) { throw 'Run from an elevated PowerShell session.' }
$certificatePath = Join-Path $PSScriptRoot 'HOSACO-HC630-TestSigning.cer'
if (-not (Test-Path -LiteralPath $certificatePath)) { throw "Test certificate not found: $certificatePath" }
$certificate = [System.Security.Cryptography.X509Certificates.X509Certificate2]::new($certificatePath)
if ($certificate.HasPrivateKey -or $certificate.Subject -ne $certificate.Issuer) { throw 'Unexpected test certificate.' }
Write-Warning 'Self-signed CI test certificate; not WHQL and not a commercial publisher certificate.'
$approval = Read-Host 'Type TRUST-TEST-CERT to trust this certificate on this PC'
if ($approval -cne 'TRUST-TEST-CERT') { Write-Host 'Cancelled; no changes made.'; exit 0 }
Import-Certificate -FilePath $certificatePath -CertStoreLocation 'Cert:\LocalMachine\Root' | Out-Null
Import-Certificate -FilePath $certificatePath -CertStoreLocation 'Cert:\LocalMachine\TrustedPublisher' | Out-Null
Write-Host "Public test certificate trusted: $($certificate.Subject)"