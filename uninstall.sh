#!/bin/sh
#
# Удаление byway с OpenWrt.
#
# Установщик кладёт этот файл на роутер как `byway-uninstall`, поэтому
# зовут его по имени, а не через `sh`:
#
#     byway-uninstall            снять byway, настройки и списки оставить
#     byway-uninstall --purge    снять всё, включая ключ и списки
#     byway-uninstall --dry-run  показать, что было бы сделано, не делая (или DRY_RUN=1)
#
# Порядок здесь важнее содержания. byway уводит dnsmasq на свой DNS-вход, и
# если сначала удалить программу, а потом спохватиться, дом останется с
# резолвером, указывающим в пустоту: без DNS вообще, без автоматического
# выхода, чинить только руками из локальной сети.
#
# Поэтому первым делом -- вернуть dnsmasq, и только потом всё остальное.
#
# Сухой прогон не роскошь: удаление проверяют по-настоящему ровно один раз и
# на работающем роутере. Так порядок шагов виден заранее.

set -e

# Язык берётся из настройки byway -- той самой, что выбрали при установке.
# Словарь внутри файла: --purge сносит /etc/byway вместе со словарями byway,
# и последние строки удаления читались бы уже не на том языке.
case "$(uci -q get byway.main.lang 2>/dev/null)" in en) LANG_EN=1 ;; *) LANG_EN=0 ;; esac

t() {
    [ "$LANG_EN" = 1 ] || { printf %s "$1"; return 0; }
    case "$1" in
      "── 1. Сеть возвращается в исходное ──") printf %s "── 1. The network goes back to how it was ──" ;;
      "byway-uninstall [--purge | --dry-run]: снять byway; --purge — и настройки с ключом; --dry-run — только показать") printf %s "byway-uninstall [--purge | --dry-run]: remove byway; --purge also removes the settings and the key; --dry-run only shows what would happen" ;;
      "непонятный довод:") printf %s "unknown argument:" ;;
      "было бы:") printf %s "would be:" ;;
      "программы byway уже нет — остатки убираются по одному") printf %s "the byway program is already gone — removing its leftovers one by one" ;;
      "сетевые правила byway не сняты с первой попытки -- повтор через 5 секунд") printf %s "byway's network rules were not removed on the first try -- retrying in 5 seconds" ;;
      "сетевые правила byway (nft, маршрут) НЕ сняты — уйдут при перезагрузке роутера: reboot") printf %s "byway's network rules (nft, route) were NOT removed — they go away when the router reboots: reboot" ;;
      "dnsmasq всё ещё смотрит в byway — исправляется") printf %s "dnsmasq still points at byway — fixing that" ;;
      "DNS роутера больше не идёт через byway") printf %s "the router's DNS no longer goes through byway" ;;
      "── 2. Служба ──") printf %s "── 2. The service ──" ;;
      "остановлена и снята с автозапуска") printf %s "stopped and removed from autostart" ;;
      "── 3. Задачи cron ──") printf %s "── 3. Cron jobs ──" ;;
      "убрать из crontab строки, показанные выше") printf %s "remove the crontab lines shown above" ;;
      "задачи byway убраны") printf %s "the byway jobs are removed" ;;
      "── 4. Правило firewall ──") printf %s "── 4. The firewall rule ──" ;;
      "правило для гостевой сети убрано") printf %s "the rule for the guest network is removed" ;;
      "── 5. Файлы ──") printf %s "── 5. Files ──" ;;
      "очистить кэш меню LuCI:") printf %s "clear the LuCI menu cache:" ;;
      "программа и панель удалены") printf %s "the program and the panel are removed" ;;
      "пути byway убраны из /etc/sysupgrade.conf") printf %s "byway paths removed from /etc/sysupgrade.conf" ;;
      "пользователь byway удалён") printf %s "the byway user removed" ;;
      "── 6. Настройки и списки ──") printf %s "── 6. Settings and lists ──" ;;
      "удалены, включая ключ VPN") printf %s "removed, the VPN key included" ;;
      "── 6. Настройки и списки ОСТАВЛЕНЫ ──") printf %s "── 6. Settings and lists are KEPT ──" ;;
      "файлы настроек byway не удалились: /etc/config/byway, /etc/config/byway_key") printf %s "byway settings files were not removed: /etc/config/byway, /etc/config/byway_key" ;;
      "    /etc/config/byway, byway_key и /etc/byway/ на месте") printf %s "    /etc/config/byway, byway_key and /etc/byway/ are still there" ;;
      "    удалить вместе с ключом: byway-uninstall --purge") printf %s "    remove them together with the key: byway-uninstall --purge" ;;
      "это был сухой прогон — на роутере ничего не изменилось") printf %s "that was a dry run — nothing on the router changed" ;;
      "Готово. byway удалён, интернет идёт напрямую.") printf %s "Done. byway is removed, traffic goes direct." ;;
      "Что НЕ трогалось: движок Xray-core, настройки сети, пакеты (curl, unzip, kmod-nft-tproxy, kmod-nft-socket).") printf %s "What was NOT touched: the Xray core, your network settings, packages (curl, unzip, kmod-nft-tproxy, kmod-nft-socket)." ;;
      "Что НЕ трогалось: настройки сети, пакеты (curl, unzip, kmod-nft-tproxy, kmod-nft-socket).") printf %s "What was NOT touched: your network settings, packages (curl, unzip, kmod-nft-tproxy, kmod-nft-socket)." ;;
      "движок удалён: %s шт.") printf %s "the core is removed: %s file(s)" ;;
      "движок по пути, указанному вручную, оставлен: %s") printf %s "the core at the manually set path is kept: %s" ;;
      "движок из пакетов OpenWrt оставлен -- он мог стоять до byway и нужен не только ему") printf %s "the core from OpenWrt packages is kept -- it may predate byway and may be used by something else" ;;
      "  снять вручную: %s") printf %s "  remove by hand: %s" ;;
      "было бы сделано:") printf %s "would be done:" ;;
      "следов byway в настройках DNS нет — dnsmasq не трогается") printf %s "no trace of byway in the DNS settings — dnsmasq is left alone" ;;
      "остановить фоновые процессы byway:") printf %s "stop the background byway processes:" ;;
      "СУХОЙ ПРОГОН: ничего не меняется") printf %s "DRY RUN: nothing is being changed" ;;
      "вычеркнуть из /etc/sysupgrade.conf строк: ") printf %s "lines to remove from /etc/sysupgrade.conf: " ;;
      "byway-uninstall — только от root") printf %s "byway-uninstall — root only" ;;
      "идёт обновление byway — дождитесь окончания и повторите") printf %s "a byway update is running — wait for it to finish and try again" ;;
      "/usr/bin/byway — чужой симлинк, оставлен") printf %s "/usr/bin/byway is someone else's symlink, left alone" ;;
      "/usr/bin/byway — чужой файл, оставлен") printf %s "/usr/bin/byway is someone else's file, left alone" ;;
      *) printf %s "$1" ;;
    esac
}

