<!--
document type: cmdlet
external help file: Azure.DevOps.PSModule-Help.xml
HelpUri: ''
Locale: en-US
Module Name: Azure.DevOps.PSModule
ms.date: 01/02/2027
PlatyPS schema version: 2024-05-01
title: Add-AdoMembership
-->

<!-- markdownlint-disable MD024 -->
<!-- cSpell: ignore dontshow -->

# Add-AdoMembership

## SYNOPSIS

Add a membership relationship

## SYNTAX

### __AllParameterSets

```powershell
Add-AdoMembership [[-CollectionUri] <string>] [-SubjectDescriptor] <string[]>
 [-ContainerDescriptor] <string> [[-Version] <string>] [-WhatIf] [-Confirm] [<CommonParameters>]
```

## ALIASES

This cmdlet has the following aliases,
- N/A

## DESCRIPTION

This cmdlet creates a membership relationship between a subject (user or group) and a container (group) in Azure DevOps.

The operation is idempotent: adding a subject that is already a member of the container succeeds and returns the existing membership.

Use this cmdlet to add an existing Azure DevOps subject by its descriptor. To add an Entra ID group by its origin ID (materializing it in Azure DevOps when needed), use `Add-AdoGroupMember` instead.

## EXAMPLES

### EXAMPLE 1

```powershell
$params = @{
    CollectionUri       = 'https://vssps.dev.azure.com/my-org'
    SubjectDescriptor   = 'aad.00000000-0000-0000-0000-000000000000'
    ContainerDescriptor = 'vssgp.00000000-0000-0000-0000-000000000001'
}
Add-AdoMembership @params
```

Adds the specified user as member of the specified group.

### EXAMPLE 2

```powershell
$params = @{
    CollectionUri       = 'https://vssps.dev.azure.com/my-org'
    ContainerDescriptor = 'vssgp.00000000-0000-0000-0000-000000000001'
}
@('aad.00000000-0000-0000-0000-000000000002', 'aadgp.00000000-0000-0000-0000-000000000003') | Add-AdoMembership @params
```

Adds multiple subjects as members of the specified group demonstrating pipeline input.

### EXAMPLE 3

```powershell
$params = @{
    CollectionUri     = 'https://vssps.dev.azure.com/my-org'
    SubjectDescriptor = 'vssgp.00000000-0000-0000-0000-000000000001'
    Direction         = 'down'
}
Get-AdoMembership @params | Add-AdoMembership -ContainerDescriptor 'vssgp.00000000-0000-0000-0000-000000000002' -WhatIf
```

Shows which members of the source group would be added to the target group, without making any changes.

## PARAMETERS

### -CollectionUri

Optional.
The collection URI of the Azure DevOps collection/organization, e.g., https://vssps.dev.azure.com/my-org.

```yaml
Type: System.String
DefaultValue: $env:DefaultAdoCollectionUri
SupportsWildcards: false
Aliases: []
ParameterSets:
- Name: (All)
  Position: 0
  IsRequired: false
  ValueFromPipeline: false
  ValueFromPipelineByPropertyName: true
  ValueFromRemainingArguments: false
DontShow: false
AcceptedValues: []
HelpMessage: ''
```

### -Confirm

Prompts you for confirmation before running the cmdlet.

```yaml
Type: System.Management.Automation.SwitchParameter
DefaultValue: ''
SupportsWildcards: false
Aliases:
- cf
ParameterSets:
- Name: (All)
  Position: Named
  IsRequired: false
  ValueFromPipeline: false
  ValueFromPipelineByPropertyName: false
  ValueFromRemainingArguments: false
DontShow: false
AcceptedValues: []
HelpMessage: ''
```

### -ContainerDescriptor

Mandatory.
A descriptor to the container (group) that the subject will be added to.

```yaml
Type: System.String
DefaultValue: ''
SupportsWildcards: false
Aliases: []
ParameterSets:
- Name: (All)
  Position: 2
  IsRequired: true
  ValueFromPipeline: false
  ValueFromPipelineByPropertyName: true
  ValueFromRemainingArguments: false
DontShow: false
AcceptedValues: []
HelpMessage: ''
```

### -SubjectDescriptor

Mandatory.
A descriptor to the subject (user or group) that will become a member of the container.

```yaml
Type: System.String[]
DefaultValue: ''
SupportsWildcards: false
Aliases:
- MemberDescriptor
ParameterSets:
- Name: (All)
  Position: 1
  IsRequired: true
  ValueFromPipeline: true
  ValueFromPipelineByPropertyName: true
  ValueFromRemainingArguments: false
DontShow: false
AcceptedValues: []
HelpMessage: ''
```

### -Version

Optional.
The API version to use for the request.
Default is '7.1-preview.1'.

```yaml
Type: System.String
DefaultValue: 7.1-preview.1
SupportsWildcards: false
Aliases:
- ApiVersion
ParameterSets:
- Name: (All)
  Position: 3
  IsRequired: false
  ValueFromPipeline: false
  ValueFromPipelineByPropertyName: false
  ValueFromRemainingArguments: false
DontShow: false
AcceptedValues: []
HelpMessage: ''
```

### -WhatIf

Runs the command in a mode that only reports what would happen without performing the actions.

```yaml
Type: System.Management.Automation.SwitchParameter
DefaultValue: ''
SupportsWildcards: false
Aliases:
- wi
ParameterSets:
- Name: (All)
  Position: Named
  IsRequired: false
  ValueFromPipeline: false
  ValueFromPipelineByPropertyName: false
  ValueFromRemainingArguments: false
DontShow: false
AcceptedValues: []
HelpMessage: ''
```

### CommonParameters

This cmdlet supports the common parameters: -Debug, -ErrorAction, -ErrorVariable,
-InformationAction, -InformationVariable, -OutBuffer, -OutVariable, -PipelineVariable,
-ProgressAction, -Verbose, -WarningAction, and -WarningVariable. For more information, see
[about_CommonParameters](https://go.microsoft.com/fwlink/?LinkID=113216).

## INPUTS

- System.String - The subject descriptor can be piped to this cmdlet
- PSCustomObject - Objects with a `memberDescriptor` or `subjectDescriptor` property, such as the output of `Get-AdoMembership`

## OUTPUTS

### PSCustomObject

## NOTES

- This cmdlet supports `-WhatIf` and `-Confirm` and has a medium confirm impact.
- Adding an existing membership is not an error; the existing membership is returned.
- Handles errors gracefully with specific warnings for common issues (container or subject not found) and continues with the next subject.
- Requires authentication to Azure DevOps. Use `Set-AdoDefault` to configure default organization and project values.
- The cmdlet automatically retrieves authentication through `Invoke-AdoRestMethod` which calls `New-AdoAuthHeader`.

## RELATED LINKS

- [- https://learn.microsoft.com/en-us/rest/api/azure/devops/graph/memberships/add]()
