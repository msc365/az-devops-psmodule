BeforeAll {
    # Import the module
    $modulePath = Join-Path -Path $PSScriptRoot -ChildPath '..\..\..\..'
    $moduleName = Join-Path -Path $modulePath -ChildPath 'Azure.DevOps.PSModule\Azure.DevOps.PSModule.psd1'

    # Remove module if already loaded
    Get-Module Azure.DevOps.PSModule | Remove-Module -Force

    # Import the module
    Import-Module $moduleName -Force -Verbose:$false
}

Describe 'Remove-AdoMembership' {
    BeforeAll {
        $mockSubjectDescriptor = 'aad.00000000-0000-0000-0000-000000000001'
        $mockContainerDescriptor = 'vssgp.00000000-0000-0000-0000-000000000002'
        $mockCollectionUri = 'https://vssps.dev.azure.com/my-org'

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
            Mock -ModuleName Azure.DevOps.PSModule Invoke-AdoRestMethod { }
            Mock -ModuleName Azure.DevOps.PSModule Confirm-Default { }
        }

        It 'Should remove a membership with DELETE and the default API version' {
            # Act
            $result = Remove-AdoMembership -CollectionUri $mockCollectionUri -SubjectDescriptor $mockSubjectDescriptor -ContainerDescriptor $mockContainerDescriptor -Confirm:$false

            # Assert
            $result | Should -BeNullOrEmpty
            Should -Invoke Invoke-AdoRestMethod -ModuleName Azure.DevOps.PSModule -Times 1 -Exactly -ParameterFilter {
                $Uri -eq "$mockCollectionUri/_apis/graph/memberships/$mockSubjectDescriptor/$mockContainerDescriptor" -and
                $Method -eq 'DELETE' -and
                $Version -eq '7.1-preview.1'
            }
        }

        It 'Should not return output even when the API returns a response' {
            # Arrange
            Mock -ModuleName Azure.DevOps.PSModule Invoke-AdoRestMethod { [PSCustomObject]@{ status = 'ok' } }

            # Act
            $result = Remove-AdoMembership -CollectionUri $mockCollectionUri -SubjectDescriptor $mockSubjectDescriptor -ContainerDescriptor $mockContainerDescriptor -Confirm:$false

            # Assert
            $result | Should -BeNullOrEmpty
        }

        It 'Should use specified API version when provided' {
            # Act
            Remove-AdoMembership -CollectionUri $mockCollectionUri -SubjectDescriptor $mockSubjectDescriptor -ContainerDescriptor $mockContainerDescriptor -Version '7.2-preview.1' -Confirm:$false

            # Assert
            Should -Invoke Invoke-AdoRestMethod -ModuleName Azure.DevOps.PSModule -Times 1 -Exactly -ParameterFilter {
                $Version -eq '7.2-preview.1'
            }
        }

        It 'Should remove <Kind> subjects' -ForEach @(
            @{ Kind = 'AAD user'; Descriptor = 'aad.00000000-0000-0000-0000-000000000005' }
            @{ Kind = 'AAD group'; Descriptor = 'aadgp.00000000-0000-0000-0000-000000000006' }
            @{ Kind = 'VSS group'; Descriptor = 'vssgp.00000000-0000-0000-0000-000000000007' }
        ) {
            # Act
            Remove-AdoMembership -CollectionUri $mockCollectionUri -SubjectDescriptor $Descriptor -ContainerDescriptor $mockContainerDescriptor -Confirm:$false

            # Assert
            Should -Invoke Invoke-AdoRestMethod -ModuleName Azure.DevOps.PSModule -Times 1 -Exactly -ParameterFilter {
                $Uri -eq "$mockCollectionUri/_apis/graph/memberships/$Descriptor/$mockContainerDescriptor"
            }
        }

        It 'Should remove one membership per subject when an array is provided' {
            # Act
            Remove-AdoMembership -CollectionUri $mockCollectionUri -SubjectDescriptor @($mockSubjectDescriptor, 'aadgp.00000000-0000-0000-0000-000000000003') -ContainerDescriptor $mockContainerDescriptor -Confirm:$false

            # Assert
            Should -Invoke Invoke-AdoRestMethod -ModuleName Azure.DevOps.PSModule -Times 2 -Exactly
        }
    }

    Context 'Pipeline Support Tests' {
        BeforeEach {
            Mock -ModuleName Azure.DevOps.PSModule Invoke-AdoRestMethod { }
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
            $subjects | Remove-AdoMembership -CollectionUri $mockCollectionUri -ContainerDescriptor $mockContainerDescriptor -Confirm:$false

            # Assert
            Should -Invoke Invoke-AdoRestMethod -ModuleName Azure.DevOps.PSModule -Times 3 -Exactly
        }

        It 'Should accept Get-AdoMembership output from pipeline' {
            # Arrange
            $memberships = @(
                [PSCustomObject]@{ containerDescriptor = 'vssgp.00000000-0000-0000-0000-000000000008'; memberDescriptor = $mockSubjectDescriptor; collectionUri = $mockCollectionUri }
                [PSCustomObject]@{ containerDescriptor = 'vssgp.00000000-0000-0000-0000-000000000009'; memberDescriptor = $mockSubjectDescriptor; collectionUri = $mockCollectionUri }
            )

            # Act
            $memberships | Remove-AdoMembership -Confirm:$false

            # Assert
            Should -Invoke Invoke-AdoRestMethod -ModuleName Azure.DevOps.PSModule -Times 2 -Exactly
            Should -Invoke Invoke-AdoRestMethod -ModuleName Azure.DevOps.PSModule -Times 1 -Exactly -ParameterFilter {
                $Uri -eq "$mockCollectionUri/_apis/graph/memberships/$mockSubjectDescriptor/vssgp.00000000-0000-0000-0000-000000000009"
            }
        }
    }

    Context 'ShouldProcess Tests' {
        BeforeEach {
            Mock -ModuleName Azure.DevOps.PSModule Invoke-AdoRestMethod { }
            Mock -ModuleName Azure.DevOps.PSModule Confirm-Default { }
        }

        It 'Should not call the API when -WhatIf is specified' {
            # Act
            Remove-AdoMembership -CollectionUri $mockCollectionUri -SubjectDescriptor $mockSubjectDescriptor -ContainerDescriptor $mockContainerDescriptor -WhatIf

            # Assert
            Should -Invoke Invoke-AdoRestMethod -ModuleName Azure.DevOps.PSModule -Times 0 -Exactly
        }

        It 'Should have a high confirm impact' {
            # Act
            $cmdletBinding = (Get-Command Remove-AdoMembership).ScriptBlock.Attributes |
                Where-Object { $_ -is [System.Management.Automation.CmdletBindingAttribute] }

            # Assert
            $cmdletBinding.SupportsShouldProcess | Should -BeTrue
            $cmdletBinding.ConfirmImpact | Should -Be 'High'
        }
    }

    Context 'Parameter Validation Tests' {
        BeforeEach {
            Mock -ModuleName Azure.DevOps.PSModule Invoke-AdoRestMethod { }
            Mock -ModuleName Azure.DevOps.PSModule Confirm-Default { }
        }

        It 'Should reject an invalid SubjectDescriptor' {
            { Remove-AdoMembership -CollectionUri $mockCollectionUri -SubjectDescriptor 'not a descriptor' -ContainerDescriptor $mockContainerDescriptor -Confirm:$false } |
                Should -Throw -ErrorId 'ParameterArgumentValidationError,Remove-AdoMembership'
        }

        It 'Should reject an invalid ContainerDescriptor' {
            { Remove-AdoMembership -CollectionUri $mockCollectionUri -SubjectDescriptor $mockSubjectDescriptor -ContainerDescriptor 'invalid-descriptor' -Confirm:$false } |
                Should -Throw -ErrorId 'ParameterArgumentValidationError,Remove-AdoMembership'
        }

        It 'Should reject an unsupported API version' {
            { Remove-AdoMembership -CollectionUri $mockCollectionUri -SubjectDescriptor $mockSubjectDescriptor -ContainerDescriptor $mockContainerDescriptor -Version '7.0' -Confirm:$false } |
                Should -Throw -ErrorId 'ParameterArgumentValidationError,Remove-AdoMembership'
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

            # Act & Assert
            { Remove-AdoMembership -CollectionUri $mockCollectionUri -SubjectDescriptor $mockSubjectDescriptor -ContainerDescriptor $mockContainerDescriptor -Confirm:$false } | Should -Not -Throw
            Should -Invoke Write-Warning -ModuleName Azure.DevOps.PSModule -Times 1 -Exactly -ParameterFilter {
                $Message -match 'no group' -and $Message -match [regex]::Escape($mockContainerDescriptor)
            }
        }

        It 'Should warn and continue with the next subject when a membership does not exist' {
            # Arrange
            $errorRecord = New-MockError -Message 'GraphMembershipNotFoundException: The membership could not be found'
            Mock -ModuleName Azure.DevOps.PSModule Invoke-AdoRestMethod { throw $errorRecord } -ParameterFilter { $Uri -match '000000000001/' }
            Mock -ModuleName Azure.DevOps.PSModule Invoke-AdoRestMethod { } -ParameterFilter { $Uri -notmatch '000000000001/' }

            # Act
            Remove-AdoMembership -CollectionUri $mockCollectionUri -SubjectDescriptor @($mockSubjectDescriptor, 'aad.00000000-0000-0000-0000-000000000004') -ContainerDescriptor $mockContainerDescriptor -Confirm:$false

            # Assert
            Should -Invoke Invoke-AdoRestMethod -ModuleName Azure.DevOps.PSModule -Times 2 -Exactly
            Should -Invoke Write-Warning -ModuleName Azure.DevOps.PSModule -Times 1 -Exactly -ParameterFilter {
                $Message -match 'does not exist' -and $Message -match [regex]::Escape($mockSubjectDescriptor)
            }
        }

        It 'Should propagate unexpected errors' {
            # Arrange
            $errorRecord = New-MockError -Message 'VS403000: Access denied'
            Mock -ModuleName Azure.DevOps.PSModule Invoke-AdoRestMethod { throw $errorRecord }

            # Act & Assert
            { Remove-AdoMembership -CollectionUri $mockCollectionUri -SubjectDescriptor $mockSubjectDescriptor -ContainerDescriptor $mockContainerDescriptor -Confirm:$false } |
                Should -Throw '*Access denied*'
        }
    }

    Context 'CollectionUri Handling Tests' {
        BeforeEach {
            Mock -ModuleName Azure.DevOps.PSModule Invoke-AdoRestMethod { }
            Mock -ModuleName Azure.DevOps.PSModule Confirm-Default { }
        }

        It 'Should use environment default CollectionUri and rewrite it to vssps' {
            # Arrange
            $env:DefaultAdoCollectionUri = 'https://dev.azure.com/default-org'

            # Act
            Remove-AdoMembership -SubjectDescriptor $mockSubjectDescriptor -ContainerDescriptor $mockContainerDescriptor -Confirm:$false

            # Assert
            Should -Invoke Invoke-AdoRestMethod -ModuleName Azure.DevOps.PSModule -Times 1 -Exactly -ParameterFilter {
                $Uri -like 'https://vssps.dev.azure.com/default-org/_apis/graph/memberships/*'
            }
        }

        It 'Should rewrite a piped non-vssps CollectionUri to vssps' {
            # Arrange
            $membership = [PSCustomObject]@{ memberDescriptor = $mockSubjectDescriptor; containerDescriptor = $mockContainerDescriptor; collectionUri = 'https://dev.azure.com/piped-org' }

            # Act
            $membership | Remove-AdoMembership -Confirm:$false

            # Assert
            Should -Invoke Invoke-AdoRestMethod -ModuleName Azure.DevOps.PSModule -Times 1 -Exactly -ParameterFilter {
                $Uri -like 'https://vssps.dev.azure.com/piped-org/_apis/graph/memberships/*'
            }
        }

        It 'Should not rewrite a vssps CollectionUri' {
            # Act
            Remove-AdoMembership -CollectionUri $mockCollectionUri -SubjectDescriptor $mockSubjectDescriptor -ContainerDescriptor $mockContainerDescriptor -Confirm:$false

            # Assert
            Should -Invoke Invoke-AdoRestMethod -ModuleName Azure.DevOps.PSModule -Times 1 -Exactly -ParameterFilter {
                $Uri -like "$mockCollectionUri/_apis/*"
            }
        }
    }
}
