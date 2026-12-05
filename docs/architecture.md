# Architecture

Reading sources have their own docs: [cpu-readings.md](cpu-readings.md),
[hardware-readings.md](hardware-readings.md).

## At a glance

- **AppKit and Swift, with one C file.** No dependencies, no Xcode project.
- **Universal** (x86_64 and arm64), macOS 11 and later. Intel Macs are read in full; Apple
  Silicon so far only for each CPU's clock.
- **One reading a second.** CPU readings come from powermetrics or the kernel. The app reads the
  GPUs, the SMC and macOS's own figures itself.
- **`AppDelegate` feeds everything on the main thread:** the window, the menu bar item and any
  recording.

```mermaid
flowchart LR
  subgraph cpu["CPU readings, one source at a time"]
    PM["powermetrics<br/>root, through the admin prompt"]
    K["Kernel diagnostic call<br/>experimental, no password"]
  end
  PM -- "plist documents<br/>over a named pipe" --> RS["Monitor.readStream<br/>powermetrics thread"]
  K -- "a call every 10 ms" --> KS["KernelSampler<br/>its own queue"]
  RS -- "MonitorEvent" --> H
  KS -- "MonitorEvent" --> H
  SMC["SMC<br/>core temperatures"] --> H
  H["AppDelegate.handle<br/>main thread"] --> D["Dashboard<br/>CPU card"]
  H --> MB["Menu bar item"]
  H -- "CPU sample and<br/>GPU readings ≤ 2 s old" --> R["Recorder<br/>its own queue"]
  G["GPU drivers, I/O Registry<br/>IOReport busy counters"] --> T["GPU timer, 1 s<br/>main thread"]
  SMC -. "an NVIDIA GPU's temperature<br/>and power, on listed models" .-> T
  T --> DG["Dashboard<br/>GPU card"]
  T -. "only while no CPU<br/>sample for 2 s" .-> R
  R --> CSV["CSV file<br/>or standard output"]
```

## Layout

| Path | What it holds |
|---|---|
| `Sources/PowerGauge/` | The app (below) |
| `Sources/CDiag/` | The kernel call for the kernel readings, in C, since Swift has no inline assembly |
| `Resources/` | `Info.plist`, and the icon's Icon Composer source with its compiled `Assets.car` and `AppIcon.icns` |
| `scripts/` | Building, testing, the throttle survey, and `make-icon.sh`, which needs Xcode 26 |
| `Tests/` | powermetrics samples, throttle surveys, expected outputs and root-script checks |
| `docs/` | These docs, and the README's screenshots in `images/` |
| `.github/` | Issue templates, the build workflow and the release notes |
| `Package.swift` | For editors and `swift build`; the app itself comes from `scripts/build.sh` |

| `Sources/PowerGauge/` | What it holds |
|---|---|
| `App/` | `main`, the `--help` text (`Usage`), and `AppDelegate` with an extension for each part of the app |
| `Monitoring/` | Starting and stopping the readings, and one second's sample |
| `Platform/` | The `Platform` protocol, what differs from one processor family to another, and choosing this Mac's (`PlatformChoice`) |
| `Intel/` | Intel Macs: `IntelPlatform`, its powermetrics parser, limits and limit bits by processor generation, and the experimental kernel readings (`Intel/Kernel/`) |
| `AppleSilicon/` | Macs with Apple Silicon: `AppleSiliconPlatform`, its powermetrics parser and recording; the limits are unknown until a survey settles them |
| `Powermetrics/` | The script that runs powermetrics as root, and splitting its stream into documents |
| `Hardware/` | What macOS reports without privileges, the SMC, and the GPUs |
| `Limits/` | What is limiting the CPU and of what kind, as every platform reports it |
| `Recording/` | The CSV recording |
| `Report/` | The diagnostic report |
| `Views/` | The dashboard, its cards and their chart rows |
| `TestModes/` | The test modes `scripts/test.sh` runs, and the made-up hardware they use |
| `Units.swift` | Unit conversions |

## Platforms

