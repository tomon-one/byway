// Перехват (бывшие plumb/*.sh): таблица nft, маршрут и ip rule, dnsmasq на
// DNS-вход Xray, запрет «не пускать мимо VPN». Замок и снятие по сигналу --
// у shell (plumb/plumb.sh): ucode сигналов не ловит.
//
// Внешние программы (nft, ip, uci, dnsmasq) -- командами: правка UCI dhcp и
// firewall -- через uci, не курсором (курсор 22.03 с save() по имени пакета
// молча не пишет, см. uc/transfer.uc). UCI dhcp byway с 0.4.0 не меняет:
// ветки с PL_DHCP0 -- уборка наследия 0.3.0 (снимок dnssave, свой адрес в
// server); firewall -- свой блок текстом (pl_fw_set) и reload.

const PL_RT = ST_RT;
// Отметка «маршрут завёл byway», в памяти: маршрут перезагрузку не переживает.
const PL_RT_MINE = '/var/run/byway-route-mine';
const PL_RT_MINE6 = '/var/run/byway-route-mine6';
// Метка, с которой заведено правило ip rule: после смены mark правило со
// старой меткой оставалось навсегда (Ф9, п1-2). /var/run -- каталог root.
const PL_MARK_SET = '/var/run/byway-mark';
const PL_BLOCK = '/var/run/byway-blocked';
const PL_DOWN = '/var/run/byway-plumb-down';
const PL_DHCP0 = 'dhcp.@dnsmasq[0]';
// NXDOMAIN на use-application-dns.net выключает DoH у Firefox (иначе он идёт
// мимо byway); `server=/имя/` без адреса даёт NXDOMAIN.
const PL_CANARY = '/use-application-dns.net/';
// Набор правил -- файлом в /var/run (root 755), не в общем /tmp: проверка и
// укладка читают один и тот же файл, занять имя чужой не может.
const PL_NFT = '/var/run/byway.nft';
const PL_BNFT = '/var/run/byway-block.nft';

// ── общее ─────────────────────────────────────────────────────────────────
// Адрес DNS-входа с умолчанием: поле в панели можно очистить.
function pl_dns_addr() { return g_dns_listen(false); }

// Сообщение программы для строки предупреждения: две первые строки через
// пробел (как `head -2 | tr '\n' ' '`).
function pl_head2(s) {
	let l = pl_lines(s);
	return length(l) > 1 ? l[0] + ' ' + l[1] + ' ' : (l[0] ?? '');
}

function pl_uci_get(p) { return rtrim(run([ 'uci', '-q', 'get', p ]).out, '\n'); }
function pl_quiet(argv) { return run(argv).code; }
// Перезапуск dnsmasq -- без HUP и INT: оборванный между stop и start (закрыли
// ssh, Ctrl+C) он оставлял dnsmasq лежать, а с ним DNS и DHCP всего дома
// (2026-10-18). Игнор сигнала наследуется через exec; вывод -- в никуда: труба
// к умершему родителю убила бы перезапуск через SIGPIPE.
function pl_dns_restart() { run([ 'sh', '-c', 'trap "" HUP INT PIPE; exec /etc/init.d/dnsmasq restart >/dev/null 2>&1' ]); }

// dnsmasq при старте пишет свой конфиг в /tmp: без места он не встаёт, и дом
// остаётся без DNS вовсе. При нехватке dnsmasq не перезапускаем и его файлы
// не трогаем -- работающий отвечает по-прежнему, сторож повторит позже
// (Ф9, прогон 5; решение Tomon 2026-10-24). Не узнали места -- не мешаем.
const PL_TMP_MIN = 256;
function pl_tmp_short(what) {
	let df = split(split(run([ 'df', '-k', '/tmp' ]).out, '\n')[1] ?? '', /[ \t]+/);
	let free = df[3] ?? '';
	if (free === '' || ltrim(free, '0123456789') !== '' || int(free) >= PL_TMP_MIN) return false;
	warnf('в /tmp свободно %s КБ — dnsmasq не перезапущен: без места он не встаёт, и дом остался бы без DNS. %s Освободить место: df -h /tmp', free, what);
	return true;
}

// ── маршрут ───────────────────────────────────────────────────────────────
// Отказ команды -- её сообщение вслух и ложь (прежде так обрывал set -e).
function pl_try(argv) {
	let r = run(argv, true);
	if (r.code != 0 && r.out !== '') print(r.out);
	return r.code == 0;
}

// ip rule: помеченное -- в локальную таблицу, иначе tproxy-сокет пакета не
// увидит. Ложь -- маршрут не заведён.
// Снять правила ip rule (v4 и v6) с этой меткой.
function pl_rules_del(m) {
	let re = pl_rule_re(m);
	while (pl_has_rule([], re))
		if (pl_quiet([ 'ip', 'rule', 'del', 'fwmark', m + '/' + m, 'lookup', PL_RT ]) != 0) break;
	// Без проверки ipv6: настройку могли выключить после подъёма.
	while (pl_has_rule([ '-6' ], re))
		if (pl_quiet([ 'ip', '-6', 'rule', 'del', 'fwmark', m + '/' + m, 'lookup', PL_RT ]) != 0) break;
}

