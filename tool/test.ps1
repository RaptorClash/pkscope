$ErrorActionPreference = "Stop"
python "$PSScriptRoot\test_cached.py" @args
exit $LASTEXITCODE
