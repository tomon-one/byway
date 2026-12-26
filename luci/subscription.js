'use strict';
'require baseclass';
'require fs';
'require rpc';
'require byway.lang as lang';
'require byway.ui as bwui';

var _ = function (s) { return lang.tr(s); };

/* Подписки почти всегда приходят в base64. Раскодировать надо здесь: на
   роутере нечем, а в браузере atob есть всегда. */
function maybeDecode(s) {
	if (/:\/\//.test(s)) return s;
	try {
		var bin = atob((s || '').replace(/\s+/g, ''));
		var b = new Uint8Array(bin.length);
		for (var i = 0; i < bin.length; i++) b[i] = bin.charCodeAt(i);
		return new TextDecoder('utf-8').decode(b);
	} catch (e) { return s; }
}

/* Что byway разбирает. Каждая схема проверена прогоном: конфиг собирается и
   принимается ядром Xray-core, а hysteria2, wireguard и vless с шифрованием --
   ещё и соединением через настоящий сервер (стенд 2026-10-01). tuic и hysteria
   первой версии отсутствуют в самом Xray-core — это не наше ограничение. */
var SUPPORTED = [ 'vless', 'vmess', 'trojan', 'ss', 'socks', 'http', 'hysteria2', 'hy2',
                  'wireguard', 'wg' ];
var KNOWN = SUPPORTED.concat([ 'ssr', 'hysteria', 'hysteria2', 'hy2', 'tuic',
                               'wireguard', 'warp' ]);

/* Метка -- после ПЕРВОЙ решётки, мерка bwui.pctd (как у byway). */
function parseKeys(text) {
	var out = [];
	/* По СТРОКАМ, а не по любому пробелу. Подписка -- один ключ на строку, а
	   метка после решётки сплошь и рядом с пробелами: «#Node 2 EU». Разбор
	   по пробелам резал такую метку на первом же и терял хвост ключа. */
	(text || '').split(/[\r\n]+/).forEach(function (raw) {
		var line = (raw || '').trim().replace(/^\ufeff/, '');
		var m0 = line.match(/^([a-z0-9+.-]+):\/\//i);
		if (!m0) return;
		var scheme = m0[1].toLowerCase();
		if (KNOWN.indexOf(scheme) < 0) return;
		var h = line.indexOf('#');
		var label = h >= 0 ? bwui.pctd(line.slice(h + 1)) : '';
		var ty = line.match(/[?&]type=([a-z]+)/);
		var se = line.match(/[?&]security=([a-z]+)/);
		out.push({
			url: line,
			label: label || _('(без имени)'),
			/* Адрес IPv6 в скобках byway пока не разбирает. */
			ok: SUPPORTED.indexOf(scheme) >= 0 && !/:\/\/([^@\/?#]*@)?\[/.test(line),
			kind: scheme + (ty ? ' · ' + ty[1] : '') + (se ? ' · ' + se[1] : '')
		});
	});
	return out;
}

function keyId(u, exact) {
	var b = (u || '').split('#')[0];
	var m = b.match(/^([a-z0-9+.-]+):\/\/([^@\/?]*@)?([^\/?]+)/i);
	var t = b.match(/[?&]type=([^&]*)/);
	/* Base64 у старых SS и VMess чувствителен к регистру. */
	if (!m || (/^(ss|vmess)$/i.test(m[1]) && !m[2])) return b;
	return [ m[1].toLowerCase(), m[2] || '', m[3].toLowerCase(),
		exact ? b.slice(m[0].length) : (t ? t[1] : '') ].join('|');
}

function active(keys, current) {
	if (keys.indexOf(current) >= 0) return current;
	var same = keyId(current, true);
	var renamed = keys.find(function (key) { return keyId(key, true) === same; });
	if (renamed) return renamed;
	var id = keyId(current, false);
	var candidates = keys.filter(function (key) { return keyId(key, false) === id; });
	if (candidates.length === 1) return candidates[0];
}

/* Отдельный запрос: задержка ответа start не должна задерживать
   остальные вызовы LuCI. Готовность определяет файл результата. */
var start = rpc.declare({
	object: 'file', method: 'exec', params: [ 'command', 'params' ],
	nobatch: true, reject: true
});

function load(url) {
	if (!/^https?:\/\//i.test(url)) url = 'https://' + url;
	var token = Array.from(crypto.getRandomValues(new Uint32Array(4)), function (n) {
		return n.toString(16).padStart(8, '0');
	}).join('');
	var path = '/var/run/byway-sub-url-' + token;
	var until = Date.now() + 300000, failed = false;
	function result() {
		return fs.exec(bwui.BYWAY, [ 'sub-panel', 'read', token ]).then(function (r) {
			if ((r.code === 3 || (r.code === 4 && !failed)) && Date.now() < until)
				return new Promise(function (resolve) { setTimeout(resolve, 750); }).then(result);
			if (r.code === 3 || r.code === 4) throw new Error();
			var text = bwui.plain(r.stdout || '').replace(/^\s*\[[x!*]\]\s*/, '').trim();
			return r.code === 0 ? { ok: true, text: text } : { ok: false, err: text };
		});
	}
	return fs.write(path, url + '\n', 384).then(function () {
		start(bwui.BYWAY, [ 'sub-panel', 'start', token ]).then(function (r) {
			failed = r.code !== 0;
		}, function () {
			/* После таймаута задача уже может выполняться. */
			failed = true;
		});
		return new Promise(function (resolve) { setTimeout(resolve, 350); }).then(result);
	}).catch(function () {
		return fs.remove(path).catch(function () {}).then(function () { return { ok: false }; });
	});
}

return baseclass.extend({
	load: load,
	decode: maybeDecode,
	parse: function (body) { return parseKeys(maybeDecode(body)); },
	active: active
});
