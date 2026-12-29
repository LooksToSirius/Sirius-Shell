// Markdown enxuto do chat da Moon -> HTML do subconjunto RichText do Qt.
// Sem dependencia externa. Tudo que vem da mensagem e escapado antes de
// virar HTML: a resposta da IA nunca injeta markup na shell.
// Suporta: paragrafos, **negrito**, *italico*, ~~riscado~~, `codigo`,
// blocos ```, # titulos, listas -/* e 1., > citacao, ---, links
// [texto](https://...) e tabelas | a | b |.

function escapeHtml(s) {
    return String(s === undefined || s === null ? "" : s)
        .replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;")
        .replace(/"/g, "&quot;");
}

function inline(text, pal) {
    // Codigo inline primeiro, protegido do resto da formatacao.
    var parts = String(text).split(/(`[^`\n]+`)/g);
    var out = "";
    for (var i = 0; i < parts.length; i++) {
        var part = parts[i];
        if (part.length > 2 && part.charAt(0) === "`"
                && part.charAt(part.length - 1) === "`") {
            out += "<font face=\"JetBrainsMono Nerd Font\" color=\""
                + pal.code + "\"><span style=\"background-color:"
                + pal.codeBg + ";\">&nbsp;" + escapeHtml(part.slice(1, -1))
                + "&nbsp;</span></font>";
            continue;
        }
        var s = escapeHtml(part);
        s = s.replace(/\[([^\]]+)\]\((https?:\/\/[^\s)]+|mailto:[^\s)]+)\)/g,
            "<a href=\"$2\" style=\"color:" + pal.link
            + ";text-decoration:none;\">$1</a>");
        s = s.replace(/\*\*([^*]+)\*\*/g, "<b>$1</b>");
        s = s.replace(/__([^_]+)__/g, "<b>$1</b>");
        s = s.replace(/~~([^~]+)~~/g, "<s>$1</s>");
        s = s.replace(/(^|[^*])\*([^*\n]+)\*/g, "$1<i>$2</i>");
        s = s.replace(/(^|[^_\w])_([^_\n]+)_/g, "$1<i>$2</i>");
        out += s;
    }
    return out;
}

function isTableSep(line) {
    return /^\s*\|?[\s:|-]+\|?\s*$/.test(line) && line.indexOf("-") >= 0
        && line.indexOf("|") >= 0;
}

function tableCells(line) {
    var s = line.trim();
    if (s.charAt(0) === "|") s = s.slice(1);
    if (s.charAt(s.length - 1) === "|") s = s.slice(0, -1);
    return s.split("|").map(function (c) { return c.trim(); });
}

