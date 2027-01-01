#!/bin/sh
# Recompila os .frag.qsb dos wallpapers animados a partir dos
# .frag em assets/wallpapers-shader/shaders. Precisa do qsb do
# Qt Shader Tools (pacote qt6-shadertools no Arch). Os .qsb ja
# vao prontos no repo; isto e so para quem editar um shader.
set -e
cd "$(dirname "$0")/../assets/wallpapers-shader/shaders"
QSB=$(command -v qsb || command -v qsb-qt6 || true)
if [ -z "$QSB" ]; then
    echo "qsb nao encontrado: instale o Qt Shader Tools" >&2
    exit 1
fi
for f in *.frag; do
    "$QSB" --glsl "100 es,120,150" -o "$f.qsb" "$f"
    echo "$f.qsb"
done
