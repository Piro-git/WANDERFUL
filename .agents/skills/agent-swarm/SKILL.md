---
name: agent-swarm
description: Größere Aufgaben auf mehrere Agents verteilen, ohne dass sie sich in die Quere kommen. Verwenden, wenn der Owner einen Swarm, mehrere Agents oder parallele Arbeit wünscht, und von jedem Agent, der einen Auftrag aus einem Swarm-Board bekommt.
---

# Agent-Swarm

Ein Agent leitet, die anderen bekommen je einen abgeschlossenen Auftrag. Der
gemeinsame Stand liegt im Board unter `docs/handoff/`, nicht im Chat.

## Leitung

1. Zuerst den echten Stand prüfen: GitHub, laufende Threads, Live-Dienste,
   Plattenplatz. Protokolle können veraltet sein.
2. Nur aufteilen, was sich unabhängig lösen lässt. Brauchen zwei Aufträge
   dieselbe Datei, sind sie ein Auftrag oder laufen nacheinander.
3. Board anlegen: Auftrag, Branch, eigene Dateien, Status. Vor dem Start pushen.
4. Jeder Auftrag steht für sich, denn der Agent kennt den Chat nicht. Er nennt
   Ziel und Zweck, bekannte Fakten mit Quelle, eigene und gesperrte Dateien,
   Grenzen, Prüfungen und das Format der Rückgabe.
5. Ergebnisse selbst prüfen: Diff lesen, wichtige Behauptungen nachmessen, Tests
   auf dem zusammengeführten Stand ausführen. „Fertig“ eines Agents ist kein Beleg.
6. Heikle Teile prüft ein neuer Agent, der sie nicht geschrieben hat, möglichst
   mit einem anderen Modell.
7. Nur die Leitung führt Branches zusammen und ändert das Board.

## Jeder Agent

- Im eigenen Checkout den genannten Branch anlegen. Nie in fremden Arbeitskopien
  schreiben, auch nicht kurz.
- Nur die eigenen Dateien ändern. Ist außerhalb etwas falsch, nicht reparieren,
  sondern mit Datei, Zeile und Vorschlag melden.
- Nichts nach außen ohne ausdrückliche Freigabe im Auftrag: kein Merge nach
  `main`, kein Deploy, keine Änderung an Datenbank, Domain, App Store Connect
  oder Superwall, keine Käufe. Lesen ist erlaubt. Werte von Geheimnissen nie
  anzeigen.
- Auf diesem Mac läuft höchstens ein Xcode-Build gleichzeitig. Ohne Zusage im
  Auftrag keinen starten.
- Keine weiteren Agents starten.
- Fertige Teile committen und den eigenen Branch pushen.

## Rückgabe

Höchstens eine Seite: Ergebnis in zwei Sätzen, Branch und Commit, was geprüft
wurde und was nicht, Funde außerhalb der eigenen Dateien, offene Entscheidungen
für den Owner mit Empfehlung. Gemessenes und Vermutetes trennen.
