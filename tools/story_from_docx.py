#!/usr/bin/env python3
"""Wandelt die Story.docx (Bruno & Vanessa) in data/story.json um.

Aufruf (im Projektordner):
    pip install python-docx
    python tools/story_from_docx.py            (liest data/Story.docx)

Was gelesen wird:
  * Tabellen ab der 2. Tabelle: jede Zelle ist ein Event ("AA - Entfernungs-Event")
    oder ein Entscheidungs-Ergebnis ("AB – Trümmerteile einsammeln ...").
  * Überschriften "Ende N – Titel" + Absätze darunter: die Enden.

Regeln in den Zellen:
  S.E.P.P.: „...“     → S.E.P.P. spricht (Absätze bis zum schließenden “)
  normaler Satz        → Erzähltext (z. B. "Ein heftiger Ruck geht durch die Raumstation.")
  ...                  → kurze Pause
  Minispiel ...        → wird ignoriert – welche Minispiele wo laufen, steht unten in PLACEMENTS
  Entscheidung:        → danach folgen die zwei Antworten ("AB: Text")
  → XY - ...           → weiter zum Event XY bzw. → Ende N
"""
import json
import re
import sys
from pathlib import Path

import docx

# ---------------------------------------------------------------------------
# MINISPIELE IN DER STORY (Feedback 12. Dezember, abgestimmt mit der Projektleitung)
# Ein Eintrag = (Event, Anfang des Antworttextes, Minispiel). Das Minispiel läuft,
# nachdem man diese Antwort gewählt hat. Gewinnen/Verlieren ändert den Weg NICHT.
# Regeln (prüft tests/smoke_test.gd): erstes Spiel nach der 2. Entscheidung,
# 1–3 Spiele pro Weg, keines doppelt auf einem Weg.
# ---------------------------------------------------------------------------
USE_COMMS = True   # Funkverbindung ist optional. False = Ersatzbelegung laut Feedback.

PLACEMENTS = [
    # Ausweichmanöver
    ("AE", "Vorschriften für zukünftige", "dodge"),
    ("AL", "Neue Satelliten starten", "dodge"),
    ("BF", "Kreislauf der Knappheit", "dodge"),
    ("BE", "Nicht eingreifen", "dodge"),          # gilt auch für BI (nutzt das BE-Event)
    ("AP", "Nicht eingreifen", "dodge"),
    # Leck abdichten
    ("BA", "Den Satelliten zurücklassen", "leak"),
    ("AO", "Satelliten möglichst lange", "leak"),
    ("AN", "Nicht eingreifen", "leak"),
    # Trümmer zerkleinern (früher Abwehrlaser)
    ("AA", "Große Trümmerteile", "laser"),
    # Kontrollierter Absturz
    ("AA", "Trümmerteile einsammeln", "reentry"),
    ("AD", "Satelliten kontrolliert", "reentry"),
    ("AO", "Satelliten regelmäßig ersetzen", "reentry"),
    ("BE", "Gefährliche Objekte", "reentry"),
    ("AN", "Gefährliche Objekte", "reentry"),
    ("AP", "Gefährliche Objekte", "reentry"),
]
PLACEMENTS_COMMS = [
    ("BA", "Versuchen, den Satelliten", "comms"),
    ("AD", "Betrieb verlängern", "comms"),
    ("AE", "Einen ausgedienten", "comms"),
    ("BH", "Austauschbarkeit", "comms"),
    ("AM", "Austauschbarkeit", "comms"),
]
# Ohne Funkverbindung: BB, AG, AH, Ende 7 nach AM → Leck; Ende 13 → Ausweichmanöver; Ende 7 nach BH → nichts
PLACEMENTS_NO_COMMS = [
    ("BA", "Versuchen, den Satelliten", "leak"),
    ("AD", "Betrieb verlängern", "leak"),
    ("AE", "Einen ausgedienten", "leak"),
    ("AM", "Austauschbarkeit", "leak"),
]
SWAP_NO_COMMS = {("AO", "Satelliten möglichst lange"): "dodge"}

# Events, die in der Tabelle (noch) fehlen → ähnliches Event verwenden
FALLBACK_EVENTS = {
    "BI": "BE",   # "BI - Overflow-Event" fehlt → Text vom BE-Overflow-Event
}

# Einheitliche Schreibweise (wird beim Umwandeln automatisch korrigiert)
SPELLING = [
    (r"Micro[- ]?Schrott|Mikro-Schrott|Microschrott", "Mikroschrott"),
]

