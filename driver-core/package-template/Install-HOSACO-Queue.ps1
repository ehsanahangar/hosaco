# Queue creation is intentionally disabled.
# The Windows 11 V4 Add-Printer path has not passed validation.
Write-Host 'Printer queue creation is disabled in this test build.'
Write-Host 'Run HOSACO-ControlCenter.exe for package validation or guarded pen testing.'
Write-Host 'No printer queue was created and no command was sent to the plotter.'
exit 2