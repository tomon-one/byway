// Сторож из cron (бывший service/watch.sh): возврат ядра, починка перехвата,
// обновление списков и byway по расписанию, журнал состояния; pulse раз в
// минуту. Сборка (gen), обновление, замена ядра и перехват (у него замок) --
// отдельным вызовом byway (BW_SELF): у каждого свой замок и своя ловушка.

const WT_LAST = '/var/run/byway-watch.last';
// Сколько проверок подряд не нашлось движка; в tmpfs, после перезагрузки с 0.
const WT_NOPID = '/var/run/byway-nopid';
// Состояние прогона: pid, tab, rul, rt, dm, fk, healed.
let W = {};

function wt_self() { return getenv('BW_SELF') || '/usr/local/bin/byway'; }
// Команда byway отдельным процессом; итог -- { code, out }.
function wt_byway(...a) { return run([ wt_self(), ...a ], true); }
function wt_reload() { run([ '/etc/init.d/byway', 'reload' ]); }

// Файл свежее n минут (как `find -mmin -n`).
// Метка «из будущего» (часы шагнули назад после неверной даты) -- не
// свежая: иначе проверки замирали до той даты (Ф9, п2-13).
function wt_fresh(f, n) {
	let s = fs.stat(f);
	return s != null && s.mtime <= time() + 60 && time() - s.mtime < n * 60;
}
function wt_touch(f) { run([ 'touch', f ]); }
function wt_read(f) { return rtrim(fs.readfile(f) ?? '', '\n'); }

// Если rpcd пропал посреди сохранения, LuCI не может убрать снимки.
function wt_list_stages() {
	let cutoff = time() - 15 * 60;
	for (let name in fs.lsdir('/var/run') ?? []) {
		if (!match(name, /^byway-list-save-[a-f0-9]{32}\.(old|new)$/)) continue;
		let path = '/var/run/' + name;
		let st = fs.lstat(path);
		if (st?.type == 'file' && st.mtime <= cutoff) fs.unlink(path);
	}
}

// Метка «перехват сняли намеренно» держит сторожа и pulse. Пустая -- сняли
// руками (`byway plumb off`), держит до plumb on. С номером -- службу
// остановила замена ядра: умер её процесс (обрыв ssh посреди замены) -- метка
// снимается, служба запускается, иначе её не поднял бы никто.
function wt_down_held() {
	if (!fs.stat(PL_DOWN)) return false;
	let p = trim(fs.readfile(PL_DOWN) ?? '');
	if (p === '') return true;
	if (index(fs.readfile('/proc/' + p + '/cmdline') ?? '', 'byway') >= 0) return true;
	fs.unlink(PL_DOWN);
	if (u('enabled') == '1' && st_xray_pid() === '') {
		logf('метка остановки от умершего процесса %s снята -- служба запускается', p);
		run([ '/etc/init.d/byway', 'start' ]);
		// Этот прогон пропускаем: снятый до старта pid пуст, и следом шёл бы
		// engine_gone поверх идущего подъёма (П3, 2026-10-04).
		return true;
	}
	return false;
}

// Перехват настраивается живым процессом: замок cmd_plumb с pid, который есть.
function wt_plumb_busy() {
	let p = trim(fs.readfile('/var/run/byway-plumb.lock/pid') ?? '');
	return p !== '' && fs.stat('/proc/' + p) != null;
}

// Служба зарегистрирована в procd: `/etc/init.d/byway stop` снимает её оттуда,
// упавший движок -- нет. Без проверки сторож принимал остановку руками за
// падение и при закрытой модели запирал дом (Ф-1, 2026-10-04). Нет ответа
// ubus -- считаем зарегистрированной: лишний запрет лучше дыры.
function wt_registered() {
	let r = run([ 'ubus', 'call', 'service', 'list', '{"name":"byway"}' ]);
	return r.code != 0 || index(r.out, '"byway"') >= 0;
}

