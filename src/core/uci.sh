# Чтение настроек byway из UCI.

# || true структурный: uci -q get на незаданной опции даёт 1, и VAR=$(u x) под
# set -e молча убивает скрипт. Закрыто здесь для всех опций сразу.
u() {
    if [ -n "${BW_IMPORT_UCI:-}" ]; then
        uci -q -p "$BW_IMPORT_UCI" get "byway.main.$1" || true
    else
        uci -q get "byway.main.$1" || true
    fi
}
