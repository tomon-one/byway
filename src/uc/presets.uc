// Готовые наборы (presets) и подписка (бывшие lists/presets.sh и
// lists/sub.sh). Пресеты никто не проверяет, кроме их авторов (itdoginfo
// 2026-09-04: из 37 новых записей 4 уже в хостлисте zapret, 2 -- убранный
// сервис, 2 -- мусор), поэтому после загрузки byway говорит о пересечениях.

const PS_NAMES = [ 'byway', 'itdoginfo-geoblock', 'itdoginfo-block', 'itdoginfo-subnets' ];
const PS_IT = 'https://raw.githubusercontent.com/itdoginfo/allow-domains/main/';
const PS_URL = {
	'byway': 'https://raw.githubusercontent.com/tomon-one/byway-lists/main/domains.lst',
	'itdoginfo-geoblock': PS_IT + 'Categories/geoblock.lst',
	'itdoginfo-block': PS_IT + 'Categories/block.lst',
};
// Подсети -- отдельным файлом: другой фильтр и потолок, другие потребители
// (набор nft, а не fakedns). У itdoginfo -- по сервисам, весь набор: решает
// человек, byway измеряет (замер 2026-09-05: ~21 млн адресов).
const PS_SUBURL = {
	'byway': [ 'https://raw.githubusercontent.com/tomon-one/byway-lists/main/subnets.lst' ],
	'itdoginfo-subnets': map([ 'telegram', 'meta', 'twitter', 'roblox', 'discord', 'google_meet', 'cloudflare',
	                           'cloudfront', 'digitalocean', 'hetzner', 'ovh' ],
	                         (n) => PS_IT + 'Subnets/IPv4/' + n + '.lst'),
};
const PS_ZAPHOSTS = '/opt/zapret/ipset/zapret-hosts-user.txt';

function ps_about(n) {
	if (n == 'byway') return _t('курируемый список byway: сервисы, недоступные из РФ и блокирующие её');
	if (n == 'itdoginfo-geoblock') return _t('itdoginfo: сервисы, которые сами закрываются от российских адресов');
	if (n == 'itdoginfo-block') return _t('itdoginfo: заблокированное в РФ. Внимание: встречается мусор');
	if (n == 'itdoginfo-subnets') return _t('itdoginfo: подсети для сервисов, которые работают не по именам. Весь их набор: Telegram, Meta, Twitter, Roblox, Discord, Google Meet и диапазоны хостеров Cloudflare, CloudFront, DigitalOcean, Hetzner, OVH. Вместе около 21 миллиона адресов -- byway скажет точную цифру при загрузке');
	return _t('свой адрес');
}

