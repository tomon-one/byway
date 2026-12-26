// Правила nftables: перехват и запрет при отказе туннеля.
// Применение правил, маршрута и DNS — в plumb.uc.

const PL_TABLE = 'byway';
const PL_BTABLE = 'byway_block';

// Приватное и зарезервированное. 198.18.0.0/15 (пул fakeip) сюда не входит:
// общий return съел бы пул. Дословно списки не совпадают и не должны:
// g_pool_sane проверяет ПЕРЕСЕЧЕНИЕ с 224/3, а правило движка (G.privnets)
// добавляет пул и IPv6. Общая часть -- 10/8, 100.64/10, 127/8, 169.254/16,
// 172.16/12, 192.168/16, 224/4, 240/4: менять вместе.
const PL_RESERVED = '0.0.0.0/8, 10.0.0.0/8, 127.0.0.0/8, 169.254.0.0/16, 172.16.0.0/12, 192.168.0.0/16, 100.64.0.0/10, 224.0.0.0/4, 240.0.0.0/4';
// fc00::/7 входит, хотя пул v6 внутри него: правило пула стоит в цепочке
// выше. Без него в режиме «всё через VPN» домашний NAS на fd00:: ушёл бы в
// туннель.
const PL_RESERVED6 = '::1/128, ::/128, ::ffff:0:0/96, fe80::/10, ff00::/8, fc00::/7';

function pl_where() { return _t('правил nft'); }

// Строки вывода без последнего перевода строки; пустой вывод -- пусто.
function pl_lines(s) {
	s = rtrim(s ?? '', '\n');
	return s === '' ? [] : split(s, '\n');
}

// Слова строки без пустых.
function pl_words(s) { return filter(split(s, /[ \t\n]+/), (w) => w !== ''); }

// Действующая метка (pl_mark): как печатает ip rule show -- строчными, без
// ведущих нулей. loud -- жаловаться на негодную настройку.
function pl_mark(loud) {
	if (!loud) return st_mark();
	let m = g_val_or('mark', u('mark'), /^0x[0-9a-fA-F]{1,8}$/, '0x100000', pl_where());
	if (hex(substr(m, 2)) == 0) {
		warnf('настройка %s = «%s» не годится для %s, взято %s', 'mark', m, pl_where(), '0x100000');
		m = '0x100000';
	}
	return sprintf('0x%x', hex(substr(m, 2)));
}

// Мосты (pl_ifs): имена через пробел.
function pl_ifs(loud) {
	let re = /^[A-Za-z0-9._-]+( [A-Za-z0-9._-]+)*$/, v = u('interface');
	if (loud) return g_val_or('interface', v, re, 'br-lan', pl_where());
	return (v === '' || match(v, /[\x01-\x1f\x7f]/) || !match(v, re)) ? 'br-lan' : v;
}

// "a", "b" для набора nft.
function pl_iflist(ifs) { return join(', ', map(split(ifs, ' '), (i) => '"' + i + '"')); }

