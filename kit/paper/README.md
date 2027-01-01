# Seattle moving sheets

Print the four US Letter pages on two sheets, or save a blank copy to fill in with a PDF reader.
Print extra copies of page 2 for every 16 pieces and page 4 for each issue. On paper you can use
the public phone numbers without a QR reader. The forms are independent of Homer’s move records.
Anyone who has a filled copy may see what you wrote. Protect it and keep original evidence.

Imprima las cuatro páginas en dos hojas de tamaño carta o guarde una copia en blanco para llenarla
en un lector de PDF. Imprima otra página 2 por cada 16 bultos y otra página 4 por cada problema.
En el papel encontrará los teléfonos de los organismos. Los datos que escriba en el PDF no pasan
a la aplicación. Guarde en privado su copia y sus comprobantes originales.

The [English](../../ios/Homer/Paper/Homer%20Seattle%20-%20EN.pdf) and
[Spanish](../../ios/Homer/Paper/Homer%20Seattle%20-%20ES.pdf) blanks are built from
[make.py](make.py). Both are distributed as app resources and embedded in the offline guide.
Its build and tests need only Node. The PDF generator and checker are optional maintenance tools.

## Rebuild and check

Use a local environment with Python 3.11 or newer. Tested with ReportLab 4.4.9, pypdf 6.21.4,
pdfplumber and Poppler. Run from the repository root.

```sh
python3 kit/paper/make.py
python3 kit/paper/check.py --samples tmp/pdfs
pdftoppm -png -r 110 'output/pdf/Homer Seattle - EN.pdf' tmp/pdfs/en
pdftoppm -png -r 110 'output/pdf/Homer Seattle - ES.pdf' tmp/pdfs/es
pdftoppm -png -gray -r 110 tmp/pdfs/sample-es.pdf tmp/pdfs/filled
```

Inspect every page at print size. Keep only the reviewed **blank** PDFs in `ios/Homer/Paper`.
Run `node --test kit/test/*.test.mjs` and `node kit/build.mjs` again. The tests compare the
embedded bytes to both app resources. The verifier checks bounds, field names, tooltips, overlap,
print flags, each interactive field and its displayed value, link destinations, public help numbers
and form behavior on a second read. Test files contain fictional values.

## Test in a second reader

Try a spare worksheet before entering real details. Type a word on
a line and an X in a square. Save a copy and open it in the reader
you'll use. Check the word and the X. Reopen edited copies, too.
If either disappears, use paper. Keep filled sheets private, and
retain your original estimates, messages and receipts.

En una hoja de prueba, escriba una palabra en una línea y una X en
una casilla. Guarde una copia y vuelva a abrirla en el lector que
va a usar. Revise la palabra y la X, también después de cada cambio.
Si falta algo, use papel. Guarde las hojas llenas en privado y
conserve los comprobantes originales.

### Why the squares take a letter

The original squares were PDF checkboxes. After a save by PDFKit on
this Mac, PDFKit recovered the checked state. In PDFium, all 36 marks
were missing on the first copy in each language. A correction to the
chair on the next save left all 37 marks invisible in that reader.
The text entries were still there. A record of what arrived could look
empty in a different reader.

Each square now has its own printed outline and takes one character.
The user can type or write an X, and erase a mistaken entry. The
square is separate from the line for a problem. No script checks
whether a piece arrived, and the sheet does not calculate totals.
A reader can accept characters other than X.

### Reproduce the checks

The [strict reader](check_streams.py) checks each object in all four
app PDFs, including fonts only used to display fields. It also tries a
worksheet with one missing stream length, made in memory. For a second
rendering engine add pypdfium2 (tested with 5.13.0). Run from the
repository root with ordinary Python assertions enabled.

```sh
work=$(mktemp -d)
python3 -B kit/paper/check_streams.py
python3 -B kit/paper/check.py ios/Homer/Paper --samples "$work/python"
python3 -B kit/paper/check_marks.py --python "$work/python"
```

On a Mac the [PDFKit rehearsal](../../scripts/check-paper-reader.swift)
can work in memory or keep six fictional copies in a fresh directory.
It refuses an existing output directory. An optional blank folder
before `--samples` compares all four files with the app resources.
Use only the generated examples as inputs to these checks. Keep
samples outside distribution folders.

