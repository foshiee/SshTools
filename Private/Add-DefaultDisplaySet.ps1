function Add-DefaultDisplaySet {
    # Picks which properties show by default, so output stays a tidy table
    # while the rest remain available (e.g. with Format-List *).
    [CmdletBinding()]
    param(
        [Parameter(Mandatory, ValueFromPipeline)]
        [psobject]$InputObject,

        [Parameter(Mandatory)]
        [string[]]$Property
    )

    process {
        $set = [System.Management.Automation.PSPropertySet]::new('DefaultDisplayPropertySet', $Property)
        $InputObject |
            Add-Member -MemberType MemberSet -Name PSStandardMembers -Value ([System.Management.Automation.PSMemberInfo[]]@($set)) -Force -PassThru
    }
}
