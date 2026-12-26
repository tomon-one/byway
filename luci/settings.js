'use strict';
'require view';
'require form';
'require fs';
'require ui';
'require uci';
'require byway.lang as lang';
'require network';
'require byway.ui as bwui';

/* Заголовок вкладки: «имя роутера | byway». LuCI ставит «имя — Раздел»,
   и при нескольких открытых вкладках их не различить. Имя запоминаем при
   первом заходе: повторный render иначе съел бы его. */
/* Короткое имя для перевода. Строки в коде остаются русскими и служат
   ключом словаря: пропущенный перевод выводится по-русски. */
var _ = function (s) { return lang.tr(s); };

var HOSTNAME = null;
function setTitle() {
	if (HOSTNAME === null)
		HOSTNAME = (document.title.split(/\s[-|—]\s/)[0] || '').trim();
	document.title = (HOSTNAME ? HOSTNAME + ' | ' : '') + 'byway';
	lang.tabs();
}


/* Настройки. Только то, что помогает, когда что-то не работает прямо
   сейчас: через какие сети пускать VPN, объединять ли соединения, каким
   резолвером пользоваться. Адреса и порты внутренней кухни -- на
   «Дополнительном» (владелец 2026-10-18).

   Разбор ключей и подписки отсюда УБРАН и переехал в «Основное»: держать
   ключ на одной вкладке, а его разбор на другой — ровно та путаница, из-за
   которой владелец решил, что подписку надо вставлять в поле ключа. */

var BYWAY = '/usr/local/bin/byway';