```sh
swift scripts/check-paper-reader.swift --samples "$work/reader"
python3 -B kit/paper/check_marks.py --python "$work/python" --apple "$work/reader"
python3 -B kit/paper/check_streams.py "$work/reader"
```

The first save marks the blue chair B-003 missing. The second records
its arrival and changes a payment from $300.25 to $350.25. The $2,400
request stays separate. The third removes a mistaken arrival for the
books B-03 and clears a repair amount. Each earlier copy and each
original blank must still give the same answers. The Apple check also
follows internal destinations and inspects the external links in the
two handouts without going online.

The [PDFium check](check_marks.py) compares all 159 field values and
looks for ink inside each field at 144 dpi. A deliberate swap of two
appearances keeps all the values intact. The checker must detect both
the absent X and the extra X. This check only detects the presence of
ink. It cannot establish that every character is legible or that a
phone presents an easy way to enter it.

### Observed here

The four public files passed strict reading. So did both copies filled
by pypdf. PDFKit recovered the words, amounts, Xs and cleared fields
after three saves per language on macOS 27.2.1. PDFium read all 159
values on each copy. Its renderings showed 36, 37 and 36 marks in the
right places. Both deliberately swapped marks were caught.

**The last command failed on the six Apple-saved copies.** Core Graphics
reported a stream length error. In each language [pypdf in strict mode](https://pypdf.readthedocs.io/en/stable/user/robustness.html)
rejected 158, 159 and 157 font streams in successive saves. They had
`/Length1` but lacked `/Length`. Poppler recovered the sample figures
and chair and book rows with warnings. A separate two-field form
created entirely in PDFKit produced the same length error for both
filled fields, including with the system font.

Another reader or device may handle a save differently. Test a spare
copy before relying on the result. Only original blank worksheets
belong in a kit.

## Sources and limits

Review the current official pages before distributing. The sheets are personal records.
They do not file a claim, establish whether a charge is due or verify who is on the phone.
Have the Spanish text reviewed locally before public distribution.

- For urgent safety, [Seattle CARE explains what to tell 911](https://www.seattle.gov/care/9-1-1-communications-center/what-to-tell-9-1-1).
- For moves within Washington, see the [permit and estimate checklist](https://www.utc.wa.gov/hiring-mover),
  [directory](https://www.utc.wa.gov/companies?exposed_select_industry=568&page=0),
  [consumer guide](https://www.utc.wa.gov/MovingGuide) and [UTC complaint options and hours](https://www.utc.wa.gov/FileComplaint).
- For interstate moves, see [selecting a mover](https://www.fmcsa.dot.gov/protect-your-move/select-mover),
  [identity checks](https://www.fmcsa.dot.gov/mission/help/broker-and-carrier-fraud-and-identity-theft)
  and [blank documents](https://www.fmcsa.dot.gov/protect-your-move/blank-document-warning).
  The FMCSA lists [refusal evidence](https://www.fmcsa.dot.gov/consumer-protection/protect-your-move/what-information-required-submit-household-goods-hhg-hostage)
  and explains the difference between [complaints and loss or damage claims](https://www.fmcsa.dot.gov/protect-your-move/what-if-problems).
- The [Seattle temporary parking process](https://www.seattle.gov/transportation/permits-and-services/permits/parking-permits/temporary-no-parking-permits)
  describes advance placement of signs. The city has separate [street-use requirements for portable containers](https://www.seattle.gov/transportation/permits-and-services/permits/storage-container-and-residential-dumpster-permits).

## Bilingual housing handout

Print the [renter handout](../../ios/Homer/Paper/Rent%20help%20-%20Seattle%20and%20King%20County.pdf)
on one US Letter sheet, double-sided, flipping on the long edge. Page 1 is in English and
page 2 is in Spanish. This public copy has no form fields or selected topic. For detail
and updates, use the linked providers or the [phone edition](../build-housing.mjs).

Imprime la guía para inquilinos en una hoja tamaño carta, a doble cara, con giro por el
borde largo. La primera página está en inglés y la segunda en español. Confirma los
requisitos y la disponibilidad con cada servicio. Esta guía no recoge datos personales.

The source lives in [housing.mjs](../src/housing.mjs). Follow the
[source review](../../docs/architecture/housing-help.md) before changing a number, program
or deadline. Use the same Python environment as above, plus Node.

```sh
python3 kit/paper/housing.py
python3 kit/paper/check_housing.py
pdftoppm -png -r 110 'output/pdf/Rent help - Seattle and King County.pdf' tmp/pdfs/rent
```

The checker reads both sides back from the saved PDF. It checks every title and paragraph
against the catalogue, the six printed numbers against a second list, all 15 links per
language, their rectangles, the page margins, type sizes and overlapping glyphs. Visually
inspect both renders. Copy only the reviewed public file into `ios/Homer/Paper` and run
`python3 kit/paper/check_housing.py ios/Homer/Paper` before building Homer. After review, update the rental digest in both `kit/make-housing.mjs` and `kit/distribute.py`.

## Moving day on a phone

Save the [bilingual public guide](../../ios/Homer/Paper/Moving%20day%20-%20Seattle.pdf)
locally before leaving. Page 1 lists problems in English and page 2
lists them in Spanish. Pages 3–14 pair the six topics. The last two
pages list the consumer lines. Read by swiping if links are unavailable.
The PDF has no forms, selected topics, move data or actions on open.
A reader may offer shortcuts based on the visible phone numbers.
The websites need internet. Hours and services can change.

Guarde la [guía bilingüe](../../ios/Homer/Paper/Moving%20day%20-%20Seattle.pdf)
en el teléfono. Vaya a la página 2. Pulse el problema o busque la página
indicada. Cada tema tiene una versión en inglés en la página anterior.
Los teléfonos de atención al consumidor están en la página 16.
No hay que rellenar nada. Los enlaces externos necesitan internet.

### Review a revision

Use the [source notes](../../docs/architecture/help-at-the-truck.md#moving-day-phone-guide),
a Python environment with the versions above, Node and Poppler. From
the repository root, render a separate candidate, compare a second
build and read every page at 320 pixels wide.

```sh
python3 -B kit/paper/pocket.py
candidate='output/pdf/Moving day - Seattle.pdf'
python3 -B kit/paper/check_pocket.py "$candidate"
mkdir -p tmp/pdfs/phone
pdftoppm -png -r 72 "$candidate" tmp/pdfs/phone/q
pdftoppm -gray -f 8 -l 8 -png -r 72 "$candidate" tmp/pdfs/phone/gray
```

Read the questions, English and Spanish titles, line breaks, contrast and
orientation of every link. Confirm external destinations against the
official sources. The checker reads back the 16 pages, 12 requests, 62
links, headings, language tags, navigation, physical numbers, body sizes
and glyph positions. It also challenges the checks with eight deliberate
errors. It cannot establish translation quality, call handling or screen
reader behavior.

When the candidate is approved, copy it to `ios/Homer/Paper` under the
same name. Run `python3 -B kit/paper/check_pocket.py`. Update the
reviewed file digest and input digest in [phone-review.json](phone-review.json)
after review. Read the two values with

```sh
shasum -a 256 'ios/Homer/Paper/Moving day - Seattle.pdf'
node --input-type=module -e 'import { inputDigest } from "./kit/phone-pdf.mjs"; console.log(inputDigest())'
```

The input digest covers the drawing source and shared contacts, links,
hours, warnings and questions used in the PDF. Rebuild the browser kit
and regenerate the Xcode project. Check the embedded copies again.
The same PDF is a separate file in the app and the ZIP. The HTML
includes it as well. The ZIP must work with just a PDF reader.

### Reader checks

Save to Files. Open with no connection, use the Spanish contents, follow
a question to English and return to the same topic. Repeat using only
page numbers. Find consumer contacts without calling. Try a dim screen,
zoom, VoiceOver, reading languages and a second reader. Use a phone in
one hand. Call out any cuts, unexpected reading order, missed taps or
wrong page announcements. An accepted PDF link is insufficient evidence
that the phone can reach the agency.
