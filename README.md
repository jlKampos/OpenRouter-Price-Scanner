# OpenRouter Provider & Price Scanner

A PowerShell utility for discovering and comparing **OpenRouter models and provider endpoints**, with support for pricing filters, context-length filters, provider filtering, coding-model filtering, CSV export, and **Zero Data Retention (ZDR)** detection.

The script queries the OpenRouter API in real time and can inspect individual model endpoints to determine which providers are available for each model.

> **Important:** ZDR information can change depending on the provider's current data-retention policy. Do not assume that a provider is permanently ZDR-compliant. Always verify the current policy before sending sensitive or confidential data.

---

## Features

* Query OpenRouter's model catalog in real time
* Inspect individual provider endpoints
* Display input and output prices per 1M tokens
* Calculate a simple combined `TotalPer1M` metric
* Filter by Zero Data Retention (ZDR)
* Filter by specific providers
* Filter by minimum context length
* Filter by maximum input price
* Filter by maximum output price
* Filter models commonly used for coding
* Search models by ID or name
* Sort by:

  * Total price
  * Input price
  * Output price
  * Context length
* Limit the number of displayed results
* Export results to CSV
* Optionally skip endpoint queries with `-NoEndpoints`

---

## Requirements

* Windows PowerShell 5.1 or PowerShell 7+
* An OpenRouter API key
* Internet access
* Access to the OpenRouter API

The script uses the OpenRouter API base URL:

```text
https://openrouter.ai/api/v1
```

OpenRouter uses Bearer authentication with the API key.

---

## Installation

Clone the repository:

```powershell
git clone https://github.com/YOUR_USERNAME/YOUR_REPOSITORY.git
cd YOUR_REPOSITORY
```

Or download the repository as a ZIP file and extract it.

The main script is:

```text
providers.ps1
```

---

## API Key Configuration

The script expects the following environment variable:

```text
OPENROUTER_API_KEY
```

The script does **not** contain the API key directly. It reads the key from the environment:

```powershell
$env:OPENROUTER_API_KEY
```

This is preferable to hard-coding the secret into the script or committing it to Git.

### 1. Create an OpenRouter API Key

Create an API key from your OpenRouter account.

OpenRouter's documentation shows the API key being provided through the `OPENROUTER_API_KEY` environment variable.

### 2. Set the API key for the current PowerShell session

Run:

```powershell
$env:OPENROUTER_API_KEY = "sk-or-v1-xxxxxxxxxxxxxxxxxxxxxxxx"
```

Then verify that it is set:

```powershell
if ($env:OPENROUTER_API_KEY) {
    Write-Host "OPENROUTER_API_KEY is configured."
}
```

Do **not** print the actual API key to the terminal or include it in screenshots, logs, commits, or documentation.

### 3. Make the API key persistent on Windows

If you want the variable to remain available after closing PowerShell:

```powershell
[Environment]::SetEnvironmentVariable(
    "OPENROUTER_API_KEY",
    "sk-or-v1-xxxxxxxxxxxxxxxxxxxxxxxx",
    "User"
)
```

Close and reopen PowerShell afterwards.

Verify:

```powershell
$env:OPENROUTER_API_KEY
```

You should see the key value.

> **Security recommendation:** For normal usage, avoid storing secrets directly in scripts. If you use Git, never commit your API key.

---

## Running the Script

Basic usage:

```powershell
.\providers.ps1
```

If PowerShell blocks script execution, you may need to adjust your execution policy.

For example, for the current PowerShell process only:

```powershell
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass
```

Then run:

```powershell
.\providers.ps1
```

---

# Usage

## List all available models/providers

```powershell
.\providers.ps1
```

This queries OpenRouter for the available models and their provider endpoints.

---

## Show only ZDR providers

```powershell
.\providers.ps1 -ZDR
```

This filters the results to providers identified as ZDR by either:

1. ZDR information returned by the API, or
2. the script's configurable known-provider list.

---

## Minimum context length

For example, only show models with at least 1,000,000 tokens of context:

```powershell
.\providers.ps1 -ZDR -MinContext 1000000
```

You can use any positive token count:

```powershell
.\providers.ps1 -MinContext 500000
```

---

## Filter by provider

You can specify one or more providers:

```powershell
.\providers.ps1 -Providers "deepinfra"
```

Multiple providers:

```powershell
.\providers.ps1 -Providers "deepinfra","novita"
```

Provider matching accepts exact matches and partial matches.

For example:

```powershell
.\providers.ps1 -Providers "fireworks"
```

---

## Combine ZDR and provider filters

