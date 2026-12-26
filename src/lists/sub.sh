# Подписка: загрузка и вывод ключей построчно -- в ucode (uc/presets.uc,
# cmd_sub). Адрес -- окружением или файлом /var/run/byway-sub.url (меню): аргументы видны всем в /proc/*/cmdline.

cmd_sub() {
    BW_SUB_URL=${1:-${BW_SUB_URL:-}} bw_uc sub
}

# У каждой вкладки свой запрос. В аргументах только случайный номер.
# Ответ с ключами не попадает в общий job log. Забирается один раз.
cmd_sub_panel() {
    case "$2" in ''|*[!0-9a-f]*) return 1 ;; esac
    [ "${#2}" = 32 ] || return 1
    _sub=/var/run/byway-sub-task-$2
    case "$1" in
      start)
        umask 077
        mkdir "$_sub" || return 1
        mv "/var/run/byway-sub-url-$2" "$_sub/url" || { rmdir "$_sub"; return 1; }
        _setsid=""
        command -v setsid >/dev/null 2>&1 && _setsid=setsid
        $_setsid "$0" sub-panel run "$2" </dev/null >/dev/null 2>&1 &
        echo started
        ;;
      run)
        trap 'rm -rf "$_sub"' EXIT
        trap 'exit 143' TERM
        trap '' HUP
        _rc=0
        BW_SUB_FILE=$_sub/url bw_uc sub > "$_sub/data" 2>&1 || _rc=$?
        printf '%s\n' "$_rc" > "$_sub/result.tmp"
        mv "$_sub/result.tmp" "$_sub/result"
        # Вкладка могла закрыться во время загрузки.
        _left=60
        while [ -f "$_sub/data" ] && [ "$_left" -gt 0 ]; do
            sleep 2
            _left=$((_left - 2))
        done
        ;;
      read)
        [ -f "/var/run/byway-sub-url-$2" ] && { echo pending; return 4; }
        [ -d "$_sub" ] || return 1
        [ -f "$_sub/result" ] || { echo waiting; return 3; }
        _rc=$(cat "$_sub/result")
        cat "$_sub/data"
        rm -f "$_sub/data"
        [ "$_rc" = 0 ]
        ;;
      *) return 1 ;;
    esac
}
