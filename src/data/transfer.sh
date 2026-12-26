# Перенос настроек: export, import, clear. Тело выгрузки, разбор и приём
# выгрузки, очистка -- в ucode (uc/transfer.uc). Здесь проверка пути, запись
# файла, сборка конфига, перезапуск и откат. Ключ в выгрузке -- только с
# --with-key; import кладёт прежнее в before-import.

tf_uc() {
    BW_OUT=$OUT BW_LISTS=$LISTS BW_ROUTES=$ROUTES_DIR BW_CONF=$CONF BW_ACCESS=$ACCESS bw_uc "$@"
}

cmd_clear() {
    tf_uc clear "${1:-}"
}

# Куда можно писать выгрузку и откуда читать. Панель вправе запускать только
# команды, перечисленные в acl.json (точные строки, без `export *`); эта
# проверка -- для консоли: без неё `byway export /etc/passwd` перезапишет
# системный файл от root. Системные каталоги
# закрыты, кроме своего /etc/byway; остальное открыто -- консоли не мешаем.
path_ok() {
    case "$1" in *..*) return 1 ;; esac
    # Судим по РАЗРЕШЁННОМУ пути, не по написанному: корень -- overlayfs,
    # /overlay/upper/etc/... -- тот же файл, что /etc/..., а симлинк из
    # разрешённого каталога (/tmp/x -> /etc) уводит туда же. readlink -f
    # разбирает и новый файл при существующем каталоге; не разобрал -- по
    # написанному.
    _pp=$(readlink -f "$1" 2>/dev/null) || _pp=""
    [ -n "$_pp" ] || _pp=$1
    case "$_pp" in
        # Свой каталог открыт для выгрузок, но не для СВОИХ рабочих файлов:
        # запись поверх config.json, byway.prev (откат автообновления) или
        # списков читается потом как своё и выглядит как порча данных.
        /etc/byway/config.json|/etc/byway/byway.prev|/etc/byway/prev.tgz|/etc/byway/.binmd5|\
        /etc/byway/dns-saved|/etc/byway/domains.lst|/etc/byway/subnets.lst|\
        /etc/byway/usage.tsv|/etc/byway/health.log|/etc/byway/presets/*|\
        /etc/byway/routes/*|/etc/byway/lang/*|\
        /etc/byway/before-import|/etc/byway/before-import/*|/etc/byway/.*) return 1 ;;
        # before-import -- копия для отката приёма, .* -- служебные метки
        # обновления: запись поверх них ломала откат (Ф9, п4-7, прогон 5).
        /etc/byway/*) return 0 ;;
        # Исключение: панель кладёт принимаемую выгрузку сюда (maint.js,
        # IMPORT_TMP), запрет ниже отверг бы её и приём из панели не
        # работал бы. Файл черновой, данных byway в нём нет.
        # /var/run -- ссылка на /tmp/run: readlink -f даёт второй путь.
        /var/run/byway-import.txt|/tmp/run/byway-import.txt) return 0 ;;
        # Рабочие файлы в памяти -- тоже свои: выгрузка поверх черновика
        # конфига или журнала обращений ломает byway. Они живут в /var/run
        # (/tmp/run): прежде закрыт был только /tmp/byway-* (Ф9, п4-7).
        /tmp/byway-*|/tmp/run/byway*|/var/run/byway*) return 1 ;;
        # /www -- корень uhttpd: файл отдаётся по http без авторизации, chmod
        # 600 не спасает (читает тот же root). /overlay и /rom -- системные
        # файлы под другими именами.
        /etc/*|/usr/*|/bin/*|/sbin/*|/lib/*|/proc/*|/sys/*|/dev/*|\
        /www/*|/overlay/*|/rom/*) return 1 ;;
        *) return 0 ;;
    esac
}

cmd_export() {
    # Без ключа ПО УМОЛЧАНИЮ (с 0.3.0): выгрузку чаще пересылают, чем
    # восстанавливают, а ключ в ней -- доступ к VPN. --no-key принят для
    # старых команд.
    _nokey=1; _dest=""
    for _a in "$@"; do
        case "$_a" in
            --no-key)   _nokey=1 ;;
            --with-key) _nokey=0 ;;
            -*)       die "byway export [файл] [--with-key]" ;;
            *)        _dest="$_a" ;;
        esac
    done

    if [ -z "$_dest" ]; then
        tf_uc export "$_nokey"
        return 0
    fi
    # Каталог файлом не считается: `export /tmp` отвечал «выгружено: /tmp
    # (0 байт)», а файл ложился в /tmp/tmp.new.PID (Ф9, п3-20).
    [ -d "$_dest" ] && dief "это каталог, нужен файл: %s" "$_dest"
    path_ok "$_dest" || die "сюда писать нельзя: системные каталоги закрыты"
    # Под umask 077 во временный файл и mv -- как в cmd_report. Имя -- mktemp:
    # предсказуемое «новое.$$» подкладывалось симлинкой, и ключ ложился в
    # чужой файл, а root обнулял выбранный (аудит 0.4.3).
    _tmp=$(mktemp "${_dest}.new.XXXXXX") || dief "не записан: %s" "$_dest"
    ( umask 077; tf_uc export "$_nokey" > "$_tmp" ) || { rm -f "$_tmp"; dief "не записан: %s" "$_dest"; }
    mv "$_tmp" "$_dest" || { rm -f "$_tmp"; dief "не записан: %s" "$_dest"; }
    sayf "выгружено: %s (%s байт)" "$_dest" "$(wc -c < "$_dest")"
    if [ "$_nokey" = 1 ]; then
        # Без ключа -- не значит без служебных данных: имя роутера, списки,
        # метки направлений и порты остаются (аудит 0.4.3).
        say "ключ не записан; но в файле остаются имя роутера, списки, метки направлений и порты — показывать по нужде, не публиковать"
    else
        warn "в файле лежит ключ от VPN — никуда не выкладывать"
    fi
}

tf_back() { # копия, рабочий файл
    if [ ! -f "$1" ]; then
        [ ! -e "$2" ] && [ ! -L "$2" ] || rm -f "$2"
        return
    fi
    cmp -s "$1" "$2" && return 0
    if cp -p "$1" "$2.import-undo" && mv -fT "$2.import-undo" "$2"; then return 0; fi
    rm -f "$2.import-undo"
    return 1
}

tf_import_finish() {
    if [ -f "$_bak/.pending" ]; then tf_undo || :; fi
    case "$_src" in /var/run/byway-import.txt) rm -f "$_src" ;; esac
    if [ -d "$_ilock/uci" ]; then
        rm -f "$_ilock/uci/byway" "$_ilock/uci/byway_key"
        rmdir "$_ilock/uci"
    fi
    rm -f "$_ilock/pid" "$_ilock/byway"
    rmdir "$_ilock"
}

cmd_import() {
    _nokey=0; _src=""
    for _a in "$@"; do
        case "$_a" in
            --no-key) _nokey=1 ;;
            -*)       die "byway import ФАЙЛ [--no-key]" ;;
            *)        _src="$_a" ;;
        esac
    done
    [ -n "$_src" ] || die "byway import ФАЙЛ [--no-key] — файл от byway export"
    path_ok "$_src" || die "отсюда читать нельзя: системные каталоги закрыты"
    [ -r "$_src" ] || dief "не читается: %s" "$_src"
    # Файл панели (/var/run/byway-import.txt) после приёма не нужен: в нём ключ.
    # Копию конфига в before-import ловушка НЕ трогает: она -- ради отката
    # после удачного приёма, меню и панель на неё ссылаются.
    # Прерванный приём (Ctrl+C, TERM) откатывается: непроверенные правки
    # лежали бы дельтой UCI, и их унёс бы следующий commit (Ф9, п2-36).
    _ilock=$LIST_LOCK
    take_lock "$_ilock" "$(_t 'Импорт настроек')" || die "импорт уже идёт"
    _bak=$LISTS/before-import
    trap tf_import_finish EXIT
    trap 'exit 129' HUP
    trap 'exit 130' INT
    trap 'exit 143' TERM
    # Не затираем копию, если предыдущий импорт прервался.
    [ ! -f "$_bak/.pending" ] || tf_undo || exit 1
    mkdir -m 700 "$_ilock/uci"
    # Сборка читает отложенные настройки импорта. Остальные команды byway
    # работают с обычной дельтой и не могут снять или записать эту.
    export BW_IMPORT_UCI=$_ilock/uci
    tf_uc import "$_src" "$_nokey" || exit $?

    # Проверка сборкой: cmd_gen пишет во временный файл и переносит его после
    # проверки движком, боевой конфиг не портится. Подоболочка нужна: cmd_gen
    # на неудаче делает exit, без неё откат ниже не выполнился бы.
    # Голый `uci commit` при полном флеше обнулил бы файл с ключом (Ф9, п2-35).
    # Ключи -- своим пакетом byway_key, первыми (Ф9, п1-12): без места на
    # них прежний способ подключения не меняется.
    if (cmd_gen) && { [ ! -f /etc/config/byway_key ] || bw_uc ucommit byway_key; } && bw_uc ucommit byway; then
        # Записано: дальше откатывать нечего.
        rm -f "$_bak/.pending" || die "не завершён импорт настроек"
        unset BW_IMPORT_UCI
        # Перезапуск -- сами: reload по `uci commit byway` сравнивает собранный
        # конфиг с прежним, а он уже собран нами и совпадает -- движок остался
        # бы на старых настройках.
        if [ "$(u enabled)" = "1" ]; then
            warn "перезапуск службы — туннель прервётся на несколько секунд"
            # Судим ДЕЛОМ, не кодом возврата: rc.common при USE_PROCD=1 берёт
            # код у service_started, а он 0 на всех ветках, включая «движок
            # не поднялся».
            /etc/init.d/byway restart >/dev/null 2>&1 || true
            _iw=0
            while [ "$_iw" -lt 12 ] && [ -z "$(xray_pid)" ]; do
                _iw=$((_iw + 1)); sleep 1
            done
            if [ -n "$(xray_pid)" ]; then
                say "применено, служба перезапущена"
            else
                warn "применено, но движок не поднялся — смотреть: logread -e byway"
            fi
        else
            say "применено. byway выключен настройкой -- включить: byway on"
        fi
    else
        warn "конфиг не собрался — прежние настройки возвращаются на место"
        tf_undo || exit 1
        die "настройки из файла не приняты, прежние на месте"
    fi
}

# Откат знает, какие списки импорт готовился заменить, включая новые файлы.
tf_undo() {
    _failed=0
    if [ -n "${BW_IMPORT_UCI:-}" ]; then
        uci -q -t "$BW_IMPORT_UCI" revert byway || true
        uci -q -t "$BW_IMPORT_UCI" revert byway_key || true
    fi
    tf_back "$_bak/config" "$CONF" || _failed=1
    tf_back "$_bak/config_key" /etc/config/byway_key || _failed=1
    while IFS= read -r _name; do
        case "$_name" in
            domains.lst|subnets.lst) _dest=$LISTS/$_name ;;
            routes/*.lst) _dest=$ROUTES_DIR/${_name#routes/} ;;
            *) continue ;;
        esac
        if [ -f "$_dest.import-new" ]; then
            # Пока черновик рядом, исходный файл ещё на месте.
            rm -f "$_dest.import-new" || _failed=1
        else
            tf_back "$_bak/$_name" "$_dest" || _failed=1
        fi
    done < "$_bak/.pending"
    if [ "$_failed" != 0 ] || ! rm -f "$_bak/.pending"; then
        warnf "откат импорта не завершён — копия в %s" "$_bak"
        return 1
    fi
    # Сборка могла пройти до отказа UCI: вернуть конфиг движка по прежним.
    (unset BW_IMPORT_UCI; cmd_gen) >/dev/null 2>&1 || true
}