```powershell
.\providers.ps1 -ZDR -Providers "deepinfra","novita"
```

This returns only results matching the requested providers and the ZDR filter.

---

## Coding models only

Use:

```powershell
.\providers.ps1 -OnlyCoding
```

Combine it with ZDR and context filtering:

```powershell
.\providers.ps1 -ZDR -OnlyCoding -MinContext 500000
```

The coding filter searches model IDs and names for common coding-related families and keywords, including:

```text
code
coder
coding
deepseek
qwen
mimo
gemma
llama
devstral
codestral
glm
gpt
```

---

## Search for a specific model

Use the `-Model` parameter:

```powershell
.\providers.ps1 -Model "deepseek"
```

Or:

```powershell
.\providers.ps1 -Model "qwen"
```

The search checks both the model ID and model name.

---

## Maximum input price

Set the maximum input price per 1M tokens:

```powershell
.\providers.ps1 -MaxInput 0.20
```

For example:

```powershell
.\providers.ps1 -ZDR -MaxInput 0.20
```

---

## Maximum output price

Set the maximum output price per 1M tokens:

```powershell
.\providers.ps1 -MaxOutput 0.30
```

You can combine both:

```powershell
.\providers.ps1 -ZDR -MaxInput 0.20 -MaxOutput 0.30
```

---

# Sorting

The `-SortBy` parameter supports:

```text
Total
Input
Output
Context
```

### Sort by total price

```powershell
.\providers.ps1 -ZDR -SortBy Total
```

This is the default.

### Sort by input price

```powershell
.\providers.ps1 -ZDR -SortBy Input
```

### Sort by output price

```powershell
.\providers.ps1 -ZDR -SortBy Output
```

### Sort by context length

```powershell
.\providers.ps1 -ZDR -SortBy Context
```

Context is sorted from largest to smallest.

---

# Limit Results

The default limit is **30 results**.

Change it with:

```powershell
.\providers.ps1 -Limit 50
```

For example:

```powershell
.\providers.ps1 -ZDR -MinContext 1000000 -Limit 100
```

---

# CSV Export

Export the results to a CSV file:

```powershell
.\providers.ps1 -ZDR -Csv ".\zdr-models.csv"
```

You can combine CSV export with other filters:

```powershell
.\providers.ps1 `
    -ZDR `
    -OnlyCoding `
    -MinContext 1000000 `
    -SortBy Total `
    -Limit 100 `
    -Csv ".\coding-zdr-models.csv"
```

The CSV contains fields including:

* `Model`
* `Provider`
* `Context`
* `InputPer1M`
* `OutputPer1M`
* `TotalPer1M`
* `ZDR`
* `ZDRSource`
* `Endpoint`

---

# No Endpoint Mode

By default, the script queries individual model endpoints to obtain provider-level information.

If you only want model-level pricing and do not need provider/ZDR information:

```powershell
.\providers.ps1 -NoEndpoints
```

This mode is faster because it avoids querying every model's provider endpoints.

However, provider-specific filters cannot be used reliably with `-NoEndpoints`.

Therefore, these combinations are intentionally ignored:

```powershell
.\providers.ps1 -NoEndpoints -ZDR
```

```powershell
.\providers.ps1 -NoEndpoints -Providers "deepinfra"
```

---

# Recommended Examples

### Find cheap ZDR models with at least 1M context

```powershell
.\providers.ps1 `
    -ZDR `
    -MinContext 1000000 `
    -MaxInput 0.20 `
    -MaxOutput 0.30 `
    -SortBy Total
```

### Find coding models with large context

```powershell
.\providers.ps1 `
    -OnlyCoding `
    -MinContext 1000000 `
    -SortBy Context
```

### Find ZDR coding models

```powershell
.\providers.ps1 `
    -ZDR `
    -OnlyCoding `
    -MinContext 500000 `
    -SortBy Total
```

### Compare specific providers

```powershell
.\providers.ps1 `
    -Providers "deepinfra","novita","fireworks" `
    -SortBy Total
```

### Export a large ZDR model list

```powershell
.\providers.ps1 `
    -ZDR `
    -MinContext 1000000 `
    -Limit 200 `
    -Csv ".\zdr-models.csv"
```

---

# Understanding the Output

Example:

```text
Model                         Provider       Context     Input_M   Output_M   Total_M   ZDR
-----                         --------       -------     -------   --------   -------   ---
deepseek/deepseek-r1          DeepInfra      163840      $0.1400   $0.5500    $0.6900   YES
qwen/qwen3-coder              Novita         1000000     $0.1800   $0.8000    $0.9800   YES
```