function pl_route_up() {
	let rt = pl_lines(run([ 'ip', 'route', 'show', 'table', PL_RT ]).out);
	// Чужие маршруты не трогаем, но говорим: наложение непредсказуемо.
	if (length(filter(rt, (l) => substr(l, 0, 20) != 'local default dev lo')))
		warnf('в таблице маршрутизации %s есть чужие маршруты -- byway их не трогает', PL_RT);
	let m = pl_mark(false), re = pl_rule_re(m), old = trim(fs.readfile(PL_MARK_SET) ?? '');
	if (old !== '' && old != m) pl_rules_del(old);
	if (!pl_has_rule([], re) && !pl_try([ 'ip', 'rule', 'add', 'fwmark', m + '/' + m, 'lookup', PL_RT ])) return false;
	fs.writefile(PL_MARK_SET, m + '\n');
	// Отметка «маршрут наш»: формой от чужого не отличить.
	if (!length(filter(rt, (l) => substr(l, 0, 13) == 'local default'))) {
		if (!pl_try([ 'ip', 'route', 'add', 'local', 'default', 'dev', 'lo', 'table', PL_RT ])) return false;
		fs.writefile(PL_RT_MINE, '');
	}
	if (pl_v6on()) {
		if (!pl_has_rule([ '-6' ], re) && !pl_try([ 'ip', '-6', 'rule', 'add', 'fwmark', m + '/' + m, 'lookup', PL_RT ]))
			return false;
		if (!pl_has_route6()) {
			if (!pl_try([ 'ip', '-6', 'route', 'add', 'local', '::/0', 'dev', 'lo', 'table', PL_RT ])) return false;
			fs.writefile(PL_RT_MINE6, '');
		}
	}
	return true;
}

function pl_route_down() {
	let m = pl_mark(false), old = trim(fs.readfile(PL_MARK_SET) ?? '');
	pl_rules_del(m);
	if (old !== '' && old != m) pl_rules_del(old);
	fs.unlink(PL_MARK_SET);
	// Убирается только свой маршрут (по отметке, не по форме): таблицу мог
	// занять другой tproxy, и flush сломал бы соседа.
	if (fs.stat(PL_RT_MINE)) {
		pl_quiet([ 'ip', 'route', 'del', 'local', 'default', 'dev', 'lo', 'table', PL_RT ]);
		fs.unlink(PL_RT_MINE);
	} else if (length(filter(pl_lines(run([ 'ip', 'route', 'show', 'table', PL_RT ]).out),
	                         (l) => substr(l, 0, 20) != 'local default dev lo'))) {
		// Осиротевший `local default dev lo` без отметки безобиден (у установок
		// до 0.1.4 отметки нет): говорим, только когда в таблице есть чужое.
		warnf('маршрут в таблице %s оставлен: его завёл не byway', PL_RT);
	}
	if (fs.stat(PL_RT_MINE6)) {
		pl_quiet([ 'ip', '-6', 'route', 'del', 'local', '::/0', 'dev', 'lo', 'table', PL_RT ]);
		fs.unlink(PL_RT_MINE6);
	}
}

// ── dnsmasq ───────────────────────────────────────────────────────────────
// Резолвер уводится на DNS-вход Xray файлом в каталоге добавок (uc/dnsmasq.uc):
// server на вход, no-resolv (без него dnsmasq шлёт запрос и провайдеру, и
// часть доменов получает настоящий адрес) и канарейка. Файл в памяти и уходит
// с перезагрузкой; UCI dnsmasq не трогается.
function pl_servers() { return pl_words(pl_uci_get(PL_DHCP0 + '.server')); }

// HUP чистит кэш и перечитывает hosts, не роняя сокеты; файлы каталога
// добавок dnsmasq читает только при старте. Сброс после рестарта движка
// обязателен: таблица fakedns живёт в памяти Xray.
function pl_dns_flush() { pl_quiet([ 'killall', '-HUP', 'dnsmasq' ]); }

// Прочитал ли файл работающий dnsmasq: запущен не раньше правки файла.
function pl_dns_loaded(f) {
	let st = fs.stat(f), bt = match(fs.readfile('/proc/stat') ?? '', /\nbtime ([0-9]+)/);
	if (!st || !bt) return false;
	for (let p in pl_words(run([ 'pgrep', '-x', 'dnsmasq' ]).out)) {
		let s = fs.readfile('/proc/' + p + '/stat') ?? '', i = rpos(s, ') ');
		if (i < 0) continue;
		// btime и старт процесса -- целые секунды, сумма отстаёт от настоящего
		// старта до двух секунд: файл, записанный ДО перезапуска dnsmasq,
		// выглядел новее процесса, и второй подъём перезапускал dnsmasq вместо
		// сигнала -- секунды без DNS (стенд uci-cron-check, 22.03.7, 2026-10-24).
		if (int(bt[1]) + int(int(split(substr(s, i + 2), ' ')[19]) / 100) + 2 >= st.mtime) return true;
	}
	return false;
}