function toHtml(md, palette) {
    var pal = palette || {};
    pal = {
        code: pal.code || "#c9b8ff",
        codeBg: pal.codeBg || "#2a2a35",
        link: pal.link || "#c9b8ff",
        muted: pal.muted || "#9a9aa5"
    };
    var lines = String(md === undefined || md === null ? "" : md)
        .replace(/\r\n?/g, "\n").split("\n");
    var html = "";
    var i = 0;
    function para(text) {
        return "<p style=\"margin-top:0px;margin-bottom:10px;\">"
            + inline(text, pal).replace(/\n/g, "<br/>") + "</p>";
    }
    while (i < lines.length) {
        var line = lines[i];
        if (/^\s*$/.test(line)) { i++; continue; }

        var fence = line.match(/^\s*```/);
        if (fence) {
            var code = [];
            i++;
            while (i < lines.length && !/^\s*```\s*$/.test(lines[i]))
                code.push(lines[i++]);
            i++; // fecha (ou fim do texto)
            html += "<table width=\"100%\" bgcolor=\"" + pal.codeBg
                + "\" cellpadding=\"10\" cellspacing=\"0\""
                + " style=\"margin-top:2px;margin-bottom:12px;\"><tr><td>"
                + "<pre style=\"margin:0px;\"><font"
                + " face=\"JetBrainsMono Nerd Font\" size=\"-1\">"
                + escapeHtml(code.join("\n")) + "</font></pre>"
                + "</td></tr></table>";
            continue;
        }

        var head = line.match(/^(#{1,4})\s+(.*)$/);
        if (head) {
            var size = ["+3", "+2", "+1", "+1"][head[1].length - 1];
            html += "<p style=\"margin-top:14px;margin-bottom:6px;\">"
                + "<font size=\"" + size + "\"><b>"
                + inline(head[2], pal) + "</b></font></p>";
            i++;
            continue;
        }

        if (/^\s*(-{3,}|\*{3,}|_{3,})\s*$/.test(line)) {
            html += "<hr/>"; i++; continue;
        }

        if (/^\s*>/.test(line)) {
            var quote = [];
            while (i < lines.length && /^\s*>/.test(lines[i]))
                quote.push(lines[i++].replace(/^\s*>\s?/, ""));
            html += "<table width=\"100%\" cellpadding=\"6\" cellspacing=\"0\""
                + " style=\"margin-bottom:10px;\"><tr>"
                + "<td width=\"3\" bgcolor=\"" + pal.link + "\"></td>"
                + "<td><font color=\"" + pal.muted + "\">"
                + inline(quote.join("\n"), pal).replace(/\n/g, "<br/>")
                + "</font></td></tr></table>";
            continue;
        }

        if (line.indexOf("|") >= 0 && i + 1 < lines.length
                && isTableSep(lines[i + 1])) {
            var headCells = tableCells(line);
            i += 2;
            var rows = [];
            while (i < lines.length && lines[i].indexOf("|") >= 0
                    && !/^\s*$/.test(lines[i]))
                rows.push(tableCells(lines[i++]));
            html += "<table width=\"100%\" cellpadding=\"6\" cellspacing=\"0\""
                + " style=\"margin-bottom:12px;\"><tr>";
            headCells.forEach(function (c) {
                html += "<td bgcolor=\"" + pal.codeBg + "\"><b>"
                    + inline(c, pal) + "</b></td>";
            });
            html += "</tr>";
            rows.forEach(function (r) {
                html += "<tr>";
                r.forEach(function (c) {
                    html += "<td>" + inline(c, pal) + "</td>";
                });
                html += "</tr>";
            });
            html += "</table>";
            continue;
        }

        var ul = /^\s*[-*+]\s+/.test(line);
        var ol = /^\s*\d+[.)]\s+/.test(line);
        if (ul || ol) {
            var tag = ul ? "ul" : "ol";
            html += "<" + tag
                + " style=\"margin-top:2px;margin-bottom:10px;\">";
            while (i < lines.length
                    && (ul ? /^\s*[-*+]\s+/ : /^\s*\d+[.)]\s+/).test(lines[i])) {
                var item = lines[i++]
                    .replace(ul ? /^\s*[-*+]\s+/ : /^\s*\d+[.)]\s+/, "");
                // Continuacao indentada da mesma entrada.
                while (i < lines.length && /^\s{2,}\S/.test(lines[i])
                        && !/^\s*[-*+]\s+/.test(lines[i])
                        && !/^\s*\d+[.)]\s+/.test(lines[i]))
                    item += " " + lines[i++].trim();
                item = item.replace(/^\[x\]\s+/i, "☑ ")
                           .replace(/^\[ \]\s+/, "☐ ");
                html += "<li style=\"margin-bottom:4px;\">"
                    + inline(item, pal) + "</li>";
            }
            html += "</" + tag + ">";
            continue;
        }

        var buf = [line];
        i++;
        while (i < lines.length && !/^\s*$/.test(lines[i])
                && !/^\s*```/.test(lines[i])
                && !/^#{1,4}\s+/.test(lines[i])
                && !/^\s*>/.test(lines[i])
                && !/^\s*[-*+]\s+/.test(lines[i])
                && !/^\s*\d+[.)]\s+/.test(lines[i])
                && !(lines[i].indexOf("|") >= 0 && i + 1 < lines.length
                     && isTableSep(lines[i + 1])))
            buf.push(lines[i++]);
        html += para(buf.join("\n"));
    }
    return html;
}

// Texto puro pra copiar: markdown sai, conteudo fica (codigo intacto).
function toPlainText(md) {
    var s = String(md === undefined || md === null ? "" : md)
        .replace(/\r\n?/g, "\n");
    s = s.replace(/^\s*```[^\n]*\n([\s\S]*?)^\s*```\s*$/gm, "$1");
    s = s.replace(/`([^`\n]+)`/g, "$1");
    s = s.replace(/\[([^\]]+)\]\((https?:\/\/[^\s)]+)\)/g, "$1 ($2)");
    s = s.replace(/\*\*([^*]+)\*\*/g, "$1").replace(/__([^_]+)__/g, "$1");
    s = s.replace(/~~([^~]+)~~/g, "$1");
    s = s.replace(/(^|[^*])\*([^*\n]+)\*/g, "$1$2");
    s = s.replace(/^#{1,4}\s+/gm, "");
    s = s.replace(/^\s*>\s?/gm, "");
    s = s.replace(/^\s*[-*+]\s+/gm, "• ");
    return s.trim();
}

if (typeof module !== "undefined" && module.exports)
    module.exports = { toHtml: toHtml, toPlainText: toPlainText,
                       escapeHtml: escapeHtml };
