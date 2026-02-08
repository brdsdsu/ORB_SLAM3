#!/usr/bin/env bash
set -u

# Usage:
#   ./scripts/get_euroc.sh /path/to/DATASET_DIR
#
# Env flags (0/1):
#   EUROC_KEEP_ZIPS
#   EUROC_CREATE_LEGACY_LAYOUT
#   EUROC_LINK_FALLBACK_COPY

DATASET_DIR="${1:-}"
if [[ -z "${DATASET_DIR}" ]]; then
  echo "Usage: $0 /path/to/DATASET_DIR"
  exit 2
fi

EUROC_KEEP_ZIPS="${EUROC_KEEP_ZIPS:-0}"
EUROC_CREATE_LEGACY_LAYOUT="${EUROC_CREATE_LEGACY_LAYOUT:-1}"
EUROC_LINK_FALLBACK_COPY="${EUROC_LINK_FALLBACK_COPY:-0}"

DL_DIR="${DATASET_DIR}/_downloads"
mkdir -p "${DATASET_DIR}" "${DL_DIR}"

have_cmd() { command -v "$1" >/dev/null 2>&1; }

# New ETH Research Collection payloads
declare -A URLS=(
  ["machine_hall"]="https://www.research-collection.ethz.ch/bitstreams/7b2419c1-62b5-4714-b7f8-485e5fe3e5fe/download"
  ["vicon_room1"]="https://www.research-collection.ethz.ch/bitstreams/02ecda9a-298f-498b-970c-b7c44334d880/download"
  ["vicon_room2"]="https://www.research-collection.ethz.ch/bitstreams/ea12bc01-3677-4b4c-853d-87c7870b8c44/download"
)

download_one() {
  local name="$1"
  local url="$2"
  local zip="${DL_DIR}/${name}.zip"

  if [[ -f "${zip}" ]]; then
    echo "  -> ${name}: already downloaded"
    return 0
  fi

  echo "  -> ${name}: downloading"
  if have_cmd curl; then
    curl -L --fail --retry 3 --retry-delay 2 -o "${zip}" "${url}"
  elif have_cmd wget; then
    wget -O "${zip}" "${url}"
  else
    echo "ERROR: Need curl or wget."
    return 2
  fi
}

extract_one() {
  local name="$1"
  local zip="${DL_DIR}/${name}.zip"
  local done="${DL_DIR}/${name}.extracted"

  if [[ -f "${done}" ]]; then
    echo "  -> ${name}: already extracted"
    return 0
  fi
  if [[ ! -f "${zip}" ]]; then
    echo "ERROR: Missing zip: ${zip}"
    return 1
  fi
  if ! have_cmd unzip; then
    echo "ERROR: Need unzip installed to extract zip payloads."
    return 2
  fi

  echo "  -> ${name}: extracting"
  unzip -o "${zip}" -d "${DATASET_DIR}" >/dev/null

  echo "ok" > "${done}"
  if [[ "${EUROC_KEEP_ZIPS}" -eq 0 ]]; then
    rm -f "${zip}"
  fi
}

is_windows_shell() {
  # Covers Git Bash / MSYS / MinGW / Cygwin environments
  case "$(uname -s 2>/dev/null || echo unknown)" in
    MINGW*|MSYS*|CYGWIN*) return 0 ;;
    *) return 1 ;;
  esac
}

make_legacy_entry() {
  local legacy="$1"  # e.g. MH_01_easy
  local target="$2"  # e.g. machine_hall/MH_01_easy (relative to DATASET_DIR)

  if [[ -e "${DATASET_DIR}/${legacy}" ]]; then
    echo "  -> legacy exists, skipping: ${legacy}"
    return 0
  fi
  if [[ ! -e "${DATASET_DIR}/${target}" ]]; then
    echo "ERROR: Target missing for legacy entry: ${target}"
    return 1
  fi

  # Prefer relative symlink for relocatability
  ( cd "${DATASET_DIR}" && ln -s "${target}" "${legacy}" ) 2>/dev/null
  if [[ $? -eq 0 ]]; then
    echo "  -> legacy link: ${legacy} -> ${target}"
    return 0
  fi

  # Windows: try junction
  if is_windows_shell; then
    # Use cmd.exe for mklink /J; paths must be Windows-ish, but cmd generally accepts mixed
    cmd.exe /c "mklink /J \"${DATASET_DIR}\\${legacy}\" \"${DATASET_DIR}\\${target}\"" >/dev/null 2>&1
    if [[ $? -eq 0 ]]; then
      echo "  -> legacy junction: ${legacy} -> ${target}"
      return 0
    fi
  fi

  if [[ "${EUROC_LINK_FALLBACK_COPY}" -eq 1 ]]; then
    echo "  -> linking failed, copying instead: ${legacy}"
    cp -R "${DATASET_DIR}/${target}" "${DATASET_DIR}/${legacy}"
    return $?
  fi

  echo "ERROR: Failed to create legacy link: ${legacy} -> ${target}"
  echo "       Set EUROC_LINK_FALLBACK_COPY=1 to copy instead."
  return 1
}

echo "Downloading EuRoC payloads in parallel..."
pids=()
download_one "machine_hall" "${URLS[machine_hall]}" & pids+=("$!")
download_one "vicon_room1" "${URLS[vicon_room1]}"   & pids+=("$!")
download_one "vicon_room2" "${URLS[vicon_room2]}"   & pids+=("$!")

rc=0
for pid in "${pids[@]}"; do
  wait "${pid}" || rc=1
done
if [[ "${rc}" -ne 0 ]]; then
  echo "ERROR: One or more downloads failed."
  exit 1
fi

extract_one "machine_hall"
extract_one "vicon_room1"
extract_one "vicon_room2"

# sanity: new layout folders should exist
for d in machine_hall vicon_room1 vicon_room2; do
  if [[ ! -d "${DATASET_DIR}/${d}" ]]; then
    echo "ERROR: Expected ${DATASET_DIR}/${d} after extraction, but it wasn't found."
    exit 1
  fi
done

if [[ "${EUROC_CREATE_LEGACY_LAYOUT}" -eq 1 ]]; then
  echo "Creating legacy EuRoC layout entries in ${DATASET_DIR}"

  declare -a MAP=(
    "MH_01_easy|machine_hall/MH_01_easy"
    "MH_02_easy|machine_hall/MH_02_easy"
    "MH_03_medium|machine_hall/MH_03_medium"
    "MH_04_difficult|machine_hall/MH_04_difficult"
    "MH_05_difficult|machine_hall/MH_05_difficult"
    "V1_01_easy|vicon_room1/V1_01_easy"
    "V1_02_medium|vicon_room1/V1_02_medium"
    "V1_03_difficult|vicon_room1/V1_03_difficult"
    "V2_01_easy|vicon_room2/V2_01_easy"
    "V2_02_medium|vicon_room2/V2_02_medium"
    "V2_03_difficult|vicon_room2/V2_03_difficult"
  )

  for entry in "${MAP[@]}"; do
    seq="${entry%%|*}"
    rel="${entry#*|}"
    make_legacy_entry "${seq}" "${rel}" || exit 1
  done
fi

echo "EuRoC dataset ready in: ${DATASET_DIR}"

