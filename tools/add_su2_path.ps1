$current = [Environment]::GetEnvironmentVariable('Path', 'User')
if (-not $current.Contains('C:\SU2\bin')) {
    [Environment]::SetEnvironmentVariable('Path', "C:\SU2\bin;$current", 'User')
    Write-Host "C:\SU2\bin added to User PATH"
} else {
    Write-Host "C:\SU2\bin already in User PATH"
}
