#!/bin/bash
D="$(cd "$(dirname "$0")/.." && pwd)"
SK=/c/Users/Marcelo/.claude/skills/aws-diagrama-tobe/scripts/render_server.py
(python "$SK" 8766 "$D" &) ; sleep 2
"/c/Program Files (x86)/Microsoft/Edge/Application/msedge.exe" --headless=new --disable-gpu --window-size=2000,1700 --virtual-time-budget=60000 --dump-dom "http://127.0.0.1:8766/render.html?file=arquitectura-cleanmarket-tobe.drawio&w=3800" 2>/dev/null | grep -o 'id="st"[^<]*'
for p in $(netstat -ano | grep ":8766 " | grep LISTEN | awk '{print $5}' | sort -u); do taskkill //PID $p //F >/dev/null 2>&1; done
