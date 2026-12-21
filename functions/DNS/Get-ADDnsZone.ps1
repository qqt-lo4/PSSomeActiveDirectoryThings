function Get-ADDnsZone {
    <#
    .SYNOPSIS
        Lists AD-integrated DNS zones through ADSI/LDAP (read-only)

    .DESCRIPTION
        Searches the dnsZone objects of the DNS partitions (DomainDnsZones, ForestDnsZones
        and CN=System of the domain) or of the naming contexts given explicitly.
        Partitions that do not exist or are unreachable are skipped.

    .PARAMETER Server
        Domain controller to query. Defaults to the current logon domain.

    .PARAMETER Credential
        Optional directory credentials.

    .PARAMETER NamingContext
        Optional explicit naming context DN, for custom DNS application partitions.

    .OUTPUTS
        PSCustomObject with ZoneName, DistinguishedName, NamingContext and Server.

    .EXAMPLE
        Get-ADDnsZone -Server "dc01.contoso.com"
    #>
    [CmdletBinding()]
    param (
        [string]$Server = $env:USERDNSDOMAIN,

        [pscredential]$Credential,

        [string[]]$NamingContext
    )

    # Arguments shared by every Get-ADObject call
    $hADParams = @{}
    if ($Server) { $hADParams.Server = $Server }
    if ($Credential) { $hADParams.Credential = $Credential }

    if (-not $NamingContext) {
        # RootDSE cannot be searched, so it is read directly to locate the DNS partitions
        $prefix = if ($Server) { "LDAP://$Server/" } else { 'LDAP://' }
        $rootDsePath = "${prefix}RootDSE"
        $root = if ($Credential) {
            New-Object System.DirectoryServices.DirectoryEntry($rootDsePath, $Credential.UserName, $Credential.GetNetworkCredential().Password)
        } else {
            New-Object System.DirectoryServices.DirectoryEntry($rootDsePath)
        }
        try {
            $defaultContext = [string]$root.Properties['defaultNamingContext'][0]
            $configContext = [string]$root.Properties['configurationNamingContext'][0]
        } finally {
            $root.Dispose()
        }
        $forestRoot = $configContext -replace '^CN=Configuration,', ''
        $NamingContext = @("DC=DomainDnsZones,$defaultContext", "DC=ForestDnsZones,$forestRoot", "CN=System,$defaultContext")
    }

    foreach ($context in ($NamingContext | Select-Object -Unique)) {
        try {
            $zones = Get-ADObject -LDAPFilter '(objectClass=dnsZone)' -SearchBase $context -Properties 'name', 'distinguishedName' -ResultPageSize 500 @hADParams
        } catch {
            # A partition may not exist or be hosted by this DC
            Write-Verbose "Unavailable naming context $context : $($_.Exception.Message)"
            continue
        }

        foreach ($zone in $zones) {
            [pscustomobject]@{
                ZoneName          = [string]$zone.name
                DistinguishedName = [string]$zone.distinguishedName
                NamingContext     = $context
                Server            = $Server
            }
        }
    }
}
