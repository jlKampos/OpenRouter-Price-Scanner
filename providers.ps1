<#
.SYNOPSIS

    Lists OpenRouter models/providers, including ZDR filters.

.DESCRIPTION

    Uses the OpenRouter API in real time.

    The API key is read from $env:OPENROUTER_API_KEY.

    IMPORTANT ABOUT ZDR:

      OpenRouter treats Zero Data Retention as a provider policy.

      This script uses a configurable list of providers known to support ZDR
      and also attempts to detect ZDR indicators provided by the API.

    PARAMETERS
    ----------

    -ZDR

        Shows only providers considered ZDR.

    -Providers

        Filters by one or more providers.

        Example:

          .\providers.ps1 -Providers "deepinfra","novita"

    -MinContext

        Minimum context size in tokens.

        Example:

          .\providers.ps1 -ZDR -MinContext 1000000

    -MaxInput

        Maximum input price in US$/1M tokens.

    -MaxOutput

        Maximum output price in US$/1M tokens.

    -OnlyCoding

        Filters model families/models commonly used for coding.

    -Model

        Filters by part of the model ID/name.

    -SortBy

        Total | Input | Output | Context

    -Limit

        Maximum number of results. Default: 30.

    -Csv

        Exports the results to CSV.

    -NoEndpoints

        Does not query individual providers.

    EXAMPLES
    --------

      .\providers.ps1

      .\providers.ps1 -ZDR

      .\providers.ps1 -ZDR -MinContext 1000000

      .\providers.ps1 -ZDR -OnlyCoding -MinContext 500000

      .\providers.ps1 -ZDR -Providers "deepinfra","novita"

      .\providers.ps1 -ZDR -MinContext 1000000 -SortBy Total

      .\providers.ps1 -ZDR -MaxInput 0.20 -MaxOutput 0.30

      .\providers.ps1 -ZDR -Csv ".\zdr-models.csv"

    METRIC
    ------

      Total_1M = 1M input + 1M output.

      This is only a simple comparison metric.

#>

[CmdletBinding()]
param(
    [string[]]$Providers = @(),

    [switch]$ZDR,

    [int64]$MinContext = 0,

    [double]$MaxInput = [double]::PositiveInfinity,

    [double]$MaxOutput = [double]::PositiveInfinity,

    [switch]$OnlyCoding,

    [string]$Model = "",

    [ValidateSet("Total", "Input", "Output", "Context")]
    [string]$SortBy = "Total",

    [int]$Limit = 30,

    [string]$Csv = "",

    [switch]$NoEndpoints
)

$ErrorActionPreference = "Stop"

$BaseUrl = "https://openrouter.ai/api/v1"

if (-not $env:OPENROUTER_API_KEY) {
    Write-Error "OPENROUTER_API_KEY is not defined."
    exit 1
}

$Headers = @{
    Authorization = "Bearer $($env:OPENROUTER_API_KEY)"
}

# ----------------------------------------------------------------
# PROVIDERS KNOWN TO SUPPORT ZERO DATA RETENTION
#
# This list is kept separate so it can be easily updated.
# Provider names/slugs may vary; matching below accepts partial names.
#
# Always verify the current policy on OpenRouter before sending
# sensitive data.
# ----------------------------------------------------------------

$KnownZDRProviders = @(
    "deepinfra",
    "novita",
    "novitaai",
    "relace",
    "siliconflow",
    "together",
    "fireworks",
    "groq",
    "parasail",
    "google-vertex",
    "google vertex",
    "azure",
    "microsoft azure",
    "chutes",
    "sambanova"
)

function Invoke-OpenRouter {
    param(
        [string]$Uri
    )

    try {
        Invoke-RestMethod `
            -Uri $Uri `
            -Headers $Headers `
            -Method Get `
            -TimeoutSec 60
    }
    catch {
        Write-Warning "Request failed: $Uri"
        Write-Warning $_.Exception.Message
        return $null
    }
}

