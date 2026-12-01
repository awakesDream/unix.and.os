
#!/bin/sh

DATA_DIR="/data" #В ней хранится путь к каталогу, в котором контейнеры будут создавать и удалять файлы.
#Потому что мы собираемся подключить к этому каталогу общий Docker Volume.
MUTEX="$DATA_DIR/lockfile" #Она хранит путь к служебному файлу синхронизации.

#Она нужна, чтобы не повторять одинаковый код при обработке ошибок.
fail() {
    echo "Ошибка: $1" >&2
    exit "${2:-1}" #Завершает выполнение программы.
#$2 — второй аргумент функции.

#Конструкция ${2:-1} означает: если второй аргумент передан, использовать его, иначе использовать 1.
}

[ -d "$DATA_DIR" ] || fail "каталог $DATA_DIR не существует" 2 #Проверяем, существует ли каталог
[ -w "$DATA_DIR" ] || fail "нет прав на запись в $DATA_DIR" 3
command -v flock >/dev/null 2>&1 || fail "flock не найден" 4

SELF_ID=$(cat /proc/sys/kernel/random/uuid) || fail "не удалось получить ID" 5 #Читает специальный системный файл Linux, который возвращает случайный UUID.
#Почему идентификатор уникальный?
#Потому что каждый контейнер запускает скрипт самостоятельно и получает свой UUID.

seq_no=0 #Счетчик файлов Важно: счётчик отдельный для каждого контейнера.
held_file="" #Создаём переменную для хранения имени файла, который сейчас принадлежит нашему контейнеру.
#Чтобы контейнер знал, какой именно файл ему нужно удалить после ожидания.

set -C #включает защиту от случайной перезаписи существующих файлов при перенаправлении вывода. 
#Это полезная «страховка» в скриптах, где важна безопасность данных.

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
