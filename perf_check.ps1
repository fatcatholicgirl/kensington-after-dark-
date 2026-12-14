param([string]$tag = 'x')
$g = 'E:\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64.exe'; Set-Location 'E:\UnderTheEl_v2'; $res = @()
$runs = @(@('ka','--at=207.4,-143.8,-54.6','--perftest=25','--god'), @('dense_k050','--at=652.0,-7.8,-144.7,0.2','--perftest=30','--demo=stronghold'))
foreach ($s in $runs) { Remove-Item 'E:\UnderTheEl_v2\shots\perf_open.json' -ErrorAction SilentlyContinue
  $p = Start-Process -FilePath $g -ArgumentList @('--path','E:\UnderTheEl_v2','--rendering-driver','opengl3','--resolution','1280x720','res://game.tscn','--','--mode=open',$s[1],$s[2],$s[3],'--novsync') -PassThru -Wait
  $j = Get-Content 'E:\UnderTheEl_v2\shots\perf_open.json' -Raw | ConvertFrom-Json; Copy-Item 'E:\UnderTheEl_v2\shots\perf_open.json' "E:\UnderTheEl_v2\shots\perf_$($tag)_$($s[0]).json" -Force
  $sc = $j.script_ms_per_frame
  $res += [pscustomobject]@{spot=$s[0]; fps=[math]::Round($j.fps_avg,1); p50=[math]::Round($j.frame_ms.p50,1); p95=[math]::Round($j.frame_ms.p95,1); max=[math]::Round($j.frame_ms.max,1); draws=$j.draw_calls; prims=$j.primitives; npcs=$j.npcs; kills=$j.kills; gpu=[math]::Round($j.gpu_ms,1); rcpu=[math]::Round($j.render_cpu_ms,1); phys=[math]::Round($j.physics_ms,1); proc=[math]::Round($j.process_ms,1); actor=$sc.actor; npc=$sc.npc_phys; lvl=$sc.level; hud=$sc.hud_draw} }
$res | Format-Table -AutoSize | Out-String -Width 250
"cpu=" + (Get-CimInstance Win32_Processor).LoadPercentage + " cmd5972=" + ((Get-Process -Id 5972 -ErrorAction SilentlyContinue).CPU)
'DONE'
