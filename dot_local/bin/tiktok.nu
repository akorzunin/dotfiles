#!/usr/bin/env nu

def online-serial [addr: string] {
  adb devices
  | lines
  | parse "{serial}\t{state}"
  | where state == "device"
  | get serial
  | where { |s| $s | str starts-with $"($addr):" }
  | get -o 0
}

def find-device [addr: string, portrange: string] {
  let serial = (online-serial $addr)
  if $serial != null {
    return $serial
  }

  print 'Scanning ports for adb'
  print $"rustscan ($portrange) ($addr)"
  let out = (rustscan -r $portrange --scan-order random -a $addr -g -t 400)
  print $out
  let ports = ($out | parse $"($addr) -> [{port}]" | get port | split row "," | str trim)
  for p in ($ports | where $it != "") {
    let user_input = (input --default Y $"Connect to port ($p)? \(Y/n)")
    if ($user_input | str trim | str lowercase | str starts-with "n") {
      continue
    }
    let result = (adb connect $"($addr):($p)" | complete)
    print -n $result.stdout $result.stderr
    let connected = (online-serial $addr)
    if $connected != null {
      return $connected
    }
  }
}

def main [
  --addr (-a): string = "192.168.1.126"
  --portrange (-r): string = "33000-47000"
] {
  let serial = (find-device $addr $portrange)
  if $serial == null {
    print -e $"No online ADB device at ($addr)"
    return
  }
  scrcpy -s $serial --no-video --audio-buffer=400
}
