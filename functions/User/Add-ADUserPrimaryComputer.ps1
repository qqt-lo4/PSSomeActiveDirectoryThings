function Add-ADUserPrimaryComputer {
    <#
    .SYNOPSIS
        Adds one or more computers to the primary computers of an AD user

    .DESCRIPTION
        Appends the distinguished names of the given computers to the user's
        msDS-PrimaryComputer attribute (the Windows "primary computer" feature used
        by folder redirection and roaming profiles). Each computer then lists the
        user in its msDS-isPrimaryComputerFor back-link. Computers already listed
        are skipped. All changes are committed at once.

    .PARAMETER ADUser
        The AD user object whose primary computers are extended.

    .PARAMETER Computer
        One or more AD computer objects to add.

    .PARAMETER Credential
        Optional credentials for the directory operation.

    .OUTPUTS
        None.

    .EXAMPLE
        Add-ADUserPrimaryComputer -ADUser $user -Computer $pc1, $pc2 -Credential $cred

    .NOTES
        Author  : Loïc Ade
        Version : 1.0.0

        CHANGELOG:

        Version 1.0.0 - 2026-12-27 - Loïc Ade
            - Initial release.
    #>
    Param(
        [Parameter(Mandatory, Position = 0)]
        [object]$ADUser,
        [Parameter(Mandatory, Position = 1)]
        [object[]]$Computer,
        [pscredential]$Credential
    )
    Begin {
        if ($ADUser.PSTypeNames[0] -ne "ADUser") {
            throw "`$ADUser is not a user"
        }
        $sPath = $ADUser.adspath -replace '^GC://', 'LDAP://'
        $oDirectoryEntry = if ($Credential) {
            Get-DirectoryEntry -Path $sPath -Credential $Credential
        } else {
            Get-DirectoryEntry -Path $sPath
        }
        $aCurrent = @($oDirectoryEntry.Properties["msDS-PrimaryComputer"] | ForEach-Object { [string]$_ })
    }
    Process {
        foreach ($oComputer in $Computer) {
            if ($oComputer.PSTypeNames[0] -ne "ADComputer") {
                throw "$($oComputer.name) is not a computer"
            }
            if (-not (Test-ContainsArray $oComputer.PSObject.Properties.Name "distinguishedname")) {
                Add-ADObjectProperties $oComputer "distinguishedname" | Out-Null
            }
            $sDN = [string](@($oComputer.distinguishedname)[0])
            if ($sDN -notin $aCurrent) {
                [void]$oDirectoryEntry.Properties["msDS-PrimaryComputer"].Add($sDN)
                $aCurrent += $sDN
            }
        }
    }
    End {
        try {
            $oDirectoryEntry.CommitChanges()
        } finally {
            $oDirectoryEntry.Close()
        }
    }
}
