// Текстовое меню (бывший ui/menu.sh) поверх тех же команд: команды --
// отдельным вызовом byway (BW_SELF), их вывод -- с отступом.

function m_self() { return getenv('BW_SELF') || '/usr/local/bin/byway'; }

// Строка ввода; конец ввода -- пусто (меню закрывается).
function m_read() {
	fs.stdout?.flush();
	let l = fs.stdin.read('line');
	return l == null ? '' : rtrim(l, '\r\n');
}

function m_line()     { print('  \033[2m──────────────────────────────────────────\033[0m\n'); }
function m_item(n, t) { print('   \033[1m', n, '\033[0m  ', _t(t), '\n'); }
function m_head(t) {
	if (sys([ 'sh', '-c', 'clear 2>/dev/null' ]) != 0) print('\n\n');
	print('\n  \033[1m', _t(t), '\033[0m\n\n');
}
function m_pause() { print(_t('\n  \033[2mEnter — назад\033[0m')); m_read(); print('\n'); }
function m_ask(t)  { print('  ', _t(t), ': '); return m_read(); }

// Подсказка [y/N] латиницей в обоих языках: терминал обычно на английской
// раскладке. Принимается и «д».
function m_yes(t) {
	print('  \033[1;33m', _t(t), '\033[0m [y/N]: ');
	// Словами: index по 'yYдД' сравнивал первый БАЙТ, и «н»/«нет» (тот же
	// первый байт UTF-8, что у «д») читались как «да» (Ф9, п4-24).
	return index([ 'y', 'Y', 'yes', 'Yes', 'YES', 'д', 'Д', 'да', 'Да', 'ДА' ], trim(m_read())) >= 0;
}

// Вывод команды byway с отступом.
function m_out(...a) {
	// BW_WRAP -- ширина для подсказок doctor: 78 минус отступ меню.
	for (let l in pl_lines(run([ 'env', 'BW_WRAP=74', m_self(), ...a ], true).out)) print('    ', l, '\n');
}

// Что меню изменило в этом заходе: [пакет, опция, прежнее значение]. Нужно,
// чтобы отказ сборки возвращал прежнее значение, а не оставлял новое в UCI до
// следующей сборки (аудит 0.4.3).
let M_UNDO = [];

// Ключи -- в пакет byway_key, остальное -- в byway (Ф9, п1-12).
function m_uci(...kv) {
	let pk = {}, undo = [];
	for (let x in kv) {
		let name = split(x, '=')[0], p = opt_pkg(name);
		if (!pk[p]) {
			if (p == KEY_PKG && !key_ensure()) { warn('на флеше нет места: настройка не записана, прежняя на месте'); return false; }
			uci_fresh(p);
		}
		pk[p] = true;
		push(undo, [ p, name, u_raw(name) ]);
		run([ 'uci', 'set', p + '.main.' + x ]);
	}
	// Ключ -- первым: при нехватке места способ подключения не меняется без него.
	// Отказ -- ложь: вызывающий не говорит «применено» (Ф9, прогон 5).
	for (let p in [ KEY_PKG, 'byway' ])
		if (pk[p] && !uci_commit(p)) {
			run([ 'uci', '-q', 'revert', 'byway' ]);
			_cur = null;
			M_UNDO = [];
			warn('на флеше нет места: настройка не записана, прежняя на месте');
			return false;
		}
	M_UNDO = undo;
	_cur = null;
	return true;
}

// Вернуть значения, записанные m_uci: отказ сборки не должен оставлять в
// настройках то, что не работает.
function m_undo() {
	if (!length(M_UNDO)) return;
	let pk = {};
	for (let e in M_UNDO) {
		let p = e[0], n = e[1], v = e[2];
		pk[p] = true;
		run([ 'uci', '-q', 'delete', p + '.main.' + n ]);
		if (type(v) == 'array') {
			for (let x in v) run([ 'uci', '-q', 'add_list', p + '.main.' + n + '=' + x ]);
		} else if (v != null && '' + v != '') {
			run([ 'uci', '-q', 'set', p + '.main.' + n + '=' + v ]);
		}
	}
	for (let p in pk)
		if (!uci_commit(p)) warnf('не удалось вернуть прежнее значение %s — сборка не приняла новое, а в настройках оно осталось: byway set', p);
	M_UNDO = [];
	_cur = null;
}

