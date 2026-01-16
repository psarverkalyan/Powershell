<#
.SYNOPSIS
    Active Directory Data Dump Script for Multiple Entities
.DESCRIPTION
    This script connects to multiple AD domains/entities and dumps user data,
    group memberships, and identifying attributes for Data Analytics team.
.AUTHOR
    Your Name
.DATE
    January 2026
.VERSION
    1.0
#>

#Requires -Modules ActiveDirectory

# ============================================
# CONFIGURATION
# ============================================

# Define your entities (domains)
$Entities = @(
    @{
        Name = "Entity1"
        DomainController = "dc01.entity1.com"
        Credential = $null  # Will prompt for credentials
    },
    @{
        Name = "Entity2"
        DomainController = "dc01.entity2.com"
        Credential = $null
    },
    @{
        Name = "Entity3"
        DomainController = "dc01.entity3.com"
        Credential = $null
    }
)

# Output directory
$OutputPath = "C:\AD_DataDumps"
$Timestamp = Get-Date -Format "yyyyMMdd_HHmmss"
$LogFile = "$OutputPath\ADDump_Log_$Timestamp.txt"

# ============================================
# FUNCTIONS
# ============================================

function Write-Log {
    param(
        [string]$Message,
        [ValidateSet('INFO','WARNING','ERROR','SUCCESS')]
        [string]$Level = 'INFO'
    )
    
    $timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
    $logMessage = "[$timestamp] [$Level] $Message"
    
    # Color coding
    switch ($Level) {
        'INFO'    { Write-Host $logMessage -ForegroundColor Cyan }
        'WARNING' { Write-Host $logMessage -ForegroundColor Yellow }
        'ERROR'   { Write-Host $logMessage -ForegroundColor Red }
        'SUCCESS' { Write-Host $logMessage -ForegroundColor Green }
    }
    
    # Write to log file
    Add-Content -Path $LogFile -Value $logMessage
}

function Create-OutputDirectory {
    if (-not (Test-Path -Path $OutputPath)) {
        New-Item -ItemType Directory -Path $OutputPath -Force | Out-Null
        Write-Log "Created output directory: $OutputPath" -Level SUCCESS
    }
}

function Get-ADUserData {
    param(
        [string]$DomainController,
        [string]$EntityName,
        [PSCredential]$Credential
    )
    
    try {
        Write-Log "Fetching user data from $EntityName..." -Level INFO
        
        $params = @{
            Server = $DomainController
            Filter = '*'
            Properties = @(
                'DisplayName',
                'SamAccountName',
                'UserPrincipalName',
                'EmailAddress',
                'Department',
                'Title',
                'Manager',
                'Enabled',
                'Created',
                'Modified',
                'LastLogonDate',
                'PasswordLastSet',
                'PasswordNeverExpires',
                'DistinguishedName',
                'MemberOf'
            )
        }
        
        if ($Credential) {
            $params.Add('Credential', $Credential)
        }
        
        $users = Get-ADUser @params
        
        $userData = $users | Select-Object `
            @{N='Entity';E={$EntityName}},
            DisplayName,
            SamAccountName,
            UserPrincipalName,
            EmailAddress,
            Department,
            Title,
            @{N='ManagerName';E={(Get-ADUser $_.Manager -Properties DisplayName -ErrorAction SilentlyContinue).DisplayName}},
            Enabled,
            Created,
            Modified,
            LastLogonDate,
            PasswordLastSet,
            PasswordNeverExpires,
            DistinguishedName,
            @{N='GroupMembershipCount';E={($_.MemberOf).Count}}
        
        Write-Log "Retrieved $($userData.Count) users from $EntityName" -Level SUCCESS
        return $userData
        
    } catch {
        Write-Log "Error fetching user data from $EntityName : $($_.Exception.Message)" -Level ERROR
        return $null
    }
}

function Get-ADGroupMemberships {
    param(
        [string]$DomainController,
        [string]$EntityName,
        [PSCredential]$Credential
    )
    
    try {
        Write-Log "Fetching group memberships from $EntityName..." -Level INFO
        
        $params = @{
            Server = $DomainController
            Filter = '*'
            Properties = @('SamAccountName', 'MemberOf')
        }
        
        if ($Credential) {
            $params.Add('Credential', $Credential)
        }
        
        $users = Get-ADUser @params
        
        $groupMemberships = foreach ($user in $users) {
            foreach ($group in $user.MemberOf) {
                try {
                    $groupInfo = Get-ADGroup -Identity $group -Server $DomainController -Properties DisplayName
                    [PSCustomObject]@{
                        Entity = $EntityName
                        UserSamAccountName = $user.SamAccountName
                        GroupName = $groupInfo.Name
                        GroupDisplayName = $groupInfo.DisplayName
                        GroupDN = $group
                    }
                } catch {
                    Write-Log "Error processing group $group for user $($user.SamAccountName)" -Level WARNING
                }
            }
        }
        
        Write-Log "Retrieved $($groupMemberships.Count) group memberships from $EntityName" -Level SUCCESS
        return $groupMemberships
        
    } catch {
        Write-Log "Error fetching group memberships from $EntityName : $($_.Exception.Message)" -Level ERROR
        return $null
    }
}

function Get-ADGroupData {
    param(
        [string]$DomainController,
        [string]$EntityName,
        [PSCredential]$Credential
    )
    
    try {
        Write-Log "Fetching group data from $EntityName..." -Level INFO
        
        $params = @{
            Server = $DomainController
            Filter = '*'
            Properties = @(
                'Name',
                'DisplayName',
                'Description',
                'GroupCategory',
                'GroupScope',
                'Created',
                'Modified',
                'ManagedBy',
                'Members'
            )
        }
        
        if ($Credential) {
            $params.Add('Credential', $Credential)
        }
        
        $groups = Get-ADGroup @params
        
        $groupData = $groups | Select-Object `
            @{N='Entity';E={$EntityName}},
            Name,
            DisplayName,
            Description,
            GroupCategory,
            GroupScope,
            Created,
            Modified,
            @{N='ManagedByName';E={(Get-ADUser $_.ManagedBy -Properties DisplayName -ErrorAction SilentlyContinue).DisplayName}},
            @{N='MemberCount';E={($_.Members).Count}},
            DistinguishedName
        
        Write-Log "Retrieved $($groupData.Count) groups from $EntityName" -Level SUCCESS
        return $groupData
        
    } catch {
        Write-Log "Error fetching group data from $EntityName : $($_.Exception.Message)" -Level ERROR
        return $null
    }
}

