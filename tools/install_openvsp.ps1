# Move contents
Move-Item 'C:\OpenVSP\OpenVSP-3.57.1-win64\*' 'C:\OpenVSP\' -Force
Remove-Item 'C:\OpenVSP\OpenVSP-3.57.1-win64' -Recurse -Force
Remove-Item 'C:\OpenVSP\openvsp.zip' -Force -ErrorAction SilentlyContinue

# Update User PATH
$current = [Environment]::GetEnvironmentVariable('Path', 'User')
if (-not $current.Contains('C:\OpenVSP')) {
    [Environment]::SetEnvironmentVariable('Path', "C:\OpenVSP;$current", 'User')
    Write-Host "C:\OpenVSP added to User PATH"
}
Write-Host "vsp.exe exists: $(Test-Path 'C:\OpenVSP\vsp.exe')"