Everything about the readings that depends on the processor family is behind one protocol,
`Platform` (`Platform/Platform.swift`). Code that every family shares asks its platform, and
never checks which family it is on. Each family's code lives in its own folder and doesn't use
another's; the app builds as one module, so that is a convention the compiler doesn't enforce.
Intel Macs are `IntelPlatform` (`Intel/`), and Macs with Apple Silicon `AppleSiliconPlatform`
(`AppleSilicon/`). The latter reads powermetrics' clusters, power, GPU and thermal pressure, and
the SMC's temperatures and fans by its chip's keys (`AppleSiliconSensors`), and records them under
a header of its own. Its window rows plot the CPUs' power and the hottest core, and it reports
the limits as unknown.

| Requirement | Runs on | What it does |
|---|---|---|
| `powermetricsArguments` | Main | The sets of arguments the root script tries in turn |
| `parse(_:)` | powermetrics thread | Reads one plist document as a `Sample` |
| `macOSLimits()` | powermetrics thread | Reads macOS's limits beside each sample |
| `addSensorReadings(to:)` | Main | Adds what is read beside each sample, such as the SMC's core temperatures |
| `integratedGPUTemperatureKeys` | Main | The SMC keys of the integrated GPU's temperature, which `GPU.findAll` hands to it |
| `limits(of:macOS:)` | Main | Works out what is limiting the CPU |
| `makeCPURows(machine:gpus:)` | Main | Makes the CPU card's rows that differ by family (`CPURows`): power and temperature, the notes beside the frequency and temperature rows, and why a line is empty |
| `recordingColumns`, `recordingCells(_:)` | Main, recorder queue | A CPU sample's CSV columns and cells |
| `statusLines(_:limits:)` | Main | The menu bar menu's lines about the CPU |
| `reportPowerManagementLines()`, `reportReadingsLines(source:kernelProblem:)` | Main | The diagnostic report's lines about the processor |

- **Chosen from the Mac, not the slice:** `PlatformChoice.thisMac()` picks Apple Silicon wherever
  `hw.optional.arm64` reads 1, which it does under Rosetta too, where powermetrics is still Apple
  Silicon's. `PlatformChoice` is the one place in shared code that names each family.
- **One platform per run:** `main.swift` passes `PlatformChoice.fromCommandLine()` to
  `AppDelegate.init(platform:)`, which hands it to `Monitor`, `Dashboard`, each `Recorder` and
  the diagnostic report. That is this Mac's, unless `--platform` names the Mac a `--stream` file
  came from.