# Сухой прогон: итоги -- с пометкой, а не прошедшим временем, будто всё уже
# сделано (Ф9, п3-49). Заголовки шагов -- как есть.
_say()  {
    case "${DRY:-0}:$1" in
        1:──*|0:*) printf '\033[1;32m[*]\033[0m %s\n' "$1" ;;
        *) printf '\033[1;32m[*]\033[0m \033[2m%s\033[0m %s\n' "$(t 'было бы:')" "$1" ;;
    esac
}
_warn() { printf '\033[1;33m[!]\033[0m %s\n' "$1"; }
say()  { _say  "$(t "$1")"; }
warn() { _warn "$(t "$1")"; }
sayf()  { _f=$(t "$1"); shift; _say  "$(printf "$_f" "$@")"; }
warnf() { _f=$(t "$1"); shift; _warn "$(printf "$_f" "$@")"; }

# Удаление от непривилегированного пользователя могло сообщить об успехе
# после отказа в каждом действии.
[ "$(id -u)" = 0 ] || { warn "byway-uninstall — только от root"; exit 1; }
# install.sh может работать отдельно от оболочки byway update.
_up_pid=$(cat /var/run/byway-update.lock/pid 2>/dev/null || true)
if { [ -n "$_up_pid" ] && kill -0 "$_up_pid" 2>/dev/null; } ||
   pgrep -f '^([^ ]*/)?ucode .*[/]byway\.(uc|ucc) update( |$)' >/dev/null 2>&1 ||
   pgrep -f '^([^ ]*/)?(ash|bash|sh) ([^ ]*/)?install\.sh( |$)' >/dev/null 2>&1; then
    warn "идёт обновление byway — дождитесь окончания и повторите"
    exit 1
fi

DRY=${DRY_RUN:-0}
PURGE=0
# Незнакомый довод -- отказ: --help, -h и привычный --dry-run запускали
# настоящее удаление (Ф9, п4-85).
# Все доводы, а не только первый: «--purge --dry-run» выполнял настоящее
# удаление с ключом -- второй довод молча пропускался (Ф9, прогон 5).
for _arg in "$@"; do
    case "$_arg" in
        --purge) PURGE=1 ;;
        --dry-run) DRY=1 ;;
        -h|--help)
            printf '%s\n' "$(t 'byway-uninstall [--purge | --dry-run]: снять byway; --purge — и настройки с ключом; --dry-run — только показать')"
            exit 0 ;;
        *)
            _warn "$(t 'непонятный довод:') $_arg"
            printf '%s\n' "$(t 'byway-uninstall [--purge | --dry-run]: снять byway; --purge — и настройки с ключом; --dry-run — только показать')"
            exit 1 ;;
    esac
done