// Пересборка и перезапуск после правки: без неё настройка сохранена, но не
// действует.
function m_apply() {
	print('\n');
	if (sys([ m_self(), 'gen' ]) == 0) {
		M_UNDO = [];
		// restart на выключенной службе ничего не поднимает, а включить её
		// из меню нельзя (enabled только через uci): сказать об этом.
		if (u('enabled') != '1') {
			print(_t('\n  \033[1;33mсобрано, но byway ВЫКЛЮЧЕН\033[0m — туннеля не будет\n'));
			print(_t('  включить: byway on\n'));
			return;
		}
		run([ '/etc/init.d/byway', 'restart' ]);
		print(_t('\n  \033[1;32mприменено\033[0m — движок стартует до 15 секунд\n'));
	} else {
		// Новое значение уже в UCI: без возврата оно применилось бы при
		// следующей сборке, хотя человеку сказали «работает прежняя» (аудит 0.4.3).
		m_undo();
		print(_t('\n  \033[1;31mне применилось\033[0m — правка отменена, работает прежняя настройка\n'));
	}
}

// Строка состояния в шапке: без обращений в сеть, меню открывается сразу.
function m_state() {
	let s = st_xray_pid() !== '' ? '\033[32m' + _t('работает') + '\033[0m' : '\033[31m' + _t('не запущена') + '\033[0m';
	let m = u('list_mode') == 'all' ? _t('всё через VPN') : _t('по спискам');
	print('  ', _f('служба: %s     режим: %s', s, m), '\n');
}

function m_connection() {
	while (true) {
		m_head('Подключение к VPN');
		m_item(1, 'Показать текущее');
		m_item(2, 'Вписать ключ');
		m_item(3, 'Загрузить из подписки');
		m_item(4, 'Проверить ключ отдельно, не трогая работающий туннель');
		m_line();
		m_item(0, 'Назад');
		print('\n');
		let r = m_ask('Выбор');
		if (r == '1') {
			print('\n');
			// По переведённым словам: status печатает через словарь.
			let w = [ _t('подключение'), _t('транспорт'), _t('ключ') ], n = 0;
			for (let l in pl_lines(run([ m_self(), 'status' ], true).out))
				if (length(filter(w, (x) => index(l, x) >= 0))) { print('    ', l, '\n'); n++; }
			if (!n) print('    ', _t('подключение не настроено\n'));
			m_pause();
		} else if (r == '2') {
			print('\n');
			print(_t('  Ссылка целиком: vless://… trojan://… ss://… vmess://… hy2://… wireguard://…\n'));
			print(_t('  Ключ никуда не отправляется и в журнал не пишется.\n\n'));
			let k = m_ask('Ключ');
			if (k !== '') {
				print('\n');
				// Проверка до записи: неразобранный ключ в настройках оставит
				// без туннеля и без понятной причины.
				if (run([ m_self(), 'check', k ]).code == 0) {
					if (m_uci('node_url=' + k, 'conn_mode=key')) {
						print(_t('  \033[1;32mключ принят\033[0m\n'));
						m_apply();
					}
				} else {
					print(_t('  \033[1;31mключ не разобран\033[0m, вот что говорит проверка:\n\n'));
					for (let l in slice(pl_lines(run([ m_self(), 'check', k ], true).out), -6)) print('    ', l, '\n');
				}
			}
			m_pause();
		} else if (r == '3') {
			print('\n');
			// Тем же путём, что `byway key sub`: адрес пишется, только если
			// подписка принята, ключи -- после разбора. Прежде отвергнутый адрес
			// (http://, частный) записывался, а «Ключи выше» печаталось и без
			// ключей (Ф9, п3-71).
			let a = m_ask('Адрес подписки');
			if (a !== '') {
				print('\n');
				// Адрес -- файлом, не аргументом (н1-12).
				if (put_file(PS_SUB_FILE, a + '\n', 0600)) m_out('key', 'sub');
				else warn('в /var/run нет места — подписка не загружена');
			}
			m_pause();
		} else if (r == '4') {
			print('\n');
			m_out('probe');
			m_pause();
		} else if (r == '0' || r === '') {
			return;
		}
	}
}

