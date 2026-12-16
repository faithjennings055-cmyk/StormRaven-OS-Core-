#Requires -RunAsAdministrator
<#
.SYNOPSIS
  Surface 3 purge: remove every partition except EFI, MSR, and Windows,
  then extend Windows into the freed space and rebuild boot files.
.DESCRIPTION
  DRY RUN by default. Nothing is deleted unless -Execute is passed AND the
  operator types PURGE at the prompt. Identifies the Windows partition by
  the running OS drive (never a remembered letter), refuses disks that are
  not the system disk, and prints the full plan first.
.EXAMPLE
  .\Purge-Surface3-KeepWindows.ps1            # dry run, plan only
  .\Purge-Surface3-KeepWindows.ps1 -Execute   # actually purge
#>
[CmdletBinding()]
param([switch]$Execute)
$ErrorActionPreference = 'Stop'

$WinDrive = $env:SystemDrive.TrimEnd(':')
$WinPart  = Get-Partition -DriveLetter $WinDrive
$Disk     = Get-Disk -Number $WinPart.DiskNumber
Write-Host "System disk: #$($Disk.Number) $($Disk.FriendlyName) $([math]::Round($Disk.Size/1GB,1)) GB, Windows on ${WinDrive}:"
if ($Disk.IsBoot -ne $true) { throw 'Refusing: target is not the boot disk.' }

$KeepTypes = @('System','Reserved','Basic')  # EFI, MSR, Windows (Basic filtered below)
$Parts = Get-Partition -DiskNumber $Disk.Number | Sort-Object Offset
$Plan = foreach ($p in $Parts) {
  $keep = ($p.PartitionNumber -eq $WinPart.PartitionNumber) -or
          ($p.Type -eq 'System') -or ($p.Type -eq 'Reserved')
  [pscustomobject]@{
    Partition = $p.PartitionNumber; Type = $p.Type
    SizeGB = [math]::Round($p.Size/1GB,2); Letter = $p.DriveLetter
    Action = if ($keep) { 'KEEP' } else { 'DELETE' }
  }
}
$Plan | Format-Table -AutoSize
$Delete = $Plan | Where-Object Action -eq 'DELETE'
if (-not $Delete) { Write-Host 'Nothing to purge. Only EFI/MSR/Windows present.'; exit 0 }

if (-not $Execute) {
  Write-Host "`nDRY RUN. Re-run with -Execute to delete the $($Delete.Count) partition(s) above."
  exit 0
}
$Answer = Read-Host "Type PURGE to delete $($Delete.Count) partition(s) and extend Windows"
if ($Answer -ne 'PURGE') { Write-Host 'Aborted.'; exit 1 }

foreach ($d in $Delete) {
  Write-Host "Deleting partition $($d.Partition) ($($d.Type), $($d.SizeGB) GB)..."
  Remove-Partition -DiskNumber $Disk.Number -PartitionNumber $d.Partition -Confirm:$false
}
$Max = (Get-PartitionSupportedSize -DriveLetter $WinDrive).SizeMax
Resize-Partition -DriveLetter $WinDrive -Size $Max
Write-Host "Windows extended to $([math]::Round($Max/1GB,1)) GB."
bcdboot "${WinDrive}:\Windows" /s "${WinDrive}:" /f UEFI | Out-Null
Write-Host 'Boot files refreshed. Reboot recommended.'
Get-Partition -DiskNumber $Disk.Number | Format-Table PartitionNumber,Type,Size,DriveLetter
