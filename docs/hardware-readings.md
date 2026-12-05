# Other readings: `Hardware/`

## macOS and the SMC

- **`ThisMac`, `Sysctl`:**
  - the model, processor and memory;
  - CPU utilisation (`HOST_CPU_LOAD_INFO`) and memory use (`HOST_VM_INFO64`, `vm.swapusage`);
  - the base clock (`ThisMac.nominalMHz`): `hw.cpufrequency`, else the brand string's
    "@ x.xxGHz", else the TSC, else n/a. The kernel readings' frequencies use the TSC first
    (`KernelStats.baseMHz`), since MPERF counts at its rate.
- **`CPUPowerStatus`:** macOS's speed and scheduler limits and the CPUs available
  (`IOPMCopyCPUPowerStatus`), the frequency ceiling (`machdep.xcpm`), and Low Power Mode.
- **`SMC`:** read-only, main thread only.
  - Core temperatures: TC0C, TC1C… (Macs number them from 0 or from 1), continuing in capital
    letters from TCAC, up to index `hw.physicalcpu`.
  - An NVIDIA GPU's temperature and power, where its driver has none, on the models listed in
    `GPU.nvidiaSMCKeys` (now only MacBookPro11,3).
  - On Apple Silicon (`AppleSilicon/AppleSiliconSensors`): the hottest CPU core and the hottest
    part of the GPU, from each chip's keys in Stats' sensor table (exelban/stats,
    `Modules/Sensors/values.swift`), and the fastest fan (`FNum`, then `F0Ac`, `F1Ac`…). The
    diagnostic report lists what each of the chip's keys and fans reads, or that the chip isn't
    in the table. `--chip-keys "Apple M1 Max"` prints a chip's keys.
- **Low Power Mode** is read on Apple Silicon too (`CPUPowerStatus`), where macOS gives none of
  its other limits.

## GPUs: `GPU/`

- **The Apple GPU's memory** is its driver's "In use system memory", for now. Its "Alloc system
  memory" stayed near 5.5 GB while idle, well beyond what in use read (0.6–1.7 GB). That was
  measured idle only, so the choice is open until a reading under load settles it.
- **`GPU+Discovery`** finds each GPU whose driver is loaded. The Intel GPU and the Apple GPU (an
  `AGXAccelerator…` driver) are the integrated ones, whose power and clock come with the CPU's
  readings; the Apple GPU's temperature is the hottest of its platform's SMC keys.
- **`GPU.statistics()`** reads the driver's `PerformanceStatistics` from the I/O Registry, and
  `GPU.reading(from:…)` takes from it whichever of these the driver gives: power, temperature,
  clocks, utilisation, and the memory the GPU holds, the driver's cache included. NVIDIA's
  driver gives only utilisation. The Intel GPU's power and clock come from the CPU sample
  ([architecture.md](architecture.md)). So does the Apple GPU's; its driver gives utilisation and
  memory only.
- **`GPUBusyCounters`** reads the busy-time counters the Intel and AMD drivers keep, through
  IOReport, a private library opened on first use. They are sampled with every reading, whichever
  source is shown, and used for GPUs that have them when the counters are chosen, except where
  the Intel driver provides its unscaled figure (below).
- **Utilisation source** (Monitor > GPU Utilization, `GPU.UtilizationSource`): the driver's
  "Device Utilization %" by default, or the busy-time counters. A driver computes that figure
  over the time since any process last read its statistics, so a second read straight after
  gives about 0%. Read the statistics once per reading (`GPU.statistics()`, then
  `reading(from:busy:utilization:)`).
- **Readings start** when the GPU card first opens or a recording starts, then continue
  ([architecture.md](architecture.md)).

## Decisions, not to undo

- **GPU utilisation defaults to the driver's "Device Utilization %"** to match other GPU
  monitors, though it reads low: well under 100% for a GPU busy all the time, and Intel's is
  scaled by its clock. The busy-time counters are more accurate, though slightly low under heavy
  load, and remain a choice in Monitor > GPU Utilization.
- **With the counters chosen, the Intel GPU uses "Device Utilization % at cur p-state".** Its
  busy counter can stick at 100% while idle.
- **The Intel GPU's memory is `gartSizeBytes − gartFreeBytes`.** `gartUsedBytes` is a 32-bit
  count that wraps every 2 GB.
- **macOS's speed limit comes from `IOPMCopyCPUPowerStatus`,** not `pmset`.
- **Per-core SMC keys stop at `hw.physicalcpu`.** Keys past that, such as TCGC and TCXC on some
  models, are other sensors.
- **Apple Silicon's temperature keys come by chip name, never by which keys a Mac has.** The same
  key is a different sensor from one chip to the next: `Tp09` is an efficiency core on M1 and a
  performance core on M2 and M4, and M4's first two GPU keys differ between the M4 and the M4 Pro
  and Max. A chip that isn't in the table shows no temperature until a diagnostic report adds it.
- **On Apple Silicon the CPU temperature is the hottest core key, not the HID `PMU tdie`
  sensors.** Read at the same moment on an M1 Max, those gave about 47 °C while the core keys gave
  57–63 °C, and Stats names them the power-management unit's die. The M1 Max's keys were checked
  natively and under Rosetta, idle only.
- **A fan at 0 rpm is a reading.** Fans stop when cool, so 0 is kept; only a Mac with no fans
  (`FNum` 0) has none.
- **The `IOServiceCompatibility` GPU is skipped.** An x86_64 process under Rosetta finds it beside
  the Apple GPU, named "Unknown", with a nominal 16 GB of video memory and no readings; it isn't
  a GPU, and a native process doesn't see it.
- **Thermal pressure comes from powermetrics only.** `ProcessInfo.thermalState` counts its levels
  differently, so it doesn't fill in where powermetrics has none.