function Convert-ToPerMillion {
    param(
        $Value
    )

    if ($null -eq $Value) {
        return $null
    }

    $number = 0.0

    $ok = [double]::TryParse(
        [string]$Value,
        [Globalization.NumberStyles]::Float,
        [Globalization.CultureInfo]::InvariantCulture,
        [ref]$number
    )

    if (-not $ok) {
        return $null
    }

    return $number * 1000000
}

function Get-SafeProperty {
    param(
        $Object,

        [string[]]$Names
    )

    if ($null -eq $Object) {
        return $null
    }

    foreach ($name in $Names) {
        $property = $Object.PSObject.Properties[$name]

        if ($null -ne $property) {
            return $property.Value
        }
    }

    return $null
}

function Test-KnownZDRProvider {
    param(
        [string]$Name,

        [string]$Slug
    )

    $haystack = "$Name $Slug".ToLowerInvariant()

    foreach ($provider in $KnownZDRProviders) {
        if ($haystack -like "*$($provider.ToLowerInvariant())*") {
            return $true
        }
    }

    return $false
}

function Get-ZDRFromEndpoint {
    param(
        $Endpoint
    )

    # Fields that may appear depending on the API version.

    $direct = Get-SafeProperty $Endpoint @(
        "zdr",
        "zero_data_retention",
        "zeroDataRetention"
    )

    if ($direct -eq $true) {
        return $true
    }

    if ($direct -eq $false) {
        return $false
    }

    $privacy = Get-SafeProperty $Endpoint @(
        "privacy",
        "data_policy",
        "dataPolicy"
    )

    if ($privacy) {
        $retention = Get-SafeProperty $privacy @(
            "retention",
            "data_retention",
            "dataRetention"
        )

        if ($retention) {
            $text = ([string]$retention).ToLowerInvariant()

            if (
                $text -match "zero" -or
                $text -match "no retention" -or
                $text -match "none"
            ) {
                return $true
            }
        }
    }

    return $null
}

# ================================================================
# HEADER
# ================================================================

Write-Host ""

Write-Host "==============================================" -ForegroundColor Cyan
Write-Host "       OpenRouter Price Scanner" -ForegroundColor Cyan
Write-Host "==============================================" -ForegroundColor Cyan

Write-Host ""

Write-Host "Filters:" -ForegroundColor Yellow

Write-Host "  ZDR:          $(if ($ZDR) { 'YES' } else { 'NO' })"

if ($Providers.Count -gt 0) {
    Write-Host "  Providers:    $($Providers -join ', ')"
}
else {
    Write-Host "  Providers:    ALL"
}

if ($MinContext -gt 0) {
    Write-Host "  Min Context:  $("{0:N0}" -f $MinContext)"
}

if ($MaxInput -ne [double]::PositiveInfinity) {
    Write-Host "  Max Input:    `$$MaxInput / 1M"
}

if ($MaxOutput -ne [double]::PositiveInfinity) {
    Write-Host "  Max Output:   `$$MaxOutput / 1M"
}

Write-Host ""

# ================================================================
# GET MODELS
# ================================================================

Write-Host "Fetching model list..." -ForegroundColor DarkGray

$modelsResponse = Invoke-OpenRouter "$BaseUrl/models"

if (-not $modelsResponse) {
    Write-Error "Unable to retrieve models."
    exit 1
}

$Models = @($modelsResponse.data)

# ================================================================
# MODEL FILTERS
# ================================================================

if ($Model) {
    $Models = @(
        $Models | Where-Object {
            $_.id -like "*$Model*" -or
            $_.name -like "*$Model*"
        }
    )
}

if ($MinContext -gt 0) {
    $Models = @(
        $Models | Where-Object {
            [int64]$_.context_length -ge $MinContext
        }
    )
}

if ($OnlyCoding) {

    $CodingPattern =
        "code|coder|coding|deepseek|qwen|mimo|gemma|llama|devstral|codestral|glm|gpt"

    $Models = @(
        $Models | Where-Object {
            "$($_.id) $($_.name)" -match $CodingPattern
        }
    )
}

Write-Host "Models after filters: $($Models.Count)" -ForegroundColor DarkGray