# Was S.E.P.P. vor und nach jedem Minispiel sagt. Das Ergebnis ändert den Weg nicht,
# deshalb klingt auch "lose" so, dass die Story danach weitergehen kann.
GAME_TEXTS = {
    "dodge": {
        "intro": "Achtung, Trümmer auf Kollisionskurs! Steuere die Station aus der Gefahrenzone – aber geh sparsam mit der Triebwerksenergie um.",
        "win": "Ausweichmanöver geglückt. Alle Trümmer sind an uns vorbeigeflogen.",
        "lose": "Ein paar Trümmer haben uns getroffen. Die Station hält – aber ohne Schäden ging es diesmal nicht.",
    },
    "leak": {
        "intro": "Druckverlust! Kleinste Trümmer haben die Hülle durchschlagen. Dichte die Lecks ab, bevor zu viel Luft entweicht!",
        "win": "Alle Lecks sind abgedichtet. Der Druck ist wieder stabil.",
        "lose": "Wir haben viel Luft verloren, aber die Notversorgung hat übernommen. Das war knapp.",
    },
    "laser": {
        "intro": "Ich richte den Laser auf die großen Trümmerteile. Zerkleinere sie – und beobachte genau, was dabei passiert.",
        "win": "Aus wenigen großen Teilen sind sehr viele kleine geworden. Die sind schwerer zu verfolgen – und genauso gefährlich.",
        "lose": "Aus wenigen großen Teilen sind sehr viele kleine geworden. Die sind schwerer zu verfolgen – und genauso gefährlich.",
    },
    "reentry": {
        "intro": "Wir bremsen den Satelliten ab, damit er kontrolliert in die Atmosphäre eintritt. Ziel ist das offene Meer, weit weg von Menschen.",
        "win": "Genau im Zielgebiet. Was nicht verglüht ist, liegt jetzt sicher am Meeresgrund.",
        "lose": "Der Eintritt war nicht ganz genau. Einige Teile sind außerhalb des Zielgebiets niedergegangen – zum Glück ohne Schaden.",
    },
    "comms": {
        "intro": "Ich baue eine Funkverbindung zum Satelliten auf. Halte die Frequenz, bis das Signal stabil ist!",
        "win": "Verbindung steht. Der Satellit antwortet wieder.",
        "lose": "Das Signal war schwach, aber ein paar Daten sind durchgekommen. Damit können wir arbeiten.",
    },
}

# Der Anfang steht nicht in der Tabelle, sondern im Figma.
INTRO = [
    "Wir schreiben das Jahr 20XX. Gemeinsam mit deinem Bordroboter befindest du dich auf der "
    "Space Station XY. Eure Mission: den Orbit möglichst nachhaltig nutzen.",
    "Dein Roboter kann Risiken berechnen und Lösungen vorschlagen, doch welche Entscheidung "
    "langfristig die beste ist, weiß auch er nicht immer. Es liegt an dir, die besten "
    "Entscheidungen für die Zukunft zu treffen.",
]
START = {
    "lines": [
        {"who": "sepp", "fx": "alarm",
         "text": "Warnung! Ein Satellit nähert sich mit hoher Geschwindigkeit unserer "
                 "Position. Seine Flugbahn kreuzt unsere eigene. Eine Kollision ist wahrscheinlich."},
        # Erklärt beide Optionen vor der ersten Entscheidung (Feedback: Intro)
        {"who": "sepp",
         "text": "Wir können sofort ausweichen – das kostet allerdings wertvollen Treibstoff. Oder ich "
                 "berechne die Flugbahn neu: Vielleicht verfehlt er uns, aber dann bleibt kaum Zeit zu reagieren."},
    ],
    "choices": [
        {"text": "Wir weichen sofort aus!", "goto": "R:t1:AA"},
        {"text": "Berechne die Flugbahn erneut!", "goto": "R:t1:BA"},
    ],
}

DASH = r"\s*[-–—]\s*"
EVENT_HEAD = re.compile(r"^([A-Z]{2})" + DASH + r"(.+)-Event\s*$")
RESULT_HEAD = re.compile(r"^(Ende\s*[\d.]+|[A-Z]{2})\s*(?:[-–—:])\s*(.+)$")
OPTION = re.compile(r"^(Ende\s*[\d.]+|[A-Z]{2})\s*:?\s+(.+)$")
GOTO = re.compile(r"^→\s*(Ende\s*[\d.]+|[A-Z]{2})\b")


