Add-Type -AssemblyName System.Speech
$lines = Get-Content -Encoding UTF8 "$PSScriptRoot\voice.txt" | Where-Object { $_.Trim() }
$s = New-Object System.Speech.Synthesis.SpeechSynthesizer
$s.SelectVoice("Microsoft Heami Desktop")
$i = 0
foreach ($l in $lines) {
  $i++
  $s.Rate = 2
  $s.SetOutputToWaveFile("$PSScriptRoot\out\voice$i.wav")
  $s.Speak($l)
}
$s.Dispose()