// Метка на исходящих сокетах движка (sockopt.mark), не та же, что у обвязки.
// Цепочка output ловит по адресу назначения, а движок на том же хосте: пакет,
// не восстановленный в домен, заворачивался бы обратно. Бит другой, чем у
// mark: ip rule ловит по маске любую метку с ним. Итог -- { s: как в
// настройке, n: числом }; quiet -- без жалоб (сборка конфига).
// Прежде жалобы шли в тот же вывод, что и число, и попадали в набор nft:
// ядро отвергало всю таблицу (стенд глушил warnf и этого не видел).
function pl_self_mark(quiet) {
	let s = u('self_mark'), re = /^(0[xX][0-9a-fA-F]{1,8}|[0-9]{1,10})$/;
	if (quiet) {
		if (s === '' || match(s, /[\x01-\x1f\x7f]/) || !match(s, re)) s = '0x400000';
	} else {
		s = g_val_or('self_mark', s, re, '0x400000', pl_where());
	}
	let n = pl_num(s);
	if (n == null || n > 4294967295 || n <= 0) {
		// Причина -- своя: 0 и «09» (ведущий ноль -- восьмеричное) в 32 бита
		// влезают, они просто не годятся (Ф9, п4-12).
		if (!quiet) {
			if (n == null) warnf('self_mark %s -- не число (ведущий ноль читается восьмеричным) -- взято умолчание 0x400000', s);
			else if (n <= 0) warnf('self_mark 0 не годится: метки у сокетов движка не будет -- взято умолчание 0x400000');
			else warnf('self_mark %s не влезает в 32 бита -- взято умолчание 0x400000', s);
		}
		s = '0x400000';
		n = 0x400000;
	}
	// Бит пересекается с mark: пакеты движка ушли бы в таблицу 100 на петлю,
	// а все проверки зелёные (проба отвечает от локального fakedns).
	let mk = pl_mark(false);
	if (n & hex(substr(mk, 2))) {
		s = '0x400000';
		n = 0x400000;
		if (n & hex(substr(mk, 2))) { s = '0x800000'; n = 0x800000; }
		if (!quiet) warnf('self_mark пересекается битами с mark %s -- взято %s', mk, s);
	}
	return { s: s, n: n };
}

// bw_uc selfmark: метка числом для конфига движка (sockopt.mark).
function cmd_selfmark() { print(pl_self_mark(true).n); }

// pid движка (st_xray_pid); BW_EPID -- подставной для стенда правил.
function pl_xray_pid() { return getenv('BW_EPID') ?? st_xray_pid(); }

// Склейки списков (uc/merge.uc); BW_SUBNETS и BW_MERGED -- подставные для
// стенда правил.
function pl_subs() { return getenv('BW_SUBNETS') ?? mg_path('subnets'); }
function pl_doms() { return getenv('BW_MERGED') ?? mg_path('domains'); }

// ── наборы адресов ────────────────────────────────────────────────────────
// Мерка адресов -- lj_v4_ok и lj_v6_ok (uc/lists.uc), одна со сборкой.
// Пробелы внутри строки прежде вырезались («1.2.3.4 /24» -- 1.2.3.4/24), а
// сборка такую строку отбрасывала: подсеть была в перехвате и не была в
// конфиге (Ф9, п4-11). Теперь снимаются только по краям, как у сборки.

// Элементы наборов из файла списка: v4 и v6 через запятую; отвергнутое -- в
// bad4/bad6 (это IPv6 -- не порча для v4, и наоборот). Пропускается только
// адрес или сеть своего семейства: одна чужая строка отвергалась ядром
// вместе со всем набором.
function pl_elements(file) {
	let r = { v4: [], v6: [], bad4: [], bad6: [] };
	let f = fs.open(file, 'r'), l;
	if (!f) return r;
	while ((l = f.read('line')) != null && l !== '') {
		l = trim(l, WS);
		if (l === '' || substr(l, 0, 1) == '#' || substr(l, 0, 2) == '//') continue;
		if (index(l, ':') < 0) push(lj_v4_ok(l, true) ? r.v4 : r.bad4, l);
		else push(lj_v6_ok(l) ? r.v6 : r.bad6, l);
	}
	f.close();
	return r;
}

// Отвергнутые строки -- в список отброшенных, byway называет их при сборке.
function pl_bad(lines) {
	let b = getenv('BW_BADLIST');
	if (!b || !length(lines)) return;
	let f = fs.open(b, 'a');
	if (f) { f.write(join('\n', lines) + '\n'); f.close(); }
}

