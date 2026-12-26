#!/bin/sh
#
# Установка byway на OpenWrt.
#
# ⚠️ Ни install, ни base64, ни comm в busybox НЕТ. Здесь только cp, chmod и
# mkdir. Проверено на живом роутере: install отвечает «not found».
#
# Два способа запуска, оба рабочие:
#   - из каталога поставки:  sh install.sh
#   - в пустом каталоге:     wget -O install.sh .../install.sh && sh install.sh
# Во втором случае рядом со скриптом нет ничего, и он дотягивает остальную
# поставку сам -- с того же тега, что зашит в VER ниже.
#
# На ЧИСТОМ роутере ничего не запускает: без ключа запускать нечего, в конце
# печатается памятка. А вот при установке поверх настроенного byway -- наоборот:
# пересобирает конфиг движка и перезапускает службу, потому что иначе новая
# программа лежит на диске, а работает старая, до самой перезагрузки.
#
# Идемпотентен. Существующие конфигурацию и списки НЕ трогает — повторный
# запуск обновляет только программу и панель.

# Весь скрипт -- одной группой в фигурных скобках: оболочка разбирает её
# целиком до исполнения. Оборванная загрузка без
# закрывающей скобки даёт синтаксическую ошибку, а не исполненную половину.
{
set -e

# Язык установщика. Словари byway лежат в /etc/byway/lang и появляются только
# в конце установки -- а установщик человек читает ПЕРВЫМ, ещё до того как
# что-то поставлено. Поэтому словарь здесь, внутри файла: скрипт часто
# скачивают отдельно, и рядом с ним нет вообще ничего.
LANG_EN=0

_say()  { printf '\033[1;32m[*]\033[0m %s\n' "$1"; }
_warn() { printf '\033[1;33m[!]\033[0m %s\n' "$1"; }
_die()  { printf '\033[1;31m[x]\033[0m %s\n' "$1"; exit 1; }
say()  { _say  "$(t "$1")"; }
warn() { _warn "$(t "$1")"; }
die()  { _die  "$(t "$1")"; }
# Переводится ФОРМАТ, а не готовая строка: подставленное число или путь в
# словаре не найдётся никогда, и сообщение молча осталось бы русским.
sayf()  { _f=$(t "$1"); shift; _say  "$(printf "$_f" "$@")"; }
# Строка БЕЗ значка, но С переводом. Нужна для пунктов меню: у них своё
# выравнивание, и «[*]» перед ними ломает столбик.
#
# ⚠️ Заведена не для красоты. Пункты печатались голым `echo`, а он ничего не
# переводит -- при этом записи в словаре для них лежали и выглядели рабочими.
# То есть английский пользователь читал вопрос по-английски, а варианты
# ответа по-русски. Голый `echo` с русским текстом в этом файле теперь
# допустим ровно в одном месте: в вопросе о языке, который двуязычен сам.
line()  { printf '%s\n' "$(t "$1")"; }
linef() { _f=$(t "$1"); shift; printf "$_f\n" "$@"; }
warnf() { _f=$(t "$1"); shift; _warn "$(printf "$_f" "$@")"; }
dief()  { _f=$(t "$1"); shift; _die  "$(printf "$_f" "$@")"; }


# Словарь. Ключ -- русская строка из кода: пропущенный перевод оставляет
# русский текст, а не пустое место. Всё, чего здесь нет, проходит как есть --
# поэтому команды и пути переводить не требуется, они просто не ключи.
t() {
    [ "$LANG_EN" = 1 ] || { printf %s "$1"; return 0; }
    case "$1" in
      "Загрузка — %s") printf %s "Downloading — %s" ;;
      "Проверка выпуска — %s") printf %s "Checking release — %s" ;;
      "── Проверка окружения ──") printf %s "── Checking the environment ──" ;;
      "на флеше меньше 3 МБ — копия для отката (byway update --rollback) не сделана") printf %s "less than 3 MB free on the flash — no rollback copy made (byway update --rollback)" ;;
      "контрольная сумма выпуска (.dgst) не получена — архив отброшен") printf %s "the release checksum (.dgst) could not be fetched — archive discarded" ;;
      "архив не сошёлся с контрольной суммой SHA2-256 из выпуска — отброшен") printf %s "the archive does not match the SHA2-256 checksum from the release — discarded" ;;
      "архив сверен с контрольной суммой из выпуска") printf %s "archive matches the release checksum" ;;
      "нет sha256sum — архив движка нечем сверить, ставится ядро из пакетов OpenWrt") printf %s "no sha256sum — the core archive cannot be checked, the core from OpenWrt packages is installed" ;;
      "-- по умолчанию:") printf %s "-- default:" ;;
      "── Установка ──") printf %s "── Installing ──" ;;
      "── Готово ──") printf %s "── Done ──" ;;
      "не похоже на OpenWrt — byway рассчитан на него") printf %s "this does not look like OpenWrt — byway is built for it" ;;
      "рядом со скриптом нет файлов byway — загрузка с GitHub") printf %s "no byway files next to the script — downloading from GitHub" ;;
      "выпуска v%s ещё нет — взята разрабатываемая версия (main)") printf %s "release v%s does not exist yet — using the development version (main)" ;;
      "файлы byway загружены в %s") printf %s "byway files unpacked into %s" ;;
      "не удалось загрузить файлы byway — скачать архив с github.com/%s и запустить install.sh из него") printf %s "could not download the byway files — download the archive from github.com/%s and run install.sh from it" ;;
      "движок записан в настройки: %s") printf %s "the core is recorded in the settings: %s" ;;
      "движок не найден: byway установлен, но служба не поднимется") printf %s "core not found: byway is installed, but the service will not start" ;;
      "  указать путь: byway set xray_bin /путь/к/xray") printf %s "  set the path: byway set xray_bin /path/to/xray" ;;
      "движок уже указан в настройках: %s") printf %s "the core is already set in the settings: %s" ;;
      "не удалось записать %s — проверить место на флеше и права") printf %s "could not write %s — check free flash and permissions" ;;
      "файлы byway рядом со скриптом неполные, не хватает:%s") printf %s "byway files next to the script are INCOMPLETE, missing:%s" ;;
      "  полный набор загружается с GitHub, файлы рядом не используются") printf %s "  downloading the full set from GitHub; local files are ignored" ;;
      "конфиг не пересобрался — движок остаётся на прежнем") printf %s "the config was not rebuilt — the core stays on the previous one" ;;
      "перезапуск службы — туннель прервётся на несколько секунд") printf %s "restarting the service — the tunnel will drop for a few seconds" ;;
      "служба перезапущена на новой версии") printf %s "the service restarted on the new version" ;;
      "Обновлено. Если открыта панель — обновить страницу (F5); осталась прежняя — Ctrl+F5.") printf %s "Updated. If the panel is open, reload the page (F5); if it is still the old one, Ctrl+F5." ;;
      "Обновлено.") printf %s "Updated." ;;
      "Откат: %s → %s. Вернуться обратно: byway update --rollback") printf %s "Rollback: %s → %s. Go back: byway update --rollback" ;;
      "переустановлено: версия %s та же") printf %s "reinstalled: the same version %s" ;;
      "нет %s -- установка") printf %s "no %s -- installing" ;;
      "не поставился %s: поставить вручную") printf %s "%s did not install: install it by hand" ;;
      "нет утилиты %s -- это не похоже на рабочий OpenWrt") printf %s "no %s tool -- this does not look like a working OpenWrt" ;;
      "нет модулей ядра:%s -- установка") printf %s "kernel modules missing:%s -- installing" ;;
      "модули так и не встали:%s") printf %s "the modules are still not there:%s" ;;
      "  без них трафик в туннель не направляется; поставить вручную:") printf %s "  without them no traffic goes into the tunnel; install by hand:" ;;
      "нет подходящего файла выпуска для %s") printf %s "no matching release file for %s" ;;
      "на флеше свободно %s МБ, движку нужно около 25 -- ставится из пакетов OpenWrt") printf %s "%s MB free on flash, the core needs about 25 -- installing from OpenWrt packages" ;;
      "нет unzip, распаковать нечем") printf %s "no unzip, nothing to unpack with" ;;
      "загрузка Xray-core %s (%s)") printf %s "downloading Xray-core %s (%s)" ;;
      "не скачался") printf %s "download failed" ;;
      "не распаковался") printf %s "unpacking failed" ;;
      "скачанный движок не запускается на этом железе -- ставится из пакетов OpenWrt") printf %s "the downloaded core does not run on this hardware -- installing from OpenWrt packages" ;;
      "движок готов: %s") printf %s "core ready: %s" ;;
      "Выбор") printf %s "Choice" ;;
      "движок не ставится: указать путь после установки") printf %s "the core is not installed: set the path afterwards" ;;
      "движок не ставится: система не подходит, см. выше") printf %s "the core is not installed: this system does not qualify, see above" ;;
      "система не подходит -- ничего не установлено") printf %s "this system does not qualify -- nothing has been installed" ;;
      "GitHub напрямую не отвечает — его адреса запрашиваются по DoH") printf %s "GitHub does not answer directly — resolving its addresses over DoH" ;;
      "адреса получены — соединение напрямую, минуя подменённый DNS") printf %s "addresses resolved — going direct, bypassing the spoofed DNS" ;;
      "GitHub недоступен, а зеркало запрещено (NO_MIRROR=1) — с GitHub ничего не скачивается") printf %s "GitHub is unreachable and the mirror is forbidden (NO_MIRROR=1) — nothing is downloaded from GitHub" ;;
      "GitHub и зеркала byway не отдали файл. Загрузка через сторонний сервис gh-proxy. Отключить зеркала можно с помощью NO_MIRROR=1.") printf %s "Release file unavailable on GitHub and the byway mirrors. Downloading via the third-party service gh-proxy. Set NO_MIRROR=1 to disable mirrors." ;;
      "GitHub не отвечает. Резервный источник после зеркал byway — gh-proxy") printf %s "GitHub is unreachable. The last fallback after the byway mirrors is gh-proxy" ;;
      "  это СТОРОННИЙ сервер: он видит загружаемое и может подменить файлы.") printf %s "  it is a THIRD-PARTY server: it sees what is downloaded and may tamper with the files." ;;
      "  запретить: запустить заново, поставив NO_MIRROR=1 перед командой, — тогда с GitHub ничего не скачивается") printf %s "  to forbid it: run again with NO_MIRROR=1 in front of the command — then nothing is downloaded from GitHub" ;;
      "на этом процессоре сборка с GitHub не запустится: MIPS там только с аппаратной плавающей точкой, а сопроцессора здесь нет") printf %s "the GitHub build will not run on this CPU: MIPS is published hard-float only, and there is no FPU here" ;;
      "  из пакетов OpenWrt ставится сборка без аппаратной плавающей точки") printf %s "  the OpenWrt package is built soft-float" ;;
      "Движок Xray-core. Какую версию поставить:") printf %s "Xray-core. Which version to install:" ;;
      "     1) проверенную с byway -- %s  (по умолчанию)") printf %s "     1) the one verified with byway -- %s  (default)" ;;
      "     2) самую свежую, включая предвыпуски") printf %s "     2) the newest one, pre-releases included" ;;
      "     3) самую свежую стабильную") printf %s "     3) the newest stable one" ;;
      "     4) не ставить -- путь к своему xray указать потом") printf %s "     4) don't install -- set the path to your own xray later" ;;
      "     либо впишите номер версии, например 26.3.27") printf %s "     or type a version number, for example 26.3.27" ;;
      "версия: %s") printf %s "version: %s" ;;
      "ответ «%s» непонятен -- взята проверенная версия") printf %s "unrecognized answer "%s" -- using the verified version" ;;
      "не удалось узнать номер версии на GitHub -- ставится из пакетов OpenWrt") printf %s "could not get the version number from GitHub -- installing from OpenWrt packages" ;;
      "Движок Xray-core. Сборки с GitHub на этом процессоре не запускаются —") printf %s "Xray-core. GitHub builds do not run on this CPU —" ;;
      "доступна только версия из пакетов OpenWrt:") printf %s "only the OpenWrt package is available:" ;;
      "     1) поставить из пакетов OpenWrt  -- по умолчанию") printf %s "     1) install from OpenWrt packages  -- default" ;;
      "     2) не ставить -- путь к своему xray указать потом") printf %s "     2) don't install -- set the path to your own xray later" ;;
      "непонятный номер версии «%s»") printf %s "invalid version number "%s"" ;;
      "установка xray-core из пакетов OpenWrt") printf %s "installing xray-core from OpenWrt packages" ;;
      "Xray-core не поставился из пакетов OpenWrt") printf %s "Xray-core did not install from OpenWrt packages" ;;
      "  и указать путь: byway set xray_bin /путь/к/xray") printf %s "  and point byway at it: byway set xray_bin /path/to/xray" ;;
      "  весь вывод пакетного менеджера: cat %s") printf %s "  full package manager output: cat %s" ;;
      "на флеше свободно %s МБ, а движку нужно около 30 -- он не поместится") printf %s "%s MB free on flash, the core needs about 30 -- it will not fit" ;;
      "  это не поправить настройкой: нужен роутер с большим флешем либо extroot на USB") printf %s "  no setting fixes this: you need a router with more flash, or extroot on USB" ;;
      "на флеше меньше 2 МБ свободно") printf %s "less than 2 MB free on flash" ;;
      "и главное: у роутера нет маршрута наружу — почти всё выше поэтому") printf %s "and the main thing: the router has no default route — that explains most of the above" ;;
      "  проверить: ifstatus wan, ip route, ip link") printf %s "  check: ifstatus wan, ip route, ip link" ;;
      "и главное: выход в интернет закрыт — почти всё выше поэтому") printf %s "and the main thing: internet access is blocked — that explains most of the above" ;;
      "  проверить: firewall, ping 1.1.1.1, traceroute") printf %s "  check: firewall, ping 1.1.1.1, traceroute" ;;
      "и главное: DNS не отвечает — почти всё выше поэтому") printf %s "and the main thing: DNS does not answer — that explains most of the above" ;;
      "  проверить: cat /etc/resolv.conf, /etc/init.d/dnsmasq restart") printf %s "  check: cat /etc/resolv.conf, /etc/init.d/dnsmasq restart" ;;
      "в cron добавлено НЕ ВСЁ — проверить: crontab -l") printf %s "not everything made it into cron — check: crontab -l" ;;
      "  нет задачи byway watch: не будет ни проверки версии, ни обновления списков") printf %s "  the byway watch job is missing: no version check and no list updates" ;;
      "  нет задачи byway stat: учёт использования собираться не будет") printf %s "  the byway stat job is missing: usage accounting will not be collected" ;;
      "BYWAY_NO_VERIFY=1: подпись выпуска не проверяется") printf %s "BYWAY_NO_VERIFY=1: the release signature is not checked" ;;
      "выпуска v%s на GitHub нет — установка отменена; разрабатываемую версию без подписи ставит BYWAY_ALLOW_MAIN=1 в начале команды установки") printf %s "release v%s is not on GitHub — installation cancelled; BYWAY_ALLOW_MAIN=1 at the start of the install command installs the unsigned development version" ;;
      "подпись выпуска проверить нечем — установка отменена; без проверки: BYWAY_NO_VERIFY=1 в начале команды установки") printf %s "nothing to check the release signature with — installation cancelled; without the check: BYWAY_NO_VERIFY=1 at the start of the install command" ;;
      "архив byway не совпал с подписанным выпуском — подменён или повреждён; установка отменена, повторить позже") printf %s "the byway archive does not match the signed release — tampered with or damaged; installation cancelled, try again later" ;;
      "архив не того выпуска: внутри не v%s") printf %s "the archive is from another release: it is not v%s inside" ;;
      "движок не поднялся или перезапускается по кругу — смотреть: logread -e byway") printf %s "the core did not start or keeps restarting — see: logread -e byway" ;;
      "  вернуть прежнюю версию: byway update --rollback") printf %s "  return to the previous version: byway update --rollback" ;;
      "  движок от root вместо пользователя byway: byway set xray_root on") printf %s "  run the core as root instead of the byway user: byway set xray_root on" ;;
      "в архиве есть файлы вне подписанного списка") printf %s "the archive has files outside the signed list" ;;
      "нет usign — подпись выпуска проверить нечем") printf %s "no usign — nothing to check the release signature with" ;;
      "подпись выпуска не сошлась с ключом byway") printf %s "the release signature does not match the byway key" ;;
      "подпись выпуска сошлась с ключом byway") printf %s "the release signature matches the byway key" ;;
      "у выпуска нет подписи (SHA256SUMS.sig) либо она не скачалась") printf %s "the release has no signature (SHA256SUMS.sig) or it did not download" ;;
      "файлы архива не совпали с подписанным списком") printf %s "the archive files do not match the signed list" ;;
      "архив не сошёлся с суммой, вшитой в byway для проверенной версии — отброшен") printf %s "the archive does not match the checksum built into byway for the tested version — discarded" ;;
      "  нет задачи byway pulse: при отказе движка дом дольше останется без DNS") printf %s "  the byway pulse job is missing: if the engine fails, the home stays without DNS longer" ;;
      "нужна OpenWrt 22.03 или новее: byway работает только с firewall4, а его здесь нет") printf %s "OpenWrt 22.03 or newer is required: byway only works with firewall4, which is missing here" ;;
      "  на 21.02 и старше другой файрвол (iptables): туннель не получат гостевые сети — наполовину рабочий byway не ставится") printf %s "  21.02 and older use a different firewall (iptables): guest networks would not get the tunnel — byway does not install half-working" ;;
      "  узнать свою версию: cat /etc/openwrt_release") printf %s "  check your version: cat /etc/openwrt_release" ;;
      "  ${PKG:-apk} update && ${PKG:-apk} ${PKG_ADD:-add} xray-core -- либо положить бинарник вручную") printf %s "  ${PKG:-apk} update && ${PKG:-apk} ${PKG_ADD:-add} xray-core -- or drop the binary in by hand" ;;
      "  byway set xray_bin /путь/к/xray") printf %s "  byway set xray_bin /path/to/xray" ;;
      "проблем: %s — устранить перечисленное выше и запустить установку снова") printf %s "%s problem(s) found — fix what is listed above and run the installer again" ;;
      "всё на месте") printf %s "everything is in place" ;;
      "программа и служба установлены") printf %s "program and service installed" ;;
      "программа и служба установлены, автозапуск включён") printf %s "program and service installed, autostart enabled" ;;
      "служба не добавлена в автозапуск -- после перезагрузки туннеля не будет; поправить: /etc/init.d/byway enable") printf %s "the service was not added to autostart -- after a reboot there will be no tunnel; fix: /etc/init.d/byway enable" ;;
      "конфигурация уже есть, остаётся без изменений") printf %s "the configuration already exists and is left alone" ;;
      "конфигурация создана из шаблона") printf %s "configuration created from the template" ;;
      "списки на месте") printf %s "the lists are in place" ;;
      "панель LuCI: Сервисы → Byway") printf %s "LuCI panel: Services → Byway" ;;
      "каталога luci рядом нет — панель не установлена") printf %s "there is no luci directory next to the script — the panel is not installed" ;;
      "LuCI на роутере нет — панель не ставится, управление из консоли: byway menu") printf %s "LuCI is not installed on the router — the panel is skipped; manage byway from the console: byway menu" ;;
      "Веб-панель в LuCI — настройка byway из браузера, около 150 КБ на флеше. Ставить?") printf %s "Web panel in LuCI — byway settings in the browser, about 150 KB of flash. Install it?" ;;
      "панель LuCI убрана") printf %s "the LuCI panel is removed" ;;
      "нет пакета procd-ujail: без него ядро Xray будет работать от root — это небезопасно, ошибка в ядре даст доступ ко всему роутеру") printf %s "the procd-ujail package is missing: without it the Xray core will run as root — this is unsafe, a bug in the core would give access to the whole router" ;;
      "Поставить procd-ujail, чтобы ядро работало от отдельного пользователя с узкими правами?") printf %s "Install procd-ujail so the core runs as a separate user with narrow permissions?" ;;
      "procd-ujail поставлен: ядро будет работать не от root") printf %s "procd-ujail installed: the core will not run as root" ;;
      "procd-ujail не поставился — ядро будет работать от root") printf %s "procd-ujail did not install — the core will run as root" ;;
      "ядро будет работать от root; поставить позже:") printf %s "the core will run as root; to install it later:" ;;
      "сертификат GitHub не прошёл проверку: часы роутера показывают %s — если они неверны, выставить время (NTP) и запустить установку заново") printf %s "the GitHub certificate failed verification: the router clock shows %s — if that is wrong, set the time (NTP) and run the installation again" ;;
      "на флеше нет места: настройка %s не записана") printf %s "no room on the flash: the %s setting was not saved" ;;
      "файлы byway переживут обновление прошивки (/etc/sysupgrade.conf)") printf %s "byway files will survive a firmware upgrade (/etc/sysupgrade.conf)" ;;
      "byway доступен по имени из любой оболочки") printf %s "byway is available by name from any shell" ;;
      "старая копия /usr/bin/byway заменена ссылкой на установленный byway") printf %s "the old copy /usr/bin/byway is replaced with a link to the installed byway" ;;
      "/usr/bin/byway — чужой файл: по имени byway зовётся он, установленный — /usr/local/bin/byway") printf %s "/usr/bin/byway is someone else's file: the name byway runs it, the installed one is /usr/local/bin/byway" ;;
      "задачи в cron: проверка состояния, обновлений и списков; учёт использования") printf %s "cron jobs: state, update and list checks; usage accounting" ;;
      "правило firewall для гостевых сетей создано") printf %s "firewall rule for guest networks created" ;;
      "настройки и ключ остались от прежней установки") printf %s "the settings and the key are left from the previous install" ;;
      "служба запущена — проверить: byway") printf %s "the service is running — check: byway" ;;
      "включить: byway on — проверить: byway") printf %s "turn it on: byway on — check: byway" ;;
      "правило firewall для гостевых сетей не записано (место на флеше?)") printf %s "the firewall rule for guest networks was not written (room on the flash?)" ;;
      "файлы byway лежат в общем каталоге — такую поставку root не ставит: распакуйте архив в свой каталог или ставьте одной строкой") printf %s "byway files sit in a shared directory — root does not install that: unpack the archive into your own directory or use the one-line method" ;;
      "локальная поставка: подпись выпуска не проверяется (BYWAY_LOCAL/BYWAY_NO_VERIFY)") printf %s "local tree: the release signature is not checked (BYWAY_LOCAL/BYWAY_NO_VERIFY)" ;;
      "негде проверить подпись: нет места в /tmp") printf %s "nowhere to check the signature: no room in /tmp" ;;
      "подпись локальной поставки проверить нечем — установка отменена; своё дерево: BYWAY_LOCAL=1, без проверки: BYWAY_NO_VERIFY=1") printf %s "no way to check the local tree signature — install cancelled; your own tree: BYWAY_LOCAL=1, without checking: BYWAY_NO_VERIFY=1" ;;
      "локальная поставка не совпала с подписанным выпуском — установка отменена, повторить позже") printf %s "the local tree does not match the signed release — install cancelled, try again later" ;;
      "/usr/bin/byway — чужой симлинк на %s: по имени byway зовётся он, установленный — /usr/local/bin/byway") printf %s "/usr/bin/byway is a symlink to %s: the name runs it, the installed one is /usr/local/bin/byway" ;;
      *) printf %s "$1" ;;
    esac
}

