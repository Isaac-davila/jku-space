#!/usr/bin/env python3
"""Wandelt die Story.docx (Bruno & Vanessa) in data/story.json um.

Aufruf (im Projektordner):
    pip install python-docx
    python tools/story_from_docx.py Story.docx

Was gelesen wird:
  * Tabellen ab der 2. Tabelle: jede Zelle ist ein Event ("AA - Entfernungs-Event")
    oder ein Entscheidungs-Ergebnis ("AB – Trümmerteile einsammeln ...").
  * Überschriften "Ende N – Titel" + Absätze darunter: die Enden.

Regeln in den Zellen:
  S.E.P.P.: „...“     → S.E.P.P. spricht (Absätze bis zum schließenden “)
  normaler Satz        → Erzähltext (z. B. "Ein heftiger Ruck geht durch die Raumstation.")
  ...                  → kurze Pause
  Minispiel ...        → Minispiel (welches, steht unten in MINIGAMES)
  Entscheidung:        → danach folgen die zwei Antworten ("AB: Text")
  → XY - ...           → weiter zum Event XY bzw. → Ende N
"""
import json
import re
import sys
from pathlib import Path

import docx

# Welches Minispiel bei welchem Ergebnis läuft (Ergebnis-Code → [Spiel, Position]).
# Position: "start" = vor dem Text, sonst Index des Absatzes, nach dem es kommt.
MINIGAMES = {
    "AA": ("dodge", "start"),       # sofort ausweichen → Ausweichmanöver
    "BA": ("leak", "after_narration"),  # Satellit streift die Hülle → Leck abdichten
    "AB": ("capture", "start"),     # Trümmer einsammeln → Netzwerfer
    "AC": ("laser", "start"),       # Trümmer zerkleinern → Abwehrlaser (Kessler-Lektion)
    "BB": ("comms", "start"),       # Satellit reparieren → Signal wiederherstellen
}
# Zusätzlich nach Text (weil die Ende-8-Nummern in einer Tabelle vertauscht sind)
TEXT_GAMES = {
    "gefährlicheobjekteentfernen": ("capture", "start"),       # Overflow → gefährliche Objekte entfernen
    "ressourcensparen": ("shield", "start"),                   # AC → kein Laser, Station selbst schützen
    "satellitenkontrolliertverglühen": ("reentry", "start"),   # AD → kontrolliert verglühen lassen
    "ausgefallenesatellitenersetzen": ("traffic", "start"),    # BC → neue Satelliten einplanen
    "datengemeinsamnutzen": ("cables", "start"),               # AG → Daten teilen
    "bauteilebergenundwiederverwenden": ("recycling", "start"),  # AH → Recycling
    "aufdiewichtigstendienste": ("power", "start"),            # AL → Energie verteilen
    "indieentwicklungmodularer": ("module", "start"),          # AK → modulare Satelliten
    "satellitenmöglichstlangenutzen": ("refuel", "start"),     # AO → Satelliten betanken
}
# Events, die in der Tabelle (noch) fehlen → ähnliches Event verwenden
FALLBACK_EVENTS = {
    "BI": "BE",   # "BI - Overflow-Event" fehlt → Text vom BE-Overflow-Event
}

