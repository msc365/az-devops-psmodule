BeforeAll {
    # Import the module
    $modulePath = Join-Path -Path $PSScriptRoot -ChildPath '..\..\..\..'
    $moduleName = Join-Path -Path $modulePath -ChildPath 'Azure.DevOps.PSModule\Azure.DevOps.PSModule.psd1'

    # Remove module if already loaded
    Get-Module Azure.DevOps.PSModule | Remove-Module -Force

    # Import the module
    Import-Module $moduleName -Force -Verbose:$false
}

Describe 'Add-AdoMembership' {
    BeforeAll {
        # Sample response data for mocking
        $mockSubjectDescriptor = 'aad.00000000-0000-0000-0000-000000000001'
        $mockContainerDescriptor = 'vssgp.00000000-0000-0000-0000-000000000002'
        $mockCollectionUri = 'https://vssps.dev.azure.com/my-org'

        $mockMembershipResponse = {
            [PSCustomObject]@{
                containerDescriptor = ($Uri -split '/')[-1]
                memberDescriptor    = ($Uri -split '/')[-2]
                _links              = [PSCustomObject]@{}
            }
        }

        function New-MockError {
            param ([string]$Message)
            $errorRecord = [System.Management.Automation.ErrorRecord]::new(
                [System.Exception]::new($Message),
                'MockError',
                [System.Management.Automation.ErrorCategory]::InvalidOperation,
                $null
            )
            $errorRecord.ErrorDetails = [System.Management.Automation.ErrorDetails]::new("{`"message`":`"$Message`"}")
            $errorRecord
        }
    }

    Context 'Core Functionality Tests' {
        BeforeEach {
            Mock -ModuleName Azure.DevOps.PSModule Invoke-AdoRestMethod $mockMembershipResponse
            Mock -ModuleName Azure.DevOps.PSModule Confirm-Default { }
        }

        It 'Should add a membership and return the expected properties' {
            # Act
            $result = Add-AdoMembership -CollectionUri $mockCollectionUri -SubjectDescriptor $mockSubjectDescriptor -ContainerDescriptor $mockContainerDescriptor -Confirm:$false

            # Assert
            $result.PSObject.Properties.Name | Should -Be @('containerDescriptor', 'memberDescriptor', 'collectionUri')
            $result.containerDescriptor | Should -Be $mockContainerDescriptor
            $result.memberDescriptor | Should -Be $mockSubjectDescriptor
            $result.collectionUri | Should -Be $mockCollectionUri
        }

        It 'Should call the memberships API with PUT and the default API version' {
            # Act
            Add-AdoMembership -CollectionUri $mockCollectionUri -SubjectDescriptor $mockSubjectDescriptor -ContainerDescriptor $mockContainerDescriptor -Confirm:$false

            # Assert
            Should -Invoke Invoke-AdoRestMethod -ModuleName Azure.DevOps.PSModule -Times 1 -Exactly -ParameterFilter {
                $Uri -eq "$mockCollectionUri/_apis/graph/memberships/$mockSubjectDescriptor/$mockContainerDescriptor" -and
                $Method -eq 'PUT' -and
                $Version -eq '7.1-preview.1'
            }
        }

        It 'Should use specified API version when provided' {
            # Act
            Add-AdoMembership -CollectionUri $mockCollectionUri -SubjectDescriptor $mockSubjectDescriptor -ContainerDescriptor $mockContainerDescriptor -Version '7.2-preview.1' -Confirm:$false

            # Assert
            Should -Invoke Invoke-AdoRestMethod -ModuleName Azure.DevOps.PSModule -Times 1 -Exactly -ParameterFilter {
                $Version -eq '7.2-preview.1'
            }
        }

        It 'Should add one membership per subject when an array is provided' {
            # Arrange
            $subjects = @('aad.00000000-0000-0000-0000-000000000001', 'aadgp.00000000-0000-0000-0000-000000000003')

            # Act
            $result = Add-AdoMembership -CollectionUri $mockCollectionUri -SubjectDescriptor $subjects -ContainerDescriptor $mockContainerDescriptor -Confirm:$false

            # Assert
            $result | Should -HaveCount 2
            $result.memberDescriptor | Should -Be $subjects
        }

        It 'Should succeed when the membership already exists (idempotent)' {
            # Act
            $first = Add-AdoMembership -CollectionUri $mockCollectionUri -SubjectDescriptor $mockSubjectDescriptor -ContainerDescriptor $mockContainerDescriptor -Confirm:$false
            $second = Add-AdoMembership -CollectionUri $mockCollectionUri -SubjectDescriptor $mockSubjectDescriptor -ContainerDescriptor $mockContainerDescriptor -Confirm:$false

            # Assert
            $second.memberDescriptor | Should -Be $first.memberDescriptor
            $second.containerDescriptor | Should -Be $first.containerDescriptor
        }
    }

    Context 'Pipeline Support Tests' {
        BeforeEach {
            Mock -ModuleName Azure.DevOps.PSModule Invoke-AdoRestMethod $mockMembershipResponse
            Mock -ModuleName Azure.DevOps.PSModule Confirm-Default { }
        }

        It 'Should accept SubjectDescriptor from pipeline' {
            # Arrange
            $subjects = @(
                'aad.00000000-0000-0000-0000-000000000001',
                'aad.00000000-0000-0000-0000-000000000002',
                'aadgp.00000000-0000-0000-0000-000000000003'
            )

            # Act
            $result = $subjects | Add-AdoMembership -CollectionUri $mockCollectionUri -ContainerDescriptor $mockContainerDescriptor -Confirm:$false

            # Assert
            $result | Should -HaveCount 3
            Should -Invoke Invoke-AdoRestMethod -ModuleName Azure.DevOps.PSModule -Times 3 -Exactly
        }

        It 'Should accept Get-AdoMembership output (memberDescriptor) from pipeline' {
            # Arrange
            $memberships = @(
                [PSCustomObject]@{ containerDescriptor = 'vssgp.00000000-0000-0000-0000-000000000009'; memberDescriptor = 'aad.00000000-0000-0000-0000-000000000001'; collectionUri = $mockCollectionUri }
                [PSCustomObject]@{ containerDescriptor = 'vssgp.00000000-0000-0000-0000-000000000009'; memberDescriptor = 'aad.00000000-0000-0000-0000-000000000002'; collectionUri = $mockCollectionUri }
            )

            # Act
            $result = $memberships | Add-AdoMembership -ContainerDescriptor $mockContainerDescriptor -Confirm:$false

            # Assert
            $result | Should -HaveCount 2
            $result.containerDescriptor | Should -Be @($mockContainerDescriptor, $mockContainerDescriptor)
            Should -Invoke Invoke-AdoRestMethod -ModuleName Azure.DevOps.PSModule -Times 1 -Exactly -ParameterFilter {
                $Uri -eq "$mockCollectionUri/_apis/graph/memberships/aad.00000000-0000-0000-0000-000000000002/$mockContainerDescriptor"
            }
        }
    }

    Context 'ShouldProcess Tests' {
        BeforeEach {
            Mock -ModuleName Azure.DevOps.PSModule Invoke-AdoRestMethod $mockMembershipResponse
            Mock -ModuleName Azure.DevOps.PSModule Confirm-Default { }
        }

        It 'Should not call the API when -WhatIf is specified' {
            # Act
            $result = Add-AdoMembership -CollectionUri $mockCollectionUri -SubjectDescriptor $mockSubjectDescriptor -ContainerDescriptor $mockContainerDescriptor -WhatIf

            # Assert
            $result | Should -BeNullOrEmpty
            Should -Invoke Invoke-AdoRestMethod -ModuleName Azure.DevOps.PSModule -Times 0 -Exactly
        }

        It 'Should have a medium confirm impact' {
            # Act
            $cmdletBinding = (Get-Command Add-AdoMembership).ScriptBlock.Attributes |
                Where-Object { $_ -is [System.Management.Automation.CmdletBindingAttribute] }

            # Assert
            $cmdletBinding.SupportsShouldProcess | Should -BeTrue
            $cmdletBinding.ConfirmImpact | Should -Be 'Medium'
        }
    }

    Context 'Parameter Validation Tests' {
        BeforeEach {
            Mock -ModuleName Azure.DevOps.PSModule Invoke-AdoRestMethod $mockMembershipResponse
            Mock -ModuleName Azure.DevOps.PSModule Confirm-Default { }
        }

        It 'Should reject an invalid SubjectDescriptor' {
            { Add-AdoMembership -CollectionUri $mockCollectionUri -SubjectDescriptor 'not a descriptor' -ContainerDescriptor $mockContainerDescriptor -Confirm:$false } |
                Should -Throw -ErrorId 'ParameterArgumentValidationError,Add-AdoMembership'
        }

        It 'Should reject an invalid ContainerDescriptor' {
            { Add-AdoMembership -CollectionUri $mockCollectionUri -SubjectDescriptor $mockSubjectDescriptor -ContainerDescriptor 'invalid-descriptor' -Confirm:$false } |
                Should -Throw -ErrorId 'ParameterArgumentValidationError,Add-AdoMembership'
        }

        It 'Should reject an unsupported API version' {
            { Add-AdoMembership -CollectionUri $mockCollectionUri -SubjectDescriptor $mockSubjectDescriptor -ContainerDescriptor $mockContainerDescriptor -Version '7.0' -Confirm:$false } |
                Should -Throw -ErrorId 'ParameterArgumentValidationError,Add-AdoMembership'
        }
    }

    Context 'Error Handling Tests' {
        BeforeEach {
            Mock -ModuleName Azure.DevOps.PSModule Confirm-Default { }
            Mock -ModuleName Azure.DevOps.PSModule Write-Warning { }
        }

        It 'Should warn and continue when the container does not exist (<Code>)' -ForEach @(
            @{ Code = 'TF50258' }
            @{ Code = 'FindGroupSidDoesNotExist' }
        ) {
            # Arrange
            $errorRecord = New-MockError -Message "${Code}: There is no group with the security identifier"
            Mock -ModuleName Azure.DevOps.PSModule Invoke-AdoRestMethod { throw $errorRecord }

            # Act
            $result = Add-AdoMembership -CollectionUri $mockCollectionUri -SubjectDescriptor $mockSubjectDescriptor -ContainerDescriptor $mockContainerDescriptor -Confirm:$false

            # Assert
            $result | Should -BeNullOrEmpty
            Should -Invoke Write-Warning -ModuleName Azure.DevOps.PSModule -Times 1 -Exactly -ParameterFilter {
                $Message -match [regex]::Escape($mockContainerDescriptor)
            }
        }

        It 'Should warn and continue with the next subject when a subject does not exist' {
            # Arrange
            $errorRecord = New-MockError -Message 'GraphSubjectNotFoundException: The subject could not be found'
            Mock -ModuleName Azure.DevOps.PSModule Invoke-AdoRestMethod { throw $errorRecord } -ParameterFilter { $Uri -match '000000000001' }
            Mock -ModuleName Azure.DevOps.PSModule Invoke-AdoRestMethod $mockMembershipResponse -ParameterFilter { $Uri -notmatch '000000000001' }

            # Act
            $result = Add-AdoMembership -CollectionUri $mockCollectionUri -SubjectDescriptor @($mockSubjectDescriptor, 'aad.00000000-0000-0000-0000-000000000004') -ContainerDescriptor $mockContainerDescriptor -Confirm:$false

            # Assert
            $result | Should -HaveCount 1
            $result.memberDescriptor | Should -Be 'aad.00000000-0000-0000-0000-000000000004'
            Should -Invoke Write-Warning -ModuleName Azure.DevOps.PSModule -Times 1 -Exactly -ParameterFilter {
                $Message -match [regex]::Escape($mockSubjectDescriptor)
            }
        }

        It 'Should propagate unexpected errors' {
            # Arrange
            $errorRecord = New-MockError -Message 'Internal server error'
            Mock -ModuleName Azure.DevOps.PSModule Invoke-AdoRestMethod { throw $errorRecord }

            # Act & Assert
            { Add-AdoMembership -CollectionUri $mockCollectionUri -SubjectDescriptor $mockSubjectDescriptor -ContainerDescriptor $mockContainerDescriptor -Confirm:$false } |
                Should -Throw '*Internal server error*'
        }
    }

    Context 'CollectionUri Handling Tests' {
        BeforeEach {
            Mock -ModuleName Azure.DevOps.PSModule Invoke-AdoRestMethod $mockMembershipResponse
            Mock -ModuleName Azure.DevOps.PSModule Confirm-Default { }
        }

        It 'Should use environment default CollectionUri and rewrite it to vssps' {
            # Arrange
            $env:DefaultAdoCollectionUri = 'https://dev.azure.com/default-org'

            # Act
            $result = Add-AdoMembership -SubjectDescriptor $mockSubjectDescriptor -ContainerDescriptor $mockContainerDescriptor -Confirm:$false

            # Assert
            $result.collectionUri | Should -Be 'https://vssps.dev.azure.com/default-org'
            Should -Invoke Invoke-AdoRestMethod -ModuleName Azure.DevOps.PSModule -Times 1 -Exactly -ParameterFilter {
                $Uri -like 'https://vssps.dev.azure.com/default-org/_apis/graph/memberships/*'
            }
        }

        It 'Should rewrite a piped non-vssps CollectionUri to vssps' {
            # Arrange
            $membership = [PSCustomObject]@{ memberDescriptor = $mockSubjectDescriptor; collectionUri = 'https://dev.azure.com/piped-org' }

            # Act
            $result = $membership | Add-AdoMembership -ContainerDescriptor $mockContainerDescriptor -Confirm:$false

            # Assert
            $result.collectionUri | Should -Be 'https://vssps.dev.azure.com/piped-org'
            Should -Invoke Invoke-AdoRestMethod -ModuleName Azure.DevOps.PSModule -Times 1 -Exactly -ParameterFilter {
                $Uri -like 'https://vssps.dev.azure.com/piped-org/_apis/graph/memberships/*'
            }
        }

        It 'Should not rewrite a vssps CollectionUri' {
            # Act
            Add-AdoMembership -CollectionUri $mockCollectionUri -SubjectDescriptor $mockSubjectDescriptor -ContainerDescriptor $mockContainerDescriptor -Confirm:$false

            # Assert
            Should -Invoke Invoke-AdoRestMethod -ModuleName Azure.DevOps.PSModule -Times 1 -Exactly -ParameterFilter {
                $Uri -like "$mockCollectionUri/_apis/*"
            }
        }
    }
}
