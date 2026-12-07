#!/bin/bash
set -euo pipefail

if [[ $# != 1 && $# != 2 ]] || [[ $# == 2 && $2 != --solo-lectura ]]; then
    echo "Uso: bash montar_ensayo.sh DIRECTORIO_NUEVO [--solo-lectura]" >&2
    exit 2
fi
mkdir "$1"
export LC_ALL=C
origen=$(cd "$(dirname "$0")" && pwd)
cd "$1"

pdftoppm -scale-to-x 1280 -scale-to-y 720 -png "$origen/5A_Rivera_Alex.pdf" lamina
presupuesto=(20 35 35 35 40 40 45)
printf 'lamina\tinicio_s\taudio_s\ttramo_s\n' > cronometraje.tsv
inicio=0
i=0
while IFS= read -r frase; do
    [[ -n $frase ]]
    numero=$((i + 1))
    if [[ ${2:-} == --solo-lectura ]]; then
        audio=sin_pista
        tramo=${presupuesto[i]}
        ffmpeg -nostdin -v error -loop 1 -framerate 25 -i "lamina-$numero.png" -t "$tramo" \
            -c:v libx264 -preset fast -pix_fmt yuv420p "tramo-$numero.mp4"
    else
        say -v Mónica -r 145 -o "voz-$numero.aiff" "$frase" < /dev/null
        audio=$(ffprobe -v error -show_error -show_entries format=duration -of csv=p=0 "voz-$numero.aiff")
        tramo=$(awk -v voz="$audio" 'BEGIN {
            if (voz !~ /^[0-9]+(\.[0-9]+)?$/ || voz < 1) exit 1
            print int(voz + 0.999999) + 2
        }') || { echo "La voz de la lámina $numero no produjo audio utilizable." >&2; exit 1; }
        ffmpeg -nostdin -v error -loop 1 -framerate 25 -i "lamina-$numero.png" -i "voz-$numero.aiff" \
            -af apad -t "$tramo" -c:v libx264 -preset fast -pix_fmt yuv420p \
            -ar 24000 -ac 1 -c:a aac "tramo-$numero.mp4"
    fi
    printf "file 'tramo-%d.mp4'\n" "$numero" >> segmentos.txt
    printf '%d\t%d\t%s\t%d\n' "$numero" "$inicio" "$audio" "$tramo" >> cronometraje.tsv
    inicio=$((inicio + tramo))
    i=$numero
done < "$origen/guion.txt"
[[ $i == 7 ]]
ffmpeg -nostdin -v error -f concat -safe 0 -i segmentos.txt -c copy -movflags +faststart ensayo.mp4
duracion=$(ffprobe -v error -show_error -show_entries format=duration -of csv=p=0 ensayo.mp4)
printf 'total_video_s\t%s\n' "$duracion" >> cronometraje.tsv
awk -v segundos="$duracion" 'BEGIN { exit (segundos > 300 || segundos <= 0) }'
