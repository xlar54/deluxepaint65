# genbuild.ps1 - emit target/buildstamp.asm with the current build number.
# Build number format: 1.<month><year>.<hour>.<minute>  (24-hour clock)
#   e.g. 2026-06-20 10:37 -> "1.62026.10.37"
# Regenerated on every build.bat run; ovr-about.asm includes the result.
$d = Get-Date
$stamp = '1.{0}{1}.{2:00}.{3:00}' -f $d.Month, $d.Year, $d.Hour, $d.Minute
$lines = @(
    'about_build_str:',
    ('        .text "Build: ' + $stamp + '", 0')
)
Set-Content -Path 'target\buildstamp.asm' -Value $lines -Encoding ascii