// Правка UCI прежних версий (до 0.4.0): дельта без commit и снимок
// /etc/byway/dns-saved, а после «Сохранить» в LuCI -- закреплённая. Снимается
// один раз; итог -- было ли что снимать (тогда нужен рестарт).
function pl_dnssave() { return getenv('BW_LISTS') + '/dns-saved'; }
function pl_save_read(k) {
	let t = fs.readfile(pl_dnssave());
	if (t == null) return '';
	let l = pl_lines(t);
	if (k == 'noresolv') return substr(l[0] ?? '', 0, 9) == 'noresolv=' ? substr(l[0], 9) : '';
	let p = k + '=', r = [];
	for (let x in l) if (substr(x, 0, length(p)) == p) push(r, substr(x, length(p)));
	return join('\n', r);
}
function pl_dns_legacy() {
	let sv = pl_dnssave(), ours = pl_save_read('listen');
	if (ours === '') ours = pl_dns_addr();
	if (!fs.stat(sv) && index(pl_servers(), ours) < 0) return false;
	// revert снимает некоммиченную дельту без записи во флеш.
	pl_quiet([ 'uci', '-q', 'revert', 'dhcp' ]);
	let cur = pl_servers();
	if (index(cur, ours) >= 0) {
		pl_quiet([ 'uci', '-q', 'delete', PL_DHCP0 + '.server' ]);
		let seen = [];
		for (let s in pl_words(pl_save_read('server'))) {
			if (index(seen, s) >= 0) continue;
			push(seen, s);
			pl_try([ 'uci', 'add_list', PL_DHCP0 + '.server=' + s ]);
		}
		// Доменные записи, появившиеся после снимка, возвращаем; без снимка --
		// всё, кроме своего адреса и канарейки.
		let snap = fs.stat(sv) != null;
		for (let s in cur) {
			if (s == PL_CANARY || s == ours || index(seen, s) >= 0 || (snap && substr(s, 0, 1) != '/')) continue;
			push(seen, s);
			pl_try([ 'uci', 'add_list', PL_DHCP0 + '.server=' + s ]);
		}
		// Без снимка noresolv снимается, только если резолвить стало нечем: он
		// мог стоять у человека и до byway, вместе с его апстримами.
		if (pl_save_read('noresolv') == '1') pl_try([ 'uci', 'set', PL_DHCP0 + '.noresolv=1' ]);
		else if (snap || !length(filter(seen, (x) => substr(x, 0, 1) != '/')))
			pl_quiet([ 'uci', '-q', 'delete', PL_DHCP0 + '.noresolv' ]);
		if (!uci_commit('dhcp')) warn('на флеше нет места: настройки dnsmasq не записаны, прежние на месте');
	}
	fs.unlink(sv);
	return true;
}

// defer -- рестарт сделает следующий шаг (block_off снимает файл запрета).
// Ложь -- некуда положить файл.
function pl_dns_up(defer) {
	let l = pl_dns_addr(), dirs = dm_dirs();
	if (!length(dirs)) {
		warn('не найден каталог добавок dnsmasq — DNS дома не переведён на byway, работают только подсети');
		return false;
	}
	let leg = pl_dns_legacy();
	let fo = dm_foreign(l);
	if (length(fo))
		warnf('у dnsmasq в настройках свои серверы (%s): часть запросов уйдёт мимо byway, и сайты из списка будут открываться через раз — убрать: Сеть → DHCP и DNS → Перенаправления', join(' ', fo));
	let t = 'server=' + l + '\nno-resolv\nserver=' + PL_CANARY + '\n';
	let same = true, loaded = true;
	for (let d in dirs) {
		let f = d + '/' + DM_DNS;
		if (fs.readfile(f) != t) { same = false; loaded = false; }
		else if (!pl_dns_loaded(f)) loaded = false;
	}
	if (same && !leg && loaded) {
		pl_dns_flush();
		return true;
	}
	if (pl_tmp_short(_t('DNS дома пока не переведён на byway.'))) return false;
	if (!same) {
		// Запись и переименование раньше не проверялись: недописанный файл
		// без no-resolv возвращал домен провайдеру, а отчёт был зелёным.
		// Файл нужен в КАЖДОМ экземпляре: иначе второй резолвит мимо.
		let ok = true;
		for (let d in dirs) {
			let f = d + '/' + DM_DNS;
			if (fs.readfile(f) == t) continue;
			if (fs.writefile(f + '.new', t) !== length(t)) {
				fs.unlink(f + '.new');
				warnf('файл резолвера не записан (%s) — dnsmasq оставлен как был', d);
				ok = false;
				continue;
			}
			if (!fs.rename(f + '.new', f)) {
				fs.unlink(f + '.new');
				warnf('файл резолвера не встал на место (%s) — dnsmasq оставлен как был', d);
				ok = false;
			}
		}
		if (!ok) return false;
	}
	if (!defer) pl_dns_restart();
	return true;
}