function Export-DataToCSV {
    param(
        [object]$Data,
        [string]$FileName
    )
    
    try {
        $filePath = Join-Path -Path $OutputPath -ChildPath $FileName
        $Data | Export-Csv -Path $filePath -NoTypeInformation -Encoding UTF8
        Write-Log "Data exported to: $filePath" -Level SUCCESS
    } catch {
        Write-Log "Error exporting data to $FileName : $($_.Exception.Message)" -Level ERROR
    }
}

# ============================================
# MAIN EXECUTION
# ============================================

Write-Log "========================================" -Level INFO
Write-Log "AD Data Dump Script Started" -Level INFO
Write-Log "========================================" -Level INFO

# Create output directory
Create-OutputDirectory

# Initialize collections for all entities
$AllUserData = @()
$AllGroupMemberships = @()
$AllGroupData = @()

# Process each entity
foreach ($entity in $Entities) {
    Write-Log "`n========================================" -Level INFO
    Write-Log "Processing Entity: $($entity.Name)" -Level INFO
    Write-Log "========================================" -Level INFO
    
    # Prompt for credentials if needed
    if (-not $entity.Credential) {
        Write-Log "Please provide credentials for $($entity.Name)" -Level INFO
        $entity.Credential = Get-Credential -Message "Enter credentials for $($entity.Name)"
    }
    
    # Get user data
    $userData = Get-ADUserData -DomainController $entity.DomainController -EntityName $entity.Name -Credential $entity.Credential
    if ($userData) {
        $AllUserData += $userData
    }
    
    # Get group memberships
    $groupMemberships = Get-ADGroupMemberships -DomainController $entity.DomainController -EntityName $entity.Name -Credential $entity.Credential
    if ($groupMemberships) {
        $AllGroupMemberships += $groupMemberships
    }
    
    # Get group data
    $groupData = Get-ADGroupData -DomainController $entity.DomainController -EntityName $entity.Name -Credential $entity.Credential
    if ($groupData) {
        $AllGroupData += $groupData
    }
}

# ============================================
# EXPORT DATA
# ============================================

Write-Log "`n========================================" -Level INFO
Write-Log "Exporting Data to CSV Files" -Level INFO
Write-Log "========================================" -Level INFO

# Export combined data
Export-DataToCSV -Data $AllUserData -FileName "AD_Users_All_Entities_$Timestamp.csv"
Export-DataToCSV -Data $AllGroupMemberships -FileName "AD_GroupMemberships_All_Entities_$Timestamp.csv"
Export-DataToCSV -Data $AllGroupData -FileName "AD_Groups_All_Entities_$Timestamp.csv"

# Export per-entity data
foreach ($entity in $Entities) {
    $entityUsers = $AllUserData | Where-Object { $_.Entity -eq $entity.Name }
    $entityMemberships = $AllGroupMemberships | Where-Object { $_.Entity -eq $entity.Name }
    $entityGroups = $AllGroupData | Where-Object { $_.Entity -eq $entity.Name }
    
    if ($entityUsers) {
        Export-DataToCSV -Data $entityUsers -FileName "AD_Users_$($entity.Name)_$Timestamp.csv"
    }
    if ($entityMemberships) {
        Export-DataToCSV -Data $entityMemberships -FileName "AD_GroupMemberships_$($entity.Name)_$Timestamp.csv"
    }
    if ($entityGroups) {
        Export-DataToCSV -Data $entityGroups -FileName "AD_Groups_$($entity.Name)_$Timestamp.csv"
    }
}

# ============================================
# SUMMARY
# ============================================

Write-Log "`n========================================" -Level INFO
Write-Log "Data Dump Summary" -Level SUCCESS
Write-Log "========================================" -Level INFO
Write-Log "Total Users: $($AllUserData.Count)" -Level INFO
Write-Log "Total Group Memberships: $($AllGroupMemberships.Count)" -Level INFO
Write-Log "Total Groups: $($AllGroupData.Count)" -Level INFO
Write-Log "Output Directory: $OutputPath" -Level INFO
Write-Log "Log File: $LogFile" -Level INFO
Write-Log "`nScript Completed Successfully!" -Level SUCCESS
Write-Log "========================================" -Level INFO

# Open output directory
Start-Process explorer.exe -ArgumentList $OutputPath
