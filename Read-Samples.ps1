#Requires -Version 5.1
param([Parameter(Mandatory=$true)][int]$Number,[Parameter(Mandatory=$true)][long]$ExpectedBytes)
$ErrorActionPreference='Stop'
# Separate process: parent enforces a deadline even if a USB read stalls.
$result=[ordered]@{Status='UNAVAILABLE';SamplesPassed=0;SamplesTotal=16;MiBRead=0;MBps=$null;MaxLatencyMs=$null;Error=''}
$handle=$null
try {
    $d=Get-Disk -Number $Number
    if($d.BusType -ne 'USB' -or $d.IsBoot -or $d.IsSystem -or [long]$d.Size -ne $ExpectedBytes){throw 'Disk eligibility or size changed'}
    $sector=[long]$d.LogicalSectorSize
    if($sector -le 0 -or $sector -gt 65536 -or (16MB % $sector) -ne 0){throw 'Unsupported logical sector size'}
    $chunk=[int](16MB)
    $last=[long]($ExpectedBytes-$chunk)
    if($last -lt 0){throw 'Disk too small'}
    $last-=$last % $sector
    Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
using Microsoft.Win32.SafeHandles;
public static class AuctionRawRead {
    [DllImport("kernel32.dll", CharSet=CharSet.Unicode, SetLastError=true)]
    public static extern SafeFileHandle CreateFile(string path, uint access, uint share, IntPtr security, uint disposition, uint flags, IntPtr template);
    [DllImport("kernel32.dll", SetLastError=true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    public static extern bool SetFilePointerEx(SafeFileHandle h, long distance, out long position, uint method);
    [DllImport("kernel32.dll", SetLastError=true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    public static extern bool ReadFile(SafeFileHandle h, [Out] byte[] buffer, uint count, out uint read, IntPtr overlapped);
}
'@
    # GENERIC_READ only, shared read/write, OPEN_EXISTING. No write APIs.
    $handle=[AuctionRawRead]::CreateFile("\\.\PhysicalDrive$Number",[uint32]2147483648,[uint32]3,[IntPtr]::Zero,[uint32]3,[uint32]0,[IntPtr]::Zero)
    if($handle.IsInvalid){throw ("Read-only open failed; Win32 error "+[Runtime.InteropServices.Marshal]::GetLastWin32Error())}
    $buffer=New-Object byte[] $chunk
    $clock=[Diagnostics.Stopwatch]::StartNew()
    $maxMs=0.0
    for($i=0;$i -lt 16;$i++){
        $offset=[long][math]::Floor(([decimal]$last*$i/15))
        $offset-=$offset % $sector
        [long]$position=0
        [uint32]$got=0
        $sample=[Diagnostics.Stopwatch]::StartNew()
        if(-not [AuctionRawRead]::SetFilePointerEx($handle,$offset,[ref]$position,0)){
            $result.Status='READ ERROR';throw ("Seek failed at $offset; Win32 error "+[Runtime.InteropServices.Marshal]::GetLastWin32Error())
        }
        if(-not [AuctionRawRead]::ReadFile($handle,$buffer,[uint32]$chunk,[ref]$got,[IntPtr]::Zero)){
            $result.Status='READ ERROR';throw ("Read failed at $offset; Win32 error "+[Runtime.InteropServices.Marshal]::GetLastWin32Error())
        }
        if($got -ne $chunk){$result.Status='READ ERROR';throw "Short read at $offset ($got bytes)"}
        $sample.Stop()
        $maxMs=[math]::Max($maxMs,$sample.Elapsed.TotalMilliseconds)
        $result.SamplesPassed++
        $result.MiBRead+=$chunk/1MB
        $result.MaxLatencyMs=[math]::Round($maxMs,1)
    }
    $clock.Stop()
    $result.MBps=[math]::Round(($result.MiBRead*1MB/1000000)/[math]::Max(0.001,$clock.Elapsed.TotalSeconds),1)
    $result.Status='PASS'
}catch{
    $result.Error=$_.Exception.Message
}finally{
    if($handle){$handle.Dispose()}
}
# Never persist or display bytes read from the SSD.
[pscustomobject]$result | ConvertTo-Json -Compress