function m_mode() {
	while (true) {
		m_head('Режим работы');
		printf(_t('  Сейчас: \033[1m%s\033[0m\n\n'), u('list_mode') == 'all' ? _t('всё через VPN') : _t('по спискам'));
		m_item(1, 'По спискам — через VPN только перечисленное');
		m_item(2, 'Всё через VPN');
		m_item(3, _f('Русские сайты мимо VPN: %s', u('ru_direct') == '1' ? _t('включено') : _t('выключено')));
		m_line();
		m_item(0, 'Назад');
		print('\n');
		let r = m_ask('Выбор');
		if (r == '1') {
			if (m_uci('list_mode=lists')) m_apply();
			m_pause();
		} else if (r == '2') {
			print('\n');
			print(_t('  Через VPN пойдёт весь трафик, включая загрузки и обновления.\n'));
			if (m_yes('Включить?')) {
				if (m_uci('list_mode=all')) m_apply();
			}
			m_pause();
		} else if (r == '3') {
			// В режиме «по спискам» эта настройка ничего не меняет: .ru и так
			// идёт мимо VPN, если не попал в список. Прежде тумблер выглядел
			// рабочим и перезапускал службу зря (аудит 0.4.3).
			if (u('list_mode') != 'all') {
				print(_t('\n  Это работает только в режиме «Всё через VPN»: по спискам .ru и так идёт напрямую.\n'));
				m_pause();
				continue;
			}
			if (m_uci('ru_direct=' + (u('ru_direct') == '1' ? '0' : '1'))) m_apply();
			m_pause();
		} else if (r == '0' || r === '') {
			return;
		}
	}
}

function m_lists() {
	let sl = getenv('BW_LISTS') + '/subnets.lst';
	while (true) {
		// Объединённый список, не только свой: в режиме «всё через VPN» своего
		// нет по построению. Пересобирается при каждом обращении: после
		// добавления домена проверка «уже есть» судила бы по прежнему.
		let dl = mg_path('domains');
		m_head('Списки');
		// Числа -- в тех же границах, что у byway list: домены в работе (со
		// пресетами и направлениями) и свои, подсети -- свои (аудит 0.4.3).
		printf(_t('  доменов в работе %s (своих %s), подсетей %s\n\n'),
		       lj_count(dl), lj_count(getenv('BW_LISTS') + '/domains.lst'), lj_count(sl));
		m_item(1, 'Показать домены');
		m_item(2, 'Добавить сайты или подсети');
		m_item(3, 'Убрать из своих списков');
		m_item(4, 'Обновить готовые списки');
		m_line();
		m_item(0, 'Назад');
		print('\n');
		let r = m_ask('Выбор');
		if (r == '1') {
			print('\n');
			sys([ 'sh', '-c', 'grep -vE "^[[:space:]]*$" "$1" 2>/dev/null | more', 'sh', dl ]);
			m_pause();
		} else if (r == '2') {
			print('\n');
			// Та же проверка и раскладка, что у byway add: сайт или подсеть,
			// несколько через пробел, повторы мимо.
			let d = m_ask('Сайты или подсети через пробел');
			if (d !== '') { print('\n'); sys([ m_self(), 'add', d ]); }
			m_pause();
		} else if (r == '3') {
			print('\n');
			let d = m_ask('Что убрать (через пробел)');
			if (d !== '') { print('\n'); sys([ m_self(), 'del', d ]); }
			m_pause();
		} else if (r == '4') {
			print('\n');
			m_out('presets');
			m_apply();
			m_pause();
		} else if (r == '0' || r === '') {
			return;
		}
	}
}

