#!/usr/bin/env bash

set -u
shopt -s nullglob dotglob

usb_home="/media/seunkang/KSM's USB/42_home"
home_dir=$(realpath -e -- "$HOME") || exit 1

# 절대 경로를 사용하고, 다시 받을 수 있는 캐시만 추가하세요.
cache_paths=(
  "$HOME"/.npm/_cacache # npm으로 업데이트한 Codex 다운로드도 여기 저장됩니다.
  "$HOME"/.cache/{pip,uv,yarn,pnpm}
  "$HOME"/.cargo/registry/cache
  "$HOME"/.gradle/caches/modules-2/files-2.1

  "$HOME"/.cache/{zen,google-chrome,chromium,mozilla}
  "$HOME"/.cache/{gnome-software,flatpak,nvim,fontconfig,mesa_shader_cache,gitstatus,gstreamer-1.0}
  "$HOME"/.local/share/pingoose/cache
  "$HOME"/.var/app/{org.mozilla.firefox,com.slack.Slack,io.github.jeffshee.Hidamari,org.flameshot.Flameshot}/cache

  "$HOME"/.config/google-chrome/{GraphiteDawnCache,GrShaderCache,ShaderCache}
  "$HOME"/.config/google-chrome/{Default,Profile\ *}/{Cache,Code\ Cache,GPUCache,DawnWebGPUCache,DawnGraphiteCache,Service\ Worker/CacheStorage}
  "$HOME"/.config/{Slack,obsidian,Code,GitHub\ Desktop}/{Cache,Code\ Cache,GPUCache,DawnGraphiteCache,DawnWebGPUCache}
  "$HOME"/.config/Slack/Service\ Worker/CacheStorage
  "$HOME"/.config/obsidian/Partitions/*/{Cache,Code\ Cache,GPUCache,DawnGraphiteCache,DawnWebGPUCache}
  "$HOME"/.config/Code/CachedData

  "$usb_home"/.cache/google-chrome/Default/{Cache,Code\ Cache,GPUCache}
  "$usb_home"/.cache/{chatgpt,ChatGPT}/{Default,codex-browser-app}/{Cache,Code\ Cache,GPUCache,DawnGraphiteCache,DawnWebGPUCache}
  "$HOME"/.var/app/com.slack.Slack/config/Slack/{Cache,Code\ Cache,GPUCache,DawnGraphiteCache,DawnWebGPUCache,Service\ Worker/CacheStorage}
    "$HOME/.var/app/app.zen_browser.zen/cache"
    "$HOME/.var/app/com.discordapp.Discord/cache"
    "$HOME/.var/app/com.discordapp.Discord/config/discord/Cache"
    "$HOME/.var/app/com.discordapp.Discord/config/discord/Code Cache"
    "$HOME/.var/app/com.discordapp.Discord/config/discord/GPUCache"
    "$HOME/.var/app/com.discordapp.Discord/config/discord/logs"
    "$HOME/.var/app/io.github.shiftey.Desktop/cache"
    "$HOME/.var/app/io.github.shiftey.Desktop/config/GitHub Desktop/Cache"
    "$HOME/.var/app/io.github.shiftey.Desktop/config/GitHub Desktop/Code Cache"
    "$HOME/.var/app/io.github.shiftey.Desktop/config/GitHub Desktop/GPUCache"
    "$HOME/.var/app/io.github.shiftey.Desktop/config/GitHub Desktop/logs"
    "$HOME/.var/app/md.obsidian.Obsidian/cache"
    "$HOME/.var/app/md.obsidian.Obsidian/config/obsidian/Cache"
    "$HOME/.var/app/md.obsidian.Obsidian/config/obsidian/Code Cache"
    "$HOME/.var/app/md.obsidian.Obsidian/config/obsidian/GPUCache"
    "$HOME/.var/app/io.github.freedoom.Phase1/cache"
    "$HOME/.var/app/com.github.tchx84.Flatseal/cache"
    "$HOME/snap/firefox/common/.cache"
    "$HOME/.config/google-chrome/Crash Reports"
    "$HOME/.config/google-chrome/component_crx_cache"
    "$HOME/.config/google-chrome/optimization_guide_model_store"
    "$HOME/.config/chromium/Cache"
    "$HOME/.config/chromium/Default/Cache"
    "$HOME/.config/chromium/Default/Code Cache"
    "$HOME/.config/chromium/Default/GPUCache"
    "$HOME/.config/chromium/Default/DawnCache"
    "$HOME/.config/chromium/GrShaderCache"
    "$HOME/.config/chromium/ShaderCache"
    "$HOME/.config/chromium/Crash Reports"
    "$HOME/.config/discord/Cache"
    "$HOME/.config/discord/Code Cache"
    "$HOME/.config/discord/GPUCache"
    "$HOME/.config/discord/logs"
    "$HOME/.config/GitHub Desktop/logs"
    "$HOME/.nvm/.cache"
    "$HOME/.npm/_npx"
    "$HOME/.npm/_logs"
  "$HOME"/.cache/{antigravity,codex}
)

# 설정된 Codex 홈은 USB 등 다른 파일시스템에 있을 수 있습니다.
release_roots=()
conversation_paths=()
for configured_home in "$HOME/.codex" "${CODEX_HOME:-}"; do
    [[ $configured_home == /* && -d $configured_home ]] || continue
    codex_dir=$(realpath -e -- "$configured_home") || continue
    [[ $codex_dir != / && $codex_dir != "$home_dir" ]] || continue
    release_root="$codex_dir/packages/standalone/releases"
    if [[ " ${release_roots[*]} " == *" $release_root "* ]]; then
        continue
    fi
    release_roots+=("$release_root")
    conversation_paths+=("$codex_dir/sessions")
    cache_paths+=("$codex_dir/tmp" "$codex_dir/log" "$codex_dir/logs")
done

is_safe_dir() {
    local path=$1
    [[ -d $path && -O $path && -r $path && -x $path &&
        $(realpath -e -- "$path") == "$path" ]] &&
        ! mountpoint -q -- "$path"
}

collect_targets() {
    local path release_root release active
    targets=()
    if [[ $1 == 1 || $1 == 4 ]]; then
        for release_root in "${release_roots[@]}"; do
            is_safe_dir "$release_root" || continue
            active=$(realpath -e -- "${release_root%/releases}/current") || continue
            [[ ${active%/*} == "$release_root" && -d $active ]] || continue
            for release in "$release_root"/*; do
                [[ $release != "$active" ]] && targets+=("$release")
            done
        done
    fi
    if [[ $1 == 2 || $1 == 4 ]]; then
        for path in "${cache_paths[@]}"; do
            # 홈 자체가 심볼릭 링크인 환경에서도 하위 링크는 따라가지 않습니다.
            [[ $path != "$HOME/"* ]] || path=$home_dir/${path#"$HOME/"}
            targets+=("$path")
        done
    fi
    if [[ $1 == 3 || $1 == 4 ]]; then
        targets+=("${conversation_paths[@]}")
    fi
}

cleanup() {
    local path answer active parent
    local count=0 failures=0
    local -a targets entries previewed=()
    collect_targets "$1"

    for path in "${targets[@]}"; do
        is_safe_dir "$path" || continue
        entries=("$path"/*)
        (( ${#entries[@]} )) || continue
        printf '\n%s\n' "$path"
        du -shx -- "$path" || continue
        printf '  %q\n' "${entries[@]##*/}"
        previewed+=("$path")
    done
    if (( ${#previewed[@]} == 0 )); then
        echo "삭제할 대상이 없습니다."
        return
    fi

    if [[ $1 == 2 ]]; then
        printf '\n위 캐시를 비우시겠습니까? [Y/n] '
    else
        [[ $1 == 1 ]] || echo "주의: 삭제한 Codex 대화 내역은 복구할 수 없습니다."
        printf '\n위 대상을 삭제하시겠습니까? [y/N] '
    fi
    if ! IFS= read -r answer; then
        echo "삭제를 취소했습니다."
        return
    fi
    case $answer in
        y|Y|yes|YES) ;;
        "") [[ $1 == 2 ]] || { echo "삭제를 취소했습니다."; return; } ;;
        *) echo "삭제를 취소했습니다."; return ;;
    esac

    for path in "${previewed[@]}"; do
        if ! is_safe_dir "$path"; then
            printf '경로가 변경되어 건너뜁니다: %s\n' "$path"
            failures=$((failures + 1))
            continue
        fi
        parent=${path%/*}
        if [[ $parent == */packages/standalone/releases ]]; then
            active=$(realpath -e -- "${parent%/releases}/current" 2>/dev/null) || active=
            if [[ ${active%/*} != "$parent" || ! -d $active || $active == "$path" ]]; then
                printf '현재 버전이 변경되어 건너뜁니다: %s\n' "$path"
                failures=$((failures + 1))
                continue
            fi
            if find -P "$path" -xdev -mindepth 1 -delete && rmdir -- "$path"; then
                count=$((count + 1))
                printf '삭제 완료: %s\n' "$path"
            else
                failures=$((failures + 1))
                printf '삭제 실패: %s\n' "$path" >&2
            fi
        elif find -P "$path" -xdev -mindepth 1 -delete; then
            count=$((count + 1))
            printf '비우기 완료: %s\n' "$path"
        else
            failures=$((failures + 1))
            printf '일부 내용을 지우지 못했습니다: %s\n' "$path" >&2
        fi
    done
    printf '완료: %d개, 실패 또는 건너뜀: %d개\n' "$count" "$failures"
}

wait_for_cache_menu() {
    echo
    printf "Enter를 누르면 캐시 비우기 메뉴로 돌아갑니다."
    read -r
}

while true; do
    clear 2>/dev/null || true
    echo
    echo "캐시 비우기"
    echo "----------------------------------------------------"
    echo "1. 이전 Codex 버전 파일 지우기"
    echo "2. 기타 캐시 지우기"
    echo "3. Codex 대화 내역 지우기"
    echo "4. 전부 지우기"
    echo "5. 돌아가기"
    echo "----------------------------------------------------"
    printf "선택: "
    IFS= read -r choice || exit 0

    case "$choice" in
        1)
            cleanup 1
            wait_for_cache_menu
            ;;
        2)
            cleanup 2
            wait_for_cache_menu
            ;;
        3)
            cleanup 3
            wait_for_cache_menu
            ;;
        4)
            cleanup 4
            wait_for_cache_menu
            ;;
        5) exit 0 ;;
        *)
            echo "1부터 5 사이의 번호를 입력하세요."
            wait_for_cache_menu
            ;;
    esac
done