// Адреса серверов VPN из собранного конфига (IPv4): литералы, dns.hosts
// (DNS туннелем) и закрепления /etc/hosts -- без запросов в сеть. Программам
// роутера они идут мимо метки: адрес сервера в подсетях списка увёл бы в
// туннель пробы связи с ним самим (health, probe).
function pl_v4_ok(a) { return lj_v4_ok(a, false); }
function pl_vpn_ips() {
	let c = null;
	try { c = json(fs.readfile(getenv('BW_OUT') ?? '') ?? 'null'); } catch (e) { c = null; }
	if (type(c) != 'object') return [];
	let names = [], ips = [];
	for (let o in c.outbounds ?? []) {
		let st = o.settings ?? {};
		for (let v in [ ...(st.vnext ?? []), ...(st.servers ?? []), st ])
			if (type(v?.address) == 'string') push(names, v.address);
		for (let pe in st.peers ?? [])
			if (type(pe?.endpoint) == 'string') push(names, substr(pe.endpoint, 0, rpos(pe.endpoint, ':')));
	}
	let hosts = c.dns?.hosts ?? {}, pins = {};
	for (let l in pl_lines(fs.readfile('/etc/hosts'))) {
		let w = pl_words(l);
		if (length(w) < 2 || substr(w[0], 0, 1) == '#' || !pl_v4_ok(w[0])) continue;
		for (let i = 1; i < length(w); i++) pins[w[i]] ??= w[0];
	}
	for (let n in names) {
		let a = pl_v4_ok(n) ? n : (type(hosts[n]) == 'string' ? hosts[n] : (type(hosts[n]) == 'array' ? hosts[n][0] : pins[n]));
		if (a && pl_v4_ok(a) && index(ips, a) < 0) push(ips, a);
	}
	return ips;
}

function pl_vpn_devices(nets) {
	return '\n\tset vpn_devices {\n\t\ttype ipv4_addr\n\t\tflags interval\n\t\tauto-merge\n\t\telements = { ' + nets + ' }\n\t}';
}

