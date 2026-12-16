# Installare MascaMagic su un Mac

Vale per Mac Apple Silicon e Intel con macOS 14 o successivo. Il DMG è universale (arm64 + x86_64).
L'app ha la sola firma ad hoc e non è notarizzata: macOS la apre senza storie solo se il file non porta
il contrassegno di quarantena, che viene messo a tutto ciò che arriva da browser, posta, AirDrop o chat.

## Passi

1. Scaricare `MascaMagic.dmg` dalla [pagina delle release](https://github.com/andreamascarino/MascaMagic/releases/latest).
2. Aprire `MascaMagic.dmg` e trascinare **MascaMagic** sulla cartella **Applicazioni**.
3. Aprire il Terminale e incollare questa riga, che toglie la quarantena all'app copiata:

```
xattr -dr com.apple.quarantine /Applications/MascaMagic.app
```

4. Aprire MascaMagic da Applicazioni.
5. Alla prima apertura macOS chiede se l'app può **trovare dispositivi sulla rete locale**: rispondere **Consenti**. Senza questo permesso gli scanner di rete non compaiono.

## Se non si vuole usare il Terminale

Saltare il passo 3. Al primo avvio macOS dice che l'app non può essere aperta: chiudere l'avviso, andare in
**Impostazioni di Sistema → Privacy e sicurezza**, scorrere fino a **Sicurezza** e premere **Apri comunque**
accanto a MascaMagic, poi confermare con la password. Va fatto una volta sola.
Da macOS 15 il vecchio trucco «clic destro → Apri» non funziona più.

## Controlli se qualcosa non va

- **«MascaMagic è danneggiata e non può essere aperta»**: è ancora la quarantena. Ripetere il passo 3.
- **Nessuno scanner nell'elenco**: controllare in **Impostazioni di Sistema → Privacy e sicurezza → Rete locale**
  che MascaMagic sia attiva; Mac e scanner devono essere sulla stessa rete (stesso Wi-Fi o stesso router);
  lo scanner deve essere acceso e non in sospensione profonda. Poi premere **Cerca di nuovo lo scanner** nella schermata d'inizio.
- **Lo scanner compare ma la scansione fallisce**: attivare dal menu **Diagnostica → Modalità diagnostica**, ripetere la scansione
  e conservare il file di registro (**Diagnostica → Mostra il registro nel Finder**); oppure usare lo strumento `mascamagic-diag` nella cartella `Strumenti` del DMG
  (vedi [prova-escl.md](prova-escl.md)).
- Sulle stampanti HP la scansione di rete si può disattivare dalla pagina web della stampante
  (**Rete → AirPrint** oppure **Impostazioni → Sicurezza → Impostazioni amministratore**): AirPrint/AirScan
  deve restare attivo.

## Cosa fa la release per rendere possibile tutto questo

- Build Release universale, verificata con `lipo -archs` (devono esserci `arm64` e `x86_64`).
- Firma ad hoc con `codesign --sign -`: su Apple Silicon il codice senza alcuna firma non parte.
- Nessuna notarizzazione: per questo serve il passo 3 oppure «Apri comunque».
