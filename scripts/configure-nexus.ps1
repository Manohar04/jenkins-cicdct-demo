$ErrorActionPreference = "Stop"

$repoRoot = Split-Path -Parent $PSScriptRoot
$envPath = Join-Path $repoRoot ".env"
$baseUrl = "http://127.0.0.1:8081"
$container = "jenkins-cicdct-nexus"

function Get-LocalSetting([string]$Name) {
  $line = Get-Content -LiteralPath $envPath | Where-Object { $_ -match "^$([regex]::Escape($Name))=" } | Select-Object -Last 1
  if ($line) { return $line.Substring($Name.Length + 1) }
  return $null
}

function Set-LocalSetting([string]$Name, [string]$Value) {
  $lines = @(Get-Content -LiteralPath $envPath | Where-Object { $_ -notmatch "^$([regex]::Escape($Name))=" })
  $lines += "$Name=$Value"
  [System.IO.File]::WriteAllLines($envPath, $lines, [System.Text.Encoding]::ASCII)
}

function New-LocalSecret {
  $bytes = New-Object byte[] 24
  $generator = [System.Security.Cryptography.RandomNumberGenerator]::Create()
  $generator.GetBytes($bytes)
  $generator.Dispose()
  return [BitConverter]::ToString($bytes).Replace("-", "").ToLowerInvariant()
}

function New-AuthHeader([string]$User, [string]$Password) {
  $encoded = [Convert]::ToBase64String([Text.Encoding]::ASCII.GetBytes("$User`:$Password"))
  return @{ Authorization = "Basic $encoded" }
}

function Invoke-NexusApi([string]$Method, [string]$Path, $Body = $null) {
  $params = @{
    Method      = $Method
    Uri         = "$baseUrl$Path"
    Headers     = $script:headers
    TimeoutSec  = 30
    ErrorAction = "Stop"
  }
  if ($null -ne $Body) {
    $params.ContentType = "application/json"
    $params.Body = ConvertTo-Json -InputObject $Body -Depth 8
  }
  return Invoke-RestMethod @params
}

if (-not (Test-Path -LiteralPath $envPath)) {
  throw "Missing $envPath. Copy .env.example to .env and set the local passwords first."
}

$dockerPassword = Get-LocalSetting "NEXUS_DOCKER_PASSWORD"
if (-not $dockerPassword) {
  $dockerPassword = New-LocalSecret
  Set-LocalSetting "NEXUS_DOCKER_PASSWORD" $dockerPassword
}

$ready = $false
for ($attempt = 0; $attempt -lt 120; $attempt++) {
  try {
    Invoke-RestMethod -Uri "$baseUrl/service/rest/v1/status" -TimeoutSec 5 | Out-Null
    $ready = $true
    break
  } catch {
    Start-Sleep -Seconds 5
  }
}
if (-not $ready) {
  throw "Nexus did not become ready at $baseUrl."
}

$adminPassword = (& docker exec $container cat /nexus-data/admin.password 2>$null) -join ""
if (-not $adminPassword) {
  throw "Could not read the initial Nexus password from the running container."
}
$headers = New-AuthHeader "admin" $adminPassword

$eula = Invoke-NexusApi "Get" "/service/rest/v1/system/eula"
if (-not $eula.accepted) {
  throw "Accept the Nexus Community Edition EULA through the administrator onboarding wizard before configuring the Docker registry."
}

$repositories = @(Invoke-NexusApi "Get" "/service/rest/v1/repositories")
if (-not ($repositories | Where-Object { $_.name -eq "docker-hosted" })) {
  $repository = @{
    name   = "docker-hosted"
    online = $true
    storage = @{
      blobStoreName             = "default"
      strictContentTypeValidation = $true
      writePolicy               = "allow"
    }
    docker = @{
      v1Enabled       = $false
      forceBasicAuth  = $true
      httpPort        = 5001
    }
  }
  Invoke-NexusApi "Post" "/service/rest/v1/repositories/docker/hosted" $repository | Out-Null
}

$activeRealms = Invoke-NexusApi "Get" "/service/rest/v1/security/realms/active"
if ($activeRealms -notcontains "DockerToken") {
  $activeRealms += "DockerToken"
  Invoke-NexusApi "Put" "/service/rest/v1/security/realms/active" $activeRealms | Out-Null
}

$roles = @(Invoke-NexusApi "Get" "/service/rest/v1/security/roles")
if (-not ($roles | Where-Object { $_.id -eq "jenkins-docker-push" })) {
  $role = @{
    id          = "jenkins-docker-push"
    name        = "Jenkins Docker Push"
    description = "Push and pull images in the docker-hosted repository"
    privileges  = @(
      "nx-repository-view-docker-docker-hosted-browse",
      "nx-repository-view-docker-docker-hosted-read",
      "nx-repository-view-docker-docker-hosted-add",
      "nx-repository-view-docker-docker-hosted-edit"
    )
    roles       = @()
  }
  Invoke-NexusApi "Post" "/service/rest/v1/security/roles" $role | Out-Null
}

$users = @(Invoke-NexusApi "Get" "/service/rest/v1/security/users")
if (-not ($users | Where-Object { $_.userId -eq "jenkins-ci" })) {
  $user = @{
    userId       = "jenkins-ci"
    firstName    = "Jenkins"
    lastName     = "CI"
    emailAddress = "jenkins-ci@localhost.local"
    password     = $dockerPassword
    status       = "active"
    roles        = @("jenkins-docker-push")
  }
  Invoke-NexusApi "Post" "/service/rest/v1/security/users" $user | Out-Null
}

Write-Output "Nexus Docker hosted repository is configured on localhost:5001."
Write-Output "Add username jenkins-ci and the password in the ignored .env file to Jenkins credential nexus-docker-credentials."