def norm(s: str) -> str:
    return re.sub(r"[^a-z0-9äöüß]", "", s.lower())


def label(s: str) -> str:
    return re.sub(r"\s+", " ", s.strip())


def parse_body(lines):
    """Zerlegt den Zelltext in Sprechzeilen, Optionen und Sprungziel."""
    out, options, goto = [], [], None
    in_quote = False
    in_options = False
    for raw in lines:
        s = raw.strip()
        if not s:
            continue
        m = GOTO.match(s)
        if m:
            goto = label(m.group(1))
            in_quote = False
            continue
        if s.startswith("Entscheidung"):
            in_options = True
            in_quote = False
            continue
        if in_options:
            m = OPTION.match(s)
            if m:
                text = m.group(2).strip().rstrip(".")
                options.append({"code": label(m.group(1)), "text": text + ("" if text.endswith("?") else ".")})
            continue
        if s.lower().startswith("minispiel"):
            out.append({"who": "game_hint", "text": s})
            continue
        if s in ("...", "…"):
            out.append({"who": "pause"})
            in_quote = False
            continue
        starts = False
        if s.startswith("S.E.P.P.:"):
            s = s[len("S.E.P.P.:"):].strip()
            starts = True
        if s.startswith("„"):
            s = s[1:]
            starts = True
        if starts or in_quote:
            closes = s.endswith("“") or s.endswith("“?") or s.endswith('"')
            s = s.rstrip("“\"").strip()
            s = re.sub(r"\.\?$", ".", s)
            out.append({"who": "sepp", "text": s})
            in_quote = not closes
        else:
            fx = ""
            if "Ruck" in s or "Kollision" in s:
                fx = "shake"
            elif "Warnsignal" in s or "Alarm" in s:
                fx = "alarm"
            line = {"who": "narrator", "text": s}
            if fx:
                line["fx"] = fx
            out.append(line)
    return out, options, goto


def strip_hints(lines):
    """Entfernt "Minispiel …"-Hinweise aus dem Word-Text (Minispiele kommen aus PLACEMENTS)."""
    return [l for l in lines if l["who"] != "game_hint"]


def sentences(text):
    return [x.strip() for x in re.split(r"(?<=[.!?])\s+", text) if x.strip()]


def dedupe(nodes):
    """Wenn ein Event mit genau dem Text beginnt, der direkt davor schon kam (AF, AJ …),
    werden diese doppelten Sätze übersprungen."""
    incoming = {}
    for nid, n in nodes.items():
        if "goto" in n:
            incoming.setdefault(n["goto"], []).append(nid)
    for eid, srcs in incoming.items():
        if len(srcs) != 1 or not eid.startswith("E:"):
            continue
        before = {norm(x) for l in nodes[srcs[0]]["lines"] for x in sentences(l.get("text", ""))}
        lines = nodes[eid]["lines"]
        while lines and lines[0].get("who") == "sepp":
            rest = sentences(lines[0]["text"])
            while rest and norm(rest[0]) in before:
                rest.pop(0)
            if not rest:
                lines.pop(0)
                continue
            lines[0]["text"] = " ".join(rest)
            break


def place_games(nodes):
    """Setzt die Minispiele laut PLACEMENTS an den Anfang des jeweiligen Ergebnisses."""
    places = [p for p in PLACEMENTS]
    if USE_COMMS:
        places += PLACEMENTS_COMMS
    else:
        places = [(e, t, SWAP_NO_COMMS.get((e, t), g)) for e, t, g in places] + PLACEMENTS_NO_COMMS
    for ev_code, prefix, game in places:
        ev = nodes.get("E:" + ev_code)
        hits = [c for c in (ev or {}).get("choices", []) if norm(c["text"]).startswith(norm(prefix))]
        if not hits:
            print("WARNUNG: Minispiel-Stelle nicht gefunden:", ev_code, prefix, file=sys.stderr)
            continue
        res = nodes[hits[0]["goto"]]
        if not any(l.get("who") == "game" for l in res["lines"]):
            res["lines"].insert(0, {"who": "game", "id": game})


def fix_spelling(obj):
    if isinstance(obj, str):
        for pat, rep in SPELLING:
            obj = re.sub(pat, rep, obj)
        return obj
    if isinstance(obj, list):
        return [fix_spelling(x) for x in obj]
    if isinstance(obj, dict):
        return {k: fix_spelling(v) for k, v in obj.items()}
    return obj


