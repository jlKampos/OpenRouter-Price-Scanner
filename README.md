# OpenRouter Provider & Price Scanner

A PowerShell utility for discovering and comparing **OpenRouter models and provider endpoints** in real time.

The script queries the OpenRouter API and can inspect individual model endpoints to determine provider availability, pricing, ZDR status, and explicit provider discount information when available.

> **Important:** ZDR and pricing information can change depending on the provider's current policies and OpenRouter's API data. Do not assume that a provider is permanently ZDR-compliant or that a reported discount is permanent. Always verify the current provider policy and pricing before using sensitive or confidential data.

---

## Features

* Query OpenRouter's model catalog in real time
* Inspect individual provider endpoints
* Display input and output prices per 1M tokens
* Calculate a simple `TotalPer1M` comparison metric
* Show estimated base pricing when an explicit discount is available
* Detect provider discounts when explicitly reported by the API
* Filter by Zero Data Retention (ZDR)
* Filter by specific providers
* Filter by minimum context length
* Filter by maximum input price
* Filter by maximum output price
* Filter by minimum discount percentage
* Show only discounted endpoints
* Filter models commonly used for coding
* Search models by ID or name
* Sort by:

  * Total price
  * Input price
  * Output price
  * Context length
  * Discount
* Limit the number of displayed results
* Export results to CSV
* Optionally skip endpoint queries with `-NoEndpoints`

---

## Requirements

* Windows
* Windows PowerShell 5.1 or PowerShell 7+
* An OpenRouter API key
* Internet access
* Access to the OpenRouter API

The script uses the OpenRouter API base URL:

```text
https://openrouter.ai/api/v1
```

Authentication is performed using a Bearer token.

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

# API Key Configuration

The script expects the following environment variable:

```text
OPENROUTER_API_KEY
```

The script does **not** contain the API key directly. It reads the key from:

```powershell
$env:OPENROUTER_API_KEY
```

This avoids hard-coding the secret into the script.

---

## 1. Create an OpenRouter API Key

Create an API key from your OpenRouter account.

Keep the key private and never commit it to GitHub.

---

## 2. Set the API Key for the Current PowerShell Session

Run:

```powershell
$env:OPENROUTER_API_KEY = "sk-or-v1-xxxxxxxxxxxxxxxxxxxxxxxx"
```

Verify that the variable is configured:

```powershell
if ($env:OPENROUTER_API_KEY) {
    Write-Host "OPENROUTER_API_KEY is configured."
}
else {
    Write-Host "OPENROUTER_API_KEY is NOT configured."
}
```

Do **not** print the actual key to the terminal or include it in screenshots, logs, commits, issues, or documentation.

---

## 3. Make the API Key Persistent on Windows

