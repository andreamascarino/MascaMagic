#!/usr/bin/env python3
"""Prepara la voce di MascaMagic a partire dalla tabella delle voci di Kokoro.

La voce scelta da Andrea («Maschietto C», 16/12/2026) è una miscela a metà tra la voce
italiana `im_nicola` e la voce allegra `am_puck`. Il motore legge la voce numero 0, quindi
la miscela viene scritta al primo posto della tabella; le altre voci restano com'erano.
Tono più alto e velocità si regolano nell'app (`BundledVoice`).

Uso: prepara_voce.py voices.bin voce-mascamagic.bin
"""
import sys
from array import array

VOCI = 54                 # voci nella tabella di Kokoro v1.0
PER_VOCE = 510 * 1 * 256  # numeri per ogni voce
NICOLA, PUCK = 36, 18     # posti di im_nicola e am_puck
PESO_PUCK = 0.5


def main() -> int:
    origine, destinazione = sys.argv[1], sys.argv[2]
    tabella = array("f")
    with open(origine, "rb") as f:
        tabella.frombytes(f.read())
    if len(tabella) != VOCI * PER_VOCE:
        print(f"Tabella inattesa: {len(tabella)} numeri invece di {VOCI * PER_VOCE}", file=sys.stderr)
        return 1
    nicola = tabella[NICOLA * PER_VOCE:(NICOLA + 1) * PER_VOCE]
    puck = tabella[PUCK * PER_VOCE:(PUCK + 1) * PER_VOCE]
    miscela = array("f", (n * (1 - PESO_PUCK) + p * PESO_PUCK for n, p in zip(nicola, puck)))
    tabella[0:PER_VOCE] = miscela
    with open(destinazione, "wb") as f:
        tabella.tofile(f)
    print(f"Voce di MascaMagic scritta in {destinazione}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