// Скачать список и подменить им прежний: 0 -- подменили, 1 -- скачанное не
// похоже на список (прежнее на месте), 2 -- не скачалось. Через прокси byway:
// домен источника может лежать в списке. Запись -- в сторону: ответ 200 с
// заглушкой провайдера стёр бы прежнюю копию.
function ps_fetch(urls, target, kind, name) {
	let dir = trim(run([ 'mktemp', '-d', '/tmp/byway-preset.XXXXXX' ]).out);
	if (dir === '') return 2;
	let all = dir + '/all', part = dir + '/part';
	fs.writefile(all, '');
	// Не скачался хоть один адрес -- отказ целиком: половина набора молча
	// теряет сервис.
	for (let u1 in urls) {
		if (nt_get([ '--max-time', '40', '--max-filesize', '8000000', '-o', part, u1 ]) != 0) {
			run([ 'rm', '-rf', dir ]);
			return 2;
		}
		// Перевод строки между файлами: последняя строка бывает без него и
		// слипается со следующей (5.28.192.0 + 21... = 215.28.192.0).
		let f = fs.open(all, 'a');
		f.write((fs.readfile(part) ?? '') + '\n');
		f.close();
		// Потолок суммы: --max-filesize стоит на каждый адрес, а их до 11.
		if (fs.stat(all).size > 33554432) {
			warnf('%s: источники дали больше 32 МБ — загрузка отменена, прежний список на месте', name);
			run([ 'rm', '-rf', dir ]);
			return 1;
		}
	}
	// Пробелы снимаются только по краям: вырезание внутри склеивало
	// hosts-формат в домен. Форма подсети -- та же, что у lj_items (элементы набора nft).
	let cap = kind == 'net' ? 20000 : 200000;
	let form = kind == 'net' ?
		'grep -E "^[0-9]{1,3}(\\.[0-9]{1,3}){3}(/[0-9]{1,2})?$"' :
		'grep -E "^[a-zA-Z0-9]([a-zA-Z0-9.-]*[a-zA-Z0-9])?$" | grep -E "\\.[a-zA-Z]+$|\\.xn--[a-zA-Z0-9-]+$"';
	let r = run([ 'sh', '-c', 'grep -vE "^[[:space:]]*(//|#|$)" "$1" | tr -d "\\r" | ' +
	              'sed -e "s/^[[:space:]]*//" -e "s/[[:space:]]*$//" | ' + form + ' | sort -u | ' +
	              'awk -v cap="$3" -v cf="$1.cnt" \'{ n++; if (n <= cap) print } END { print n+0 > cf }\' > "$2"',
	              'sh', all, target + '.new', '' + cap ]);
	if (r.code != 0) { run([ 'rm', '-rf', dir ]); fs.unlink(target + '.new'); return 2; }
	// Срез -- вслух; число -- от конвейера, в файле уже срезанное.
	let pre = trim(fs.readfile(all + '.cnt') ?? '0');
	pre = ltrim(pre, '0123456789') === '' && pre !== '' ? int(pre) : 0;
	run([ 'rm', '-rf', dir ]);
	if (pre > cap) {
		warnf('%s: записей %s, взяты первые %s — остальное отброшено', name, pre, cap);
		logf('пресет %s: %s записей, срез до %s', name, pre, cap);
	}
	// Порог -- четверть прежнего размера: усохший с полутора тысяч до трёх
	// список -- тоже заглушка.
	let nw = lj_count(target + '.new'), od = lj_count(target);
	// Конвейер посчитал строки до записи: в файле меньше -- запись оборвалась
	// нехваткой места, и обрезанный список встал бы на место полного (Ф9, п2-5).
	let wl = int(split(trim(run([ 'wc', '-l', target + '.new' ]).out), ' ')[0] ?? '0');
	if (wl < (pre < cap ? pre : cap)) {
		fs.unlink(target + '.new');
		warnf('%s: не записался целиком (на флеше нет места?) — прежняя копия оставлена', name);
		logf('пресет %s: запись оборвана, %s из %s', name, wl, pre < cap ? pre : cap);
		return 1;
	}
	if (nw == 0 || (od > 0 && nw * 4 < od)) {
		fs.unlink(target + '.new');
		warnf('%s: скачанное не похоже на список (%s записей, было %s) — прежняя копия оставлена', name, nw, od);
		logf('пресет %s: отказ, записей %s, было %s', name, nw, od);
		return 1;
	}
	fs.rename(target + '.new', target);
	return 0;
}

// Пересечение с хостлистом zapret (по суффиксу: оба движка матчат домен с
// поддоменами): число и первые найденные строки.
function ps_zap(file) {
	let st = fs.stat(file);
	if (!fs.stat(PS_ZAPHOSTS) || !st || !st.size) return [ 0, [] ];
	let r = run([ 'sh', '-c', 'd=$(mktemp -d /tmp/byway-zap.XXXXXX) || exit 1; ' +
	              'grep -vE "^[[:space:]]*(#|$)" "$1" | tr -d " \\t\\r" | sort -u > "$d/z"; sed "s/^/./" "$d/z" > "$d/s"; ' +
	              '{ grep -Fxf "$d/z" "$2"; grep -Ff "$d/s" "$2"; } | sort -u; rm -rf "$d"', 'sh', PS_ZAPHOSTS, file ]);
	let hit = [];
	for (let l in split(r.out, '\n')) if (l !== '') push(hit, l);
	return [ length(hit), slice(hit, 0, 8) ];
}

// Пины /etc/hosts внутри подсетей: пин ставят, чтобы адрес шёл мимо туннеля, а
// широкий диапазон набора делает обратное.
function ps_pins_in(file) {
	let st = fs.stat(file);
	if (!fs.stat('/etc/hosts') || !st || !st.size) return 0;
	let nets = [], f = fs.open(file, 'r'), l;
	while ((l = f.read('line')) != null && l !== '') {
		l = replace(l, /[ \t\n\r\x0b\x0c]/g, '');
		if (l === '' || substr(l, 0, 1) == '#' || substr(l, 0, 2) == '//') continue;
		let s = index(l, '/'), ip = s < 0 ? l : substr(l, 0, s);
		let n = st_ip_num(ip);
		if (n == null) continue;
		let pl = s < 0 ? 32 : g_lead_int(substr(l, s + 1));
		let span = 1 << (32 - (pl > 32 ? 32 : pl));
		push(nets, [ int(n / span), span ]);
	}
	f.close();
	let c = 0;
	for (let h in split(fs.readfile('/etc/hosts') ?? '', '\n')) {
		let x = split(trim(h), /[ \t]+/);
		if (substr(x[0] ?? '', 0, 1) == '#') continue;
		let v = st_ip_num(x[0] ?? '');
		if (v == null) continue;
		for (let n in nets) if (int(v / n[1]) == n[0]) { c++; break; }
	}
	return c;
}