Write-Host ""

# ================================================================
# PROCESS RESULTS
# ================================================================

$Results = New-Object System.Collections.Generic.List[object]

$index = 0

foreach ($modelItem in $Models) {

    # Skip free models.
    if ($modelItem.id -like "*:free") {
        continue
    }

    $index++

    if (($index % 25) -eq 0) {
        Write-Host `
            "Processed $index / $($Models.Count)..." `
            -ForegroundColor DarkGray
    }

    # ============================================================
    # NO ENDPOINTS MODE
    # ============================================================

    if ($NoEndpoints) {

        $input = Convert-ToPerMillion $modelItem.pricing.prompt

        $output = Convert-ToPerMillion $modelItem.pricing.completion

        if ($null -eq $input -or $null -eq $output) {
            continue
        }

        if ($input -gt $MaxInput -or $output -gt $MaxOutput) {
            continue
        }

        # Without endpoints, provider/ZDR cannot be identified reliably.
        if ($ZDR -or $Providers.Count -gt 0) {
            continue
        }

        $Results.Add(
            [PSCustomObject]@{
                Model       = $modelItem.id
                Provider    = "(model default)"
                Context     = [int64]$modelItem.context_length
                InputPer1M  = [double]$input
                OutputPer1M = [double]$output
                TotalPer1M  = [double]($input + $output)
                ZDR         = "UNKNOWN"
                ZDRSource   = "NoEndpoints"
                Endpoint    = ""
            }
        )

        continue
    }

    # ============================================================
    # PARSE MODEL ID
    # ============================================================

    $parts = $modelItem.id -split "/", 2

    if ($parts.Count -ne 2) {
        continue
    }

    $author = [uri]::EscapeDataString($parts[0])
    $slug = [uri]::EscapeDataString($parts[1])

    $endpointUrl = "$BaseUrl/models/$author/$slug/endpoints"

    $endpointResponse = Invoke-OpenRouter $endpointUrl

    if (-not $endpointResponse) {
        continue
    }

    $Endpoints = @($endpointResponse.data.endpoints)

    # ============================================================
    # PROCESS ENDPOINTS
    # ============================================================

    foreach ($endpoint in $Endpoints) {

        # --------------------------------------------------------
        # Provider information
        # --------------------------------------------------------

        $providerName = Get-SafeProperty $endpoint @(
            "provider_name",
            "provider",
            "name"
        )

        $providerSlug = Get-SafeProperty $endpoint @(
            "provider_slug",
            "provider_id",
            "slug"
        )

        if (-not $providerName -and $endpoint.provider_info) {
            $providerName = Get-SafeProperty $endpoint.provider_info @(
                "display_name",
                "name"
            )
        }

        if (-not $providerSlug -and $endpoint.provider_info) {
            $providerSlug = Get-SafeProperty $endpoint.provider_info @(
                "slug",
                "id"
            )
        }

        # --------------------------------------------------------
        # Provider filter
        # --------------------------------------------------------

        if ($Providers.Count -gt 0) {

            $matched = $false

            foreach ($wanted in $Providers) {

                if (
                    ([string]$providerSlug -ieq $wanted) -or
                    ([string]$providerName -ieq $wanted) -or
                    ([string]$providerSlug -like "*$wanted*") -or
                    ([string]$providerName -like "*$wanted*")
                ) {
                    $matched = $true
                    break
                }
            }

            if (-not $matched) {
                continue
            }
        }

        # --------------------------------------------------------
        # Pricing
        # --------------------------------------------------------

        $pricing = $endpoint.pricing

        if (-not $pricing) {
            $pricing = $modelItem.pricing
        }

        if (-not $pricing) {
            continue
        }

        $input = Convert-ToPerMillion (
            Get-SafeProperty $pricing @(
                "prompt",
                "input"
            )
        )

        $output = Convert-ToPerMillion (
            Get-SafeProperty $pricing @(
                "completion",
                "output"
            )
        )

        if ($null -eq $input -or $null -eq $output) {
            continue
        }

        if ($input -gt $MaxInput -or $output -gt $MaxOutput) {
            continue
        }

        # --------------------------------------------------------
        # Determine ZDR
        # --------------------------------------------------------

        $endpointZdr = Get-ZDRFromEndpoint $endpoint

        $knownZdrProvider = Test-KnownZDRProvider `
            -Name ([string]$providerName) `
            -Slug ([string]$providerSlug)

        if ($endpointZdr -eq $true) {

            $isZdr = $true
            $zdrSource = "API"

        }
        elseif ($endpointZdr -eq $false) {

            $isZdr = $false
            $zdrSource = "API"

        }
        elseif ($knownZdrProvider) {

            $isZdr = $true
            $zdrSource = "Provider list"

        }
        else {

            $isZdr = $false
            $zdrSource = "Unknown"
        }

        # --------------------------------------------------------
        # ZDR filter
        # --------------------------------------------------------

        if ($ZDR -and -not $isZdr) {
            continue
        }

        # --------------------------------------------------------
        # Result
        # --------------------------------------------------------

        if ($providerName) {
            $displayProvider = [string]$providerName
        }
        else {
            $displayProvider = [string]$providerSlug
        }

        $endpointId = [string](
            Get-SafeProperty $endpoint @(
                "endpoint_id",
                "id"
            )
        )

        $Results.Add(
            [PSCustomObject]@{
                Model       = $modelItem.id
                Provider    = $displayProvider
                Context     = [int64]$modelItem.context_length
                InputPer1M  = [double]$input
                OutputPer1M = [double]$output
                TotalPer1M  = [double]($input + $output)
                ZDR         = if ($isZdr) { "YES" } else { "NO" }
                ZDRSource   = $zdrSource
                Endpoint    = $endpointId
            }
        )
    }
}

