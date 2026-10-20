# Artifact: optimizing lossless GPU compression on AMD GPUs (PDP 2027 submission)

This repository reproduces the measurements of the paper on any node with an AMD GPU: the LZ4
hash table sweep (Fig. 1), the LZ4 and Cascaded version ladders (Figs. 2 and 3, Table II), the
five scientific datasets (Fig. 4) and, where hardware counters are accessible, the counters of
the LZ4 kernel (Table III). One script runs everything and packs the results in a zip.

## Requirements

| Requirement | Needed for | Notes |
|---|---|---|
| AMD GPU with the ROCm kernel driver (`/dev/kfd`) | everything | any GCN/CDNA/RDNA GPU supported by ROCm 7.0; the paper used MI50, MI210, MI300A, MI300X and RX 7900 XT |
| Apptainer or Singularity | everything | the compiler, the ROCm user space and the benchmarks live in the container |
| Python 3 with pandas | analysis | for the tidy CSVs and the numbers |
| R with ggplot2, dplyr, tidyr, readr, scales, patchwork | figures only | the analysis still produces CSVs and numbers without R |
| `rocprofv3` on the host and access to hardware counters | K7 only (Table III) | optional; on Grid'5000 this needs a deployed image (kadeploy) |
| passwordless `sudo` | optional | only to set the CPU frequency governor (the paper used `performance`); otherwise the current governor is recorded |
| about 20 GB of local disk, 3 to 4 hours of one GPU | full protocol | `QUICK=1` runs a 30-minute smoke version |

## Quick start

```bash
git clone <this repository> arcto-pdp2027-artifact && cd arcto-pdp2027-artifact
container/build.sh                 # or download the prebuilt image, see below
./run-all.sh                       # full protocol; or: QUICK=1 ./run-all.sh
```

Results land in `results/<hostname>-<gfx>/` and in `results/artifact-<hostname>-<gfx>-<date>.zip`.
`results/<run>/analysis/numbers.txt` lists the numbers the paper quotes, and
`results/<run>/analysis/compare.txt` compares them with our measurements (`expected/`).

Every step is idempotent. A second `./run-all.sh` skips the stages already marked `.done`; delete
`results/<run>/<stage>/.done` to redo one stage. The steps can also be run one at a time:
`bin/00-check-node.sh`, `bin/10-fetch-data.sh`, `bin/20-prepare-source.sh`, `bin/30-run.sh`,
`bin/40-analyze.sh`, `bin/50-pack.sh`.

## Container image

`container/toolchain.def` builds the image (Ubuntu 24.04, ROCm 7.0.1, cmake, git, rocprofv3).
`container/build.sh` picks root, `sudo`, `--fakeroot` or `--remote` depending on what the node
allows. Building takes 20 to 40 minutes and the image has about 6 GB. A prebuilt image with the
sha256 given in `ARTIFACT.md` is provided with the camera-ready version; place it in
`images/arcto_toolchain_rocm701.sif`.

## Datasets

`bin/10-fetch-data.sh` downloads NYX (Zenodo record 7164063) and verifies every file against
`protocol/data.sha256`. The three Miranda fields come from SDRBench (Globus login required):
download `miranda_density.f64`, `miranda_pressure.f64` and `miranda_velocityx.f64` and place them
in `data/inputs/`. The TTI wavefield (719 MB, our own) is fetched from `TTI_URL` or linked from
`TTI_FILE` (both in `artifact.env`). A missing field is simply skipped by K1; K4, K5 and K9 use the
1 MB fixtures shipped inside the ARCTO source and need no download.

## What runs (`STAGES` in `artifact.env`)

| Stage | Paper | What it measures | Time (full) |
|---|---|---|---|
| K1 | Fig. 4 | LZ4, Snappy and Cascaded on the five fields, ported vs optimized, 30 repetitions | ~10 min + builds |
| K4 | Fig. 1 | ported LZ4 with the hash table from 16384 to 64 entries, 64 KiB and 8 KiB chunks, one process per repetition | 1 to 2 h |
| K5 | Fig. 2, Table II | LZ4 versions S0 to S4 and the optimized library: byte gate on six fixtures, then 30 repetitions | 15 to 25 min |
| K9 | Fig. 3, Table II | Cascaded versions C0 to C5 and the optimized library | 30 to 60 min |
| K7 | Table III | hardware counters of the LZ4 kernel in S0, S1, S3, S4 (`rocprofv3`) | 3 min |

Measured on an RX 7900 XT (48-core host): K1 5 min, K4 87 min, K5 10 min, K9 30 min, K7 1 min,
132 min in total including the builds; `QUICK=1` took 58 min on the same node.

The protocol is the one of Section III: 3 warm-up and 30 timed iterations per configuration,
median reported, all repetitions kept in `perrep.csv`, chunks of 64 KiB, the dense wavefield
replicated to 538 MB, and the compressed bytes of every version compared with the reference
(`expected/*/bytes.csv`) by `expected/compare.py`.

## Validation

`validation/` keeps the analysis output of the runs we made with this artifact, as it comes out of
`run-all.sh` (`compare.txt`, `numbers.txt`, the tidy CSVs, `env-report.txt`, the log):

| Run | Node | Result |
|---|---|---|
| `lunaris-gfx1100-full` | RX 7900 XT, workstation, no sudo, R without packages | byte gate identical (156 sizes); gains within 2 % of the paper; 132 min |
| `sdumont2nd4010-gfx942-full` | MI300A, Slurm node, no sudo, counters readable, no R | byte gate identical (156 sizes); gains within 2 % of the paper, counters within 10 %; 137 min |

## Optional steps and their requirements

- **CPU governor**: `CPU_GOVERNOR=performance` in `artifact.env` is applied only if `sudo -n`
  works. The governor in force is recorded in every `provenance.txt` and node snapshot.
- **Hardware counters (K7)**: needs `rocprofv3` on the host and counter access. On Grid'5000 we
  used kadeploy with the `ubuntu2404-rocm` environment; on shared nodes without counter access
  the stage records `SKIPPED` and the rest of the artifact is unaffected. Cache counters
  (`TCP_*`) are not exposed on gfx906 and RDNA 3; the script records what each node offers.

## Layout of a run

```
results/<run>/
  env-report.txt  source-report.txt          what the node and the source offered
  K1/ K4/ K5/ K9/ K7/                       raw outputs, provenance.txt, node-snapshot/, .done
  analysis/  perrep.csv fields.csv lineage.csv bytes.csv htsweep.csv pmc.csv numbers.txt compare.txt figures/
  MANIFEST.sha256
```
