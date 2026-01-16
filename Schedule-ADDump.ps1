<#
.SYNOPSIS
    Schedule AD Data Dump to run weekly
#>

# Script path
$ScriptPath = "C:\Scripts\AD-DataDump-Master.ps1"

# Task name
$TaskName = "Weekly_AD_DataDump"

# Create scheduled task action
$Action = New-ScheduledTaskAction -Execute "PowerShell.exe" -Argument "-ExecutionPolicy Bypass -File `"$ScriptPath`""

# Create trigger (Every Wednesday at 2 AM)
$Trigger = New-ScheduledTaskTrigger -Weekly -DaysOfWeek Wednesday -At 2AM

# Create settings
$Settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable

# Register task
Register-ScheduledTask -TaskName $TaskName -Action $Action -Trigger $Trigger -Settings $Settings -Description "Weekly AD Data Dump for Analytics Team" -RunLevel Highest

Write-Host "Scheduled task created: $TaskName" -ForegroundColor Green
Write-Host "Runs every Wednesday at 2:00 AM" -ForegroundColor Cyan
