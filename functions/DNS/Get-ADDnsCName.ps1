function Get-ADDnsCName {
    <#
    .SYNOPSIS
        Lists the CNAME records of AD-integrated DNS zones

    .PARAMETER Zone
        Zone objects returned by Get-ADDnsZone. All zones are listed if omitted.

    .PARAMETER Server
        Domain controller to query. Defaults to the current logon domain.

    .PARAMETER Credential
        Optional directory credentials.

    .OUTPUTS
        PSCustomObject with Alias, Target, ZoneName, TTL, DistinguishedName and Server.

    .EXAMPLE
        Get-ADDnsCName -Server "dc01.contoso.com"
    #>
    [CmdletBinding()]
    param (
        [psobject[]]$Zone,

        [string]$Server = $env:USERDNSDOMAIN,

        [pscredential]$Credential
    )

    if (-not $Zone) {
        $Zone = @(Get-ADDnsZone -Server $Server -Credential $Credential)
    }

    foreach ($z in $Zone) {
        Get-ADDnsRecord -Zone $z -Credential $Credential | Where-Object Type -eq 'CNAME' | ForEach-Object {
            [pscustomobject]@{
                Alias             = $_.Fqdn
                Target            = $_.Value
                ZoneName          = $_.ZoneName
                TTL               = $_.TTL
                DistinguishedName = $_.DistinguishedName
                Server            = $_.Server
            }
        }
    }
}