// Порога места здесь нет (узкий аудит, н1-18): снятие файла места не просит,
// а dnsmasq, оставленный на мёртвом движке, -- дом без DNS.
function pl_dns_down() {
	let leg = pl_dns_legacy(), had = false;
	for (let d in dm_dirs()) {
		let f = d + '/' + DM_DNS;
		if (fs.stat(f)) { fs.unlink(f); had = true; }
	}
	// Файла не было -- резолвер не наш: рестарт (9 с без DNS) -- чистая
	// потеря, кэш сбрасываем всё равно.
	if (had || leg) pl_dns_restart();
	else pl_dns_flush();
}

// ── запрет «не пускать мимо VPN» ──────────────────────────────────────────
// Закрытая модель (on_failure): без туннеля нет и доступа к списку. Домены --
// через dnsmasq (address=/домен/ в его каталоге добавок): без движка резолвер
// отдаёт настоящие адреса, по адресу домен не узнать. Подсети -- правилами nft.

// Набор -- в файл и в ядро; итог -- сообщение ядра (пусто -- принято).
function pl_nft_load(file, text) {
	fs.unlink(file);
	let f = fs.open(file, 'w', 0600);
	if (!f) return _f('не записан %s', file);
	f.write(text);
	f.close();
	let r = run([ 'nft', '-f', file ], true);
	fs.unlink(file);
	return r.code == 0 ? r.out : (r.out !== '' ? r.out : 'отказ без сообщения');
}

// Стоит ли запрет в ядре и в dnsmasq -- по списку частей, записанному при
// укладке. Списка нет (запрет от прежней версии) -- верим файлу.
function pl_block_intact() {
	let p = fs.readfile(PL_BLOCK + '.parts');
	if (p == null) return true;
	for (let w in pl_words(p)) {
		if (w == 'table' && !pl_has_table(PL_BTABLE)) return false;
		if (w == 'conf') {
			// Файл -- в каждом экземпляре dnsmasq, не только в первом.
			for (let d in dm_dirs())
				if (!fs.stat(d + '/' + DM_BLOCK)) return false;
		}
	}
	return true;
}

function pl_block_off() {
	let any = false;
	for (let d in dm_dirs())
		if (fs.stat(d + '/' + DM_BLOCK)) any = true;
	if (any) {
		// Запрет -- целиком до освобождения места: снятый наполовину
		// (подсети открыты, имена закрыты) хуже стоящего.
		if (pl_tmp_short(_t('Запрет «не пускать мимо VPN» остаётся, пока место не освободится.'))) return;
		for (let d in dm_dirs()) fs.unlink(d + '/' + DM_BLOCK);
		pl_dns_restart();
	}
	pl_quiet([ 'nft', 'delete', 'table', 'inet', PL_BTABLE ]);
	for (let f in [ PL_BLOCK, PL_BLOCK + '.sig', PL_BLOCK + '.parts' ]) fs.unlink(f);
}

// Домены списка -- файлом для dnsmasq (address=/имя/ без адреса: NXDOMAIN на
// любой тип; с 0.0.0.0 закрывалась лишь A). Формы Xray (`full:`, `domain:`)
// -- снятыми: файл прошёл бы `--test`, но закрывал несуществующий домен.
// Итог -- закрыто и всего записей; не записан -- null.
function pl_block_conf(src, file) {
	let n = 0, i = fs.open(src, 'r'), o = fs.open(file, 'w'), l, wrote = 0;
	if (!o) { if (i) i.close(); return null; }
	if (i) {
		while ((l = i.read('line')) != null && l !== '') {
			l = lj_plain(l);
			if (l != null) {
				let s = 'address=/' + l + '/\n';
				wrote += o.write(s) ?? 0;
				n++;
			}
		}
		i.close();
	}
	o.close();
	// Запись буферизована и отвечает длиной даже при полном /tmp: итог
	// сверяем по размеру файла, иначе часть доменов молча оставалась
	// открытой, а отчёт называл число попыток (аудит 0.4.3).
	if ((fs.stat(file)?.size ?? -1) != wrote) return null;
	return { n: n, all: lj_count(src) };
}

