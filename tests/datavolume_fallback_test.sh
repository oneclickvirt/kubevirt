#!/usr/bin/env bash
set -euo pipefail
repo_root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
for name in next_image_import_source wait_for_datavolume; do
    eval "$(awk -v name="$name" '$0 ~ "^" name "\\(\\)" {p=1} p {print} p && /^}/ {exit}' "$repo_root/scripts/onevm.sh")"
done
_info() { :; }; _step() { :; }; _warn() { :; }
_error() { echo "$*" >&2; return 1; }
cleanup_failed_vm_resources() { echo 'unexpected VM cleanup' >&2; exit 1; }
sleep() { polls=$((polls + 1)); }
create_datavolume() { recreated=$((recreated + 1)); }
VM_NAME=test-vm; NS=test; YELLOW=''; NC=''
DUFS_MIRROR_BASE=https://www.spiritlhl.com
DUFS_IMPORT_PRIMARY_IDLE_TIMEOUT=5
IMAGE_IMPORT_FALLBACK_IDLE_TIMEOUT=5
kubectl() {
    if [[ "$*" == *status.phase* ]]; then
        if [[ "$mode" == pending && $polls -lt 4 ]]; then
            printf Pending
        elif [[ "$mode" == progressing && $polls -lt 4 ]]; then
            printf ImportInProgress
        elif [[ "$mode" == pending || "$mode" == progressing ]]; then
            printf Succeeded
        elif [[ "$mode" == alternate && $IMAGE_CANDIDATE_INDEX -eq 2 ]]; then
            printf ImportInProgress
        elif ((IMAGE_CANDIDATE_INDEX > 0)); then
            printf Succeeded
        elif [[ "$mode" == failed ]]; then
            printf Failed
        else
            printf ImportInProgress
        fi
    elif [[ "$*" == *status.progress* ]]; then
        if [[ "$mode" == progressing ]]; then printf '%s.0%%' "$polls"; else printf '0.0%%'; fi
    fi
}
mirror=https://www.spiritlhl.com/pve/kvm/debian/amd64/debian12.qcow2
alias_mirror=https://www.spiritlhl.com/pve/kvm/debian/amd64/debian12-cloud.qcow2
cdn=https://cdn.invalid/image
upstream=https://github.com/oneclickvirt/pve_kvm_images/releases/download/debian/debian12.qcow2
for mode in failed stalled pending progressing alternate; do
    IMAGE_URL_CANDIDATES=("$mirror" "$alias_mirror" "$cdn" "$upstream")
    IMAGE_CANDIDATE_INDEX=0; IMAGE_URL=$mirror; recreated=0; polls=0; IMAGE_MIRROR_UNREACHABLE=false
    if [[ "$mode" == failed ]]; then IMAGE_URL_CANDIDATES=("$mirror" "$cdn" "$upstream"); fi
    wait_for_datavolume >/dev/null
    case "$mode" in
        failed|stalled) [[ "$IMAGE_URL" == "$cdn" && "$recreated" == 1 ]] ;;
        pending|progressing) [[ "$IMAGE_URL" == "$mirror" && "$recreated" == 0 ]] ;;
        alternate) [[ "$IMAGE_URL" == "$upstream" && "$recreated" == 2 ]] ;;
    esac
done
printf 'KubeVirt failed/stalled import fallback and progressing import passed\n'
