function Get-ADDnsRecord {
    <#
    .SYNOPSIS
        Reads dnsNode records from an AD-integrated DNS zone through LDAP

    .DESCRIPTION
        Searches the dnsNode objects of a zone and decodes their dnsRecord attributes
        with ConvertFrom-ADDnsRecordData. Tombstoned nodes are skipped by default.

    .PARAMETER Zone
        Zone object returned by Get-ADDnsZone. Accepts pipeline input.

    .PARAMETER Name
        Optional relative node name; omit to enumerate the whole zone.

    .PARAMETER Credential
        Optional directory credentials.

    .PARAMETER IncludeTombstoned
        Also returns nodes marked as tombstoned (deleted).

    .OUTPUTS
        PSCustomObject with Name, Fqdn, ZoneName, Type, TypeCode, Value, TTL, RawData,
        DistinguishedName and Server.

    .EXAMPLE
        Get-ADDnsZone | Get-ADDnsRecord

    .EXAMPLE
        Get-ADDnsZone | Select-Object -First 1 | Get-ADDnsRecord -Name "srv01"
    #>
    [CmdletBinding()]
    param (
        [Parameter(Mandatory, ValueFromPipeline)]
        [psobject]$Zone,

        [string]$Name,

        [pscredential]$Credential,

        [switch]$IncludeTombstoned
    )

    process {
        $entry = $null
        $searcher = $null
        try {
            $prefix = if ($Zone.Server) { "LDAP://$($Zone.Server)/" } else { 'LDAP://' }
            $path = "$prefix$($Zone.DistinguishedName)"
            $entry = if ($Credential) {
                New-Object System.DirectoryServices.DirectoryEntry($path, $Credential.UserName, $Credential.GetNetworkCredential().Password)
            } else {
                New-Object System.DirectoryServices.DirectoryEntry($path)
            }

            $searcher = New-Object System.DirectoryServices.DirectorySearcher($entry)
            $searcher.SearchScope = 'Subtree'
            $searcher.PageSize = 500

            # Escape the LDAP filter special characters in the name
            if ($Name) {
                $escapedName = $Name.Replace('\', '\5c').Replace('*', '\2a').Replace('(', '\28').Replace(')', '\29').Replace([string][char]0, '\00')
                $searcher.Filter = "(&(objectClass=dnsNode)(name=$escapedName))"
            } else {
                $searcher.Filter = '(objectClass=dnsNode)'
            }

            foreach ($property in @('name', 'dnsRecord', 'dnsTombstoned')) {
                $null = $searcher.PropertiesToLoad.Add($property)
            }

            foreach ($result in $searcher.FindAll()) {
                $isTombstoned = $result.Properties['dnstombstoned'].Count -and [bool]$result.Properties['dnstombstoned'][0]
                if (-not $IncludeTombstoned -and $isTombstoned) {
                    continue
                }

                # '@' is the node representing the zone apex
                $node = [string]$result.Properties['name'][0]
                $fqdn = if ($node -eq '@') { $Zone.ZoneName } else { "$node.$($Zone.ZoneName)" }

                # A node can hold several records (one dnsRecord value each)
                foreach ($blob in $result.Properties['dnsrecord']) {
                    try {
                        $decoded = ConvertFrom-ADDnsRecordData -Data ([byte[]]$blob)
                    } catch {
                        Write-Warning "Unable to decode $fqdn : $($_.Exception.Message)"
                        continue
                    }

                    [pscustomobject]@{
                        Name              = $node
                        Fqdn              = $fqdn
                        ZoneName          = $Zone.ZoneName
                        Type              = $decoded.Type
                        TypeCode          = $decoded.TypeCode
                        Value             = $decoded.Value
                        TTL               = $decoded.TTL
                        RawData           = $decoded.RawData
                        DistinguishedName = [string]$result.Path
                        Server            = $Zone.Server
                    }
                }
            }
        } finally {
            if ($searcher) { $searcher.Dispose() }
            if ($entry) { $entry.Dispose() }
        }
    }
}
