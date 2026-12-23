function ConvertFrom-ADDnsRecordData {
    <#
    .SYNOPSIS
        Decodes the Microsoft AD dnsRecord binary attribute

    .DESCRIPTION
        Parses the DNS_RPC_RECORD structure stored in the dnsRecord attribute of a dnsNode.
        A, AAAA and CNAME records are decoded into a readable value; other record types
        are returned with a null Value and their raw payload.

    .PARAMETER Data
        The raw bytes of one dnsRecord attribute value.

    .OUTPUTS
        PSCustomObject with Type, TypeCode, Value, TTL, Version, Rank and RawData.

    .EXAMPLE
        ConvertFrom-ADDnsRecordData -Data ([byte[]]$result.Properties['dnsrecord'][0])
    #>
    [CmdletBinding()]
    param (
        [Parameter(Mandatory)]
        [byte[]]$Data
    )

    # The fixed header is 24 bytes: DataLength (2), Type (2), Version, Rank, Flags, Serial, TTL, ...
    if ($Data.Length -lt 24) {
        throw 'dnsRecord header shorter than 24 bytes.'
    }

    $length = [BitConverter]::ToUInt16($Data, 0)
    $type = [BitConverter]::ToUInt16($Data, 2)

    if ($Data.Length -lt (24 + $length)) {
        throw 'dnsRecord data length exceeds attribute length.'
    }

    # The TTL is stored in big-endian order
    $ttl = ([uint32]$Data[12] -shl 24) -bor ([uint32]$Data[13] -shl 16) -bor ([uint32]$Data[14] -shl 8) -bor [uint32]$Data[15]

    # The record payload follows the header
    $payload = New-Object byte[] $length
    [Array]::Copy($Data, 24, $payload, 0, $length)

    $typeName = switch ($type) {
        1 { 'A' }
        5 { 'CNAME' }
        28 { 'AAAA' }
        default { "TYPE$type" }
    }

    $value = $null
    switch ($type) {
        # A: 4 bytes IPv4 address
        1 {
            if ($length -ne 4) {
                throw 'Invalid A record length.'
            }
            $value = ([System.Net.IPAddress]::new($payload)).ToString()
        }
        # AAAA: 16 bytes IPv6 address
        28 {
            if ($length -ne 16) {
                throw 'Invalid AAAA record length.'
            }
            $value = ([System.Net.IPAddress]::new($payload)).ToString()
        }
        # CNAME: DNS_COUNT_NAME = total length, label count, then length-prefixed labels, then 0
        5 {
            if ($length -lt 3) {
                throw 'Invalid DNS_COUNT_NAME.'
            }

            $nameLength = [int]$payload[0]
            $labelCount = [int]$payload[1]
            if (($nameLength + 2) -gt $length) {
                throw 'Truncated DNS_COUNT_NAME.'
            }

            $position = 2
            $labels = New-Object 'System.Collections.Generic.List[string]'
            for ($i = 0; $i -lt $labelCount; $i++) {
                if ($position -ge $length) {
                    throw 'Truncated DNS label.'
                }

                $labelLength = [int]$payload[$position]
                $position++
                if ($labelLength -gt 63 -or $labelLength -eq 0 -or ($position + $labelLength) -gt $length) {
                    throw 'Invalid DNS label.'
                }

                $labels.Add([System.Text.Encoding]::ASCII.GetString($payload, $position, $labelLength))
                $position += $labelLength
            }

            if ($position -ge $length -or $payload[$position] -ne 0) {
                throw 'DNS_COUNT_NAME missing terminator.'
            }

            $value = $labels -join '.'
        }
    }

    [pscustomobject]@{
        Type     = $typeName
        TypeCode = $type
        Value    = $value
        TTL      = $ttl
        Version  = [int]$Data[4]
        Rank     = [int]$Data[5]
        RawData  = $payload
    }
}