// Промежуток словами: 90m, 3h, 2h37m, 1d, 1d6h. Минуты, при мусоре -1.
function wt_mins(s) {
	s = replace(lc(s), ' ', '');
	if (s === '' || s == '0') return 0;
	// Длинное число давало NaN, и «не чаще раза в 30 минут» не срабатывало
	// (Ф9, п4-13).
	if (length(s) > 12) return -1;
	if (_only(s, '0123456789')) return int(s);
	let n = 0, v = 0;
	for (let i = 0; i < length(s); i++) {
		let c = substr(s, i, 1);
		if (index('0123456789', c) >= 0) { v = v * 10 + int(c); continue; }
		if (c == 'd') n += v * 1440;
		else if (c == 'h') n += v * 60;
		else if (c == 'm') n += v;
		else return -1;
		v = 0;
	}
	return n + v;
}

// ── прогон ────────────────────────────────────────────────────────────────
// Копия одного скрипта от автообновления 0.2.4: нужна ей в первый час, потом лишняя.
function wt_prevbin() {
	if (fs.stat(UP_PREVBIN) && !wt_fresh(UP_PREVBIN, 60)) fs.unlink(UP_PREVBIN);
}

// Возврат ядра, если файла движка нет. Повтор раз в 15 мин, в фоне: загрузка
// идёт минуты. Запускаемое xray-* рядом -- не повод: его указывают руками.
function wt_restore() {
	wt_prevbin();
	let alt = false;
	for (let f in fs.lsdir('/usr/local/bin') ?? [])
		// *.new -- недописанная копия замены через память (Ф9, п2-34).
		if (substr(f, 0, 5) == 'xray-' && substr(f, -4) != '.new' && (fs.stat('/usr/local/bin/' + f)?.mode & 73)) alt = true;
	// При невыставленных часах ядро может падать само по себе, а загрузка
	// всё равно не пройдёт проверку сертификата.
	if (u('enabled') == '1' && !alt && !clock_bad() && !x_ok(xray_bin()) &&
	    !wt_fresh('/var/run/byway-engine-restore', 15)) {
		fs.writefile('/var/run/byway-engine-restore', '');
		logt('byway watch: ядра нет -- byway core restore в фоне');
		system([ 'sh', '-c', '( "$1" engine restore 2>&1 | sed "s/$(printf "\\033")\\[[0-9;]*m//g" | logger -t byway ) </dev/null >/dev/null 2>&1 &',
		         'sh', wt_self() ]);
	}
}

// Дешёвый снимок: pid, перехват, резолвер. Таблицу -- по ТОЧНОМУ имени:
// подстрока совпала бы и с `inet byway_block`.
function wt_tab() { return length(filter(pl_lines(run([ 'nft', 'list', 'tables' ]).out), (l) => l == 'table inet ' + PL_TABLE)); }
function wt_dm() { let s = dm_servers(); return length(s) ? join(' ', s) : 'none'; }
function wt_parts() {
	W.tab = wt_tab();
	W.rul = pl_policy_rules() ? 1 : 0;
	W.rt = pl_policy_routes() ? 1 : 0;
	W.dm = wt_dm();
}

function wt_snapshot() {
	W.pid = st_xray_pid();
	wt_parts();
	W.fk = 'no';
	let d = getenv('BW_PROBE');
	// Ответ из пула не доказывает, что жив наш движок (умолчания совпадают с
	// podkop'овскими): спрашиваем и свою таблицу -- её ставит только byway.
	if (d !== '' && pl_has_table(PL_TABLE) && st_fake_of(d, st_pool()) !== '') W.fk = 'yes';
}

function wt_dns_ours() { return index(split(W.dm, ' '), pl_dns_addr()) >= 0; }

// Без каталога добавок у dnsmasq перехват по подсетям работает отдельно.
// Если каталоги есть, завершаем возврат после загрузки файла в каждом.
function wt_dns_pending() {
	let server = 'server=' + pl_dns_addr() + '\n';
	for (let d in dm_dirs()) {
		let f = d + '/' + DM_DNS;
		if (substr(fs.readfile(f) ?? '', 0, length(server)) != server || !pl_dns_loaded(f)) return true;
	}
	return false;
}