- **Tests name theirs:** each test of Intel readings uses `IntelPlatform` whatever Mac it runs on:
  `--snapshot`, `--csv-check` and `--app-check` in code (with Skylake's limit bit layout, so their
  output doesn't depend on the Mac), and `scripts/test.sh` with `--platform intel`. A Mac with
  Apple Silicon runs them natively, which catches a test that takes this Mac's instead.
- **A platform holds no state that changes,** since it is used from several threads.
- **Not yet behind it:**
  - The kernel readings, which only Intel has, are wired through shared code: `Monitor` starts
    them, and the Monitor menu's item, its warning (`AppDelegate.confirmKernel`) and the
    dashboard's status and captions offer and describe them. So the Monitor menu offers them on
    Apple Silicon too, where they fail at once and powermetrics takes over.
  - `SMC` keeps Intel's per-core temperature keys, and `CPUPowerStatus` reads Intel's frequency
    ceiling (`machdep.xcpm`), in the shared `Hardware/` folder.
  - The GPU card's captions call the integrated GPU "the Intel GPU", and so do the Monitor
    menu's GPU utilisation item and the kernel readings' warning, though on Apple Silicon the
    integrated GPU is the Apple GPU.
  - `Limit+Meanings` explains Intel's limit reasons, and the frequency row draws the base clock
    (`MachineInfo.baseMHz`) as its reference line.
  - The `--help` text describes an Intel Mac.
  - The test modes that check Intel parsing, limits and kernel readings call Intel's code
    directly.

## Building

- **`scripts/build.sh` builds the app,** universal. For each of x86_64 and arm64, `clang`
  compiles `Sources/CDiag/CDiag.c`, and `swiftc` compiles every `.swift` file in
  `Sources/PowerGauge` as one module, with `CDiag.h` as the bridging header; `lipo` puts the two
  into one executable. The script then adds `Info.plist` and the precompiled icon, signs ad hoc, and
  replaces the app in `build/` only if every step passed.
- **`Package.swift` is for editors and `swift build`,** to type-check and index. It doesn't make
  the app bundle.
- **Swift 5.4 on Big Sur must build it.** With that compiler `build.sh` selects the Big Sur 11.3
  SDK if it is installed at `/Library/Developer/CommandLineTools/SDKs/MacOSX11.3.sdk`; otherwise
  it uses the compiler's default SDK. Newer SDK features need `#if compiler(>=…)` as well as
  `#available`.
- **C only where Swift can't:** `CDiag.c` is the one system call, which needs inline assembly.
  On arm64 it returns without calling, and the kernel readings say they can't be read.

## Startup

1. **`main.swift` handles flags that exit before the app exists.** `Usage.printIfAsked()` prints
   the help for `--help` or `-h`, then `TestModes.run()` runs any test mode
   ([testing.md](testing.md)). A new command-line option belongs in `Usage.text`.
2. **`NSApplication` starts with an `AppDelegate`.** `--print-csv` sets the activation policy
   to `.prohibited`: no Dock icon, menu bar or window.
3. **`applicationDidFinishLaunching`** builds the menu bar item, menus and window, restores view
   options and window frames, loads the sources (`loadSources()`), connects `Monitor.onEvent` to
   `handle`, and starts the GPU timer if the GPU card is open. Monitoring waits for the user,
   except with `--stream`, which is read at once.
4. **`persists` is set only here,** so only the app proper writes the user defaults. Test modes
   build the same window without it.

`--print-csv` branches at step 3 (`startPrinting()`). It makes a `Recorder` on standard output,
starts monitoring at once, sends events to standard error, and exits when monitoring ends
([window.md](window.md)).

## Monitoring: `Monitor`

`Monitor` runs one monitoring session at a time and reports each change as a `MonitorEvent` on
the main thread. `AppDelegate.handle` maps events to a `MonitorState`, which drives the
dashboard, the menu bar item and the Start button. A sample's state is set by `Dashboard.apply`:
Running, or Failed for a sample with no frequency data.

```mermaid
stateDiagram-v2
  direction LR
  [*] --> Idle
  Idle --> Waiting: start, kernel
  Idle --> Prompting: start, powermetrics
  Waiting --> Prompting: kernel fails, falls back
  Running --> Prompting: kernel gives up, falls back
  Prompting --> Idle: prompt cancelled,<br/>or the script fails
  Prompting --> Waiting: powermetrics started
  Waiting --> Running: first sample
  Waiting --> Failed: powermetrics gives no sample in 6 s,<br/>or unreadable output
  Waiting --> Failed: a sample with no frequency data
  Running --> Failed: a sample with no frequency data
  Failed --> Running: a sample with frequency data
  Running --> Stopped: stop, or powermetrics ends
  Waiting --> Stopped: stop, or powermetrics ends
  Failed --> Stopped: stop, or powermetrics ends
  Stopped --> Waiting: start, kernel
  Stopped --> Prompting: start, powermetrics
```

powermetrics that ends before its first sample, as when it turns down every set of arguments,
goes from Waiting straight to Stopped, with its complaints as the reason.

- **Sessions:** every start, stop and fallback increments `Monitor.session`. Results from reader
  threads carry their session and are dropped if it has changed, so a stream still draining
  after a stop can't reach the window.
- **Fallback:** a kernel failure is kept as `kernelProblem`. Every start then uses powermetrics
  until the app is relaunched or the user chooses the kernel again (`retryKernel()`).
- **Stopping powermetrics:** the app creates a stop file in the user's temp folder, which the
  root script watches. It never signals the root process.
- **App Nap:** while monitoring or recording, `updateActivity()` holds a
  `userInitiatedAllowingIdleSystemSleep` activity. Samples continue with the window hidden, and
  the Mac can still sleep.

## One second's sample

A `Sample` is one second of CPU readings, the same struct whichever source made it. It holds
what every family reads (the clocks, memory, arrival time, source); the rest is in its `details`,
a `PlatformReadings` of the family's own (`IntelReadings`, `AppleSiliconReadings`), which only that family's code reads,
through a property it adds to `Sample` (`sample.intel`, `sample.appleSilicon`). It gains readings on two threads:

```mermaid
sequenceDiagram
  participant Rd as Reader<br/>(powermetrics thread or KernelSampler queue)
  participant M as Main thread
  participant Rc as Recorder queue
  Rd->>Rd: Platform.parse, or KernelStats.sample
  Rd->>Rd: add memory, CPU utilisation (CPUTicks),<br/>macOS's limits (Platform.macOSLimits), arrival time
  Rd->>M: MonitorEvent.sample, dropped if the session changed
  Note over M: Kernel source: add CPU temperature and fan from the SMC
  M->>M: Platform.addSensorReadings: each core's temperature from the SMC
  M->>M: Platform.limits, from the sample and macOS's limits
  M->>M: Dashboard.apply, each ChartPanel.push
  M->>Rc: Recorder.write, with GPU readings ≤ 2 s old
  M->>M: updateStatusItem
```

- **The SMC is main-thread only,** since it has no locks. So `handle` adds core temperatures,
  not the reader.
- **Gaps:** samples are timed by uptime, which stops during sleep. A wait of 2.5 s or more pushes
  empty slots, so the plots show a gap instead of joining across it.
- **Rows store 601 slots** (`ChartPanel.storage`, ten minutes plus one), whatever history is
  shown.

## GPU readings

- **A main-thread timer reads every GPU each second** (`startGPUReadings()`). It starts when the
  GPU card first opens or a recording starts, since reading a driver's statistics disturbs other
  GPU monitors' figures. It then keeps running, so reopened rows have no holes. Its 0.1 s
  tolerance lets macOS group it with other wake-ups.
- **The integrated GPU's power and clock come from the CPU sample,** since its driver reports
  neither. `Dashboard.apply(gpu:)` fills them in from a CPU sample under 3 s old.
- **Recording rows:** each CPU sample writes a row with the GPU readings from the last 2 s. After
  2 s without a CPU sample, the GPU timer writes rows itself, so recording works with or without
  monitoring.

## Threads

| Thread | What runs there | How it hands back |
|---|---|---|
| Main | The UI, the SMC, `Monitor`'s state, the GPU timer, `AppDelegate` | |
| powermetrics, a global queue | `RootScript.runAsAdministrator` waiting on `osascript`'s prompt, then `Monitor.readStream`: blocking reads on the pipe, `PlistStream`, `Platform.parse` | `DispatchQueue.main.async`, checked against the session |
| Opening the kernel readings, a global queue | `KernelStats.open`: the `--kernel-probe` child process (up to 5 s), then test readings to find the record layout | `DispatchQueue.main.async`, checked against the session |
| KernelSampler queue | The kernel call every 10 ms, bursts, and each second's `KernelStats.sample` | `onSample` and `onGiveUp` on the main queue |
| Recorder queue | Formatting and writing CSV rows, with `F_FULLFSYNC` for files | `onError` on the main queue |

New hardware reads off the main thread follow the same pattern: slow work on its own queue, hand
back with `DispatchQueue.main.async`, and drop the result if whatever asked for it has stopped.

## Quitting

`applicationWillTerminate` closes any open admin prompt (`RootScript.closePrompts()`), waits for
the recording's last row (`closeAndWait()`), and removes this process's stop files. powermetrics
doesn't rely on a clean quit: the root script's watcher stops it and removes its folder once the
app's process is gone.

## Test seams

`--app-check` runs the real `AppDelegate` offscreen, with stand-ins set through these
properties:

| Property | In the app | In the app check |
|---|---|---|
| `Monitor.runScript` | `RootScript.runAsAdministrator`, through the admin prompt | Runs the script as the user, with a stand-in for powermetrics |
| `Monitor.folderPrefix` | `/tmp/powergauge.` | A folder of the test's own |
| `Monitor.openKernel` | `KernelStats.open` | This Mac's kernel first, where it can be read, then made-up kernel readings (`MadeUpKernel`) |
| `Monitor.kernelBaseMHz` | `KernelStats.baseMHz` | The made-up readings' own (`MadeUp.kernelBaseMHz`), as a Mac with Apple Silicon has none |
| `AppDelegate.confirmKernel` | An alert | Answers without one |
| `AppDelegate.persists` | `true` | `false`, so no settings are written |
| `AppDelegate.platform` | This Mac's (`PlatformChoice`) | `IntelPlatform`, with Skylake's layout, since its sample is a 2019 MacBook Pro's |

The app check reads this Mac's real GPUs. `MadeUp` supplies the made-up GPUs and readings of
`--snapshot` and `--csv-check`, the same on any Mac. To make new code testable, add a property
like these, not a flag checked inside it.