// ── набор правил перехвата ────────────────────────────────────────────────
// Трафик доверенных мостов к пулу fakeip и подсетям списка уходит в
// tproxy-вход Xray, остальное не трогается. Своя таблица, а не правила в fw4:
// откат -- `nft delete table inet byway`; перезагрузка firewall её не трогает,
// а `firewall stop` сносит все таблицы (её поднимает сторож).
// `tproxy ip to :порт` без адреса: форма с 127.0.0.1 требует route_localnet=1.
// Метка ставится через `or`: троттлинг метит трафик 0x2, присваивание затёрло
// бы её; ip rule поэтому сверяет по маске.
function pl_ruleset() {
	let pool = st_pool(), mark = pl_mark(true);
	let port = g_val_or('tproxy_port', u('tproxy_port'), /^[1-9][0-9]{0,4}$/, '1602', pl_where());
	// Та же мерка, что у сборки: порт 0 давал «tproxy to :0» (Ф9, п3-17).
	if (!g_port_ok(port)) port = '1602';
	let ifl = pl_iflist(pl_ifs(true));
	let el = pl_elements(pl_subs());
	pl_bad(el.bad4);
	pl_bad(el.bad6);
	let nets = join(', ', el.v4), nets6 = join(', ', el.v6);
	let pool6 = g_pool6(G_POOL6_DEF, pl_where());
	let v6 = pl_v6on(), all = u('list_mode') == 'all';
	let devices = all ? '' : join(', ', lj_devices(false).vpn);
	let device = 'iifname { ' + ifl + ' } ip saddr @vpn_devices fib daddr type != local ' +
		'fib daddr oifname != { ' + ifl + ' } meta l4proto { tcp, udp } ';
	let lport = g_val_or('local_proxy_port', u('local_proxy_port'), /^[0-9]{1,5}$/, '1603', pl_where());
	if (!g_port_ok(lport)) lport = '1603';
	// Та же мерка, что у сборки: 53 занят DNS-входом, совпадение с прокси —
	// два сокета на один порт (аудит 0.4.3).
	if (!g_tp_sane(port, lport)) port = (lport == '1602') ? '1604' : '1602';
	let dport = g_direct_port(port, lport);
	let tp4 = 'counter tproxy ip to :' + port + ' meta mark set meta mark or ' + mark + ' accept';
	let tp6 = 'counter tproxy ip6 to :' + port + ' meta mark set meta mark or ' + mark + ' accept';
	let sm = null;

	// IPv6 -- в той же таблице inet. Пул fc00::/18 лежит внутри fc00::/7 (он в
	// privnets6), поэтому правило пула выше отсечки приватного. Две отсечки по
	// fib: глобального префикса роутера в privnets6 нет (выдаёт провайдер).
	let v6sets = '', v6pre = '', v6catch = '';
	if (v6) {
		v6sets = '\n\tset fakeip6 {\n\t\ttype ipv6_addr\n\t\tflags interval\n\t\telements = { ' + pool6 + ' }\n\t}' +
			'\n\tset privnets6 {\n\t\ttype ipv6_addr\n\t\tflags interval\n\t\telements = { ' + PL_RESERVED6 + ' }\n\t}' +
			'\n\tset subnets6 {\n\t\ttype ipv6_addr\n\t\tflags interval\n\t\tauto-merge\n\t\t' +
			(nets6 !== '' ? 'elements = { ' + nets6 + ' }' : '') + '\n\t}';
		v6pre = '\n\t\tip6 daddr @fakeip6 meta l4proto { tcp, udp } ' + tp6 +
			'\n\t\tip6 daddr @fakeip6 counter drop' +
			'\n\t\tip6 daddr @privnets6 return' +
			'\n\t\tmeta nfproto ipv6 fib daddr . iif type { local, broadcast, multicast } return' +
			'\n\t\tmeta nfproto ipv6 fib daddr oifname { ' + ifl + ' } return';
	}

	// Свои адреса роутера движку закрыты (Д-3, 2026-10-04): гость через имя,
	// разрешённое в публичный адрес WAN или глобальный v6, доходил до служб
	// роутера на 0.0.0.0. Движок узнаём по uid процесса (не от root), иначе по
	// self_mark (её ставит direct при router_via_vpn=1 и у движка от root:
	// прежде от root без router_via_vpn запрета не было, Ф9, п1-17). Петля и порт 53 вне
	// правила: Go-резолвер движка ходит на 127.0.0.1 за адресом сервера.
	let eng = '', pid = pl_xray_pid();
	let euid = pid !== '' ? match(fs.readfile('/proc/' + pid + '/status') ?? '', /\nUid:[ \t]+([0-9]+)/) : null;
	if (euid && euid[1] != '0') eng = 'meta skuid ' + euid[1];
	else if (u('router_via_vpn') == '1' || euid) { sm ??= pl_self_mark(false); eng = 'meta mark ' + sm.s; }
	let localchain = '';
	if (eng !== '')
		localchain = '\n\tchain engine_local {\n\t\ttype filter hook output priority filter; policy accept;' +
			'\n\t\t' + eng + ' ct state new meta nfproto ipv4 ip daddr != 127.0.0.0/8 meta l4proto { tcp, udp } th dport != 53 fib daddr type local counter reject' +
			'\n\t\t' + eng + ' ct state new meta nfproto ipv6 ip6 daddr != ::1 meta l4proto { tcp, udp } th dport != 53 fib daddr type local counter reject\n\t}';

	// Программы самого роутера (router_via_vpn): в tproxy вход есть только из
	// prerouting, поэтому пакет к пулу и подсетям метится в output, правило
	// fwmark уводит его на петлю, и с lo он приходит в prerouting к тому же
	// tproxy -- TCP и UDP. Свой трафик движка -- мимо, первым: иначе петля
	// (2026-09-07: 1444 витка, лимит файлов, лёг весь перехват). Движок -- по
	// uid и по метке сокетов; подсети -- только когда движок узнаётся по uid:
	// у движка от root со своим конфигом метки может не быть, а адрес его
	// сервера -- оказаться в подсетях списка. Приоритет числом (-150 = mangle).
	let rchain = '', rlo = false;
	if (u('router_via_vpn') == '1') {
		sm ??= pl_self_mark(false);
		let byuid = euid && euid[1] != '0', mk = 'counter meta mark set meta mark or ' + mark, vips = pl_vpn_ips();
		rchain = '\n\tchain output {\n\t\ttype route hook output priority -150; policy accept;' +
			(byuid ? '\n\t\tmeta skuid ' + euid[1] + ' return' : '') +
			'\n\t\tmeta mark & ' + sm.s + ' == ' + sm.s + ' return' +
			'\n\t\tip daddr @privnets return' +
			(length(vips) ? '\n\t\tip daddr { ' + join(', ', vips) + ' } return' : '') +
			'\n\t\tip daddr @fakeip meta l4proto { tcp, udp } ' + mk +
			(byuid ? '\n\t\tip daddr @subnets meta l4proto { tcp, udp } ' + mk : '') +
			(v6 ? '\n\t\tip6 daddr @fakeip6 meta l4proto { tcp, udp } ' + mk : '') +
			(v6 && byuid ? '\n\t\tip6 daddr @subnets6 meta l4proto { tcp, udp } ' + mk : '') + '\n\t}';
		rlo = true;
	}

	// Режим списков: пул и подсети. «Всё через VPN»: всё, что дошло сюда,
	// -- приватное и адреса роутера отсечены выше. Семейство у tproxy явное.
	let lcatch;
	if (all) {
		lcatch = 'meta nfproto ipv4 meta l4proto { tcp, udp } ' + tp4;
		if (v6) v6catch = '\n\t\tmeta nfproto ipv6 meta l4proto { tcp, udp } ' + tp6;
	} else {
		lcatch = 'ip daddr @fakeip meta l4proto { tcp, udp } ' + tp4 +
			'\n\t\tip daddr @subnets meta l4proto { tcp, udp } ' + tp4;
		if (devices !== '') lcatch += '\n\t\t' + device + tp4;
		if (v6) v6catch = '\n\t\tip6 daddr @subnets6 meta l4proto { tcp, udp } ' + tp6;
	}
	// Не завернулось -- брось: tproxy без слушающего сокета (движок упал)
	// пакет пропускает дальше, и тот уходил в WAN напрямую. Пул наружу не
	// нужен никогда; подсети и «всё через VPN» -- только при «Не пускать».
	let miss = '\n\t\tip daddr @fakeip counter drop';
	if (u('on_failure') != 'open') {
		if (all) {
			miss += '\n\t\tmeta nfproto ipv4 meta l4proto { tcp, udp } counter drop';
			if (v6) miss += '\n\t\tmeta nfproto ipv6 meta l4proto { tcp, udp } counter drop';
		} else {
			miss += '\n\t\tip daddr @subnets meta l4proto { tcp, udp } counter drop';
			if (devices !== '') miss += '\n\t\t' + device + 'counter drop';
			if (v6) miss += '\n\t\tip6 daddr @subnets6 meta l4proto { tcp, udp } counter drop';
		}
	}
	// block_quic (пусто = включено): ключи поверх TCP везут UDP внутри TCP, и
	// QUIC там висит молча (Discord 2026-10-01); reject переводит клиента на
	// HTTP/2. В input по метке (в prerouting reject нельзя), только Initial
	// QUIC v1/v2. Синтаксис принят nftables 1.0.2.
	// iifname -- чтобы отказ не бил по сетям вне перехвата: их UDP/443 идёт
	// «напрямую», а метку ставит та же цепочка (аудит 0.4.3). lo в списке:
	// трафик самого роутера при router_via_vpn приходит с него.
	let quic = u('block_quic') != '0' ?
		'\n\t\tiifname { "lo", ' + ifl + ' } meta mark & ' + mark + ' == ' + mark + ' udp dport 443 @th,64,8 & 0xc0 == 0xc0 @th,72,32 { 0x00000001, 0x6b3343cf } counter reject' : '';

	// Сети вне interface (Ф9, п1-18): dnsmasq один на все мосты и отдаёт им
	// подставные адреса списка, а перехвата у них нет -- сайты списка у них
	// не открывались вовсе. Теперь -- на вход «напрямую»: движок возвращает
	// имя и идёт без туннеля. Только с частных адресов: из WAN пул не нужен
	// (у v6 -- ULA и link-local, н1-25; клиент с глобальным адресом получит
	// отказ по v6 и уйдёт на v4 -- тот же вход).
	// Не завернулось (движок упал) -- брось: пул наружу не нужен никогда.
	let others = 'iifname != { "lo", ' + ifl + ' }';
	let direct = '\t\t' + others + ' ip saddr @privnets ip daddr @fakeip meta l4proto { tcp, udp } counter tproxy ip to :' + dport +
		' meta mark set meta mark or ' + mark + ' accept\n' +
		(v6 ? '\t\t' + others + ' ip6 saddr { fc00::/7, fe80::/10 } ip6 daddr @fakeip6 meta l4proto { tcp, udp } counter tproxy ip6 to :' + dport +
		       ' meta mark set meta mark or ' + mark + ' accept\n' : '') +
		'\t\t' + others + ' ip daddr @fakeip counter drop\n' +
		(v6 ? '\t\t' + others + ' ip6 daddr @fakeip6 counter drop\n' : '');

	// Прелюдия table/delete: `nft -f` доливает в существующую таблицу (и
	// `nft -c` давал «interval overlaps» на сужении пула); снятие и укладка --
	// одна транзакция. `elements = {  }` -- синтаксическая ошибка, набор без
	// элементов nft принимает. Имя набора -- privnets, НЕ reserved: у nftables
	// 1.0.2 это ключевое слово, и таблица отвергается целиком (2026-09-07).
	// После DNAT fw4 (-100): иначе при перенаправлении внешнего DNS на роутер
	// Xray открывает ответный UDP-сокет на LAN:53 и забирает запросы dnsmasq.
	// Число вместо имени dstnat для nftables 1.0.2.
	// Порядок prerouting: приватное и адреса роутера -- первым return (иначе
	// пакет самому роутеру на порт tproxy получал метку, и гостевая зона с
	// input REJECT переставала держать гостя), потом короткое замыкание по
	// прозрачному сокету.
	// Вход tproxy слушает 0.0.0.0 (tproxy не переписывает адрес назначения),
	// и порт закрыт в input по dport: перехваченный трафик приходит туда с
	// исходным портом назначения, правило бьёт только по прямым обращениям.
	return 'table inet ' + PL_TABLE + '\ndelete table inet ' + PL_TABLE + '\ntable inet ' + PL_TABLE + ' {\n' +
		'\tset fakeip {\n\t\ttype ipv4_addr\n\t\tflags interval\n\t\telements = { ' + pool + ' }\n\t}\n' +
		'\tset privnets {\n\t\ttype ipv4_addr\n\t\tflags interval\n\t\telements = { ' + PL_RESERVED + ' }\n\t}\n' +
		'\tset subnets {\n\t\ttype ipv4_addr\n\t\tflags interval\n\t\tauto-merge\n\t\t' +
		(nets !== '' ? 'elements = { ' + nets + ' }' : '') + '\n\t}' + v6sets +
			(devices !== '' ? pl_vpn_devices(devices) : '') + '\n' +
		'\tchain prerouting {\n\t\ttype filter hook prerouting priority -99; policy accept;\n' +
		(rlo ? '\t\tiif lo meta mark & ' + mark + ' != ' + mark + ' return\n' : '') + direct +
		(rlo ? '\t\tiifname != { "lo", ' + ifl + ' } return\n' :
		       '\t\tiifname != { ' + ifl + ' } return\n') +
		'\t\tip daddr @privnets return' + v6pre + '\n' +
		'\t\tmeta l4proto { tcp, udp } socket transparent 1 meta mark set meta mark or ' + mark + ' accept\n' +
		'\t\t' + lcatch + v6catch + miss + '\n\t}\n' +
		'\tchain input {\n\t\ttype filter hook input priority filter - 10; policy accept;\n' +
		'\t\tiif lo return' + quic + '\n' +
		'\t\tmeta l4proto { tcp, udp } th dport { ' + port + ', ' + dport + ' } counter drop\n\t}\n' +
		rchain + localchain + '\n}\n';
}