SRC=$(dirname "$0")
BAD=0
FATAL=0   # непоправимое: система не того поколения, доставлять нечего

# Откуда дотянуть поставку, если рядом со скриптом её нет. Версия константой,
# а не «последняя»: установщик и файлы, которые он кладёт, обязаны быть одного
# тега, иначе панель окажется новее программы или наоборот.
REPO=tomon-one/byway
VER=0.4.4
# Открытый ключ подписи выпусков -- тот же, что BYWAY_PUBKEY в byway.
BYWAY_PUBKEY="RWQ9r7vQihS1LvQHytsWrPqBkUalRDrj6JBUInbi7KXlUUPHBMzFmvJl"
# Версия движка, на которой byway проверялся целиком -- на живом роутере, с
# поднятым туннелем и реальным трафиком. Правится вместе с выпуском: протухшая
# «проверенная» хуже её отсутствия.
#
# «Проверенная» определяется тестами byway, а статус выпуска задаёт XTLS.
# Та же версия -- в byway (XRAY_TESTED, для `byway engine tested`): править парой.
XRAY_TESTED=26.11.9
# Суммы архивов этой версии -- те же, что в byway (scripts/pc/xray-sums.py).
XRAY_TESTED_SUMS="linux-32=225343a01db48e23c1d3091e7fa45971b0d12c20943927846a4a87da374e384d
linux-64=b651f7e1d9966ee2c1b1ee1bf8b52c72771824d3065dce96bbc8bcc19ed95f82
linux-arm32-v6=955be2b84854ba566b2afc6c20186967e5a0ce7b2078e0f4e9a99e3aac662f38
linux-arm32-v7a=19c51e08a6562705fb1cb032a84fd87df21d7e27b194f035be7e754dbe3a97b3
linux-arm64-v8a=64ed6858982a7f5eb85d88b811089063bd4f17561f4c8f44e0f1dc8e6f6430be
linux-mips32=4ceb213ad7cd8c1fc9250bb886e730665cddb9dfe891291b09231a204f8ba6ef
linux-mips32le=793dc40029283eb9ccead188b05abf0d34b64aab16ad1f6eadd204963a54837b
linux-mips64=5dfa670184e3174e9d1a585116c2abff9049992dec5dfd763b067a53030153ed
linux-mips64le=bc84f436a76c429e5bab46ef0c2338ee67d049ec5f9b7676611ead2bc0276f77
linux-riscv64=296884b8601ee95dba31e6664c6121d80e33697382a1f564f05b028e61601a84"

# Стояла ли программа ДО этого запуска. Спрашиваем сейчас, потому что после
# копирования различить установку и обновление уже нечем, а сказать человеку
# надо разное -- и службу при обновлении надо перезапустить, иначе движок
# продолжает работать по конфигу прежней версии.
WAS_INSTALLED=0
[ -f /usr/local/bin/byway ] && WAS_INSTALLED=1
# Номер стоящей версии: по нему отличаем обновление от отката и переустановки.
OLD_NUM=""
[ "$WAS_INSTALLED" = 1 ] &&
    OLD_NUM=$(sed -n 's/^BYWAY_NUM="\([^"]*\)"$/\1/p' /usr/local/bin/byway | head -1)

# Копия одного скрипта прежних версий: откатом теперь служит prev.tgz. Свежую
# (до получаса) не трогаем: её только что сделала 0.2.4 перед автообновлением и
# откатится по ней, если новая версия не поднимется за 150 с (Д-1). Старую
# уберёт сторож.
[ -z "$(find /etc/byway/byway.prev -mmin -30 2>/dev/null)" ] && rm -f /etc/byway/byway.prev 2>/dev/null || true

# Свободное место (free_mb, ниже) меряем на разделе, который переживает
# перезагрузку: /overlay, а не корень -- корень на OpenWrt squashfs, свободного
# места там ноль по определению.
# Скачивание. На роутере, где byway УЖЕ работает, github.com обычно лежит в
# его собственном списке -- и тогда сам роутер до него не достаёт: правила
# tproxy ловят трафик мостов, а не свой собственный, и curl возвращает 000.
# Поэтому сперва пробуем через локальный прокси-вход byway, потом напрямую.
# Порядок тот же, что у nt_get внутри самой программы (uc/net.uc). На чистом роутере
# первая попытка стоит миллисекунд: никто не слушает, соединение отвергается
# сразу.
PXP=$(uci -q get byway.main.local_proxy_port 2>/dev/null || true)
PXP=${PXP:-1603}
# Зеркало -- ТРЕТЬЯ попытка, после прокси byway и прямого пути.
#
# Зачем оно вообще. README предлагает ставить через зеркало тому, у кого
# `raw.githubusercontent.com` недоступен. Но одной строкой на роутер попадает
# ТОЛЬКО install.sh, а поставку он тянул с `github.com` напрямую -- то есть
# человек, которому зеркало и понадобилось, получал скрипт и упирался на
# втором шаге. Способ из README работал наполовину. Поймано вопросом владельца
# «а на ссылке с прокси тестировал? вдруг вообще не работает».
#
# Зеркало ЧУЖОЕ: публичный gh-proxy, тот же, что у Zapret-Manager. Мы его не
# держим и не проверяем, что он отдаёт. Поэтому оно не подставляется молча --
# о переходе говорится вслух, и его можно запретить: NO_MIRROR=1 sh install.sh
MIRROR=https://v4.gh-proxy.org

# Стадии и индикатор идут в stderr: stdout может содержать JSON,
# контрольную сумму или код HTTP. В журнале оставляем только строки.
net_curl() {
    if [ -t 2 ]; then
        curl --progress-bar "$@"
    else
        curl -s "$@"
    fi
}

dl() (
    linef "Загрузка — %s" "$1" >&2
    shift
    if ! command -v netstat >/dev/null || netstat -lnt 2>/dev/null | grep -q ":$PXP[[:space:]]"; then
        net_curl -fL --proxy "http://127.0.0.1:$PXP" "$@" && return 0
    fi
    # GH_RES -- пары --resolve с проверенными IP.
    # shellcheck disable=SC2086
    net_curl -fL $GH_RES "$@"
)

