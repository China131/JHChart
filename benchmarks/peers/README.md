# JHChart peer benchmarks

[Results](results/REPORT.md) · [Native-scale measurements](results/native.csv) · [Sustained updates](results/live.csv) · [2× exports](results/export.csv) · [Before and after](results/before-after.csv) · [Extended features](results/extra.csv) · [SwiftUI hosts](results/swiftui.csv) · [Feature comparison](FEATURES.md)

This suite compares public chart APIs in one optimized iOS Simulator application. It checks rendered output, records individual samples and reports each supported comparison. The [existing Mac Catalyst suite](../README.md) measures JHChart's own workloads separately.

## Key findings

At native scale the three rotations produced 13,431 timed observations. JHChart had a lower pooled median total time and lower median process CPU time in 136 of 136 operation/size comparisons. In 135 cases it had the lowest median total in every round. The exception was the update of 80 candlesticks. The closest pooled result was a redraw of a 64-point line, 1.795 ms against 1.862 ms. Differences this small can change sign with load.

| Operation | JHChart median wins | Peer time / JHChart time¹ | JHChart P95 wins |
| --- | ---: | ---: | ---: |
| First render | 44/44 | 3.01× | 44/44 |
| Update | 44/44 | 2.85× | 41/44 |
| Redraw | 44/44 | 2.81× | 38/44 |
| Pan | 2/2 | 12.82× | 2/2 |
| Selection | 2/2 | 24.55× | 2/2 |

¹ Geometric mean of the time ratios using the fastest supported peer for each workload. The [full results](results/REPORT.md) also compare with each library individually. A win here includes the final CPU bitmap composition. The [raw phase data](results/native.csv) show when pre-composition work, CPU or tail latency favor a different library.

The earlier JHChart revision had faster median updates for both radar sizes. It reserved a fixed 50 pt margin for labels, leaving a 100 pt chart radius. The new short-label setting expands the radius to 134 pt to match the peers. The [before/after comparison](results/before-after.csv) includes these differences in rendered area. It also includes changes in host load between the historical run and the three current rotations.

### Individual peers at native scale

| Library | Matched operations | JHChart median wins | JHChart P95 wins | Peer median time / JHChart median time |
| --- | ---: | ---: | ---: | ---: |
| DGCharts | 124 | 124 | 119 | 3.52× |
| PNChart | 72 | 72 | 72 | 5.94× |
| ChartView | 75 | 75 | 71 | 6.30× |

The libraries support different workloads. Compare each row directly with JHChart. The ratios are geometric means across matching operations, so these rows cannot rank the peers against one another. A shared workload can appear in several rows. The fastest-peer table above counts it once.

### Workloads outside the native-scale matrix

| Workload | Median wins | P95 wins | See also |
| --- | ---: | ---: | --- |
| 2× bitmap exports | 78/78 | 74/78 | [Export results](results/export-comparisons.csv) |
| Extended styling and composition | 42/42 | 41/42 | [Extended results](results/extra-comparisons.csv) |
| SwiftUI hosting | 33/33 | 32/33 | [SwiftUI results](results/swiftui-comparisons.csv) |

The first export round had two slower redraws, a 1,000-point line and four progress rings. Two more rounds repeated **all** 26 workloads. The pooled medians favored JHChart. Under [sustained updates](results/live.csv) it submitted new data in less time at the median for 18/18 cases. For 500 candles, the display link delivered 58.4 callbacks/s and median submission took 8.59 ms. DGCharts delivered 41.5 callbacks/s and took 19.17 ms.

### Control for host load

The original historical comparison ran the old revision first. Its median one-minute host load at launch was 21.16, compared with 5.72 during the current native runs. We therefore repeated all 42 shared sizes in reverse revision order, with 11 samples per phase and a fresh process per case. The median host loads were much closer, 10.67 for [this checkout](results/control-work.csv.gz) and 10.98 for [3aeff51](results/control-old.csv.gz). Use these [matched results](results/control/before-after.csv) when estimating the change from the previous implementation.

| Phase | Current median wins | Geometric mean of old time / current time |
| --- | ---: | ---: |
| First render | 42/42 | 3.13× |
| Update | 42/42 | 3.55× |
| Redraw | 39/42 | 2.95× |
| Pan | 2/2 | 2.73× |
| Selection | 2/2 | 2.11× |