# Всё, что меняет систему, идёт ЧЕРЕЗ do_ и только через него. Второй ветки
# «а если прогон не сухой» здесь нет намеренно: 2026-09-04 такая ветка
# осталась в шаге 1, определение do_ при правке не вставилось, и «сухой»
# прогон выполнил настоящий plumb off -- дом остался без резолвера. Когда
# другого пути нет, пропавшая функция даёт 127 на первом шаге, до вреда.
do_() {
    if [ "$DRY" = "1" ]; then
        printf '    \033[2m%s\033[0m %s\n' "$(t 'было бы сделано:')" "$*"
    else
        "$@" >/dev/null 2>&1 || true
    fi
}

# Рестарт dnsmasq -- глухой к HUP: ssh может оборваться ровно в эти секунды
# без DNS, и init-скрипт, убитый на полпути, оставил бы dnsmasq лежать (так
# же pl_dns_restart в plumb.uc).
dns_restart_() { do_ sh -c 'trap "" HUP INT PIPE; exec /etc/init.d/dnsmasq restart'; }

[ "$DRY" = "1" ] && warn "СУХОЙ ПРОГОН: ничего не меняется"

# Пакетный менеджер -- ради ОДНОГО совета: чем снять движок из прошивки.
# Глагол у них разный: `apk del`, но `opkg remove`. Совет с чужим глаголом
# не работает, и на этом уже обжигались с `opkg add`.
PKG=""
command -v apk  >/dev/null 2>&1 && PKG=apk
[ -z "$PKG" ] && command -v opkg >/dev/null 2>&1 && PKG=opkg
PKG_DEL=del
[ "$PKG" = opkg ] && PKG_DEL=remove


# Канарейка Firefox: dns_up byway дописывает её в server рядом со своим адресом.
CANARY=/use-application-dns.net/

# Следы byway, по которым dnsmasq и маршрут признаются СВОИМИ. Вторым
# запуском (--purge после обычного удаления) программы и снимка уже нет, а
# 127.0.0.42 и таблицу 100 по умолчанию занимают и podkop, и passwall:
# опознавать своё по одному значению значило ломать поставленное после
# byway. Берётся до первого шага.
_ours=0
[ -x /usr/local/bin/byway ] && _ours=1
[ -f /etc/byway/dns-saved ] && _ours=1
nft list tables 2>/dev/null | grep -q 'inet byway$' && _ours=1