return view.extend({
	load: function () {
		return Promise.all([
			uci.load('byway'),
			network.getDevices().catch(function () { return []; }),
			/* Нужен ровно ради одной строки: какой транспорт работает сейчас.
			   Без неё поле Mux показывает «8» и при XHTTP, где mux выключен
			   самим byway, -- цифра стоит, а смысла за ней нет. */
			fs.exec(BYWAY, [ 'status', '--short' ]).catch(function () { return {}; })
		]);
	},

	render: function (data) {
		setTitle();
		bwui.afterApply(_('Настройки не приняты — работают прежние.'));

		var devices = (data[1] || []).map(function (d) {
			return d.getName ? d.getName() : String(d);
		}).filter(function (n) {
			/* Показываем мосты и физические сети, прячем служебное:
			   выбирать из тридцати имён вроде ifb0 человеку незачем. */
			return /^(br-|eth|wlan|lan|wan)/.test(n) && !/^wan/.test(n);
		}).sort();

		var m, s, o;

		m = new form.Map('byway', _('Сеть'));

		s = m.section(form.NamedSection, 'main', 'byway');
		s.addremove = false;
		s.anonymous = true;

		/* ── Куда пускать ── */
		/* В список обязательно попадает то, что УЖЕ выбрано, даже если netifd
		   о нём сейчас не рассказал: иначе галочка гостевой сети просто не
		   нарисуется, и первое же сохранение отключит ей туннель. */
		/* Все устройства роутера, не только показанные: проверка имени. */
		var live = (data[1] || []).map(function (d) {
			return d.getName ? d.getName() : String(d);
		});
		var chosen = uci.get('byway', 'main', 'interface') || [];
		if (typeof chosen === 'string') chosen = chosen.split(/\s+/);
		chosen.forEach(function (n) {
			if (n && devices.indexOf(n) < 0) devices.push(n);
		});
		if (!devices.length) devices = [ 'br-lan' ];
		devices.sort();

		o = s.option(form.DynamicList, 'interface', _('Интерфейсы'),
			_('Какие сети роутера пользуются VPN. Обычно одна — br-lan, домашняя сеть; гостевая и другие появятся в списке, если они заведены.'));
		devices.forEach(function (d) { o.value(d, d); });
		/* Пусто в настройке -- перехват берёт br-lan; показываем то же, что
		   работает, а не пустой список (Ф9, п3-32, прогон 5). */
		o.default = [ 'br-lan' ];
		/* Новое имя -- только из устройств роутера: опечатка («br-lna»)
		   молча оставляла сеть без перехвата (Ф9, п3-58, прогон 5). Уже
		   записанное пропускаем: мост гостевой сети поднимается позже. */
		o.validate = function (id, v) {
			if (!v || live.indexOf(v) >= 0 || chosen.indexOf(v) >= 0) return true;
			return _('Такого устройства на роутере нет — проверьте имя (Сеть → Интерфейсы → Устройства).');
		};

		/* ── Соединения ── */
		/* Транспорт берём из состояния, а не из ссылки: ссылку разбирает
		   byway, и повторять его разбор в панели значит однажды разойтись с
		   ним в мелочи. */
		var st = ((data[2] || {}).stdout || '');
		var mt = st.match(/(?:транспорт|transport)\s+(\S+)/);
		var tnow = mt ? mt[1] : '';
		/* ⚠️ Судим по ФАКТУ, а не по имени транспорта. byway дописывает
		   «, mux=N» в строку статуса только когда mux действительно собран,
		   значит его отсутствие при непустой настройке и есть ответ. Прежде
		   список имён ловил xhttp и grpc, а `vision` искался в статусе, где
		   его нет вовсе: у ключа с flow=xtls-rprx-vision предупреждение не
		   показывалось. Найдено третьим аудитом 2026-09-07. */
		/* И только при включённом mux: при 0 «не действует из-за транспорта»
		   называло ложную причину (Ф9, п4-74). */
		var muxOff = !!tnow && !/mux=/.test(st) && +(uci.get('byway', 'main', 'mux_concurrency') || 0) > 0;

		o = s.option(form.Value, 'mux_concurrency', 'Mux',
			_('Mux — сколько запросов везти внутри одного соединения с сервером. 0 — выключено, разумно 4–8. Помогает с транспортами WebSocket и HTTPUpgrade, где каждое новое соединение обходится дорого. Бывает только у ключей vless и vmess; XHTTP, gRPC и xtls-rprx-vision делают это сами — byway для них mux отключает. Не знаете, что в ключе, — оставьте как есть.'));
		o.datatype = 'uinteger';
		/* Пустое поле -- опция стёрта, и сборка читает 0: подсказка -- то,
		   что выйдет на деле (Ф9, п3-32). В поставке стоит 8. */
		o.placeholder = '0';
		/* Говорим прямо в поле, а не только в подсказке. Подсказку сворачивают
		   и не читают, а цифра «8» рядом с XHTTP выглядит как работающая
		   настройка -- владелец на это и указал. */
		if (muxOff && /^(xhttp|grpc|hysteria)$/.test(tnow))
			o.description = '⚠ ' + _('Сейчас не действует: у транспорта ') +
				tnow + _(' своё мультиплексирование, byway отключает mux сам. ') +
				o.description;
		else if (muxOff)
			o.description = '⚠ ' + _('Сейчас не действует: mux бывает только у ключей vless и vmess без flow. ') +
				o.description;

		/* ── DNS ── */
		o = s.option(form.Value, 'dns_upstream', _('DNS-сервер'),
			_('DNS — служба, которая переводит имя сайта в адрес. byway спрашивает её зашифрованно (DoH), потому что обычные запросы провайдер подменяет. Подойдёт любой из списка. Свой сервер лучше вписывать адресом; именем — только вместе с полем «DNS для имени DoH-сервера».'));
		/* Готовые адреса известных DoH-серверов, как в podkop. Поле остаётся
		   вводимым: список -- это подсказка, а не ограничение.

		   Все записаны АДРЕСОМ. Имя вроде dns.google сюда вписать нельзя не
		   из вкусовщины: byway резолвит через этот же сервер, и имя самого
		   сервера было бы негде разрешить -- получился бы замкнутый круг. */
		o.value('https://8.8.8.8/dns-query',        'Google — 8.8.8.8');
		o.value('https://8.8.4.4/dns-query',        _('Google, запасной — 8.8.4.4'));
		o.value('https://1.1.1.1/dns-query',        'Cloudflare — 1.1.1.1');
		o.value('https://1.0.0.1/dns-query',        _('Cloudflare, запасной — 1.0.0.1'));
		o.value('https://9.9.9.9/dns-query',        _('Quad9, режет вредоносные — 9.9.9.9'));
		o.value('https://149.112.112.112/dns-query',_('Quad9, запасной — 149.112.112.112'));
		o.value('https://94.140.14.14/dns-query',   _('AdGuard, режет рекламу — 94.140.14.14'));
		o.value('https://94.140.14.140/dns-query',  _('AdGuard без фильтров — 94.140.14.140'));
		o.value('https://208.67.222.222/dns-query', 'OpenDNS — 208.67.222.222');
		o.placeholder = 'https://8.8.8.8/dns-query';
		/* Мерка сборки (gen.uc): иное она заменяла умолчанием молча, а
		   панель принимала (Ф9, п3-38). */
		var dnsOk = function (id, v) {
			return (v === '' || v === 'none' || /^(https|tcp):\/\/[A-Za-z0-9._:\/?=&%+-]+$/.test(v)) ? true :
				_('Адрес DNS-сервера — https://…/dns-query или tcp://адрес');
		};
		o.validate = dnsOk;

		o = s.option(form.Value, 'dns_upstream2', _('Запасной DNS-сервер'),
			_('Спрашивается, когда первый молчит. Берите сервер другой компании: оба адреса одной компании живут в одной сети и падают вместе. Отключить — «без запасного» в списке.'));
		o.value('https://1.1.1.1/dns-query',        'Cloudflare — 1.1.1.1');
		o.value('https://9.9.9.9/dns-query',        _('Quad9, режет вредоносные — 9.9.9.9'));
		o.value('https://8.8.8.8/dns-query',        'Google — 8.8.8.8');
		o.value('https://94.140.14.14/dns-query',   _('AdGuard, режет рекламу — 94.140.14.14'));
		o.value('https://208.67.222.222/dns-query', 'OpenDNS — 208.67.222.222');
		o.value('none',                             _('без запасного'));
		o.placeholder = 'https://1.1.1.1/dns-query';
		o.validate = dnsOk;

		o = s.option(form.Value, 'dns_bootstrap', _('DNS для имени DoH-сервера'),
			_('Нужен, только если DNS-сервер выше вписан именем (например dns.nextdns.io): этот сервер переводит в адрес только его имя. Если выше адреса — оставьте пустым.'));
		o.value('77.88.8.8',  _('Яндекс — 77.88.8.8'));
		o.value('8.8.8.8',    'Google — 8.8.8.8');
		o.value('1.1.1.1',    'Cloudflare — 1.1.1.1');
		/* Мерка сборки: адрес IPv4 или tcp:// / udp:// с адресом; имя сборка
		   отбрасывала молча (Ф9, п3-38). */
		o.validate = function (id, v) {
			return (v === '' || /^([0-9]{1,3}(\.[0-9]{1,3}){3}|(tcp|udp):\/\/[0-9.]{7,15})(:[0-9]{1,5})?$/.test(v)) ? true :
				_('Адрес IPv4, например 77.88.8.8, — не имя');
		};

		o = s.option(form.ListValue, 'dns_route', _('Путь к DNS-серверу'),
			_('Как ходят запросы к DNS-серверу выше. Напрямую — быстрее и не зависит от VPN. Через VPN — провайдер не видит даже, какие сайты открываются. На сайты из списков это не влияет: их byway обслуживает сам.'));
		o.value('direct', _('Напрямую'));
		o.value('tunnel', _('Через VPN'));
		o.default = 'direct';
		o.rmempty = false;


		o = s.option(form.Flag, 'block_quic',
			_('Отказ QUIC для сайтов через VPN'),
			_('QUIC — быстрый протокол, которым пользуются YouTube, Google и другие. С ключами поверх TCP (vless, trojan, vmess) он внутри VPN зависает: сайт открывается через десятки секунд. С этой галочкой браузер сразу переходит на обычное соединение. С ключами hysteria2 и wireguard она не нужна: там VPN сам работает по UDP.'));
		o.default = '1';
		o.rmempty = false;

		/* IPv6 -- в панели, как и в консоли (владелец 2026-10-18: «функционал
		   cli и luci одинаковый»). Экспериментально: на живом трафике не
		   проверено. */
		o = s.option(form.Flag, 'ipv6', _('IPv6 (экспериментально)'),
			_('Нужно, только если провайдер даёт IPv6 и сайты из списков должны идти через VPN и по IPv6. Выключено — byway раздаёт устройствам только адреса IPv4, и сайты из списков идут через VPN по IPv4. Включение на живом трафике пока не проверено.'));
		o.default = '0';
		o.rmempty = false;

		o = s.option(form.Flag, 'router_via_vpn',
			_('VPN для программ на роутере'),
			_('Чтобы программы на самом роутере (обновление zapret, свои скрипты) тоже ходили к сайтам и подсетям из списков через VPN. Без неё они на таких сайтах виснут. Домашних устройств не касается; самому byway для обновлений не нужна.'));
		/* Без опции byway её не включает: галочка показывает то, что есть
		   (Ф9, п3-32). Поставка вписывает 1. */
		o.default = '0';
		o.rmempty = false;

		/* ── Устройства ── */
		var ds = m.section(form.GridSection, 'device', _('Устройства'),
			_('Какие устройства идут через VPN целиком, а какие — мимо. Режим перекрывает и списки, и «.ru напрямую». Адрес устройства виден в «Сеть → DHCP и DNS → Активные аренды»; статический адрес лучше закрепить там же. Сеть устройства должна входить в «Сети, которые пользуются VPN» на вкладке «Основное», иначе правило не сработает. Правило — по адресу IPv4: если аренда сменится, устройство выпадет из правила, а IPv6-трафик пойдёт общим перехватом. Перекрывает и направление «Заблокировать» — это сильнее списка.'));
		ds.addremove = true;
		ds.anonymous = false;
		ds.sortable = false;
		ds.addbtntitle = _('Добавить устройство');
		ds.modaltitle = function (section_id) {
			/* Имя секции — cfg0a1b2c: три устройства неразличимы (аудит 0.4.3). */
			var a = uci.get('byway', section_id, 'ip');
			return _('Устройство') + (a ? ' — ' + a : '');
		};

		o = ds.option(form.Value, 'ip', _('Адрес'));
		o.datatype = 'or(ip4addr(1),cidr4)';
		o.placeholder = '192.168.1.50';

		o = ds.option(form.ListValue, 'mode', _('Режим'));
		o.value('vpn', _('Через VPN'));
		o.value('direct', _('Мимо'));
		o.default = 'vpn';
		o.rmempty = false;
		o.cfgvalue = function (section_id) {
			return uci.get('byway', section_id, 'mode') || 'vpn';
		};

		o = ds.option(form.Flag, 'enabled', _('Включено'));
		o.default = '1';
		o.rmempty = false;

		return m.render();
	},

	handleSaveApply: function (ev) {
		/* Что перезапускать -- решает procd: он видит uci commit byway и
		   зовёт reload, а тот сверяет собранный конфиг с прежним и трогает
		   службу только при отличии. Итог сборки -- после перезагрузки
		   страницы (bwui.markApplied). */
		bwui.markApplied();
		return this.super('handleSaveApply', [ ev ]);
	}
});
