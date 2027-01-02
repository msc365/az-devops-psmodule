function Remove-AdoMembership {
    <#
    .SYNOPSIS
        Remove a membership relationship

    .DESCRIPTION
        This cmdlet removes the membership relationship between a subject (user or group) and a container (group) in Azure DevOps.

        Removing a membership that does not exist writes a warning and continues with the next subject.

    .PARAMETER CollectionUri
        Optional. The collection URI of the Azure DevOps collection/organization, e.g., https://vssps.dev.azure.com/my-org.

    .PARAMETER SubjectDescriptor
        Mandatory. A descriptor to the subject (user or group) that will be removed from the container.

    .PARAMETER ContainerDescriptor
        Mandatory. A descriptor to the container (group) that the subject will be removed from.

    .PARAMETER Version
        Optional. The API version to use for the request. Default is '7.1-preview.1'.

    .LINK
        - https://learn.microsoft.com/en-us/rest/api/azure/devops/graph/memberships/remove-membership

    .EXAMPLE
        $params = @{
            CollectionUri       = 'https://vssps.dev.azure.com/my-org'
            SubjectDescriptor   = 'aad.00000000-0000-0000-0000-000000000000'
            ContainerDescriptor = 'vssgp.00000000-0000-0000-0000-000000000001'
        }
        Remove-AdoMembership @params

        Removes the specified user from the specified group after confirmation.

    .EXAMPLE
        $params = @{
            CollectionUri       = 'https://vssps.dev.azure.com/my-org'
            ContainerDescriptor = 'vssgp.00000000-0000-0000-0000-000000000001'
        }
        @('aad.00000000-0000-0000-0000-000000000002', 'aadgp.00000000-0000-0000-0000-000000000003') | Remove-AdoMembership @params -Confirm:$false

        Removes multiple subjects from the specified group without confirmation, demonstrating pipeline input.

    .EXAMPLE
        $params = @{
            CollectionUri     = 'https://vssps.dev.azure.com/my-org'
            SubjectDescriptor = 'aad.00000000-0000-0000-0000-000000000000'
            Direction         = 'up'
        }
        Get-AdoMembership @params | Remove-AdoMembership -WhatIf

        Shows all group memberships of the user that would be removed, without making any changes.
        The memberDescriptor and containerDescriptor properties of the Get-AdoMembership output bind to the parameters.
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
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
                    Method  = 'DELETE'
                }

                if ($PSCmdlet.ShouldProcess($CollectionUri, "Remove subject: $s_ from container: $ContainerDescriptor")) {
                    try {
                        Invoke-AdoRestMethod @params | Out-Null
                    } catch {
                        if ($_.ErrorDetails.Message -match 'TF50258' -or
                            $_.ErrorDetails.Message -match 'FindGroupSidDoesNotExist') {
                            Write-Warning "There is no group with the descriptor '$ContainerDescriptor', skipping."
                        } elseif ($_.ErrorDetails.Message -match 'NotFoundException') {
                            Write-Warning "Membership of subject '$s_' in container '$ContainerDescriptor' does not exist, skipping."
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