// Движка нет при включённой службе -- упал, а не выключен. Запрет -- сразу;
// перехват DNS снимается на втором промахе подряд (иначе dnsmasq шлёт весь
// резолв дома в мёртвый вход). procd поднимает упавший движок за секунды --
// на каждый перезапуск не снимаем. Зовут сторож и pulse.
function wt_engine_gone() {
	// Под замком перехвата: занят -- запрет поставит сам идущий подъём (П3).
	wt_byway('plumb', 'close');
	let mv = trim(fs.readfile(WT_NOPID) ?? '');
	let miss = (mv !== '' && _only(mv, '0123456789') ? int(mv) : 0) + 1;
	fs.writefile(WT_NOPID, '' + miss);
	if (!wt_dns_ours() || miss < 2) return;
	// Текст зависит от модели: при закрытой перехват снимаем, запрет остаётся.
	if (u('on_failure') != 'open') {
		let b = wt_read(PL_BLOCK);
		if (b == 'all') logt('движок не поднимается -- перехват снят, запрет «не пускать мимо VPN» ОСТАЁТСЯ: трафик сетей byway закрыт');
		else if (b == 'lists') logt('движок не поднимается -- перехват снят, запрет «не пускать мимо VPN» ОСТАЁТСЯ: сайты и подсети списка закрыты');
		else logt('движок не поднимается -- перехват снят, запрет «не пускать мимо VPN» включён, но закрывать нечего');
	} else {
		logt('движок не поднимается -- перехват снят, дом остаётся с интернетом и без туннеля');
	}
	// --service: метку «сняли руками» не ставим. --keep-block (только при
	// закрытой модели): безусловное снятие запрета открывало окно.
	if (u('on_failure') != 'open') wt_byway('plumb', 'off', '--service', '--keep-block');
	else wt_byway('plumb', 'off', '--service');
	W.healed = '(nodns)';
}

// Движок вернулся при стоящем запрете: respawn procd не зовёт service_started,
// перехват цел -- без этого список вечно отвечал бы 0.0.0.0. Удачный plumb on
// снимает запрет. `u guard` не спрашиваем: это возврат, не починка.
function wt_engine_back() {
	// Одна попытка; про запрет -- только если он стоял (Ф9, п3-66).
	let blk = fs.stat(PL_BLOCK) != null;
	if (wt_byway('plumb', 'on').code == 0) {
		if (wt_dns_pending() || fs.stat(PL_BLOCK)) {
			// До подъёма единственной меткой мог быть запрет, уже снятый plumb.
			if (!fs.stat(WT_NOPID)) fs.writefile(WT_NOPID, '1');
			logt('движок вернулся — восстановление перехвата продолжится при следующей проверке');
			W.healed = '(pending)';
			return;
		}
		fs.unlink(WT_NOPID);
		if (blk) logt('движок вернулся -- перехват поднят, запрет «не пускать мимо VPN» снят');
		else logt('движок вернулся -- перехват поднят');
		W.healed = '(healed)';
	} else {
		if (blk) logt('движок вернулся, но перехват не поднялся -- запрет «не пускать мимо VPN» остаётся');
		else logt('движок вернулся, но перехват не поднялся');
		W.healed = '(failed)';
	}
}

// При открытой модели метка промахов может быть единственным поводом
// вернуть перехват. Сохраняем её, пока подъём занят или не удался.
function wt_recover() {
	let blocked = fs.stat(PL_BLOCK) != null;
	let pending = fs.stat(WT_NOPID) != null;
	if (!blocked && !pending) return false;
	if (wt_plumb_busy()) return true;
	if (!blocked && pl_has_table(PL_TABLE) && !wt_dns_pending()) {
		fs.unlink(WT_NOPID);
		return false;
	}
	wt_engine_back();
	return true;
}

