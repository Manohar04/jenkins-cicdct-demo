param(
  [Parameter(Mandatory = $true)]
  [string]$Path
)

$ErrorActionPreference = "Stop"

$certificates = @(Get-ChildItem Cert:\CurrentUser\Root,Cert:\LocalMachine\Root |
  Group-Object Thumbprint | ForEach-Object { $_.Group[0] })
if (-not $certificates) {
  throw "No trusted Windows root certificates were found"
}

$parent = Split-Path -Parent $Path
if ($parent -and -not (Test-Path -LiteralPath $parent)) {
  New-Item -ItemType Directory -Path $parent -Force | Out-Null
}

$pem = foreach ($certificate in $certificates) {
  "-----BEGIN CERTIFICATE-----"
  [Convert]::ToBase64String($certificate.RawData, [Base64FormattingOptions]::InsertLineBreaks)
  "-----END CERTIFICATE-----"
}
[System.IO.File]::WriteAllLines($Path, [string[]]$pem, [Text.Encoding]::ASCII)
