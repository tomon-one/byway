'use strict';
'require view';
'require form';
'require fs';
'require ui';
'require uci';
'require byway.lang as lang';
'require byway.ui as bwui';

/* Короткое имя для перевода. Строки в коде остаются русскими и служат
   ключом словаря: пропущенный перевод выводится по-русски. */
var _ = function (s) { return lang.tr(s); };

var HOSTNAME = null;
/* Скрытая опция не должна стираться при сохранении. LuCI удаляет всё, что
   спрятано через depends, -- и переключение режима на «Всё через VPN» уносило
   из UCI список подключённых пресетов и период их обновления. Своя копия
   функции: в overview.js такая уже есть, но общего модуля у вкладок нет.
   Найдено третьим аудитом 2026-09-07. */
function keepHidden(section_id) {
	if (this.isActive(section_id))
		return form.Value.prototype.remove.apply(this, arguments);
	return Promise.resolve();
}

function setTitle() {
	if (HOSTNAME === null)
		HOSTNAME = (document.title.split(/\s[-|—]\s/)[0] || '').trim();
	document.title = (HOSTNAME ? HOSTNAME + ' | ' : '') + 'byway';
	lang.tabs();
}

/* Режим работы и списки.

   Режима два и оба осмысленны для человека: гнать всё через VPN либо
   разделять по спискам. У podkop было ещё «выключено» и «динамический
   список», но первое дублирует выключатель на Основном, а второе — просто
   другой способ ввести то же самое.

   Списки сделаны ОПЦИЯМИ ФОРМЫ, а не отдельной разметкой ниже. Так LuCI сам
   прячет их по зависимости от режима — сразу, как только переключишь список.
   Прежняя редакция считала видимость по СОХРАНЁННОМУ значению, и списки
   исчезали только после «Применить». */

var DIR = '/etc/byway/';
/* Пакет UCI с ключами (Ф9, п1-12); без прав на него -- пусто. */
var KP = 'byway_key';

/* Удалённые направления: их списки стираются после сохранения. */
var PENDING_RM = [];

function dropRemoved() {
	var gone = PENDING_RM.filter(function (n) { return !uci.get('byway', n); });
	PENDING_RM = PENDING_RM.filter(function (n) { return gone.indexOf(n) < 0; });
	return Promise.all(gone.map(function (n) {
		return fs.remove(DIR + 'routes/' + n + '.lst').catch(function () {});
	}));
}

/* Список направления с диска. Отдельной функцией, потому что его просят
   двое -- счётчик в таблице и поле в окне правки, -- и просят при каждой
   отрисовке. */
function routeList(name) {
	return readList(DIR + 'routes/' + name + '.lst');
}

/* Поле, за которым стоит файл, а не запись UCI. Читаем заранее в load,
   пишем в write -- дальше LuCI сам решает, когда что вызвать. */
/* Файл, который rpcd не отдаёт (больше ~256 КБ), -- null из load: поле
   только для чтения и запись отвергается. Прежде он приходил пустым, сверка
   совпадала, и «Сохранить» стирала весь список (н1-13). */
function readList(path) {
	return fs.read(path).catch(function () {
		return fs.stat(path).then(function (stat) {
			return stat.type === 'file' && stat.size === 0 ? '' : null;
		}, function (err) {
			return err.name === 'NotFoundError' ? '' : null;
		});
	});
}

