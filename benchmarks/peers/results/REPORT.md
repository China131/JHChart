# Peer benchmark results

The [method and limitations](../README.md) apply to every table. The results describe the simulator and revisions listed there.

Each cell gives the number of strictly faster JHChart results over the number of comparable cases, followed by the geometric mean of peer time divided by JHChart time. Higher ratios favor JHChart. Each chart and input size carries equal weight within a phase. The fastest peer may differ by metric. Small differences are sensitive to system load.

## Native-scale rendering

The [full table](native.csv) contains 407 library results across 136 comparable workloads. Total time includes submission, forced display and image composition. CPU covers all threads in the process.

| Peer | Phase | Total P50 | Total P95 | Before composition P50 | CPU P50 |
| --- | --- | ---: | ---: | ---: | ---: |
| DGCharts | First render | 40/40 · 2.83× | 40/40 · 2.87× | 40/40 · 5.77× | 40/40 · 2.74× |
| DGCharts | Update | 40/40 · 3.02× | 38/40 · 2.71× | 40/40 · 9.19× | 40/40 · 2.90× |
| DGCharts | Redraw | 40/40 · 4.34× | 37/40 · 3.77× | 40/40 · 108.37× | 40/40 · 4.41× |
| DGCharts | Pan | 2/2 · 12.82× | 2/2 · 11.50× | 2/2 · 21.16× | 2/2 · 12.81× |
| DGCharts | Selection | 2/2 · 24.55× | 2/2 · 20.04× | 2/2 · 79.65× | 2/2 · 24.31× |
| PNChart | First render | 24/24 · 5.92× | 24/24 · 5.65× | 24/24 · 10.45× | 24/24 · 5.66× |
| PNChart | Update | 24/24 · 6.60× | 24/24 · 6.26× | 23/24 · 17.30× | 24/24 · 6.31× |
| PNChart | Redraw | 24/24 · 5.36× | 24/24 · 4.68× | 20/24 · 9.81× | 24/24 · 5.33× |
| ChartView | First render | 25/25 · 18.15× | 25/25 · 16.75× | 25/25 · 62.36× | 25/25 · 18.25× |
| ChartView | Update | 25/25 · 6.94× | 24/25 · 6.03× | 25/25 · 28.22× | 25/25 · 7.02× |
| ChartView | Redraw | 25/25 · 1.99× | 22/25 · 1.84× | 25/25 · 2.47× | 25/25 · 2.01× |
| Fastest peer | First render | 44/44 · 3.01× | 44/44 · 2.90× | 44/44 · 5.98× | 44/44 · 2.92× |
| Fastest peer | Update | 44/44 · 2.85× | 41/44 · 2.55× | 43/44 · 7.48× | 44/44 · 2.78× |
| Fastest peer | Redraw | 44/44 · 2.81× | 38/44 · 2.37× | 40/44 · 8.16× | 44/44 · 2.87× |
| Fastest peer | Pan | 2/2 · 12.82× | 2/2 · 11.50× | 2/2 · 21.16× | 2/2 · 12.81× |
| Fastest peer | Selection | 2/2 · 24.55× | 2/2 · 20.04× | 2/2 · 79.65× | 2/2 · 24.31× |

JHChart took over 5% less time in 135/136 median comparisons. The [per-case comparison](native-comparisons.csv) lists the fastest peer for each metric and the range of median speed ratios across rounds.
It had a lower median total in every round for 135/136 cases.

### Results within 5% or slower

Every row where JHChart took at least 95% of the fastest peer’s median total time appears below.

| Workload | Phase | JHChart (ms) | Peer | Peer (ms) | JHChart time relative to peer |
| --- | --- | ---: | --- | ---: | ---: |
| line 64 | Redraw | 1.795 | ChartView | 1.862 | 96.4% |

## Process memory and layer counts

The table gives medians over matched chart and size pairs. Each pair contributes the maximum recorded process high-water mark and layer count over all phases and rounds. The host and common fixtures contribute to process memory. Layer counts exclude masks and the off-process render server.

