#!/bin/bash

# все файлы в подпапках (replace mapfile with while-read loop)
files=()
while IFS= read -r -d $'\0' file; do
    files+=("$file")
done < <(find -L ./*/ -type f -print0)


for file in "${files[@]#*/}"; do
    # создание папок в домашнем каталоге
    mkdir -p "$HOME/$(dirname "${file#*/}")"

    # создание ссылки с перезаписью существующего файла
    ln -sf "$PWD/$file" "$HOME/${file#*/}"
done

# плагины yazi из package.toml
if command -v ya >/dev/null; then
    ya pkg install
fi
