# Avvisi su software di terze parti

MascaMagic non collega librerie esterne. Il DMG contiene però, come programma separato, il motore della voce (vedi «Voce inclusa» in fondo). Il motore Brother
(`Packages/MascaMagicCore/Sources/MascaMagicCore/Brother/`) è scritto da noi, ma la descrizione del
protocollo di rete Brother (TCP 54921) e alcune scelte di implementazione (forma dei comandi `I` e `X`,
lettura dei record, allineamento della larghezza a 16 pixel, limiti di sicurezza) derivano dai due
progetti qui sotto, entrambi con licenza MIT.

## grk/brother-escl

https://github.com/grk/brother-escl — protocollo ricavato da una Brother MFC-9340CDW.

```
MIT License

Copyright (c) 2026 Grzesiek Kolodziejczyk

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

## darsto/brother-scand

https://github.com/darsto/brother-scand — usato come secondo riferimento per l'intestazione dei record.

```
MIT License

Copyright (c) 2017 Dariusz Stojaczyk

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.```

## Voce inclusa

La voce di MascaMagic è prodotta da un programma separato, `Contents/Resources/Voce/mascamagic-voce`,
che l'app avvia per ogni frase e con cui comunica solo attraverso la riga di comando e un file audio.
Non è collegato al codice dell'app. Viene scaricato così com'è, già compilato, quando si costruisce il DMG
(`.github/workflows/release.yml`, passo «Voce inclusa»).

- **sherpa-onnx** v1.13.8, programma `sherpa-onnx-offline-tts` — licenza Apache 2.0 —
  https://github.com/k2-fsa/sherpa-onnx/tree/v1.13.8
- **ONNX Runtime**, incluso nel programma — licenza MIT — https://github.com/microsoft/onnxruntime
- **eSpeak NG**, incluso nel programma, con i suoi dati in `Voce/espeak-ng-data` (serve per la pronuncia
  italiana) — licenza **GPL versione 3 o successiva** — sorgenti: https://github.com/espeak-ng/espeak-ng
  e, per la variante usata da sherpa-onnx, https://github.com/csukuangfj/espeak-ng. Il testo della licenza
  è su https://www.gnu.org/licenses/gpl-3.0.html. Per effetto di questa licenza il programma
  `mascamagic-voce` nel suo insieme si ridistribuisce alle condizioni della GPL 3; i sorgenti
  corrispondenti sono quelli pubblici di sherpa-onnx v1.13.8 e delle sue dipendenze, agli indirizzi qui sopra.
- **Piper**, voce italiana «paola» (qualità media), nella conversione di sherpa-onnx
  `vits-piper-it_IT-paola-medium` — Piper ha licenza MIT (https://github.com/rhasspy/piper); la voce è
  addestrata sul set di dati https://huggingface.co/datasets/paolapersico1/Voice-Dataset-Italian, la cui
  licenza è indicata a quell'indirizzo e **va verificata prima di una release pubblica**.
