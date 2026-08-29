<#
.SYNOPSIS

    Scans OpenRouter models and provider endpoints, including
    ZDR, pricing, provider discounts, and cache-read pricing.

.DESCRIPTION

    Uses the OpenRouter API in real time.

    The API key is read from:

        $env:OPENROUTER_API_KEY

    The script can:

      - List OpenRouter models and providers
      - Compare provider pricing
      - Show input pricing
      - Show cache-read pricing
      - Show output pricing
      - Calculate normal and cached comparison totals
      - Filter by ZDR
      - Filter by provider
      - Filter by minimum context length
      - Filter by maximum input/output price
      - Filter coding-oriented models
      - Search models by ID/name
      - Detect provider discounts when exposed by the API
      - Filter discounted endpoints
      - Filter by minimum discount
      - Export results to CSV
      - Sort results by price, context, or discount
      - Optionally skip endpoint queries

    IMPORTANT ABOUT ZDR:

      OpenRouter treats Zero Data Retention as a provider policy.

      The script first attempts to use ZDR information exposed by
      the endpoint/API and falls back to a configurable provider list.

      Always verify the current provider policy before sending
      sensitive or confidential data.

    IMPORTANT ABOUT DISCOUNTS:

      The script does NOT assume that a low price is a promotion.

      A provider is marked as discounted only when explicit discount
      information is available from the API.

      The discount percentage is calculated from:

          discount_to_user

      when that field is exposed by the endpoint.

      Promotional pricing can change over time.

    IMPORTANT ABOUT CACHE READ:

      Cache Read is treated as a separate pricing metric.

      TotalPer1M:

          1M normal input + 1M output

      CachedTotalPer1M:

          1M cached input + 1M output

      CachedTotalPer1M is a comparison metric only. It does not
      represent the actual cost of a real request unless the entire
      1M input workload is actually served as cache hits.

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

    -DiscountOnly

        Shows only endpoints with an explicit provider discount.

    -MinDiscount

        Minimum discount percentage.

        Example:

          .\providers.ps1 -DiscountOnly -MinDiscount 20

    -SortBy

        Total | Input | Output | Context | Discount | CachedTotal

    -Limit

        Maximum number of results. Default: 30.

    -Csv

        Exports results to CSV.

    -NoEndpoints

        Does not query individual provider endpoints.

    - IncludeFre

        Shows free models.   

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

    [switch]$DiscountOnly,

    [double]$MinDiscount = 0,

    [switch]$IncludeFree,

    [switch]$FreeOnly,

    [ValidateSet(
        "Total",
        "Input",
        "Output",
        "Context",
        "Discount",
        "CachedTotal"
    )]
    [string]$SortBy = "Total",

    [int]$Limit = 30,

    [string]$Csv = "",

    [switch]$NoEndpoints
)

$ErrorActionPreference = "Stop"

$BaseUrl = "https://openrouter.ai/api/v1"

# ================================================================
# API KEY
# ================================================================

if (-not $env:OPENROUTER_API_KEY) {
    Write-Error "OPENROUTER_API_KEY is not defined."
    exit 1
}

$Headers = @{
    Authorization = "Bearer $($env:OPENROUTER_API_KEY)"
}

# ================================================================
# KNOWN ZDR PROVIDERS
# ================================================================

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

# ================================================================
# HTTP HELPER
# ================================================================