To make the environment variable available to future PowerShell sessions:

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
if ($env:OPENROUTER_API_KEY) {
    Write-Host "OPENROUTER_API_KEY is configured."
}
```

> **Security recommendation:** Never store your API key directly inside `providers.ps1` or commit it to a repository.

---

# Running the Script

Basic usage:

```powershell
.\providers.ps1
```

If the script has been added to your PowerShell profile or command path, you can also run:

```powershell
providers
```

If PowerShell blocks local script execution, you may need to allow scripts for the current process:

```powershell
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass
```

Then run:

```powershell
.\providers.ps1
```

---

# Usage

## List Models and Providers

```powershell
.\providers.ps1
```

This queries OpenRouter for available models and provider endpoints.

---

# ZDR Filtering

Use:

```powershell
.\providers.ps1 -ZDR
```

This filters the output to endpoints considered Zero Data Retention.

The script attempts to determine ZDR status from endpoint/API information first. When explicit API information is unavailable, it can fall back to the configurable known-provider list.

---

## Minimum Context

For example, find ZDR endpoints with at least 1,000,000 tokens of context:

```powershell
.\providers.ps1 -ZDR -MinContext 1000000
```

Or without ZDR:

```powershell
.\providers.ps1 -MinContext 500000
```

---

# Provider Filtering

Filter by one provider:

```powershell
.\providers.ps1 -Providers "deepinfra"
```

Multiple providers:

```powershell
.\providers.ps1 -Providers "deepinfra","novita"
```

Provider matching accepts exact and partial matches.

Example:

```powershell
.\providers.ps1 -Providers "fireworks"
```

---

## Combine Provider and ZDR Filters

```powershell
.\providers.ps1 -ZDR -Providers "deepinfra","novita"
```

Only endpoints matching the requested providers and ZDR filter are returned.

---

# Coding Models

Use:

```powershell
.\providers.ps1 -OnlyCoding
```

Combine with ZDR and context filtering:

```powershell
.\providers.ps1 -ZDR -OnlyCoding -MinContext 500000
```

The coding filter checks model IDs and names for common coding-related families and keywords such as:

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

This is a heuristic filter and is not an official OpenRouter model classification.

---

# Model Search

Use `-Model` to search for part of a model ID or name.

Example:

```powershell
.\providers.ps1 -Model "deepseek"
```

Or:

```powershell
.\providers.ps1 -Model "qwen"
```

The search checks both the model ID and model name.

---

# Input Price Filter

Set the maximum input price per 1M tokens:

```powershell
.\providers.ps1 -MaxInput 0.20
```

Example:

```powershell
.\providers.ps1 -ZDR -MaxInput 0.20
```

---

# Output Price Filter

Set the maximum output price per 1M tokens:

```powershell
.\providers.ps1 -MaxOutput 0.30
```

Combine both:

```powershell
.\providers.ps1 -ZDR -MaxInput 0.20 -MaxOutput 0.30
```

Prices are expressed in:

```text
USD per 1 million tokens
```

---

# Discounts

The script can detect provider discounts when explicit discount information is available from the OpenRouter API.

Use:

```powershell
.\providers.ps1 -DiscountOnly
```

to return only endpoints with an explicitly detected discount.

---

## Minimum Discount

Use:

```powershell
.\providers.ps1 -DiscountOnly -MinDiscount 20
```

This returns endpoints with:

```text
Discount >= 20%
```

---

## ZDR + Discount

Combine both filters:

```powershell
.\providers.ps1 -ZDR -DiscountOnly
```

Or:

```powershell
.\providers.ps1 -ZDR -DiscountOnly -MinDiscount 20
```

With a large context requirement:

```powershell
.\providers.ps1 -ZDR -DiscountOnly -MinDiscount 20 -MinContext 1000000
```

---

# Discount Information

The output can include:

```text
Discount
Discounted
Discount_Source
```

Example:

```text
Discount  Discounted  Discount_Source
--------  ----------  ----------------
40.0%     YES         API: discount_to_user
0.0%      NO          Not reported by API
```

The script deliberately does **not** assume that a low price is a promotion.

A model being inexpensive does not automatically mean that it is discounted.

A discount is only considered confirmed when explicit discount information is available from the API.

---

# Base Pricing

When an explicit provider discount is available, the script can estimate the original pre-discount price.

Output fields include:

```text
Base_Input_M
Base_Output_M
Base_Total_M
```

For example, if the current input price is:

```text
$0.10 / 1M
```

and the reported discount is:

```text
50%
```

the estimated base price is:

```text
$0.20 / 1M
```

These base prices are calculated estimates and should be treated accordingly.

---

# Sorting

The `-SortBy` parameter supports:

```text
Total
Input
Output
Context
Discount
```

## Total price

```powershell
.\providers.ps1 -SortBy Total
```

This is the default.

## Input price

```powershell
.\providers.ps1 -SortBy Input
```

## Output price

```powershell
.\providers.ps1 -SortBy Output
```

## Context length

```powershell
.\providers.ps1 -SortBy Context
```

Context is sorted from largest to smallest.

## Discount

```powershell
.\providers.ps1 -SortBy Discount
```

Highest discounts are shown first.

---

# Result Limit

The default result limit is:

```text
30
```

Change it with:

```powershell
.\providers.ps1 -Limit 50
```

Example:

```powershell
.\providers.ps1 -ZDR -MinContext 1000000 -Limit 100
```

---

# CSV Export

Export results to CSV:

```powershell
.\providers.ps1 -ZDR -Csv ".\zdr-models.csv"
```

Discount example:

```powershell
.\providers.ps1 -DiscountOnly -Csv ".\discounted-models.csv"
```

Combined example:

```powershell
.\providers.ps1 -ZDR -DiscountOnly -MinDiscount 20 -Csv ".\zdr-discounted.csv"
```

The CSV contains the complete result objects, including:

```text
Model
Provider
Context
InputPer1M
OutputPer1M
TotalPer1M
BaseInputPer1M
BaseOutputPer1M
BaseTotalPer1M
DiscountPercent
Discounted
DiscountSource
ZDR
ZDRSource
Endpoint
```

---

# No Endpoint Mode

By default, the script queries individual provider endpoints to obtain provider-specific information.

For model-level pricing only:

```powershell
.\providers.ps1 -NoEndpoints
```

This is faster because it does not query every individual endpoint.

However, endpoint-specific features are unavailable in this mode.

The following filters cannot be reliably used with `-NoEndpoints`:

```text
-ZDR
-Providers
-DiscountOnly
-MinDiscount
```

---

# Recommended Examples

## Cheapest ZDR models with 1M+ context

```powershell
.\providers.ps1 `
    -ZDR `
    -MinContext 1000000 `
    -MaxInput 0.20 `
    -MaxOutput 0.30 `
    -SortBy Total
```

