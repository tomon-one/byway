# Проверки ключа без боевого конфига: check (разбор и run -test) и probe
# (соединение через ноду) -- в ucode (uc/probe.uc). Здесь окружение и уборка:
# ucode сигналы не ловит, и прерванная проба оставила бы движок и черновик с uuid.

pr_env() {
    PR_MARK=$(ob_env_mark)
}

cmd_check() {
    # ucode сигналы не ловит: прерванный check оставлял черновик с uuid
    # (аудит 0.4.3). После себя -- ничего.
    BW_CHECK=/var/run/byway-check.$$.json
    export BW_CHECK
    trap 'rm -f "$BW_CHECK" 2>/dev/null || true' EXIT
    trap 'exit 143' INT TERM
    pr_env
    BW_SELFMARK=$PR_MARK bw_uc check "$@"
}

# PROBE_URL -- проверить через ноду конкретный сайт, а не только выход;
# PROBE_PORT -- порт временного socks-входа. --all -- каждый ключ автовыбора.
cmd_probe() {
    take_lock /var/run/byway-probe.lock "$(_t 'Проверка ключа')" ||
        die "уже идёт другая задача — дождаться её конца"
    trap '_pp=$(cat /var/run/byway/probe.pid 2>/dev/null || true)
          [ -z "$_pp" ] || kill "$_pp" 2>/dev/null || true
          rm -f /var/run/byway/probe.pid 2>/dev/null || true
          for _pf in /var/run/byway-probe.json /var/run/byway-probe.log /var/run/byway-probe.out; do
              [ ! -f "$_pf" ] || : > "$_pf"
          done
          rm -rf /var/run/byway-probe.lock' EXIT
    trap 'exit 143' INT TERM
    pr_env
    # BW_TTY -- в терминале таблица короче и цветом; панель читает прежний вид.
    _ptty=""; [ -t 1 ] && _ptty=1
    BW_TTY=$_ptty BW_SELFMARK=$PR_MARK bw_uc probe "$@"
}