// Итог -- число закрытых доменов; -1 -- не закрыты: в /tmp нет места.
function pl_block_dns() {
	let dirs = dm_dirs();
	if (!length(dirs)) {
		warn('«не пускать мимо VPN»: не найден каталог конфигов dnsmasq — домены закрыть нечем');
		return 0;
	}
	// Файл запрета -- в КАЖДОМ экземпляре: второй резолвит мимо первого
	// (аудит 0.4.3).
	let n = 0, all = 0, seen = false, changed = false, bad = false, short = false;
	for (let d in dirs) {
		let bf = d + '/' + DM_BLOCK, c = pl_block_conf(pl_doms(), bf + '.new');
		if (c == null) {
			fs.unlink(bf + '.new');
			warnf('«не пускать мимо VPN»: файл доменов не записался (%s) — домены остались ОТКРЫТЫМИ', d);
			bad = true;
			continue;
		}
		if (!seen) { n = c.n; all = c.all; seen = true; }
		// Синтаксис -- до подмены: битый файл не даст dnsmasq подняться.
		if (pl_quiet([ 'cmp', '-s', bf + '.new', bf ]) == 0) {
			fs.unlink(bf + '.new');
		} else if (pl_tmp_short(_t('Домены списка не закрыты по имени.'))) {
			// Файл мог лечь не целиком: место кончилось при записи.
			short = true;
			fs.unlink(bf + '.new');
		} else if (pl_quiet([ 'dnsmasq', '--test', '-C', bf + '.new' ]) == 0) {
			fs.rename(bf + '.new', bf);
			changed = true;
		} else {
			fs.unlink(bf + '.new');
			warnf('«не пускать мимо VPN»: dnsmasq не принял список (%s) — домены остались ОТКРЫТЫМИ', d);
			bad = true;
		}
	}
	if (changed) pl_dns_restart();
	// keyword: и regexp: именем закрыть нельзя (dnsmasq сопоставляет
	// суффиксом) -- говорим вслух.
	if (all > n)
		warnf('«не пускать мимо VPN»: %s записей списка нельзя закрыть по имени (keyword:, regexp: и подобные) — они останутся ОТКРЫТЫМИ', all - n);
	if (short) return -1;
	if (bad) return 0;
	return n;
}

function pl_block_on() {
	// Открытая модель: запрет, оставшийся от закрытой, снимается здесь (Д-2,
	// 2026-10-04).
	if (u('on_failure') == 'open') {
		if (fs.stat(PL_BLOCK)) pl_block_off();
		return;
	}
	let ifs = pl_ifs(false), ifl = pl_iflist(ifs), all = u('list_mode') == 'all', v6 = pl_v6on();
	let devices = all ? '' : join(', ', lj_devices(false).vpn);
	let doms = pl_doms(), subs = pl_subs();
	// Стоящий запрет пересобирается на месте, если сменились режим, сети, IPv6
	// или списки. И стоит ли он в ядре: чужой `nft flush ruleset` снимал
	// таблицу, а запрет по файлам в /tmp числился стоящим.
	let mode = u('list_mode');
	if (mode !== '') mode += '\n';
	let sig = trim(run([ 'sh', '-c', '{ printf "%s" "$1"; cat "$2" "$3"; } 2>/dev/null | md5sum | cut -c1-32',
	                     'sh', mode + ifs + '\n' + (v6 ? 'v6\n' : '') + devices + '\n', doms, subs ]).out);
	if (fs.stat(PL_BLOCK) && trim(fs.readfile(PL_BLOCK) ?? '') != 'none' &&
	    rtrim(fs.readfile(PL_BLOCK + '.sig') ?? '', '\n') == sig && pl_block_intact())
		return;
	fs.writefile(PL_BLOCK + '.sig', sig + '\n');

	if (all) {
		// Остаток режима списков (имена) здесь не нужен -- во всех экземплярах.
		let any = false;
		for (let d in dm_dirs()) if (fs.stat(d + '/' + DM_BLOCK)) any = true;
		if (any && !pl_tmp_short(_t('Прежний запрет по именам остаётся, пока место не освободится.'))) {
			for (let d in dm_dirs()) fs.unlink(d + '/' + DM_BLOCK);
			pl_dns_restart();
		}
		let e = pl_nft_load(PL_BNFT, pl_block_all(ifl));
		if (e !== '') warnf('«не пускать мимо VPN»: ядро не приняло правило — %s', pl_head2(e));
		if (pl_has_table(PL_BTABLE)) {
			fs.writefile(PL_BLOCK, 'all\n');
			fs.writefile(PL_BLOCK + '.parts', 'table\n');
			// Не «весь трафик»: цепочка отсекает сети вне byway.main.interface.
			warn('туннеля нет, и трафик перечисленных сетей мимо VPN закрыт: так велит настройка «не пускать мимо VPN». Сети вне byway.main.interface запрет не закрывает');
		} else {
			// Молчать нельзя: человек включил запрет и вправе знать, что его нет.
			fs.writefile(PL_BLOCK, 'none\n');
			fs.unlink(PL_BLOCK + '.parts');
			// И подпись -- прочь: иначе следующий вызов считал запрет
			// целым по совпадению .sig и не повторял (аудит 0.4.3).
			fs.unlink(PL_BLOCK + '.sig');
			warn('«не пускать мимо VPN»: ядро не приняло правило запрета — трафик идёт НАПРЯМУЮ');
		}
		return;
	}
	let ndom = pl_block_dns(), nnet = false, short = ndom < 0;
	// Не закрыли из-за места -- без отметки «сделано»: следующий вызов
	// (сторож, plumb off --keep-block) повторит.
	if (short) { ndom = 0; fs.unlink(PL_BLOCK + '.sig'); }
	let el = pl_elements(subs);
	pl_bad(el.bad4);
	if (v6) pl_bad(el.bad6);
	let text = pl_block_lists(ifl, join(', ', el.v4), v6 ? join(', ', el.v6) : '', devices);
	if (text != null) {
		let e = pl_nft_load(PL_BNFT, text);
		if (e !== '') warnf('«не пускать мимо VPN»: подсети закрыть не вышло — %s', pl_head2(e));
		nnet = pl_has_table(PL_BTABLE);
	} else {
		pl_quiet([ 'nft', 'delete', 'table', 'inet', PL_BTABLE ]);
	}
	// Строка про закрытый доступ -- только когда есть что закрывать.
	if (ndom > 0 || nnet) {
		fs.writefile(PL_BLOCK, 'lists\n');
		fs.writefile(PL_BLOCK + '.parts', (ndom > 0 ? 'conf\n' : '') + (nnet ? 'table\n' : ''));
		warnf('туннеля нет, и доступ к списку закрыт: доменов %s, подсети %s', ndom, nnet ? _t('да') : _t('нет'));
	} else if (!short) {
		fs.writefile(PL_BLOCK, 'none\n');
		fs.unlink(PL_BLOCK + '.parts');
		// Подпись -- прочь: пустой запрет не должен считаться «целым»
		// до смены списков (аудит 0.4.3).
		fs.unlink(PL_BLOCK + '.sig');
		warn('«не пускать мимо VPN» включено, но закрывать нечего: списки пусты — трафик идёт НАПРЯМУЮ');
	}
}

