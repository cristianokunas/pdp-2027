# Provenance of the measurements

## Code

ARCTO source: `src/arcto.bundle` (a git bundle with every commit below). The same state is tagged
`paper/pdp-2027` in the ARCTO repository (`github.com/cristianokunas/arcto`, private during the review,
public at acceptance), together with the tags of the table and `ladder-thesis-S0` to `ladder-thesis-S4`
for the LZ4 versions.

| Role | Ref | Commit |
|---|---|---|
| baseline (ported code) | `baseline/post-hipify-2026-08-perrep` | c8bee3f |
| optimized library | `bench/thesis-2026-10-rc1` | 39a5ee4 (kernels of 5c60be3) |
| hash table sweep (K4) | `feat/ht-size-override` | f3e70b7, built with `-D ARCTO_LZ4_MAX_HASH_TABLE_SIZE=N` |
| LZ4 S0 to S4 (K5) | `protocol/commits-lineage.txt` | 8c9d684, 61a3e6c, 998ea9a, 5658ba5, a1c1328, then 5c60be3 |
| Cascaded C0 to C5 (K9) | `protocol/commits-cascaded.txt` | 777135f ... 5c60be3 (19 states; C1 = 7ef2ea4, C2 = e48d24c, C3 = d7a572b, C4 = 9dd9203, C5 = 725a536) |

The scripts in `lib/` are frozen copies of the measurement harness (`commit-sweep.sh`,
`sdrbench-run.sh`, `check-node.sh`, `snapshot-node.sh`) as used for the paper.

## Container

`container/toolchain.def`: Ubuntu 24.04, ROCm 7.0.1. Image used for the paper:
`arcto_toolchain_rocm701.sif`, 6 227 292 160 bytes,
sha256 `a1a355257a0037981fe03477d19735cbce8886385485b812295e2872d347494e`. It is distributed with the
wavefield through the Zenodo record 10.5281/zenodo.23487007 (`release/zenodo/`), published at acceptance.

## Datasets

See `protocol/data.sha256`: NYX baryon density (SDRBench, Zenodo 7164063), Miranda density,
pressure and velocity x (SDRBench), and the TTI wavefield (448 x 448 x 896 float32, ours; Zenodo record 10.5281/zenodo.23487007).
The six 1 MB fixtures of the byte gate are `tests/data/*.bin` in the ARCTO source.

## Reference measurements

`expected/<GPU>-<gfx>/` holds the tidy CSVs of our runs on the five GPUs of the paper, produced by
`analysis/tidy.py` from the same raw outputs a run of this artifact produces:

| Directory | GPU | Node type | CPU governor |
|---|---|---|---|
| `MI50-gfx906` | AMD Instinct MI50 | Grid'5000 (deployed image) | performance |
| `MI210-gfx90a` | AMD Instinct MI210 | Grid'5000 (deployed image) | performance |
| `MI300A-gfx942` | AMD Instinct MI300A | SDumont (Slurm, no sudo) | performance |
| `MI300X-gfx942` | AMD Instinct MI300X | Grid'5000 (deployed image) | performance |
| `RX7900XT-gfx1100` | AMD Radeon RX 7900 XT | workstation | performance |

`bytes.csv` is the strongest check: the compressed size of every fixture in every version is
identical across GPUs of the same wavefront width, and a run of this artifact must reproduce it
exactly. Throughput values depend on the GPU; `expected/compare.py` reports them side by side.
