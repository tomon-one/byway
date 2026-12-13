// dnsmasq и byway: каталог добавок экземпляра @dnsmasq[0] и файл, которым
// резолвер уводится на DNS-вход Xray (byway-dns.conf). UCI dnsmasq byway не
// трогает (с 0.4.0): «Сохранить» на странице DHCP в LuCI закрепляла во флеше
// прежнюю правку UCI, и при мёртвом движке дом оставался без DNS.

const DM_DNS = 'byway-dns.conf';
const DM_BLOCK = 'byway-block.conf';

// Каталоги добавок ВСЕХ экземпляров dnsmasq: у второго свой confdir, и файлы
// byway обязаны лежать в каждом — иначе домены списка через него резолвятся
// мимо туннеля (аудит 0.4.3; проверено на 25.12.5: второй экземпляр отдал
// настоящий адрес, первый — подставной).
function dm_dirs() {
	let o = getenv('BW_CONFDIR');
	if (o != null) return o !== '' ? [ o ] : [];
	// Все файлы экземпляров: /var/etc/dnsmasq.conf.<секция> у каждого свой.
	let fl = sort(filter(fs.lsdir('/var/etc') ?? [],
		(f) => f == 'dnsmasq.conf' || substr(f, 0, 13) == 'dnsmasq.conf.'));
	let r = [];
	for (let f in fl)
		for (let l in split(fs.readfile('/var/etc/' + f) ?? '', '\n')) {
			if (substr(l, 0, 9) != 'conf-dir=') continue;
			let d = split(substr(l, 9), ',')[0];
			if (d !== '' && fs.stat(d)?.type == 'directory' && index(r, d) < 0) push(r, d);
			break;
		}
	return r;
}

// Каталог первого экземпляра: по нему проверяют «наш ли резолвер».
function dm_confdir() {
	let r = dm_dirs();
	return length(r) ? r[0] : '';
}

// Путь к файлу byway в каталоге добавок; каталога нет -- пусто.
function dm_file(name) {
	let d = dm_confdir();
	return d !== '' ? d + '/' + name : '';
}

// Серверы из файла byway (server=…) по порядку; файла нет -- пусто.
function dm_servers() {
	let f = dm_file(DM_DNS), r = [];
	if (f === '') return r;
	for (let l in split(fs.readfile(f) ?? '', '\n'))
		if (substr(l, 0, 7) == 'server=') push(r, substr(l, 7));
	return r;
}

// Свои апстримы человека в UCI (не доменные записи server=/дом/адрес и не
// адрес byway): файлом их не отключить, и dnsmasq шлёт им часть запросов --
// домены списка получают настоящий адрес через раз.
function dm_foreign(own) {
	let r = [];
	for (let s in split(rtrim(run([ 'uci', '-q', 'get', 'dhcp.@dnsmasq[0].server' ]).out, '\n'), /[ \t\n]+/))
		if (s !== '' && substr(s, 0, 1) != '/' && s != own) push(r, s);
	return r;
}
