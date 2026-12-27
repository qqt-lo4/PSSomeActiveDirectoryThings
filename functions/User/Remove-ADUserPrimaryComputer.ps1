function Remove-ADUserPrimaryComputer {
    <#
    .SYNOPSIS
        Removes one or more computers from the primary computers of an AD user

    .DESCRIPTION
        Removes the distinguished names of the given computers from the user's
        msDS-PrimaryComputer attribute. Computers not listed are ignored. All
        changes are committed at once.

    .PARAMETER ADUser
        The AD user object whose primary computers are reduced.

    .PARAMETER Computer
        One or more AD computer objects to remove.

    .PARAMETER Credential
        Optional credentials for the directory operation.

    .OUTPUTS
        None.

    .EXAMPLE
        Remove-ADUserPrimaryComputer -ADUser $user -Computer $pc1 -Credential $cred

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
            if (-not (Test-ContainsArray $oComputer.PSObject.Properties.Name "distinguishedname")) {
                Add-ADObjectProperties $oComputer "distinguishedname" | Out-Null
            }
            $sDN = [string](@($oComputer.distinguishedname)[0])
            if ($sDN -in $aCurrent) {
                $oDirectoryEntry.Properties["msDS-PrimaryComputer"].Remove($sDN)
                $aCurrent = @($aCurrent | Where-Object { $_ -ne $sDN })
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