# Доступен ли GitHub напрямую -- решается ОДНОЙ пробой (ленивой: при первой
# загрузке, gh_ready), и дальше все его адреса строятся уже с учётом ответа.
#
# Приём подсмотрен у Zapret-Manager и он лучше отката на каждой загрузке: на
# закрытой сети откат заставлял КАЖДОЕ скачивание сперва дважды упереться в
# таймаут, а их у установщика несколько. Здесь ожидание одно и короткое.
#
# Зачем вообще: README предлагает ставить через зеркало тому, у кого
# `raw.githubusercontent.com` недоступен. Но одной строкой на роутер попадает
# ТОЛЬКО install.sh, а поставку он тянул с `github.com` напрямую -- то есть
# человек, которому зеркало и понадобилось, упирался на втором шаге. Способ из
# README работал наполовину.
# Адрес имени через DoH. Спрашиваем у публичного резолвера по HTTPS: он
# отвечает на 443, а не на 53, и потому переживает подмену ответов у
# провайдера -- ту самую, ради обхода которой Zapret-Manager прибивает адреса
# в /etc/hosts гвоздями. Гвоздей не ставим: прибитый адрес однажды протухнет,
# а CDN их меняет.
doh_a() {   # 1 -- имя
    # Запросом К АДРЕСУ, как nt_doh_a в uc/net.uc: по имени (dns.google)
    # DoH шёл через тот же сломанный DNS, ради обхода которого его и зовут
    # (Ф9, п4-83).
    for _dq in "https://8.8.8.8/resolve?name=$1&type=A" \
               "https://1.1.1.1/dns-query?name=$1&type=A"; do
        linef "Загрузка — %s" "DoH ($1)" >&2
        _da=$(net_curl -fL --max-time 8 -H "accept: application/dns-json" "$_dq" |
              tr ',' '\n' | sed -n 's/.*"data":"\([0-9][0-9.]*\)".*/\1/p' | head -1)
        case "$_da" in
          [0-9]*.[0-9]*.[0-9]*.[0-9]*) printf '%s' "$_da"; return 0 ;;
        esac
    done
    return 1
}


# ⚠️ Проба ЛЕНИВАЯ. Раньше она стояла здесь безусловно -- и роутер без
# интернета, у которого поставка уже лежит рядом, всё равно ждал таймаутов и
# читал предупреждение про чужое зеркало, хотя качать было нечего. Теперь
# зовётся из тех мест, где начинается настоящая загрузка. Найдено третьим
# аудитом 2026-09-07.
#
# Раньше первой загрузки её всё равно нельзя: сама ходит через curl, а его
# установщик доставляет чуть выше.
# uci commit с проверкой места: голый commit при полном флеше обнулял файл
# настроек вместе с ключом (Ф9, п2-35; в установщике -- прогон 5). Отказ --
# 1: звать в if или с `|| true`, иначе set -e обрывает установку (н1-15).
ucommit() {
    _uf=$(df -k /etc/config 2>/dev/null | awk 'NR==2 { print $4 }')
    _us=$(wc -c < "/etc/config/$1" 2>/dev/null || echo 0)
    if [ -n "$_uf" ] && [ $((_uf * 1024)) -lt $((_us + 65536)) ]; then
        uci -q revert "$1"
        warnf "на флеше нет места: настройка %s не записана" "$1"
        BAD=$((BAD + 1))
        return 1
    fi
    uci commit "$1"
}

# Есть ли ядро в /usr/local/bin; *.new -- недописанная копия прерванной
# замены, не движок (прогон 5).
xray_any() {
    for _x in /usr/local/bin/xray-*; do
        case "$_x" in *.new) continue ;; esac
        [ -e "$_x" ] && return 0
    done
    return 1
}

gh_ready() { [ "${GH_DONE:-0}" = 1 ] || { GH_DONE=1; gh_probe; }; }

gh_probe() {
    GH=""
    GH_RES=""
    # Через dl, а НЕ голым curl: dl ходит сперва через локальный прокси
    # byway, и на роутере, где byway уже работает, это ЕДИНСТВЕННЫЙ путь к
    # GitHub -- его домены лежат в списке, а собственный трафик роутера в
    # перехват не попадает. Голая проба на таком роутере объявляла GitHub
    # недоступным и уводила установку на чужое зеркало без всякой нужды.
    # Поймано прогоном на боевом роутере, а не разбором.
    # Первые полкилобайта, а не весь файл (120 КБ): на канале медленнее
    # ~20 кБ/с проба не укладывалась в 6 с, и установка уходила на зеркало
    # при живом GitHub (Ф9, п2-16).
    dl "GitHub" --max-time 6 -r 0-511 -o /dev/null \
        "https://raw.githubusercontent.com/$REPO/refs/heads/main/install.sh" && return 0

    # Вторая ступень: имя не разрешается или ответ подменён -- спрашиваем
    # адрес по HTTPS и подставляем его curl напрямую. Соединение при этом
    # идёт к НАСТОЯЩЕМУ узлу GitHub, сертификат проверяется как обычно, и
    # никакой посредник в середине не появляется.
    say "GitHub напрямую не отвечает — его адреса запрашиваются по DoH"
    _gr=""
    # Как в uc/net.uc: release-assets -- переадресация архивов ядра (Ф9, п4-84).
    for _gh in raw.githubusercontent.com github.com api.github.com \
               codeload.github.com objects.githubusercontent.com \
               release-assets.githubusercontent.com; do
        _gi=$(doh_a "$_gh") || continue
        _gr="$_gr --resolve $_gh:443:$_gi"
    done
    if [ -n "$_gr" ]; then
        GH_RES=$_gr
        if dl "GitHub (DoH)" --max-time 8 -r 0-511 -o /dev/null \
              "https://raw.githubusercontent.com/$REPO/refs/heads/main/install.sh"; then
            say "адреса получены — соединение напрямую, минуя подменённый DNS"
            return 0
        fi
        GH_RES=""
    fi

    # Отказ проверки сертификата (curl 60) -- чаще всего неверные часы: зеркало
    # тут не поможет, а человек не узнает причину (Ф9, п2-14, прогон 5).
    _gc=0
    linef "Загрузка — %s" "GitHub (TLS)" >&2
    net_curl -f --max-time 6 -r 0-511 -o /dev/null \
        "https://raw.githubusercontent.com/$REPO/refs/heads/main/install.sh" || _gc=$?
    if [ "$_gc" = 60 ]; then
        warnf "сертификат GitHub не прошёл проверку: часы роутера показывают %s — если они неверны, выставить время (NTP) и запустить установку заново" "$(date '+%Y-%m-%d %H:%M')"
    fi

    # Третья ступень -- чужое зеркало, и только если предыдущие не вышли.
    [ "${NO_MIRROR:-0}" = 1 ] && {
        # Итог (отказ или ядро из пакетов) называет вызывающая сторона (н1-17).
        warn "GitHub недоступен, а зеркало запрещено (NO_MIRROR=1) — с GitHub ничего не скачивается"
        return 0
    }
    # Зеркало ЧУЖОЕ: публичный gh-proxy, тот же, что у Zapret-Manager. Мы его
    # не держим и не проверяем, что он отдаёт, -- поэтому говорим вслух.
    warn "GitHub не отвечает. Резервный источник после зеркал byway — gh-proxy"
    warn "  это СТОРОННИЙ сервер: он видит загружаемое и может подменить файлы."
    warn "  запретить: запустить заново, поставив NO_MIRROR=1 перед командой, — тогда с GitHub ничего не скачивается"
    GH=$MIRROR/
}

# Адрес GitHub с учётом решения пробы. Зовётся ВМЕСТО прямого адреса везде,
# где установщик ходит на github.com, raw и api.
gh() { printf '%s%s' "$GH" "$1"; }

# Код ответа, а не «получилось или нет». Нужен там, где различие существенно:
# 404 на теге -- это «тега нет», а любой другой отказ -- «сеть подвела», и
# путать их нельзя.
http_code() {
    # Код забираем в переменную, а не печатаем на месте. Без -f curl
    # печатает 000 и при отказе соединения, но возвращает ненулевой код --
    # и обе попытки печатали подряд, склеиваясь в 000404. Поймано стендом,
    # а не разбором: на глаз функция выглядела правильной.
    linef "Проверка выпуска — %s" "byway v$VER" >&2
    _hc=$(net_curl -IL -o /dev/null -w '%{http_code}' --max-time 25 \
          --proxy "http://127.0.0.1:$PXP" "$1" || true)
    case "$_hc" in ''|000) ;; *) printf '%s' "$_hc"; return 0 ;; esac
    # shellcheck disable=SC2086
    _hc=$(net_curl -IL $GH_RES -o /dev/null -w '%{http_code}' --max-time 25 "$1" || true)
    printf '%s' "${_hc:-000}"
}

free_mb() {
    _m=/overlay; [ -d /overlay ] || _m=/
    _v=$(df -k "$_m" 2>/dev/null | awk 'NR==2{print int($4/1024)}')
    [ -n "$_v" ] || _v=$(df -k / 2>/dev/null | awk 'NR==2{print int($4/1024)}')
    printf '%s' "$_v"
}

# ── вопросы ────────────────────────────────────────────────────────────────
#
# Спрашиваем ТОЛЬКО про то, что можно не ставить: обязательное ставится молча.
# Человеку, который просто хочет туннель, лишний вопрос -- это ещё одно
# решение, которое он не готов принять и примет наугад.
#
# Читаем с /dev/tty, а не со стандартного входа. Разница видна на самом
# частом способе запуска: `wget -O - … | sh` отдаёт скрипту КАНАЛ вместо
# клавиатуры, и read вычитал бы из него остаток самого скрипта -- вопрос
# получил бы ответом строку кода. С /dev/tty вопросы работают и так, и при
# запуске из файла. А когда терминала нет вовсе (установка из
# другого скрипта), берём умолчание и говорим об этом вслух.
ASK=0
if [ -c /dev/tty ] && (: >/dev/tty) 2>/dev/null; then ASK=1; fi
# Двуязычно и без словаря: эта строка печатается ДО того, как язык выбран.
[ "$ASK" = 1 ] ||
    _warn "терминала нет, ответы берутся по умолчанию / no terminal, defaults are used"

ask() {   # $1 вопрос, $2 умолчание y|n -- отвечает кодом возврата
    if [ "$ASK" = 0 ]; then
        printf '\033[1;36m[?]\033[0m %s %s\n' "$(t "$1")" "$(t "-- по умолчанию:") $2"
        [ "$2" = y ]
        return $?
    fi
    # Буквы подсказки тоже переводятся: английский читатель видел «[Д/н]» и
    # не знал, что нажимать -- хотя ответ на латинице принимается ниже.
    # Найдено третьим аудитом 2026-09-07.
    # Латиница в обоих языках: в терминале работают на английской раскладке,
    # и предложить кириллическую букву -- значит попросить переключиться ради
    # одного нажатия. Ответ принимается любой: y, n, д, н.
    if [ "$2" = y ]; then _d="[Y/n]"; else _d="[y/N]"; fi
    printf '\033[1;36m[?]\033[0m %s %s ' "$(t "$1")" "$_d" > /dev/tty
    read -r _a < /dev/tty || _a=""
    case "$_a" in
        # Словами, а не первой буквой: «[дД]» -- набор БАЙТОВ, и «н»/«нет»
        # (тот же первый байт UTF-8) читались как «да» (Ф9, п4-24).
        y|Y|yes|Yes|YES|д|Д|да|Да|ДА) return 0 ;;
        n|N|no|No|NO|н|Н|нет|Нет|НЕТ) return 1 ;;
        *) [ "$2" = y ] ;;
    esac
}

askv() {  # $1 вопрос, $2 умолчание -- печатает выбранное
    if [ "$ASK" = 0 ]; then printf '%s' "$2"; return 0; fi
    printf '\033[1;36m[?]\033[0m %s [%s] ' "$(t "$1")" "$2" > /dev/tty
    read -r _a < /dev/tty || _a=""
    printf '%s' "${_a:-$2}"
}

# Язык спрашивается ПЕРВЫМ, до единой проверки: всё, что установщик скажет
# дальше, человек должен прочитать. На повторном запуске умолчанием служит
# уже выбранный язык -- обновление не должно молча переключать интерфейс.
case "$(uci -q get byway.main.lang 2>/dev/null)" in en) LANG_EN=1 ;; esac
echo
echo "  Язык / Language:   1) Русский   2) English"
if [ "$LANG_EN" = 1 ]; then _dl=2; else _dl=1; fi
case "$(askv "Выбор / Choice" "$_dl")" in
  2|en|EN|e|E) LANG_EN=1 ;;
  *)           LANG_EN=0 ;;
esac
echo
say "── Проверка окружения ──"

# Проверяем ДО установки, а не после: человек должен узнать о нехватке
# модуля сразу, а не когда обвязка молча не поднимется.
[ -f /etc/openwrt_release ] || warn "не похоже на OpenWrt — byway рассчитан на него"

# Пакетный менеджер определяем сами: apk с OpenWrt 25.12, opkg на 24.10 и
# прежних. Просить человека набрать команду руками -- значит отправить его
# читать, чем его прошивка отличается от нашей, ради того, что скрипт узнаёт
# за одну проверку.
PKG=""
command -v apk  >/dev/null 2>&1 && PKG=apk
[ -z "$PKG" ] && command -v opkg >/dev/null 2>&1 && PKG=opkg
# Глагол у менеджеров РАЗНЫЙ: `apk add`, но `opkg install`. Печатаемое лечение
# подставляло имя и оставляло глагол apk -- выходило "opkg add", команды с
# таким именем нет, и совет не работал ни на одной системе до 25.12.
PKG_ADD=add
[ "$PKG" = opkg ] && PKG_ADD=install
PKG_UPDATED=0

# Список пакетов обновляем ОБОИМ менеджерам, а не одному opkg. На
# свежепрошитом роутере индексов apk нет вовсе: `apk add curl` отвечает
# «unable to select packages», и молча не ставится ничего -- ни curl, ни
# модули ядра, ни движок, а установщик доходит до конца и говорит «всё на
# месте». Печатаемое лечение поэтому тоже из двух команд: без update оно
# воспроизводило ровно тот отказ, от которого лечит.
# Куда пакетный менеджер говорит сам за себя. Его вывод мы прячем -- он
# длинный и шумный, -- а КОД ВОЗВРАТА у него врёт: apk честно напечатал
# "1 error", не поставил один пакет из четырёх и вышел с нулём (стенд,
# 2026-09-06: обрыв загрузки, "unexpected end of file"). Проверки по делу
# ниже это ловят и отказывают правильно. Но отказ без причины бесполезен:
# оборванная загрузка лечится повтором, отсутствие пакета -- нет, а выглядят
# они одинаково.
PKGLOG=$(mktemp /tmp/byway-pkg.XXXXXX 2>/dev/null) || PKGLOG=/dev/null

