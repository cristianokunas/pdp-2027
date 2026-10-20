# Zenodo record of the large files

The two files that do not belong in git, the TTI wavefield (719 MB) and the container image
(6 GB), go to a Zenodo record; the paper and `ARTIFACT.md` cite its DOI. `metadata.json` is the
record (title, authors, description with the sha256 of both files, license, link to this
repository) and `deposit.sh` drives the Zenodo REST API, so the upload runs on the machine
that already has the files instead of through a browser.

Steps, once:

1. Fill the `TODO` fields of `metadata.json` (ORCID of the first author, the co-authors).
   `deposit.sh` refuses to run while a `TODO` remains.
2. Create a personal access token at zenodo.org (Account, Applications, Personal access tokens)
   with the scopes `deposit:write` and `deposit:actions`. Export it in the shell where the
   files are; it is never stored by these scripts.
3. On that machine:

   ```bash
   export ZENODO_TOKEN=...
   release/zenodo/deposit.sh create /path/to/tti_wavefield.f32 /path/to/arcto_toolchain_rocm701.sif
   ```

   This creates a private draft, reserves the DOI (printed), uploads both files and verifies
   the md5 Zenodo computed. The draft can be inspected at `https://zenodo.org/uploads/<id>`.
4. Put the reserved DOI in the paper footnote and in `ARTIFACT.md`, and the file link
   (`https://zenodo.org/records/<id>/files/tti_wavefield.f32?download=1`) in `TTI_URL` of
   `artifact.env`. The links resolve only after publication.
5. At acceptance: `deposit.sh publish <id>`. Publication is permanent; files cannot be changed
   afterwards without a new version of the record.

`ZENODO_HOST=sandbox.zenodo.org` (with a token from the sandbox) rehearses the whole flow on
a disposable copy of Zenodo.

Origin of the wavefield (from `compression-experiments/scripts/prepare_rsf_testdata.sh`, which made
the file): the Fletcher TTI run on a 448^3 grid with 201 snapshots, converted from RSF, extraction
starting at the middle of the run and rounded down to whole snapshots, so the 719 MB file holds two
consecutive snapshots (2 x 448^3 x 4 bytes).