// bw_uc nftblock [conf ФАЙЛ]: набор запрета, не применяя; conf -- файл
// доменов для dnsmasq и число закрытых (стенд nft-check.sh).
function cmd_nftblock(what, file) {
	WARN_ERR = fs.stderr;
	if (what == 'conf') { print(pl_block_conf(pl_doms(), file)?.n ?? 'null', '\n'); return; }
	let ifl = pl_iflist(pl_ifs(false));
	if (u('list_mode') == 'all') { print(pl_block_all(ifl)); return; }
	let el = pl_elements(pl_subs());
	print(pl_block_lists(ifl, join(', ', el.v4), pl_v6on() ? join(', ', el.v6) : '', join(', ', lj_devices(false).vpn)) ?? '');
}

// ── подъём ────────────────────────────────────────────────────────────────
// После обновления прошивки модулей tproxy нет (прошивка с сохранением
// настроек пакеты не переносит): ядро отвечает общим «не принято».
function pl_mod_hint() {
	let mods = fs.readfile('/proc/modules') ?? '';
	for (let m in [ 'nft_tproxy', 'nft_socket' ]) {
		if (substr(mods, 0, length(m) + 1) == m + ' ' || index(mods, '\n' + m + ' ') >= 0) continue;
		// Встроенный в ядро модуль в /proc/modules не виден (П4).
		if (fs.stat('/sys/module/' + m)?.type == 'directory') continue;
		if (pl_quiet([ 'modprobe', m ]) == 0) continue;
		warnf('нет модуля ядра %s — поставить: %s kmod-nft-tproxy kmod-nft-socket', m, getenv('BW_PKGFIX'));
		return;
	}
}

// Правило firewall byway-tproxy сверяется с меткой (нет -- заводится): после
// смены метки зона с input REJECT (гостевая) перестаёт пропускать помеченный
// трафик. Сверка -- до укладки своей таблицы: перезагрузка firewall (start
// делает flush только таблицы fw4), а его остановка (`firewall stop`) сносит
// все таблицы.
// Свой блок в /etc/config/firewall -- текстом, а не uci commit: тот
// переписывает файл целиком, и комментарии человека пропадали (Ф9, п3-41).
// Прежний блок вырезается, новый -- в конец; запись -- put_file.
function pl_fw_set(mm) {
	let f = '/etc/config/firewall', t = fs.readfile(f);
	if (t == null) return false;
	// Конец блока -- первая строка не option/list с начала строки: комментарии
	// человека после блока прежде пропадали вместе с ним (Ф9, п3-41, прогон 5).
	let out = [], skip = false;
	for (let l in split(t, '\n')) {
		if (match(l, /^config[ \t]/)) {
			skip = match(l, /^config[ \t]+rule[ \t]+'?bywaytproxy'?[ \t]*$/) != null;
			if (skip) while (length(out) && out[length(out) - 1] === '') pop(out);
		} else if (skip && l !== '' && !match(l, /^[ \t]/)) skip = false;
		if (!skip) push(out, l);
	}
	return put_file(f, rtrim(join('\n', out), '\n') + '\n\nconfig rule \'bywaytproxy\'\n\toption name \'byway-tproxy\'\n' +
		'\toption src \'*\'\n\toption proto \'all\'\n\toption mark \'' + mm + '\'\n\toption target \'ACCEPT\'\n');
}

