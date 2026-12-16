#Requires -Version 5.1
<#
.SYNOPSIS
    Anonymized read-only verification example for a Veyon 4.11.6 Fleet rollout.
.DESCRIPTION
    Performs only remote reads (SMB, CIM/DCOM and StdRegProv). No GPO, registry,
    user session, driver, service or machine state changes; no forced reboot.
    Sample-only checks; not equivalent to full production Verified status.
    Customize StateRelativePath for your own authorized environment.
    Not a production-deployment script. Requires authorized access.
.EXAMPLE
    .\Audit-VeyonFleet.ReadOnly.ps1 -ComputerName PC-LAB-01,PC-LAB-02
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)]
    [ValidateNotNullOrEmpty()]
    [string[]]$ComputerName,
    [string]$StateRelativePath = 'ExampleOrg\Veyon\Fleet-v1\state.json'
)
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$HKLM = [uint32]2147483650
$ClassKeys = @{
    keyboard = 'SYSTEM\CurrentControlSet\Control\Class\{4D36E96B-E325-11CE-BFC1-08002BE10318}'
    mouse = 'SYSTEM\CurrentControlSet\Control\Class\{4D36E96F-E325-11CE-BFC1-08002BE10318}'
}
foreach ($PC in $ComputerName) {
    $result = [ordered]@{
        Computer = $PC
        Stage = 'Unknown'
        Version = ''
        VeyonService = ''
        Keyboard = ''
        Mouse = ''
        UpperFiltersOK = $false
        SampleAudit = 'UnreachableOrError'
        Detail = ''
    }
    $session = $null
    try {
        # The example state layout is intentionally limited to the documented Stage field.
        $statePath = "\\$PC\C$\ProgramData\$StateRelativePath"
        if (Test-Path -LiteralPath $statePath -PathType Leaf) {
            $state = Get-Content -LiteralPath $statePath -Raw -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop
            if ($null -ne $state.PSObject.Properties['Stage']) {
                $result.Stage = [string]$state.Stage
            }
        }
        else {
            $result.Stage = 'NotStarted'
        }
        $exe = "\\$PC\C$\Program Files\Veyon\veyon-cli.exe"
        if (Test-Path -LiteralPath $exe -PathType Leaf) {
            $result.Version = [string](Get-Item -LiteralPath $exe -ErrorAction Stop).VersionInfo.ProductVersion
        }
        $session = New-CimSession -ComputerName $PC -SessionOption (New-CimSessionOption -Protocol Dcom) -ErrorAction Stop
        $svc = Get-CimInstance -CimSession $session -ClassName Win32_Service -Filter "Name='VeyonService'" -ErrorAction Stop
        if ($null -ne $svc) { $result.VeyonService = [string]$svc.State }

        # Only a successful query permits classification of missing services as NotInstalled.
        $drivers = @(Get-CimInstance -CimSession $session -ClassName Win32_SystemDriver -Filter "Name='keyboard' OR Name='mouse'" -ErrorAction Stop)
        $result.Keyboard = 'NotInstalled'
        $result.Mouse = 'NotInstalled'
        foreach ($driver in $drivers) {
            if ($driver.Name -eq 'keyboard') { $result.Keyboard = [string]$driver.State }
            if ($driver.Name -eq 'mouse') { $result.Mouse = [string]$driver.State }
        }

        $reg = [WmiClass]"\\$PC\root\default:StdRegProv"
        $kbd = $reg.GetMultiStringValue($HKLM, $ClassKeys.keyboard, 'UpperFilters')
        $mou = $reg.GetMultiStringValue($HKLM, $ClassKeys.mouse, 'UpperFilters')
        if ($kbd.ReturnValue -ne 0 -or $mou.ReturnValue -ne 0) {
            throw 'UpperFilters registry read failed'
        }
        $kbdValues = @($kbd.sValue)
        $mouValues = @($mou.sValue)
        $result.UpperFiltersOK = (
            $kbdValues -contains 'kbdclass' -and
            $mouValues -contains 'mouclass' -and
            $kbdValues -notcontains 'keyboard' -and
            $mouValues -notcontains 'mouse'
        )
        $good = (
            $result.Stage -eq 'Success' -and
            $result.Version -like '4.11.6*' -and
            $result.VeyonService -eq 'Running' -and
            $result.UpperFiltersOK -and
            $result.Keyboard -in @('Stopped','NotInstalled') -and
            $result.Mouse -in @('Stopped','NotInstalled')
        )
        $result.SampleAudit = if ($good) { 'ChecksPassed' } else { 'NeedsReview' }
    }
    catch {
        $result.SampleAudit = 'UnreachableOrError'
        $result.Detail = $_.Exception.Message
    }
    finally {
        if ($null -ne $session) {
            Remove-CimSession -CimSession $session -ErrorAction SilentlyContinue
        }
    }
    [pscustomobject]$result
}
