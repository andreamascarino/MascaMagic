# Diagnosi di uno scanner eSCL/AirScan (HP Envy di modello ignoto)

`mascamagic-diag` senza opzioni fa tutto in un solo giro: cerca via Bonjour gli scanner `_uscan._tcp`,
`_uscans._tcp` e `_scanner._tcp`, e per ogni scanner eSCL scrive record TXT completo, `ScannerCapabilities` e
`ScannerStatus` (anche gli XML grezzi), poi esegue una scansione a 150 DPI a colori dal piano. Tutto lo scambio HTTP
finisce nel registro: se qualcosa non va, basta questo giro per correggere da remoto.

Mac di destinazione: Apple Silicon (arm64). Scanner: HP Envy di modello ignoto, in rete locale.

## Prima del blocco

1. Accendi lo scanner, collegato alla stessa rete del Mac, e appoggia un foglio sul vetro.
2. Monta il volume `MascaMagic` (il DMG): lo strumento sta in `Strumenti`. In alternativa basta che sia già in `~/MascaMagic-diag/`.
3. Al primo avvio macOS può chiedere il permesso per la rete locale: consentilo.

## Blocco da incollare nel Terminale

```zsh
OUT=~/Desktop/MascaMagic-diagnostica-$(date +%Y%m%d-%H%M%S)
mkdir -p "$OUT" ~/MascaMagic-diag
{
if [ -f /Volumes/MascaMagic/Strumenti/mascamagic-diag ]; then cp -f /Volumes/MascaMagic/Strumenti/mascamagic-diag ~/MascaMagic-diag/; fi
xattr -dr com.apple.quarantine ~/MascaMagic-diag
chmod +x ~/MascaMagic-diag/mascamagic-diag
ls -la ~/MascaMagic-diag
~/MascaMagic-diag/mascamagic-diag --scansiona --uscita "$OUT/diagnostica"
echo "Codice di uscita: $?"
} 2>&1 | tee ~/Desktop/MascaMagic-output.txt
cp ~/Desktop/MascaMagic-output.txt "$OUT/output.txt"
ditto -c -k --keepParent "$OUT" ~/Desktop/MascaMagic-diagnostica-escl.zip
echo "Zip pronto: $HOME/Desktop/MascaMagic-diagnostica-escl.zip"
open -R ~/Desktop/MascaMagic-diagnostica-escl.zip
```

## Cosa rimandare

Il file `MascaMagic-diagnostica-escl.zip` sulla Scrivania: contiene `output.txt`, `registro.txt` (scambio HTTP completo),
`riepilogo.txt`, gli XML `capabilities-*.xml` e `status-*.xml` e le pagine `escl-pagina-N.jpg`.
Se lo zip manca, rimanda l'output del Terminale.

## Codici di uscita

| Codice | Significato |
|---|---|
| 0 | tutto riuscito |
| 1 | qualcosa è fallito: il motivo è nel riepilogo |
| 2 | opzioni errate |
| 3 | nessuno scanner trovato in rete |

Se la scoperta non trova nulla: `mascamagic-diag --protocollo escl --host <nome>.local --scansiona` (con `--tls` per HTTPS,
`--porta` e `--percorso` se servono). `mascamagic-diag --aiuto` elenca tutte le opzioni.