// bw_uc nft: набор правил, не применяя (byway nft; стенд nft-check.sh).
// Жалобы -- в stderr: вывод отдают прямо в `nft -f`.
function cmd_nft() {
	WARN_ERR = fs.stderr;
	print(pl_ruleset());
}

// bw_uc nftsig: дешёвый слепок обвязки для init-скрипта -- входные данные
// правил без сборки (суммы файлов подсетей). block_quic и on_failure живут
// только в правилах nft: без них reload не видел смены.
function cmd_nftsig() {
	if (u('list_mode') != 'all') {
		let devices = lj_devices(false).vpn;
		if (length(devices)) print(join(',', devices), '|');
	}
	let f = [ getenv('BW_LISTS') + '/subnets.lst' ];
	for (let p in split(trim(u('preset')), /[ \t\n]+/))
		if (p !== '') push(f, getenv('BW_PRESETS') + '/' + p + '.sub');
	print(join('|', map([ 'fakeip_pool', 'mark', 'tproxy_port', 'interface', 'list_mode', 'block_quic', 'on_failure', 'router_via_vpn' ], u)), '|');
	print(run([ 'sh', '-c', 'md5sum "$@" 2>/dev/null | cut -d" " -f1 | md5sum | cut -d" " -f1', 'sh', ...f ]).out);
}