function ps_hits(hits) { for (let h in hits) print('      ', h, '\n'); }

// Не скачалось (код 2): словами -- и для доменов, и для подсетей. Подсети
// молчали, и чисто подсетевой набор пропадал без причины (Ф9, п4-46).
function ps_fail(n, f) {
	let s = fs.stat(f);
	if (s && s.size) warnf('%s: не скачался, остаётся прежняя копия', n);
	else warnf('%s: не скачался, и прежней копии нет — список пуст', n);
}

// bw_uc presets: обновить подключённые наборы.
function cmd_presets() {
	let dir = getenv('BW_PRESETS');
	if (!fs.stat(dir)) fs.mkdir(dir, 0755);
	let any = false, fails = 0;
	let names = split(trim(u('preset')), /[ \t\n]+/);
	if (names[0] == '') names = [];
	for (let n in names) {
		// Пресет может быть чисто подсетевым: ругаться, только если нет ни
		// доменной, ни подсетевой половины.
		let url = PS_URL[n], su = PS_SUBURL[n];
		if (url == null && su == null) { warnf('неизвестный пресет: %s', n); continue; }
		let pf = dir + '/' + n + '.lst';
		if (url != null) {
			let fr = ps_fetch([ url ], pf, 'dom', n);
			if (fr == 2) ps_fail(n, pf);
			if (fr != 0) { fails++; continue; }
		}
		// Подсети -- вторым файлом; отказ не отменяет принятые домены.
		if (su != null) {
			let fr = ps_fetch(su, dir + '/' + n + '.sub', 'net', n);
			if (fr == 2) ps_fail(n + ' (' + _t('подсети') + ')', dir + '/' + n + '.sub');
			if (fr == 0) {
				sayf('%s: подсетей %s', n, lj_count(dir + '/' + n + '.sub'));
				g_net_warn(dir + '/' + n + '.sub');
				any = true;
			} else fails++;
		}
		if (url == null) continue;
		sayf('%s: %s записей', n, lj_count(pf));
		say('  ' + ps_about(n));
		// Пересечение с хостлистом zapret нарушает «домен ровно в одном месте»;
		// снаружи это сбои при входе в аккаунт.
		let z = ps_zap(pf);
		if (z[0] > 0) {
			warnf('  %s записей ЛЕЖАТ И В ХОСТЛИСТЕ ZAPRET — домен должен быть в одном месте:', z[0]);
			ps_hits(z[1]);
			warn('  иначе одна сессия разъедется на два выхода: это видно не отказом, а сбоями при входе в аккаунт');
		}
		any = true;
	}
	// Свой список сверяется тоже: домены добавляют руками именно в него.
	let z2 = ps_zap(getenv('BW_LISTS') + '/domains.lst');
	if (z2[0] > 0) {
		warnf('  свой список: %s записей пересекаются с хостлистом zapret', z2[0]);
		ps_hits(z2[1]);
		warn('  домен должен быть в одном месте: иначе одна сессия разъедется на два выхода');
	}
	let pinf = ps_pins_in(mg_path('subnets'));
	if (pinf > 0) {
		warnf('  пинов из /etc/hosts внутри подсетей byway: %s', pinf);
		warn('  их адреса уйдут в туннель, хотя пин ставят затем, чтобы шли мимо');
	}
	let pind = dr_pins(mg_path('domains'));
	if (pind > 0) {
		warnf('  пинов в /etc/hosts перебивают записи списка: %s', pind);
		warn('  dnsmasq ответит по пину, подставного адреса не будет — в туннель они НЕ пойдут');
		warn('  и запрет «не пускать мимо VPN» их не закроет: пин старше address=/домен/');
	}
	// Исходы: обновилось (молчим), ничего не подключено, не скачалось.
	// Отказ хоть одного -- код 1: панель и `list ready on` судят по коду (Ф9, п3-25).
	if (any) { if (fails) exit(1); return; }
	if (!length(names)) {
		say('ни одного готового списка не подключено');
		say('  что бывает:');
		for (let k in PS_NAMES) print(sprintf('    %-20s %s\n', k, ps_about(k)));
		say('  подключить: byway list ready on ИМЯ');
	} else {
		// Копии могло и не быть: фраза -- по факту (Ф9, п3-25).
		let have = false;
		for (let n in names)
			for (let e in [ '.lst', '.sub' ]) { let st = fs.stat(dir + '/' + n + e); if (st && st.size) have = true; }
		if (have) warn('ни один из подключённых списков не обновился — прежние копии остались на месте');
		else warn('ни один из подключённых списков не скачался, а копий нет — готовые списки пусты');
		exit(1);
	}
}