function pl_fwrule() {
	let m = pl_mark(false), mm = m + '/' + m, r = pl_uci_get('firewall.bywaytproxy.mark');
	if (pl_uci_get('firewall.bywaytproxy') === '') {
		if (pl_fw_set(mm)) {
			pl_quiet([ '/etc/init.d/firewall', 'reload' ]);
			say('правила firewall для помеченного трафика не было — заведено заново');
		} else warn('на флеше нет места: правило firewall не записано, прежнее на месте');
		r = mm;
	}
	if (r !== '' && r != mm) {
		sayf('метка сменилась (%s -> %s) — правило firewall переписывается', r, mm);
		if (pl_fw_set(mm)) pl_quiet([ '/etc/init.d/firewall', 'reload' ]);
		else warn('на флеше нет места: правило firewall не записано, прежнее на месте');
	}
}

// Ждёт, пока Xray ответит на DNS-входе (до 15 с). Xray должен отвечать до
// любой правки: dns_up уводит весь резолв на его вход с noresolv. Проба --
// домен из склейки: FakeDNS отвечает локально, без WAN.
function pl_wait(l) {
	// Сборка всегда добавляет пробный домен в FakeDNS. Домены направлений
	// могут идти первыми в списке и отвечать настоящим адресом.
	let probe = getenv('BW_PROBE'), pool = st_pool(), gone = 0;
	for (let i = 0; i < 15; i++) {
		if (st_fake_of(probe, pool, l) !== '') return true;
		// Процесса движка нет пять проб подряд -- он падает при старте. Пять, а
		// не один: на холодной загрузке procd поднимает движок не сразу.
		if (st_xray_pid() === '') {
			if (++gone >= 5) {
				warn('движок не запущен — перехват не включён, ожидание прервано');
				return false;
			}
		} else {
			gone = 0;
		}
		system([ 'sleep', '1' ]);
	}
	return false;
}

// Отказ подъёма: резолвер -- провайдеру, запрет -- по настройке. На пути stop
// --keep-dns dnsmasq остаётся на нас, и без правил дом получал бы подставные
// адреса без перехвата. Запрет -- раньше резолвера, как в pl_off: иначе в
// окно между ними сайты списка открывались мимо VPN (узкий аудит, н1-24).
function pl_fail() {
	pl_block_on();
	pl_dns_down();
	return 1;
}

