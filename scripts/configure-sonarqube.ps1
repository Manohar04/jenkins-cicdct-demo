$ErrorActionPreference = "Stop"

$repoRoot = Split-Path -Parent $PSScriptRoot
$envPath = Join-Path $repoRoot ".env"
$baseUrl = "http://127.0.0.1:9000"
$projectKey = "jenkins-cicdct-demo"
$gateName = "DevSecOps Security Gate"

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

function Invoke-SonarApi([string]$Method, [string]$Path, [hashtable]$Body = $null) {
  $params = @{
    Method      = $Method
    Uri         = "$baseUrl$Path"
    Headers     = $script:headers
    TimeoutSec  = 30
    ErrorAction = "Stop"
  }
  if ($null -ne $Body) {
    $params.ContentType = "application/x-www-form-urlencoded"
    $params.Body = $Body
  }
  try {
    return Invoke-RestMethod @params
  } catch {
    $detail = $_.Exception.Message
    $response = $_.Exception.Response
    if ($response) {
      $reader = New-Object System.IO.StreamReader($response.GetResponseStream())
      try {
        $responseBody = $reader.ReadToEnd()
        if ($responseBody) { $detail += " Response: $responseBody" }
      } finally {
        $reader.Dispose()
      }
    }
    throw "SonarQube API $Method $Path failed: $detail"
  }
}

if (-not (Test-Path -LiteralPath $envPath)) {
  throw "Missing $envPath. Copy .env.example to .env and set the local passwords first."
}

$ready = $false
$lastStatus = $null
$lastError = $null
for ($attempt = 0; $attempt -lt 120; $attempt++) {
  try {
    $status = Invoke-RestMethod -Uri "$baseUrl/api/system/status" -TimeoutSec 5
    $lastStatus = $status.status
    if ($lastStatus -eq "UP") { $ready = $true; break }
  } catch {
    $lastError = $_.Exception.Message
  }
  Start-Sleep -Seconds 5
}
if (-not $ready) {
  if ($lastStatus) {
    throw "SonarQube did not become ready at $baseUrl; last reported status: $lastStatus."
  }
  throw "SonarQube did not become ready at $baseUrl; last request error: $lastError"
}

$adminPassword = Get-LocalSetting "SONAR_ADMIN_PASSWORD"
if (-not $adminPassword) {
  $adminPassword = New-LocalSecret
  $headers = New-AuthHeader "admin" "admin"
  Invoke-SonarApi "Post" "/api/users/change_password" @{
    login                = "admin"
    previousPassword     = "admin"
    password             = $adminPassword
    passwordConfirmation = $adminPassword
  } | Out-Null
  Set-LocalSetting "SONAR_ADMIN_PASSWORD" $adminPassword
}
$headers = New-AuthHeader "admin" $adminPassword

$projects = Invoke-SonarApi "Get" "/api/projects/search?projects=$projectKey"
if (-not ($projects.components | Where-Object { $_.key -eq $projectKey })) {
  Invoke-SonarApi "Post" "/api/projects/create" @{
    project    = $projectKey
    name       = "Jenkins CI/CD CT Demo"
    visibility = "private"
  } | Out-Null
}

$gates = Invoke-SonarApi "Get" "/api/qualitygates/list"
$gate = $gates.qualitygates | Where-Object { $_.name -eq $gateName } | Select-Object -First 1
if (-not $gate) {
  $created = Invoke-SonarApi "Post" "/api/qualitygates/create" @{ name = $gateName }
  $gateId = $created.id
} else {
  $gateId = $gate.id
}

$gateDetails = Invoke-SonarApi "Get" "/api/qualitygates/show?name=$([uri]::EscapeDataString($gateName))"
$conditions = @($gateDetails.conditions)
$requiredConditions = @(
  @{ metric = "new_bugs"; op = "GT"; error = "0" },
  @{ metric = "new_vulnerabilities"; op = "GT"; error = "0" },
  @{ metric = "new_security_rating"; op = "GT"; error = "1" },
  @{ metric = "new_security_hotspots_reviewed"; op = "LT"; error = "100" }
)
foreach ($condition in $requiredConditions) {
  if (-not ($conditions | Where-Object { $_.metric -eq $condition.metric })) {
    Invoke-SonarApi "Post" "/api/qualitygates/create_condition" @{
      gateId = $gateId
      metric = $condition.metric
      op     = $condition.op
      error  = $condition.error
    } | Out-Null
  }
}

Invoke-SonarApi "Post" "/api/qualitygates/select" @{
  gateId    = $gateId
  projectKey = $projectKey
} | Out-Null

$jenkinsPassword = Get-LocalSetting "SONAR_JENKINS_PASSWORD"
if (-not $jenkinsPassword) {
  $jenkinsPassword = New-LocalSecret
  Set-LocalSetting "SONAR_JENKINS_PASSWORD" $jenkinsPassword
}
$users = Invoke-SonarApi "Get" "/api/users/search?q=jenkins-ci"
if (-not ($users.users | Where-Object { $_.login -eq "jenkins-ci" })) {
  Invoke-SonarApi "Post" "/api/users/create" @{
    login       = "jenkins-ci"
    name        = "Jenkins CI"
    email       = "jenkins-ci@localhost.local"
    password    = $jenkinsPassword
    local       = "true"
  } | Out-Null
}
foreach ($permission in @("scan", "codeviewer")) {
  Invoke-SonarApi "Post" "/api/permissions/add_user" @{
    login     = "jenkins-ci"
    projectKey = $projectKey
    permission = $permission
  } | Out-Null
}

$jenkinsToken = Get-LocalSetting "SONAR_JENKINS_TOKEN"
if (-not $jenkinsToken) {
  $jenkinsHeaders = New-AuthHeader "jenkins-ci" $jenkinsPassword
  $headers = $jenkinsHeaders
  $token = Invoke-SonarApi "Post" "/api/user_tokens/generate" @{ name = "jenkins-ci" }
  if (-not $token.token) { throw "SonarQube did not return a Jenkins analysis token." }
  $jenkinsToken = $token.token
  Set-LocalSetting "SONAR_JENKINS_TOKEN" $jenkinsToken
  $headers = New-AuthHeader "admin" $adminPassword
}

Write-Output "SonarQube project, security quality gate, and least-privilege Jenkins analysis account are configured."
Write-Output "Add SONAR_JENKINS_TOKEN from the ignored .env file to Jenkins Secret Text credential sonarqube-token."
