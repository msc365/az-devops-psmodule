function Invoke-AdoRestMethod {
    <#
    .SYNOPSIS
        Invokes a REST method against the Azure DevOps Services REST API.

    .DESCRIPTION
        This is a helper function that invokes a REST method against the Azure DevOps Services REST API.
        It handles authentication and error handling, retries transient failures and can follow
        continuation tokens to return the items of every page.

    .PARAMETER Uri
        The URI of the Azure DevOps Services REST API endpoint.

    .PARAMETER Version
        The API version to use.

    .PARAMETER QueryParameters
        The query parameters to include in the request.

    .PARAMETER Method
        The HTTP method to use (GET, POST, PATCH, DELETE).

    .PARAMETER Body
        The body of the request (for POST and PATCH methods).

    .PARAMETER ContentType
        The content type of the request. Default is 'application/json'.

    .PARAMETER AllPages
        Follow continuation tokens and return the items ('value') of every page. Azure DevOps returns the
        token either in the x-ms-continuationtoken response header (e.g. projects, teams, build definitions)
        or in the continuationToken body property (e.g. graph). Only valid for GET.

    .PARAMETER MaximumRetryCount
        Number of retries for transient failures: HTTP 429 and 503 for every method, and HTTP 500, 502
        and 504 for GET. Default is 3. Use 0 to disable retries.

    .PARAMETER RetryIntervalSec
        Base delay in seconds between retries when the response has no Retry-After header. The delay
        doubles on every attempt. Default is 5.

    .PARAMETER BodyAsArray
        Serialize the bound Body as a JSON array, including when it contains zero or one item.
        Supply the entire array to -Body; pipeline input is processed one record at a time.

    .OUTPUTS
        The response from the Azure DevOps Services REST API, or the page items when AllPages is used.
    #>
    [CmdletBinding()]
    param (
        [Parameter(Mandatory)]
        [string]$Uri,

        [Parameter(Mandatory)]
        [string]$Version,

        [Parameter()]
        [string]$QueryParameters,

        [Parameter(Mandatory)]
        [ValidateSet('GET', 'POST', 'PUT', 'PATCH', 'DELETE')]
        [string]$Method,

        [Parameter(ValueFromPipeline, ValueFromPipelineByPropertyName)]
        [PSCustomObject[]]$Body,

        [Parameter()]
        [switch]$BodyAsArray,

        [Parameter()]
        [ValidateSet('application/json', 'application/json-patch+json')]
        [string]$ContentType = 'application/json',

        [Parameter()]
        [switch]$AllPages,

        [Parameter()]
        [ValidateRange(0, 10)]
        [int]$MaximumRetryCount = 3,

        [Parameter()]
        [ValidateRange(1, 300)]
        [int]$RetryIntervalSec = 5
    )

    begin {
        Write-Verbose ("Command: $($MyInvocation.MyCommand.Name)")
        Write-Verbose ("Uri: $Uri")
        Write-Verbose ("Method: $Method")
        Write-Verbose ("Body: $(if($Body) {
            $Body | ConvertTo-Json -Depth 10
        } else {
            $null
        })")

        if ($AllPages -and $Method -ne 'GET') {
            throw 'The AllPages switch can only be used with the GET method.'
        }

        if ($script:header.Authorization -match 'Bearer') {
            $params = @{
                Uri         = 'https://app.vssps.visualstudio.com/_apis/profile/profiles/me?api-version=6.0'
                Method      = 'GET'
                Headers     = $script:header
                ContentType = 'application/json'
            }
            try {
                $profileData = Invoke-RestMethod @params

                if (!$profileData.id) {
                    throw
                }
            } catch {
                Write-Verbose 'Refreshing authentication header'
                $script:header = $null
            }
        }

        if (-not($script:header)) {
            try {
                New-AdoAuthHeader -ErrorAction Stop
            } catch {
                throw $_
            }
        }

        $params = @{
            Method      = $Method
            Headers     = $script:header
            ContentType = $ContentType
        }

        if ($QueryParameters) {
            $baseQuery = "$($QueryParameters)&api-version=$($Version)"
        } else {
            $baseQuery = "api-version=$($Version)"
        }

        $params.Uri = "$($Uri)?$($baseQuery)"

        Write-Verbose "Uri: $($params.Uri)"
        Write-Verbose "Method: $($params.Method)"
    }

    process {
        try {
            if ($Method -eq 'POST' -or $Method -eq 'PUT' -or ($Method -eq 'PATCH')) {
                Write-Verbose "Body: $($Body | ConvertTo-Json -Depth 10)"

                $params.Body = if ($BodyAsArray) {
                    ConvertTo-Json -InputObject @($Body) -Depth 10
                } else {
                    $Body | ConvertTo-Json -Depth 10
                }
            }

            $continuationToken = $null

            do {
                if ($continuationToken) {
                    $params.Uri = "$($Uri)?$($baseQuery)&continuationToken=$([uri]::EscapeDataString($continuationToken))"
                    Write-Verbose "Uri: $($params.Uri)"
                } else {
                    $params.Uri = "$($Uri)?$($baseQuery)"
                }

                $adoResponseHeaders = $null
                $attempt = 0

                while ($true) {
                    try {
                        if ($AllPages) {
                            $response = Invoke-RestMethod @params -ResponseHeadersVariable 'adoResponseHeaders'
                        } else {
                            $response = Invoke-RestMethod @params
                        }

                        break
                    } catch {
                        $statusCode = if ($_.Exception.Response) {
                            [int]$_.Exception.Response.StatusCode
                        } else {
                            0
                        }

                        $isTransient = $statusCode -in @(429, 503) -or ($Method -eq 'GET' -and $statusCode -in @(500, 502, 504))

                        if (-not $isTransient -or $attempt -ge $MaximumRetryCount) {
                            throw $_
                        }

                        $attempt++
                        $delay = $RetryIntervalSec * [Math]::Pow(2, $attempt - 1)
                        $retryAfter = $_.Exception.Response.Headers.RetryAfter

                        if ($retryAfter.Delta) {
                            $delay = $retryAfter.Delta.TotalSeconds
                        } elseif ($retryAfter.Date) {
                            $delay = ($retryAfter.Date - [DateTimeOffset]::UtcNow).TotalSeconds
                        }

                        $delay = [int][Math]::Max(1, [Math]::Ceiling($delay))
                        Write-Verbose "HTTP $statusCode received, retry $attempt of $MaximumRetryCount in $delay second(s)"
                        Start-Sleep -Seconds $delay
                    }
                }

                # Invoke-RestMethod returns the raw string when the JSON contains keys that only differ in casing.
                if ($response -is [string] -and $response -match '^\s*[\{\[]') {
                    $response = $response | ConvertFrom-Json -AsHashtable -Depth 100
                }

                if (-not $AllPages) {
                    $response
                    break
                }

                $hasValue = if ($response -is [System.Collections.IDictionary]) {
                    $response.Contains('value')
                } elseif ($response -is [PSCustomObject]) {
                    $null -ne $response.PSObject.Properties['value']
                } else {
                    $false
                }

                if ($hasValue) {
                    $response.value
                } else {
                    $response
                }

                $previousToken = $continuationToken
                $continuationToken = $null

                if ($adoResponseHeaders) {
                    foreach ($key in @($adoResponseHeaders.Keys)) {
                        if ($key -eq 'x-ms-continuationtoken') {
                            $continuationToken = @($adoResponseHeaders[$key])[0]
                        }
                    }
                }

                if (-not $continuationToken -and $response -isnot [array]) {
                    $continuationToken = $response.continuationToken | Select-Object -First 1
                }

                if ($continuationToken -and $continuationToken -eq $previousToken) {
                    Write-Warning "Received the same continuation token twice from $Uri, stopping."
                    $continuationToken = $null
                }
            } while ($continuationToken)
        } catch {
            throw $_
        }
    }

    end {
        Write-Verbose ("Exit: $($MyInvocation.MyCommand.Name)")
    }
}