_sd=""
_spin=""
_keep_log=0
cleanup() {
    [ -z "$_spin" ] || kill "$_spin" 2>/dev/null || true
    [ -z "$_sd" ] || rm -rf "$_sd"
    [ "$_keep_log" = 1 ] || [ "$PKGLOG" = /dev/null ] || rm -f "$PKGLOG"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

pkg_step() {
    linef "Загрузка — %s" "$*" >&2
    # apk и opkg не сообщают общий размер. Индикатор не меняет
    # код возврата менеджера и не выводит адреса частных репозиториев.
    if [ -t 2 ]; then
        ( while :; do
            for _c in '|' / - '\'; do printf '\r%s ' "$_c" >&2; sleep 1; done
          done ) &
        _spin=$!
    fi
    _rc=0
    "$@" >>"$PKGLOG" 2>&1 || _rc=$?
    if [ -n "${_spin:-}" ]; then
        kill "$_spin" 2>/dev/null || true
        wait "$_spin" 2>/dev/null || true
        _spin=""
        printf '\r  \r' >&2
    fi
    [ "$_rc" = 0 ] || _keep_log=1
    return "$_rc"
}

add_pkg() {
    [ -n "$PKG" ] || return 1
    if [ "$PKG_UPDATED" != 1 ]; then
        pkg_step "$PKG" update || true
        PKG_UPDATED=1
    fi
    pkg_step "$PKG" "$PKG_ADD" "$@"
}

# Показать, на что жаловался пакетный менеджер. Зовётся только с пути отказа,
# поэтому шумом не будет. Завершается `return 0` намеренно: без него grep без
# совпадений уронил бы весь установщик под `set -e`.
pkg_why() {
    _keep_log=1
    [ -s "$PKGLOG" ] || return 0
    # Сначала строки, похожие на жалобу, и только если их нет -- хвост.
    # Ни того, ни другого по отдельности не хватает: apk кончает осмысленным
    # "1 error; ...", а у opkg ошибки идут в stderr без буферизации, тогда как
    # прогресс -- блоками, и в общем файле жалоба оказывается ПОСЕРЕДИНЕ, а
    # хвост показывает безобидное "Configuring ...". Обе редакции по
    # отдельности прятали причину, каждая на своём менеджере.
    _pw=$(grep -i -e error -e cannot -e failed -e unable -e "not found" -e "no such" "$PKGLOG" 2>/dev/null | tail -4)
    [ -n "$_pw" ] || _pw=$(grep -v "^[[:space:]]*$" "$PKGLOG" 2>/dev/null | tail -4)
    printf '%s\n' "$_pw" | while IFS= read -r _l; do
        [ -n "$_l" ] && _warn "  $_l"
    done
    warnf "  весь вывод пакетного менеджера: cat %s" "$PKGLOG"
    return 0
}

# Поколение файрвола проверяется ДО любых установок (Ф-5): на 21.02 раньше
# ставился curl и скачивалась поставка, и только потом шёл отказ.
# Поколение файрвола. byway ставит СВОЮ таблицу nft, но правило для помеченного
# трафика добавляет в конфигурацию firewall4. На 21.02 и старше файрволом
# заведует firewall3, а он генерирует iptables: наша таблица, скорее всего,
# встанет, а правило по метке попадёт туда в другом виде -- и гостевые сети
# через туннель работать не будут. Наличие бинарника `nft` этого не ловит:
# на 21.02 его ставят пакетом, и проверка выше проходит.
#
# ОТКАЗЫВАЕМ, а не предупреждаем (решено 2026-09-06): BAD ниже разбирается
# в dief. Прежняя редакция этого комментария обещала предупреждение --
# устарела. Довод за отказ: человек получил бы туннель себе и не получил
# гостям, и пошёл бы искать поломку в своих настройках.
if ! command -v fw4 >/dev/null 2>&1; then
    warn "нужна OpenWrt 22.03 или новее: byway работает только с firewall4, а его здесь нет"
    warn "  на 21.02 и старше другой файрвол (iptables): туннель не получат гостевые сети — наполовину рабочий byway не ставится"
    warn "  узнать свою версию: cat /etc/openwrt_release"
    BAD=$((BAD + 1))
    # Отдельная отметка, а не просто счётчик. Остальные недостачи установщик
    # берётся доставить сам, а эту -- нет: firewall4 не пакет, а поколение
    # системы. Значит дальше ставить нечего, и просить у человека ответы тоже
    # незачем. Прежде на 21.02 установщик доходил до вопроса про движок и
    # ТЯНУЛ xray-core из фида на роутер, где byway заведомо не заработает.
    # Поймано прогоном отказа в виртуалке, а не разбором.
    FATAL=1
fi

# ⚠️ Выходим ЗДЕСЬ, а не в конце. Прежде отметка ставилась, а установщик шёл
# дальше: доставлял пакеты, тянул модули ядра и раскладывал поставку по флешу
# -- и только потом объявлял отказ. На системе, где byway заведомо не
# заработает, оставался мусор. Найдено третьим аудитом 2026-09-07.
#
# Список недостач при этом полон: всё, что проверялось выше, уже сказано.
if [ "${FATAL:-0}" = 1 ]; then
    echo
    die "система не подходит -- ничего не установлено"
fi

# Ставим недостающее сами, а не отказываемся. Отказ остаётся на случай, когда
# установка НЕ УДАЛАСЬ: тогда человеку и правда есть что чинить руками.
for c in curl; do
    command -v "$c" >/dev/null 2>&1 && continue
    sayf "нет %s -- установка" "$c"
    add_pkg "$c" && command -v "$c" >/dev/null 2>&1 ||
        { warnf "не поставился %s: поставить вручную" "$c"; pkg_why; BAD=$((BAD + 1)); }
done

# Поставка рядом со скриптом. Её может не быть вовсе: README предлагает
# запуск одной строкой, и тогда на роутер попадает ТОЛЬКО этот файл. Раньше
# такой запуск падал на первой же проверке -- то есть два из трёх описанных
# в README способов установки не работали ни разу. Проверка стоит ПОСЛЕ
# установки curl: без него дотянуть нечем.
have_src() {
    # Не только «да/нет»: имя недостающего файла нужно вызывающему. Прежняя
    # проверка его называла и останавливалась, и терять это при переходе на
    # загрузку было бы шагом назад -- половина поставки рядом это не «поставки
    # нет», а испорченная копия, и подменять её молча нельзя.
    _miss=""; _got=0
    for _f in byway etc-init.d-byway etc-config-byway; do
        if [ -f "$SRC/$_f" ]; then
            _got=$((_got + 1))
        else
            _miss="$_miss $_f"
        fi
    done
    [ -z "$_miss" ]
}

# Только файлы конкретного подписанного выпуска. Xray и main сюда не попадают.
_mirror_warned=0
release_dl() {
    local _file="$1" _dest="$2" _time="$3" _url="$4" _host
    dl "$_file (GitHub)" --max-time "$_time" -o "$_dest" "$_url" && return 0
    [ "${NO_MIRROR:-0}" != 1 ] && [ "${BYWAY_NO_VERIFY:-0}" != 1 ] || return 1
    for _host in dl.getbyway.ru cf.getbyway.ru; do
        dl "$_file ($_host)" --max-time "$_time" -o "$_dest" \
            "https://$_host/byway/releases/v$VER/$_file" && return 0
    done
    # Доступность raw.githubusercontent.com не гарантирует загрузку архива и подписи.
    if [ -z "$GH" ] && [ "$_mirror_warned" = 0 ]; then
        warn "GitHub и зеркала byway не отдали файл. Загрузка через сторонний сервис gh-proxy. Отключить зеркала можно с помощью NO_MIRROR=1."
        _mirror_warned=1
    fi
    dl "$_file (gh-proxy)" --max-time "$_time" -o "$_dest" "$MIRROR/$_url"
}

fetch_src() {
    gh_ready
    # Причины различаем: «нечем качать» лечится одной командой, «не скачалось»
    # -- совсем другим разговором. Сводить их к одному сообщению значит
    # отправить человека чинить не то.
    for _need in curl tar; do
        command -v "$_need" >/dev/null 2>&1 ||
            dief "нет утилиты %s -- это не похоже на рабочий OpenWrt" "$_need"
    done
    # mktemp: атомарно и права 700 -- каталог с $$, заведённый заранее
    # другим пользователем, mkdir -p принимал как свой.
    _sd=$(mktemp -d /tmp/byway-src.XXXXXX) || return 1
    # Убираем за собой НА ВЫХОДЕ, а не здесь: из этого каталога идёт
    # установка, он нужен до последнего шага. Без трапа каждый запуск
    # оставлял мегабайт в tmpfs навсегда -- это ОПЕРАТИВНАЯ ПАМЯТЬ роутера,
    # а не диск. На боевом 2026-09-07 набралось семь таких каталогов, 6.8 МБ.
    # Тег -- то, что обещано и на что рассчитан этот файл. Ветка нужна, пока
    # тега ещё нет, но уходить на неё можно ТОЛЬКО когда тега действительно
    # нет: различаем по коду ответа, а не по любому отказу curl. Иначе
    # оборванная сеть на теге молча уводила бы установку на непомеченную
    # ветку -- ровно то, чего README обещает не делать («ссылка ведёт на тег,
    # а не на ветку»).
    _url="https://github.com/$REPO/archive/refs/tags/v$VER.tar.gz"
    _tagged=1
    if [ "${BYWAY_ALLOW_MAIN:-0}" = 1 ] && [ "$(http_code "$_url")" = 404 ]; then
        warnf "выпуска v%s ещё нет — взята разрабатываемая версия (main)" "$VER"
        dl "byway main" --max-time 120 -o "$_sd/src.tgz" "https://github.com/$REPO/archive/refs/heads/main.tar.gz" || return 1
        _tagged=0
    else
        release_dl "byway-$VER.tar.gz" "$_sd/src.tgz" 120 "$_url" || return 1
    fi
    tar -xzf "$_sd/src.tgz" -C "$_sd" 2>/dev/null || return 1
    rm -f "$_sd/src.tgz"
    _cf=$(find "$_sd" -maxdepth 3 -type f -name etc-config-byway 2>/dev/null | head -1)
    [ -n "$_cf" ] || return 1
    SRC=$(dirname "$_cf")
    have_src || return 1
    # Архив тега -- только с подписью выпуска: зеркало gh-proxy чужое.
    if [ "$_tagged" = 1 ] && [ "${BYWAY_NO_VERIFY:-0}" != 1 ]; then
        # 1 -- проверить нечем (нет usign, нет подписи): обход назвать
        # можно. 2 -- подлинность опровергнута: обход не советовать.
        _vr=0; verify_src "$SRC" "$_sd" || _vr=$?
        case "$_vr" in
          0) ;;
          1) die "подпись выпуска проверить нечем — установка отменена; без проверки: BYWAY_NO_VERIFY=1 в начале команды установки" ;;
          *) die "архив byway не совпал с подписанным выпуском — подменён или повреждён; установка отменена, повторить позже" ;;
        esac
    fi
    [ "${BYWAY_NO_VERIFY:-0}" = 1 ] && warn "BYWAY_NO_VERIFY=1: подпись выпуска не проверяется"
    return 0
}

# Подпись выпуска (с 0.3.0): SHA256SUMS и его подпись -- вложения выпуска,
# ключ -- BYWAY_PUBKEY выше. Каждый файл архива -- в списке и с той суммой.
verify_src() {   # 1 -- корень распакованного архива, 2 -- рабочий каталог
    command -v usign >/dev/null 2>&1 || { warn "нет usign — подпись выпуска проверить нечем"; return 1; }
    _rel="https://github.com/$REPO/releases/download/v$VER"
    release_dl "SHA256SUMS" "$2/SHA256SUMS" 30 "$_rel/SHA256SUMS" &&
        release_dl "SHA256SUMS.sig" "$2/SHA256SUMS.sig" 30 "$_rel/SHA256SUMS.sig" ||
        { warn "у выпуска нет подписи (SHA256SUMS.sig) либо она не скачалась"; return 1; }
    printf 'untrusted comment: byway release key public key\n%s\n' "$BYWAY_PUBKEY" > "$2/key.pub"
    usign -V -q -m "$2/SHA256SUMS" -x "$2/SHA256SUMS.sig" -p "$2/key.pub" ||
        { warn "подпись выпуска не сошлась с ключом byway"; return 2; }
    ( cd "$1" && sha256sum -c "$2/SHA256SUMS" >/dev/null 2>&1 ) ||
        { warn "файлы архива не совпали с подписанным списком"; return 2; }
    [ "$(cd "$1" && find . -type f | sed 's|^\./||' | sort)" = \
      "$(awk '{ sub(/^\*/, "", $2); print $2 }' "$2/SHA256SUMS" | sort)" ] ||
        { warn "в архиве есть файлы вне подписанного списка"; return 2; }
    # Подпись не несёт номера выпуска: подписанный список старого выпуска
    # сошёлся бы и под новым тегом. Номер -- из подписанных файлов.
    grep -qx "VER=$VER" "$1/install.sh" 2>/dev/null &&
        grep -qx "BYWAY_NUM=\"$VER\"" "$1/byway" 2>/dev/null ||
        { warnf "архив не того выпуска: внутри не v%s" "$VER"; return 2; }
    say "подпись выпуска сошлась с ключом byway"
    return 0
}

_src_local=0
if ! have_src; then
    if [ "$_got" -gt 0 ]; then
        warnf "файлы byway рядом со скриптом неполные, не хватает:%s" "$_miss"
        warn "  полный набор загружается с GitHub, файлы рядом не используются"
    else
        say "рядом со скриптом нет файлов byway — загрузка с GitHub"
    fi
    fetch_src ||
        dief "не удалось загрузить файлы byway — скачать архив с github.com/%s и запустить install.sh из него" "$REPO"
    sayf "файлы byway загружены в %s" "$SRC"
else
    _src_local=1
fi

# Локальная поставка ставится от root, поэтому проверяется, а не принимается на
# веру: каталог `./tmp` (1777) и файлы, которые может писать кто угодно, — это
# подмена установщика локальным пользователем (аудит 0.4.3, К2). Содержимое
# сверяется с подписанным SHA256SUMS выпуска. Своё дерево (разработка, стенд) —
# явно BYWAY_LOCAL=1, без проверки — BYWAY_NO_VERIFY=1.
src_safe() {
    for _f in "$SRC" "$SRC/byway" "$SRC/etc-init.d-byway" "$SRC/etc-config-byway"; do
        [ -e "$_f" ] || continue
        [ -L "$_f" ] && return 1
        [ -n "$(find "$_f" -maxdepth 0 -perm -022 2>/dev/null)" ] && return 1
    done
    return 0
}
if [ "$_src_local" = 1 ]; then
    src_safe || die "файлы byway лежат в общем каталоге — такую поставку root не ставит: распакуйте архив в свой каталог или ставьте одной строкой"
    if [ "${BYWAY_LOCAL:-0}" = 1 ] || [ "${BYWAY_NO_VERIFY:-0}" = 1 ]; then
        warn "локальная поставка: подпись выпуска не проверяется (BYWAY_LOCAL/BYWAY_NO_VERIFY)"
    else
        _sd=$(mktemp -d /tmp/byway-verify.XXXXXX) || die "негде проверить подпись: нет места в /tmp"
        _vr=0; verify_src "$SRC" "$_sd" || _vr=$?
        rm -rf "$_sd"
        _sd=""
        case "$_vr" in
          0) ;;
          1) die "подпись локальной поставки проверить нечем — установка отменена; своё дерево: BYWAY_LOCAL=1, без проверки: BYWAY_NO_VERIFY=1" ;;
          *) die "локальная поставка не совпала с подписанным выпуском — установка отменена, повторить позже" ;;
        esac
    fi
fi

for c in uci nft ip; do
    command -v "$c" >/dev/null 2>&1 ||
        { warnf "нет утилиты %s -- это не похоже на рабочий OpenWrt" "$c"; BAD=$((BAD + 1)); }
done