// Итог после запуска службы: движок ждём (до 12 с) и судим по нему, а не по
// коду init -- он при procd всегда 0.
function m_svc_done(what) {
	if (u('enabled') != '1') {
		print(_t('\n  byway ВЫКЛЮЧЕН настройкой — служба не запускается\n'));
		print(_t('  включить: byway on\n'));
		return;
	}
	// Движок, падающий по кругу, давал живой pid на миг: судим по тому,
	// который продержался 3 секунды, как `byway on` (аудит 0.4.3).
	let p = '';
	for (let i = 0; i < 12 && p === ''; i++) { p = st_xray_pid(); if (p === '') sys([ 'sleep', '1' ]); }
	if (p !== '') { sys([ 'sleep', '3' ]); if (st_xray_pid() !== p) p = ''; }
	if (p !== '') print('\n  ', what, '\n');
	else print(_t('\n  движок не поднялся — смотреть: logread -e byway\n'));
}

function m_autostart() { return length(filter(fs.lsdir('/etc/rc.d') ?? [], (f) => substr(f, 0, 1) == 'S' && substr(f, -5) == 'byway')) > 0; }

function m_service() {
	while (true) {
		m_head('Служба');
		m_state();
		print('\n');
		m_item(1, 'Перезапустить');
		m_item(2, 'Остановить');
		m_item(3, 'Запустить');
		m_item(4, _f('Автозапуск: %s', m_autostart() ? _t('включён') : _t('выключен')));
		m_line();
		m_item(0, 'Назад');
		print('\n');
		let r = m_ask('Выбор');
		if (r == '1') {
			print('\n');
			sys([ '/etc/init.d/byway', 'restart' ]);
			m_svc_done(_t('перезапущена'));
			m_pause();
		} else if (r == '2') {
			print('\n');
			print(_t('  Туннеля не станет, интернет продолжит работать напрямую.\n'));
			// Как byway off: голый stop снимал службу с учёта procd, и
			// «Включить» в панели потом её не поднимал (Ф9, п3-64, прогон 5).
			if (m_yes('Остановить?')) sys([ m_self(), 'off' ]);
			m_pause();
		} else if (r == '3') {
			print('\n');
			sys([ '/etc/init.d/byway', 'start' ]);
			m_svc_done(_t('запущена'));
			m_pause();
		} else if (r == '4') {
			if (m_autostart()) {
				sys([ '/etc/init.d/byway', 'disable' ]);
				print(_t('\n  автозапуск выключен\n'));
			} else {
				sys([ '/etc/init.d/byway', 'enable' ]);
				print(_t('\n  автозапуск включён\n'));
			}
			m_pause();
		} else if (r == '0' || r === '') {
			return;
		}
	}
}

function m_indent(lines, empty) {
	if (!length(lines)) print('    ', empty);
	for (let l in lines) print('    ', l, '\n');
}

// Строка журнала движка -- в одну строку экрана: местное время, уровень цветом,
// сообщение без второго (UTC) времени Xray; длинное обрезается с «…».
function m_xlog(l) {
	let m = match(l, /^\S+ \S+ +\S+ (\d+:\d+):\d+ \d+ \S+ [^:]+: (.*)$/);
	if (!m) return l;
	let t = replace(m[2], /^\d{4}\/\d\d\/\d\d [0-9:.]+ /, '');
	let lv = match(t, /^\[(\w+)\] (.*)$/), c = '';
	if (lv) {
		t = lv[2];
		c = lv[1] == 'Error' ? '\033[31m' : (lv[1] == 'Warning' ? '\033[33m' : '\033[2m');
	}
	// Частая запись: DoH к 8.8.8.8 не ответил (идёт напрямую, туннель не задет).
	let d = match(t, /^app\/dns: failed to retrieve response for (\S+?)\.? > /);
	if (d) t = _f('DNS: нет ответа для %s', d[1]);
	// 74 -- ширина под отступ меню; время и уровень -- 15 знаков.
	let W = 59, n = 0, i = 0, cut = 0;
	for (; i < length(t); i++) {
		if ((ord(t, i) & 0xC0) == 0x80) continue;
		if (++n == W) cut = i;
		if (n > W) break;
	}
	if (i < length(t)) t = substr(t, 0, cut) + '…';
	return sprintf('%s  %s%-7s\033[0m %s', m[1], c, lv ? lc(lv[1]) : '', t);
}