| Matched peer | Cases | JHChart peak (MiB) | Peer peak (MiB) | JHChart layers | Peer layers |
| --- | ---: | ---: | ---: | ---: | ---: |
| DGCharts | 40 | 82.2 | 100.5 | 5.0 | 1.0 |
| PNChart | 24 | 79.7 | 92.2 | 3.0 | 161.0 |
| ChartView | 25 | 79.7 | 99.3 | 3.0 | 7.0 |

## Changes since 3aeff51

The [matched pairs](before-after.csv) exclude progress rings. The old revision could not hide all axes and labels or set an explicit stroke budget. These ratios include the effect of those options.

| Phase | Total P50 | CPU P50 |
| --- | ---: | ---: |
| First render | 42/42 · 4.53× | 42/42 · 4.06× |
| Update | 40/42 · 5.32× | 40/42 · 4.84× |
| Redraw | 42/42 · 4.53× | 42/42 · 4.34× |
| Pan | 2/2 · 6.78× | 2/2 · 5.13× |
| Selection | 2/2 · 4.33× | 2/2 · 4.17× |

## Sustained updates

Submission time includes synchronous layout and transaction flush. The peer with the shortest median submission supplies both submission percentiles. Callback rate includes time between ticks, including deferred work and simulator scheduling. See [all callback statistics](live.csv).

| Workload | JHChart callbacks/s | Best peer callbacks/s | JHChart P50/P95 (ms) | Fastest peer P50/P95 (ms) |
| --- | ---: | ---: | ---: | ---: |
| area 1000 | 60.0 | DGCharts 59.3 | 0.40 / 0.55 | DGCharts 6.65 / 7.63 |
| axes 10 | 59.7 | ChartView 59.7 | 0.25 / 0.35 | ChartView 2.57 / 3.20 |
| bar 128 | 60.0 | DGCharts 60.0 | 0.79 / 1.02 | PNChart 1.60 / 2.18 |
| bubble 1000 | 60.0 | DGCharts 10.2 | 11.01 / 13.27 | DGCharts 89.45 / 102.74 |
| candle 500 | 58.4 | DGCharts 41.5 | 8.59 / 18.14 | DGCharts 19.17 / 22.39 |
| curve 128 | 60.0 | ChartView 60.0 | 0.28 / 0.44 | PNChart 3.75 / 4.44 |
| donut 48 | 60.0 | DGCharts 60.0 | 0.98 / 1.34 | DGCharts 6.49 / 9.69 |
| line 64 | 60.0 | ChartView 59.7 | 0.24 / 0.39 | PNChart 2.24 / 2.63 |
| line 1000 | 60.0 | DGCharts 59.0 | 0.42 / 0.64 | DGCharts 4.65 / 5.39 |
| mixed 128 | 60.0 | DGCharts 59.3 | 1.06 / 1.39 | DGCharts 5.23 / 6.93 |
| noisy 1000 | 60.0 | DGCharts 59.7 | 0.45 / 0.58 | DGCharts 9.68 / 11.41 |
| ohlc 80 | 60.0 | DGCharts 60.0 | 0.44 / 0.58 | DGCharts 4.72 / 5.56 |
| pie 8 | 60.0 | PNChart 60.0 | 0.75 / 0.96 | ChartView 1.86 / 2.22 |
| points 256 | 60.0 | ChartView 60.0 | 0.61 / 0.94 | PNChart 7.32 / 9.34 |
| radar 32 | 60.0 | DGCharts 58.7 | 0.23 / 0.31 | DGCharts 11.34 / 15.96 |
| rings 4 | 60.0 | ChartView 60.0 | 0.41 / 0.59 | ChartView 1.31 / 1.85 |
| sampled 100000 | 60.0 | ChartView 12.1 | 10.96 / 12.61 | ChartView 74.20 / 81.73 |
| scatter 1000 | 60.0 | DGCharts 58.7 | 9.03 / 10.52 | DGCharts 11.60 / 15.03 |

