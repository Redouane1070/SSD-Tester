#Requires -Version 5.1
param([switch]$SelfTest)
$ErrorActionPreference='Stop'
$Expected=[ordered]@{'870 EVO 1TB'=4;'870 EVO 2TB'=8;'870 QVO 8TB'=5}
$Rated=@{'870 EVO 1TB'=600;'870 EVO 2TB'=1200;'870 QVO 8TB'=2880}
function Raw($table,[int]$id){
    $a=$table | Where-Object id -eq $id | Select-Object -First 1
    if($null -ne $a -and $null -ne $a.raw.value){return [decimal]$a.raw.value}
}
function Analyze($j){
    $t=@($j.ata_smart_attributes.table | Where-Object {$null -ne $_})
    $model=[string]$j.model_name
    $serial=([string]$j.serial_number).Trim()
    $key=''
    if($model -match '(?i)^Samsung\s+SSD\s+(870\s+(?:EVO|QVO)\s+[128]TB)\s*$'){$key=$Matches[1].ToUpper()}
    $bytes=$j.user_capacity.bytes
    $capOK=$false
    if($Rated.ContainsKey($key) -and $bytes){
        $n=[int]($key -replace '^.* ([128])TB$','$1')
        $capOK=([math]::Abs(([double]$bytes/1e12)-$n) -lt 0.02)
    }
    $a177=$t | Where-Object id -eq 177 | Select-Object -First 1
    $wear=$null
    if($null -ne $a177.value){$wear=[int]$a177.value}
    $writes=Raw $t 241
    $tbw=$null;$pct=$null;$ratedTB=$null
    if($Rated.ContainsKey($key)){
        $ratedTB=$Rated[$key]
        if($null -ne $writes){
            $tbw=[math]::Round(($writes*512/1000000000000),3)
            $pct=[math]::Round(($writes*512/1000000000000/$ratedTB*100),2)
        }
    }
    $bad=@();$warn=@();$missing=@()
    $bits=$j.smartctl.exit_status
    if($j.smart_status.passed -eq $false){$bad+='SMART FAILED'}
    elseif($j.smart_status.passed -ne $true){$missing+='SMART overall status missing'}
    if($null -eq $bits){$missing+='smartctl status missing'}
    else{
        if($bits -band 7){$missing+='SMART command/data acquisition error (bits 0-2)'}
        if($bits -band 24){$bad+='SMART failure/current threshold exceeded'}
        if($bits -band 32){$warn+='Historical threshold failure'}
        if($bits -band 64){$warn+='ATA error log contains errors'}
        if($bits -band 128){$bad+='SMART self-test log reports failures'}
    }
    if(-not $t.Count){$missing+='No ATA SMART attributes (adapter?)'}
    if(-not $Rated.ContainsKey($key)){$missing+='Not an expected Samsung model'}
    if(-not $capOK){$missing+='Capacity absent/inconsistent'}
    $serialOK=(-not [string]::IsNullOrWhiteSpace($serial) -and $serial -notmatch '^(0+|UNKNOWN|N/A)$')
    if(-not $serialOK){$missing+='Actual SSD serial unavailable'}
    foreach($id in @(5,177,179,181,182,183,187,199,241)){
        if($null -eq (Raw $t $id)){$missing+="Attribute $id missing"}
    }
    if($Rated.ContainsKey($key)){
        foreach($id in @(5,183,187,197,198)){
            $v=Raw $t $id
            if($null -ne $v -and $v -gt 0){$bad+="Media/error attribute $id = $v"}
        }
        foreach($id in @(179,181,182,199)){
            $v=Raw $t $id
            if($null -ne $v -and $v -gt 0){$warn+="Attribute $id = $v"}
        }
        if($null -eq $wear -or $wear -lt 0 -or $wear -gt 100){$missing+='Wear indicator missing/invalid'}
        elseif($wear -le 10){$bad+='Very low normalized wear indicator'}
        elseif($wear -lt 80){$warn+='Wear indicator below 80'}
    }
    foreach($a in $t){
        if($a.when_failed -match '(?i)^now$|failing_now'){$bad+="Attribute $($a.id) currently failing"}
        elseif($a.when_failed -match '(?i)past'){$warn+="Attribute $($a.id) failed previously"}
    }
    if($null -ne $pct -and $pct -ge 100){$warn+='Rated TBW reached/exceeded'}
    elseif($null -ne $pct -and $pct -ge 50){$warn+='At least half of rated TBW consumed'}
    if($null -ne $j.temperature.current -and $j.temperature.current -ge 60){$warn+='Temperature at least 60 C'}
    if($null -eq $j.ata_smart_self_test_log.standard.revision -and $null -eq $j.ata_smart_self_test_log.standard.table){$warn+='Self-test history unavailable'}
    $verdict='GOOD'
    if($bad.Count){$verdict='BAD'}
    elseif($missing.Count){$verdict='UNKNOWN'}
    elseif($warn.Count){$verdict='CAUTION'}
    elseif($wear -ge 95 -and $pct -lt 10){$verdict='EXCELLENT'}
    [pscustomobject][ordered]@{
        Time=(Get-Date -Format 'yyyy-MM-dd HH:mm:ss');Model=$model;Serial=$serial
        InventoryModel=$key;CapacityTB=if($bytes){[math]::Round($bytes/1e12,3)}else{$null}
        InventoryEligible=[bool]($capOK -and $t.Count -gt 0 -and $serialOK)
        Verdict=$verdict;SMART=$j.smart_status.passed;Wear177=$wear
        WrittenTB=$tbw;RatedTBW=$ratedTB;RatedUsedPct=$pct
        PowerOnHours=$j.power_on_time.hours;PowerCycles=$j.power_cycle_count;TempC=$j.temperature.current
        Firmware=$j.firmware_version;Reallocated5=(Raw $t 5);Reserve179=(Raw $t 179)
        ProgramFail181=(Raw $t 181);EraseFail182=(Raw $t 182);BadBlocks183=(Raw $t 183)
        Uncorrectable187=(Raw $t 187);ECC195=(Raw $t 195);CRC199=(Raw $t 199)
        SelfTest='Not run';Notes=(@($bad)+@($missing)+@($warn) -join '; ')
        Device='';BridgeMode='';RawFile=''
    }
}
if($SelfTest){
    function Fixture {
        [pscustomobject]@{
            model_name='Samsung SSD 870 QVO 8TB';serial_number='SYNTHETIC123';user_capacity=@{bytes=8001563222016}
            smart_status=@{passed=$true};smartctl=@{exit_status=0}
            ata_smart_attributes=@{table=@(foreach($n in @(5,177,179,181,182,183,187,199,241)){[pscustomobject]@{id=$n;value=100;raw=[pscustomobject]@{value=0};when_failed=''}})}
            ata_smart_self_test_log=@{standard=@{revision=1}}
        }
    }
    $x=Fixture;if((Analyze $x).Verdict -ne 'EXCELLENT'){throw 'Healthy fixture failed'}
    $x=Fixture;($x.ata_smart_attributes.table | Where-Object id -eq 187).raw.value=1
    if((Analyze $x).Verdict -ne 'BAD'){throw 'Media error fixture failed'}
    $x=Fixture;$x.ata_smart_attributes.table=@()
    if((Analyze $x).Verdict -ne 'UNKNOWN'){throw 'Missing attributes fixture failed'}
    $x=Fixture;($x.ata_smart_attributes.table | Where-Object id -eq 199).raw.value=1
    if((Analyze $x).Verdict -ne 'CAUTION'){throw 'CRC fixture failed'}
    $x=Fixture;($x.ata_smart_attributes.table | Where-Object id -eq 241).raw.value=5625000000000
    if((Analyze $x).RatedUsedPct -ne 100){throw 'TBW calculation failed'}
    $x=Fixture;$x.smartctl.exit_status=4
    if((Analyze $x).Verdict -ne 'UNKNOWN'){throw 'Partial data fixture failed'}
    Write-Host '6 synthetic tests passed.' -ForegroundColor Green
    return
}
$principal=New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
if(-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)){throw 'Run START.bat and accept administrator access.'}
$paths=@((Join-Path $PSScriptRoot 'tools\smartctl.exe'))
foreach($p in @($env:ProgramFiles,[Environment]::GetEnvironmentVariable('ProgramFiles(x86)'))){
    if($p){$paths+=(Join-Path $p 'smartmontools\bin\smartctl.exe');$paths+=(Join-Path $p 'smartmontools\smartctl.exe')}
}
$cmd=Get-Command smartctl.exe -ErrorAction SilentlyContinue
if($cmd){$paths+=$cmd.Source}
$smart=$paths | Where-Object {Test-Path -LiteralPath $_ -PathType Leaf} | Select-Object -First 1
if(-not $smart){throw 'smartctl.exe not found. Run SETUP.bat.'}
$session=Join-Path $PSScriptRoot ('Results\'+(Get-Date -Format 'yyyyMMdd-HHmmss')+'-'+$PID)
$rawDir=Join-Path $session 'raw-smart'
New-Item -ItemType Directory -Path $rawDir -Force | Out-Null
$script:attempt=0
$script:rows=New-Object System.Collections.ArrayList
function Invoke-Smart([string[]]$Arguments,[int]$Timeout=12){
    $script:attempt++
    $base=Join-Path $rawDir ('attempt-{0:D4}' -f $script:attempt)
    $out=$base+'.json';$err=$base+'.stderr.txt'
    $p=Start-Process -FilePath $smart -ArgumentList $Arguments -NoNewWindow -PassThru -RedirectStandardOutput $out -RedirectStandardError $err
    $timedOut=-not $p.WaitForExit($Timeout*1000)
    if($timedOut){try{$p.Kill();[void]$p.WaitForExit(2000)}catch{}}
    $j=$null
    if(-not $timedOut){try{$j=Get-Content -LiteralPath $out -Raw | ConvertFrom-Json}catch{}}
    [pscustomobject]@{Json=$j;File=$out;TimedOut=$timedOut}
}
function Get-Eligible {
    @(Get-Disk | Where-Object {$_.BusType -eq 'USB' -and -not $_.IsBoot -and -not $_.IsSystem -and $_.Number -notin $baseline})
}
function Is-Eligible([int]$Number){return (@(Get-Eligible | Where-Object Number -eq $Number).Count -eq 1)}
function Read-Drive([int]$Number){
    $device="/dev/pd$Number";$best=$null
    foreach($mode in @('auto','sat','sat,12','sat,16')){
        if(-not (Is-Eligible $Number)){break}
        Write-Host "Reading disk $Number ($mode)..."
        $r=Invoke-Smart @('-a','-j','-d',$mode,$device)
        if($r.TimedOut){Write-Host 'Timed out.' -ForegroundColor Yellow;continue}
        if($r.Json){
            $r | Add-Member -NotePropertyName Mode -NotePropertyValue $mode
            if($null -eq $best){$best=$r}
            if($r.Json.ata_smart_attributes.table -and $r.Json.model_name -and $r.Json.serial_number){
                $best=$r
                if(($r.Json.smartctl.exit_status -band 7) -eq 0){break}
            }
        }
    }
    if(-not $best){$best=[pscustomobject]@{Json=$null;Mode='none';File=''}}
    return $best
}
function Save-Reports {
    $script:rows | Export-Csv -LiteralPath (Join-Path $session 'inventory.csv') -NoTypeInformation -Encoding UTF8
    $style='<style>body{font-family:Segoe UI,Arial;margin:24px}table{border-collapse:collapse;font-size:12px}th,td{border:1px solid #bbb;padding:6px;vertical-align:top}th{background:#eee}</style>'
    $script:rows | Select-Object Time,Model,Serial,Verdict,CapacityTB,Wear177,WrittenTB,RatedUsedPct,PowerOnHours,TempC,SelfTest,Notes,RawFile | ConvertTo-Html -Title 'SSD inspection' -Head $style -PreContent '<h1>SSD inspection</h1><p>Preliminary SMART screening only. See CSV for all metrics.</p>' | Set-Content -LiteralPath (Join-Path $session 'summary.html') -Encoding UTF8
}
function Store($row){
    if($row.InventoryEligible){
        for($i=0;$i -lt $script:rows.Count;$i++){
            if($script:rows[$i].InventoryEligible -and $script:rows[$i].Serial -eq $row.Serial){
                Write-Host 'Existing serial: updating report, not counting twice.' -ForegroundColor Yellow
                $script:rows[$i]=$row;Save-Reports;return
            }
        }
    }
    [void]$script:rows.Add($row);Save-Reports
}
function Show($row){
    $color=switch($row.Verdict){'EXCELLENT'{'Green'};'GOOD'{'Green'};'CAUTION'{'Yellow'};'BAD'{'Red'};default{'Gray'}}
    Write-Host ('='*65)
    Write-Host "$($row.Verdict) | $($row.Model) | $($row.Serial)" -ForegroundColor $color
    $row | Select-Object CapacityTB,Wear177,WrittenTB,RatedTBW,RatedUsedPct,PowerOnHours,PowerCycles,TempC,Firmware,SMART,Reallocated5,Reserve179,ProgramFail181,EraseFail182,BadBlocks183,Uncorrectable187,ECC195,CRC199,SelfTest,Notes | Format-List | Out-Host
    $verified=@($script:rows | Where-Object InventoryEligible -eq $true)
    Write-Host "Inventory: $($verified.Count)/17 identified SSDs"
    foreach($k in $Expected.Keys){$n=@($verified | Where-Object InventoryModel -eq $k).Count;Write-Host "  $k : $n / $($Expected[$k])"}
    foreach($v in @('EXCELLENT','GOOD','CAUTION','BAD','UNKNOWN')){Write-Host "  $v : $(@($script:rows | Where-Object Verdict -eq $v).Count)"}
    Write-Host "Reports: $session"
}
function Last-Test($j){
    $e=$j.ata_smart_self_test_log.standard.table | Select-Object -First 1
    if($e){return ($e | ConvertTo-Json -Depth 10 -Compress)}
    return ''
}
function Short-Test([int]$Number,$before,$row){
    if(-not $row.InventoryEligible){Write-Host 'Cannot confirm SSD identity; short test refused.';return $row}
    if((Read-Host 'Seller permits drive-internal short self-test? Type YES') -cne 'YES'){return $row}
    if(-not (Is-Eligible $Number)){return $row}
    $device="/dev/pd$Number";$mode=$before.Mode
    $check=Invoke-Smart @('-i','-j','-d',$mode,$device)
    if($check.Json.serial_number -ne $row.Serial){Write-Host 'Drive identity changed; aborted.';return $row}
    $old=Last-Test $before.Json
    $start=Invoke-Smart @('-t','short','-j','-d',$mode,$device)
    if($null -eq $start.Json -or ($start.Json.smartctl.exit_status -band 7)){
        $row.SelfTest='Start unsupported or failed';return $row
    }
    Write-Host 'Short test running. Do not disconnect. Polling up to 5 minutes.'
    $until=(Get-Date).AddMinutes(5)
    while((Get-Date) -lt $until){
        Start-Sleep -Seconds 10
        if(-not (Is-Eligible $Number)){$row.SelfTest='Disconnected';return $row}
        $r=Invoke-Smart @('-a','-j','-d',$mode,$device)
        if($r.Json.serial_number -ne $row.Serial){$row.SelfTest='Identity changed or read failed';return $row}
        $status=$r.Json.ata_smart_data.self_test.status.value
        if($null -ne $status -and ($status -band 240) -eq 240){Write-Host 'In progress...';continue}
        $new=Last-Test $r.Json
        if($new -and $new -ne $old){
            $latest=$r.Json.ata_smart_self_test_log.standard.table | Select-Object -First 1
            $result=Analyze $r.Json
            $result.Device=$device;$result.BridgeMode=$mode;$result.RawFile=$r.File
            $result.SelfTest=[string]$latest.status.string
            if($latest.status.passed -eq $true -and $latest.type.string -match 'Short'){$result.SelfTest='Short test passed'}
            elseif($latest.status.passed -eq $false){$result.Verdict='BAD';$result.Notes+='; New self-test failed'}
            else{$result.SelfTest='New entry; completion not verified';if($result.Verdict -in @('GOOD','EXCELLENT')){$result.Verdict='CAUTION'}}
            return $result
        }
    }
    $row.SelfTest='Completion not verified; check drive before disconnecting'
    if($row.Verdict -in @('GOOD','EXCELLENT')){$row.Verdict='CAUTION'}
    return $row
}
Write-Host 'SSD AUCTION TESTER - Quick read-only SMART screening' -ForegroundColor Cyan
Write-Host "smartctl: $smart"
Write-Host 'Disconnect adapter and removable disks now. Keep the tool on internal disk.'
[void](Read-Host 'Press Enter when disconnected')
$baseline=@(Get-Disk | ForEach-Object Number)
Write-Host "Protected startup disk numbers: $($baseline -join ', ')"
Write-Host 'Connect ONE USB SATA SSD. Press Q to finish.'
$seen=@()
while($true){
    if([Console]::KeyAvailable){$key=[Console]::ReadKey($true).KeyChar;if($key -eq 'q'){break}}
    $current=@(Get-Eligible)
    $seen=@($seen | Where-Object {$_ -in @($current | ForEach-Object Number)})
    $new=@($current | Where-Object {$_.Number -notin $seen})
    if(-not $new.Count){Start-Sleep -Milliseconds 700;continue}
    if($new.Count -gt 1){
        $new | Select-Object Number,FriendlyName,SerialNumber,Size | Format-Table | Out-Host
        $selection=Read-Host 'Choose disk number or Q to finish'
        if($selection -eq 'q'){break}
        if($selection -notmatch '^\d+$'){continue}
        $d=$new | Where-Object Number -eq ([int]$selection) | Select-Object -First 1
        if(-not $d){continue}
    }else{$d=$new[0]}
    $number=[int]$d.Number
    if(-not (Is-Eligible $number)){continue}
    $seen+=$number
    $read=Read-Drive $number
    $row=Analyze $read.Json
    $row.Device="/dev/pd$number";$row.BridgeMode=$read.Mode;$row.RawFile=$read.File
    if(-not $row.Model){$row.Model="Unidentified USB disk $number"}
    Store $row;Show $row
    Write-Host 'Disconnect safely and wait until Windows removes disk, then connect next SSD.'
    Write-Host 'S = optional short self-test; R = retry; Q = finish.'
    $finished=$false
    while(Is-Eligible $number){
        if([Console]::KeyAvailable){
            $k=[Console]::ReadKey($true).KeyChar
            if($k -eq 'q'){$finished=$true;break}
            if($k -eq 'r'){$seen=@($seen | Where-Object {$_ -ne $number});break}
            if($k -eq 's'){$row=Short-Test $number $read $row;Store $row;Show $row;Write-Host 'Disconnect when safe; R to retry; Q to finish.'}
        }
        Start-Sleep -Milliseconds 400
    }
    if($finished){break}
    if(-not (Is-Eligible $number)){$seen=@($seen | Where-Object {$_ -ne $number});Write-Host 'Removed. Ready for next SSD.'}
}
Write-Host "Finished. Reports: $session" -ForegroundColor Cyan