// Адрес подписки ведёт внутрь сети или на сам роутер -- выход словами. Подкоманду
// может звать роль панели, а curl идёт от root: петля и приватные диапазоны
// отсекаются до запроса и после переадресаций. «#» -- конец адреса: хост за
// ним брался как есть (Ф9, п1-16).
function sb_inside(url) {
	let h = pk_after(url, '://');
	h = pk_before(pk_before(pk_before(h, '/'), '?'), '#');
	h = pk_lastafter(h, '@');
	h = pk_before(h, ':');
	if (h == 'localhost' || substr(h, 0, 10) == 'localhost.' || substr(h, -10) == '.localhost')
		die('адрес подписки указывает на сам роутер');
	// Настоящий адрес, а не местный ответ: домен из списков byway dnsmasq
	// отдаёт подставным из пула, и подписка отвергалась как «внутрь сети».
	let ip = match(h, /[a-zA-Z]/) ? g_server_addr(h) : h;
	if (ip === '') dief('имя %s не разрешилось — стоит проверить адрес подписки и связь', h);
	if (match(ip, /^(127\.|0\.|10\.|192\.168\.|169\.254\.|198\.18\.|198\.19\.|172\.1[6-9]\.|172\.2[0-9]\.|172\.3[01]\.|100\.(6[4-9]|[7-9][0-9]|1[01][0-9]|12[0-7])\.)/))
		dief('адрес подписки ведёт внутрь сети (%s) — byway туда не ходит', ip);
	// Для curl --resolve: соединение -- на проверенный адрес, а не на тот,
	// что имя вернёт вторым запросом (Ф9, п4-8).
	let pm = match(pk_lastafter(pk_before(pk_before(pk_before(pk_after(url, '://'), '/'), '?'), '#'), '@'), /:([0-9]+)$/);
	return h + ':' + (pm ? pm[1] : '443') + ':' + ip;
}

// bw_uc sub: подписка (адрес -- в BW_SUB_URL, не аргументом: аргументы видны
// всем в /proc/*/cmdline) -> ключи построчно. Подписки обычно base64:
// раскодирует ucode; не раскодированное отдаётся как есть -- панель
// раскодирует сама, если в ответе нет «://».
// Адрес подписки для `byway sub` без довода: меню и `byway key sub`
// кладут его сюда, а не в аргументы -- те видны всем в /proc/*/cmdline (н1-12).
// /var/run -- каталог root: движок от byway подложить файл не может.
const PS_SUB_FILE = '/var/run/byway-sub.url';

