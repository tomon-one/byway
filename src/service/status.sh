# byway status: что поднято -- в ucode (uc/status.uc). Здесь пути и номера,
# которые пока живут в shell.

cmd_status() {
    BW_OUT=$OUT BW_ACCESS=$ACCESS BW_PROBE=$PROBE_DOMAIN BW_NUM=$BYWAY_NUM \
    BW_AULOG=$AULOG BW_NEWVER=$NEWVER BW_RELNOTE=$RELNOTE bw_uc status "$@"
}