// Режим «всё через VPN» -- отдельным правилом, не выжимкой из списков (они в
// нём пусты). К forward, не к output: движок должен достучаться до ноды, LuCI
// и ssh идут через input. Цепочка `forward`, не `fwd`: fwd зарезервировано.
function pl_block_all(ifl) {
	return 'table inet ' + PL_BTABLE + '\ndelete table inet ' + PL_BTABLE + '\ntable inet ' + PL_BTABLE + ' {\n' +
		'\tset privnets {\n\t\ttype ipv4_addr\n\t\tflags interval\n\t\telements = { ' + PL_RESERVED + ' }\n\t}\n' +
		'\tchain forward {\n\t\ttype filter hook forward priority filter - 5; policy accept;\n' +
		'\t\tiifname != { ' + ifl + ' } return\n\t\toifname { ' + ifl + ' } return\n' +
		'\t\tip daddr @privnets return\n\t\tcounter reject\n\t}\n}\n';
}

// Подсети v4 и v6 (v6 -- только при заворачивании IPv6: иначе их трафик и не
// перехватывается). Пусто -- закрывать подсети нечем.
function pl_block_lists(ifl, nets, nets6, devices) {
	let sets = '', rules = '';
	if (nets !== '') {
		sets += '\n\tset blocked {\n\t\ttype ipv4_addr\n\t\tflags interval\n\t\tauto-merge\n\t\telements = { ' + nets + ' }\n\t}';
		rules += '\n\t\tip daddr @blocked counter reject';
	}
	if (nets6 !== '') {
		sets += '\n\tset blocked6 {\n\t\ttype ipv6_addr\n\t\tflags interval\n\t\tauto-merge\n\t\telements = { ' + nets6 + ' }\n\t}';
		rules += '\n\t\tip6 daddr @blocked6 counter reject';
	}
	if (devices !== '') {
		sets += pl_vpn_devices(devices) + '\n\tset privnets {\n\t\ttype ipv4_addr\n\t\tflags interval\n\t\telements = { ' + PL_RESERVED + ' }\n\t}';
		rules += '\n\t\tip saddr @vpn_devices ip daddr != @privnets oifname != { ' + ifl + ' } meta l4proto { tcp, udp } counter reject';
	}
	if (sets === '') return null;
	return 'table inet ' + PL_BTABLE + '\ndelete table inet ' + PL_BTABLE + '\ntable inet ' + PL_BTABLE + ' {' + sets + '\n' +
		'\tchain forward {\n\t\ttype filter hook forward priority filter - 5; policy accept;\n' +
		'\t\tiifname != { ' + ifl + ' } return' + rules + '\n\t}\n}\n';
}
