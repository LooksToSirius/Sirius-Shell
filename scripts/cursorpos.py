#!/usr/bin/env python3
"""Posicao global do cursor durante o arrasto de menu.

A coordenada local do MouseArea de um menu que se move nao serve
pra acompanhar o cursor 1:1: ela desconta o quanto o menu ja
andou, os eventos chegam atrasados/coalescidos na Liverpool e o
menu parava no meio do caminho. Aqui a verdade e o cursorpos do
Hyprland, lido do socket IPC so enquanto o botao esta apertado
(o MenuMover liga e desliga este processo). Uma linha "x y" por
amostra, so quando muda.
"""
import os
import socket
import sys
import time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from hypr import find_signature, hypr_base


def cursorpos(sock_path):
    with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as s:
        s.settimeout(0.5)
        s.connect(sock_path)
        s.sendall(b"cursorpos")
        data = b""
        while True:
            chunk = s.recv(4096)
            if not chunk:
                break
            data += chunk
    x, y = data.decode().strip().split(",")
    return int(x), int(y)


def main():
    sig = find_signature()
    if not sig:
        return 1
    sock_path = os.path.join(hypr_base(), sig, ".socket.sock")
    last = None
    while True:
        try:
            pos = cursorpos(sock_path)
        except OSError:
            return 1
        if pos != last:
            last = pos
            try:
                print(pos[0], pos[1], flush=True)
            except BrokenPipeError:
                return 0
        time.sleep(1 / 120)


if __name__ == "__main__":
    sys.exit(main())