# Модули для tproxy обязательны: без них выражение tproxy в nft не существует,
# и nft отвечает невнятным «No such file or directory» на имени таблицы.
# lsmod показывает только ЗАГРУЖАЕМЫЕ модули. Собранные в ядро он не
# показывает вовсе -- на таких прошивках установщик отказывался работать,
# хотя tproxy там как раз есть. /sys/module/<имя> существует в обоих случаях.
mod_ok() {
    lsmod 2>/dev/null | grep -q "^$1 " && return 0
    [ -d "/sys/module/$1" ] && return 0
    return 1
}

MISSING_MODS=""
for m in nft_tproxy nft_socket; do
    mod_ok "$m" || MISSING_MODS="$MISSING_MODS $m"
done
if [ -n "$MISSING_MODS" ]; then
    sayf "нет модулей ядра:%s -- установка" "$MISSING_MODS"
    # `|| true` обязателен: add_pkg отдаёт код пакетного менеджера, а голый
    # вызов под set -e завершает установщик прямо здесь -- ДО того, как
    # напечатается объяснение и текст лечения, написанные ровно на этот
    # случай. Результат всё равно проверяется следующей строкой, по делу, а
    # не по коду возврата.
    add_pkg kmod-nft-tproxy kmod-nft-socket || true
    # Пакет кладёт модуль, но в ядро он попадёт только при следующей загрузке.
    # Грузим сразу: иначе первая же попытка поднять обвязку упрётся в невнятное
    # «No such file or directory» на имени таблицы.
    for m in $MISSING_MODS; do modprobe "$m" >/dev/null 2>&1 || true; done
    MISSING_MODS=""
    for m in nft_tproxy nft_socket; do
        mod_ok "$m" || MISSING_MODS="$MISSING_MODS $m"
    done
    if [ -n "$MISSING_MODS" ]; then
        warnf "модули так и не встали:%s" "$MISSING_MODS"
        pkg_why
        warn "  без них трафик в туннель не направляется; поставить вручную:"
        warn "  ${PKG:-apk} update && ${PKG:-apk} ${PKG_ADD:-add} kmod-nft-tproxy kmod-nft-socket"
        BAD=$((BAD + 1))
    fi
fi

# procd-ujail: без него ядро Xray работает от root (init-скрипт,
# xray_user_prep), с ним -- от пользователя byway с двумя узкими правами. Не
# ставим молча (владелец 2026-10-18): спрашиваем и прямо говорим, чем грозит
# отказ. Обычно он есть в прошивке; нет -- на сборках для маленьких флешек.
if [ ! -x /sbin/ujail ]; then
    warn "нет пакета procd-ujail: без него ядро Xray будет работать от root — это небезопасно, ошибка в ядре даст доступ ко всему роутеру"
    if ask "Поставить procd-ujail, чтобы ядро работало от отдельного пользователя с узкими правами?" y; then
        add_pkg procd-ujail || true
        if [ -x /sbin/ujail ]; then
            say "procd-ujail поставлен: ядро будет работать не от root"
        else
            warn "procd-ujail не поставился — ядро будет работать от root"
            pkg_why
        fi
    else
        warn "ядро будет работать от root; поставить позже:"
        warn "  ${PKG:-apk} update && ${PKG:-apk} ${PKG_ADD:-add} procd-ujail && /etc/init.d/byway restart"
    fi
fi

# Имя файла в выпусках Xray под нашу архитектуру. Соответствие (case ниже)
# сверено со списком файлов выпуска: имена там свои, не как у uname.
# Плавающая точка на MIPS. Go собирает mips32le и mips64le с АППАРАТНОЙ
# плавающей точкой, и XTLS выкладывает только такую сборку -- softfloat в
# выпуске нет вовсе (сверено по списку файлов выпуска, а не по памяти).
# Между тем ходовые роутерные ядра -- 24Kc на ath79, 1004Kc на mt7621 --
# сопроцессора не имеют, и бинарник падает на первой же инструкции с
# «Illegal instruction». Из фида приезжает тот же Xray, собранный softfloat,
# и работает: проверено на стенде mipsel_24kc, где GitHub-сборка не пошла, а
# фидовая ответила `linux/mipsle` той же версии.
#
# Спрашиваем ДО скачивания. Проверка запуском после распаковки никуда не
# делась и остаётся вторым кольцом, но одна она заставляет роутер вытянуть
# 35 МБ по своему каналу и записать их на флеш, которого у MIPS-железок и
# так мало, -- чтобы тут же выбросить.
#
# Сомнение толкуем в пользу загрузки: нет /proc/cpuinfo или он пуст -- не
# отказываем, пусть решает проверка запуском.
mips_nofpu() {
    case "$(uname -m)" in mips*) ;; *) return 1 ;; esac
    # ⚠️ Содержимое, а не `[ -s ]`: файлы procfs отдают НУЛЕВОЙ размер, и
    # проверка на непустоту отключала саму себя -- на госте без сопроцессора
    # функция отвечала «качать можно». Поймано стендом, а не чтением.
    _ci=$(cat /proc/cpuinfo 2>/dev/null || true)
    [ -n "$_ci" ] || return 1
    # С сопроцессором ядро дописывает «FPU V…» в строку модели; без него
    # слова fpu в файле нет нигде.
    case "$_ci" in *[Ff][Pp][Uu]*) return 1 ;; esac
    return 0
}

xray_asset() {
    # Сначала DISTRIB_ARCH прошивки, и только потом uname. Причина: `uname -m`
    # на MIPS отдаёт одинаковое `mips` и для big-endian, и для little-endian,
    # то есть ветки mipsel и mips64el были недостижимы, а на самом ходовом
    # mt7621 (mipsel) качалась big-endian сборка. Она не запускалась, проверка
    # ниже это ловила -- и путь «взять с GitHub» на всём MIPS был мёртв.
    _da=""
    [ -f /etc/openwrt_release ] &&
        _da=$(sed -n "s/^DISTRIB_ARCH='\([^']*\)'.*/\1/p" /etc/openwrt_release | head -1)
    case "$_da" in
        aarch64*)          echo linux-arm64-v8a; return 0 ;;
        mipsel_*)          echo linux-mips32le;  return 0 ;;
        mips64el_*)        echo linux-mips64le;  return 0 ;;
        mips64_*)          echo linux-mips64;    return 0 ;;
        mips_*)            echo linux-mips32;    return 0 ;;
        x86_64*)           echo linux-64;        return 0 ;;
        i386*|i486*|i686*) echo linux-32;        return 0 ;;
        riscv64*)          echo linux-riscv64;   return 0 ;;
    esac
    # arm сюда доходит намеренно: в DISTRIB_ARCH он записан именем ядра
    # (arm_cortex-a7_neon-vfpv4), а v6 от v7 различает как раз uname.
    case "$(uname -m)" in
        aarch64)          echo linux-arm64-v8a ;;
        armv7l|armv7|arm) echo linux-arm32-v7a ;;
        armv6l)           echo linux-arm32-v6 ;;
        x86_64)           echo linux-64 ;;
        i386|i486|i686)   echo linux-32 ;;
        mips)             echo linux-mips32 ;;
        mipsel)           echo linux-mips32le ;;
        mips64)           echo linux-mips64 ;;
        mips64el)         echo linux-mips64le ;;
        riscv64)          echo linux-riscv64 ;;
        *) return 1 ;;
    esac
}

# stable — последний стабильный выпуск, any — самый свежий, включая предвыпуски.
xray_ver_top() {   # 1 -- stable | any
    if [ "$1" = stable ]; then
        _vu=https://api.github.com/repos/XTLS/Xray-core/releases/latest
    else
        _vu="https://api.github.com/repos/XTLS/Xray-core/releases?per_page=1"
    fi
    dl "Xray-core (API)" --max-time 25 "$(gh "$_vu")" |
        sed -n 's/.*"tag_name"[^"]*"v\([^"]*\)".*/\1/p' | head -1
}

# Движок с GitHub. Отдельно от фида, потому что в фиде версия та, что собрали
# вместе с прошивкой, а Xray меняется быстро: транспорты чинят и добавляют.
xray_from_github() {
    gh_ready
    if mips_nofpu; then
        warn "на этом процессоре сборка с GitHub не запустится: MIPS там только с аппаратной плавающей точкой, а сопроцессора здесь нет"
        warn "  из пакетов OpenWrt ставится сборка без аппаратной плавающей точки"
        return 1
    fi
    _as=$(xray_asset) || { warnf "нет подходящего файла выпуска для %s" "$(uname -m)"; return 1; }

    # Место проверяем ДО скачивания. Бинарник около 35 МБ несжатого, и на
    # роутере с 43-мегабайтным флешем он либо влезает, либо нет -- узнать об
    # этом на середине распаковки значит получить переполненный раздел.
    # Каталог создаём ДО замера: df по несуществующему пути молчит и отдаёт
    # пустую строку, а пустая строка трактовалась как ноль -- и ветка «взять
    # с GitHub» не срабатывала НИ РАЗУ, всегда откатываясь в фид. Меряем
    # /overlay: /usr/local лежит именно там.
    mkdir -p /usr/local/bin
    _free=$(free_mb)
    # 25, а не 45: 35 МБ несжатого бинарника ubifs дожимает примерно вдвое.
    # Пустой ответ df -- это «не знаю», а не «ноль»: тогда качаем и проверяем
    # делом, а не отказываем заранее.
    if [ -n "$_free" ] && [ "$_free" -lt 25 ]; then
        warnf "на флеше свободно %s МБ, движку нужно около 25 -- ставится из пакетов OpenWrt" "$_free"
        return 1
    fi

    command -v unzip >/dev/null 2>&1 || add_pkg unzip
    command -v unzip >/dev/null 2>&1 || { warn "нет unzip, распаковать нечем"; return 1; }

    # Номер версии к этому месту уже разрешён: слова сюда не доходят.
    case "$_ver" in
      ''|*[!0-9.]*) warnf "непонятный номер версии «%s»" "$_ver"; return 1 ;;
    esac

    # Архив -- в память, распаковка -- на флеш. Наоборот нельзя: сложенные
    # рядом архив и бинарник занимают весь раздел.
    # Имя с номером процесса, а не постоянное. /tmp общий: постоянное
    # `/tmp/xray.zip` мог заранее создать кто угодно с правами на запись, а
    # `unzip -o` от root распаковал бы ЕГО содержимое в /usr/local/bin.
    # Защита -- непредсказуемое имя и удаление чужого файла перед записью;
    # сумма из .dgst выпуска сверяется ниже, когда есть sha256sum.
    # Свой каталог (mktemp, 700): файл с $$ в общем /tmp другой пользователь
    # создаёт заранее, root пишет в него, а владелец меняет содержимое уже
    # после сверки суммы (fs.protected_regular на OpenWrt выключен).
    _zd=$(mktemp -d /tmp/byway-xray.XXXXXX) || return 1
    _z=$_zd/xray.zip
    sayf "загрузка Xray-core %s (%s)" "$_ver" "$_as"
    _zu="https://github.com/XTLS/Xray-core/releases/download/v$_ver/Xray-$_as.zip"
    dl "Xray-$_as.zip" --max-time 300 -o "$_z" "$(gh "$_zu")" ||
        { warn "не скачался"; rm -rf "$_zd"; return 1; }
    # Сверка с SHA2-256 из .dgst того же выпуска: от битой загрузки и от
    # посредника, отдавшего не то, -- а зеркало gh-proxy здесь ЧУЖОЕ. Не
    # подпись: .dgst лежит рядом с архивом. Нет sha256sum -- архив не ставим,
    # берётся ядро из пакетов OpenWrt (так же отказывает byway engine).
    if command -v sha256sum >/dev/null 2>&1; then
        _zw=$(dl "Xray-$_as.zip.dgst" --max-time 30 "$(gh "$_zu.dgst")" |
              sed -n 's/^SHA2-256= *\([0-9a-f]\{64\}\).*/\1/p' | head -1)
        _zg=$(sha256sum "$_z" 2>/dev/null | cut -d' ' -f1)
        if [ -z "$_zw" ]; then
            warn "контрольная сумма выпуска (.dgst) не получена — архив отброшен"; rm -rf "$_zd"; return 1
        fi
        if [ "$_zw" != "$_zg" ]; then
            warn "архив не сошёлся с контрольной суммой SHA2-256 из выпуска — отброшен"; rm -rf "$_zd"; return 1
        fi
        say "архив сверен с контрольной суммой из выпуска"
        # Проверенная версия -- ещё и с суммой, вшитой в byway: .dgst лежит
        # рядом с архивом и подменяется вместе с ним.
        if [ "$_ver" = "$XRAY_TESTED" ]; then
            _zb=$(printf '%s\n' "$XRAY_TESTED_SUMS" | sed -n "s/^$_as=//p")
            if [ -n "$_zb" ] && [ "$_zb" != "$_zg" ]; then
                warn "архив не сошёлся с суммой, вшитой в byway для проверенной версии — отброшен"; rm -rf "$_zd"; return 1
            fi
        fi
    else
        warn "нет sha256sum — архив движка нечем сверить, ставится ядро из пакетов OpenWrt"
        rm -rf "$_zd"; return 1
    fi

    mkdir -p /usr/local/bin
    # Убираем и обломок: unzip мог успеть записать часть файла, а это
    # мегабайты на разделе в 43.7 МБ. Путь стал достижим именно теперь, когда
    # порог места опущен и ветка «взять с GitHub» наконец работает.
    # В своё имя (.new), не в /usr/local/bin/xray: там бывает чужое ядро, и
    # unzip -o затирал его, а при сбое удалял (Ф9, п4-10). *.new запасным
    # ядром не считается.
    _xn="/usr/local/bin/xray-$_ver.new"
    unzip -p "$_z" xray > "$_xn" 2>/dev/null && [ -s "$_xn" ] ||
        { warn "не распаковался"; rm -rf "$_zd" "$_xn"; return 1; }
    rm -rf "$_zd"
    chmod 755 "$_xn" && mv "$_xn" "/usr/local/bin/xray-$_ver" ||
        { warn "не распаковался"; rm -f "$_xn"; return 1; }

    # Проверяем, что оно вообще запускается на этом железе: неверно угаданная
    # архитектура даёт не ошибку скачивания, а «Exec format error» потом.
    if ! "/usr/local/bin/xray-$_ver" version >/dev/null 2>&1; then
        warn "скачанный движок не запускается на этом железе -- ставится из пакетов OpenWrt"
        rm -f "/usr/local/bin/xray-$_ver"
        return 1
    fi
    XRAY_PATH="/usr/local/bin/xray-$_ver"
    sayf "движок готов: %s" "$XRAY_PATH"
}

# ⚠️ Место проверяем ЗДЕСЬ, до движка, а не после него. Прежде проверка стояла
# в конце -- и мерила флеш сразу после записи тридцати пяти мегабайт, когда
# ubifs ещё не успел их дожать. На приёмке 2026-09-07 это дало отказ «меньше
# 2 МБ свободно» на разделе, где через минуту было свободно 21 МБ: byway не
# установился вовсе, а движок остался лежать. Худший исход -- отказ, оставивший
# мусор.
#
# Ещё и потому здесь, что сразу после записи число ВРЁТ: сжатие идёт лениво, и
# судить по нему нельзя в принципе.
FREE=$(free_mb)
[ "${FREE:-99}" -ge 2 ] || { warn "на флеше меньше 2 МБ свободно"; BAD=$((BAD + 1)); }

