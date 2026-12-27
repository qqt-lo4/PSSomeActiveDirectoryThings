function Get-ADPrimaryComputerLink {
    <#
    .SYNOPSIS
        Returns the primary computers of a user, or the primary users of a computer

    .DESCRIPTION
        Reads the Windows "primary computer" links of an AD object, fresh from the
        directory (an attribute already loaded on the object is not reused, so the
        result reflects changes made since the object was read):
        - for a user (or a group): its msDS-PrimaryComputer attribute, i.e. its
          primary computers;
        - for a computer: its msDS-isPrimaryComputerFor back-link, i.e. the users
          and groups it is a primary computer for.
        The linked objects are returned sorted by name.

    .PARAMETER ADObject
        The AD user, group or computer object to read.

    .PARAMETER Attribute
        Link attribute to read. Defaults to msds-isprimarycomputerfor for a
        computer and msds-primarycomputer for any other object.

    .PARAMETER AdditionalProperties
        Extra properties to load on the returned objects.

    .PARAMETER Credential
        Optional credentials for the directory operation.

    .OUTPUTS
        [Object[]]. The linked AD objects (empty array when there is none).

    .EXAMPLE
        Get-ADPrimaryComputerLink -ADObject $user -AdditionalProperties operatingsystem

    .EXAMPLE
        Get-ADPrimaryComputerLink -ADObject $computer -AdditionalProperties msds-principalname

    .NOTES
        Author  : Loïc Ade
        Version : 1.0.0

        CHANGELOG:

        Version 1.0.0 - 2026-12-27 - Loïc Ade
            - Initial release.
    #>
    Param(
        [Parameter(Mandatory, Position = 0)]
        [object]$ADObject,
        [ValidateSet('msds-primarycomputer', 'msds-isprimarycomputerfor')]
        [string]$Attribute,
        [string[]]$AdditionalProperties,
        [pscredential]$Credential
    )
    if (-not $Attribute) {
        $Attribute = if ($ADObject.PSTypeNames[0] -eq "ADComputer") {
            'msds-isprimarycomputerfor'
        } else {
            'msds-primarycomputer'
        }
    }
    $hGetObject = @{
        Path       = $ADObject.adspath
        Properties = @($Attribute)
    }
    if ($Credential) {
        $hGetObject.Credential = $Credential
    }
    $oFresh = Get-ADObject @hGetObject -Strict
    $aDN = @($oFresh.$Attribute | Where-Object { $_ })
    if ($aDN.Count -eq 0) {
        return , @()
    }
    $hGetLinked = @{ DN = $aDN }
    if ($AdditionalProperties) {
        $hGetLinked.AdditionalProperties = $AdditionalProperties
    }
    if ($Credential) {
        $hGetLinked.Credential = $Credential
    }
    return , @(Get-ADDNObject @hGetLinked | Sort-Object -Property name)
}
