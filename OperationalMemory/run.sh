#!/bin/bash
set -euo pipefail
umask 077
export PATH="$HOME/Desktop/SolSearch/.venv/bin:$PATH"
export PYTHONPATH="$PWD/Tools:$HOME/Desktop/SolSearch"
d=Build/v62
test ! -e "$d" || { echo "Preserve previous runs. Use a fresh checkout."; exit 1; }
shasum -a 256 -c OperationalMemory/input.sha
python OperationalMemory/events.py
cmp OperationalMemory/manifest.json "$d/manifest.json"
python -u OperationalMemory/learn.py route > "$d/route.log"
python -u OperationalMemory/learn.py dialogue > "$d/dialogue.log"
python -u OperationalMemory/learn.py long > "$d/long.log"
python OperationalMemory/measure.py features
python OperationalMemory/measure.py score
python -u OperationalMemory/slots.py > "$d/slots.log"
bash OperationalMemory/native.sh
bash OperationalMemory/native.sh slots
python OperationalMemory/verify.py
python OperationalMemory/report.py
shasum -a 256 -c OperationalMemory/input.sha