# Text nach jedem Minispiel (Black Screen): was ist passiert und was bedeutet das?
GAME_TEXTS = {
    "dodge": {
        "win": "Ausweichmanöver geglückt! Auch die echte ISS muss immer wieder Trümmern ausweichen – jedes Manöver kostet Treibstoff.",
        "lose": "Die Station wurde getroffen. Im Orbit fliegen Trümmer mit bis zu 28.000 km/h – schon kleine Teile richten großen Schaden an.",
    },
    "leak": {
        "win": "Leck abgedichtet! Winzige Trümmer kann niemand verfolgen. Raumstationen schützen sich deshalb mit mehrlagigen Schutzschilden.",
        "lose": "Zu viel Druck verloren. Gegen kleinste Trümmer hilft nur Schutz – ausweichen kann man ihnen nicht.",
    },
    "laser": {
        "win": "Jeder Treffer hat neue, kleinere Trümmer erzeugt. Zerkleinern macht das Problem größer – so beginnt das Kessler-Syndrom.",
        "lose": "Jeder Treffer hat neue, kleinere Trümmer erzeugt. Zerkleinern macht das Problem größer – so beginnt das Kessler-Syndrom.",
    },
    "comms": {
        "win": "Verbindung wiederhergestellt – Reparatur erfolgreich! Der Satellit sendet wieder: GPS, Wetterdaten und Notrufe funktionieren.",
        "lose": "Keine Verbindung. Der Satellit bleibt stumm – und kreist ab jetzt als weiteres Stück Schrott durch den Orbit.",
    },
    "capture": {
        "win": "Trümmer eingefangen! Netze und Greifarme werden wirklich im All getestet – aber jede Bergung ist aufwendig und teuer.",
        "lose": "Nicht genug eingefangen. Aufräumen im All ist schwierig – deshalb ist es so wichtig, gar nicht erst neuen Müll zu erzeugen.",
    },
    "shield": {
        "win": "Station geschützt! Teile unter 1 cm kann niemand verfolgen – Raumstationen haben dafür mehrlagige Schutzschilde.",
        "lose": "Zu viele Treffer. Gegen Mikro-Schrott kann man nicht ausweichen – nur Schutz hilft, und der hält nicht ewig.",
    },
    "reentry": {
        "win": "Sicher versenkt! Große Satelliten werden gezielt über dem Südpazifik zum Absturz gebracht – am Point Nemo, weit weg von Menschen.",
        "lose": "Daneben. Ohne genaue Planung bleibt ein Satellit als Schrott im Orbit – oder Teile, die nicht verglühen, fallen über bewohntem Gebiet herunter.",
    },
    "cables": {
        "win": "Daten geteilt! Nur wenn alle Länder ihre Bahndaten teilen, können Satelliten rechtzeitig ausweichen.",
        "lose": "Nicht alle Länder haben die Daten bekommen. Wer nicht weiß, wo die Trümmer sind, kann ihnen nicht ausweichen.",
    },
    "recycling": {
        "win": "Gut sortiert! Intakte Teile werden wiederverwendet, Schrott wird Rohstoff, große tote Satelliten kommen in den Friedhofsorbit.",
        "lose": "Zu wenig sortiert. Recycling im All ist noch Zukunftstechnik – aber jedes wiederverwendete Teil ist ein Teil weniger Müll.",
    },
    "module": {
        "win": "Alle Satelliten repariert! Wer Module austauschen kann, muss nicht gleich einen ganzen neuen Satelliten starten.",
        "lose": "Nicht alle repariert. Ohne passende Ersatzteile wird aus einem fast funktionierenden Satelliten Schrott.",
    },
    "power": {
        "win": "Versorgung gehalten! Aber nicht alle Dienste konnten laufen – bei Knappheit verliert immer jemand.",
        "lose": "Die Versorgung ist zusammengebrochen. Fehlen Satelliten, merken das zuerst Notrufe, Navigation und Wetterwarnungen.",
    },
    "refuel": {
        "win": "Alle betankt! Servicemissionen wie MEV-1 (2020) verlängern das Leben von Satelliten – statt sie zu ersetzen.",
        "lose": "Nicht alle betankt. Ohne Treibstoff kann ein Satellit nicht mehr ausweichen – und wird selbst zur Gefahr.",
    },
    "traffic": {
        "win": "Alle Satelliten sicher eingeplant! Der Platz im Orbit ist begrenzt – und er gehört allen Ländern gemeinsam.",
        "lose": "Zu viele Warnungen. Wer Satelliten auf volle oder verschmutzte Bahnen schickt, riskiert die nächste Kollision.",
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


def place_game(code, head_text, lines):
    spec = MINIGAMES.get(code)
    for key, val in TEXT_GAMES.items():
        if norm(head_text).startswith(key):
            spec = val
    if spec is None:
        return [l for l in lines if l["who"] != "game_hint"]
    game, where = spec
    lines = [l for l in lines if l["who"] != "game_hint"]
    item = {"who": "game", "id": game}
    if where == "after_narration":
        for i, l in enumerate(lines):
            if l["who"] == "narrator":
                return lines[: i + 1] + [item] + lines[i + 1:]
    return [item] + lines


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
                    nodes[nid] = {"title": label(head), "lines": body, "options": options, "table": ti}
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
                              "lines": place_game(code, m.group(2), body), "next": goto, "table": ti}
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

    # Minispiel verloren → die andere Antwort derselben Entscheidung wird ausgelöst.
    # Gilt nur, wenn das Minispiel die Entscheidung selbst ist (steht ganz am Anfang des Ergebnisses).
    for n in list(nodes.values()):
        ch = n.get("choices", [])
        if len(ch) != 2:
            continue
        for i in (0, 1):
            res = nodes[ch[i]["goto"]]
            if res["lines"] and res["lines"][0].get("who") == "game":
                res["on_lose"] = ch[1 - i]["goto"]
                res["lose_text"] = ch[1 - i]["text"]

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
    out = Path(__file__).resolve().parent.parent / "data" / "story.json"
    out.write_text(json.dumps(story, ensure_ascii=False, indent=1), encoding="utf-8")
    print("geschrieben:", out, "-", len(nodes), "Knoten,", len(endings), "Enden")


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else "Story.docx")