JHChart had the lowest median submission time in 18/18 cases. The requested display-link rate was 60 callbacks/s. The callback rate and the time spent submitting a chart measure different parts of the update.

## 2× bitmap export

[All timings](export.csv)

| Peer | Phase | Total P50 | Total P95 | Before composition P50 | CPU P50 |
| --- | --- | ---: | ---: | ---: | ---: |
| DGCharts | First render | 24/24 · 4.29× | 24/24 · 4.31× | 24/24 · 4.67× | 22/24 · 5.52× |
| DGCharts | Update | 24/24 · 5.56× | 24/24 · 4.90× | 24/24 · 8.14× | 22/24 · 7.65× |
| DGCharts | Redraw | 24/24 · 8.34× | 24/24 · 6.99× | 24/24 · 91.21× | 23/24 · 11.25× |
| PNChart | First render | 14/14 · 5.29× | 14/14 · 5.52× | 14/14 · 6.52× | 14/14 · 5.69× |
| PNChart | Update | 14/14 · 6.71× | 14/14 · 5.82× | 13/14 · 12.36× | 14/14 · 7.24× |
| PNChart | Redraw | 14/14 · 6.22× | 14/14 · 5.28× | 12/14 · 9.31× | 13/14 · 7.09× |
| ChartView | First render | 14/14 · 12.26× | 14/14 · 10.70× | 14/14 · 28.34× | 14/14 · 12.40× |
| ChartView | Update | 14/14 · 5.57× | 14/14 · 5.27× | 14/14 · 15.11× | 14/14 · 6.34× |
| ChartView | Redraw | 14/14 · 2.13× | 10/14 · 1.79× | 14/14 · 2.49× | 14/14 · 2.17× |
| Fastest peer | First render | 26/26 · 3.83× | 26/26 · 3.93× | 26/26 · 4.51× | 24/26 · 4.54× |
| Fastest peer | Update | 26/26 · 3.97× | 26/26 · 3.72× | 25/26 · 6.18× | 24/26 · 4.86× |
| Fastest peer | Redraw | 26/26 · 3.50× | 22/26 · 3.01× | 24/26 · 9.60× | 25/26 · 3.76× |

JHChart took over 5% less time in 78/78 median comparisons. The [per-case comparison](export-comparisons.csv) lists the fastest peer for each metric and the range of median speed ratios across rounds.
It had a lower median total in every round for 76/78 cases.

### Results within 5% or slower

Every row where JHChart took at least 95% of the fastest peer’s median total time appears below.

| Workload | Phase | JHChart (ms) | Peer | Peer (ms) | JHChart time relative to peer |
| --- | --- | ---: | --- | ---: | ---: |
| None |  |  |  |  |  |

## Extended features

[All timings](extra.csv)

| Peer | Phase | Total P50 | Total P95 | Before composition P50 | CPU P50 |
| --- | --- | ---: | ---: | ---: | ---: |
| DGCharts | First render | 14/14 · 2.31× | 14/14 · 2.50× | 14/14 · 2.82× | 14/14 · 2.30× |
| DGCharts | Update | 14/14 · 2.25× | 13/14 · 2.13× | 10/14 · 3.16× | 14/14 · 2.25× |
| DGCharts | Redraw | 14/14 · 4.80× | 14/14 · 4.65× | 14/14 · 83.47× | 14/14 · 4.76× |
| PNChart | First render | 4/4 · 2.83× | 4/4 · 2.79× | 4/4 · 1.53× | 4/4 · 2.79× |
| PNChart | Update | 4/4 · 3.13× | 4/4 · 3.14× | 4/4 · 1.69× | 4/4 · 3.07× |
| PNChart | Redraw | 4/4 · 6.49× | 4/4 · 6.28× | 2/4 · 1.28× | 4/4 · 6.39× |
| Fastest peer | First render | 14/14 · 2.31× | 14/14 · 2.50× | 14/14 · 2.76× | 14/14 · 2.30× |
| Fastest peer | Update | 14/14 · 2.25× | 13/14 · 2.13× | 10/14 · 3.13× | 14/14 · 2.25× |
| Fastest peer | Redraw | 14/14 · 4.70× | 14/14 · 4.64× | 12/14 · 27.35× | 14/14 · 4.66× |

