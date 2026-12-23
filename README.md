# Corevia Field Toolkit LITE

**Diagnostic PC, configurare CCTV și verificarea rețelei pe Windows.** Trei aplicații pe care le poți lua pe teren, fără cont Corevia. Gratuite și pentru uz profesional.

[**Descarcă LITE 5.5.2 · ZIP · 3,27 MiB**](https://github.com/kingFoorster27/corevia-field-toolkit/raw/refs/heads/main/downloads/Corevia-Field-Toolkit-LITE-5.5.2.zip) · [Ghid PDF în română](docs/ghid-field-toolkit.pdf) · [English](README.en.md) · [Corevia](https://corevia.ro/instrumente/toolkit/)

![NET OPS LITE: exemplu offline cu opt porturi, trafic și consum PoE](docs/images/net.png)

## Ce verifici azi?

| Situație | Aplicație | De unde începi |
| --- | --- | --- |
| PC-ul pornește greu sau încetinește după câteva minute. | **PC Toolkit 5.5.1** | Rulează **Audit rapid**, apoi deschide **Field Mode → Analiză pornire**. Pentru o problemă intermitentă, pornește **Black Box · PC** și urmărește CPU, RAM și discul. |
| Ai montat o cameră și nu îi știi adresa. | **Camera Configurator 3.5.1** | Alege **Detectare rapidă**, identifică echipamentul și deschide interfața web în aplicație. Pentru camerele compatibile poți configura rețeaua și estima stocarea necesară pe NVR. |
| O cameră pierde conexiunea sau negociază o viteză neașteptată. | **NET OPS 6.5.1** | Verifică portul pe un router MikroTik cu RouterOS 7. Compară traficul, erorile și alimentarea PoE, dacă echipamentul le raportează. Încearcă **Exemplu offline** fără să te conectezi la un router. |

## Pornire

1. Descarcă [arhiva LITE](https://github.com/kingFoorster27/corevia-field-toolkit/raw/refs/heads/main/downloads/Corevia-Field-Toolkit-LITE-5.5.2.zip) și compară [amprenta SHA-256](downloads/SHA256SUMS.txt). Extrage **tot** într-un folder nou în care ai drept de scriere.
2. Deschide folderul aplicației și pornește executabilul din tabelul de mai jos. Lasă fișierele alăturate la locul lor.
3. Începe cu o verificare fără modificări. Pentru configurare, confirmă ținta și salvează setările existente înainte să aplici schimbări.

| Folder | Executabil LITE |
| --- | --- |
| `Corevia-PC-Toolkit-5.5.1` | `Corevia PC Toolkit LITE.exe` |
| `Corevia-Camera-Configurator` | `Corevia Camera Configurator LITE.exe` |
| `Corevia-NET-OPS` | `Corevia NET OPS.exe` |

**Cerințe:** Windows x64. Recomandăm PowerShell 7 x64 și Microsoft Edge WebView2 Runtime pentru consola web modernă. Interfața este în română. Funcțiile disponibile depind de model, firmware, senzori și permisiuni. Folosește aplicațiile doar pe sisteme și rețele pe care ai permisiunea să le administrezi.

> Executabilele și scripturile Corevia nu sunt semnate digital. Dacă Windows sau politica organizației blochează pornirea, cere ajutor administratorului. Nu dezactiva protecțiile. SHA-256 ajută la verificarea integrității fișierului, dar nu ține loc de semnătură digitală.

<details>
<summary>Verifică descărcarea în PowerShell</summary>

Deschide PowerShell în folderul cu arhiva și rulează:

```powershell
Get-FileHash -Algorithm SHA256 -LiteralPath '.\Corevia-Field-Toolkit-LITE-5.5.2.zip'
```

Compară rezultatul cu [SHA256SUMS.txt](downloads/SHA256SUMS.txt). Dacă diferă, nu deschide arhiva.

</details>

## Cum arată în lucru

Capturi din LITE, cu date demonstrative. Selectează o imagine pentru a vedea detaliile.

| PC Toolkit · Rezumat | Camera Configurator · Inventar |
| --- | --- |
| [![Starea PC-ului și comenzile rapide](docs/images/pc.png)](docs/images/pc.png) | [![Lista camerelor și configurarea adresei IP](docs/images/camera.png)](docs/images/camera.png) |

<details>
<summary>Field Mode · Monitorizarea unei încetiniri intermitente</summary>

![Istoricul CPU în Field Mode, folosind date simulate](docs/images/field-mode.png)

Monitorizarea poate include numele proceselor. Verifică înregistrările înainte de a le trimite altcuiva.

</details>

## Ce include ediția de pe GitHub?

Arhiva conține cele trei aplicații LITE, scripturile PowerShell necesare rulării și componentele lor. Aplicațiile pornesc separat, fără a solicita automat drepturi de administrator. LITE nu înseamnă doar citire: o modificare de IP poate întrerupe conexiunea la echipament.

[Ghidul de 10 pagini](docs/ghid-field-toolkit.pdf) prezintă întreaga familie de produse. Launcherul Technician Suite, Recovery din launcher, edițiile FULL, configurarea IP în lot și Video Wall nu sunt incluse în această arhivă. Pentru celelalte ediții, consultă [pagina oficială Corevia](https://corevia.ro/instrumente/toolkit/).

## Licență și feedback

[Licența Corevia](LICENSE.txt) permite utilizarea personală și profesională gratuită. Poți factura serviciile tale, nu aplicația. Nu ai permisiunea de a revinde sau republica produsul. Disponibilitatea scripturilor nu face proiectul open source.

[Ai întâmpinat o problemă?](https://github.com/kingFoorster27/corevia-field-toolkit/issues/new) Scrie aplicația, versiunea Windows și pașii de reproducere. Nu publica parole, IP-uri reale, serii, nume de clienți sau jurnale brute. Pentru probleme sensibile, scrie la [contact@corevia.ro](mailto:contact@corevia.ro).

**Corevia Tech Solutions** · [corevia.ro](https://corevia.ro/)
