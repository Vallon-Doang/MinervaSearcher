#!/usr/bin/env bash

# Ensure aria2c is installed
if ! command -v aria2c &> /dev/null; then
    echo "Error: aria2c is not installed. Please install it first."
    exit 1
fi

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
TORRENT_DIR="${TORRENT_DIR:-$SCRIPT_DIR/torrents}"
PAGE_SIZE=20

declare -a FILE_IDS=()
declare -A FILE_PATH_BY_ID=()
SELECTED_TORRENT=""

prompt_read() {
    printf '%s' "$1"
    if ! IFS= read -r REPLY; then
        printf '\n'
        return 1
    fi
    return 0
}

trim_input() {
    local value="$1"
    value="${value#"${value%%[![:space:]]*}"}"
    value="${value%"${value##*[![:space:]]}"}"
    printf '%s' "$value"
}

load_listing() {
    local torrent="$1"
    local listing line id path
    local -a tmp_ids=()
    local -A tmp_paths=()

    if ! listing=$(aria2c -S "$torrent" 2>/dev/null); then
        echo "Error: Failed to read torrent file: $torrent"
        return 1
    fi

    while IFS= read -r line; do
        if [[ "$line" =~ ^[[:space:]]*([0-9]+)[|](.*)$ ]]; then
            id="${BASH_REMATCH[1]}"
            path="${BASH_REMATCH[2]%$'\r'}"
            tmp_ids+=("$id")
            tmp_paths["$id"]="$path"
        fi
    done <<< "$listing"

    if (( ${#tmp_ids[@]} == 0 )); then
        echo "Error: No files found in torrent: $torrent"
        return 1
    fi

    FILE_IDS=("${tmp_ids[@]}")
    FILE_PATH_BY_ID=()
    for id in "${tmp_ids[@]}"; do
        FILE_PATH_BY_ID["$id"]="${tmp_paths[$id]}"
    done
    return 0
}

# Return codes: 0 = selected, 1 = error, 2 = cancelled
select_torrent() {
    shopt -s nullglob
    local torrents=("$TORRENT_DIR"/*.torrent)
    shopt -u nullglob

    local count=${#torrents[@]}
    if (( count == 0 )); then
        echo "Error: No .torrent files found in $TORRENT_DIR"
        return 1
    fi

    local candidate=""
    if (( count == 1 )); then
        candidate="${torrents[0]}"
    else
        while true; do
            echo ""
            echo "Select a .torrent file:"
            local i label
            for i in "${!torrents[@]}"; do
                label="$(basename "${torrents[$i]}")"
                if [[ "${torrents[$i]}" == "$SELECTED_TORRENT" ]]; then
                    label+=" (current)"
                fi
                echo "  $((i + 1)). $label"
            done

            prompt_read "Select the choice (Enter = cancel): " || exit 0
            local input
            input="$(trim_input "$REPLY")"

            if [[ -z "$input" || "${input,,}" == "c" ]]; then
                return 2
            fi

            if [[ ! "$input" =~ ^[0-9]+$ ]]; then
                echo "Invalid selection."
                continue
            fi

            local index=$((10#$input))
            if (( index < 1 || index > count )); then
                echo "Invalid selection."
                continue
            fi

            candidate="${torrents[$((index - 1))]}"
            break
        done
    fi

    if ! load_listing "$candidate"; then
        return 1
    fi

    SELECTED_TORRENT="$candidate"
    echo "Using torrent: $(basename "$SELECTED_TORRENT")"
    return 0
}

download_game() {
    local id="$1"
    local target_path="${FILE_PATH_BY_ID[$id]}"

    echo ""
    echo "Selected file: $target_path"

    prompt_read "Enter download destination directory [default: ./Downloads]: " || exit 0
    local out_dir="${REPLY:-./Downloads}"

    if ! mkdir -p "$out_dir"; then
        echo "Error: Cannot create destination directory: $out_dir"
        return 1
    fi

    echo ""
    echo "Starting download for File ID $id..."
    if ! aria2c --select-file="$id" \
                --seed-time=0 \
                --file-allocation=none \
                -d "$out_dir" \
                "$SELECTED_TORRENT"; then
        echo ""
        echo "Error: aria2c failed to download File ID $id."
        return 1
    fi

    echo ""
    echo "Flattening directory structure..."
    local downloaded="$out_dir/$target_path"
    if [[ -f "$downloaded" ]]; then
        if [[ "$target_path" == */* ]]; then
            mv -f "$downloaded" "$out_dir/" 2>/dev/null
        fi
    else
        find "$out_dir" -mindepth 2 -type f -size +0c -exec mv -f {} "$out_dir/" \; 2>/dev/null
    fi

    find "$out_dir" -type f -size 0 -delete 2>/dev/null
    find "$out_dir" -mindepth 1 -type d -empty -delete 2>/dev/null

    echo "Operation complete. File saved to: $out_dir/"
    echo ""
}

search_flow() {
    prompt_read "Enter game name to search: " || exit 0
    local query="$REPLY"

    if [[ -z "${query//[[:space:]]/}" ]]; then
        return 0
    fi

    local -a words=()
    read -ra words <<< "${query,,}"
    if (( ${#words[@]} == 0 )); then
        return 0
    fi

    local -a matches=()
    local id path lower_path word matched
    for id in "${FILE_IDS[@]}"; do
        path="${FILE_PATH_BY_ID[$id]}"
        lower_path="${path,,}"
        matched=1
        for word in "${words[@]}"; do
            if [[ "$lower_path" != *"$word"* ]]; then
                matched=0
                break
            fi
        done
        if (( matched )); then
            matches+=("$id")
        fi
    done

    local total=${#matches[@]}
    if (( total == 0 )); then
        echo "No matching games found."
        echo ""
        return 0
    fi

    local total_pages=$(( (total + PAGE_SIZE - 1) / PAGE_SIZE ))
    local page=1

    while true; do
        local start_index=$(( (page - 1) * PAGE_SIZE ))
        local end_index=$(( start_index + PAGE_SIZE ))
        if (( end_index > total )); then
            end_index=$total
        fi

        echo ""
        echo "--- Search Results (page $page/$total_pages, $total matches) ---"
        local i
        for ((i = start_index; i < end_index; i++)); do
            id="${matches[$i]}"
            printf '  [%5s] %s\n' "$id" "${FILE_PATH_BY_ID[$id]}"
        done
        echo "----------------------------------"

        prompt_read "Enter File ID, [n]ext, [p]rev, [c]ancel (Enter = cancel): " || exit 0
        local input
        input="$(trim_input "$REPLY")"
        local lower_input="${input,,}"

        case "$lower_input" in
            ""|c)
                return 0
                ;;
            n)
                if (( page < total_pages )); then
                    ((page++))
                else
                    echo "Already on the last page."
                fi
                ;;
            p)
                if (( page > 1 )); then
                    ((page--))
                else
                    echo "Already on the first page."
                fi
                ;;
            *)
                if [[ "$input" =~ ^[0-9]+$ ]]; then
                    local found=0 match_id
                    for match_id in "${matches[@]}"; do
                        if [[ "$match_id" == "$input" ]]; then
                            found=1
                            break
                        fi
                    done
                    if (( found )); then
                        download_game "$input"
                        return 0
                    else
                        echo "File ID $input is not in the current search results. Use option 2 for a direct ID download."
                    fi
                else
                    echo "Invalid input."
                fi
                ;;
        esac
    done
}

download_by_id_flow() {
    while true; do
        prompt_read "Enter File ID, or [c]ancel (Enter = cancel): " || exit 0
        local input
        input="$(trim_input "$REPLY")"

        if [[ -z "$input" || "${input,,}" == "c" ]]; then
            return 0
        fi

        if [[ ! "$input" =~ ^[0-9]+$ ]]; then
            echo "Error: ID must be a valid number."
            continue
        fi

        if [[ -z "${FILE_PATH_BY_ID[$input]+x}" ]]; then
            echo "Error: File ID $input was not found in this torrent."
            continue
        fi

        download_game "$input"
        return 0
    done
}

change_torrent() {
    select_torrent
    local rc=$?
    if (( rc == 0 )); then
        echo "Torrent changed to: $(basename "$SELECTED_TORRENT")"
        echo ""
    fi
}

select_torrent
startup_rc=$?
if (( startup_rc == 1 )); then
    echo "Exiting."
    exit 1
elif (( startup_rc == 2 )); then
    echo "Exiting."
    exit 0
fi

while true; do
    echo "=================================="
    echo "   Minerva ISO Downloader Menu    "
    echo "   Torrent: $(basename "$SELECTED_TORRENT")"
    echo "=================================="
    echo "1. Search for a game"
    echo "2. Download by File ID"
    echo "3. Change torrent"
    echo "4. Exit"
    echo "----------------------------------"

    prompt_read "Select the choice: " || exit 0
    case "$REPLY" in
        1)
            search_flow
            ;;
        2)
            download_by_id_flow
            ;;
        3)
            change_torrent
            ;;
        4)
            echo "Exiting..."
            exit 0
            ;;
        *)
            echo "Invalid option, please choose 1, 2, 3, or 4."
            echo ""
            ;;
    esac
done