function sb_keys(raw) {
	let keys = [], bad = 0;
	for (let l in split(raw, '\n')) {
		l = trim(l);
		// BOM в начале подписки: панель ключ брала, консоль теряла (Ф9, п4-68).
		if (substr(l, 0, 3) == '\xef\xbb\xbf') l = substr(l, 3);
		// Схема -- без учёта регистра: «VLESS://» клиенты пишут, и разбор его
		// берёт; список схем -- тот же, что в keys.uc (включая http).
		let m = match(l, /^([A-Za-z0-9+.-]+):\/\//);
		if (!m || index([ 'vless', 'vmess', 'trojan', 'ss', 'socks', 'hysteria2', 'hy2', 'wireguard', 'wg', 'http' ], lc(m[1])) < 0) continue;
		if (parse_key(l, '', '').fatal) { bad++; continue; }
		push(keys, l);
	}
	return { valid: keys, bad: bad };
}

function cmd_sub() {
	let url = getenv('BW_SUB_URL') ?? '';
	let file = getenv('BW_SUB_FILE');
	if (url === '') {
		url = trim(fs.readfile(file ?? PS_SUB_FILE) ?? '');
		fs.unlink(file ?? PS_SUB_FILE);
	}
	if (url === '') die('byway sub <адрес подписки>');
	// Открытый HTTP правится на лету: подложенный ключ выиграл бы по задержке.
	if (substr(url, 0, 7) == 'http://')
		die('подписка по http:// не принимается: ключи в ней может подменить кто угодно на пути — нужен https://');
	if (substr(url, 0, 8) != 'https://') die('это не адрес подписки: ожидается https://');
	// Подкоманду может звать роль панели, а curl идёт от root: петля и
	// приватные диапазоны отсекаются до запроса. IPv6-литерал не разбирается.
	if (index(url, '://[') >= 0 || index(url, '@[') >= 0)
		die('адрес подписки с IPv6-литералом не поддерживается — нужно имя или IPv4');
	let px = u('local_proxy_port') || '1603', raw = null;
	// Переадресации -- руками, до трёх: каждая проверяется ДО запроса (прежде
	// curl -L сходил бы внутрь сети, а проверка шла после), и только на
	// https: на http:// ключи подменил бы кто угодно на пути (Ф9, п2-29, п4-8).
	for (let hop = 0; raw == null; hop++) {
		if (hop > 3) die('подписка: больше трёх переадресаций — стоит проверить адрес');
		if (substr(url, 0, 8) != 'https://') die('подписка переадресует не на https:// — не принимается');
		if (index(url, '://[') >= 0 || index(url, '@[') >= 0)
			die('адрес подписки с IPv6-литералом не поддерживается — нужно имя или IPv4');
		let rs = sb_inside(url);
		// Адрес -- в файл конфига curl (600), не в командную строку.
		let cfg = trim(run([ 'mktemp', '/tmp/byway-sub.XXXXXX' ]).out);
		if (cfg === '') die('подписка не скачалась: стоит проверить адрес и связь');
		fs.chmod(cfg, 0600);
		fs.writefile(cfg, 'url = "' + replace(url, /[\\"]/g, (c) => '\\' + c) + '"\n');
		let opts = [ 'curl', '-fsS', '--max-time', '25', '--max-filesize', '4194304', '-A', 'Mozilla/5.0',
		             '-w', '\n@@bw-url@@%{http_code} %{redirect_url}' ];
		let r = run([ ...opts, '--proxy', 'http://127.0.0.1:' + px, '--config', cfg ]);
		if (r.code != 0) r = run([ ...opts, '--resolve', rs, '--config', cfg ]);
		fs.unlink(cfg);
		// Код, а не пустой вывод: оборванная загрузка (время, нехватка байтов
		// против Content-Length, предел размера) отдаёт часть тела, и она
		// принималась за полный список (Ф9, п2-24).
		if (r.code == 28) die('подписка не скачалась за 25 секунд — стоит проверить адрес и связь');
		if (r.code == 63) die('подписка больше 4 МБ — byway такую не берёт');
		if (r.code != 0) dief('подписка не скачалась (curl %s) — стоит проверить адрес и связь', r.code);
		let w = rpos(r.out, '\n@@bw-url@@');
		let tail = w < 0 ? '' : trim(substr(r.out, w + 11));
		let sp = index(tail, ' '), code = sp < 0 ? tail : substr(tail, 0, sp), next = sp < 0 ? '' : trim(substr(tail, sp + 1));
		if (substr(code, 0, 1) == '3' && next !== '') { url = next; continue; }
		raw = w < 0 ? r.out : substr(r.out, 0, w);
	}
	// Как $(…) в shell: хвостовые переводы строки срезаны.
	raw = rtrim(raw, '\n');
	if (raw === '') die('подписка пустая — стоит проверить адрес');
	if (index(raw, '://') < 0) {
		let s = replace(raw, /[\r\n\t ]/g, '');
		s = replace(replace(s, '_', '/'), '-', '+');
		if (length(s) % 4 == 2) s += '==';
		else if (length(s) % 4 == 3) s += '=';
		let d = rtrim(b64dec(s) ?? '', '\n');
		if (index(d, '://') >= 0) raw = d;
	}
	// Чужой ответ -- в терминал без управляющих знаков, кроме перевода строки и
	// табуляции: CSI и OSC из тела подписки исполнял терминал (Ф9, п2-30, прогон 5).
	raw = replace(raw, /[\x01-\x08\x0b-\x0c\x0e-\x1f\x7f]/g, '');
	if (file != null) {
		let parsed = sb_keys(raw);
		if (!length(parsed.valid)) die('ключей в подписке не нашлось — настройки не изменены');
		raw = join('\n', parsed.valid);
	}
	print(raw, '\n');
}
