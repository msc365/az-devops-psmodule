BeforeAll {
    # Import the module
    $modulePath = Join-Path -Path $PSScriptRoot -ChildPath '..\..\..'
    $moduleName = Join-Path -Path $modulePath -ChildPath 'Azure.DevOps.PSModule.psd1'

    # Remove module if already loaded
    Get-Module Azure.DevOps.PSModule | Remove-Module -Force

    # Import the module
    Import-Module $moduleName -Force -Verbose:$false
}

Describe 'Invoke-AdoRestMethod' -Tag 'Private' {
    Context 'Core Functionality Tests' {
        BeforeAll {
            $mockUri = 'https://dev.azure.com/myorg/_apis/projects'
            $mockVersion = '7.0'
            $mockProfileUri = 'https://app.vssps.visualstudio.com/_apis/profile/profiles/me?api-version=6.0'
        }

        BeforeEach {
            InModuleScope Azure.DevOps.PSModule {
                Mock Start-Sleep { }
                Mock New-AdoAuthHeader { }
                Mock Invoke-RestMethod { return @{ value = @() } }

                $script:header = @{ Authorization = 'Basic faketoken' }
            }
        }

        It 'Should invoke REST method with correct URI and version' {
            InModuleScope Azure.DevOps.PSModule {
                # Arrange
                $mockUri = 'https://dev.azure.com/myorg/_apis/projects'
                $mockVersion = '7.0'
                $expectedUri = "$mockUri`?api-version=$mockVersion"

                # Act
                Invoke-AdoRestMethod -Uri $mockUri -Version $mockVersion -Method GET

                # Assert
                Should -Invoke Invoke-RestMethod -Times 1 -ParameterFilter {
                    $Uri -eq $expectedUri
                }
            }
        }

        It 'Should use correct HTTP method' {
            InModuleScope Azure.DevOps.PSModule {
                # Arrange
                $mockUri = 'https://dev.azure.com/myorg/_apis/projects'
                $mockVersion = '7.0'

                # Act
                Invoke-AdoRestMethod -Uri $mockUri -Version $mockVersion -Method POST -Body @{}

                # Assert
                Should -Invoke Invoke-RestMethod -Times 1 -ParameterFilter {
                    $Method -eq 'POST'
                }
            }
        }

        It 'Should include query parameters in URI' {
            InModuleScope Azure.DevOps.PSModule {
                # Arrange
                $mockUri = 'https://dev.azure.com/myorg/_apis/projects'
                $mockVersion = '7.0'
                $queryParams = '$top=10&$skip=0'
                $expectedUri = "$mockUri`?$queryParams&api-version=$mockVersion"

                # Act
                Invoke-AdoRestMethod -Uri $mockUri -Version $mockVersion -Method GET -QueryParameters $queryParams

                # Assert
                Should -Invoke Invoke-RestMethod -Times 1 -ParameterFilter {
                    $Uri -eq $expectedUri
                }
            }
        }

        It 'Should use authentication header from script scope' {
            InModuleScope Azure.DevOps.PSModule {
                # Arrange
                $mockUri = 'https://dev.azure.com/myorg/_apis/projects'
                $mockVersion = '7.0'
                $script:header = @{ Authorization = 'Basic testtoken123' }

                # Act
                Invoke-AdoRestMethod -Uri $mockUri -Version $mockVersion -Method GET

                # Assert
                Should -Invoke Invoke-RestMethod -Times 1 -ParameterFilter {
                    $Headers.Authorization -eq 'Basic testtoken123'
                }
            }
        }

        It 'Should convert body to JSON for POST requests' {
            InModuleScope Azure.DevOps.PSModule {
                # Arrange
                $mockUri = 'https://dev.azure.com/myorg/_apis/projects'
                $mockVersion = '7.0'
                $mockBody = @{ name = 'TestProject'; description = 'Test Description' }

                # Act
                Invoke-AdoRestMethod -Uri $mockUri -Version $mockVersion -Method POST -Body $mockBody

                # Assert
                Should -Invoke Invoke-RestMethod -Times 1 -ParameterFilter {
                    $Body -ne $null -and $Body -like '*TestProject*'
                }
            }
        }

        It 'retains request-body output when verbose logging is enabled' {
            InModuleScope Azure.DevOps.PSModule {
                $verboseOutput = Invoke-AdoRestMethod -Uri 'https://dev.azure.com/org/_apis/test' -Version '7.1' `
                    -Method POST -Body @{ name = 'diagnostic-marker' } -Verbose 4>&1 |
                    Where-Object { $_ -is [System.Management.Automation.VerboseRecord] }
                ($verboseOutput | Out-String) | Should -Match 'diagnostic-marker'
            }
        }

        It 'serializes a single item as an array when requested' {
            InModuleScope Azure.DevOps.PSModule {
                $item = [PSCustomObject]@{ approvalId = 'id'; status = 'approved' }
                Invoke-AdoRestMethod -Uri 'https://dev.azure.com/org/project/_apis/pipelines/approvals' -Version '7.1' -Method PATCH -Body @($item) -BodyAsArray
                Should -Invoke Invoke-RestMethod -Times 1 -Exactly -ParameterFilter {
                    $decoded = ConvertFrom-Json -InputObject $Body -AsHashtable -NoEnumerate
                    $decoded -is [array] -and $decoded.Count -eq 1 -and $decoded[0].approvalId -eq 'id'
                }
            }
        }

        It 'serializes multiple items as a single JSON array' {
            InModuleScope Azure.DevOps.PSModule {
                $items = @([PSCustomObject]@{ id = 1 }, [PSCustomObject]@{ id = 2 })
                Invoke-AdoRestMethod -Uri 'https://dev.azure.com/org/project/_apis/pipelines/checks/queryconfigurations' -Version '7.1' -Method POST -Body $items -BodyAsArray
                Should -Invoke Invoke-RestMethod -Times 1 -Exactly -ParameterFilter {
                    $decoded = ConvertFrom-Json -InputObject $Body -AsHashtable -NoEnumerate
                    $decoded -is [array] -and $decoded.Count -eq 2 -and $decoded[1].id -eq 2
                }
            }
        }

        It 'serializes an empty array without turning it into null' {
            InModuleScope Azure.DevOps.PSModule {
                Invoke-AdoRestMethod -Uri 'https://dev.azure.com/org/project/_apis/checks' -Version '7.1' -Method POST -Body @() -BodyAsArray
                Should -Invoke Invoke-RestMethod -Times 1 -Exactly -ParameterFilter {
                    $decoded = ConvertFrom-Json -InputObject $Body -AsHashtable -NoEnumerate
                    $decoded -is [array] -and $decoded.Count -eq 0
                }
            }
        }

        It 'preserves single-object JSON for existing callers' {
            InModuleScope Azure.DevOps.PSModule {
                Invoke-AdoRestMethod -Uri 'https://dev.azure.com/org/project/_apis/checks' -Version '7.1' -Method POST -Body @{ id = 1 }
                Should -Invoke Invoke-RestMethod -Times 1 -Exactly -ParameterFilter {
                    $decoded = ConvertFrom-Json -InputObject $Body -AsHashtable -NoEnumerate
                    $decoded -is [System.Collections.IDictionary] -and $decoded.id -eq 1
                }
            }
        }
    }

    Context 'Authentication Header Management' {
        BeforeEach {
            InModuleScope Azure.DevOps.PSModule {
                Mock Start-Sleep { }
                Mock New-AdoAuthHeader {
                    $script:header = @{ Authorization = 'Basic newtoken' }
                }
                Mock Invoke-RestMethod { return @{ value = @() } }
            }
        }

        It 'Should create new auth header when header is null' {
            InModuleScope Azure.DevOps.PSModule {
                # Arrange
                $mockUri = 'https://dev.azure.com/myorg/_apis/projects'
                $mockVersion = '7.0'
                $script:header = $null

                # Act
                Invoke-AdoRestMethod -Uri $mockUri -Version $mockVersion -Method GET

                # Assert
                Should -Invoke New-AdoAuthHeader -Times 1
            }
        }

        It 'Should refresh Bearer token if profile check fails' {
            InModuleScope Azure.DevOps.PSModule {
                # Arrange
                $mockUri = 'https://dev.azure.com/myorg/_apis/projects'
                $mockVersion = '7.0'
                $mockProfileUri = 'https://app.vssps.visualstudio.com/_apis/profile/profiles/me?api-version=6.0'
                $script:header = @{ Authorization = 'Bearer expiredtoken' }
                Mock Invoke-RestMethod {
                    if ($Uri -eq $mockProfileUri) {
                        throw 'Token expired'
                    }
                    return @{ value = @() }
                }

                # Act
                Invoke-AdoRestMethod -Uri $mockUri -Version $mockVersion -Method GET

                # Assert
                Should -Invoke New-AdoAuthHeader -Times 1
            }
        }

        It 'Should validate Bearer token before making request' {
            InModuleScope Azure.DevOps.PSModule {
                # Arrange
                $mockUri = 'https://dev.azure.com/myorg/_apis/projects'
                $mockVersion = '7.0'
                $mockProfileUri = 'https://app.vssps.visualstudio.com/_apis/profile/profiles/me?api-version=6.0'
                $script:header = @{ Authorization = 'Bearer validtoken' }
                Mock Invoke-RestMethod {
                    param($Uri)
                    if ($Uri -eq $mockProfileUri) {
                        return @{ id = 'test-user-id' }
                    }
                    return @{ value = @() }
                }

                # Act
                Invoke-AdoRestMethod -Uri $mockUri -Version $mockVersion -Method GET

                # Assert
                Should -Invoke Invoke-RestMethod -Times 2
            }
        }
    }

    Context 'HTTP Method Handling' {
        BeforeEach {
            InModuleScope Azure.DevOps.PSModule {
                Mock Start-Sleep { }
                Mock New-AdoAuthHeader { }
                Mock Invoke-RestMethod { return @{ value = @() } }

                $script:header = @{ Authorization = 'Basic faketoken' }
            }
        }

        It 'Should handle GET requests without body' {
            InModuleScope Azure.DevOps.PSModule {
                # Arrange
                $mockUri = 'https://dev.azure.com/myorg/_apis/projects'
                $mockVersion = '7.0'

                # Act
                Invoke-AdoRestMethod -Uri $mockUri -Version $mockVersion -Method GET

                # Assert
                Should -Invoke Invoke-RestMethod -Times 1 -ParameterFilter {
                    $Method -eq 'GET' -and $null -eq $Body
                }
            }
        }

        It 'Should handle PATCH requests with body' {
            InModuleScope Azure.DevOps.PSModule {
                # Arrange
                $mockUri = 'https://dev.azure.com/myorg/_apis/projects'
                $mockVersion = '7.0'
                $mockBody = @{ name = 'Updated Name' }

                # Act
                Invoke-AdoRestMethod -Uri $mockUri -Version $mockVersion -Method PATCH -Body $mockBody

                # Assert
                Should -Invoke Invoke-RestMethod -Times 1 -ParameterFilter {
                    $Method -eq 'PATCH' -and $Body -ne $null
                }
            }
        }

        It 'Should handle DELETE requests' {
            InModuleScope Azure.DevOps.PSModule {
                # Arrange
                $mockUri = 'https://dev.azure.com/myorg/_apis/projects'
                $mockVersion = '7.0'

                # Act
                Invoke-AdoRestMethod -Uri $mockUri -Version $mockVersion -Method DELETE

                # Assert
                Should -Invoke Invoke-RestMethod -Times 1 -ParameterFilter {
                    $Method -eq 'DELETE'
                }
            }
        }

        It 'Should handle PUT requests with body' {
            InModuleScope Azure.DevOps.PSModule {
                # Arrange
                $mockUri = 'https://dev.azure.com/myorg/_apis/projects'
                $mockVersion = '7.0'
                $mockBody = @{ enabled = $true }

                # Act
                Invoke-AdoRestMethod -Uri $mockUri -Version $mockVersion -Method PUT -Body $mockBody

                # Assert
                Should -Invoke Invoke-RestMethod -Times 1 -ParameterFilter {
                    $Method -eq 'PUT' -and $Body -ne $null
                }
            }
        }
    }

    Context 'Content Type Handling' {
        BeforeEach {
            InModuleScope Azure.DevOps.PSModule {
                Mock Start-Sleep { }
                Mock New-AdoAuthHeader { }
                Mock Invoke-RestMethod { return @{ value = @() } }

                $script:header = @{ Authorization = 'Basic faketoken' }
            }
        }

        It 'Should use default content type application/json' {
            InModuleScope Azure.DevOps.PSModule {
                # Arrange
                $mockUri = 'https://dev.azure.com/myorg/_apis/projects'
                $mockVersion = '7.0'

                # Act
                Invoke-AdoRestMethod -Uri $mockUri -Version $mockVersion -Method GET

                # Assert
                Should -Invoke Invoke-RestMethod -Times 1 -ParameterFilter {
                    $ContentType -eq 'application/json'
                }
            }
        }

        It 'Should use application/json-patch+json when specified' {
            InModuleScope Azure.DevOps.PSModule {
                # Arrange
                $mockUri = 'https://dev.azure.com/myorg/_apis/projects'
                $mockVersion = '7.0'

                # Act
                Invoke-AdoRestMethod -Uri $mockUri -Version $mockVersion -Method PATCH -ContentType 'application/json-patch+json'

                # Assert
                Should -Invoke Invoke-RestMethod -Times 1 -ParameterFilter {
                    $ContentType -eq 'application/json-patch+json'
                }
            }
        }
    }

    Context 'Error Handling Tests' {
        BeforeEach {
            InModuleScope Azure.DevOps.PSModule {
                Mock Start-Sleep { }
                Mock New-AdoAuthHeader { }

                $script:header = @{ Authorization = 'Basic faketoken' }
            }
        }

        It 'Should propagate REST method errors' {
            InModuleScope Azure.DevOps.PSModule {
                # Arrange
                $mockUri = 'https://dev.azure.com/myorg/_apis/projects'
                $mockVersion = '7.0'
                Mock Invoke-RestMethod {
                    throw 'REST API error: 404 Not Found'
                }

                # Act & Assert
                { Invoke-AdoRestMethod -Uri $mockUri -Version $mockVersion -Method GET } | Should -Throw
            }
        }

        It 'Should handle authentication failure' {
            InModuleScope Azure.DevOps.PSModule {
                # Arrange
                $mockUri = 'https://dev.azure.com/myorg/_apis/projects'
                $mockVersion = '7.0'
                $script:header = $null
                Mock New-AdoAuthHeader {
                    throw 'Authentication failed'
                }

                # Act & Assert
                { Invoke-AdoRestMethod -Uri $mockUri -Version $mockVersion -Method GET } | Should -Throw
            }
        }
    }

    Context 'Retry and Paging' {
        BeforeEach {
            InModuleScope Azure.DevOps.PSModule {
                Mock Start-Sleep { }
                Mock New-AdoAuthHeader { }

                $script:header = @{ Authorization = 'Basic faketoken' }
            }
        }

        It 'returns the raw response and appends the api-version when AllPages is not used' {
            InModuleScope Azure.DevOps.PSModule {
                Mock Invoke-RestMethod { [PSCustomObject]@{ count = 1; value = @('a') } }

                $result = Invoke-AdoRestMethod -Uri 'https://dev.azure.com/contoso/_apis/projects' -Version '7.1' -QueryParameters '$top=5' -Method 'GET'

                $result.count | Should -Be 1
                Should -Invoke Invoke-RestMethod -Exactly 1 -Scope It -ParameterFilter {
                    $Uri -eq 'https://dev.azure.com/contoso/_apis/projects?$top=5&api-version=7.1' -and
                    $Headers.Authorization -eq 'Basic faketoken' -and
                    $null -eq $ResponseHeadersVariable
                }
            }
        }

        It 'follows the x-ms-continuationtoken response header and returns the items of every page' {
            InModuleScope Azure.DevOps.PSModule {
                Mock Invoke-RestMethod {
                    $token = if ($Uri -notmatch 'continuationToken=') { @('next+page=') } else { $null }

                    foreach ($scope in 1..15) {
                        try {
                            $null = Get-Variable -Name $ResponseHeadersVariable -Scope $scope -ErrorAction Stop
                            Set-Variable -Name $ResponseHeadersVariable -Scope $scope -Value @{ 'X-MS-ContinuationToken' = $token }
                            break
                        } catch {
                            continue
                        }
                    }

                    if ($Uri -notmatch 'continuationToken=') {
                        [PSCustomObject]@{ count = 2; value = @('a', 'b') }
                    } else {
                        [PSCustomObject]@{ count = 1; value = @('c') }
                    }
                }

                $result = @(Invoke-AdoRestMethod -Uri 'https://dev.azure.com/contoso/_apis/build/definitions' -Version '7.1' -Method 'GET' -AllPages)

                $result | Should -Be @('a', 'b', 'c')
                Should -Invoke Invoke-RestMethod -Exactly 2 -Scope It
                Should -Invoke Invoke-RestMethod -Exactly 1 -Scope It -ParameterFilter {
                    $Uri -eq 'https://dev.azure.com/contoso/_apis/build/definitions?api-version=7.1&continuationToken=next%2Bpage%3D'
                }
            }
        }

        It 'follows a continuationToken returned in the response body' {
            InModuleScope Azure.DevOps.PSModule {
                Mock Invoke-RestMethod {
                    if ($Uri -notmatch 'continuationToken=') {
                        [PSCustomObject]@{ value = @('a'); continuationToken = 'body-token' }
                    } else {
                        [PSCustomObject]@{ value = @('b') }
                    }
                }

                $result = @(Invoke-AdoRestMethod -Uri 'https://vssps.dev.azure.com/contoso/_apis/graph/groups' -Version '7.1-preview.1' -Method 'GET' -AllPages)

                $result | Should -Be @('a', 'b')
                Should -Invoke Invoke-RestMethod -Exactly 1 -Scope It -ParameterFilter { $Uri -like '*&continuationToken=body-token' }
            }
        }

        It 'returns a single object response as-is when it has no value property' {
            InModuleScope Azure.DevOps.PSModule {
                Mock Invoke-RestMethod { [PSCustomObject]@{ typeId = 'process-id'; name = 'Agile' } }

                $result = @(Invoke-AdoRestMethod -Uri 'https://dev.azure.com/contoso/_apis/work/processes/process-id' -Version '7.1' -Method 'GET' -AllPages)

                $result | Should -HaveCount 1
                $result[0].name | Should -Be 'Agile'
            }
        }

        It 'stops when the same continuation token is returned twice' {
            InModuleScope Azure.DevOps.PSModule {
                Mock Invoke-RestMethod { [PSCustomObject]@{ value = @('a'); continuationToken = 'same' } }
                Mock Write-Warning {}

                $result = @(Invoke-AdoRestMethod -Uri 'https://dev.azure.com/contoso/_apis/projects' -Version '7.1' -Method 'GET' -AllPages)

                $result | Should -HaveCount 2
                Should -Invoke Invoke-RestMethod -Exactly 2 -Scope It
                Should -Invoke Write-Warning -Exactly 1 -Scope It
            }
        }

        It 'retries a throttled request and honours the Retry-After header' {
            InModuleScope Azure.DevOps.PSModule {
                $script:attemptCount = 0

                Mock Invoke-RestMethod {
                    $script:attemptCount++

                    if ($script:attemptCount -eq 1) {
                        $response = [System.Net.Http.HttpResponseMessage]::new([System.Net.HttpStatusCode]::TooManyRequests)
                        $response.Headers.RetryAfter = [System.Net.Http.Headers.RetryConditionHeaderValue]::new([timespan]::FromSeconds(7))
                        throw [Microsoft.PowerShell.Commands.HttpResponseException]::new('Too many requests', $response)
                    }

                    [PSCustomObject]@{ id = 1 }
                }

                $result = Invoke-AdoRestMethod -Uri 'https://dev.azure.com/contoso/_apis/projects' -Version '7.1' -Method 'GET'

                $result.id | Should -Be 1
                Should -Invoke Invoke-RestMethod -Exactly 2 -Scope It
                Should -Invoke Start-Sleep -Exactly 1 -Scope It -ParameterFilter { $Seconds -eq 7 }
            }
        }

        It 'uses an exponential delay when no Retry-After header is returned' {
            InModuleScope Azure.DevOps.PSModule {
                Mock Invoke-RestMethod {
                    $response = [System.Net.Http.HttpResponseMessage]::new([System.Net.HttpStatusCode]::ServiceUnavailable)
                    throw [Microsoft.PowerShell.Commands.HttpResponseException]::new('Unavailable', $response)
                }

                { Invoke-AdoRestMethod -Uri 'https://dev.azure.com/contoso/_apis/projects' -Version '7.1' -Method 'GET' -MaximumRetryCount 2 -RetryIntervalSec 3 } | Should -Throw

                Should -Invoke Invoke-RestMethod -Exactly 3 -Scope It
                Should -Invoke Start-Sleep -Exactly 1 -Scope It -ParameterFilter { $Seconds -eq 3 }
                Should -Invoke Start-Sleep -Exactly 1 -Scope It -ParameterFilter { $Seconds -eq 6 }
            }
        }

        It 'does not retry a request that failed with <StatusCode> using <Method>' -ForEach @(
            @{ StatusCode = 404; Method = 'GET' }
            @{ StatusCode = 500; Method = 'POST' }
        ) {
            InModuleScope Azure.DevOps.PSModule -Parameters $_ {
                param($StatusCode, $Method)

                Mock Invoke-RestMethod {
                    $response = [System.Net.Http.HttpResponseMessage]::new([System.Net.HttpStatusCode]$StatusCode)
                    throw [Microsoft.PowerShell.Commands.HttpResponseException]::new('Failed', $response)
                }

                { Invoke-AdoRestMethod -Uri 'https://dev.azure.com/contoso/_apis/projects' -Version '7.1' -Method $Method -Body ([PSCustomObject]@{ name = 'x' }) } | Should -Throw

                Should -Invoke Invoke-RestMethod -Exactly 1 -Scope It
                Should -Invoke Start-Sleep -Exactly 0 -Scope It
            }
        }

        It 'converts a JSON response with keys that only differ in casing to a hashtable' {
            InModuleScope Azure.DevOps.PSModule {
                Mock Invoke-RestMethod { '{"id":1,"variables":{"Path":{"value":"a"},"path":{"value":"b"}}}' }

                $result = Invoke-AdoRestMethod -Uri 'https://dev.azure.com/contoso/p/_apis/build/definitions/1' -Version '7.1' -Method 'GET'

                $result | Should -BeOfType [System.Collections.IDictionary]
                $result.id | Should -Be 1
                $result.variables.Keys | Should -HaveCount 2
            }
        }

        It 'rejects AllPages for methods other than GET' {
            InModuleScope Azure.DevOps.PSModule {
                Mock Invoke-RestMethod {}

                { Invoke-AdoRestMethod -Uri 'https://dev.azure.com/contoso/_apis/projects' -Version '7.1' -Method 'POST' -AllPages } | Should -Throw '*GET*'
                Should -Invoke Invoke-RestMethod -Exactly 0 -Scope It
            }
        }
    }
}
