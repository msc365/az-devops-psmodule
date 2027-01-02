function Add-AdoMembership {
    <#
    .SYNOPSIS
        Add a membership relationship

    .DESCRIPTION
        This cmdlet creates a membership relationship between a subject (user or group) and a container (group) in Azure DevOps.

        The operation is idempotent: adding a subject that is already a member of the container succeeds and returns the existing membership.

        Use this cmdlet to add an existing Azure DevOps subject by its descriptor. To add an Entra ID group by its origin ID
        (materializing it in Azure DevOps when needed), use Add-AdoGroupMember instead.

    .PARAMETER CollectionUri
        Optional. The collection URI of the Azure DevOps collection/organization, e.g., https://vssps.dev.azure.com/my-org.

    .PARAMETER SubjectDescriptor
        Mandatory. A descriptor to the subject (user or group) that will become a member of the container.

    .PARAMETER ContainerDescriptor
        Mandatory. A descriptor to the container (group) that the subject will be added to.

    .PARAMETER Version
        Optional. The API version to use for the request. Default is '7.1-preview.1'.

    .OUTPUTS
        PSCustomObject

    .LINK
        - https://learn.microsoft.com/en-us/rest/api/azure/devops/graph/memberships/add

    .EXAMPLE
        $params = @{
            CollectionUri       = 'https://vssps.dev.azure.com/my-org'
            SubjectDescriptor   = 'aad.00000000-0000-0000-0000-000000000000'
            ContainerDescriptor = 'vssgp.00000000-0000-0000-0000-000000000001'
        }
        Add-AdoMembership @params

        Adds the specified user as member of the specified group.

    .EXAMPLE
        $params = @{
            CollectionUri       = 'https://vssps.dev.azure.com/my-org'
            ContainerDescriptor = 'vssgp.00000000-0000-0000-0000-000000000001'
        }
        @('aad.00000000-0000-0000-0000-000000000002', 'aadgp.00000000-0000-0000-0000-000000000003') | Add-AdoMembership @params

        Adds multiple subjects as members of the specified group demonstrating pipeline input.

    .EXAMPLE
        $params = @{
            CollectionUri     = 'https://vssps.dev.azure.com/my-org'
            SubjectDescriptor = 'vssgp.00000000-0000-0000-0000-000000000001'
            Direction         = 'down'
        }
        Get-AdoMembership @params | Add-AdoMembership -ContainerDescriptor 'vssgp.00000000-0000-0000-0000-000000000002' -WhatIf

        Shows which members of the source group would be added to the target group, without making any changes.
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Medium')]
    param (
        [Parameter(ValueFromPipelineByPropertyName)]
        [ValidateScript({ Confirm-CollectionUri -Uri $_ })]
        [string]$CollectionUri = $env:DefaultAdoCollectionUri,

        [Parameter(Mandatory, ValueFromPipelineByPropertyName, ValueFromPipeline)]
        [Alias('MemberDescriptor')]
        [ValidatePattern('^[a-zA-Z]+\.[a-zA-Z0-9+/=_-]+$')]
        [string[]]$SubjectDescriptor,

        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [ValidatePattern('^[a-zA-Z]+\.[a-zA-Z0-9+/=_-]+$')]
        [string]$ContainerDescriptor,

        [Parameter()]
        [Alias('ApiVersion')]
        [ValidateSet('7.1-preview.1', '7.2-preview.1')]
        [string]$Version = '7.1-preview.1'
    )

    begin {
        Write-Verbose ("Command: $($MyInvocation.MyCommand.Name)")
        Write-Debug ("CollectionUri: $CollectionUri")
        Write-Debug ("SubjectDescriptor: $($SubjectDescriptor -join ',')")
        Write-Debug ("ContainerDescriptor: $ContainerDescriptor")
        Write-Debug ("Version: $Version")

        Confirm-Default -Defaults ([ordered]@{
                'CollectionUri' = $CollectionUri
            })
    }

    process {
        try {
            if ($CollectionUri -notmatch 'vssps\.') {
                $CollectionUri = $CollectionUri -replace 'https://', 'https://vssps.'
            }

            foreach ($s_ in $SubjectDescriptor) {
                $params = @{
                    Uri     = "$CollectionUri/_apis/graph/memberships/$s_/$ContainerDescriptor"
                    Version = $Version
                    Method  = 'PUT'
                }

                if ($PSCmdlet.ShouldProcess($CollectionUri, "Add subject: $s_ to container: $ContainerDescriptor")) {
                    try {
                        $result = Invoke-AdoRestMethod @params

                        [PSCustomObject]@{
                            containerDescriptor = $result.containerDescriptor
                            memberDescriptor    = $result.memberDescriptor
                            collectionUri       = $CollectionUri
                        }

                    } catch {
                        if ($_.ErrorDetails.Message -match 'TF50258' -or
                            $_.ErrorDetails.Message -match 'FindGroupSidDoesNotExist') {
                            Write-Warning "There is no group with the descriptor '$ContainerDescriptor', skipping."
                        } elseif ($_.ErrorDetails.Message -match 'GraphSubjectNotFound') {
                            Write-Warning "There is no subject with the descriptor '$s_', skipping."
                        } else {
                            throw $_
                        }
                    }
                } else {
                    Write-Verbose "Calling Invoke-AdoRestMethod with $($params | ConvertTo-Json -Depth 10)"
                }
            }
        } catch {
            throw $_
        }
    }

    end {
        Write-Verbose ("Exit: $($MyInvocation.MyCommand.Name)")
    }
}