# ================================================================
# SORTING
# ================================================================

switch ($SortBy) {

    "Input" {

        $Sorted = $Results |
            Sort-Object InputPer1M, OutputPer1M
    }

    "Output" {

        $Sorted = $Results |
            Sort-Object OutputPer1M, InputPer1M
    }

    "Context" {

        $Sorted = $Results |
            Sort-Object `
                @{ Expression = "Context"; Descending = $true },
                @{ Expression = "TotalPer1M"; Descending = $false }
    }

    default {

        $Sorted = $Results |
            Sort-Object TotalPer1M, OutputPer1M
    }
}

$Sorted = @(
    $Sorted | Select-Object -First $Limit
)

# ================================================================
# DISPLAY RESULTS
# ================================================================

Write-Host ""

Write-Host "==============================================" -ForegroundColor Green
Write-Host "Results: $($Sorted.Count)" -ForegroundColor Green
Write-Host "==============================================" -ForegroundColor Green

Write-Host ""

if ($Sorted.Count -eq 0) {

    Write-Warning "No model/provider matches the specified filters."

    exit 0
}

$Display = $Sorted | ForEach-Object {

    [PSCustomObject]@{
        Model = $_.Model

        Provider = $_.Provider

        Context = "{0:N0}" -f $_.Context

        Input_M = '$' + ("{0:N4}" -f $_.InputPer1M)

        Output_M = '$' + ("{0:N4}" -f $_.OutputPer1M)

        Total_M = '$' + ("{0:N4}" -f $_.TotalPer1M)

        ZDR = $_.ZDR

        ZDR_Source = $_.ZDRSource
    }
}

$Display | Format-Table -AutoSize

# ================================================================
# CSV EXPORT
# ================================================================

if ($Csv) {

    $Sorted |
        Export-Csv `
            -Path $Csv `
            -NoTypeInformation `
            -Encoding UTF8

    Write-Host ""

    Write-Host "CSV saved to:" -ForegroundColor Green

    Write-Host $Csv
}

# ================================================================
# FOOTER
# ================================================================

Write-Host ""

Write-Host `
    "NOTE: ZDR may depend on the provider's current policy." `
    -ForegroundColor DarkGray

Write-Host `
    "Verify the current policy on OpenRouter before using sensitive data." `
    -ForegroundColor DarkGray