### Context

The model's context window in tokens.

For example:

```text
1,000,000
```

means the model supports a context length of approximately one million tokens.

### Input_M

Input price per 1 million tokens.

### Output_M

Output price per 1 million tokens.

### Total_M

A simple comparison metric:

```text
Total_M = Input_M + Output_M
```

For example:

```text
Input = $0.20 / 1M
Output = $0.50 / 1M

Total = $0.70 / 1M
```

This is **not** a real-world usage estimate. It simply provides a convenient way to compare providers/models using the same hypothetical 1M input + 1M output workload.

### ZDR

Possible values:

```text
YES
NO
UNKNOWN
```

### ZDR_Source

Indicates how the ZDR status was determined.

Possible values include:

```text
API
Provider list
Unknown
NoEndpoints
```

---

# How ZDR Detection Works

The script uses two mechanisms.

## 1. API-provided information

The script checks endpoint properties such as:

```text
zdr
zero_data_retention
zeroDataRetention
```

It also checks privacy/data-retention fields where available.

If the API explicitly reports ZDR status, that information takes priority.

## 2. Known provider list

The script also maintains a configurable list:

```powershell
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
```

This list can be modified as provider policies change.

> **Important:** The provider list is only a convenience mechanism. Provider privacy policies can change. Always verify the current provider policy before using ZDR as a requirement for sensitive workloads.

---

# API Key Security

Never commit your API key to Git.

Do **not** do this:

```powershell
$OPENROUTER_API_KEY = "sk-or-v1-your-real-key"
```

Do not put the key in:

* `providers.ps1`
* `README.md`
* `.env` files committed to Git
* screenshots
* GitHub Issues
* GitHub Actions logs
* shell history shared publicly

The recommended approach is to use the environment variable:

```powershell
$env:OPENROUTER_API_KEY = "sk-or-v1-..."
```

The script reads:

```powershell
$env:OPENROUTER_API_KEY
```

and sends it as a Bearer token to the OpenRouter API. OpenRouter's current API examples use the same environment-variable approach.

If a key is accidentally committed to a public repository, revoke/rotate it immediately.

---

# GitHub `.gitignore`

If you use local configuration files, consider adding:

```gitignore
# Secrets
.env
.env.*
*.secret

# Local exports
*.csv

# PowerShell history/logs
*.log
```

Never rely on `.gitignore` as a substitute for secret management. A secret that has already been committed remains in Git history even after the file is deleted.

---

# Requirements for Running

The script does not require a Python runtime, Node.js, or an OpenRouter SDK.

It uses PowerShell's built-in HTTP functionality:

```powershell
Invoke-RestMethod
```

and communicates directly with the OpenRouter REST API.

---

# Project Structure

A simple repository layout can look like:

```text
.
├── providers.ps1
├── README.md
├── LICENSE
└── .gitignore
```

---

# Limitations

### Provider policies can change

The ZDR provider list is manually maintained and should not be treated as an authoritative legal/privacy guarantee.

### API response formats can change

The script attempts to support multiple possible property names, but changes to OpenRouter's API may require updates.

### Pricing is simplified

`TotalPer1M` is only:

```text
1M input + 1M output
```

It does not represent a specific application's actual token usage.

### Endpoint discovery can be slow

When `-NoEndpoints` is not used, the script may perform many API requests because it queries individual endpoints for the models returned by OpenRouter.

For large model catalogs, this can take some time.

---

# Contributing

Contributions are welcome.

Useful contributions include:

* Updating the known ZDR provider list
* Improving provider detection
* Supporting new OpenRouter API fields
* Improving filtering
* Adding additional output formats
* Improving performance
* Adding tests
* Improving documentation

When modifying the ZDR provider list, please provide a reliable source for the provider's current policy.

---

# Disclaimer

This project is an independent utility and is not affiliated with OpenRouter.

The ZDR classification provided by this script should not be considered a legal, contractual, or privacy guarantee.

Always verify the current provider and OpenRouter policies before processing sensitive, confidential, regulated, or personal data.

---

# License

Add your preferred license here.

For example:

```text
MIT License
```

If this repository is intended to be open source, consider adding a `LICENSE` file to the repository.

---

## OpenRouter

For API documentation and current provider/model information, visit:

[OpenRouter](https://openrouter.ai/?utm_source=chatgpt.com)

OpenRouter's API documentation and model pages provide the current API usage, authentication, model, and provider information.


## Screenshots CMDER

![img1](./imgs/providers_example_1.png)

![img2](./imgs/providers_example_2.png)

![img3](./imgs/providers_example_3.png)