// Починка перехвата: его сносят и чужие скрипты (`nft flush ruleset`,
// firewall4, сосед по таблице 100). Чиним только при живом движке и
// включённой службе и не после `plumb off`: иначе сторож дрался бы с
// человеком, снявшим туннель.
function wt_heal() {
	W.healed = '';
	if (u('enabled') != '1') {
		fs.unlink(WT_NOPID);
		if (W.pid !== '' && fs.stat(PL_BLOCK) && !wt_plumb_busy()) {
			wt_byway('plumb', 'unblock');
			wt_parts();
		}
		return;
	}
	if (wt_down_held()) {
		fs.unlink(WT_NOPID);
		return;
	}
	if (W.pid === '') {
		if (wt_registered()) {
			wt_engine_gone();
			if (W.healed == '(nodns)') wt_parts();
		} else fs.unlink(WT_NOPID);
		return;
	}
	// Возврат после падения работает и с guard=0. Починку в этом же
	// прогоне не запускаем: будет ещё одна попытка на следующем тике.
	if (wt_recover()) {
		if (W.healed !== '') wt_parts();
		return;
	}
	if (u('guard') != '0' && !wt_plumb_busy()) {
		// Пропавший маршрут чинится тем же plumb on: иначе помеченный пакет
		// уходит в WAN с настоящим адресом, а проверки зелёные.
		// Без каталога добавок dnsmasq резолвер byway не уводит вовсе (doctor
		// об этом говорит): «чинить» его каждые пять минут -- запись на флеш
		// впустую (Ф9, п4-38).
		if (!W.tab || !W.rul || !W.rt || (!wt_dns_ours() && dm_confdir() !== '')) {
			logt('byway watch: правил перехвата нет при работающем движке -- восстановление');
			W.healed = wt_byway('plumb', 'on').code == 0 ? '(healed)' : '(failed)';
			wt_parts();
		}
	}
}

