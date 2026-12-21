function Get-ADDnsAliasesForHost {
    <#
    .SYNOPSIS
        Finds CNAME aliases targeting a host, using AD DNS data only

    .DESCRIPTION
        Searches the CNAME records of AD-integrated zones for aliases pointing to the host.
        With -IncludeIndirect, aliases of aliases are also followed (chained CNAMEs).

    .PARAMETER ComputerName
        Host name (FQDN) whose aliases are searched.

    .PARAMETER Zone
        Zone objects returned by Get-ADDnsZone. All zones are searched if omitted.

    .PARAMETER Server
        Domain controller to query. Defaults to the current logon domain.

    .PARAMETER Credential
        Optional directory credentials.

    .PARAMETER IncludeIndirect
        Also returns aliases that point to another alias of the host.

    .OUTPUTS
        PSCustomObject (see Get-ADDnsCName) for each alias found.

    .EXAMPLE
        Get-ADDnsAliasesForHost -ComputerName "srv01.contoso.com" -IncludeIndirect
    #>
    [CmdletBinding()]
    param (
        [Parameter(Mandatory)]
        [string]$ComputerName,

        [psobject[]]$Zone,

        [string]$Server = $env:USERDNSDOMAIN,

        [pscredential]$Credential,

        [switch]$IncludeIndirect
    )

    $aliases = @(Get-ADDnsCName -Zone $Zone -Server $Server -Credential $Credential)

    # Names known to point (directly or not) to the host, starting with the host itself
    $known = New-Object 'System.Collections.Generic.HashSet[string]' -ArgumentList ([StringComparer]::OrdinalIgnoreCase)
    $null = $known.Add($ComputerName.TrimEnd('.'))

    $found = New-Object System.Collections.ArrayList
    $changed = $true
    while ($changed) {
        $changed = $false
        foreach ($record in $aliases) {
            $target = ([string]$record.Target).TrimEnd('.')
            $alias = ([string]$record.Alias).TrimEnd('.')
            if ($known.Contains($target) -and -not $known.Contains($alias)) {
                $null = $known.Add($alias)
                $null = $found.Add($record)
                $changed = $true
            }
        }
        # A single pass only finds direct aliases
        if (-not $IncludeIndirect) {
            break
        }
    }

    $found.ToArray()
}