function writeList(path, previous, value) {
	var changed = _('Список изменён на роутере после открытия вкладки — правка не записана. Обновите страницу и повторите.');
	if (previous === null) return Promise.reject(new Error(changed));
	var text = value || '';
	if (text.length && text.slice(-1) !== '\n') text += '\n';
	var target = path.slice(DIR.length, -4).replace(/^routes\//, 'route-');
	var token = Array.from(crypto.getRandomValues(new Uint32Array(4)), function (n) {
		return n.toString(16).padStart(8, '0');
	}).join('');
	var stage = '/var/run/byway-list-save-' + token;
	var size = String(new TextEncoder().encode(text).length);
	return fs.write(stage + '.old', previous, 384).then(function () {
		return fs.write(stage + '.new', text, 384);
	}).then(function () {
		return fs.exec(bwui.BYWAY, [ 'list-write', target, token, size ]);
	}).then(function (r) {
		if (r.code === 3) throw new Error(changed);
		if (r.code !== 0) throw new Error(_('Список не записан.'));
		return text;
	}).catch(function (err) {
		return Promise.all([ '.old', '.new' ].map(function (suffix) {
			return fs.remove(stage + suffix).catch(function () {});
		})).then(function () { throw err; });
	});
}

function fileField(s, key, title, hint, content, path) {
	var big = content === null;
	var o = s.option(form.TextValue, key, title, big ?
		_('Список больше, чем панель может показать, — правка консолью: byway add, byway del, byway list.') : hint);
	o.rows = 18;
	o.monospace = true;
	if (big) o.readonly = true;
	o.cfgvalue = function () { return big ? '' : content; };
	/* Файл сверяется с тем, что читали при открытии вкладки: правку,
	   сделанную консолью или другой вкладкой за это время, панель затирала
	   целиком (Ф9, п2-37). Изменился -- не пишем, говорим. */
	o.write = function (section_id, value) {
		return writeList(path, content, value).then(function (text) { content = text; });
	};
	/* Пустое поле LuCI отдаёт не в write, а в remove -- значит «стереть
	   список целиком» приходило сюда. Заглушка нужна только когда опция
	   СКРЫТА зависимостью (режим «всё через VPN»): там стирать нечего.
	   Видимое поле, очищенное человеком, обязано опустеть и на диске. */
	o.remove = function (section_id) {
		return !big && this.isActive(section_id) ?
			this.write(section_id, '') :
			Promise.resolve();
	};
	o.depends('list_mode', 'lists');
	return o;
}

function count(text) {
	return (text || '').split('\n')
		.filter(function (l) { return l.trim() && !/^\s*(\/\/|#)/.test(l); })
		.length;
}

/* Правка одних файлов списков: сборка и reload -- задачами byway job
   (прямой вызов rpcd убивает через 30 секунд, Ф9, п2-8). */
function applyFiles() {
	ui.showModal(_('Применение'), [
		E('p', { 'class': 'spinning' }, _('Идёт пересборка и перезапуск'))
	]);
	return bwui.jobRun([ 'gen' ]).then(function (r) {
		var out = r.out;
		if (r.code !== 0) {
			ui.hideModal();
			ui.addNotification(null, [
				E('p', {}, _('Не применилось — работает прежняя настройка.')),
				bwui.pretty(out)
			], 'error');
			return;
		}
		/* Правка одного файла списка UCI не меняет, commit не происходит, и
		   procd reload не зовёт: служба оставалась на прежнем конфиге при
		   слове «Применено». Зовём сами; при неизменном конфиге reload ничего
		   не трогает. */
		return bwui.jobRun([ 'reload' ]).then(function (rl) {
			if (rl.code !== 0) throw rl;
			ui.hideModal();
			/* Успешный gen тоже бывает не молчаливым: он предупреждает о
			   пересечении с zapret, о подозрительно широкой подсети, о
			   выключенном mux. */
			var warns = out.split('\n').filter(function (l) {
				return /\[!\]/.test(l) && !/ -- (ожидание|waiting)\s*$/.test(l);
			}).join('\n');
			if (warns.trim())
				ui.addNotification(null, [
					E('p', {}, _('Применено, но byway есть что сказать:')),
					bwui.pretty(warns.trim())
				], 'warning');
			else
				ui.addNotification(null, E('p', {}, _('Применено')), 'info');
		}).catch(function () {
			ui.hideModal();
			ui.addNotification(null, E('p', {},
				_('Конфиг собран, но служба не перезапущена — нажмите «Перезапустить» на вкладке «Основное»')), 'warning');
		});
	});
}

return view.extend({
	load: function () {
		/* Для таблицы нужен счётчик. Окно правки загружает свой снимок. */
		return Promise.all([ uci.load('byway'), L.resolveDefault(uci.load(KP), null) ]).then(function () {
			var names = uci.sections('byway', 'route').map(function (r) { return r['.name']; });
			return Promise.all([
				readList(DIR + 'domains.lst'),
				readList(DIR + 'subnets.lst'),
				Promise.all(names.map(routeList)).then(function (t) {
					var c = {};
					names.forEach(function (n, i) { c[n] = t[i] === null ? '—' : count(t[i]); });
					return c;
				})
			]);
		});
	},

	render: function (data) {
		setTitle();
		bwui.afterApply(_('Не применилось — работает прежняя настройка.'));

		var m = new form.Map('byway', _('Что пускать через VPN'),
			_('По спискам — через VPN идут только сайты и адреса, перечисленные ниже, остальное как обычно, напрямую. Всё через VPN — весь трафик, включая загрузки и обновления.'));

		var s = m.section(form.NamedSection, 'main', 'byway');
		s.addremove = false;
		s.anonymous = true;

		var o = s.option(form.ListValue, 'list_mode', _('Режим'));
		o.value('lists', _('По спискам'));
		o.value('all', _('Всё через VPN'));
		o.default = 'lists';

		/* Галочка вместо списков во «всём». Это те же списки, но одной
		   понятной строкой — и она закрывает главную опасность режима. */
		o = s.option(form.Flag, 'ru_direct', _('.ru, .su и .рф — напрямую'),
			_('Российские сайты мимо VPN. Выключать почти всегда ошибка.'));
		/* Без опции byway её не включает (Ф9, п3-32); поставка вписывает 1. */
		o.default = '0';
		o.rmempty = false;
		/* Скрыта в режиме «по спискам» -- LuCI стирал её при сохранении, и
		   при возврате к «всё через VPN» .ru шли в туннель (Ф9, п3-33). */
		o.remove = keepHidden;
		o.depends('list_mode', 'all');

		o = s.option(form.DummyValue, '_allnote', _('Важно'));
		o.cfgvalue = function () {
			return _('Через VPN пойдёт весь трафик: загрузки, видео, обновления. Если у VPN есть ограничение по объёму, оно кончится быстро.');
		};
		o.depends('list_mode', 'all');

		/* Готовые списки. По умолчанию обновляются только по кнопке: у
		   чужого списка содержимое меняется без предупреждения, и обновление
		   без спроса однажды тихо притащило бы домен, уже лежащий в zapret.
		   byway после загрузки о таких пересечениях говорит вслух, поэтому
		   автоматическое обновление есть, но включает его человек сам. */
		/* DynamicList, а не MultiValue: тот всегда рисует выпадающий список,
		   и три подписи в нём ужимались в одну строку с обрезкой. Здесь
		   подключённые списки стоят строками во всю ширину -- как ключи на
		   «Основном», -- а выбор нового предлагается снизу. */
		o = s.option(form.DynamicList, 'preset', _('Готовые списки'),
			_('Списки сайтов, которые ведут другие люди, — например, всё заблокированное в России. Работают вместе с вашими списками ниже. Списки byway и itdoginfo-subnets приносят ещё и подсети (диапазоны адресов), остальные — только домены. Чужие списки никто не проверяет, а подсети в них бывают широкими — byway скажет насколько.'));
		o.value('byway', _('byway — список разработчика'));
		o.value('itdoginfo-geoblock', _('itdoginfo — закрытое для РФ'));
		o.value('itdoginfo-block', _('itdoginfo — заблокированное в РФ'));
		o.value('itdoginfo-subnets', _('itdoginfo — подсети сервисов и хостеров'));
		o.depends('list_mode', 'lists');
		/* ⚠️ Скрытое поле НЕ стираем. `depends` прячет опцию при переключении
		   режима на «Всё через VPN», а LuCI на сохранении удаляет всё
		   скрытое: список подключённых пресетов и период их обновления
		   пропадали из UCI молча, и вернуть их было можно только руками.
		   Найдено третьим аудитом 2026-09-07; та же защита стоит в
		   overview.js. */
		o.remove = keepHidden;

		o = s.option(form.Value, 'lists_update', _('Период автообновления'),
			_('Например 12h, 2h37m, 1d, 90m; просто число — минуты. Не чаще 30m. Пусто — только по кнопке.'));
		o.placeholder = '12h';
		o.depends('list_mode', 'lists');
		o.remove = keepHidden;
		o.validate = function (section, value) {
			if (!value || value === '0') return true;
			if (!/^([0-9]+d)?([0-9]+h)?([0-9]+m)?$|^[0-9]+$/.test(value))
				return _('Пишется как 12h, 2h37m, 1d или числом минут.');
			return true;
		};

		o = s.option(form.DummyValue, '_refresh', _('Обновить готовые списки'));
		o.depends('list_mode', 'lists');
		o.cfgvalue = function () { return ' '; };
		o.renderWidget = function () {
			/* Спрятан, пока сказать нечего: пустой <pre> тема рисует серой
			   полосой, и на странице появляется прямоугольник ниоткуда.
			   Именно display, а не атрибут hidden: тема задаёт <pre> свой
			   display и в этой борьбе побеждает. */
			var out = E('div', { 'style': 'margin:.6em 0 0;display:none' });
			function show(text) {
				out.innerHTML = '';
				if (text) out.appendChild(bwui.pretty(text));
				out.style.display = text ? 'block' : 'none';
			}
			return E('div', {}, [
				E('button', {
					'class': 'btn cbi-button-action',
					'click': ui.createHandlerFn(null, function () {
						show(_('Идёт загрузка…'));
						/* Загрузка пресетов идёт до нескольких минут, а запрос панели
						   живёт около двадцати секунд. Без этой ветки кнопка просто
						   замолкала: человек не знал, скачалось ли, и жал ещё раз,
						   запуская вторую загрузку поверх первой. */
						/* ⚠️ Скачать -- ещё не применить. cmd_presets только кладёт файлы;
						   в работающий конфиг их переносит reload. Сторож в cron и меню в
						   консоли зовут его сами, а кнопка -- нет: до 2026-09-07 человек
						   нажимал «Скачать сейчас», видел «готово» и получал прежнюю
						   маршрутизацию. Найдено третьим аудитом. */
						/* Задачей byway job (скачать и reload): прямой вызов rpcd
						   обрывает через 30 секунд, посреди загрузки. */
						return bwui.jobRun([ 'presets' ], function (t) {
							show(t.trim() || _('Идёт загрузка…'));
						}).then(function (r) {
							show((r.out.trim() || _('готово')) +
								(r.code === 0 ? '\n' + _('применено') : ''));
						});
					})
				}, _('Скачать сейчас')),
				out
			]);
		};

		fileField(s, '_domains',
			_('Домены (') + (data[0] === null ? '?' : count(data[0])) + ')',
			_('По одному сайту на строку, без https:// и без пути: example.com. Сайт покрывает свои поддомены: example.com ловит и mail.example.com. Строки с // или # — комментарии. Русские домены — в пуникоде (xn--…). Для опытных: full: — только это имя, keyword: — часть имени, regexp: — регулярное выражение. Неправильные строки byway пропускает и называет при сборке.'),
			data[0], DIR + 'domains.lst');

		fileField(s, '_subnets',
			_('Подсети (') + (data[1] === null ? '?' : count(data[1])) + ')',
			_('Диапазоны IP-адресов, по одному на строку, в виде 1.2.3.0/24; одиночный адрес тоже годится. Обычно IPv4; IPv6-подсети работают при включённом IPv6. Нужны для сервисов, которые соединяются по адресам, а не по именам сайтов, — например Telegram. Слишком широкие диапазоны вредны: они уводят в VPN чужой трафик и замедляют его.'),
			data[1], DIR + 'subnets.lst');

		/* ── Направления ───────────────────────────────────────────────
		   «Этот список -- через этот ключ». Отдельная секция UCI на каждое, имя
		   секции служит именем файла со списком: /etc/byway/routes/<имя>.lst.

		   Ключ здесь выбирается ПО МЕТКЕ, а не вписывается: сама ссылка
		   лежит в node_urls на «Основном», и дублировать её значило бы
		   держать один uuid в двух местах и расходиться при первой смене. */
		var routeKeys = (L.toArray(uci.get(KP, 'main', 'node_urls')) || [])
			.map(function (u) {
				var h = u.indexOf('#');
				if (h < 0) return null;
				return bwui.pctd(u.slice(h + 1));
			}).filter(function (x) { return x; });
		/* Режим «Один ключ»: список ключей пуст, а направление всё равно
		   должно на что-то указывать. Прежде окно предлагало «сначала
		   добавьте ключи», сохранение писало пустую метку, и направление
		   молча пропускалось (аудит 0.4.3). */
		if (!routeKeys.length) {
			var single = uci.get(KP, 'main', 'node_url') || uci.get('byway', 'main', 'node_url');
			if (single) {
				var hh = single.indexOf('#');
				routeKeys = [ hh < 0 ? '' : bwui.pctd(single.slice(hh + 1)) ];
			}
		}

		/* GridSection, а не TypedSection: у второй кнопка удаления рисуется
		   ОТДЕЛЬНОЙ строкой выше имени секции и прижата вправо -- издали она
		   читается как кнопка всей страницы, и владелец так и снёс два
		   направления подряд. Сетка кладёт каждое направление строкой
		   таблицы со своими кнопками «Изменить» и «Удалить», а длинный
		   список уводит в окно правки. Так же сделаны правила файрвола и
		   переадресации в штатной панели. */
		var rs = m.section(form.GridSection, 'route', _('Направления'),
			_('Отдельный список со своим выходом: через другой ключ, в уже поднятый туннель-интерфейс (WireGuard, AmneziaWG, OpenVPN), напрямую или в отказ. Имя направления — латиницей, оно же имя файла со списком.'));
		rs.addremove = true;
		rs.anonymous = false;
		rs.sortable = false;
		rs.addbtntitle = _('Добавить направление');
		rs.modaltitle = function (section_id) {
			return _('Направление') + ' — ' + section_id;
		};

		/* Удаление спрашивает и убирает файл списка. Штатный handleRemove
		   не делает ни того, ни другого: направление исчезало по одному
		   нажатию без вопроса, а его список оставался лежать в
		   /etc/byway/routes/ -- byway такой файл не читает, но он путает
		   того, кто заглянет в каталог, и doctor о нём говорит. */
		var removeRoute = rs.handleRemove;
		rs.handleRemove = function (section_id, ev) {
			if (!confirm(_('Направление «%s» будет удалено вместе со своим списком. Продолжить?')
					.replace('%s', section_id)))
				return Promise.resolve();
			/* Файл -- после сохранения, когда секции и правда нет: удалённый
			   сразу, он пропадал и при «Сбросить» (Ф9, п4-71). */
			if (PENDING_RM.indexOf(section_id) < 0) PENDING_RM.push(section_id);
			return removeRoute.apply(this, arguments);
		};

		var tto = rs.option(form.ListValue, 'type', _('Выход'));
		tto.value('key', _('Ключ'));
		tto.value('interface', _('Интерфейс'));
		tto.value('direct', _('Напрямую'));
		tto.value('block', _('Заблокировать'));
		tto.default = 'key';
		tto.rmempty = false;
		/* У прежних направлений опции type нет: показываем «Ключ», иначе
		   depends на «Ключ» спрячет поле label у них тоже. */
		tto.cfgvalue = function (section_id) {
			return uci.get('byway', section_id, 'type') || 'key';
		};

		var ro = rs.option(form.ListValue, 'label', _('Ключ'));
		ro.depends('type', 'key');
		ro.remove = keepHidden;
		if (routeKeys.length)
			routeKeys.forEach(function (k) { ro.value(k, k || _('текущий ключ')); });
		else
			ro.value('', _('сначала добавьте ключи на «Основном»'));

		ro = rs.option(form.Value, 'interface', _('Интерфейс'),
			_('Имя уже поднятого туннеля, например wg0 или awg0. byway сам туннель не ставит и не настраивает — только направляет в него трафик; поднять интерфейс нужно отдельно.'));
		ro.depends('type', 'interface');
		ro.remove = keepHidden;
		ro.placeholder = 'wg0';
		/* Имя проверяется той же меркой, что у сборки: прежде строка с
		   пробелом или «wg0/1» сохранялась, «Применено» печаталось, а
		   направление пропускалось (аудит 0.4.3). Есть ли такой интерфейс,
		   знает только роутер — об этом скажет сборка. */
		ro.validate = function (section_id, value) {
			if (!value)
				return true;
			return /^[A-Za-z0-9_.-]{1,15}$/.test(value) ? true
				: _('Имя интерфейса — до 15 знаков: буквы, цифры, «.», «_», «-»');
		};

		ro = rs.option(form.Flag, 'enabled', _('Включено'));
		ro.default = '1';
		ro.rmempty = false;

		/* Сколько записей -- видно прямо в таблице, чтобы не открывать
		   окно ради одного числа. */
		/* Ячейка таблицы обещание не ждёт: колонка была пустой всегда (Ф9,
		   п3-36). Число -- из чтения при загрузке вкладки. */
		ro = rs.option(form.DummyValue, '_rcount', _('Записей'));
		ro.cfgvalue = function (section_id) {
			return String(data[2][section_id] != null ? data[2][section_id] : '—');
		};

		ro = rs.option(form.TextValue, '_rlist', _('Список'),
			_('Домены и подсети вперемешку, по одному на строку. Что похоже на адрес — пойдёт правилом по адресам, остальное по именам. Форма записи та же, что в общих списках выше, включая full:, keyword: и regexp:.'));
		ro.modalonly = true;
		ro.rows = 12;
		ro.monospace = true;
		/* LuCI хранит результат load() в cfgvalue до сохранения этого окна. */
		ro.load = routeList;
		ro.write = function (section_id, value) {
			var option = this;
			return writeList(DIR + 'routes/' + section_id + '.lst', this.cfgvalue(section_id), value)
				.then(function (text) { option.cfgvalue(section_id, text); });
		};
		/* Пустое поле LuCI отдаёт в remove: очистить список направления было
		   нельзя (Ф9, п4-70). Скрытое -- не трогаем. */
		ro.remove = function (section_id) {
			return this.cfgvalue(section_id) !== null && this.isActive(section_id) ?
				this.write(section_id, '') : Promise.resolve();
		};

		return m.render();
	},

	handleSaveApply: function (ev, mode) {
		/* Правка UCI (направления) -- применяет LuCI: procd reload сам
		   собирает конфиг, итог покажет render (bwui.markApplied). Своя сборка
		   рядом шла параллельно с ним и давала двойной перезапуск (Ф9, п4-73).
		   Правку одних файлов списков UCI не видит: её применяем сами. */
		return this.handleSave(ev).then(function () {
			return uci.changes();
		}).then(function (ch) {
			if (ch && ch.byway && ch.byway.length) {
				bwui.markApplied();
				return dropRemoved().then(function () { ui.changes.apply(mode == '0'); });
			}
			return dropRemoved().then(applyFiles);
		});
	}
});
