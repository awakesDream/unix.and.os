#!/bin/sh

exceptions() {
    echo "Ошибка: $1" >&2
    exit "$2"
}

if [ $# -eq 0 ]; then exceptions "укажите файл" 1; fi
file="$1"

abs_file=$(cd -P "$(dirname "$file")" && pwd)/$(basename "$file")
src_dir=$(dirname "$abs_file")

if [ ! -f "$abs_file" ] || [ ! -r "$abs_file" ]; then
    exceptions "файл не найден или не читается" 2
fi

outputName=$(sed -n 's/^[[:space:]]*[%#/]*[[:space:]]*Output:[[:space:]]*//p' "$abs_file" | sed -n '1p' | tr -d '\r')
if [ -z "$outputName" ]; then
    exceptions "не найден комментарий Output:" 3
fi

case "$outputName" in
    */*) exceptions "имя выходного файла не должно содержать '/'" 3 ;;
esac

tmpDir=$(mktemp -d) || exceptions "не удалось создать временный каталог" 4

exit_handler() {
    rc=$?
    trap - EXIT
    rm -rf "$tmpDir"
    exit "$rc"
}
trap exit_handler EXIT HUP INT QUIT PIPE TERM

cd "$tmpDir" || exceptions "не удалось перейти во временный каталог" 5

ext="${abs_file##*.}"
case "$ext" in
    c)
        cc "$abs_file" -o "./$outputName" || exceptions "ошибка C" 6
        ;;
    cpp)
        c++ "$abs_file" -o "./$outputName" || exceptions "ошибка C++" 6
        ;;
    tex)
        baseName=$(basename "$abs_file" .tex)
        pdflatex -interaction=nonstopmode -halt-on-error "$abs_file" >/dev/null \
            || exceptions "ошибка LaTeX" 6
        mv "./$baseName.pdf" "./$outputName.pdf" || exceptions "не удалось получить PDF" 7
        outputName="$outputName.pdf"
        ;;
    *)
        exceptions "неизвестный формат файла" 8
        ;;
esac

mv "./$outputName" "$src_dir/$outputName" || exceptions "не удалось переместить результат" 7

echo "Сборка завершена успешно"
exit 0