Redrawing 8-axis and 32-axis radar charts and the 24-group stacked column chart was slower in this control. For the latter, layers fell from 100 to 6 and median update time fell from 27.20 ms to 6.17 ms, while redraw time rose from 4.13 ms to 8.44 ms. The main study found a lower redraw time for that chart. Rendering choices, scheduling and the original feature differences all affect these comparisons.

To repeat the control, use the main build commands below in current/old order. Run `python3 measure.py runs/control-work.csv --baseline --libraries JH --samples 11 --isolate` on the current build, then use `runs/control-old.csv` on the historical build. Both runs skip progress rings. Running these checks separately keeps them out of the peer ranking.

### Results that changed across runs

The independent [tail latency follow-up](results/REPORT.md#tail-latency-follow-up) covered all nine original native P95 losses, with 99 new measurements per phase for each library and size. JHChart's P95 was lower in those nine repeat comparisons. The original P95 count stays at 127/136. A 16-group bar/line redraw changed in the other direction at the median. JHChart took 3.435 ms and ChartView 2.667 ms in the follow-up, versus 2.242 ms and 2.518 ms in the primary study. See [all follow-up cells](results/tail-comparisons.csv).

A second control tested **equal radar radii**. Both revisions used a 50 pt margin and the same fonts, labels, colors and scale. Each cell below pools two isolated runs of 33 samples. Times include bitmap composition.

| Radar axes | First render, old → current | Update, old → current | Redraw, old → current | Layers, old → current |
| --- | ---: | ---: | ---: | ---: |
| 8 | 9.16 → 8.12 ms | 4.05 → 3.87 ms | 3.65 → 3.53 ms | 16 → 16 |
| 32 | 20.25 → 12.16 ms | 7.54 → 9.57 ms | 6.57 → 9.35 ms | 40 → 9 |

At 32 axes, batching labels on one text surface cut setup time and layer count. Repeated bitmap composition was slower. The median pre-composition update took 0.21 ms, down from 0.25 ms. The main radar comparison uses the wider plot shown to users with the new short-label setting.

To reproduce this control, set the `labelMargin` in [Adapters.m](Adapters.m) to 50 instead of 16 for the current build. The historical revision already uses 50. Install the builds in old/current/current/old order, running `python3 measure.py runs/NAME.csv --isolate --kinds radar --libraries JH --samples 33` after each install. The files are [old A](results/radar-old-a.csv.gz), [current A](results/radar-work-a.csv.gz), [current B](results/radar-work-b.csv.gz) and [old B](results/radar-old-b.csv.gz).

## Project selection

GitHub stars were recorded on December 13, 2026 in Asia/Shanghai. The search targeted reusable native iOS chart libraries written in Swift or Objective-C, including SwiftUI. The [search snapshot](results/ranking.json) includes queries, counts, exclusions and close candidates. The ranking covers the projects found by those searches. GitHub search and star counts change over time.

| Rank | GitHub repository | Stars | Pinned revision | Name in raw data |
| ---: | --- | ---: | --- | --- |
| 1 | [ChartsOrg/Charts](https://github.com/ChartsOrg/Charts) | 27,959 | [1bad546](https://github.com/ChartsOrg/Charts/tree/1bad5469f57628782110b05996d4fa00473abf06) | DG, DGCharts |
| 2 | [kevinzhow/PNChart](https://github.com/kevinzhow/PNChart) | 9,622 | [75e54fe](https://github.com/kevinzhow/PNChart/tree/75e54fe69609f3c2e446e6d8ff995977a273098a) | PN, PNChart |
| 3 | [AppPear/ChartView](https://github.com/AppPear/ChartView) | 5,647 | [df0b264](https://github.com/AppPear/ChartView/tree/df0b2641132b916fafe81b0c899014c01c7f98e8) | SU, SwiftUICharts |

JH denotes this checkout. The historical comparison uses [3aeff51](https://github.com/China131/JHChart/tree/3aeff51c63f5b2f2a82e2e63a27613a0d64bfef7). Peer source stays in a separate cache. The demo, CocoaPods target and Swift packages have no dependency on the comparison libraries.

## Environment

- Mac with an Intel Core i7-9750H at 2.60 GHz and 16 GiB RAM, macOS 15.8.3.
- Xcode 26.3 (17C529), iOS Simulator SDK 26.2, iPhone 17 Pro simulator running iOS 26.3.1 (23D8133), x86_64.
- A 390 × 300 pt host in light appearance with a white background. The native-scale target is a 1,170 × 900 px premultiplied BGRA sRGB bitmap. The export target is 780 × 600 px.
- Swift uses `-O -whole-module-optimization`, Objective-C uses `-O2 -fobjc-arc`. All four libraries share the host executable and deployment target. Sanitizers are reserved for separate regression runs.
- The computer also ran other workloads. The [launch log](results/environment.csv) records host load at the start of each process. The historical comparison, native runs, live callbacks, export, extended and hosted runs, P95 follow-up and two revision controls contain 54,324 observations in total, excluding pilots. Library order rotates by case and round. CPU time helps distinguish process work from scheduling delays.

These are simulator measurements. Core Animation's render server, physical GPU, thermal limits and touch-to-display latency require device profiling. In particular, calling `CALayer.render(in:)` forces a CPU bitmap composition that may favor a different representation than normal screen presentation. The live test omits that step during updates.

## Workloads

Each series is generated from the same deterministic sine and cosine wave. The noisy cases add the same bounded sequence. The second series reverses the input. Both A and B arrays, NSNumber values, label strings and the destination bitmap are prepared before timing. Each adapter creates or updates the models needed by the public API inside the measured interval. The exact definitions live in [Peers.swift](Peers.swift), [Adapters.m](Adapters.m) and [measure.py](measure.py).

| Case | Input sizes | Peers | What changes |
| --- | --- | --- | --- |
| line | 64, 1,000, 10,000 | DG, PN, SU | One straight stroke |
| noisy | 1,000, 10,000 | DG, PN, SU | High-frequency input |
| curve | 128, 1,000 | DG, PN, SU | Each library's curved interpolation |
| points | 32, 256 | DG, PN, SU | Line and point symbols |
| axes | 10 | DG, PN, SU | Visible labels, ticks and grid |
| multi | 96, 1,000 | DG, PN, SU | Two overlaid lines |
| area | 96, 1,000 | DG, SU | Translucent fill under the stroke |
| sampled | 10,000, 100,000 | SU | Noisy input with a 1,200-point geometry target |
| bar | 16, 128, 512 | DG, PN, SU | Single vertical series |
| stack, hbar | 24, 128 | DG | Two-part stacks and horizontal bars |
| mixed | 16, 128 | DG, SU | Columns plus a reversed line |
| pie, donut | 8, 48 | DG, PN, plus SU for pie | Solid sectors or a one-third hole |
| radar | 8, 32 | DG, PN | One polygon, spokes and category labels |
| scatter | 128, 1,000, 4,000 | DG, PN | Constant-size points |
| bubble | 96, 1,000 | DG | Relative marker area |
| candle, ohlc | 80, 500 | DG | Identical open, high, low and close inputs |
| interactive | 10,000, 100,000 | DG | Numeric X domain, pan across a quarter-width window and highlight visible values |
| rings | 4, 8 | SU | Full-circle progress tracks |

The native-scale suite has 44 chart/size pairs, 133 supported library configurations and 136 operation/size comparisons. Each pair contributes first render, update and redraw. The two interactive pairs also contribute pan and selection. Unsupported cases stay out of the denominator.

### Extended plots

A separate matrix isolates the cost of additional styling and composition features. Each pair includes first render, update and redraw. The six feature-specific drawing styles and the five-series plot add 14 chart/size pairs.

| Case | Sizes | Peers | Marks |
| --- | --- | --- | --- |
| step | 128, 1,000 | DG | Horizontal then vertical steps |
| dash | 128, 1,000 | DG | A 6 pt stroke followed by a 3 pt gap |
| symbols | 128, 1,000 | DG | Filled triangular scatter symbols |
| signed | 24, 128 | DG | Positive and negative segments of one stack |
| barValues | 12, 36 | DG, PN | Vertical bars with value labels |
| pieValues | 6, 8 | DG, PN | Pie sectors with value labels |
| allmarks | 16, 80 | DG | Bars, bubbles, a line, candles and scatter in one chart |

### SwiftUI hosts

A second matrix passes Swift arrays to both libraries through `UIHostingController` with identical bounds, safe-area handling, transaction settings and update calls. [Hosted.swift](Hosted.swift) uses `JHChartView` presets and includes conversion to UIKit data models. The ChartView implementation uses the same [PeerBody](Peers.swift) as the native-scale matrix. These 11 pairs cover lines with 64 and 1,000 values, noisy and filled lines with 1,000, a curved line with 128, bars with 16 and 128, pie charts with 8 and 48, and progress rings with 4 and 8.

### Equivalence and limitations

- Except for the axes case, the adapters turn off optional axes, labels, legends, point markers, animations and value callouts where the public APIs allow. The line domain is 0–100. Marker styles, axis padding, interpolation, text layout, radar fills and the number of visible labels can still differ. PNChart retains some axis graphics. ChartView uses SwiftUI views inside a real `UIHostingController`.
- Lines have a 2 pt stroke in the single-series and bar/line tests. The older JHChart column overlay has a fixed width of 2.5 pt. The current overlay accepts a custom width in scrolling and animated views as well.
- Bubble area is proportional to the reversed input, with an 8 pt maximum radius. DGCharts scales a bubble relative to a unit on the X axis. The adapter converts the diameter to that axis's units and disables automatic size normalization. Otherwise the 1,000-point case produces almost invisible bubbles. The five-series comparison uses the same draw order, a 2.3 pt line marker radius, 4 pt scatter radius, 72% bar width and 62% candle body width.
- The radar charts share a 0–100 scale, five divisions and 10 pt label fonts. JHChart and DGCharts reserve 16 pt for short labels. PNChart calculates its own inset from the longest label. Its drawing operation clears the background, so the adapter requests a transparent view over the same white host.
- Every engine receives the original samples. JHChart can simplify dense geometry at screen resolution and retain original indexes for interaction. It can also aggregate subpixel financial bars by open, high, low and close. Others have their own geometry rules. Equal input counts do not guarantee identical path vertex counts. Use `sampled` to compare explicit budgets and `noisy` to see the cost of preserving rapid changes.
- ChartView uses `.chartPerformance(.none)` for ordinary line workloads. The separate sampled workload calls `.automatic(threshold: 1200, maxPoints: 1200, simplifyLineStyle: true)`. Reductions and retained extrema differ by design. See the pinned [performance guide](https://github.com/AppPear/ChartView/blob/df0b2641132b916fafe81b0c899014c01c7f98e8/docs/wiki/05-performance-and-large-datasets.md).
- PNChart's [scatter updater](https://github.com/kevinzhow/PNChart/blob/75e54fe69609f3c2e446e6d8ff995977a273098a/PNChart/PNScatterChart.m#L295) only assigns the input. The adapter rebuilds scatter and radar charts. It waits for the asynchronous point loop before inspecting scatter output. The [line updater](https://github.com/kevinzhow/PNChart/blob/75e54fe69609f3c2e446e6d8ff995977a273098a/PNChart/PNLineChart.m#L702) treats a nested array as a layer, so the existing line view receives new data through `strokeChart`. A local subclass of PNPieChart sets its inner radius to zero for a solid pie.
- The baseline lacks several display switches, an explicit sampling budget, proportional donut sizing and full-circle progress rings. Its charts can include extra decoration. The before/after figures include visible feature changes and renderer changes. They do not isolate a single algorithm.
- Pan and selection call public navigation and highlight APIs without synthesizing touches. Gesture recognizer latency is outside their scope. The export test composes into a shared sRGB destination. PNG encoding and filesystem writes are outside the timers.

## What is timed

1. **First render** allocates a new instance after three unmeasured warm-ups. It includes chart construction, submission, layout, drawing and bitmap composition. It excludes app launch and one-time process startup.
2. **Update** alternates B and A on an existing view after four warm-ups, retaining the same controller where supported.
3. **Redraw** invalidates the chart root with the same data after three warm-ups. Vector layers and retained surfaces can remain valid.
4. **Pan and selection** each start with three warm-ups. The visible interval spans 25% of the X domain.
5. **Sustained updates** request 60 callbacks/s using `CADisplayLink`. Eight unrecorded updates precede the measured ticks. Each tick changes the data, lays out the view and flushes the transaction. The following callback supplies the interval and process CPU delta. The report separates callback rate from synchronous submission time. It does not count screenshots as displayed frames. Asynchronous PN scatter is excluded from this loop.

`commit_ms` covers the public API call through layout and transaction flush. It includes settling asynchronous scatter and initial SwiftUI appearance work where needed. `display_ms` forces any remaining backing-store draws. Their sum is the pre-composition time. `composite_ms` clears the destination, renders the layer tree and flushes the bitmap context. `total_ms` includes all three stages. `cpu_ms` uses the process user and system CPU delta from `getrusage`. The process high-water mark includes the app, hosting framework and input fixtures. Compare it only between isolated processes. Layer counts traverse sublayers and exclude masks.

Every timed bitmap is checked outside the timer for visible marks, colored pixels and a full RGB hash. The first frames must be stable. Changing the data must change the image, restoring the input must reproduce the original image, and every redraw must reproduce the last submitted image. Pan and selection must produce multiple distinct images. The live run validates A/B/A before timing and the restored image afterward. These checks detect blank frames and stale output. They cannot establish pixel equivalence between libraries.

Raw latencies stay in the archives, including outliers. Each cell uses the median and nearest-rank P95 of the individual observations. Ratios use the peer's time divided by JHChart's time. A geometric mean gives each input size the same weight. A strict median win can be smaller than scheduler noise. The report also lists all cases within 5% of the fastest peer or slower. The per-case CSV files give the minimum and maximum median ratio across independent rounds, and how often JHChart won. A count of wins is descriptive. Individual observations in the same simulator process share caches and can be correlated.

## Reproduce the study

Use a Mac with Xcode, an available iOS Simulator, Python 3.9 or newer and Git. Run the following in this directory. The build script downloads only the pinned repositories, compiles their sources directly and refuses dirty or unexpected peer checkouts. Set `PEER_CACHE` to change the build cache. Set `PEER_DEVICE` to the UUID of a booted simulator when more than one is running.

```sh
set -e
xcrun simctl list devices booted
export PEER_DEVICE=booted
mkdir -p runs
python3 -B -m unittest discover

# A historical build uses git archive and never changes the working checkout.
bash build.sh 3aeff51
python3 measure.py runs/alignedbase.csv --baseline --libraries JH --samples 11 --isolate --png

bash build.sh
python3 measure.py runs/isolated-a.csv --isolate --samples 11 --round 0 --png
python3 measure.py runs/isolated-b.csv --isolate --samples 11 --round 1
python3 measure.py runs/isolated-c.csv --isolate --samples 11 --round 2
python3 measure.py runs/live-a.csv --live --samples 90 --round 0 --isolate
python3 measure.py runs/live-b.csv --live --samples 90 --round 1 --isolate
python3 measure.py runs/export-a.csv --samples 21 --isolate --export --round 1 \
    --kinds line bar hbar stack mixed scatter pie donut radar noisy points curve axes area rings candle ohlc bubble \
    --sizes 10 16 128 1000 8 24 32 80 4

for round in 0 1 2; do
    python3 measure.py "runs/extended-$round.csv" --extended --samples 11 --isolate --round "$round"
    python3 measure.py "runs/hosted-$round.csv" --swiftui --samples 11 --isolate --round "$round"
done

# Repeat the chart types with higher P95 times separately from the initial samples.
for round in 3 4 5; do
    python3 measure.py "runs/tail-$round.csv" --samples 33 --isolate --round "$round" \
        --kinds axes candle mixed ohlc multi --sizes 10 16 80 96 500
done
for pair in b:2 c:3; do
    python3 measure.py "runs/export-${pair%:*}.csv" --samples 21 --isolate --export --round "${pair#*:}" \
        --kinds line bar hbar stack mixed scatter pie donut radar noisy points curve axes area rings candle ohlc bubble \
        --sizes 10 16 128 1000 8 24 32 80 4
done

python3 -B report.py --runs runs/isolated-*.csv --baseline runs/alignedbase.csv \
    --live runs/live-*.csv --export runs/export-*.csv --extra runs/extended-*.csv \
    --swiftui runs/hosted-*.csv --tail runs/tail-*.csv --out runs/report
```

For a short check, run `python3 measure.py runs/smoke.csv --kinds line pie --sizes 64 8 --samples 5`. Add `--resume` to retry an interrupted run with the same build, options and destination. If CoreSimulator reports a duplicate console FIFO before launching the app, retry with `--resume`. The CSV is written only after the case passes its output checks. A process has a one-hour timeout by default. The full-detail SwiftUI cases can take several minutes each. The demo app has a different bundle identifier and can remain installed.

When using `--png`, find the first image of each phase in the benchmark app's Documents directory.

```sh
xcrun simctl get_app_container "$PEER_DEVICE" org.jhchart.PeerBench data
```

To archive a complete run, execute `python3 -B archive.py runs --out runs/archive`. The script checks all expected cases, sample counts and launch order before compressing the CSVs. It extracts the time and system load for each simulator launch from the logs. Check the exact benchmark and library sources for this study with `shasum -a 256 -c results/SHA256SUMS` from this directory.

Recompute the published results without Xcode using the compressed CSV files. Use the Python standard library to decompress files if a spreadsheet application needs plain CSV.

```sh
python3 -B archive.py results
python3 -B report.py --runs results/isolated-*.csv.gz --baseline results/alignedbase.csv.gz \
    --live results/live-*.csv.gz --export results/export-*.csv.gz --extra results/extended-*.csv.gz \
    --swiftui results/hosted-*.csv.gz --tail results/tail-*.csv.gz --out runs/report
python3 -B summarize.py results/isolated-*.csv.gz --metric total --percentile p95
```

## How rendering changed

- [Lines](../../JHChartDemo/JHChart/JHLineChart.m) reuse grid paths and labels when only the data changes. Dense geometry retains gaps, peaks and source indexes. A display budget can reduce the number of stroke vertices while selections still refer to submitted values.
- [Columns](../../JHChartDemo/JHChart/JHColumnChart.m) use plain rectangles for small static series and batch paths by color for larger plots. Scrolling retains the bounded tile cache. Styled and interactive bars can use separate views.
- [Scatter](../../JHChartDemo/JHChart/JHScatterChart.m) batches compatible marks. Dense circular symbols can use a premultiplied pixel buffer. Overlapping transparent colors preserve input order.
- [Candlesticks](../../JHChartDemo/JHChart/JHFinancialChart.m) retain separate compact price paths when neighboring slots have enough room. Dense views preserve each bucket's OHLC values and draw flat-ended wicks as rectangles. After this change median submission for 500 candles fell from 16.21 ms in the previous study to 8.59 ms in the repeat. Host load also changed between studies.
- [Combined plots](../../JHChartDemo/JHChart/JHCombinedChart.m) compute readout strings and dictionaries on demand. Unlabelled plots reuse a single surface while retaining hit regions and export rows.

The final regression run passed 438 unit tests and 12 UI tests with Undefined Behavior Sanitizer enabled. The same 438 unit tests passed under Address Sanitizer on an iPhone SE (3rd generation) simulator. Release, Swift Package Manager for iOS and Mac Catalyst, CocoaPods metadata validation and static analysis also passed. Use `python3 -B -m unittest discover` here to run the 11 tests of data validation and reporting independently.

## Optimization history

The exploratory archives in [results](results/) retain the observations that informed implementation choices. They have different settings or shorter runs and stay out of the final estimates. The [aligned baseline](results/alignedbase.csv.gz) uses the revised adapter with the original library.

| Archive | Purpose |
| --- | --- |
| `baseline.csv.gz` | Initial four-library survey with seven samples per supported operation. It exposed expensive default labels, dense series geometry and redundant backing surfaces. |
| `iteration-1.csv.gz`, `iteration-2.csv.gz` | Early tests after adding display switches and improving static drawing. The second file covers a subset. |
| `round14.csv.gz` | Match colors, axes and radii more closely. A larger donut exposed the cost of an extra transparency group. |
| `round15.csv.gz` | Trial of bitmap rendering for fixed scatter circles, including a regression at small counts. |
| `round17.csv.gz` | Test of vector sectors and batched circle paths. Batching large ellipse paths remained costly. |
| `round18.csv.gz` | Split modest fixed scatter series from dense series. Test more vector sectors and retain exact index lookup. |
| `round19.csv.gz` | Check premultiplied BGRA circles, joining arcs and separate compact OHLC strokes. |
| `pilot20-*.csv.gz` | Initial full rotations. Reviewing rendered images exposed different bubble sizes, radar radii and label contrast. The repeat study also changes grid caching, compact plots, progress paths and sample access. |
| `pilot30-*.csv.gz` | Full study before the final column and candle changes. JHChart led on median total time in 135 of 136 native comparisons. Redrawing the 16-group mixed chart took 2.89 ms against ChartView's 2.73 ms. Its fixed 2.5 pt line was wider than the peers' 2 pt stroke. The 500-candle workload averaged 51.9 callbacks/s. |
| `alignedbase.csv.gz` | New baseline on the pinned historical JHChart revision with 11 samples per operation and isolated processes. |

The implementation keeps the original data beside reduced drawing geometry. Sampling, compositing and layer allocation depend on the requested appearance and interactions. Preserve the pixel and selection tests when changing these thresholds.