# Убрать свой адрес и канарейку из server; noresolv снять, если не осталось
# ни одного апстрима (записи вида /домен/адрес апстримами не считаются).
dns_strip_own() {   # 1 -- свой адрес
    do_ uci -q del_list "dhcp.@dnsmasq[0].server=$1"
    do_ uci -q del_list "dhcp.@dnsmasq[0].server=$CANARY"
    _up=""
    for _s in $(uci -q get dhcp.@dnsmasq[0].server 2>/dev/null || true); do
        case "$_s" in /*) ;; *) _up=1 ;; esac
    done
    [ -n "$_up" ] || do_ uci -q delete dhcp.@dnsmasq[0].noresolv
}

echo
say "── 1. Сеть возвращается в исходное ──"

if [ -x /usr/local/bin/byway ]; then
    # ⚠️ Итог ЧИТАЕМ. Обёртка do_ глушит и вывод, и код возврата, а plumb off
    # может не сделать ничего и вернуть единицу -- например на занятом замке
    # обвязки. Тогда правила nft, маршрут и резолвер оставались висеть, а
    # удаление докладывало об успехе. Найдено третьим аудитом 2026-09-07.
    # По DRY, а не по DRY_RUN: флаг --dry-run ставит только DRY, и «сухой»
    # прогон флагом снимал перехват по-настоящему (Ф9, прогон 5).
    if [ "$DRY" = "1" ]; then
        do_ /usr/local/bin/byway plumb off
    elif /usr/local/bin/byway plumb off >/dev/null 2>&1; then
        :
    else
        warn "сетевые правила byway не сняты с первой попытки -- повтор через 5 секунд"
        sleep 5
        /usr/local/bin/byway plumb off >/dev/null 2>&1 ||
            warn "сетевые правила byway (nft, маршрут) НЕ сняты — уйдут при перезагрузке роутера: reboot"
    fi
else
    warn "программы byway уже нет — остатки убираются по одному"
    # ВОЗВРАЩАЕМ прежние адреса, а не стираем список. Стереть целиком можно
    # ровно в одном случае -- когда есть снимок и в нём записано, что именно
    # вернуть. Снимка чаще всего НЕТ: обычная уборка удаляет его последней
    # строкой возврата, и та же уборка --purge приходит вторым запуском уже
    # без него. Прежняя редакция в этом случае удаляла список и коммитила
    # пустоту во флеш: пропадали и апстримы, вписанные руками, и раздельный
    # резолв вида server=/nas.lan/192.168.1.5, и гашение канарейки Firefox.
    # Интернет не падал (noresolv снят, dnsmasq уходит на resolv.conf.auto),
    # поэтому связать пропажу с удалением byway было нечем -- а скрипт в этот
    # самый момент печатает «настройки сети не трогались».
    _mine=$(uci -q get byway.main.dns_listen 2>/dev/null || true)
    [ -n "$_mine" ] || _mine=127.0.0.42
    # Незакоммиченная дельта byway (dns_up) не должна уйти во флеш вместе с
    # нашим commit.
    if [ "$_ours" = 1 ]; then do_ uci -q revert dhcp; fi
    # С 0.4.0 byway в UCI dnsmasq не пишет: править его есть смысл, только
    # если там снимок или свой адрес от прежней версии.
    _inuci=0
    case " $(uci -q get dhcp.@dnsmasq[0].server 2>/dev/null || true) " in
      *" $_mine "*) _inuci=1 ;;
    esac
    [ -f /etc/byway/dns-saved ] && _inuci=1
    if [ "$_ours" != 1 ] || [ "$_inuci" != 1 ]; then
        [ "$_ours" = 1 ] || warn "следов byway в настройках DNS нет — dnsmasq не трогается"
    elif [ -f /etc/byway/dns-saved ]; then
        # ⚠️ Запоминаем ТЕКУЩИЙ список до удаления: в нём могли появиться
        # доменные записи (server=/nas.lan/192.168.1.5), заведённые уже после
        # снимка -- руками или на странице DHCP. В снимок они не попали, а
        # возврат по снимку сносил их вместе со всем списком. В самом byway
        # (dns_down) это починено, а сюда, в ручную ветку, правка не доехала.
        # Найдено третьим аудитом 2026-09-07.
        _dcur=$(uci -q get dhcp.@dnsmasq[0].server 2>/dev/null || true)
        do_ uci -q delete dhcp.@dnsmasq[0].server
        _dseen=" "
        for _s in $(sed -n 's/^server=//p' /etc/byway/dns-saved); do
            case "$_dseen" in *" $_s "*) continue ;; esac
            _dseen="$_dseen$_s "
            do_ uci add_list "dhcp.@dnsmasq[0].server=$_s"
        done
        # Возвращаем только доменные записи: всё прочее -- апстримы, и про них
        # решает снимок.
        for _s in $_dcur; do
            case "$_s" in /*) ;; *) continue ;; esac
            case "$_dseen" in *" $_s "*) continue ;; esac
            case "$_s" in *"$_mine"*|"$CANARY") continue ;; esac
            _dseen="$_dseen$_s "
            do_ uci add_list "dhcp.@dnsmasq[0].server=$_s"
        done
        if [ "$(sed -n '1s/^noresolv=//p' /etc/byway/dns-saved)" = "1" ]; then
            do_ uci set dhcp.@dnsmasq[0].noresolv=1
        else
            do_ uci -q delete dhcp.@dnsmasq[0].noresolv
        fi
    else
        # Снимка нет -- знаем только СВОЙ адрес и убираем поимённо его.
        # Чужие записи не наши, чтобы их судьбу решать: человек мог держать
        # на петле и свой резолвер (https-dns-proxy, stubby), и снести его
        # заодно значило бы повторить ту же беду с другой стороны.
        # noresolv снимаем, только если резолвить стало нечем. Он мог стоять
        # у человека и до byway, вместе с его собственными адресами.
        dns_strip_own "$_mine"
    fi
    if [ "$_ours" = 1 ] && [ "$_inuci" = 1 ]; then
        do_ uci commit dhcp
        dns_restart_
    fi
    do_ nft delete table inet byway
    do_ nft delete table inet byway_block
    # Добавка dnsmasq от kill switch: без неё домены из списка так и
    # остались бы отвечающими 0.0.0.0 после удаления byway.
    #
    # Каталог спрашиваем у самого dnsmasq, как это делает byway, а не задаём
    # шаблоном. Имя содержит хеш секции UCI (/tmp/dnsmasq.cfg01411c.d) и
    # меняется после сброса; на части прошивок каталог называется просто
    # /tmp/dnsmasq.d, а человек может задать свой через option confdir. На
    # таком роутере зашитый шаблон не находил ничего и шаг проходил молча --
    # а файл продолжал отвечать 0.0.0.0 на весь список доменов и переживал
    # перезагрузку, уже после удаления byway. Объяснить это было нечем:
    # программы нет, правил нет, половина интернета не открывается.
    _cdir=$(grep -h '^conf-dir=' /var/etc/dnsmasq.conf.* 2>/dev/null |
            head -1 | cut -d= -f2- | cut -d, -f1)
    # Там же файл, которым byway с 0.4.0 уводит резолвер на себя
    # (byway-dns.conf): без программы он слал бы весь DNS дома в пустоту.
    _bcr=0; _bseen=" "
    for _bc in "${_cdir:-/нет}/byway-block.conf" "${_cdir:-/нет}/byway-dns.conf" \
               /tmp/dnsmasq.*.d/byway-block.conf /tmp/dnsmasq.*.d/byway-dns.conf \
               /tmp/dnsmasq.d/byway-block.conf /tmp/dnsmasq.d/byway-dns.conf; do
        case "$_bseen" in *" $_bc "*) continue ;; esac
        _bseen="$_bseen$_bc "
        [ -f "$_bc" ] && { do_ rm -f "$_bc"; _bcr=1; }
    done
    [ "$_bcr" = 1 ] && dns_restart_
    # Правил с меткой может накопиться несколько: ip rule add при каждом
    # подъёме добавляет новое, не заменяя прежнее. Ищем СВОЁ -- по метке, а
    # не по одной таблице: 100 с fwmark занимают и openclash, и passwall,
    # и по «lookup 100» мы бы крутились на чужом правиле, пока не кончатся
    # попытки. `ip rule del` с нашей меткой чужого не тронет.
    # Метку берём из настройки, а не зашитую: она настраивается, и с чужим
    # значением удаление искало бы не своё правило -- оставило бы своё висеть
    # и в следующий раз попыталось бы снять соседское.
    # Форма -- как у byway (st_mark): ip rule печатает метку строчными без
    # ведущих нулей, и сырая «0x00100000» не находила своё правило (Ф9,
    # п4-86). И та, с которой правило заведено (/var/run/byway-mark), если
    # метку с тех пор сменили. IPv6 -- тоже: прежде оставался (п4-32).
    _mk=$(uci -q get byway.main.mark 2>/dev/null || true)
    _mk=$(printf '0x%x' "${_mk:-0x100000}" 2>/dev/null || true)
    case "$_mk" in 0x0|'') _mk=0x100000 ;; esac
    _mo=$(cat /var/run/byway-mark 2>/dev/null || true)
    for _m in $_mk $_mo; do
        for _f in "" -6; do
            for _i in 1 2 3 4 5; do
                ip $_f rule show 2>/dev/null |
                    grep -qE "fwmark $_m(/$_m)?[[:space:]]+lookup 100([[:space:]]|$)" || break
                do_ ip $_f rule del fwmark "$_m/$_m" lookup 100
                [ "$DRY" = "1" ] && break
            done
        done
    done
    # Точечно, а не flush. Таблица общая: flush стирал бы и `local default`
    # соседа по tproxy, и у него ложился бы весь трафик -- при удалении
    # ЧУЖОЙ программы. Свой маршрут один и известен.
    # И маршрут -- только если он поставлен byway (метка PL_RT_MINE в
    # uc/plumb.uc): таблицу 100 соседа по tproxy сносить нельзя. До 0.4.0
    # метка лежала в /tmp -- обновлённый без перезагрузки держит её там (н1-22).
    if [ -e /var/run/byway-route-mine ] || [ -e /tmp/byway-route-mine ]; then
        do_ ip route del local default dev lo table 100
        do_ rm -f /var/run/byway-route-mine /tmp/byway-route-mine
    fi
    if [ -e /var/run/byway-route-mine6 ] || [ -e /tmp/byway-route-mine6 ]; then
        do_ ip -6 route del local ::/0 dev lo table 100
        do_ rm -f /var/run/byway-route-mine6 /tmp/byway-route-mine6
    fi
    do_ rm -f /var/run/byway-mark
fi

# Проверяем, а не верим на слово: остаться без DNS дороже лишней проверки.
# Условие именно такое: noresolv=1 мог стоять у человека И ДО byway, вместе
# с его собственными резолверами. Признак беды -- НАШ адрес всё ещё в списке
# server, то есть возврат не состоялся.
# `|| true` обязателен: у присваивания код берётся от подстановки, а
# `uci -q get` возвращает единицу, когда опции просто НЕТ -- то есть на
# роутере с настройками по умолчанию. Без него удаление обрывалось
# ровно здесь, сразу после первого шага: файлы, задачи cron, правила
# файрвола и панель оставались на месте, а человек видел молчание и код 1.
# Поймано на стенде 23.05.6, воспроизводится на любой чистой системе.
_lst=" $(uci -q get dhcp.@dnsmasq[0].server 2>/dev/null || true) "
_own=$(uci -q get byway.main.dns_listen 2>/dev/null || echo 127.0.0.42)
[ -n "$_own" ] || _own=127.0.0.42
# С 0.4.0 резолвер уводит файл в каталоге добавок -- он тоже признак беды.
_dnsf=""
for _f in /tmp/dnsmasq.*.d/byway-dns.conf /tmp/dnsmasq.d/byway-dns.conf; do
    [ -f "$_f" ] && _dnsf=$_f
done
if [ "$DRY" != "1" ] && [ -n "$_dnsf" ]; then
    warn "dnsmasq всё ещё смотрит в byway — исправляется"
    do_ rm -f "$_dnsf"
    dns_restart_
fi
if [ "$DRY" != "1" ] && [ "$_ours" = 1 ] && [ "${_lst#* $_own }" != "$_lst" ]; then
    warn "dnsmasq всё ещё смотрит в byway — исправляется"
    # Дельта byway, не дошедшая до flash, уходит целиком: коммит записал бы
    # её вместе с noresolv=1.
    do_ uci -q revert dhcp
    # Убираем ТОЛЬКО свой адрес и канарейку, чужие записи остаются на месте.
    dns_strip_own "$_own"
    do_ uci commit dhcp
    dns_restart_
fi
say "DNS роутера больше не идёт через byway"

echo
say "── 2. Служба ──"
# Служба может быть уже снята, а начатое ею в фоне (или сторожем) живёт.
_bg=$(pgrep -f '/usr/(local/)?bin/[b]yway (engine|update|job|watch)' 2>/dev/null || true)
if [ -n "$_bg" ]; then
    if [ "$DRY" = "1" ]; then
        do_ "$(t 'остановить фоновые процессы byway:') $_bg"
    else
        # shellcheck disable=SC2086
        kill $_bg 2>/dev/null || true
        for _w in 1 2 3 4 5 6 7 8 9 10; do
            pgrep -f '/usr/(local/)?bin/[b]yway (engine|update|job|watch)' >/dev/null 2>&1 || break
            sleep 1
        done
    fi
fi
[ "$DRY" = "1" ] || rm -rf /var/run/byway-engine.lock 2>/dev/null || true
if [ -x /etc/init.d/byway ]; then
    do_ /etc/init.d/byway stop
    do_ /etc/init.d/byway disable
    do_ rm -f /etc/init.d/byway /etc/rc.d/S90byway /etc/rc.d/S21byway /etc/rc.d/K10byway
    # Журнал обращений в памяти: до перезагрузки занимал бы её зря.
    do_ rm -rf /var/run/byway
    # Часть byway на ucode, вырезанная из программы, и её байткод.
    do_ rm -f /var/run/byway.uc /var/run/byway.ucc /var/run/byway.ucc.try
    # Рабочие файлы и метки в памяти (склейки списков, проверки, метки
    # перехвата): программы больше нет, держать их до перезагрузки незачем.
    do_ rm -rf /var/run/byway-* /var/run/byway.applied /var/run/byway.pid /var/run/byway.nft /tmp/byway-pkg.log
    say "остановлена и снята с автозапуска"
    # Собранный конфиг хранит ключ второй копией: службы больше нет, и файл не
    # нужен — при следующей установке byway соберёт его заново (аудит 0.4.3).
    # /etc/config/byway и byway_key остаются: это настройки, их не трогаем.
    [ -f /etc/byway/config.json ] && do_ rm -f /etc/byway/config.json
fi
# Пользователь, от которого работал движок: строки дописал user_add в конец,
# удаление по имени возвращает файлы к виду до установки.
if grep -q '^byway:' /etc/passwd /etc/group 2>/dev/null; then
    do_ sed -i '/^byway:/d' /etc/passwd /etc/group /etc/shadow
    do_ rm -f /var/run/byway-caps.json
    say "пользователь byway удалён"
fi

echo
say "── 3. Задачи cron ──"
# Режем по вызову, а не по слову «byway». Голая подстрока уносила и чужие
# строки: ночную копию `tar czf /root/lists.tgz /etc/byway`, свой
# byway-notify.sh. Хватился бы человек в тот день, когда копия понадобилась,
# и связать пропажу с удалением byway месяцем раньше было бы нечем.
# Установщик заводит три задачи (watch, stat, pulse), и все опознаются по вызову.
CRON_RE='^[^#]*/byway[[:space:]]\{1,\}\(watch\|stat\|pulse\)\([[:space:]]\|$\)'
if crontab -l 2>/dev/null | grep -q "$CRON_RE"; then
    # Показываем вслух ДО удаления, и в сухом прогоне тоже: иначе «задачи
    # byway убраны» не проверить, пока они не понадобились.
    crontab -l 2>/dev/null | grep "$CRON_RE" | sed 's/^/      /'
    if [ "$DRY" = "1" ]; then
        do_ "$(t "убрать из crontab строки, показанные выше")"
    else
        crontab -l 2>/dev/null | grep -v "$CRON_RE" | crontab -
    fi
    do_ /etc/init.d/cron restart
    say "задачи byway убраны"
fi

echo
say "── 4. Правило firewall ──"
# Свой блок -- вырезкой из файла, а не uci commit: тот переписывает файл
# целиком и стирает комментарии человека (Ф9, п3-41).
if [ -n "$(uci -q get firewall.bywaytproxy 2>/dev/null || true)" ]; then
    # Конец блока -- первая строка не option/list с начала строки, а не
    # следующий config: комментарии человека после блока пропадали вместе с
    # ним. Пустые строки перед блоком -- тоже его (установщик их ставит).
    do_ sh -c "awk '/^config[ \t]/ { s = (\$0 ~ /^config[ \t]+rule[ \t]+.?bywaytproxy.?[ \t]*\$/); if (s) while (n > 0 && b[n] == \"\") n-- } s && \$0 != \"\" && \$0 !~ /^[ \t]/ && \$0 !~ /^config[ \t]/ { s = 0 } !s { b[++n] = \$0 } END { for (i = 1; i <= n; i++) print b[i] }' /etc/config/firewall > /etc/config/firewall.bw-new && mv /etc/config/firewall.bw-new /etc/config/firewall"
    do_ /etc/init.d/firewall reload
    say "правило для гостевой сети убрано"
fi

echo
say "── 5. Файлы ──"
do_ rm -f /usr/local/bin/byway
# Себя тоже. Удаляем ПОСЛЕДНИМ действием такого рода: файл уже прочитан
# оболочкой целиком, дальше он ей не нужен. Оставленный, он был бы единственным
# следом byway на роутере после удаления.
# Без --purge скрипт остаётся: он нужен для самого --purge (совет ниже), и
# после обычного удаления команды больше не было.
if [ "$PURGE" = "1" ]; then
    do_ rm -f /usr/local/bin/byway-uninstall /usr/bin/byway-uninstall
fi
if [ -L /usr/bin/byway ]; then
    # Свой симлинк убираем, чужой оставляем и говорим: прежде удаление сносило
    # любой файл с этим именем, хотя установщик чужой берёг (аудит 0.4.3).
    if [ "$(readlink /usr/bin/byway 2>/dev/null)" = "/usr/local/bin/byway" ]; then
        do_ rm -f /usr/bin/byway
    else
        [ "$DRY" = 1 ] || warn "/usr/bin/byway — чужой симлинк, оставлен"
    fi
elif [ -f /usr/bin/byway ]; then
    if head -n 5 /usr/bin/byway 2>/dev/null | grep -q '^# byway'; then
        do_ rm -f /usr/bin/byway
    else
        [ "$DRY" = 1 ] || warn "/usr/bin/byway — чужой файл, оставлен"
    fi
fi
do_ rm -rf /www/luci-static/resources/view/byway
do_ rm -rf /www/luci-static/resources/byway
do_ rm -f /usr/share/luci/menu.d/luci-app-byway.json \
          /usr/share/rpcd/acl.d/luci-app-byway.json
for c in /tmp/luci-indexcache*; do
    # Только обычный файл: симлинку на чужой root-файл `: >` обнулила бы.
    [ -f "$c" ] && [ ! -L "$c" ] || continue
    # `: >`, а не truncate: в busybox этого роутера truncate НЕТ вовсе, а do_
    # глотает ошибку -- кэш меню молча не чистился, и LuCI продолжал
    # показывать пункт уже удалённого приложения. Поймано при выкладке
    # 2026-09-05; install.sh делает это правильно с самого начала.
    if [ "$DRY" = "1" ]; then
        do_ "$(t 'очистить кэш меню LuCI:') $c"
    else
        : > "$c"
    fi
done
# reload: права перечитываются, сессии LuCI живы (Ф9, п3-40).
do_ /etc/init.d/rpcd reload
say "программа и панель удалены"

# Пути из keep-списка прошивки. Каталог /usr/local/bin/ НЕ убираем: там могут
# лежать чужие скрипты, и заводили его не мы одни. А вот свои файлы в нём --
# убираем поимённо: они только что удалены, и строка на удалённый файл живёт
# в keep-списке вечно.
#
# Выражение бьёт только по нашим строкам целиком, от начала до конца. Чужие
# пути в этом файле переживают sysupgrade, и вычеркнуть их значило бы молча
# потерять чужие настройки при следующей прошивке.
#
# ⚠️ /etc/byway/ вычёркивается ТОЛЬКО при --purge, и это не мелочь. Без него
# уборка сознательно оставляет настройки и списки и говорит об этом вслух.
# Вычеркнув каталог из keep-списка, она отняла бы ровно их при следующей
# прошивке: /etc/config сохраняется сам, а /etc/byway со списками,
# направлениями, пресетами и учётом держится только этой строкой. Человек
# узнал бы об этом после sysupgrade, когда откатываться некуда.
KEEP_RE='^/etc/init\.d/byway$\|^/etc/rc\.d/[SK][0-9]*byway$'
KEEP_RE="$KEEP_RE"'\|^/usr/local/bin/byway$\|^/usr/bin/byway$'
[ "$PURGE" = "1" ] && KEEP_RE="$KEEP_RE"'\|^/usr/local/bin/byway-uninstall$\|^/usr/bin/byway-uninstall$'
KEEP_RE="$KEEP_RE"'\|^/www/luci-static/resources/view/byway$\|^/www/luci-static/resources/byway$'
KEEP_RE="$KEEP_RE"'\|^/usr/share/luci/menu\.d/luci-app-byway\.json$\|^/usr/share/rpcd/acl\.d/luci-app-byway\.json$'
[ "$PURGE" = "1" ] && KEEP_RE="$KEEP_RE"'\|^/etc/byway/$'
if [ -f /etc/sysupgrade.conf ]; then
    if [ "$DRY" = "1" ]; then
        _kn=$(grep -c "$KEEP_RE" /etc/sysupgrade.conf || true)
        do_ "$(t "вычеркнуть из /etc/sysupgrade.conf строк: ")$_kn"
    else
        # `|| true` обязателен: grep возвращает 1, когда не отобрал ни
        # строки, и на файле, где кроме наших путей ничего нет, `&& mv` не
        # срабатывал -- keep-список оставался с путями к удалённому.
        # Имя — mktemp: предсказуемое /tmp/su.n симлинкой обнуляло бы
        # чужой root-файл (аудит 0.4.3), а mv переносил бы симлинку в
        # /etc/sysupgrade.conf.
        _tf=$(mktemp /tmp/byway-su.XXXXXX) || _tf=
        if [ -n "$_tf" ]; then
            grep -v "$KEEP_RE" /etc/sysupgrade.conf > "$_tf" || true
            mv "$_tf" /etc/sysupgrade.conf
        fi
    fi
    say "пути byway убраны из /etc/sysupgrade.conf"
fi

echo
if [ "$PURGE" = "1" ]; then
    say "── 6. Настройки и списки ──"
    # ⚠️ Путь к движку читаем ДО удаления настроек: ниже они исчезнут.
    _xb=$(uci -q get byway.main.xray_bin 2>/dev/null || true)
    do_ rm -rf /etc/byway
    # Файл -- прочь; несохранённая правка в /tmp/.uci -- тоже, иначе её унёс
    # бы следующий чужой commit и воскресил настройки. «uci delete» и commit
    # здесь не делали ничего: пакет без секций (Ф9, п4-87).
    # revert -- ДО rm: uci без файла пакета дельту не снимает, и она
    # оживала с новым файлом (Ф9, п4-87).
    do_ uci -q revert byway
    do_ uci -q revert byway_key
    do_ rm -f /etc/config/byway /etc/config/byway_key
    if [ "$DRY" != "1" ] && { [ -e /etc/config/byway ] || [ -e /etc/config/byway_key ]; }; then
        warn "файлы настроек byway не удалились: /etc/config/byway, /etc/config/byway_key"
    else
        say "удалены, включая ключ VPN"
    fi
    # ── движок ─────────────────────────────────────────────────────────
    #
    # Удаляем ТОЛЬКО то, что положил сам byway: файлы вида
    # /usr/local/bin/xray-<версия> -- это его собственное имя, установщик
    # переименовывает распакованный бинарник именно так. Пакет из прошивки
    # (/usr/bin/xray) не трогаем: его мог поставить кто угодно и пользоваться
    # им может не только byway -- о нём говорим вслух и даём команду.
    #
    # Прежде не удалялось ничего, и это было решением «движок мог стоять до
    # нас». Наполовину верным: в случае /usr/local/bin/xray-* положили его мы
    # и знаем об этом. На роутере с 43 МБ флеша после «полного удаления»
    # оставалось 35 МБ занятыми -- владелец спрашивал об этом дважды.
    _xn=0
    for _xf in /usr/local/bin/xray-*; do
        [ -f "$_xf" ] || continue
        _xn=$((_xn + 1))
        do_ rm -f "$_xf"
    done
    if [ "$_xn" -gt 0 ]; then
        sayf "движок удалён: %s шт." "$_xn"
    fi
    # Свой путь, указанный человеком вручную, не наш -- о нём только говорим.
    case "$_xb" in
      ''|/usr/local/bin/xray-*) : ;;
      *) [ -e "$_xb" ] && warnf "движок по пути, указанному вручную, оставлен: %s" "$_xb" ;;
    esac
    if [ -x /usr/bin/xray ]; then
        warn "движок из пакетов OpenWrt оставлен -- он мог стоять до byway и нужен не только ему"
        warnf "  снять вручную: %s" "${PKG:-apk} ${PKG_DEL:-del} xray-core"
    fi
else
    say "── 6. Настройки и списки ОСТАВЛЕНЫ ──"
    say "    /etc/config/byway, byway_key и /etc/byway/ на месте"
    say "    удалить вместе с ключом: byway-uninstall --purge"
fi

echo
if [ "$DRY" = "1" ]; then
    warn "это был сухой прогон — на роутере ничего не изменилось"
else
    say "Готово. byway удалён, интернет идёт напрямую."
    if [ "$PURGE" = "1" ]; then
        say "Что НЕ трогалось: настройки сети, пакеты (curl, unzip, kmod-nft-tproxy, kmod-nft-socket)."
    else
        say "Что НЕ трогалось: движок Xray-core, настройки сети, пакеты (curl, unzip, kmod-nft-tproxy, kmod-nft-socket)."
    fi
fi
