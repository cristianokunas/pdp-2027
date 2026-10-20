#!/bin/bash
# deposit.sh -- the Zenodo record of the two large files of the artifact, through the Zenodo REST API.
#
#   ZENODO_TOKEN=... ./deposit.sh create FILE...      new draft from metadata.json, uploads FILE..., reserves the DOI
#   ZENODO_TOKEN=... ./deposit.sh upload ID FILE...   adds or replaces files in draft ID (verifies the md5 Zenodo computed)
#   ZENODO_TOKEN=... ./deposit.sh metadata ID         sends metadata.json to draft ID again (after editing it)
#   ZENODO_TOKEN=... ./deposit.sh status ID           state, reserved DOI, files and checksums of ID
#   ZENODO_TOKEN=... ./deposit.sh publish ID          makes the record public and the DOI live; cannot be undone
#
# Nothing here publishes except the last command. A draft is visible only to the account that owns it, so the
# record can be prepared during the review and published at acceptance. The token is a personal access token
# (zenodo.org > account > Applications > Personal access tokens) with the scopes deposit:write and
# deposit:actions; it is read from the environment only and never written anywhere. Set
# ZENODO_HOST=sandbox.zenodo.org (with a sandbox token) to rehearse; the sandbox is wiped regularly.
#
# Run it where the files are (the files are large, 6 GB and 719 MB): curl, python3 and md5sum are enough.
set -u
set -o pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
HOST="${ZENODO_HOST:-zenodo.org}"; API="https://$HOST/api/deposit/depositions"
META="${ZENODO_METADATA:-$HERE/metadata.json}"
[ -n "${ZENODO_TOKEN:-}" ] || { echo "ZENODO_TOKEN is not set" >&2; exit 2; }
auth=(-H "Authorization: Bearer $ZENODO_TOKEN")
jget() { python3 -c 'import json,sys; d=json.load(sys.stdin)
for k in sys.argv[1].split("."):
    d = d[int(k)] if isinstance(d, list) else d.get(k, "")
print(d if not isinstance(d,(dict,list)) else json.dumps(d))' "$1"; }
die() { echo "[zenodo] $*" >&2; exit 1; }
check_meta() { grep -q 'TODO' "$META" && die "metadata.json still has TODO fields (ORCID, co-authors); fill them first"; python3 -c "import json; json.load(open('$META'))" || die "metadata.json is not valid JSON"; }

create() {
  check_meta
  r=$(curl -sS "${auth[@]}" -H "Content-Type: application/json" -d @"$META" "$API") || die "create failed"
  id=$(echo "$r" | jget id); [ -n "$id" ] && [ "$id" != "" ] || { echo "$r" | head -c 600; die "no deposition id in the answer"; }
  echo "[zenodo] draft created: id=$id  DOI reserved: $(echo "$r" | jget metadata.prereserve_doi.doi)"
  echo "[zenodo] edit at: https://$HOST/uploads/$id"
  [ $# -gt 0 ] && upload "$id" "$@"
}
upload() {
  id=$1; shift
  bucket=$(curl -sS "${auth[@]}" "$API/$id" | jget links.bucket); [ -n "$bucket" ] || die "no bucket link for $id"
  for f in "$@"; do
    [ -f "$f" ] || die "not a file: $f"
    name=$(basename "$f"); echo "[zenodo] uploading $name ($(du -h "$f" | cut -f1)) ..."
    r=$(curl -sS "${auth[@]}" --progress-bar --upload-file "$f" "$bucket/$name") || die "upload of $name failed"
    remote=$(echo "$r" | jget checksum); local_md5="md5:$(md5sum "$f" | cut -d' ' -f1)"
    [ "$remote" = "$local_md5" ] && echo "[zenodo] $name: md5 verified ($remote)" || die "$name: checksum mismatch (zenodo $remote, local $local_md5)"
  done
  status "$id"
}
metadata() { check_meta; curl -sS "${auth[@]}" -H "Content-Type: application/json" -X PUT -d @"$META" "$API/$1" | jget metadata.title && echo "[zenodo] metadata of $1 updated"; }
status() {
  r=$(curl -sS "${auth[@]}" "$API/$1") || die "status failed"
  echo "state=$(echo "$r" | jget state)  submitted=$(echo "$r" | jget submitted)  doi=$(echo "$r" | jget metadata.prereserve_doi.doi)  title=$(echo "$r" | jget metadata.title | cut -c1-70)"
  echo "$r" | python3 -c 'import json,sys
for f in json.load(sys.stdin).get("files", []): print("  %-40s %14s B  %s" % (f["filename"], format(f["filesize"], ","), f["checksum"]))'
}
publish() {
  echo "[zenodo] publishing $1 makes the record public and the DOI permanent. Type the id to confirm:"; read -r c; [ "$c" = "$1" ] || die "aborted"
  curl -sS "${auth[@]}" -X POST "$API/$1/actions/publish" | jget doi_url
}
cmd=${1:-}; shift || true
case "$cmd" in create|upload|metadata|status|publish) "$cmd" "$@";; *) sed -n '2,16p' "$0"; exit 2;; esac