def main(path):
    d = docx.Document(path)
    nodes = {"START": START}
    events = {}   # Code → Node-ID
    pending_results = []  # (table, code, header_text, lines, goto)

    for ti, table in enumerate(d.tables[1:], 1):
        seen = set()
        table_events = []
        for row in table.rows:
            for cell in row.cells:
                text = cell.text.strip()
                if not text or text in seen:
                    continue
                seen.add(text)
                head, *rest = text.split("\n")
                head = head.strip()
                body, options, goto = parse_body(rest)
                m = EVENT_HEAD.match(head)
                if m and options:
                    code = m.group(1)
                    nid = "E:" + code
                    events[code] = nid
                    nodes[nid] = {"title": label(head), "lines": strip_hints(body), "options": options, "table": ti}
                    table_events.append(nid)
                    continue
                m = RESULT_HEAD.match(head)
                if not m:
                    print("WARNUNG: Zelle nicht erkannt:", head, file=sys.stderr)
                    continue
                code = label(m.group(1))
                nid = "R:t%d:%s" % (ti, code)
                if nid in nodes:   # doppelter Code in derselben Tabelle (Tippfehler) → Text unterscheidet
                    nid += "#2"
                nodes[nid] = {"title": label(head), "code": code, "head_text": m.group(2),
                              "lines": strip_hints(body), "next": goto, "table": ti}
        # Optionen der Events dieser Tabelle mit Ergebnissen derselben Tabelle verbinden
        for eid in table_events:
            ev = nodes[eid]
            choices = []
            for opt in ev.pop("options"):
                cands = [k for k, n in nodes.items()
                         if k.startswith("R:t%d:" % ti) and "head_text" in n]
                # 1. passender Text (fängt vertauschte Nummern ab), 2. passender Code
                best = [k for k in cands if norm(nodes[k]["head_text"]).startswith(norm(opt["text"])[:25])]
                if not best:
                    best = [k for k in cands if nodes[k]["code"] == opt["code"]]
                if not best:
                    print("WARNUNG: kein Ergebnis für", eid, opt, file=sys.stderr)
                    continue
                choices.append({"text": opt["text"], "goto": best[0]})
            ev["choices"] = choices

    # Sprungziele auflösen
    for nid, n in nodes.items():
        nxt = n.pop("next", None)
        n.pop("head_text", None)
        if nxt is None:
            continue
        if nxt.startswith("Ende"):
            n["ending"] = nxt.split()[-1].split(".")[0]
        elif nxt in events:
            n["goto"] = events[nxt]
        elif FALLBACK_EVENTS.get(nxt) in events:
            n["goto"] = events[FALLBACK_EVENTS[nxt]]
            print("HINWEIS: Event %s fehlt in der Tabelle, verwende %s" % (nxt, FALLBACK_EVENTS[nxt]), file=sys.stderr)
        else:
            print("WARNUNG: Ziel fehlt:", nid, "→", nxt, file=sys.stderr)

    # Enden aus den Überschriften
    endings, cur = {}, None
    for p in d.paragraphs:
        t = p.text.strip()
        if not t:
            continue
        m = re.match(r"^Ende\s*(\d+)" + DASH + r"(.+)$", t)
        if p.style.name.startswith("Heading") and m:
            cur = {"title": m.group(2).strip(), "time": "", "paragraphs": []}
            endings[m.group(1)] = cur
        elif cur is not None:
            if not cur["time"]:
                cur["time"] = t
            else:
                cur["paragraphs"].append(t)

    dedupe(nodes)
    place_games(nodes)

    for n in nodes.values():
        n.pop("code", None)
        n.pop("table", None)

    story = {
        "_info": "Automatisch erzeugt aus Story.docx mit tools/story_from_docx.py – Texte am besten im Word ändern und neu erzeugen.",
        "characters": {"sepp": {"name": "S.E.P.P"}, "robin": {"name": "Kind"}},
        "intro": INTRO,
        "games": GAME_TEXTS,
        "start": "START",
        "nodes": nodes,
        "endings": endings,
    }
    story = fix_spelling(story)
    out = Path(__file__).resolve().parent.parent / "data" / "story.json"
    out.write_text(json.dumps(story, ensure_ascii=False, indent=1), encoding="utf-8")
    print("geschrieben:", out, "-", len(nodes), "Knoten,", len(endings), "Enden")


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else str(Path(__file__).resolve().parent.parent / "data" / "Story.docx"))