XRAY_PATH=""
if [ "${FATAL:-0}" = 1 ]; then
    # Движок не трогаем вовсе: система не годится, и ставить на неё
    # тридцатипятимегабайтный бинарник -- это мусор на чужом флеше.
    say "движок не ставится: система не подходит, см. выше"
# ⚠️ Настройку СПРАШИВАЕМ, а не угадываем. Прежде «движка нет» решалось тремя
# способами, и ни один не смотрел в byway.main.xray_bin -- хотя ниже путь
# записывается именно туда. `command -v` для самого частого случая бесполезен:
# /usr/local/bin не входит в PATH OpenWrt; шаблон xray-* не ловит файл с именем
# просто `xray`. Человек, указавший свой движок, получал предложение поставить
# ещё один. Найдено третьим аудитом 2026-09-07.
elif _xb=$(uci -q get byway.main.xray_bin 2>/dev/null); [ -n "$_xb" ] && [ -x "$_xb" ]; then
    sayf "движок уже указан в настройках: %s" "$_xb"
elif ! command -v xray >/dev/null 2>&1 && [ ! -x /usr/bin/xray ] && ! xray_any; then
    echo
    # ⚠️ Спрашиваем про ВЕРСИЮ, а не про источник. Откуда её брать -- наша
    # забота: сперва GitHub, не вышло -- прошивка. Прежнее меню предлагало
    # выбрать «из фида или с GitHub», то есть требовало от человека знать
    # нашу кухню, а потом ещё и вписать номер версии руками словом. Владелец
    # на приёмке 2026-09-07: «будь я человеком, впервые читающий это, нихуя
    # бы не понял».
    if mips_nofpu; then
        # На этом процессоре варианты с GitHub невозможны в принципе -- не
        # предлагаем их вовсе, вместо того чтобы отказывать после выбора.
        say "Движок Xray-core. Сборки с GitHub на этом процессоре не запускаются —"
        say "доступна только версия из пакетов OpenWrt:"
        line "     1) поставить из пакетов OpenWrt  -- по умолчанию"
        line "     2) не ставить -- путь к своему xray указать потом"
        _c=$(askv "Выбор" 1)
        case "$_c" in
          2) warn "движок не ставится: указать путь после установки"
             warn "  byway set xray_bin /путь/к/xray"
             _c=9 ;;
          *) _c=1 ;;
        esac
    else
        say "Движок Xray-core. Какую версию поставить:"
        linef "     1) проверенную с byway -- %s  (по умолчанию)" "$XRAY_TESTED"
        line "     2) самую свежую, включая предвыпуски"
        line "     3) самую свежую стабильную"
        line "     4) не ставить -- путь к своему xray указать потом"
        line "     либо впишите номер версии, например 26.3.27"
        _c=$(askv "Выбор" 1)
        _ver=""
        case "$_c" in
          ''|1)  _ver=$XRAY_TESTED ;;
          2)     _ver=$(xray_ver_top any) ;;
          3)     _ver=$(xray_ver_top stable) ;;
          4)     warn "движок не ставится: указать путь после установки"
                 warn "  byway set xray_bin /путь/к/xray"
                 _c=9 ;;
          # Номером -- чтобы не заставлять выбирать из списка того, кто уже
          # знает, что ему нужно.
          [0-9]*.[0-9]*) _ver=$_c ;;
          *)     warnf "ответ «%s» непонятен -- взята проверенная версия" "$_c"
                 _ver=$XRAY_TESTED ;;
        esac
        # Итог складываем в _c ЯВНО: 0 -- движок уже стоит, 1 -- ставить из
        # прошивки, 9 -- не ставить вовсе. Прежде здесь стоял разбор «всё, что
        # не 3, считаем единицей» -- и после удачной загрузки с GitHub он
        # ставил движок ВТОРОЙ раз, из фида. Найдено при этой же правке.
        #
        # ⚠️ Служебный код -- 9, и это не вкусовщина. Он был 3, то есть
        # СОВПАДАЛ с номером пункта меню «самую свежую стабильную»: ответ «3»
        # проходил в case, честно спрашивал у GitHub номер выпуска, а потом
        # оба блока установки пропускались этим самым условием. Роутер
        # оставался с полностью установленным byway БЕЗ движка, служба не
        # стартовала, а установщик отчитывался успехом -- предупреждение
        # печатал только пункт 4. Хуже отказа: отказ виден. Найдено четвёртым
        # аудитом, заход 3.
        if [ "$_c" != 9 ]; then
            if [ -z "$_ver" ]; then
                warn "не удалось узнать номер версии на GitHub -- ставится из пакетов OpenWrt"
                _c=1
            elif sayf "версия: %s" "$_ver"; xray_from_github; then
                _c=0
            else
                _c=1
            fi
        fi
    fi
    if [ "$_c" = 1 ]; then
        say "установка xray-core из пакетов OpenWrt"
        add_pkg xray-core || true   # см. про set -e у вызова для модулей
        command -v xray >/dev/null 2>&1 || [ -x /usr/bin/xray ] || {
            warn "Xray-core не поставился из пакетов OpenWrt"
            # Сперва самая частая причина, и она не в сети. Движок -- это
            # около тридцати мегабайт распакованными, а на дешёвых роутерах
            # раздел под изменения бывает и меньше четырёх: у 8 МБ флеша
            # overlay доходит до 768 КБ, у 16 МБ -- 3,5-8 МБ. Тогда не
            # поставится НИ ОДИН движок, и советовать «повторите команду
            # руками» -- значит отправить человека по кругу.
            #
            # Проверяем ПОСЛЕ неудачи, а не до: файловые системы роутеров
            # жмут, и предсказать занятое место по размеру пакета нельзя.
            # Судим по факту отказа плюс по остатку.
            _fe=$(free_mb)
            if [ -n "$_fe" ] && [ "$_fe" -lt 15 ]; then
                warnf "на флеше свободно %s МБ, а движку нужно около 30 -- он не поместится" "$_fe"
                warn "  это не поправить настройкой: нужен роутер с большим флешем либо extroot на USB"
            else
                pkg_why
                warn "  ${PKG:-apk} update && ${PKG:-apk} ${PKG_ADD:-add} xray-core -- либо положить бинарник вручную"
                warn "  и указать путь: byway set xray_bin /путь/к/xray"
            fi
            BAD=$((BAD + 1))
        }
    fi
fi

if [ "$BAD" -gt 0 ]; then
    echo
    # Почти всё выше не ставится по одной причине -- нет интернета. Отдельными
    # строками про curl и модули это выглядит как отдельные беды, и человек
    # чинит их поочерёдно. Проверено на стенде: гость с опущенным wan получал
    # ровно такой отказ. Диагноз ставится ТОЛЬКО на пути отказа, лишней
    # задержки в обычной установке от него нет.
    #
    # Порядок проверок -- от ближнего к дальнему, и он важен: без маршрута DNS
    # тоже не отвечает, и первая же редакция этого блока послала человека
    # чинить dnsmasq, когда лежал wan. Маршрут вдобавок виден локально, без
    # единого пакета и без ожидания.
    if [ "$PKG_UPDATED" = 1 ]; then
        if ! ip route 2>/dev/null | grep -q "^default"; then
            warn "и главное: у роутера нет маршрута наружу — почти всё выше поэтому"
            warn "  проверить: ifstatus wan, ip route, ip link"
        elif ! nslookup downloads.openwrt.org >/dev/null 2>&1; then
            warn "и главное: DNS не отвечает — почти всё выше поэтому"
            warn "  проверить: cat /etc/resolv.conf, /etc/init.d/dnsmasq restart"
        elif ! wget -q -T5 -O /dev/null http://downloads.openwrt.org/ 2>/dev/null; then
            warn "и главное: выход в интернет закрыт — почти всё выше поэтому"
            warn "  проверить: firewall, ping 1.1.1.1, traceroute"
        fi
    fi
    dief "проблем: %s — устранить перечисленное выше и запустить установку снова" "$BAD"
fi
say "всё на месте"

echo
say "── Установка ──"

mkdir -p /usr/local/bin /etc/byway /etc/byway/presets /etc/byway/lang /etc/byway/routes
# Кладём через временное имя и mv, а не cp поверх. Разница видна при
# обновлении: `byway update` запускает этот установщик из САМОГО себя, cp
# пишет в тот же inode, который читает работающая оболочка, и она дочитывает
# хвост уже новой версии со старого смещения. Проверено стендом на sh, dash и
# bash -- все три исполнили обрывок чужого файла. mv даёт новый inode, старый
# живёт до конца процесса.
put() {  # $1 откуда, $2 куда, $3 права
    cp "$1" "$2.new" && chmod "$3" "$2.new" && mv "$2.new" "$2" && return 0
    # Отказ должен быть громким. Прежняя форма (cp && chmod прямо в теле
    # скрипта) под set -e прощалась и установка ехала дальше, спотыкаясь
    # позже о «byway: not found»; новая уронила бы скрипт молча, без единого
    # слова. Ни то ни другое не годится: говорим, что не легло и почему
    # смотреть.
    rm -f "$2.new" 2>/dev/null || true
    dief "не удалось записать %s — проверить место на флеше и права" "$2"
}
# Копия прежней версии для отката (byway update --rollback). Её делает
# cmd_update новой версии; обновление с 0.2.4 идёт под СТАРЫМ cmd_update,
# который целиком копию не делал, -- и первый запуск движка в ujail
# оставался без отката. Копию обновляем, когда она не та, что стоит: сверяем
# номер версии из byway. Свежесть по времени обманывала — две установки
# подряд оставляли prev.tgz от прошлой версии, и --rollback возвращал то же
# самое, что уже стоит (аудит 0.4.3, В7). Список -- как у up_snapshot
# (uc/update.uc), править парой.
# Копия -- ~200 КБ во флеш ДО проверки места ниже: на почти полном флеше она
# съедала остаток (Ф9, п3-46). Меньше 3 МБ -- без копии, словами.
_pf=$(df -k /etc 2>/dev/null | awk 'NR==2 { print $4 }')
if [ "$WAS_INSTALLED" = 1 ] && [ "${_pf:-0}" -lt 3072 ]; then
    warn "на флеше меньше 3 МБ — копия для отката (byway update --rollback) не сделана"
elif [ "$WAS_INSTALLED" = 1 ]; then
    _cur=$OLD_NUM
    _prev=""
    [ -f /etc/byway/prev.tgz.ver ] && _prev=$(cat /etc/byway/prev.tgz.ver 2>/dev/null)
    # При повторе той же поставки оставляем точку отката. Обновление
    # через byway update уже сохранило копию, включая --force.
    if [ ! -s /etc/byway/prev.tgz ] || { [ "$_prev" != "$_cur" ] &&
       ! { cmp -s "$SRC/byway" /usr/local/bin/byway &&
           cmp -s "$SRC/etc-init.d-byway" /etc/init.d/byway &&
           cmp -s "$SRC/uninstall.sh" /usr/local/bin/byway-uninstall; }; }; then
        _us=""
        for _uf in /usr/local/bin/byway /etc/init.d/byway /usr/local/bin/byway-uninstall \
                   /www/luci-static/resources/view/byway /www/luci-static/resources/byway \
                   /usr/share/luci/menu.d/luci-app-byway.json \
                   /usr/share/rpcd/acl.d/luci-app-byway.json /etc/byway/lang; do
            [ -e "$_uf" ] && _us="$_us ${_uf#/}"
        done
        # shellcheck disable=SC2086
        if tar czf /etc/byway/prev.tgz.new -C / $_us 2>/dev/null && [ -s /etc/byway/prev.tgz.new ] &&
           mv /etc/byway/prev.tgz.new /etc/byway/prev.tgz; then
            chmod 600 /etc/byway/prev.tgz
            printf '%s\n' "$_cur" > /etc/byway/prev.tgz.ver
            chmod 600 /etc/byway/prev.tgz.ver 2>/dev/null || true
        else
            rm -f /etc/byway/prev.tgz.new 2>/dev/null || true
        fi
    fi
fi
put "$SRC/byway" /usr/local/bin/byway 755
# Сумма выложенного файла -- сразу после программы, до остальных put: обрыв
# на следующем шаге раньше оставлял сумму ПРЕЖНЕЙ версии, и автообновление
# считало новую программу «правленной руками» навсегда (аудит 0.4.3).
# По сумме автообновление отличает свою версию от правленой: перетереть
# чужую правку молча -- худшее для программы, обновляющейся сама.
mkdir -p /etc/byway
md5sum /usr/local/bin/byway 2>/dev/null | cut -d' ' -f1 > /etc/byway/.binmd5 || true
put "$SRC/etc-init.d-byway" /etc/init.d/byway 755
# ⚠️ Удаление кладём РЯДОМ. Прежде оно не попадало на роутер вовсе: README
# давал три команды `sh uninstall.sh`, а файла с таким именем после установки
# одной строкой не существовало -- поставка живёт во временном каталоге и
# исчезает при первой перезагрузке. Найдено третьим аудитом 2026-09-07.
[ -f "$SRC/uninstall.sh" ] && put "$SRC/uninstall.sh" /usr/local/bin/byway-uninstall 755

# ⚠️ Регистрация в АВТОЗАПУСКЕ. Прежде её не делал никто: install.sh только
# клал файл службы, панель поднимала службу «сейчас» и rc.d-ссылку не
# создавала, а `/etc/init.d/byway enable` жил ТОЛЬКО в тексте памятки
# «Дальше» -- то есть числился шагом человека. README при этом обещал, что в
# консоль лезть не обязательно ни разу. После первой же перезагрузки роутер
# оставался без туннеля, и doctor об этом молчал. Найдено третьим аудитом
# 2026-09-07; в keep-списке прошивки ссылка S90byway значилась всё это время,
# то есть автозапуск был задуман и просто не включался.
#
# Безопасно делать до настройки: при `enabled=0` служба ничего не поднимает.
# disable до enable: при смене START (90 -> 21 в 0.3.0) прежняя ссылка
# S90byway осталась бы рядом с новой, и служба стартовала бы дважды.
# disable снимает все S??byway/K??byway по маске.
/etc/init.d/byway disable >/dev/null 2>&1 || true
/etc/init.d/byway enable >/dev/null 2>&1 || true
if [ -f /etc/sysupgrade.conf ] && grep -qxF /etc/rc.d/S90byway /etc/sysupgrade.conf; then
    # Предсказуемое имя в общем /tmp: симлинка на /etc/shadow обнуляла бы его
    # (аудит 0.4.3). mktemp создаёт файл сам, чужое имя не занять.
    _tf=$(mktemp /tmp/byway-su.XXXXXX) || _tf=
    if [ -n "$_tf" ]; then
        if grep -vxF /etc/rc.d/S90byway /etc/sysupgrade.conf > "$_tf"; then
            mv "$_tf" /etc/sysupgrade.conf
        else
            rm -f "$_tf"
        fi
    fi