JHChart took over 5% less time in 41/42 median comparisons. The [per-case comparison](extra-comparisons.csv) lists the fastest peer for each metric and the range of median speed ratios across rounds.
It had a lower median total in every round for 40/42 cases.

### Results within 5% or slower

Every row where JHChart took at least 95% of the fastest peer’s median total time appears below.

| Workload | Phase | JHChart (ms) | Peer | Peer (ms) | JHChart time relative to peer |
| --- | --- | ---: | --- | ---: | ---: |
| symbols 1000 | First render | 16.540 | DGCharts | 16.985 | 97.4% |

## SwiftUI hosts

[All timings](swiftui.csv)

| Peer | Phase | Total P50 | Total P95 | Before composition P50 | CPU P50 |
| --- | --- | ---: | ---: | ---: | ---: |
| ChartView | First render | 11/11 · 4.49× | 11/11 · 4.74× | 11/11 · 5.63× | 11/11 · 4.48× |
| ChartView | Update | 11/11 · 3.66× | 11/11 · 3.74× | 11/11 · 8.21× | 11/11 · 3.81× |
| ChartView | Redraw | 11/11 · 1.57× | 10/11 · 1.69× | 6/11 · 1.03× | 11/11 · 1.56× |
| Fastest peer | First render | 11/11 · 4.49× | 11/11 · 4.74× | 11/11 · 5.63× | 11/11 · 4.48× |
| Fastest peer | Update | 11/11 · 3.66× | 11/11 · 3.74× | 11/11 · 8.21× | 11/11 · 3.81× |
| Fastest peer | Redraw | 11/11 · 1.57× | 10/11 · 1.69× | 6/11 · 1.03× | 11/11 · 1.56× |

JHChart took over 5% less time in 33/33 median comparisons. The [per-case comparison](swiftui-comparisons.csv) lists the fastest peer for each metric and the range of median speed ratios across rounds.
It had a lower median total in every round for 32/33 cases.

### Results within 5% or slower

Every row where JHChart took at least 95% of the fastest peer’s median total time appears below.

| Workload | Phase | JHChart (ms) | Peer | Peer (ms) | JHChart time relative to peer |
| --- | --- | ---: | --- | ---: | ---: |
| None |  |  |  |  |  |

## Tail latency follow-up

The native runs had 9 cases where JHChart's P95 exceeded the fastest peer's. The follow-up used 33 samples per phase in three independent rotations of the affected chart types and sizes from the published study. Reruns can have different slow cases. The size filter also includes OHLC at 80 samples. These observations are separate from the original 136 comparisons. See [all follow-up timings](tail.csv) and the matched P95 values below.

| Case | Phase | Original JH / peer (ms) | New JH / peer (ms) | Fastest peer in new runs |
| --- | --- | ---: | ---: | --- |
| axes 10 | Redraw | 11.735 / 6.942 | 3.515 / 8.099 | ChartView |
| axes 10 | Update | 12.305 / 8.869 | 3.733 / 10.841 | DGCharts |
| candle 80 | Redraw | 10.124 / 9.779 | 10.160 / 14.328 | DGCharts |
| candle 80 | Update | 16.757 / 14.882 | 9.837 / 16.447 | DGCharts |
| candle 500 | Redraw | 28.722 / 24.815 | 14.770 / 37.553 | DGCharts |
| candle 500 | Update | 32.108 / 25.551 | 19.322 / 51.316 | DGCharts |
| mixed 16 | Redraw | 3.383 / 3.256 | 4.814 / 10.818 | DGCharts |
| multi 96 | Redraw | 3.709 / 3.602 | 3.373 / 4.020 | ChartView |
| ohlc 500 | Redraw | 29.816 / 29.117 | 21.484 / 43.363 | DGCharts |