function pl_on() {
	pl_fwrule();
	// Метку «сняли намеренно» -- сразу: иначе неудачный подъём оставлял
	// сторожа запертым.
	fs.unlink(PL_DOWN);
	let l = pl_dns_addr();
	// Склейка не собралась (нет места в /tmp) -- отказ подъёма, а не выход
	// посередине мимо уборки (Ф9, п2-6, п2-19). dnsmasq не трогаем: при
	// полном /tmp он не пишет свой конфиг и после перезапуска не встаёт.
	if ((getenv('BW_SUBNETS') == null && mg_path('subnets', true) == null) ||
	    (getenv('BW_MERGED') == null && mg_path('domains', true) == null)) {
		warn('склейка списков не собралась: в /tmp нет места? Перехват не включён');
		return 1;
	}
	if (!pl_wait(l)) {
		// Закрыть до сообщения: между ними страница ушла бы мимо туннеля.
		pl_block_on();
		pl_dns_down();
		warnf('Xray-core не отвечает на %s:53 — перехват не включён, dnsmasq возвращён провайдеру', l);
		return 1;
	}
	// Сначала -c, и только потом снос старой таблицы: опечатка в подсетях не
	// должна оставить роутер без обвязки.
	let rules = pl_ruleset();
	fs.unlink(PL_NFT);
	let f = fs.open(PL_NFT, 'w', 0600);
	if (!f) { warnf('не записан %s', PL_NFT); return pl_fail(); }
	// Обрезанный нехваткой места в /tmp файл nft принимал как пустой набор,
	// и выходило «перехват включён» без таблицы (Ф9, п2-19).
	let w = f.write(rules);
	f.close();
	if (w !== length(rules)) { fs.unlink(PL_NFT); warnf('не записан %s', PL_NFT); return pl_fail(); }
	let c = run([ 'nft', '-c', '-f', PL_NFT ], true);
	if (c.code != 0) {
		print(c.out);
		warn('правила не приняты ядром, перехват не включён');
		pl_mod_hint();
		fs.unlink(PL_NFT);
		return pl_fail();
	}
	// Маршрут до правил: его отказ не должен оставлять таблицу nft (2026-09-03:
	// правила легли, маршрута нет, подсети ушли в tproxy в никуда). Прежде
	// отказ обрывал byway через set -e -- с резолвером на нас при живом
	// сторожевом вызове; теперь как остальные отказы.
	if (!pl_route_up()) {
		warn('маршрут для помеченного трафика не заведён — перехват не включён');
		pl_route_down();
		fs.unlink(PL_NFT);
		return pl_fail();
	}
	// Итог укладки читается: между проверкой и укладкой чужой процесс (fw4,
	// hotplug) мог изменить таблицы.
	let a = run([ 'nft', '-f', PL_NFT ], true);
	fs.unlink(PL_NFT);
	let e = a.code == 0 ? a.out : (a.out !== '' ? a.out : 'отказ без сообщения');
	if (e !== '') {
		warnf('правила не легли в ядро — %s', pl_head2(e));
		pl_mod_hint();
		// Маршрут снимаем: без правил он висел бы в таблице 100. Прежняя
		// таблица (nft -f -- одна транзакция) осталась бы метить пакеты, а
		// ехать им некуда -- сносим.
		pl_route_down();
		if (pl_has_table(PL_TABLE)) {
			let d = run([ 'nft', 'delete', 'table', 'inet', PL_TABLE ], true);
			if (d.out !== '') warnf('прежняя таблица не снялась — %s', rtrim(d.out, '\n'));
		}
		return pl_fail();
	}
	// Стоит запрет (файл в каталоге dnsmasq) -- его снимет block_off следующей
	// строкой вместе с рестартом dnsmasq: один рестарт вместо двух.
	let d = dm_confdir();
	let dok = pl_dns_up(d !== '' && fs.stat(d + '/' + DM_BLOCK) != null);
	pl_block_off();
	if (dok) sayf('перехват включён: таблица inet %s, правило fwmark, dnsmasq -> %s', PL_TABLE, l);
	else sayf('перехват включён без DNS: таблица inet %s, правило fwmark', PL_TABLE);
	return 0;
}

// Флаги -- во всей строке доводов: --service (метку «сняли руками» не
// ставить: следующий старт мог провалиться, и сторож остался бы заперт),
// --keep-dns (следом старт: dnsmasq вниз и обратно -- два окна по 9 с без
// DNS), --keep-block (при мёртвом движке запрет снимет ветка «движок
// вернулся»).
function pl_off(flags) {
	// Метка -- первым действием: dns_down рестартует dnsmasq (секунды), и
	// сторож в это окно поднимал обвязку поверх незаконченного снятия.
	if (index(flags, '--service') < 0) fs.writefile(PL_DOWN, '');
	pl_quiet([ 'nft', 'delete', 'table', 'inet', PL_TABLE ]);
	pl_route_down();
	let kd = index(flags, '--keep-dns') >= 0;
	// Запрет, который не встал раньше (не было места в /tmp), -- до возврата
	// резолвера провайдеру: иначе сайты списка открылись бы мимо VPN.
	// Стоящий pl_block_on не трогает.
	if (index(flags, '--keep-block') >= 0) pl_block_on();
	if (kd) pl_dns_flush();
	else pl_dns_down();
	// Запрет снимается вместе с обвязкой (иначе `plumb off` выглядел бы
	// поломкой интернета): после остановки службы запертый дом оставлять нельзя.
	if (index(flags, '--keep-block') < 0) pl_block_off();
	if (kd) say('перехват снят, резолвер оставлен на месте');
	else say('перехват снят, dnsmasq возвращён');
	return 0;
}

// bw_uc plumb on|off|close|unblock [флаги]. close -- закрыть, не поднимая
// обвязку (старт службы при on_failure=closed: иначе после перезагрузки запрет
// встаёт лишь после ожидания движка, а dnsmasq уже отдаёт настоящие адреса).
// unblock -- снять запрет (сторож: служба выключена).
function cmd_plumb(what, ...flags) {
	if (what == 'on') exit(pl_on());
	if (what == 'off') {
		// Неизвестный флаг -- отказ: «--keep-dsn» молча снимал и резолвер (Ф9, п3-23).
		for (let f in flags)
			if (index([ '--service', '--keep-dns', '--keep-block' ], f) < 0)
				dief('byway plumb off [--keep-dns] [--keep-block] — неизвестно: %s', f);
		exit(pl_off(flags));
	}
	if (what == 'close') { pl_block_on(); return; }
	if (what == 'unblock') { pl_block_off(); return; }
	// Служебные подкоманды -- все, что принимаются (Ф9, п3-27).
	die('byway plumb on|off|close|unblock');
}