fi
if /etc/init.d/byway enabled 2>/dev/null; then
    say "программа и служба установлены, автозапуск включён"
else
    say "программа и служба установлены"
    warn "служба не добавлена в автозапуск -- после перезагрузки туннеля не будет; поправить: /etc/init.d/byway enable"
fi

# Конфигурацию не перетираем: в ней ключ и настройки человека.
if [ -f /etc/config/byway ]; then
    say "конфигурация уже есть, остаётся без изменений"
else
    cp "$SRC/etc-config-byway" /etc/config/byway && chmod 600 /etc/config/byway
    # 600, а не 644: сюда попадёт ключ от VPN. uci и панель работают от
    # root, так что доступ не теряется ни у кого, кому он нужен.
    say "конфигурация создана из шаблона"
fi
# Ключи -- своим пакетом UCI (Ф9, п1-12): роль панели «только чтение» видит
# /etc/config/byway целиком, этот файл -- нет. Прежние ключи из byway byway
# переносит сам при первой команде (keymove ниже, после установки программы).
if [ ! -f /etc/config/byway_key ]; then
    ( umask 077; printf "\nconfig key 'main'\n" > /etc/config/byway_key )
fi
chmod 600 /etc/config/byway_key
/usr/local/bin/byway keymove >/dev/null 2>&1 || true
# Рабочие файлы до 0.4.0 жили в /tmp, теперь -- в /var/run (каталог root).
# Обновление без перезагрузки: отметки состояния -- на новое место, иначе новая
# сборка не снимала свой маршрут таблицы 100 ни при stop, ни при удалении,
# а запрет и «сняли руками» числились снятыми (узкий аудит, н1-22). Кэши
# прежней версии -- прочь: новая соберёт свои.
for _f in route-mine route-mine6 plumb-down blocked blocked.sig blocked.parts nopid \
          engine-restore newver relnote upcheck upcheck-fail upcheck-ok autoupdate watch.last; do
    [ -e "/tmp/byway-$_f" ] || continue
    [ -e "/var/run/byway-$_f" ] || mv -f "/tmp/byway-$_f" "/var/run/byway-$_f" 2>/dev/null || true
    rm -f "/tmp/byway-$_f"
done
rm -f /tmp/byway-domains-all.lst /tmp/byway-subnets-all.lst /tmp/byway-domains-all.lst.sig \
      /tmp/byway-subnets-all.lst.sig /tmp/byway-check.json /tmp/byway-config.new.json \
      /tmp/byway-probe.json /tmp/byway-probe.log /tmp/byway-probe.out /tmp/byway-hostcheck /tmp/byway-dialbug \
      /tmp/byway-bad-entries /tmp/byway-import.txt /tmp/byway-job.log

# Выбранный язык -- в конфигурацию: иначе установщик говорил бы по-английски,
# а всё, что человек откроет следом, -- по-русски.
if [ "$LANG_EN" = 1 ]; then _wl=en; else _wl=ru; fi
if [ "$(uci -q get byway.main.lang)" != "$_wl" ]; then
    uci set byway.main.lang="$_wl" && ucommit byway || true
fi

# Путь к движку -- в настройки. Раньше XRAY_PATH присваивался и не читался
# никем: скачанный с GitHub бинарник лежит под своей версией
# (/usr/local/bin/xray-26.7.28), а служба искала /usr/bin/xray и не
# стартовала -- то есть весь путь «взять движок с GitHub» кончался
# неработающим byway. Ищем и уже стоявший движок: при установке поверх
# скачивания не будет, а путь всё равно нужен. Только что скачанное ядро
# записывается всегда, и мёртвый путь (ядро не пережило sysupgrade, пакет
# снят) тоже ищется заново: прежде непустой xray_bin не трогали вовсе, и
# служба не стартовала с новым ядром на диске.
_xb=$(uci -q get byway.main.xray_bin || true)
if [ -n "$XRAY_PATH" ] || [ -z "$_xb" ] || [ ! -x "$_xb" ]; then
    if [ -z "$XRAY_PATH" ]; then
        if command -v xray >/dev/null 2>&1; then
            XRAY_PATH=$(command -v xray)
        elif [ -x /usr/bin/xray ]; then
            XRAY_PATH=/usr/bin/xray
        else
            # По времени, а не по алфавиту: лексически xray-26.7.9 старше
            # xray-26.7.11, и выбралась бы прошлая версия.
            XRAY_PATH=""
            for _x in $(ls -1t /usr/local/bin/xray-* 2>/dev/null); do
                case "$_x" in *.new) continue ;; esac
                XRAY_PATH=$_x; break
            done
        fi
    fi
    if [ -n "$XRAY_PATH" ] && [ -x "$XRAY_PATH" ]; then
        if uci set byway.main.xray_bin="$XRAY_PATH" && ucommit byway; then
            sayf "движок записан в настройки: %s" "$XRAY_PATH"
        fi
    else
        # Движка нет НИ ОДНОГО, и молчать об этом нельзя: byway при этом
        # установлен целиком, а служба не стартует. Без этой ветки установка
        # объявлялась удавшейся -- и человек шёл искать поломку в панели.
        warn "движок не найден: byway установлен, но служба не поднимется"
        warn "  указать путь: byway set xray_bin /путь/к/xray"
        # Не BAD: тот проверен выше и здесь не действовал (Ф9, п4-57), а
        # отказ откатил бы обновление при осознанном «не ставить движок».
        # Повтор -- у «Готово», где его увидят.
        NOENG=1
    fi
fi

# Списки тоже: пустые создаём, существующие не трогаем.
for l in domains subnets; do
    [ -f "/etc/byway/$l.lst" ] || : > "/etc/byway/$l.lst"
done
say "списки на месте"

# Словарь -- ТОЛЬКО выбранного языка (владелец 2026-09-25). У русского файла
# нет: ключи и есть русский текст. Английский при выборе русского стирается,
# если остался от прежней установки. Сменить язык потом -- byway lang en:
# он докачает словарь под эту же версию.
if [ -d "$SRC/lang" ]; then
    for l in "$SRC"/lang/*.tsv; do
        [ -f "$l" ] || continue
        if [ "$(basename "$l" .tsv)" = "$_wl" ]; then
            # put: отказ громкий, cp && chmod под set -e прощался (прогон 5).
            put "$l" "/etc/byway/lang/$(basename "$l")" 644
        else
            rm -f "/etc/byway/lang/$(basename "$l")" 2>/dev/null || true
        fi
    done
fi

# Панель -- по вопросу и только там, где есть LuCI. Прежде ставилась всегда:
# без LuCI на флеше оставалось ~150 КБ мёртвых файлов, а отчёт говорил
# «панель LuCI: Сервисы → Byway». Умолчание -- «да», кроме повторного запуска,
# где панели нет: значит, от неё уже отказывались.
PANEL=0
if [ ! -f /www/luci-static/resources/luci.js ]; then
    say "LuCI на роутере нет — панель не ставится, управление из консоли: byway menu"
elif [ -d "$SRC/luci" ]; then
    _pdef=y
    [ "$WAS_INSTALLED" = 1 ] && [ ! -d /www/luci-static/resources/view/byway ] && _pdef=n
    ask "Веб-панель в LuCI — настройка byway из браузера, около 150 КБ на флеше. Ставить?" "$_pdef" && PANEL=1
else
    warn "каталога luci рядом нет — панель не установлена"
fi
_PANEL_FILES="/www/luci-static/resources/view/byway /www/luci-static/resources/byway /usr/share/luci/menu.d/luci-app-byway.json /usr/share/rpcd/acl.d/luci-app-byway.json"
if [ "$PANEL" = 0 ] && [ -d /www/luci-static/resources/view/byway ]; then
    # shellcheck disable=SC2086
    rm -rf $_PANEL_FILES 2>/dev/null || true
    for P in $_PANEL_FILES; do
        _tf=$(mktemp /tmp/byway-su.XXXXXX) || _tf=
        if [ -n "$_tf" ]; then
            if grep -vxF "$P" /etc/sysupgrade.conf > "$_tf" 2>/dev/null; then
                mv "$_tf" /etc/sysupgrade.conf
            else
                rm -f "$_tf"
            fi
        fi
    done
    for c in /tmp/luci-indexcache*; do
        [ -f "$c" ] && [ ! -L "$c" ] && : > "$c"
    done
    # reload, а не restart: права перечитываются, а сессии LuCI живы --
    # обновление из панели не теряет свою вкладку посреди задачи (Ф9, п3-31).
    /etc/init.d/rpcd reload >/dev/null 2>&1 || true
    say "панель LuCI убрана"
fi

if [ "$PANEL" = 1 ]; then
    mkdir -p /www/luci-static/resources/view/byway /www/luci-static/resources/byway
    # Модули панели: словарь, внешний вид и подписки. Их подключают вкладки
    # через 'require byway.<имя>', и путь тут не про вкус, а про то, где LuCI
    # ищет модули.
    # put, а не «cp && chmod»: отказ cp в такой цепочке set -e прощал, и
    # панель вставала не целиком под словом «поставлена» (Ф9, п4-58).
    for _m in lang ui subscription; do
        [ ! -f "$SRC/luci/$_m.js" ] || put "$SRC/luci/$_m.js" "/www/luci-static/resources/byway/$_m.js" 644
    done
    # Номер версии в панель: по нему она узнаёт, что браузер показывает её
    # прежнюю из кэша (ui.js, BUILT).
    sed -i "s/@@BYWAY_VERSION@@/$VER/" /www/luci-static/resources/byway/ui.js 2>/dev/null || true
    # Словарь панели -- тоже только выбранного языка: при русском строки
    # перевода вырезаются, модуль остаётся (его подключают все вкладки).
    # Строки перевода -- ровно те, что начинаются с двух табов и кавычки.
    if [ "$LANG_EN" != 1 ] && [ -f /www/luci-static/resources/byway/lang.js ]; then
        _tb=$(printf '\t')
        _lj=$(mktemp /tmp/byway-lang.XXXXXX) || _lj=
        if [ -n "$_lj" ] && sed "/^$_tb$_tb\"/d" /www/luci-static/resources/byway/lang.js > "$_lj"; then
            put "$_lj" /www/luci-static/resources/byway/lang.js 644
        fi
        rm -f "$_lj" 2>/dev/null || true
    fi
    for v in overview settings lists maint advanced; do
        [ ! -f "$SRC/luci/$v.js" ] || put "$SRC/luci/$v.js" "/www/luci-static/resources/view/byway/$v.js" 644
    done
    # Знак: плоское начертание идёт значком вкладки (шестнадцать пикселей --
    # грани там превращаются в грязь), обычное лежит рядом на будущее.
    for _g in logo-flat.svg logo.svg; do
        [ ! -f "$SRC/logo/$_g" ] || put "$SRC/logo/$_g" "/www/luci-static/resources/byway/$_g" 644
    done
    [ ! -f "$SRC/luci/menu.json" ] || put "$SRC/luci/menu.json" /usr/share/luci/menu.d/luci-app-byway.json 644
    [ ! -f "$SRC/luci/acl.json" ] || put "$SRC/luci/acl.json" /usr/share/rpcd/acl.d/luci-app-byway.json 644
    # Кэш меню LuCI надо сбросить, иначе раздел не появится до перезагрузки.
    # Только обычный файл: симлинку на чужой root-файл `: >` обнулила бы.
    for c in /tmp/luci-indexcache*; do
        [ -f "$c" ] && [ ! -L "$c" ] && : > "$c"
    done
    # Файлы панели браузер берёт по адресу с ?v=, а в нём LuCI держит время
    # изменения базы пакетов (pkgs_update_time). Панель ставится мимо apk и
    # opkg: без touch адрес прежний, и браузер показал бы старую из кэша.
    for _db in /lib/apk/db/installed /usr/lib/opkg/status; do
        [ -f "$_db" ] && touch "$_db"
    done
    # reload, а не restart: права перечитываются, сессии LuCI живы (Ф9, п3-31).
    /etc/init.d/rpcd reload >/dev/null 2>&1 || true
    say "панель LuCI: Сервисы → Byway"
fi

# Пути в keep-список прошивки: без этого sysupgrade снесёт byway, а
# /etc/config/byway оставит -- служба без программы.
# Перечислены ФАЙЛЫ, а не каталог /usr/local/bin целиком: там же обычно лежит
# бинарник Xray на 34 МБ, а sysupgrade пакует сохраняемое в память -- каталогом
# целиком мы бы клали роутер на ровном месте.
# Последняя строка файла без перевода строки склеилась бы с первым дописанным
# путём: и чужая запись, и /etc/byway/ пропадали из списка (Ф9, п3-39).
[ ! -s /etc/sysupgrade.conf ] || [ "$(tail -c 1 /etc/sysupgrade.conf | wc -l)" = 1 ] ||
    echo >> /etc/sysupgrade.conf
for P in /etc/byway/ /etc/init.d/byway /etc/rc.d/S21byway /etc/rc.d/K10byway \
         /usr/local/bin/byway /usr/local/bin/byway-uninstall          /usr/bin/byway /usr/bin/byway-uninstall; do
    grep -qxF "$P" /etc/sysupgrade.conf 2>/dev/null || echo "$P" >> /etc/sysupgrade.conf
done
# Панель -- тоже: без неё повторная установка считала, что от панели
# отказались, и не ставила её по умолчанию.
if [ "$PANEL" = 1 ]; then
    for P in $_PANEL_FILES; do
        grep -qxF "$P" /etc/sysupgrade.conf 2>/dev/null || echo "$P" >> /etc/sysupgrade.conf
    done
fi
say "файлы byway переживут обновление прошивки (/etc/sysupgrade.conf)"

# /usr/local/bin в PATH OpenWrt НЕ входит: /etc/profile задаёт его жёстко
# строкой /usr/sbin:/usr/bin:/sbin:/bin. Без этого последнее, что видит
# человек после установки, -- три команды, ни одна из которых не запустится.
# Симлинк надёжнее правки профиля: он работает и в `ssh router 'byway ...'`,
# где профиль не читается вовсе.
# Ссылка и для удаления: /usr/local/bin в PATH у OpenWrt НЕ входит, и файл,
# положенный туда, по имени не зовётся -- ровно это и вышло на первом же
# прогоне после того, как удаление стали класть на роутер.
[ -e /usr/bin/byway-uninstall ] || [ ! -x /usr/local/bin/byway-uninstall ] ||
    ln -s /usr/local/bin/byway-uninstall /usr/bin/byway-uninstall 2>/dev/null || true
if [ -L /usr/bin/byway ]; then
    # Симлинк: свой (на /usr/local/bin/byway) не трогаем, даже висячий —
    # после установки цель появится. Чужой не перебиваем, но и не молчим:
    # прежде висячий чужой симлинк глушил установку ссылки без единого
    # слова, и `byway` по имени не работал (аудит 0.4.3).
    _lt=$(readlink /usr/bin/byway 2>/dev/null)
    [ "$_lt" = "/usr/local/bin/byway" ] ||
        warnf "/usr/bin/byway — чужой симлинк на %s: по имени byway зовётся он, установленный — /usr/local/bin/byway" "$_lt"
elif [ ! -e /usr/bin/byway ]; then
    ln -s /usr/local/bin/byway /usr/bin/byway 2>/dev/null &&
        say "byway доступен по имени из любой оболочки"
elif [ -f /usr/bin/byway ]; then
    # Обычный файл вместо ссылки (копия руками): по имени звалась старая
    # версия, хотя установлена новая. Свою копию -- ссылкой, чужое не трогаем.
    if head -n 5 /usr/bin/byway 2>/dev/null | grep -q '^# byway'; then
        ln -s /usr/local/bin/byway /usr/bin/byway.new 2>/dev/null && mv -f /usr/bin/byway.new /usr/bin/byway &&
            say "старая копия /usr/bin/byway заменена ссылкой на установленный byway"
    else
        warn "/usr/bin/byway — чужой файл: по имени byway зовётся он, установленный — /usr/local/bin/byway"
    fi
fi

# Сбор состояния: пишет только при изменении, поэтому во флеш почти ничего
# не уходит, а перезапуск службы остаётся записанным.
if ! crontab -l 2>/dev/null | grep -q "byway watch"; then
# `|| true` здесь ОБЯЗАТЕЛЕН, и вот почему: под set -e подоболочка
# умирает на первой же неудачной команде, а `crontab -l` на роутере без
# crontab возвращает единицу. Без него echo не выполнялся вовсе, в
# `crontab -` уходила пустота -- и задача не заводилась НИКОГДА, при том
# что установщик докладывал об успехе. Поймано стендом на чистой машине.
    (crontab -l 2>/dev/null || true; echo "*/5 * * * * /usr/local/bin/byway watch >/dev/null 2>&1") | crontab -
    NEED_CRON=1
