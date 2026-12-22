# Prova del motore Brother sulla MFC-9140CDN

Un solo giro sul Mac di prova (iMac Pro Intel, macOS 15.7.9) raccoglie tutto: scoperta Bonjour,
connessione TCP alla porta 54921, saluto, geometria a 300 e 150 DPI, una scansione dal piano a
150 DPI e l'intero scambio di byte in esadecimale.

## Prima del blocco

1. Accendi la Brother e appoggia un foglio qualsiasi sul **piano** (vetro), lasciando vuoto l'alimentatore.
2. Apri l'ultima esecuzione riuscita del workflow **Release** su GitHub
   (Actions → Release) e scarica l'artifact **MascaMagic-‹versione›-‹build›** nella cartella Download.
   Non serve aprirlo: se Safari lo decomprime da solo va bene lo stesso.

## Blocco da incollare nel Terminale

```zsh
OUT=~/Desktop/MascaMagic-diagnostica-$(date +%Y%m%d-%H%M%S)
mkdir -p "$OUT" ~/MascaMagic-diag
{
echo "== Ricerca del download"
TROVATI=$( { mdfind -name MascaMagic-; mdfind -name MascaMagic.dmg; find ~ -maxdepth 3 \( -name 'MascaMagic-*' -o -name 'MascaMagic.dmg' \) -not -path '*/Library/*' 2>/dev/null; } | sort -u )
echo "$TROVATI"
TMPD=$(mktemp -d /tmp/mascamagic-zip.XXXXXX)
N=0
for F in ${(f)TROVATI}; do if [[ "$F" == *.zip ]]; then N=$((N+1)); ditto -x -k "$F" "$TMPD/$N"; fi; done
DMG=""
for F in ${(f)TROVATI} $TMPD/*/MascaMagic*.dmg(N); do if [[ "$F" == *MascaMagic*.dmg && -f "$F" ]]; then if [[ -z "$DMG" || "$F" -nt "$DMG" ]]; then DMG="$F"; fi; fi; done
echo "== DMG usato: $DMG"
if [[ -z "$DMG" ]]; then
echo "DMG NON TROVATO: scarica il DMG dalla pagina della Release e ripeti il blocco"
else
xattr -dr com.apple.quarantine "$DMG"
MNT=$(mktemp -d /tmp/mascamagic.XXXXXX)
hdiutil attach "$DMG" -nobrowse -readonly -mountpoint "$MNT"
echo "== Contenuto del DMG"
ls -la "$MNT" "$MNT/Strumenti"
cp -f "$MNT/Strumenti/mascamagic-diag" ~/MascaMagic-diag/
hdiutil detach "$MNT"
xattr -dr com.apple.quarantine ~/MascaMagic-diag
chmod +x ~/MascaMagic-diag/mascamagic-diag
ls -la ~/MascaMagic-diag
echo "== Prova con scoperta automatica"
~/MascaMagic-diag/mascamagic-diag --scansiona --uscita "$OUT/bonjour"
CODICE=$?
if [ "$CODICE" = 3 ]; then echo "== Prova con nome host"; ~/MascaMagic-diag/mascamagic-diag --host BRN30055C4D3DCF.local --scansiona --uscita "$OUT/host"; CODICE=$?; fi
echo "Codice di uscita: $CODICE"
fi
} 2>&1 | tee "$OUT/output.txt"
ditto -c -k --keepParent "$OUT" ~/Desktop/MascaMagic-diagnostica.zip
open -R ~/Desktop/MascaMagic-diagnostica.zip
```

## Cosa rimandare

- Il file `MascaMagic-diagnostica.zip` sulla Scrivania (contiene `output.txt` con quanto stampato e, nella sottocartella, `registro.txt` con lo scambio
  in esadecimale, `riepilogo.txt` e i JPG ricevuti).
- Se lo zip manca, l'output completo del Terminale.

## Codici di uscita

| Codice | Significato |
|---|---|
| 0 | tutto riuscito |
| 1 | qualcosa è fallito: il motivo è nel riepilogo |
| 2 | opzioni errate |
| 3 | nessun Brother trovato via Bonjour: il blocco riprova da solo con `--host BRN30055C4D3DCF.local` |

## Opzioni dello strumento

`mascamagic-diag --aiuto` le elenca tutte: `--host`, `--porta`, `--uscita`, `--scansiona`,
`--adf` (scansione dall'alimentatore), `--attesa` (secondi di scoperta Bonjour).
