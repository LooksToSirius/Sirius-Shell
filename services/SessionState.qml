pragma Singleton
import Quickshell
import QtQuick

// Estado da sessao que outros modulos precisam ler sem conhecer
// o Lock: hoje so "tela bloqueada", para o wallpaper animado
// pausar atras da tela de bloqueio em vez de renderizar a toa.
// Quem escreve e o Lock; ninguem destrava por aqui.
Singleton {
    property bool locked: false
}