fi
# Учёт использования собирался НИКЕМ: задачи для stat не было ни здесь, ни в
# службе, при том что панель показывает экран «чем пользуются» и галочку для
# него. Возможность была мертва целиком.
#
# Раз в час, а не раз в двадцать минут: каждый прогон с новыми соединениями
# переписывает итог во флеше, а флеша здесь 43.7 МБ ubi. Минута смещена от
# нуля, чтобы не сойтись с чужими часовыми задачами.
if ! crontab -l 2>/dev/null | grep -q "byway stat"; then
    (crontab -l 2>/dev/null || true; echo "7 * * * * /usr/local/bin/byway stat >/dev/null 2>&1") | crontab -
    NEED_CRON=1
fi
# Раз в минуту -- только «движок упал/вернулся»: окно без DNS 1–2 минуты
# вместо 5–10 у сторожа (byway pulse).
if ! crontab -l 2>/dev/null | grep -q "byway pulse"; then
    (crontab -l 2>/dev/null || true; echo "* * * * * /usr/local/bin/byway pulse >/dev/null 2>&1") | crontab -
    NEED_CRON=1
fi
if [ "${NEED_CRON:-0}" = "1" ]; then
    /etc/init.d/cron restart >/dev/null 2>&1 || true
    # Отчитываемся по ФАКТУ, а не по намерению. Прежняя строка сообщала об
    # обеих задачах безусловно -- и сообщала бы даже тогда, когда в crontab
    # не легло ничего. Ровно так пропажа `byway watch` и пряталась.
    _cw=0; _cs=0
    crontab -l 2>/dev/null | grep -q "byway watch" && _cw=1
    crontab -l 2>/dev/null | grep -q "byway stat"  && _cs=1
    if [ "$_cw$_cs" = "11" ]; then
        say "задачи в cron: проверка состояния, обновлений и списков; учёт использования"
    else
        warn "в cron добавлено НЕ ВСЁ — проверить: crontab -l"
        [ "$_cw" = 1 ] || warn "  нет задачи byway watch: не будет ни проверки версии, ни обновления списков"
        [ "$_cs" = 1 ] || warn "  нет задачи byway stat: учёт использования собираться не будет"
    fi
    crontab -l 2>/dev/null | grep -q "byway pulse" ||
        warn "  нет задачи byway pulse: при отказе движка дом дольше останется без DNS"
fi

# Правило для зон с политикой input REJECT -- гостевой и подобных. tproxy не
# переписывает адрес назначения, пакет приходит в input с исходным 198.18.x.x
# и упирается в политику зоны. Без этого правила выбор гостевой сети в
# настройках просто не работает, а uninstall его при этом удаляет как своё.
# Блоком в конец файла, а не uci commit: тот переписывает /etc/config/firewall
# целиком, и комментарии человека пропадали (Ф9, п3-41). Через файл рядом:
# дописывание при нехватке места обрезало бы настройки firewall.
if [ -z "$(uci -q get firewall.bywaytproxy 2>/dev/null)" ]; then
    # И значение, и маска -- из настройки. Прежде маска стояла литералом,
    # и при своей метке правило выходило вида 0x200000/0x100000: маска не от
    # той метки, совпадение случайное.
    _fwm=$(uci -q get byway.main.mark || echo 0x100000)
    if { cat /etc/config/firewall; [ "$(tail -c 1 /etc/config/firewall | wc -l)" = 1 ] || echo
         printf "\nconfig rule 'bywaytproxy'\n\toption name 'byway-tproxy'\n\toption src '*'\n\toption proto 'all'\n\toption mark '%s'\n\toption target 'ACCEPT'\n" "$_fwm/$_fwm"
       } > /etc/config/firewall.bw-new && [ -s /etc/config/firewall.bw-new ] &&
       mv /etc/config/firewall.bw-new /etc/config/firewall; then
        /etc/init.d/firewall reload >/dev/null 2>&1 || true
        say "правило firewall для гостевых сетей создано"
    else
        rm -f /etc/config/firewall.bw-new
        warn "правило firewall для гостевых сетей не записано (место на флеше?)"
    fi
fi

echo
say "── Готово ──"
[ "${NOENG:-0}" = 1 ] && warn "движок не найден: byway установлен, но служба не поднимется"
/usr/local/bin/byway version
echo

# Обновление и первая установка кончаются по-разному. При обновлении на диске
# уже новая программа, а движок работает по конфигу, собранному прежней:
# перезапуск обязателен, иначе правки не действуют до следующей перезагрузки,
# и человек считает, что обновление ничего не изменило.
# Обновлением считаем только тот случай, когда byway стоял И настроен. Иначе
# памятку «Дальше» получал бы и человек, у которого повторный запуск -- это
# первая удачная установка после неудачной: программа лежала, ключа не было,
# и три шага ему нужнее всего.
# Настроен -- любым из способов: ключ, список ключей, свой конфиг. Прежде
# смотрели только node_url, и автовыбор после обновления жил на старой сборке.
# `|| true` у каждой: uci отвечает 1 на пустую опцию, а под set -e голое
# присваивание обрывало установку и откатывало обновление.
_cfgd=$(uci -q get byway_key.main.node_url 2>/dev/null || true)$(uci -q get byway_key.main.node_urls 2>/dev/null || true)$(uci -q get byway_key.main.outbound_json 2>/dev/null || true)
# Выключенная служба -- всё равно в procd: start при enabled 0 движок не
# поднимает, но регистрирует службу с триггером настроек. Без этого галочка
# «Включить» в панели после установки ничего не запускала до перезагрузки
# (Ф9, п3-64).
if [ "$(uci -q get byway.main.enabled 2>/dev/null || true)" != 1 ]; then
    /etc/init.d/byway start >/dev/null 2>&1 || true
fi
# Направление версии: «Обновлено» печаталось и при откате архивом, и при
# переустановке той же версии (аудит 0.4.3). Точку отката делает блок выше.
_VREL=0
[ -n "$OLD_NUM" ] &&
    _VREL=$(awk -v a="$OLD_NUM" -v b="$VER" 'BEGIN {
        n=split(a,x,"."); m=split(b,y,".");
        for (i=1; i<=3; i++) { if ((x[i]+0) < (y[i]+0)) { print 1; exit } if ((x[i]+0) > (y[i]+0)) { print -1; exit } }
        print 0 }')
if [ "$WAS_INSTALLED" = 1 ] && [ -n "$_cfgd" ]; then
    # Конфиг движка собран ПРЕЖНЕЙ версией программы. Один перезапуск поднял
    # бы движок на нём же: новая программа на диске, работает старая сборка,
    # и человек считает, что обновление ничего не изменило.
    /usr/local/bin/byway gen || warn "конфиг не пересобрался — движок остаётся на прежнем"
    # Журнал обращений 0.2.4 лежал в /tmp: теперь он в /var/run/byway. Файл,
    # принадлежащий root, не давал движку от byway открыть свой журнал по
    # конфигу прежней версии (падал по кругу), а после перехода на новый
    # оставался бесхозным в памяти.
    rm -f /tmp/byway-access.log /tmp/byway-access.log.n 2>/dev/null || true
    if [ "$(uci -q get byway.main.enabled)" = "1" ]; then
        # Предупреждаем ДО, а не отчитываемся после: на единственном шлюзе
        # дома перезапуск -- это несколько секунд без туннеля у всех.
        warn "перезапуск службы — туннель прервётся на несколько секунд"
        # Вывод НЕ в /dev/null: если служба не встала, единственное объяснение
        # почему -- как раз в нём.
        # Судим ДЕЛОМ. Код возврата у restart ненулевым быть не может:
        # rc.common при USE_PROCD=1 берёт его у service_started, а та
        # возвращает 0 на всех ветках. Ветка else не выполнялась никогда.
        /etc/init.d/byway restart || true
        # Процесс самого движка, а не любой с config.json в строке: под ujail
        # такая строка есть и у обёртки, которая живёт, пока движок падает
        # и поднимается заново. Номер должен продержаться 10 секунд.
        xray_pid_now() {
            for _xp in $(pgrep -f '/etc/byway/config.json' 2>/dev/null); do
                case "$(readlink "/proc/$_xp/exe" 2>/dev/null)" in
                  */xray*) echo "$_xp"; return 0 ;;
                esac
            done
            return 1
        }
        _rok=0; _xp1=""
        for _rw in 1 2 3 4 5 6 7 8 9 10 11 12; do
            _xp1=$(xray_pid_now || true)
            [ -n "$_xp1" ] && break
            sleep 1
        done
        if [ -n "$_xp1" ]; then
            sleep 10
            [ "$(xray_pid_now || true)" = "$_xp1" ] && _rok=1
        fi
        if [ "$_rok" = 1 ]; then
            say "служба перезапущена на новой версии"
        else
            warn "движок не поднялся или перезапускается по кругу — смотреть: logread -e byway"
            warn "  вернуть прежнюю версию: byway update --rollback"
            warn "  движок от root вместо пользователя byway: byway set xray_root on"
        fi
    fi
    if [ "$_VREL" = -1 ]; then
        sayf "Откат: %s → %s. Вернуться обратно: byway update --rollback" "$OLD_NUM" "$VER"
    elif [ "$_VREL" = 0 ]; then
        sayf "переустановлено: версия %s та же" "$VER"
    elif [ "$PANEL" = 1 ]; then
        say "Обновлено. Если открыта панель — обновить страницу (F5); осталась прежняя — Ctrl+F5."
    else
        say "Обновлено."
    fi
elif [ -n "$_cfgd" ]; then
    # Повторная установка поверх оставленных настроек: ключ на месте, три шага
    # первой установки здесь ни к чему (Ф9, п3-48).
    say "настройки и ключ остались от прежней установки"
    if [ "$(uci -q get byway.main.enabled 2>/dev/null || true)" = 1 ]; then
        /etc/init.d/byway restart >/dev/null 2>&1 || true
        say "служба запущена — проверить: byway"
    else
        say "включить: byway on — проверить: byway"
    fi
elif [ "$LANG_EN" = 1 ]; then
# Метка в кавычках -- ОБЯЗАТЕЛЬНО. Без них оболочка разбирает тело как
# обычную строку: обратные кавычки внутри становятся подстановкой команды,
# и `byway presets` в тексте памятки не показывался, а ВЫПОЛНЯЛСЯ -- вывод
# вклинивался в середину фразы, а установщик лез в сеть за списками, хотя
# сам же тремя строками выше объясняет, что качать их можно только после
# поднятого туннеля. Поймано на стенде, воспроизводилось каждый раз.
# Переменных внутри нет, так что кавычки ничего не ломают.
_H() { printf '\033[1;36m%s\033[0m\n' "$1"; }
_C() { printf '       \033[0;33m%s\033[0m\n' "$1"; }

printf '\n\033[1;32m%s\033[0m\n' "Next:"
if [ "${PANEL:-0}" = 1 ]; then
    _H "  1  The VPN key — web UI, Services → Byway → Overview, or by command:"
else
    _H "  1  The VPN key — by command (the web UI was not installed):"
fi
_C "byway key 'vless://…'"
_H "  2  Turn it on — after that it starts automatically at boot:"
_C "byway on"
_H "  3  Lists — AFTER the tunnel is up:"
_C "byway list ready on byway"
printf '     %s\n' "ready-made lists are fetched THROUGH the tunnel"
printf '\n  %s   %s\n' "Check the environment: byway doctor" "State: byway"
else
# Метка в кавычках -- ОБЯЗАТЕЛЬНО. Без них оболочка разбирает тело как
# обычную строку: обратные кавычки внутри становятся подстановкой команды,
# и `byway presets` в тексте памятки не показывался, а ВЫПОЛНЯЛСЯ -- вывод
# вклинивался в середину фразы, а установщик лез в сеть за списками, хотя
# сам же тремя строками выше объясняет, что качать их можно только после
# поднятого туннеля. Поймано на стенде, воспроизводилось каждый раз.
# Переменных внутри нет, так что кавычки ничего не ломают.
# Печатаем printf-строками, а НЕ heredoc. Метка без кавычек разбирала бы тело
# как обычную строку -- обратные кавычки внутри стали бы подстановкой команды,
# и `byway presets` в тексте не показывался, а ВЫПОЛНЯЛСЯ. С кавычками тело
# не подставляет ничего, но тогда в него не вписать и цвет. printf снимает
# обе беды разом: подстановки нет, а escape-последовательности он понимает.
#
# Пустых строк между шагами нет намеренно: с ними памятка расплывалась на
# полтора экрана и читалась как текст, а не как список действий.
_H() { printf '\033[1;36m%s\033[0m\n' "$1"; }        # заголовок шага
_C() { printf '       \033[0;33m%s\033[0m\n' "$1"; } # команда

printf '\n\033[1;32m%s\033[0m\n' "Дальше:"
if [ "${PANEL:-0}" = 1 ]; then
    _H "  1  Ключ VPN — в панели «Сервисы → Byway → Основное», либо командой:"
else
    _H "  1  Ключ VPN — командой (панель не ставилась):"
fi
_C "byway key 'vless://…'"
_H "  2  Включить — дальше служба стартует при загрузке роутера:"
_C "byway on"
_H "  3  Списки — ПОСЛЕ того, как туннель поднялся:"
_C "byway list ready on byway"
printf '     %s\n' "готовые списки качаются через туннель"
printf '\n  %s   %s\n' "Проверить окружение: byway doctor" "Состояние: byway"
fi
}
