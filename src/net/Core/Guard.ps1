# Called only from background workers. No payload in arguments or temporary files.
function Invoke-CoreviaModule([string]$Task,$Payload,[ValidateRange(1,180)][int]$Seconds=30){
    $start=[Diagnostics.ProcessStartInfo]::new()
    $binary=if($PSVersionTable.PSEdition -eq 'Desktop'){'powershell.exe'}else{'pwsh.exe'}
    $start.FileName=Join-Path $PSHOME $binary
    $start.Arguments='-NoLogo -NoProfile -NonInteractive -STA -File "'+(Join-Path $PSScriptRoot 'ModuleHost.ps1')+'"'
    $start.UseShellExecute=$false
    $start.CreateNoWindow=$true
    $start.RedirectStandardInput=$true
    $start.RedirectStandardOutput=$true
    $start.RedirectStandardError=$true
    $proc=[Diagnostics.Process]::new()
    $proc.StartInfo=$start
    $started=$false
    try{
        $json=ConvertTo-Json -InputObject @{Task=$Task;Data=$Payload} -Compress -Depth 7
        $line=[Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($json))
        $started=$proc.Start()
        $watch=[Diagnostics.Stopwatch]::StartNew()
        $outTask=$proc.StandardOutput.ReadToEndAsync()
        $errTask=$proc.StandardError.ReadToEndAsync()
        $proc.StandardInput.AutoFlush=$true
        $write=$proc.StandardInput.WriteLineAsync($line)
        while(!$proc.WaitForExit(100)){
            if($watch.Elapsed.TotalSeconds -ge $Seconds){throw "Modulul $Task nu răspunde. A fost oprit după $Seconds s."}
        }
        if($proc.ExitCode -ne 0){throw "Modulul $Task s-a închis neașteptat (cod $($proc.ExitCode)). Poți reîncerca."}
        if(!$outTask.Wait(2000) -or $write.IsFaulted){throw "Comunicare întreruptă cu modulul $Task."}
        try{
            $result=([Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($outTask.Result))) | ConvertFrom-Json -ErrorAction Stop
            if($result.Ok -isnot [bool]){throw 'format'}
        }catch{throw "Răspuns invalid de la modulul $Task."}
        if(!$result.Ok){throw $result.Message}
        $result.Value
    }finally{
        if($started -and !$proc.HasExited){
            try{$proc.Kill();[void]$proc.WaitForExit(1500)}catch{}
        }
        $proc.Dispose()
    }
}