// Готовые списки по промежутку из настройки: cron «каждые N» умеет, только
// когда N делит час. Прошлая загрузка -- mtime каталога; touch ДО загрузки,
// чтобы неудачная попытка не повторялась каждые пять минут.
function wt_lists() {
	let iv = wt_mins(u('lists_update'));
	if (iv <= 0 || u('preset') === '') return;
	if (iv < 30) iv = 30;                  // ниже -- долбёж чужого сервера
	let d = getenv('BW_PRESETS');
	if (!fs.stat(d)) fs.mkdir(d);
	if (wt_fresh(d, iv)) return;
	wt_touch(d);
	logf('обновление готовых списков (промежуток %s мин)', iv);
	// Предупреждения проверки из cron никто не видит -- в системный журнал.
	for (let l in pl_lines(replace(wt_byway('presets').out, /\x1b\[[0-9;]*m/g, '')))
		if (substr(l, 0, 3) == '[!]' || substr(l, 0, 3) == '[x]') run([ 'logger', '-t', 'byway', l ]);
	wt_reload();
}

// Проверка новой версии, без установки: установка рвёт туннель в
// невыбранный момент. Промежуток случайный, 12-36 ч: запрос к GitHub в одно
// время суток выделялся бы в трафике. В UP_MARK -- минуты до следующей
// проверки, mtime -- время прошлой.
function wt_upcheck() {
	if (u('update_check') == '0') return;
	let m = wt_read(UP_MARK);
	if (m === '' || !_only(m, '0123456789')) m = '1440';
	if (wt_fresh(UP_MARK, int(m))) return;
	// Случайность из uuid ядра: od и hexdump есть не в каждом busybox.
	let r = substr(trim(fs.readfile('/proc/sys/kernel/random/uuid') ?? ''), 0, 4);
	if (r === '' || !_only(r, '0123456789abcdef')) r = '0';
	fs.writefile(UP_MARK, (720 + hex(r) % 1441) + '\n');
	let lv = up_latest(), uc = lv[0], un = lv[1], num = getenv('BW_NUM');
	// Дошла ли проверка до GitHub: doctor иначе писал бы «новее не найдено» и
	// про сутки без связи, и про отказ 403.
	if (un !== '' && un != uc) {
		fs.writefile(UP_OK, '');
		fs.unlink(UP_FAIL);
	} else {
		fs.writefile(UP_FAIL, uc + '\n');
		// Нет связи -- повтор через час, а не через 12-36 ч.
		if (uc == '000') fs.writefile(UP_MARK, '60\n');
	}
	if (un !== '' && un != uc && st_ver_gt(un, num)) {
		if (wt_read(UP_NEWVER) != un) {
			fs.writefile(UP_NEWVER, un + '\n');
			// Дата первого обнаружения -- во флеш и один раз на номер: NEWVER
			// после перезагрузки стёрт, и выдержка (3 суток) не копилась бы.
			// Только при разумных часах: без батарейки роутер в 1970-м.
			let y = int(trim(run([ 'date', '+%Y' ]).out));
			if (substr(wt_read(UP_SEENF), 0, length(un) + 1) != un + ' ' && y >= 2020)
				fs.writefile(UP_SEENF, un + ' ' + time() + '\n');
			logf('новая версия byway %s (у вас %s): %s', un, num, wt_read(UP_RELNOTE));
		}
	} else if (un !== '') {
		// Стираем, только когда ответ получен и новой версии нет: отказ связи
		// не доказывает, что выпуска нет, и сбросил бы выдержку.
		fs.unlink(UP_NEWVER);
	}
}

// Установка с проверкой туннеля и откатом на копию -- cmd_update; здесь итог
// по коду. Час -- не отметка «пробовали сегодня»: внутри часа условие истинно
// 12 раз. Повторы гасят UP_AUTRY (раз в сутки) и UP_AUFAIL (проваливавшийся номер
// второй раз не ставим).
function wt_au_install(au, y, h) {
	if (au === '' || y < 2020 || h != dr_au_hour() || wt_read(UP_AUFAIL) == au || wt_fresh(UP_AUTRY, 1440)) return;
	let num = getenv('BW_NUM'), when = trim(run([ 'date', '+%Y-%m-%d %H:%M' ]).out);
	fs.writefile(UP_AUTRY, '');
	logf('автообновление: установка %s (было %s)', au, num);
	let rc = wt_byway('update', '--to', au).code;
	if (rc == 0) {
		fs.writefile(UP_AULOG, _f('обновлено до %s, %s\n', au, when));
		logf('автообновление: %s поднялось', au);
		fs.unlink(UP_NEWVER);
	} else if (rc == 3) {
		fs.writefile(UP_AUFAIL, au + '\n');
		fs.writefile(UP_AULOG, _f('ОТКАТ с %s на %s, %s\n', au, num, when));
		logf('автообновление: %s не поднялось -- откат на %s', au, num);
	} else if (rc == 4) {
		fs.writefile(UP_AUFAIL, au + '\n');
		fs.writefile(UP_AULOG, _f('ОТКАТ НЕ УДАЛСЯ: на диске %s, копия в %s\n', au, UP_PREVSET));
		logf('автообновление: ОТКАТ НЕ УДАЛСЯ -- копия в %s, вернуть: byway update --rollback', UP_PREVSET);
	} else if (rc == 5) {
		fs.writefile(UP_AULOG, _f('НЕ ПОСТАВЛЕНО %s: копия для отката не сделалась (место на флеше?), %s\n', au, when));
		logf('автообновление: копия для отката не сделалась -- установка ОТМЕНЕНА (место на /overlay?)');
	} else if (rc == 6 || rc == 7) {
		// Подпись не та или её нет: тот же выпуск ночью снова не встанет --
		// не повторяем, а в сводке и doctor -- след (Ф9, п3-70).
		fs.writefile(UP_AUFAIL, au + '\n');
		if (rc == 6) {
			fs.writefile(UP_AULOG, _f('НЕ ПОСТАВЛЕНО %s: архив не совпал с подписанным выпуском, %s\n', au, when));
			logf('автообновление: подпись выпуска %s не сошлась -- не ставится', au);
		} else {
			fs.writefile(UP_AULOG, _f('НЕ ПОСТАВЛЕНО %s: у выпуска нет подписи, %s\n', au, when));
			logf('автообновление: у выпуска %s нет подписи -- не ставится', au);
		}
	} else {
		fs.writefile(UP_AULOG, _f('НЕ ПОСТАВЛЕНО %s: не скачалось, %s\n', au, when));
		logf('автообновление: %s не скачалось, работает прежняя', au);
	}
}

// Ночная установка по настройке auto_update (выключено по умолчанию).
function wt_autoupdate() {
	let num = getenv('BW_NUM'), au = wt_read(UP_NEWVER);
	if (u('auto_update') != '1' || au === '' || !st_ver_gt(au, num)) return;
	let note = wt_read(UP_RELNOTE);
	let y = int(trim(run([ 'date', '+%Y' ]).out)), h = trim(run([ 'date', '+%H' ]).out);
	// Выдержка: не раньше трёх суток после первого обнаружения; метка
	// важности снимает. Возраст -- по записанной дате, не по mtime: ntpd
	// переводит часы скачком после старта.
	// Длина -- в байтах, как у substr: «ВАЖНО» -- десять (Ф9, п4-2).
	let bake = !(substr(note, 0, length('ВАЖНО')) == 'ВАЖНО' || substr(note, 0, 8) == 'CRITICAL' || substr(note, 0, 1) == '!');
	let age = 0, sv = wt_read(UP_SEENF);
	if (substr(sv, 0, length(au) + 1) == au + ' ') {
		let st = substr(sv, length(au) + 1);
		st = (st !== '' && _only(st, '0123456789')) ? int(st) : 0;
		if (st > 0 && time() > st) age = time() - st;
	}
	if (bake && age < 259200) au = '';
	// Только внутри минорной версии: 0.1.x -> 0.1.y само, 0.1 -> 0.2 нет.
	let minor = (v) => rpos(v, '.') < 0 ? v : substr(v, 0, rpos(v, '.'));
	if (au !== '' && minor(au) != minor(num)) au = '';
	// Правленое руками не трогаем; суммы нет -- версия неизвестна.
	if (au !== '') {
		if (fs.stat(UP_BINSUM)) {
			if (split(run([ 'md5sum', '/usr/local/bin/byway' ]).out, ' ')[0] != wt_read(UP_BINSUM)) {
				logt('автообновление: byway правлен руками -- не трогается');
				au = '';
			}
		} else {
			logt('автообновление: сумма выложенной версии неизвестна -- не трогается');
			au = '';
		}
	}
	wt_au_install(au, y, h);
}

// Потолок журнала обращений 4 МБ: обычно обрезает stat, но учёт можно
// выключить, а cron потерять; ~18 МБ в сутки при 240 МБ памяти.
function wt_access() {
	let a = getenv('BW_ACCESS'), s = fs.stat(a);
	if (s && s.size > 4194304) {
		fs.writefile(a, '');
		logt('журнал обращений превысил 4 МБ и обрезан -- похоже, не запускается учёт трафика (byway stat в cron)');
	}
}

// Все адреса имени: у имени с несколькими A-записями порядок меняется.
function wt_a_all(name, res) {
	let on = false, r = [];
	for (let l in split(run([ 'nslookup', name, res ]).out, '\n')) {
		if (substr(l, 0, 5) == 'Name:') on = true;
		if (!on || substr(l, 0, 7) != 'Address') continue;
		let f = pl_words(l), a = f[length(f) - 1];
		if (pl_v4_ok(a)) push(r, a);
	}
	return r;
}

// DNS через туннель: адрес сервера вписан в конфиг при сборке. Раз в час
// сверяем с внешним резолвером; сменился -- пересборка и reload.
function wt_hosts() {
	if (u('dns_route') != 'tunnel' || wt_fresh('/var/run/byway-hostcheck', 60)) return;
	fs.writefile('/var/run/byway-hostcheck', '');
	let c = null;
	try { c = json(fs.readfile(getenv('BW_OUT')) ?? 'null'); } catch (e) { c = null; }
	let ch = '';
	for (let n, o in c?.dns?.hosts ?? {}) {
		if (type(o) != 'string' || !pl_v4_ok(o)) continue;
		let a = g_server_addr(n);
		if (a === '' || a == o) continue;
		// Прежний адрес среди ответов -- чередование записей, не смена.
		if (index(wt_a_all(n, '8.8.8.8'), o) >= 0) continue;
		ch += ' ' + n + ':' + o + '->' + a;
	}
	if (ch === '') return;
	logf('адрес сервера сменился (%s) -- пересборка конфига', ltrim(ch));
	if (wt_byway('gen').code == 0) wt_reload();
}

// bw_uc watch: раз в 5 минут из cron. Журнал состояния -- только при
// изменении: при исправной работе во флеш не уходит ни байта.
function cmd_watch() {
	wt_list_stages();
	wt_restore();
	wt_snapshot();
	wt_heal();
	wt_lists();
	wt_upcheck();
	wt_autoupdate();
	wt_access();
	wt_hosts();

	let cur = sprintf('pid=%s nft=%d rule=%d route=%d dns=%s fakeip=%s', W.pid || 'none', W.tab, W.rul, W.rt, W.dm, W.fk);
	let prev = fs.readfile(WT_LAST) ?? '';
	if (cur == prev && W.healed === '') return;
	// Пометки и значения полей одинаковы на всех языках: строку читают
	// глазами, grep-ом и в отчёте человеку, который русского не знает.
	let why = '';
	if (prev === '') {
		why = '(start)';
	} else {
		let op = split(substr(prev, 4), ' ')[0];
		if (op != (W.pid || 'none')) {
			// Движка нет -- это остановка, а не перезапуск (Ф9, п3-12).
			why = W.pid === '' ? '(down)' : '(restart)';
			// Респавн procd не зовёт plumb on, кэш dnsmasq не сбрасывает
			// никто, а таблица fakedns живёт в памяти Xray. HUP не рвёт резолв.
			if (W.pid !== '' && W.fk == 'yes') {
				pl_dns_flush();
				logt('движок перезапустился — кэш dnsmasq сброшен: прежние подставные адреса недействительны');
			}
		}
	}
	if (W.healed !== '') why = W.healed;
	let lf = getenv('BW_WATCH_LOG'), stamp = trim(run([ 'date', '+%Y-%m-%d %H:%M' ]).out);
	let f = fs.open(lf, 'a');
	if (f) { f.write(stamp + '  ' + cur + (why !== '' ? '  ' + why : '') + '\n'); f.close(); }
	fs.writefile(WT_LAST, cur);
	let all = pl_lines(fs.readfile(lf));
	if (length(filter(all, (l) => l !== '')) > 200) {
		put_file(lf, join('\n', slice(all, -200)) + '\n');
	}
}

// bw_uc pulse: раз в минуту из cron -- только «движок упал» и «движок
// вернулся». В минуты, кратные пяти, ходит сторож: двойной счёт промахов снял
// бы DNS за полминуты.
function cmd_pulse() {
	let m = int(trim(run([ 'date', '+%M' ]).out));
	if (m % 5 == 0) return;
	if (u('enabled') != '1' || wt_down_held()) {
		fs.unlink(WT_NOPID);
		return;
	}
	W.pid = st_xray_pid();
	W.healed = '';
	if (W.pid === '') {
		if (!wt_registered()) return;
		W.dm = wt_dm();
		wt_engine_gone();
	} else wt_recover();
}