## Coding models with large context

```powershell
.\providers.ps1 `
    -OnlyCoding `
    -MinContext 1000000 `
    -SortBy Context
```

## ZDR coding models

```powershell
.\providers.ps1 `
    -ZDR `
    -OnlyCoding `
    -MinContext 500000 `
    -SortBy Total
```

## Discounted models

```powershell
.\providers.ps1 `
    -DiscountOnly `
    -SortBy Discount
```

## ZDR discounted models

```powershell
.\providers.ps1 `
    -ZDR `
    -DiscountOnly `
    -SortBy Discount
```

## ZDR discounted models with at least 20% discount

```powershell
.\providers.ps1 `
    -ZDR `
    -DiscountOnly `
    -MinDiscount 20 `
    -SortBy Discount
```

## Specific providers

```powershell
.\providers.ps1 `
    -Providers "deepinfra","novita","fireworks" `
    -SortBy Total
```

## Export ZDR + discounted models

```powershell
.\providers.ps1 `
    -ZDR `
    -DiscountOnly `
    -MinDiscount 20 `
    -Csv ".\zdr-discounted.csv"
```

---

# Understanding the Output

Example:

```text
Model                               Provider     Context     Input_M   Output_M   Total_M   Discount  Discounted  ZDR
-----                               --------     -------     -------   --------   -------   --------  ----------   ---
deepseek/deepseek-r1                DeepInfra    163,840     $0.1400   $0.5500    $0.6900   0.0%      NO           YES
qwen/qwen3-coder                    Novita       1,000,000   $0.1800   $0.8000    $0.9800   0.0%      NO           YES
```

---

## Context

The model's context window in tokens.

For example:

```text
1,000,000
```

means approximately one million tokens of context.

---

## Input_M

Current input price per 1 million tokens.

---

## Output_M

Current output price per 1 million tokens.

---

## Total_M

A simple comparison metric:

```text
Total_M = Input_M + Output_M
```

For example:

```text
Input  = $0.20 / 1M
Output = $0.50 / 1M

Total  = $0.70 / 1M
```

This is only a comparison metric and does not represent the actual cost of a specific workload.

---

## Base_Input_M / Base_Output_M / Base_Total_M

Estimated pre-discount pricing when an explicit provider discount is available.

A dash (`-`) means no base price could be calculated.

---

## Discount

The explicitly reported provider discount percentage.

For example:

```text
40.0%
```

means the endpoint reports a 40% user-facing discount.

---

## Discounted

Possible values:

```text
YES
NO
UNKNOWN
```

`YES` means an explicit discount was detected.

`NO` means no discount was reported.

`UNKNOWN` is used when endpoint-level pricing information is unavailable, such as `-NoEndpoints`.

---

## Discount_Source

Shows how discount information was determined.

Possible values include:

```text
API: discount_to_user
Not reported by API
Unrecognized API value
NoEndpoints
```

---

## ZDR

Possible values:

```text
YES
NO
UNKNOWN
```

---

## ZDR_Source

Shows how ZDR status was determined.

Possible values include:

```text
API
Provider list
Unknown
NoEndpoints
```

---

# How ZDR Detection Works

The script attempts to determine ZDR using endpoint information first.

It checks fields such as:

```text
zdr
zero_data_retention
zeroDataRetention
```

It also checks privacy/data-retention metadata when available.

If explicit endpoint information is unavailable, the script can fall back to the configurable provider list:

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

This list can be updated as provider policies change.

> **Important:** The provider list is a convenience fallback and should not be treated as a legal, contractual, or permanent privacy guarantee.

---

# How Discount Detection Works

The script checks for explicit discount metadata exposed by the provider endpoint.

The primary field currently checked is:

```text
discount_to_user
```

For example:

```text
discount_to_user = 0.20
```

is interpreted as:

```text
20%
```

The script does **not** infer a promotion merely because a model is inexpensive.

This distinction prevents the scanner from incorrectly labelling a naturally cheap model as a promotional model.

---

# API

The script communicates directly with the OpenRouter REST API:

```text
https://openrouter.ai/api/v1
```

The API key is passed using:

```http
Authorization: Bearer <API_KEY>
```

The script retrieves the model catalogue and then queries model-specific endpoint information.

---

# Performance

When endpoint scanning is enabled, the script may perform many API requests because each model can have multiple provider endpoints.

For example:

```text
Models
  ↓
Model endpoint lookup
  ↓
Provider endpoints
  ↓
Pricing / ZDR / discount information
```

For large model catalogues, this can take significantly longer than `-NoEndpoints`.

Progress is displayed during scanning:

```text
Processed 25 / 120...
Processed 50 / 120...
Processed 75 / 120...
```

---

# Error Handling

Failed API requests are reported as warnings:

```text
WARNING: Request failed: ...
```

A failed endpoint normally does not stop the entire scan.

The script continues with the remaining models and providers.

If the API key is missing, execution stops:

```text
OPENROUTER_API_KEY is not defined.
```

---

# Security

Never commit API keys to Git.

Recommended approach:

```powershell
$env:OPENROUTER_API_KEY = "sk-or-v1-..."
```

Do not place the key in:

* `providers.ps1`
* `README.md`
* committed `.env` files
* screenshots
* GitHub Issues
* GitHub Actions logs
* public documentation
* shell history that may be shared

Example `.gitignore`:

```gitignore
.env
.env.*
*.secret
secrets/
*.csv
*.log
```

If an API key is accidentally committed to a public repository, revoke it immediately and generate a replacement key.

---

# Project Structure

A simple repository layout:

```text
.
├── providers.ps1
├── README.md
├── LICENSE
├── .gitignore
└── imgs/
    ├── providers_example_1.png
    ├── providers_example_2.png
    └── providers_example_3.png
```

---

# Screenshots

## Example 1

![OpenRouter Provider Scanner](./imgs/providers_example_1.png)

## Example 2

![OpenRouter Provider Scanner](./imgs/providers_example_2.png)

## Example 3

![OpenRouter Provider Scanner](./imgs/providers_example_3.png)

---

# Limitations

## Provider policies can change

ZDR policies and provider configurations can change over time.

The local provider list is therefore only a fallback mechanism.

Always verify the current provider policy before processing sensitive information.

## API fields can change

The script relies on fields returned by the OpenRouter API.

Changes to the API response format may require script updates.

## Discount information may be unavailable

A result showing:

```text
Discount = 0.0%
Discounted = NO
```

does **not necessarily prove that no promotion exists**.

It means that the endpoint did not provide an explicit discount value that the script could detect.

## Pricing is simplified

`TotalPer1M` is calculated as:

```text
1M input + 1M output
```

This does not represent the actual cost of a production workload.

## Endpoint discovery can be slow

Scanning individual endpoints can require many API requests.

For a fast model-level scan, use:

```powershell
.\providers.ps1 -NoEndpoints
```

Keep in mind that endpoint-specific information will then be unavailable.

---

# Contributing

Contributions are welcome.

Useful contributions include:

* Updating the known ZDR provider list
* Improving provider detection
* Supporting new OpenRouter API fields
* Improving discount detection
* Improving filtering
* Adding output formats
* Improving performance
* Adding tests
* Improving documentation

When updating the ZDR provider list or discount logic, please provide a reliable source for the relevant policy or API behavior.

---

# Disclaimer

This project is an independent utility and is not affiliated with OpenRouter.

Pricing, provider availability, model availability, ZDR policies, and discounts may change.

The information returned by this script should be considered a snapshot of the data currently available through the OpenRouter API.

The ZDR classification provided by this script is not a legal, contractual, or privacy guarantee.

The discount information should not be treated as a guarantee of a permanent promotion.

Always verify current OpenRouter and provider policies before using sensitive, confidential, regulated, or personal data.

---

# License

Choose an appropriate open-source license for your project.

For example:

```text
MIT License
```

If using MIT, add a `LICENSE` file containing the standard MIT License text.

---

# OpenRouter

For current API, model, provider, pricing, and policy information:

[OpenRouter](https://openrouter.ai/)

---
