#!/bin/sh

DATA_DIR="/data"
MUTEX="$DATA_DIR/lockfile"

# вывод ошибки и выход с кодом
fail() {
    echo "Ошибка: $1" >&2
    exit "${2:-1}"
}

# проверка окружения
[ -d "$DATA_DIR" ] || fail "каталог $DATA_DIR не существует" 2
[ -w "$DATA_DIR" ] || fail "нет прав на запись в $DATA_DIR" 3
command -v flock >/dev/null 2>&1 || fail "flock не найден" 4

# идентификатор контейнера читается один раз
SELF_ID=$(cat /proc/sys/kernel/random/uuid) || fail "не удалось получить ID" 5

seq_no=0
held_file=""

# удаление текущего файла при любом выходе
on_exit() {
    rc=$?
    trap - EXIT
    if [ -n "$held_file" ]; then
        rm -f "$held_file"
    fi
    exit "$rc"
}
trap on_exit EXIT HUP INT QUIT PIPE TERM

while :; do
    seq_no=$((seq_no + 1))

    # критическая секция: поиск свободного имени и создание файла
    exec 3>"$MUTEX" || fail "не удалось открыть $MUTEX" 6
    flock -x -w 10 3 || fail "не удалось захватить блокировку" 7

    n=1
    while :; do
        candidate=$(printf '%s/%03d' "$DATA_DIR" "$n")
        if [ ! -e "$candidate" ]; then
            printf '%s %s\n' "$SELF_ID" "$seq_no" > "$candidate" \
                || fail "не удалось записать $candidate" 8
            held_file=$candidate
            break
        fi
        n=$((n + 1))
    done

    exec 3>&-

    sleep 1

    rm -f "$held_file" || fail "не удалось удалить $held_file" 9
    held_file=""

    sleep 1
done