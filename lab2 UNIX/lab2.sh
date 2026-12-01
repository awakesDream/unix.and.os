
#!/bin/sh

DATA_DIR="/data"
MUTEX="$DATA_DIR/lockfile"

fail() {
    echo "Ошибка: $1" >&2
    exit "${2:-1}"
}

[ -d "$DATA_DIR" ] || fail "каталог $DATA_DIR не существует" 2
[ -w "$DATA_DIR" ] || fail "нет прав на запись в $DATA_DIR" 3
command -v flock >/dev/null 2>&1 || fail "flock не найден" 4

SELF_ID=$(cat /proc/sys/kernel/random/uuid) || fail "не удалось получить ID" 5

seq_no=0
held_file=""

set -C

on_exit() {
    rc=$?
    trap - 0
    if [ -n "$held_file" ]; then
        rm -f "$held_file"
    fi
    exit "$rc"
}

trap on_exit 0
trap 'exit 129' HUP
trap 'exit 130' INT
trap 'exit 131' QUIT
trap 'exit 141' PIPE
trap 'exit 143' TERM

while :; do
    exec 3>>"$MUTEX" || fail "не удалось открыть $MUTEX" 6

    flock -x -w 10 3 || {
        exec 3>&-
        continue
    }

    n=1
    next_seq=$((seq_no + 1))

    while :; do
        candidate=$(printf '%s/%03d' "$DATA_DIR" "$n")

        if [ ! -e "$candidate" ] && [ ! -L "$candidate" ]; then
            if printf '%s %s\n' "$SELF_ID" "$next_seq" > "$candidate" 2>/dev/null; then
                held_file=$candidate
                seq_no=$next_seq
                break
            fi

            if [ ! -e "$candidate" ] && [ ! -L "$candidate" ]; then
                exec 3>&-
                fail "не удалось создать $candidate" 8
            fi
        fi

        n=$((n + 1))
    done

    exec 3>&-

    sleep 1

    rm -f "$held_file" || fail "не удалось удалить $held_file" 9
    held_file=""

    sleep 1
done