function Invoke-OpenRouter {
    param(
        [string]$Uri
    )

    try {
        return Invoke-RestMethod `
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

# ================================================================
# SAFE PROPERTY ACCESS
# ================================================================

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

# ================================================================
# PRICE CONVERSION
# ================================================================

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

# ================================================================
# CACHE READ PRICE
# ================================================================

function Get-CacheReadPrice {
    param(
        $Pricing
    )

    if ($null -eq $Pricing) {
        return $null
    }

    $cacheRead = Get-SafeProperty $Pricing @(
        "input_cache_read",
        "cache_read",
        "cacheRead"
    )

    return Convert-ToPerMillion $cacheRead
}

# ================================================================
# THROUGHPUT EXTRACTION (ADICIONADO)
# ================================================================

function Get-Throughput {
    param(
        $Object
    )

    if ($null -eq $Object) { return $null }

    $namesPattern = "(throughput|tokens|tps|rps|tokens_per_second|tokensPerSecond|throughputTokensPerSecond)"

    function Search-Obj {
        param($o, [int]$depth = 0)

        if ($null -eq $o) { return $null }
        if ($depth -gt 8) { return $null } # evita recursão infinita

        # Se for um valor simples, nada a procurar aqui
        if ($o -is [string] -or $o -is [int] -or $o -is [double] -or $o -is [decimal]) {
            return $null
        }

        # Itera propriedades de objetos/hashtables/PSObjects
        foreach ($prop in $o.PSObject.Properties) {
            $pname = $prop.Name
            $pval  = $prop.Value

            if ($pname -match $namesPattern) {
                if ($null -ne $pval) {
                    $normalized = Normalize-ThroughputValue -Value $pval
                    if ($null -ne $normalized) { return $normalized }
                    return $pval
                }
            }

            # Se o valor for colecção, pesquisar cada item
            if ($pval -ne $null) {
                if ($pval -is [System.Collections.IEnumerable] -and -not ($pval -is [string])) {
                    foreach ($item in $pval) {
                        $found = Search-Obj $item ($depth + 1)
                        if ($found -ne $null) { return $found }
                    }
                }
                else {
                    $found = Search-Obj $pval ($depth + 1)
                    if ($found -ne $null) { return $found }
                }
            }
        }

        return $null
    }

    return Search-Obj $Object 0
}

function Normalize-ThroughputValue {
    param($Value)
    if ($null -eq $Value) { return $null }
    if ($Value -is [int] -or $Value -is [double] -or $Value -is [decimal]) { return [double]$Value }
    $s = [string]$Value
    $clean = $s -replace "[^\d\.\-eE]", ""
    $num = 0.0
    if ([double]::TryParse($clean, [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$num)) {
        return [double]$num
    }
    return $null
}

function Get-Throughput {
    param($Object)
    if ($null -eq $Object) { return $null }
    $namesPattern = "(throughput|tokens|tps|rps|tokens_per_second|tokensPerSecond|throughputTokensPerSecond)"
    function Search-Obj {
        param($o, [int]$depth = 0)
        if ($null -eq $o) { return $null }
        if ($depth -gt 8) { return $null }
        if ($o -is [string] -or $o -is [int] -or $o -is [double] -or $o -is [decimal]) { return $null }
        foreach ($prop in $o.PSObject.Properties) {
            $pname = $prop.Name
            $pval  = $prop.Value
            if ($pname -match $namesPattern) {
                if ($null -ne $pval) {
                    $normalized = Normalize-ThroughputValue -Value $pval
                    if ($null -ne $normalized) { return $normalized }
                    return $pval
                }
            }
            if ($pval -ne $null) {
                if ($pval -is [System.Collections.IEnumerable] -and -not ($pval -is [string])) {
                    foreach ($item in $pval) {
                        $found = Search-Obj $item ($depth + 1)
                        if ($found -ne $null) { return $found }
                    }
                }
                else {
                    $found = Search-Obj $pval ($depth + 1)
                    if ($found -ne $null) { return $found }
                }
            }
        }
        return $null
    }
    return Search-Obj $Object 0
}



# ================================================================
# ZDR PROVIDER LIST CHECK
# ================================================================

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

# ================================================================
# ZDR API DETECTION
# ================================================================

function Get-ZDRFromEndpoint {
    param(
        $Endpoint
    )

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

            if (
                $text -match "retain" -or
                $text -match "retention"
            ) {
                return $false
            }
        }
    }

    return $null
}

# ================================================================
# DISCOUNT DETECTION
# ================================================================

function Get-DiscountInfo {
    param(
        $Endpoint
    )

    $rawDiscount = Get-SafeProperty $Endpoint @(
        "discount_to_user",
        "discountToUser"
    )

    if ($null -eq $rawDiscount) {

        $pricing = Get-SafeProperty $Endpoint @(
            "pricing"
        )

        if ($pricing) {

            $rawDiscount = Get-SafeProperty $pricing @(
                "discount_to_user",
                "discountToUser"
            )
        }
    }

    if ($null -eq $rawDiscount) {

        return [PSCustomObject]@{
            HasDiscount = $false
            Percent     = 0.0
            Factor      = 1.0
            Source      = "Not reported by API"
        }
    }

    $discount = 0.0

    $ok = [double]::TryParse(
        [string]$rawDiscount,
        [Globalization.NumberStyles]::Float,
        [Globalization.CultureInfo]::InvariantCulture,
        [ref]$discount
    )

    if (-not $ok) {

        return [PSCustomObject]@{
            HasDiscount = $false
            Percent     = 0.0
            Factor      = 1.0
            Source      = "Unrecognized API value"
        }
    }

    if ($discount -gt 1.0) {
        $discount = $discount / 100.0
    }

    if ($discount -lt 0.0) {
        $discount = 0.0
    }

    if ($discount -gt 1.0) {
        $discount = 1.0
    }

    $percent = $discount * 100.0

    return [PSCustomObject]@{
        HasDiscount = ($percent -gt 0.0)
        Percent     = $percent
        Factor      = (1.0 - $discount)
        Source      = "API: discount_to_user"
    }
}

# ================================================================
# HEADER
# ================================================================

Write-Host ""

Write-Host "==============================================" -ForegroundColor Cyan
Write-Host "       OpenRouter Price Scanner v3" -ForegroundColor Cyan
Write-Host "==============================================" -ForegroundColor Cyan

Write-Host ""

Write-Host "Filters:" -ForegroundColor Yellow

Write-Host "  ZDR:              $(if ($ZDR) { 'YES' } else { 'NO' })"

if ($Providers.Count -gt 0) {
    Write-Host "  Providers:      $($Providers -join ', ')"
}
else {
    Write-Host "  Providers:        ALL"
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

Write-Host "  Discount Only:    $(if ($DiscountOnly) { 'YES' } else { 'NO' })"

if ($MinDiscount -gt 0) {
    Write-Host "  Min Discount:     $MinDiscount%"
}

Write-Host "  Free Models:      $(if ($FreeOnly) { 'ONLY' } elseif ($IncludeFree) { 'YES' } else { 'NO' })"


Write-Host ""

# ================================================================
# FETCH MODELS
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
        $Models |
            Where-Object {
                $_.id -like "*$Model*" -or
                $_.name -like "*$Model*"
            }
    )
}

if ($MinContext -gt 0) {

    $Models = @(
        $Models |
            Where-Object {
                [int64]$_.context_length -ge $MinContext
            }
    )
}

if ($OnlyCoding) {

    $CodingPattern =
        "code|coder|coding|deepseek|qwen|mimo|gemma|llama|devstral|codestral|glm|gpt"

    $Models = @(
        $Models |
            Where-Object {
                "$($_.id) $($_.name)" -match $CodingPattern
            }
    )
}

# ================================================================
# FREE MODEL FILTERS
# ================================================================

if ($FreeOnly) {

    $Models = @(
        $Models |
        Where-Object {
            $_.id -like "*:free"
        }
    )

}
elseif (-not $IncludeFree) {

    $Models = @(
        $Models |
        Where-Object {
            $_.id -notlike "*:free"
        }
    )
}

Write-Host `
    "Models after filters: $($Models.Count)" `
    -ForegroundColor DarkGray

Write-Host ""

# ================================================================
# RESULT COLLECTION
# ================================================================

$Results = New-Object System.Collections.Generic.List[object]

$index = 0

# ================================================================
# MODEL LOOP
# ================================================================

foreach ($modelItem in $Models) {

    $index++

    if (($index % 25) -eq 0) {

        Write-Host `
            "Processed $index / $($Models.Count)..." `
            -ForegroundColor DarkGray
    }

    # ============================================================
    # NO ENDPOINT MODE
    # ============================================================

    if ($NoEndpoints) {

        $modelPricing = $modelItem.pricing

        $input =
            Convert-ToPerMillion (
                Get-SafeProperty $modelPricing @(
                    "prompt",
                    "input"
                )
            )

        $cacheRead =
            Get-CacheReadPrice $modelPricing

        $output =
            Convert-ToPerMillion (
                Get-SafeProperty $modelPricing @(
                    "completion",
                    "output"
                )
            )

        if (
            $null -eq $input -or
            $null -eq $output
        ) {
            continue
        }

        if (
            $input -gt $MaxInput -or
            $output -gt $MaxOutput
        ) {
            continue
        }

        # Provider/ZDR/discount information is unavailable without
        # querying individual endpoints.

        if (
            $ZDR -or
            $Providers.Count -gt 0 -or
            $DiscountOnly -or
            $MinDiscount -gt 0
        ) {
            continue
        }

        if ($null -ne $cacheRead) {

            $cachedTotal =
                [double]$cacheRead +
                [double]$output

            $cacheSource = "API"
        }
        else {

            $cachedTotal = $null
            $cacheSource = "Not reported"
        }

        # tentar extrair throughput do modelItem ou do pricing do modelo
        $throughput = Get-Throughput $modelItem
        if ($null -eq $throughput -and $modelItem.pricing) {
            $throughput = Get-Throughput $modelItem.pricing
        }

        $Results.Add(
            [PSCustomObject]@{
                Model =
                    $modelItem.id

                Provider =
                    "(model default)"

                Context =
                    [int64]$modelItem.context_length

                Throughput =
                    if ($throughput) {
                        [double]$throughput
                    }
                    else {
                        $null
                    }

                InputPer1M =
                    [double]$input    

                CacheReadPer1M =
                    if ($null -ne $cacheRead) {
                        [double]$cacheRead
                    }
                    else {
                        $null
                    }

                OutputPer1M =
                    [double]$output

                TotalPer1M =
                    [double]($input + $output)

                CachedTotalPer1M =
                    $cachedTotal

                CacheReadSource =
                    $cacheSource

                BaseInputPer1M =
                    $null

                BaseOutputPer1M =
                    $null

                BaseTotalPer1M =
                    $null

                DiscountPercent =
                    0.0

                Discounted =
                    "UNKNOWN"

                DiscountSource =
                    "NoEndpoints"

                ZDR =
                    "UNKNOWN"

                ZDRSource =
                    "NoEndpoints"

                Endpoint =
                    ""
                    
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

    $author =
        [uri]::EscapeDataString($parts[0])

    $slug =
        [uri]::EscapeDataString($parts[1])

    $endpointUrl =
        "$BaseUrl/models/$author/$slug/endpoints"

    $endpointResponse =
        Invoke-OpenRouter $endpointUrl

    if (-not $endpointResponse) {
        continue
    }

    $Endpoints =
        @($endpointResponse.data.endpoints)

    # ============================================================
    # ENDPOINT LOOP
    # ============================================================

    foreach ($endpoint in $Endpoints) {


        # --------------------------------------------------------
        # Provider information
        # --------------------------------------------------------

        $providerName =
            Get-SafeProperty $endpoint @(
                "provider_name",
                "provider",
                "name"
            )

        $providerSlug =
            Get-SafeProperty $endpoint @(
                "provider_slug",
                "provider_id",
                "slug"
            )

        if (
            -not $providerName -and
            $endpoint.provider_info
        ) {

            $providerName =
                Get-SafeProperty $endpoint.provider_info @(
                    "display_name",
                    "name"
                )
        }

        if (
            -not $providerSlug -and
            $endpoint.provider_info
        ) {

            $providerSlug =
                Get-SafeProperty $endpoint.provider_info @(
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

                $slugMatch =
                    ([string]$providerSlug -ieq $wanted) -or
                    ([string]$providerSlug -like "*$wanted*")

                $nameMatch =
                    ([string]$providerName -ieq $wanted) -or
                    ([string]$providerName -like "*$wanted*")

                if ($slugMatch -or $nameMatch) {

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

        $pricing =
            Get-SafeProperty $endpoint @(
                "pricing"
            )

        if (-not $pricing) {
            $pricing = $modelItem.pricing
        }

        if (-not $pricing) {
            continue
        }

        $input =
            Convert-ToPerMillion (
                Get-SafeProperty $pricing @(
                    "prompt",
                    "input"
                )
            )

        $cacheRead =
            Get-CacheReadPrice $pricing

        $output =
            Convert-ToPerMillion (
                Get-SafeProperty $pricing @(
                    "completion",
                    "output"
                )
            )

        if (
            $null -eq $input -or
            $null -eq $output
        ) {
            continue
        }

        # --------------------------------------------------------
        # Discount detection
        # --------------------------------------------------------

        $discountInfo =
            Get-DiscountInfo $endpoint

        $discountPercent =
            [double]$discountInfo.Percent

        $discounted =
            [bool]$discountInfo.HasDiscount

        $discountSource =
            [string]$discountInfo.Source

        # --------------------------------------------------------
        # Discount filter
        # --------------------------------------------------------

        if (
            $DiscountOnly -and
            -not $discounted
        ) {
            continue
        }

        if (
            $MinDiscount -gt 0 -and
            $discountPercent -lt $MinDiscount
        ) {
            continue
        }

        # --------------------------------------------------------
        # Current price filter
        # --------------------------------------------------------

        if (
            $input -gt $MaxInput -or
            $output -gt $MaxOutput
        ) {
            continue
        }

        # --------------------------------------------------------
        # Cached total
        # --------------------------------------------------------

        if ($null -ne $cacheRead) {

            $cachedTotal =
                [double]$cacheRead +
                [double]$output

            $cacheSource = "API"
        }
        else {

            $cachedTotal = $null
            $cacheSource = "Not reported"
        }

        # --------------------------------------------------------
        # Calculate base price
        # --------------------------------------------------------

        $baseInput = $null
        $baseOutput = $null
        $baseTotal = $null

        if (
            $discounted -and
            $discountInfo.Factor -gt 0
        ) {

            $baseInput =
                [double]$input /
                [double]$discountInfo.Factor

            $baseOutput =
                [double]$output /
                [double]$discountInfo.Factor

            $baseTotal =
                [double]$baseInput +
                [double]$baseOutput
        }

        # --------------------------------------------------------
        # Determine ZDR
        # --------------------------------------------------------

        $endpointZdr =
            Get-ZDRFromEndpoint $endpoint

        $knownZdrProvider =
            Test-KnownZDRProvider `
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

        if (
            $ZDR -and
            -not $isZdr
        ) {
            continue
        }

        # --------------------------------------------------------
        # Provider display name
        # --------------------------------------------------------

        if ($providerName) {
            $displayProvider = [string]$providerName
        }
        else {
            $displayProvider = [string]$providerSlug
        }

        # --------------------------------------------------------
        # Endpoint ID
        # --------------------------------------------------------

        $endpointId =
            [string](
                Get-SafeProperty $endpoint @(
                    "endpoint_id",
                    "id"
                )
            )

        # --------------------------------------------------------
        # Extract throughput (ADICIONADO): endpoint -> pricing -> provider_info -> model
        # --------------------------------------------------------
        $throughput = $null

        $tpBlock = Get-SafeProperty $endpoint @("throughput_last_30m","throughput_last_5m","throughput")
        if ($tpBlock) {
            $p50 = Get-SafeProperty $tpBlock @("p50","median","p50_ms")
            if ($null -ne $p50) {
                if ($p50 -is [System.Management.Automation.PSObject] -or $p50 -is [hashtable]) {
                    $p50 = Get-SafeProperty $p50 @("value","val")
                }
                $throughput = Normalize-ThroughputValue -Value $p50
                $throughputSource = "throughput_last_* .p50"
            }
        }

        if ($null -eq $throughput) {
            $throughput = Get-SafeProperty $endpoint @("throughput","tokens_per_second","tokensPerSecond","tps","throughput_last_30m")
            if ($null -ne $throughput) { $throughput = Normalize-ThroughputValue -Value $throughput; $throughputSource = "endpoint direct" }
        }
        if ($null -eq $throughput -and $pricing) {
            $throughput = Get-SafeProperty $pricing @("throughput","tokens_per_second","tokensPerSecond","tps")
            if ($null -ne $throughput) { $throughput = Normalize-ThroughputValue -Value $throughput; $throughputSource = "pricing" }
        }
        if ($null -eq $throughput -and $endpoint.provider_info) {
            $throughput = Get-SafeProperty $endpoint.provider_info @("throughput","tokens_per_second","tokensPerSecond","tps")
            if ($null -ne $throughput) { $throughput = Normalize-ThroughputValue -Value $throughput; $throughputSource = "provider_info" }
        }

        if ($null -eq $throughput) {
            $throughput = Get-Throughput $endpoint
            if ($null -ne $throughput) { $throughputSource = "recursive endpoint search" }
            else {
                $throughput = Get-Throughput $modelItem
                if ($null -ne $throughput) { $throughputSource = "recursive modelItem search" }
            }
        }

        if ($null -ne $throughput) {
            $num = 0.0
            $ok = [double]::TryParse([string]$throughput, [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$num)
            if ($ok) { $throughput = [double]$num }
        }


        # --------------------------------------------------------
        # Add result
        # --------------------------------------------------------

        $Results.Add(
            [PSCustomObject]@{

                Model =
                    $modelItem.id

                Provider =
                    $displayProvider

                Context =
                    [int64]$modelItem.context_length

                Throughput =
                    if ($throughput) {
                        [double]$throughput
                    }
                    else {
                        $null
                    }

                InputPer1M =
                    [double]$input

                CacheReadPer1M =
                    if ($null -ne $cacheRead) {
                        [double]$cacheRead
                    }
                    else {
                        $null
                    }

                OutputPer1M =
                    [double]$output

                TotalPer1M =
                    [double]($input + $output)

                CachedTotalPer1M =
                    $cachedTotal

                CacheReadSource =
                    $cacheSource

                BaseInputPer1M =
                    if ($null -ne $baseInput) {
                        [double]$baseInput
                    }
                    else {
                        $null
                    }

                BaseOutputPer1M =
                    if ($null -ne $baseOutput) {
                        [double]$baseOutput
                    }
                    else {
                        $null
                    }

                BaseTotalPer1M =
                    if ($null -ne $baseTotal) {
                        [double]$baseTotal
                    }
                    else {
                        $null
                    }

                DiscountPercent =
                    [double]$discountPercent

                Discounted =
                    if ($discounted) {
                        "YES"
                    }
                    else {
                        "NO"
                    }

                DiscountSource =
                    $discountSource

                ZDR =
                    if ($isZdr) {
                        "YES"
                    }
                    else {
                        "NO"
                    }

                ZDRSource =
                    $zdrSource

                Endpoint =
                    $endpointId
            }
        )
    }
}

# ================================================================
# SORTING
# ================================================================

switch ($SortBy) {

    "Input" {

        $Sorted =
            $Results |
            Sort-Object `
                InputPer1M,
                OutputPer1M
    }

    "Output" {

        $Sorted =
            $Results |
            Sort-Object `
                OutputPer1M,
                InputPer1M
    }

    "Context" {

        $Sorted =
            $Results |
            Sort-Object `
                @{ Expression = "Context"; Descending = $true },
                @{ Expression = "TotalPer1M"; Descending = $false }
    }

    "Discount" {

        $Sorted =
            $Results |
            Sort-Object `
                @{ Expression = "DiscountPercent"; Descending = $true },
                @{ Expression = "TotalPer1M"; Descending = $false }
    }

    "CachedTotal" {

        $Sorted =
            $Results |
            Sort-Object `
                @{ Expression = "CachedTotalPer1M"; Descending = $false },
                @{ Expression = "TotalPer1M"; Descending = $false }
    }

    default {

        $Sorted =
            $Results |
            Sort-Object `
                TotalPer1M,
                InputPer1M
    }
}

# apply limit
$Final = $Sorted | Select-Object -First $Limit

# output
if ($Csv) {
    $Final | Export-Csv -Path $Csv -NoTypeInformation -Encoding UTF8
    Write-Host "Exported $($Final.Count) rows to $Csv"
}
else {
    $Final | Format-Table -AutoSize
}

# ================================================================
# FOOTER / SUMMARY
# ================================================================

# número total de resultados antes do limite
$TotalResults = $Results.Count

# número final após ordenação e limite
$Shown = $Final.Count

Write-Host ""
Write-Host "==============================================" -ForegroundColor Cyan
Write-Host "Summary" -ForegroundColor Cyan
Write-Host "==============================================" -ForegroundColor Cyan

Write-Host ("Total endpoints found: {0}" -f $TotalResults) -ForegroundColor Yellow
Write-Host ("Endpoints shown (limit {0}): {1}" -f $Limit, $Shown) -ForegroundColor Yellow

# contar ZDR / discounted
$zdrCount = ($Results | Where-Object { $_.ZDR -eq "YES" }).Count
$discountCount = ($Results | Where-Object { $_.Discounted -eq "YES" }).Count

Write-Host ("ZDR endpoints found: {0}" -f $zdrCount) -ForegroundColor Green
Write-Host ("Discounted endpoints found: {0}" -f $discountCount) -ForegroundColor Green

# mostrar menor/maior throughput se disponível (numérico)
$numericThroughputs = $Results | Where-Object { $_.Throughput -ne $null -and ($_.Throughput -is [double]) } | Select-Object -ExpandProperty Throughput

if ($numericThroughputs.Count -gt 0) {
    $minT = ($numericThroughputs | Measure-Object -Minimum).Minimum
    $maxT = ($numericThroughputs | Measure-Object -Maximum).Maximum
    Write-Host ("Throughput (min..max): {0} .. {1} tokens/sec" -f $minT, $maxT) -ForegroundColor Cyan
}
else {
    Write-Host "Throughput: no numeric values reported" -ForegroundColor DarkGray
}

Write-Host ""

# Avisos e notas
Write-Host "Notes:" -ForegroundColor Magenta
Write-Host " - Prices and discounts are taken from the API in real time; verify provider pages for promotions." -ForegroundColor DarkGray
Write-Host " - ZDR detection uses endpoint fields and a provider list; always confirm provider policy before sending sensitive data." -ForegroundColor DarkGray

# Se o utilizador pediu CSV mas já foi exportado, a mensagem já foi mostrada.
if ($Csv -and (Test-Path $Csv)) {
    Write-Host ("CSV exported to: {0}" -f $Csv) -ForegroundColor Green
}

Write-Host ""
Write-Host "Done." -ForegroundColor Cyan

# Exit code: 0 success, 1 if no results
if ($TotalResults -eq 0) {
    exit 1
}
else {
    exit 0
}