function m_logs() {
	while (true) {
		m_head('Журнал и статистика');
		m_item(1, 'Журнал состояния — что и когда менялось');
		m_item(2, 'Чем пользуются');
		m_item(3, 'Журнал движка');
		m_line();
		m_item(0, 'Назад');
		print('\n');
		let r = m_ask('Выбор');
		if (r == '1') {
			print('\n');
			m_indent(slice(pl_lines(fs.readfile(getenv('BW_LISTS') + '/health.log')), -30), _t('пока пусто\n'));
			m_pause();
		} else if (r == '2') {
			print('\n');
			m_out('top', '25');
			m_pause();
		} else if (r == '3') {
			print('\n');
			let L = map(slice(pl_lines(run([ 'logread', '-e', 'xray' ]).out), -15), m_xlog);
			m_indent(L, _t('пусто\n'));
			m_pause();
		} else if (r == '0' || r === '') {
			return;
		}
	}
}

function m_transfer() {
	while (true) {
		m_head('Экспорт и импорт настроек');
		print(_t('  Все настройки и списки одним текстом: перенести на другой\n'));
		print(_t('  роутер, сохранить перед опытами, приложить к вопросу.\n\n'));
		m_item(1, 'Выгрузить без ключа — такой файл можно показывать');
		m_item(2, 'Выгрузить вместе с ключом');
		m_item(3, 'Принять из файла');
		m_line();
		m_item(4, 'Собрать отчёт для обращения — без ключа, но с диагностикой');
		m_line();
		m_item(0, 'Назад');
		print('\n');
		let r = m_ask('Выбор');
		if (r == '1' || r == '2') {
			print('\n');
			let f = m_ask('Куда сохранить [/tmp/settings-byway.txt]');
			print('\n');
			sys([ m_self(), 'export', f || '/tmp/settings-byway.txt', r == '1' ? '--no-key' : '--with-key' ]);
			m_pause();
		} else if (r == '3') {
			print('\n');
			let f = m_ask('Файл');
			if (f !== '') {
				print('\n');
				print(_t('  Настройки и списки будут заменены содержимым файла.\n'));
				printf(_t('  Прежние сохраняются в %s/before-import/\n\n'), getenv('BW_LISTS'));
				if (m_yes('Принять?')) {
					print('\n');
					// import перезапускает службу сам: второй рестарт рвал туннель зря (Ф9, п3-19).
					sys([ m_self(), 'import', f ]);
				}
			}
			m_pause();
		} else if (r == '4') {
			print('\n');
			let f = m_ask('Куда сохранить [/tmp/report-byway.txt]');
			print('\n');
			sys([ m_self(), 'report', f || '/tmp/report-byway.txt' ]);
			m_pause();
		} else if (r == '0' || r === '') {
			return;
		}
	}
}

// bw_uc menu
function cmd_menu() {
	if (sys([ 'sh', '-c', '[ -t 0 ]' ]) != 0) die('меню работает только с терминала: byway menu');
	while (true) {
		m_head('byway ' + getenv('BW_VERSION'));
		m_state();
		print('\n');
		m_item(1, 'Что сейчас происходит');
		m_item(2, 'Проверка связи');
		m_item(3, 'Проверка окружения');
		m_line();
		m_item(4, 'Подключение к VPN');
		m_item(5, 'Режим работы');
		m_item(6, 'Списки');
		m_line();
		m_item(7, 'Служба');
		m_item(8, 'Журнал и статистика');
		m_item(9, 'Экспорт и импорт настроек');
		m_line();
		m_item(0, 'Выход');
		print('\n');
		let r = m_ask('Выбор');
		if (r == '1') { print('\n'); m_out('status'); m_pause(); }
		else if (r == '2') {
			print('\n');
			print(_t('    проверка занимает несколько секунд…\n\n'));
			for (let l in pl_lines(run([ m_self(), 'health' ], true).out)) print('    ', replace(l, '\t', ' '), '\n');
			m_pause();
		}
		else if (r == '3') { print('\n'); m_out('doctor'); m_pause(); }
		else if (r == '4') m_connection();
		else if (r == '5') m_mode();
		else if (r == '6') m_lists();
		else if (r == '7') m_service();
		else if (r == '8') m_logs();
		else if (r == '9') m_transfer();
		else if (r == '0' || r === '') { sys([ 'sh', '-c', 'clear 2>/dev/null' ]); return; }
	}
}
