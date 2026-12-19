# World fidelity benchmark

Godot 4.8 stable, Forward+ on Apple M5 Metal, 1920 × 1080 viewport, seed 2062. The presets retain their own internal resolution scales (Low 55%, Medium 86%, High through Cinematic 100%).

Race FPS uses elapsed wall time between frames from GO to finish. The fixed 12 Hz simulation step matches tools/bench.sh and makes route coverage repeatable. These numbers measure rendering throughput during playback. Interactive play, other seeds and other hardware can differ. Wall FPS includes startup and countdown and is sensitive to pipeline compilation. The 95th and 99th percentiles are race frame times in milliseconds.

## Performance follow-up

Three sequential full races for each changed configuration. Each row lists the three individual race averages, followed by the arithmetic means of the three race averages, frame-time percentiles and wall throughput. The previous sweep below has one run per configuration, so small changes may reflect run-to-run variation.

| Course and preset | Race FPS by run | Mean race FPS | p95 ms | p99 ms | Mean wall FPS |
|---|---|---:|---:|---:|---:|
| City Ultra | 50.03, 48.92, 40.90 | 46.62 | 29.30 | 38.74 | 43.34 |
| City Cinematic | 25.34, 25.40, 23.44 | 24.73 | 52.65 | 68.82 | 24.19 |
| Preserve High | 60.72, 54.11, 55.98 | 56.94 | 22.06 | 26.94 | 41.52 |

- City Cinematic cleared the 24 wall FPS target. Its worst frame across the three races was 122 ms, down from 343 ms in the earlier sample. Ultra missed the 45 wall FPS target. Its p99 improved, but p95 increased.
- Ultra and Cinematic keep their original resolution, MSAA sample counts, temporal AA and full-resolution SSR. They skip the extra SMAA pass by default and use fewer soft-shadow samples. Ultra also reduces indirect-light filtering. City uses two SDFGI cascades with a 2 m minimum cell size.
- Preserve batches distant trees by terrain chunk and skips hidden trees and zero-weight terrain detail. It still dips below 60 FPS in the forest and meadow.
- All nine follow-up runs finished without logged errors or warnings. Other courses and presets were not remeasured in this follow-up.

## Previous sweep at 2f164c3

| Course | Preset | Race FPS | p95 ms | p99 ms | GPU mean ms | Wall FPS |
|---|---|---:|---:|---:|---:|---:|
| City | Low | 117.81 | 9.49 | 10.81 | 5.86 | 114.67 |
| City | Medium | 116.51 | 10.09 | 11.28 | 7.49 | 113.14 |
| City | High | 78.43 | 15.23 | 16.53 | 11.79 | 74.94 |
| City | Ultra | 45.57 | 27.77 | 41.61 | 19.97 | 41.77 |
| City | Cinematic | 21.11 | 58.32 | 76.87 | 45.82 | 20.59 |
| Preserve | High | 55.93 | 22.56 | 28.33 | 17.27 | 39.59 |
| Ocean | High | 67.48 | 17.21 | 21.58 | 14.48 | 41.78 |
| Hekla | High | 78.90 | 15.07 | 16.09 | 12.50 | 70.28 |
| Moon | High | 61.34 | 18.87 | 20.97 | 15.98 | 52.98 |
| Orbit | High | 117.60 | 9.65 | 11.04 | 6.52 | 56.76 |

### Original findings

- High averaged over 60 FPS on five of six courses. Only City, Hekla and Orbit kept the 95th percentile under 16.67 ms. The Preserve meadow averaged 49.5 FPS and its forest averaged 50.3 FPS.
- The project’s City benchmark compares three-run mean wall FPS against targets of 110, 90, 70, 45 and 24. In this single sweep, Low through High exceeded those thresholds. Ultra and Cinematic fell short. Cinematic reached 343 ms for its slowest frame. This sweep does not certify a three-run result.
- The table uses repeat runs for Ocean, Hekla, Moon and Preserve after adding the race-only timer. Ocean took 16.8 s to reach the grid on the first run and 10.2 s on the second. Its wall FPS rose from 33.74 to 41.78 while GPU time stayed near 14 ms.
- All ten measured races finished without logged errors or warnings. No comparison against an identical pre-change build was performed.

## Reproduce one row

Replace the stage and preset as needed. Presets 0 through 4 correspond to Low through Cinematic. Run sequentially to avoid competing for GPU time.

```sh
godot --audio-driver Dummy --resolution 1920x1080 --fixed-fps 12 -- --demo --uncapped --verify --preset=2 --stage=ocean --seed=2062
```
